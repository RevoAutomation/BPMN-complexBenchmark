DECLARE
    account_key bigint := (p_data->>'accountId')::bigint;
    ticker text := nullif(p_data->>'symbol','');
    direction text := p_data->>'side';
    kind text := p_data->>'orderType';
    units integer := (p_data->>'quantity')::integer;
    limit_bid numeric := (p_data->>'limitPrice')::numeric;
    is_cash boolean := NOT coalesce((p_data->>'isMargin')::boolean,false);
    lifo boolean := coalesce((p_data->>'isLifo')::boolean,false);
    portfolio record;
    security benchmark_broker.security%ROWTYPE;
    trade_key bigint;
    type_id text;
    next_status text;
    bid numeric;
    fees record;
    buy_value numeric;
    sell_value numeric;
    account_assets numeric;
    estimated_tax numeric;
BEGIN
    IF account_key IS NULL OR (ticker IS NULL AND (p_data->>'companyName' IS NULL OR p_data->>'issue' IS NULL))
       OR direction IS NULL OR kind IS NULL
       OR direction NOT IN ('buy','sell') OR kind NOT IN ('market','limit','stop_loss')
       OR (kind='stop_loss' AND direction<>'sell')
       OR units IS NULL OR units NOT BETWEEN 1 AND 1000000
       OR (kind<>'market')<>(limit_bid IS NOT NULL)
       OR (limit_bid IS NOT NULL AND (limit_bid NOT BETWEEN 0.0001 AND 999999999999
                                     OR limit_bid<>round(limit_bid,4))) THEN
        RAISE EXCEPTION 'Invalid trade order input' USING ERRCODE='invalid_parameter_value';
    END IF;
    SELECT a.tax_status,a.cash,c.id,c.tier,c.tax_id,c.first_name,c.last_name INTO portfolio
    FROM benchmark_broker.account a JOIN benchmark_broker.customer c ON c.id=a.customer_id WHERE a.id=account_key;
    IF NOT FOUND THEN RAISE EXCEPTION 'Unknown account' USING ERRCODE='invalid_parameter_value'; END IF;
    IF (p_data->>'executorTaxId',p_data->>'executorFirstName',p_data->>'executorLastName')
       IS DISTINCT FROM (portfolio.tax_id,portfolio.first_name,portfolio.last_name)
       AND NOT EXISTS (SELECT FROM benchmark_broker.account_permission p WHERE p.account_id=account_key
           AND (p.tax_id,p.first_name,p.last_name)=(p_data->>'executorTaxId',p_data->>'executorFirstName',p_data->>'executorLastName')
           AND p.acl<>'') THEN
        RAISE EXCEPTION 'Executor is not authorized for the account' USING ERRCODE='P2003';
    END IF;
    IF ticker IS NULL THEN
        SELECT s.* INTO STRICT security FROM benchmark_broker.security s JOIN benchmark_broker.company c ON c.id=s.company_id
        WHERE (c.name,s.issue)=(p_data->>'companyName',p_data->>'issue') FOR UPDATE OF s;
        ticker := security.symbol;
    ELSE
        SELECT * INTO security FROM benchmark_broker.security WHERE symbol=ticker FOR UPDATE;
        IF NOT FOUND THEN RAISE EXCEPTION 'Unknown security' USING ERRCODE='invalid_parameter_value'; END IF;
    END IF;
    type_id := CASE WHEN kind='stop_loss' THEN 'TSL'
        WHEN kind='market' AND direction='buy' THEN 'TMB' WHEN kind='market' THEN 'TMS'
        WHEN direction='buy' THEN 'TLB' ELSE 'TLS' END;
    bid := coalesce(limit_bid,security.last_price);
    SELECT * INTO STRICT fees FROM benchmark_broker.fees(portfolio.tier,type_id,security.exchange_id,units,bid);
    SELECT coalesce(sum(closed * CASE WHEN direction='sell' THEN price ELSE bid END),0),
           coalesce(sum(closed * CASE WHEN direction='sell' THEN bid ELSE price END),0)
    INTO buy_value,sell_value FROM benchmark_broker.match_lots(account_key,ticker,units,direction,lifo);
    estimated_tax := benchmark_broker.trade_tax(portfolio.id,portfolio.tax_status,sell_value-buy_value);
    IF NOT is_cash THEN
        SELECT portfolio.cash+coalesce(sum(h.quantity*s.last_price),0) INTO account_assets
        FROM benchmark_broker.holding h JOIN benchmark_broker.security s USING(symbol) WHERE h.account_id=account_key;
    END IF;
    next_status := CASE WHEN kind='market' THEN 'submitted' ELSE 'pending' END;
    INSERT INTO benchmark_broker.trade(account_id,symbol,side,order_type,quantity,limit_price,status,executor_name,is_cash,is_lifo,
                           trade_type,bid_price,charge,commission,tax)
    VALUES(account_key,ticker,direction,kind,units,limit_bid,next_status,
           concat_ws(' ',p_data->>'executorFirstName',p_data->>'executorLastName'),is_cash,lifo,type_id,
           bid,fees.charge,fees.commission,estimated_tax) RETURNING id INTO trade_key;
    INSERT INTO benchmark_broker.trade_history(trade_id,status) VALUES(trade_key,next_status);
    INSERT INTO benchmark_broker.market_outbox(trade_id,kind,price)
    VALUES(trade_key,CASE WHEN kind='market' THEN 'market_order' ELSE 'register_limit' END,bid);
    IF p_data->'rollBack'='true'::jsonb THEN
        RAISE EXCEPTION 'Simulated order rollback' USING ERRCODE='P2002';
    END IF;
    RETURN jsonb_build_object('tradeId',trade_key,'tradeStatus',next_status,'bidPrice',bid,'charge',fees.charge,
                              'estimatedCommission',fees.commission,'estimatedTax',estimated_tax,
                              'buyValue',buy_value,'sellValue',sell_value,'accountAssets',account_assets);
END
