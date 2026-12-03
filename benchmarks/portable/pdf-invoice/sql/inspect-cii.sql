DECLARE
    payload bytea;
BEGIN
    SELECT xml_bytes INTO STRICT payload
    FROM invoice_bench.source_document WHERE id = (p_data->>'documentId')::bigint;
    RETURN p_data || invoice_bench.inspect_cii(payload) || jsonb_build_object('matchedChecks', '[]'::jsonb);
END
