BEGIN;
SET LOCAL standard_conforming_strings=on;
CREATE SCHEMA IF NOT EXISTS workflow_bench;
REVOKE ALL ON SCHEMA workflow_bench FROM PUBLIC;
CREATE TABLE IF NOT EXISTS workflow_bench.operation_receipt (
    operation text NOT NULL,
    request_id text NOT NULL CHECK (length(request_id) BETWEEN 1 AND 256),
    input jsonb NOT NULL,
    result jsonb,
    PRIMARY KEY (operation, request_id)
);
REVOKE ALL ON workflow_bench.operation_receipt FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s1(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s1(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s2(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0_s2(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_5d0cab53f973b010ca188665_op0',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_5d0cab53f973b010ca188665_op0' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    BEGIN
    data := workflow_bench.p_5d0cab53f973b010ca188665_op0_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op0_s1(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op0_s2(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    EXCEPTION
    WHEN SQLSTATE 'P2001' THEN
        data := jsonb_build_object('outcome','invalid_item');
    END;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_5d0cab53f973b010ca188665_op0' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op0(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    amount numeric;
BEGIN
    IF jsonb_typeof(p_data->'amount')='number' THEN amount := (p_data->>'amount')::numeric; END IF;
    IF amount IS NULL OR amount NOT BETWEEN 1 AND 5000 OR amount<>round(amount,2) THEN
        RAISE EXCEPTION 'amount muss zwischen 1 und 5000 liegen und höchstens zwei Nachkommastellen haben.'
            USING ERRCODE='invalid_parameter_value';
    END IF;
    RETURN p_data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s1(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s1(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s2(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s2(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s3(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1_s3(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_5d0cab53f973b010ca188665_op1',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_5d0cab53f973b010ca188665_op1' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op1_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op1_s1(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op1_s2(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op1_s3(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_5d0cab53f973b010ca188665_op1' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op1(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2_s1(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    warehouse integer := (p_data->>'customerWarehouseId')::integer;
    district integer := (p_data->>'customerDistrictId')::integer;
    buyer integer := (p_data->>'customerId')::integer;
    result jsonb;
BEGIN
    SELECT jsonb_build_object('balance',c.balance,'orderId',o.id,'createdAt',o.created_at,'carrierId',o.carrier_id,
        'lines',coalesce((
            SELECT jsonb_agg(jsonb_build_object('itemId',l.item_id,'supplyWarehouseId',l.supply_warehouse_id,
                       'quantity',l.quantity,'amount',l.amount,'deliveredAt',l.delivered_at) ORDER BY l.position)
            FROM oltp.order_line l WHERE (l.warehouse_id,l.district_id,l.order_id)=(warehouse,district,o.id)
        ),'[]'::jsonb))
    INTO STRICT result
    FROM oltp.customer c
    LEFT JOIN LATERAL (
        SELECT o.* FROM oltp.customer_order o
        WHERE (o.warehouse_id,o.district_id,o.customer_id)=(warehouse,district,buyer)
        ORDER BY o.id DESC LIMIT 1
    ) o ON true
    WHERE (c.warehouse_id,c.district_id,c.id)=(warehouse,district,buyer);
    RETURN p_data || result;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2_s1(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_5d0cab53f973b010ca188665_op2',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_5d0cab53f973b010ca188665_op2' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op2_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op2_s1(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_5d0cab53f973b010ca188665_op2' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op2(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op3_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op3_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op3(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_5d0cab53f973b010ca188665_op3',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_5d0cab53f973b010ca188665_op3' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op3_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_5d0cab53f973b010ca188665_op3' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op3(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op4_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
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
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op4_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op4(p_data jsonb,p_request text) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    data jsonb := p_data - 'outcome';
    stored_input jsonb;
    stored_result jsonb;
BEGIN
    IF jsonb_typeof(p_data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'Expected a JSON object' USING ERRCODE='invalid_parameter_value';
    END IF;
    IF p_request IS NOT NULL THEN
        INSERT INTO workflow_bench.operation_receipt(operation,request_id,input)
        VALUES ('p_5d0cab53f973b010ca188665_op4',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_5d0cab53f973b010ca188665_op4' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_5d0cab53f973b010ca188665_op4_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_5d0cab53f973b010ca188665_op4' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_5d0cab53f973b010ca188665_op4(jsonb,text) FROM PUBLIC;

COMMIT;
