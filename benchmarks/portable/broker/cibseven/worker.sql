BEGIN;
SET LOCAL standard_conforming_strings=on;
CREATE SCHEMA IF NOT EXISTS workflow_bench;
REVOKE ALL ON SCHEMA workflow_bench FROM PUBLIC;
CREATE TABLE IF NOT EXISTS workflow_bench.operation_receipt (
    operation text NOT NULL,
    request_id text NOT NULL CHECK (length(request_id) BETWEEN 1 AND 256),
    input jsonb NOT NULL,
    result jsonb,
    PRIMARY KEY (operation, request_id)
);
REVOKE ALL ON workflow_bench.operation_receipt FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op0_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op0_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op0(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_a40888647b1ecccf8a9774c6_op0',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_a40888647b1ecccf8a9774c6_op0' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    BEGIN
    data := workflow_bench.p_a40888647b1ecccf8a9774c6_op0_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    EXCEPTION
    WHEN SQLSTATE 'P2002' THEN
        data := jsonb_build_object('outcome','rolled_back');
    WHEN SQLSTATE 'P2003' THEN
        data := jsonb_build_object('outcome','unauthorized');
    END;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_a40888647b1ecccf8a9774c6_op0' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op0(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op1_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    ticks jsonb := coalesce(p_data->'ticks',jsonb_build_array(p_data));
    tick jsonb;
    ticker text;
    quote numeric;
    lot bigint;
    trades jsonb;
    triggered_ids jsonb := '[]'::jsonb;
BEGIN
    IF jsonb_typeof(ticks)<>'array' OR jsonb_array_length(ticks) NOT BETWEEN 1 AND 20 THEN
        RAISE EXCEPTION 'Market feed requires 1 to 20 quotes' USING ERRCODE='invalid_parameter_value';
    END IF;
    PERFORM 1 FROM benchmark_broker.security s
    WHERE symbol IN (SELECT value->>'symbol' FROM jsonb_array_elements(ticks))
    ORDER BY s.symbol FOR UPDATE;
    FOR tick IN SELECT value FROM jsonb_array_elements(ticks) LOOP
        ticker := tick->>'symbol';
        quote := (tick->>'price')::numeric;
        lot := (tick->>'volume')::bigint;
        IF ticker IS NULL OR lot IS NULL OR lot NOT BETWEEN 0 AND 100000000
           OR quote IS NULL OR quote NOT BETWEEN 0.0001 AND 999999999999 OR quote<>round(quote,4) THEN
            RAISE EXCEPTION 'Invalid market quote' USING ERRCODE='invalid_parameter_value';
        END IF;
        UPDATE benchmark_broker.security SET last_price=quote,volume=volume+lot,
            updated_at=clock_timestamp() AT TIME ZONE 'UTC' WHERE symbol=ticker;
        IF NOT FOUND THEN RAISE EXCEPTION 'Unknown security' USING ERRCODE='invalid_parameter_value'; END IF;
        WITH triggered AS (
            UPDATE benchmark_broker.trade SET status='submitted',updated_at=clock_timestamp() AT TIME ZONE 'UTC'
            WHERE symbol=ticker AND status='pending' AND CASE
                WHEN order_type='stop_loss' THEN limit_price>=quote
                WHEN side='buy' THEN limit_price>=quote ELSE limit_price<=quote END
            RETURNING id
        ), logged AS (
            INSERT INTO benchmark_broker.trade_history(trade_id,status) SELECT id,'submitted' FROM triggered
        ), queued AS (
            INSERT INTO benchmark_broker.market_outbox(trade_id,kind,price)
            SELECT id,'trigger_limit',quote FROM triggered ORDER BY id RETURNING trade_id
        )
        SELECT coalesce(jsonb_agg(trade_id ORDER BY trade_id),'[]'::jsonb) INTO trades FROM queued;
        triggered_ids := triggered_ids || trades;
    END LOOP;
    RETURN jsonb_build_object('quoteCount',jsonb_array_length(ticks),'triggeredTradeIds',triggered_ids);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op1_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op1(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_a40888647b1ecccf8a9774c6_op1',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_a40888647b1ecccf8a9774c6_op1' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_a40888647b1ecccf8a9774c6_op1_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_a40888647b1ecccf8a9774c6_op1' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op1(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op2_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    message_id bigint := (p_data->>'marketEventId')::bigint;
    event benchmark_broker.market_outbox%ROWTYPE;
    item benchmark_broker.trade%ROWTYPE;
    posted benchmark_broker.settlement%ROWTYPE;
    account_row record;
    fees record;
    lot record;
    remaining integer;
    direction integer;
    gain numeric := 0;
    tax_amount numeric;
    settlement_amount numeric;
    cash_change numeric;
    updated_cash numeric;
    updated_units bigint;
    closed_at timestamp := clock_timestamp() AT TIME ZONE 'UTC';
    fill_price numeric;
    new_lot bigint;
BEGIN
    SELECT * INTO event FROM benchmark_broker.market_outbox WHERE id=message_id AND kind IN ('market_order','trigger_limit');
    IF NOT FOUND THEN RAISE EXCEPTION 'Unknown execution event' USING ERRCODE='invalid_parameter_value'; END IF;
    IF p_data ? 'tradeId' AND (p_data->>'tradeId')::bigint IS DISTINCT FROM event.trade_id THEN
        RAISE EXCEPTION 'Mismatched trade and execution event' USING ERRCODE='invalid_parameter_value';
    END IF;
    fill_price := coalesce((p_data->>'executionPrice')::numeric,event.price);
    IF fill_price NOT BETWEEN 0.0001 AND 999999999999 OR fill_price<>round(fill_price,4) THEN
        RAISE EXCEPTION 'Invalid execution price' USING ERRCODE='invalid_parameter_value';
    END IF;
    SELECT * INTO STRICT item FROM benchmark_broker.trade WHERE id=event.trade_id FOR UPDATE;
    SELECT * INTO posted FROM benchmark_broker.settlement WHERE trade_id=item.id;
    IF FOUND THEN
        IF posted.price<>fill_price THEN RAISE EXCEPTION 'Conflicting execution price' USING ERRCODE='invalid_parameter_value'; END IF;
    ELSE
        IF item.status<>'submitted' OR (item.order_type='limit' AND
           ((item.side='buy' AND fill_price>item.limit_price) OR (item.side='sell' AND fill_price<item.limit_price))) THEN
            RAISE EXCEPTION 'Trade cannot be filled at this price' USING ERRCODE='invalid_parameter_value';
        END IF;
        SELECT a.id,a.customer_id,a.broker_id,a.tax_status,c.tier INTO STRICT account_row
        FROM benchmark_broker.account a JOIN benchmark_broker.customer c ON c.id=a.customer_id WHERE a.id=item.account_id FOR UPDATE OF a;
        SELECT f.* INTO STRICT fees FROM benchmark_broker.security s CROSS JOIN LATERAL
            benchmark_broker.fees(account_row.tier,item.trade_type,s.exchange_id,item.quantity,fill_price) f WHERE s.symbol=item.symbol;
        remaining := item.quantity;
        direction := CASE WHEN item.side='buy' THEN 1 ELSE -1 END;
        FOR lot IN SELECT * FROM benchmark_broker.match_lots(item.account_id,item.symbol,item.quantity,item.side,item.is_lifo) LOOP
            gain := gain + lot.closed * (lot.price-fill_price)*direction;
            remaining := remaining - lot.closed;
            INSERT INTO benchmark_broker.holding_history(lot_id,source_trade_id,trade_id,before_quantity,after_quantity)
            VALUES(lot.id,lot.source_trade_id,item.id,lot.quantity,lot.quantity+direction*lot.closed);
            IF lot.quantity+direction*lot.closed=0 THEN
                DELETE FROM benchmark_broker.holding_lot WHERE id=lot.id;
            ELSE
                UPDATE benchmark_broker.holding_lot SET quantity=quantity+direction*lot.closed WHERE id=lot.id;
            END IF;
        END LOOP;
        IF remaining>0 THEN
            INSERT INTO benchmark_broker.holding_lot(source_trade_id,account_id,symbol,acquired_at,price,quantity)
            VALUES(item.id,item.account_id,item.symbol,closed_at,fill_price,direction*remaining) RETURNING id INTO new_lot;
            INSERT INTO benchmark_broker.holding_history(lot_id,source_trade_id,trade_id,before_quantity,after_quantity)
            VALUES(new_lot,item.id,item.id,0,direction*remaining);
        END IF;
        INSERT INTO benchmark_broker.holding(account_id,symbol,quantity)
        VALUES(item.account_id,item.symbol,direction*item.quantity)
        ON CONFLICT(account_id,symbol) DO UPDATE SET quantity=benchmark_broker.holding.quantity+EXCLUDED.quantity
        RETURNING quantity INTO updated_units;
        DELETE FROM benchmark_broker.holding WHERE account_id=item.account_id AND symbol=item.symbol AND quantity=0;
        tax_amount := benchmark_broker.trade_tax(account_row.customer_id,account_row.tax_status,gain);
        settlement_amount := -direction*item.quantity*fill_price-item.charge-fees.commission
                             - CASE WHEN account_row.tax_status=1 THEN tax_amount ELSE 0 END;
        cash_change := CASE WHEN item.is_cash THEN settlement_amount ELSE 0 END;
        IF item.is_cash THEN
            UPDATE benchmark_broker.account SET cash=cash+cash_change WHERE id=item.account_id RETURNING cash INTO STRICT updated_cash;
            INSERT INTO benchmark_broker.cash_transaction(trade_id,amount,recorded_at,description)
            VALUES(item.id,cash_change,closed_at,concat_ws(' ',item.trade_type,item.quantity,item.symbol));
        ELSE
            SELECT cash INTO STRICT updated_cash FROM benchmark_broker.account WHERE id=item.account_id;
        END IF;
        INSERT INTO benchmark_broker.settlement(trade_id,price,commission,cash_delta,cash_after,holding_after,tax,charge,amount,due_on)
        VALUES(item.id,fill_price,fees.commission,cash_change,updated_cash,updated_units,tax_amount,item.charge,
               settlement_amount,closed_at::date+2) RETURNING * INTO posted;
        UPDATE benchmark_broker.broker SET commission_total=commission_total+fees.commission,trade_count=trade_count+1 WHERE id=account_row.broker_id;
        UPDATE benchmark_broker.trade SET status='completed',updated_at=closed_at,trade_price=fill_price,commission=fees.commission,tax=tax_amount WHERE id=item.id;
        INSERT INTO benchmark_broker.trade_history(trade_id,status,recorded_at) VALUES(item.id,'completed',closed_at);
    END IF;
    RETURN jsonb_build_object('tradeId',item.id,'tradeStatus','completed','price',posted.price,
        'commission',posted.commission,'tax',posted.tax,'settlementAmount',posted.amount,
        'cashDelta',posted.cash_delta,'cashAfter',posted.cash_after,'holdingAfter',posted.holding_after);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op2_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op2(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_a40888647b1ecccf8a9774c6_op2',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_a40888647b1ecccf8a9774c6_op2' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_a40888647b1ecccf8a9774c6_op2_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_a40888647b1ecccf8a9774c6_op2' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op2(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op3_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    account_key bigint := (p_data->>'accountId')::bigint;
    trade_key bigint := (p_data->>'tradeId')::bigint;
    result jsonb;
BEGIN
    IF (account_key IS NULL)=(trade_key IS NULL) THEN
        RAISE EXCEPTION 'Provide either accountId or tradeId' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF account_key IS NOT NULL THEN
        SELECT jsonb_build_object('accountId',a.id,'brokerName',b.name,'customerFirstName',c.first_name,
            'customerLastName',c.last_name,'trades',coalesce((
                SELECT jsonb_agg(jsonb_build_object('tradeId',t.id,'status',t.status,'tradeType',t.trade_type,
                    'symbol',t.symbol,'securityName',s.name,'exchangeId',s.exchange_id,'exchangeName',ex.name,
                    'tradeTypeName',tt.name,'statusName',st.name,'updatedAt',t.updated_at,
                    'quantity',t.quantity,'executorName',t.executor_name,'charge',t.charge) ORDER BY t.updated_at DESC,t.id DESC)
                FROM (SELECT * FROM benchmark_broker.trade WHERE account_id=a.id ORDER BY updated_at DESC,id DESC LIMIT 50) t
                JOIN benchmark_broker.security s ON s.symbol=t.symbol
                JOIN benchmark_broker.exchange ex ON ex.id=s.exchange_id JOIN benchmark_broker.trade_type tt ON tt.id=t.trade_type
                JOIN benchmark_broker.status_type st ON st.id=CASE t.status WHEN 'pending' THEN 'PNDG'
                    WHEN 'submitted' THEN 'SBMT' WHEN 'completed' THEN 'CMPT' ELSE 'CNCL' END
            ),'[]'::jsonb))
        INTO result FROM benchmark_broker.account a JOIN benchmark_broker.customer c ON c.id=a.customer_id
        JOIN benchmark_broker.broker b ON b.id=a.broker_id WHERE a.id=account_key;
        IF result IS NOT NULL THEN
            result := result || jsonb_build_object('numFound',jsonb_array_length(result->'trades'));
        END IF;
    ELSE
        SELECT jsonb_build_object('tradeId',t.id,'tradeStatus',t.status,'symbol',t.symbol,
            'history',(SELECT jsonb_agg(h.status ORDER BY h.recorded_at,
                        CASE h.status WHEN 'pending' THEN 0 WHEN 'submitted' THEN 1 WHEN 'completed' THEN 2 ELSE 3 END)
                       FROM benchmark_broker.trade_history h WHERE h.trade_id=t.id),
            'settlement',to_jsonb(s))
        INTO result FROM benchmark_broker.trade t LEFT JOIN benchmark_broker.settlement s ON s.trade_id=t.id WHERE t.id=trade_key;
    END IF;
    IF NOT FOUND THEN RAISE EXCEPTION 'Unknown trade or account' USING ERRCODE='invalid_parameter_value'; END IF;
    RETURN result;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op3_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op3(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_a40888647b1ecccf8a9774c6_op3',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_a40888647b1ecccf8a9774c6_op3' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_a40888647b1ecccf8a9774c6_op3_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_a40888647b1ecccf8a9774c6_op3' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_a40888647b1ecccf8a9774c6_op3(jsonb,text) FROM PUBLIC;

COMMIT;
