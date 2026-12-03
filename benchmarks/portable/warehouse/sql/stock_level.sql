DECLARE
    v_warehouse integer := oltp.required_int(p_data,'warehouseId',1,2147483647);
    v_district integer := oltp.required_int(p_data,'districtId',1,10);
    threshold integer := oltp.required_int(p_data,'threshold',10,20);
    low_stock bigint;
BEGIN
    SELECT count(DISTINCT l.item_id) INTO low_stock
    FROM oltp.district d
    JOIN oltp.order_line l ON (l.warehouse_id,l.district_id)=(d.warehouse_id,d.id)
        AND l.order_id>=d.next_order_id-20 AND l.order_id<d.next_order_id
    JOIN oltp.stock s ON (s.warehouse_id,s.item_id)=(d.warehouse_id,l.item_id)
    WHERE (d.warehouse_id,d.id)=(v_warehouse,v_district) AND s.quantity<threshold;
    IF NOT EXISTS (SELECT FROM oltp.district WHERE (warehouse_id,id)=(v_warehouse,v_district)) THEN
        RAISE EXCEPTION 'Unbekannter Bezirk' USING ERRCODE='invalid_parameter_value';
    END IF;
    RETURN jsonb_build_object('warehouseId',v_warehouse,'districtId',v_district,'threshold',threshold,'lowStock',low_stock);
END
