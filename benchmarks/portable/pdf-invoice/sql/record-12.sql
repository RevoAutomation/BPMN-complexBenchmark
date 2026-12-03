BEGIN
    RETURN p_data || jsonb_build_object('matchedChecks', (p_data->'matchedChecks') || to_jsonb('12'::text));
END
