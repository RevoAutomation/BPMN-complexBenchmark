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
END
