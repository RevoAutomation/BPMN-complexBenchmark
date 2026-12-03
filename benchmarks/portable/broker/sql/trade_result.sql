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
END
