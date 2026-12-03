DECLARE
    v_warehouse integer := oltp.required_int(p_data,'warehouseId',1,2147483647);
    carrier integer := oltp.required_int(p_data,'carrierId',1,10);
    v_district integer;
    selected_order bigint;
    buyer integer;
    total numeric;
    delivered jsonb := '[]'::jsonb;
    delivery_time timestamptz := clock_timestamp();
BEGIN
    IF NOT EXISTS (SELECT FROM oltp.warehouse WHERE id=v_warehouse) THEN
        RAISE EXCEPTION 'Unbekanntes Lager' USING ERRCODE='invalid_parameter_value';
    END IF;
    FOR v_district IN 1..10 LOOP
        -- Serialize delivery selection per v_district, including simultaneous attempts to deliver the last order.
        PERFORM 1 FROM oltp.district WHERE (warehouse_id,id)=(v_warehouse,v_district) FOR NO KEY UPDATE;
        DELETE FROM oltp.new_order n
        WHERE (n.warehouse_id,n.district_id,n.order_id)=(v_warehouse,v_district,
            (SELECT min(candidate.order_id) FROM oltp.new_order candidate
             WHERE (candidate.warehouse_id,candidate.district_id)=(v_warehouse,v_district)))
        RETURNING n.order_id INTO selected_order;
        IF NOT FOUND THEN CONTINUE; END IF;
        UPDATE oltp.customer_order o SET carrier_id=carrier
        WHERE (o.warehouse_id,o.district_id,o.id)=(v_warehouse,v_district,selected_order)
        RETURNING o.customer_id INTO STRICT buyer;
        WITH lines AS (
            UPDATE oltp.order_line l SET delivered_at=delivery_time
            WHERE (l.warehouse_id,l.district_id,l.order_id)=(v_warehouse,v_district,selected_order)
            RETURNING amount
        )
        SELECT sum(amount) INTO STRICT total FROM lines;
        UPDATE oltp.customer c SET balance=c.balance+total, delivery_count=c.delivery_count+1
        WHERE (c.warehouse_id,c.district_id,c.id)=(v_warehouse,v_district,buyer);
        delivered := delivered || jsonb_build_array(jsonb_build_object('districtId',v_district,'orderId',selected_order));
    END LOOP;
    RETURN jsonb_build_object('warehouseId',v_warehouse,'carrierId',carrier,'delivered',delivered);
END
