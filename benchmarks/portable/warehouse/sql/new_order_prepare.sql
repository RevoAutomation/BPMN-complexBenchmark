DECLARE
    w integer := oltp.required_int(p_data,'warehouseId',1,2147483647);
    d integer := oltp.required_int(p_data,'districtId',1,10);
    customer_id integer := oltp.required_int(p_data,'customerId',1,3000);
    line jsonb;
    lines jsonb := '[]'::jsonb;
    item_id integer;
    supply_id integer;
    quantity integer;
    all_local boolean := true;
    selection record;
BEGIN
    IF jsonb_typeof(p_data->'lines') IS DISTINCT FROM 'array' THEN
        RAISE EXCEPTION 'lines muss ein Array sein.' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF jsonb_array_length(p_data->'lines') NOT BETWEEN 5 AND 15 THEN
        RAISE EXCEPTION 'Eine Bestellung benötigt 5 bis 15 Positionen.' USING ERRCODE='invalid_parameter_value';
    END IF;
    FOR line IN SELECT value FROM jsonb_array_elements(p_data->'lines') LOOP
        item_id := oltp.required_int(line,'itemId',1,100001);
        supply_id := oltp.required_int(line,'supplyWarehouseId',1,2147483647);
        quantity := oltp.required_int(line,'quantity',1,10);
        all_local := all_local AND supply_id=w;
        lines := lines || jsonb_build_array(jsonb_build_object('itemId',item_id,'supplyWarehouseId',supply_id,'quantity',quantity));
    END LOOP;
    SELECT wh.tax AS warehouse_tax,di.tax AS district_tax,c.discount,c.last_name,c.credit
    INTO selection
    FROM oltp.warehouse wh JOIN oltp.district di ON di.warehouse_id=wh.id
    JOIN oltp.customer c ON (c.warehouse_id,c.district_id)=(di.warehouse_id,di.id)
    WHERE wh.id=w AND di.id=d AND c.id=customer_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Lager, Bezirk oder Kunde fehlt.' USING ERRCODE='invalid_parameter_value';
    END IF;
    RETURN jsonb_build_object('warehouseId',w,'districtId',d,'customerId',customer_id,
        'customerLastName',selection.last_name,'credit',selection.credit,'discount',selection.discount,
        'warehouseTax',selection.warehouse_tax,'districtTax',selection.district_tax,'allLocal',all_local,'lines',lines);
END
