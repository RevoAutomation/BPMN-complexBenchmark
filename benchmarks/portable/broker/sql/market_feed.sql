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
END
