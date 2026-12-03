BEGIN
    RETURN p_data || jsonb_build_object('invoiceOutcome', 'rejected', 'taxAccepted', false);
END
