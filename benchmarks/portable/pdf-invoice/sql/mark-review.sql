BEGIN
    RETURN p_data || jsonb_build_object('invoiceOutcome', 'needs-review', 'taxAccepted', false);
END
