DECLARE
    checks jsonb;
BEGIN
    checks := invoice_bench.check_tax_groups((p_data->>'invoiceId')::bigint);
    RETURN p_data || checks || jsonb_build_object(
        'invoiceOutcome', CASE WHEN (checks->>'taxAccepted')::boolean THEN 'validated' ELSE 'rejected' END
    );
END
