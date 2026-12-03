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

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op0_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    payload bytea;
BEGIN
    SELECT xml_bytes INTO STRICT payload
    FROM invoice_bench.source_document WHERE id = (p_data->>'documentId')::bigint;
    RETURN p_data || invoice_bench.inspect_cii(payload) || jsonb_build_object('matchedChecks', '[]'::jsonb);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op0_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op0(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op0',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op0' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op0_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op0' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op0(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op1_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('01'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op1_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op1(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op1',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op1' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op1_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op1' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op1(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op2_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('02'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op2_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op2(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op2',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op2' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op2_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op2' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op2(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op3_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('03'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op3_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op3(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op3',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op3' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op3_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op3' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op3(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op4_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('04'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op4_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op4(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op4',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op4' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op4_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op4' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op4(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op5_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('05'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op5_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op5(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op5',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op5' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op5_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op5' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op5(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op6_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('06'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op6_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op6(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op6',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op6' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op6_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op6' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op6(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op7_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('07'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op7_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op7(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op7',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op7' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op7_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op7' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op7(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op8_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('08'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op8_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op8(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op8',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op8' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op8_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op8' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op8(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op9_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('09'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op9_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op9(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op9',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op9' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op9_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op9' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op9(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op10_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('10'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op10_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op10(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op10',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op10' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op10_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op10' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op10(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op11_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('11'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op11_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op11(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op11',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op11' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op11_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op11' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op11(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op12_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('12'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op12_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op12(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op12',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op12' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op12_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op12' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op12(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op13_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('13'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op13_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op13(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op13',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op13' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op13_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op13' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op13(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op14_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('14'::text));
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op14_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op14(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op14',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op14' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op14_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op14' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op14(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op15_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('invoiceOutcome', 'rejected', 'taxAccepted', false);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op15_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op15(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op15',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op15' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op15_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op15' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op15(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op16_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
BEGIN
    RETURN p_data || jsonb_build_object('invoiceOutcome', 'needs-review', 'taxAccepted', false);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op16_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op16(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op16',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op16' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op16_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op16' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op16(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op17_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    payload bytea;
    invoice_key bigint;
BEGIN
    SELECT xml_bytes INTO STRICT payload
    FROM invoice_bench.source_document WHERE id = (p_data->>'documentId')::bigint;
    invoice_key := invoice_bench.import_cii(
        p_data->>'invoiceRequestKey', (p_data->>'companyId')::bigint,
        (p_data->>'profile')::invoice_bench.invoice_profile, payload
    );
    RETURN p_data || jsonb_build_object('invoiceId', invoice_key);
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op17_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op17(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op17',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op17' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op17_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op17' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op17(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op18_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    checks jsonb;
BEGIN
    checks := invoice_bench.check_tax_groups((p_data->>'invoiceId')::bigint);
    RETURN p_data || checks || jsonb_build_object(
        'invoiceOutcome', CASE WHEN (checks->>'taxAccepted')::boolean THEN 'validated' ELSE 'rejected' END
    );
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op18_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op18(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op18',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op18' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op18_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op18' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op18(jsonb,text) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op19_s0(p_data jsonb) RETURNS jsonb
LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $benchmark$
DECLARE
    journal_key bigint;
BEGIN
    journal_key := invoice_bench.post_invoice(
        (p_data->>'invoiceId')::bigint, (p_data->>'ruleRevision')::integer
    );
    RETURN p_data || jsonb_build_object('journalEntryId', journal_key, 'invoiceOutcome', 'posted');
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op19_s0(jsonb) FROM PUBLIC;

CREATE OR REPLACE FUNCTION workflow_bench.p_b6726da805263170d7835548_op19(p_data jsonb,p_request text) RETURNS jsonb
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
        VALUES ('p_b6726da805263170d7835548_op19',p_request,p_data) ON CONFLICT DO NOTHING;
        IF NOT FOUND THEN
            SELECT input,result INTO STRICT stored_input,stored_result FROM workflow_bench.operation_receipt
            WHERE operation='p_b6726da805263170d7835548_op19' AND request_id=p_request;
            IF stored_input IS DISTINCT FROM p_data THEN
                RAISE EXCEPTION 'Request ID has already been used with different input' USING ERRCODE='invalid_parameter_value';
            END IF;
            RETURN stored_result;
        END IF;
    END IF;
    data := workflow_bench.p_b6726da805263170d7835548_op19_s0(data);
    IF jsonb_typeof(data) IS DISTINCT FROM 'object' THEN
        RAISE EXCEPTION 'An SQL step must return a JSON object';
    END IF;
    data := jsonb_build_object('outcome','ok') || data;
    IF p_request IS NOT NULL THEN
        UPDATE workflow_bench.operation_receipt SET result=data WHERE operation='p_b6726da805263170d7835548_op19' AND request_id=p_request;
    END IF;
    RETURN data;
END;
$benchmark$;
REVOKE EXECUTE ON FUNCTION workflow_bench.p_b6726da805263170d7835548_op19(jsonb,text) FROM PUBLIC;

COMMIT;
