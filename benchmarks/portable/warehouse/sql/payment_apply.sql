DECLARE
    w integer := (p_data->>'warehouseId')::integer;
    d integer := (p_data->>'districtId')::integer;
    cw integer := (p_data->>'customerWarehouseId')::integer;
    cd integer := (p_data->>'customerDistrictId')::integer;
    customer_id integer := (p_data->>'customerId')::integer;
    amount numeric := (p_data->>'amount')::numeric;
    warehouse_name text;
    district_name text;
    customer oltp.customer%ROWTYPE;
BEGIN
    UPDATE oltp.warehouse SET ytd=ytd+amount WHERE id=w RETURNING name INTO warehouse_name;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Das Zahlungslager fehlt.' USING ERRCODE='invalid_parameter_value';
    END IF;
    UPDATE oltp.district SET ytd=ytd+amount WHERE warehouse_id=w AND id=d RETURNING name INTO district_name;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Der Zahlungsbezirk fehlt.' USING ERRCODE='invalid_parameter_value';
    END IF;
    UPDATE oltp.customer SET balance=balance-amount,ytd_payment=ytd_payment+amount,payment_count=payment_count+1,
        data=CASE WHEN credit='BC' THEN left(concat_ws(' ',customer_id,cd,cw,d,w,amount) || ' | ' || data,500) ELSE data END
    WHERE (warehouse_id,district_id,id)=(cw,cd,customer_id) RETURNING * INTO STRICT customer;
    RETURN p_data || jsonb_build_object('warehouseName',warehouse_name,'districtName',district_name,
        'balance',customer.balance,'credit',customer.credit,'creditLimit',customer.credit_limit,
        'customerData',CASE WHEN customer.credit='BC' THEN left(customer.data,200) END);
END
