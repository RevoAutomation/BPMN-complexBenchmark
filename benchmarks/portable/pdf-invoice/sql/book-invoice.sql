DECLARE
    journal_key bigint;
BEGIN
    journal_key := invoice_bench.post_invoice(
        (p_data->>'invoiceId')::bigint, (p_data->>'ruleRevision')::integer
    );
    RETURN p_data || jsonb_build_object('journalEntryId', journal_key, 'invoiceOutcome', 'posted');
END
