DECLARE
    w integer := (p_data->>'warehouseId')::integer;
    d smallint := (p_data->>'districtId')::smallint;
    order_id bigint := (p_data->>'orderId')::bigint;
    entry record;
    article oltp.item%ROWTYPE;
    inventory oltp.stock%ROWTYPE;
    line_amount numeric;
    subtotal numeric := 0;
    results jsonb := '[]'::jsonb;
BEGIN
    -- Alle gültigen Bestandszeilen in gleicher Reihenfolge sperren, auch bei Lieferungen zwischen Lagern.
    PERFORM 1 FROM oltp.stock s
    JOIN (SELECT DISTINCT l."supplyWarehouseId",l."itemId"
          FROM jsonb_to_recordset(p_data->'lines') AS l("supplyWarehouseId" integer,"itemId" integer)) wanted
        ON (s.warehouse_id,s.item_id)=(wanted."supplyWarehouseId",wanted."itemId")
    ORDER BY s.warehouse_id,s.item_id FOR UPDATE OF s;
    FOR entry IN SELECT *
        FROM ROWS FROM (jsonb_to_recordset(p_data->'lines') AS ("itemId" integer,"supplyWarehouseId" integer,quantity integer))
        WITH ORDINALITY AS l(item_id,supply_warehouse_id,quantity,position)
        ORDER BY position
    LOOP
        SELECT * INTO article FROM oltp.item WHERE id=entry.item_id;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Artikel % ist ungültig. Die Bestellung wurde zurückgerollt.',entry.item_id USING ERRCODE='P2001';
        END IF;
        UPDATE oltp.stock
        SET quantity=CASE WHEN quantity>=entry.quantity+10 THEN quantity-entry.quantity ELSE quantity+91-entry.quantity END,
            ytd=ytd+entry.quantity,order_count=order_count+1,
            remote_count=remote_count+(warehouse_id<>w)::integer
        WHERE warehouse_id=entry.supply_warehouse_id AND item_id=entry.item_id
        RETURNING * INTO inventory;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Bestand für Artikel % in Lager % fehlt.',entry.item_id,entry.supply_warehouse_id
                USING ERRCODE='invalid_parameter_value';
        END IF;
        line_amount := article.price*entry.quantity;
        subtotal := subtotal+line_amount;
        INSERT INTO oltp.order_line(warehouse_id,district_id,order_id,position,supply_warehouse_id,item_id,quantity,amount,district_info)
        VALUES(w,d,order_id,entry.position,entry.supply_warehouse_id,entry.item_id,entry.quantity,line_amount,inventory.district_info[d]);
        results := results || jsonb_build_array(jsonb_build_object('position',entry.position,'itemId',entry.item_id,
            'supplyWarehouseId',entry.supply_warehouse_id,'itemName',article.name,'quantity',entry.quantity,
            'stockQuantity',inventory.quantity,'amount',line_amount,
            'brand',CASE WHEN strpos(article.data,'ORIGINAL')>0 AND strpos(inventory.data,'ORIGINAL')>0 THEN 'B' ELSE 'G' END));
    END LOOP;
    RETURN (p_data-'lines') || jsonb_build_object('lines',results,'subtotal',subtotal,
        'total',round(subtotal*(1-(p_data->>'discount')::numeric)*
            (1+(p_data->>'warehouseTax')::numeric+(p_data->>'districtTax')::numeric),2));
END
