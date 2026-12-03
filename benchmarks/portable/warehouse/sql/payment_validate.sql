DECLARE
    amount numeric;
BEGIN
    IF jsonb_typeof(p_data->'amount')='number' THEN amount := (p_data->>'amount')::numeric; END IF;
    IF amount IS NULL OR amount NOT BETWEEN 1 AND 5000 OR amount<>round(amount,2) THEN
        RAISE EXCEPTION 'amount muss zwischen 1 und 5000 liegen und höchstens zwei Nachkommastellen haben.'
            USING ERRCODE='invalid_parameter_value';
    END IF;
    RETURN p_data;
END
