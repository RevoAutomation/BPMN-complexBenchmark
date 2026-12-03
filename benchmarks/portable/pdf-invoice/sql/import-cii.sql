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
END
