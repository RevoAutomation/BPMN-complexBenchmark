DECLARE payment_id bigint;
BEGIN
    INSERT INTO oltp.payment_history(warehouse_id,district_id,customer_warehouse_id,customer_district_id,
                                     customer_id,paid_at,amount,data)
    VALUES((p_data->>'warehouseId')::integer,(p_data->>'districtId')::integer,
           (p_data->>'customerWarehouseId')::integer,(p_data->>'customerDistrictId')::integer,
           (p_data->>'customerId')::integer,clock_timestamp(),(p_data->>'amount')::numeric,
           (p_data->>'warehouseName') || '    ' || (p_data->>'districtName'))
    RETURNING id INTO payment_id;
    RETURN p_data || jsonb_build_object('paymentId',payment_id);
END
