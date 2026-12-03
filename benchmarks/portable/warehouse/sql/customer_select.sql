DECLARE
    w integer := oltp.required_int(p_data,'warehouseId',1,2147483647);
    d integer := oltp.required_int(p_data,'districtId',1,10);
    cw integer := w;
    cd integer := d;
    customer_id integer;
    requested_last_name text;
    customer oltp.customer%ROWTYPE;
BEGIN
    IF p_data ? 'customerWarehouseId' OR p_data ? 'customerDistrictId' THEN
        cw := oltp.required_int(p_data,'customerWarehouseId',1,2147483647);
        cd := oltp.required_int(p_data,'customerDistrictId',1,10);
    END IF;
    IF (p_data ? 'customerId')=(p_data ? 'customerLastName') THEN
        RAISE EXCEPTION 'Gib entweder customerId oder customerLastName an.' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_data ? 'customerId' THEN
        customer_id := oltp.required_int(p_data,'customerId',1,3000);
        SELECT * INTO customer FROM oltp.customer c
        WHERE (c.warehouse_id,c.district_id,c.id)=(cw,cd,customer_id);
    ELSE
        requested_last_name := p_data->>'customerLastName';
        IF jsonb_typeof(p_data->'customerLastName') IS DISTINCT FROM 'string' OR length(requested_last_name) NOT BETWEEN 1 AND 32 THEN
            RAISE EXCEPTION 'customerLastName muss ein Nachname sein.' USING ERRCODE='invalid_parameter_value';
        END IF;
        SELECT c.* INTO customer
        FROM oltp.customer c
        JOIN (
            SELECT candidate.id,row_number() OVER (ORDER BY candidate.first_name,candidate.id) AS position,count(*) OVER () AS total
            FROM oltp.customer candidate
            WHERE (candidate.warehouse_id,candidate.district_id,candidate.last_name)=(cw,cd,requested_last_name)
        ) matches ON matches.id=c.id
        WHERE (c.warehouse_id,c.district_id)=(cw,cd) AND matches.position=(matches.total+1)/2;
    END IF;
    IF NOT FOUND THEN RAISE EXCEPTION 'Der Zahlungskunde fehlt.' USING ERRCODE='invalid_parameter_value'; END IF;
    RETURN p_data || jsonb_build_object('warehouseId',w,'districtId',d,'customerWarehouseId',cw,'customerDistrictId',cd,
        'customerId',customer.id,'customerFirstName',customer.first_name,'customerLastName',customer.last_name);
END
