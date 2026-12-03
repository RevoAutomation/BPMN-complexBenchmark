DECLARE
    w integer := (p_data->>'warehouseId')::integer;
    d smallint := (p_data->>'districtId')::smallint;
    order_id bigint;
BEGIN
    UPDATE oltp.district SET next_order_id=next_order_id+1
    WHERE warehouse_id=w AND id=d RETURNING next_order_id-1 INTO STRICT order_id;
    INSERT INTO oltp.customer_order(warehouse_id,district_id,id,customer_id,created_at,line_count,all_local)
    VALUES(w,d,order_id,(p_data->>'customerId')::integer,clock_timestamp(),
           jsonb_array_length(p_data->'lines'),(p_data->>'allLocal')::boolean);
    INSERT INTO oltp.new_order(warehouse_id,district_id,order_id) VALUES(w,d,order_id);
    RETURN p_data || jsonb_build_object('orderId',order_id);
END
