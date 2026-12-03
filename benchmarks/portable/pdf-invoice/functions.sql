BEGIN;

CREATE FUNCTION invoice_bench.import_cii(
    p_request_key text, p_company_id bigint, p_profile invoice_bench.invoice_profile, p_xml bytea
) RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    existing invoice_bench.invoice%ROWTYPE;
    source_text text;
    document xml;
    header record;
    supplier_key bigint;
    invoice_key bigint;
    expected_guideline text;
    basis_total numeric;
    tax_total numeric;
BEGIN
    IF p_request_key IS NULL OR p_company_id IS NULL OR p_profile IS NULL OR p_xml IS NULL THEN
        RAISE EXCEPTION 'Request key, company, profile and XML are required' USING ERRCODE = '22023';
    END IF;

    SELECT * INTO existing FROM invoice_bench.invoice WHERE request_key = p_request_key;
    IF FOUND THEN
        IF (existing.company_id, existing.profile, existing.original_xml)
            IS DISTINCT FROM (p_company_id, p_profile, p_xml) THEN
            RAISE EXCEPTION 'Request key already identifies a different invoice' USING ERRCODE = '22023';
        END IF;
        RETURN existing.id;
    END IF;

    expected_guideline := CASE p_profile
        WHEN 'EN16931' THEN 'urn:cen.eu:en16931:2017'
        WHEN 'EXTENDED' THEN 'urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended'
    END;
    IF expected_guideline IS NULL THEN
        RAISE EXCEPTION 'Profile % is outside the supported booking fixture', p_profile USING ERRCODE = '22023';
    END IF;
    IF octet_length(p_xml) NOT BETWEEN 1 AND 10485760 THEN
        RAISE EXCEPTION 'XML must be between 1 byte and 10 MiB' USING ERRCODE = '22023';
    END IF;
    source_text := convert_from(p_xml, 'UTF8');
    IF strpos(source_text, '<!DOCTYPE') > 0 THEN
        RAISE EXCEPTION 'DTD declarations are unsupported' USING ERRCODE = '22023';
    END IF;
    document := XMLPARSE(DOCUMENT source_text);

    SELECT * INTO header
    FROM XMLTABLE(
        XMLNAMESPACES(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100' AS rsm,
            'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100' AS ram,
            'urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100' AS udt
        ),
        '/rsm:CrossIndustryInvoice' PASSING document
        COLUMNS
            guideline text PATH 'rsm:ExchangedDocumentContext/ram:GuidelineSpecifiedDocumentContextParameter/ram:ID',
            number text PATH 'rsm:ExchangedDocument/ram:ID',
            type_code text PATH 'rsm:ExchangedDocument/ram:TypeCode',
            issue_date text PATH 'rsm:ExchangedDocument/ram:IssueDateTime/udt:DateTimeString[@format="102"]',
            seller_name text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:Name',
            seller_vat text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:SpecifiedTaxRegistration/ram:ID[@schemeID="VA"]',
            seller_tax_number text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:SpecifiedTaxRegistration/ram:ID[@schemeID="FC"]',
            seller_country text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:PostalTradeAddress/ram:CountryID',
            buyer_name text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:Name',
            buyer_vat text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:SpecifiedTaxRegistration/ram:ID[@schemeID="VA"]',
            currency text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:InvoiceCurrencyCode',
            tax_currency text PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:TaxCurrencyCode',
            line_total invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:LineTotalAmount',
            net_total invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxBasisTotalAmount',
            vat_total invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount[not(@currencyID) or @currencyID="EUR"]',
            tax_total_count integer PATH 'count(rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TaxTotalAmount)',
            gross_total invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:GrandTotalAmount',
            paid invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:TotalPrepaidAmount' DEFAULT 0,
            rounding invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:RoundingAmount' DEFAULT 0,
            due invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:DuePayableAmount',
            allowance invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:AllowanceTotalAmount' DEFAULT 0,
            charge invoice_bench.cent_input PATH 'rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeSettlementHeaderMonetarySummation/ram:ChargeTotalAmount' DEFAULT 0,
            header_adjustments text PATH 'boolean(rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradeAllowanceCharge | rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:SpecifiedLogisticsServiceCharge)'
    );
    IF NOT FOUND OR header.guideline IS DISTINCT FROM expected_guideline THEN
        RAISE EXCEPTION 'XML is not a CII invoice in the expected % profile', p_profile USING ERRCODE = '22023';
    END IF;
    IF header.type_code IS DISTINCT FROM '380' OR header.currency IS DISTINCT FROM 'EUR'
       OR header.tax_currency IS NOT NULL OR header.tax_total_count <> 1 OR header.paid <> 0 OR header.rounding <> 0
       OR header.allowance <> 0 OR header.charge <> 0 OR header.header_adjustments = 'true' THEN
        RAISE EXCEPTION 'Invoice uses amounts or structures outside the booking fixture' USING ERRCODE = '22023';
    END IF;
    IF header.issue_date IS NULL OR header.issue_date !~ '^[0-9]{8}$' THEN
        RAISE EXCEPTION 'CII issue date must use format 102 (YYYYMMDD)' USING ERRCODE = '22023';
    END IF;

    IF header.seller_vat IS NOT NULL THEN
        SELECT s.id INTO supplier_key FROM invoice_bench.supplier s WHERE s.vat_id = header.seller_vat;
    ELSE
        SELECT s.id INTO supplier_key FROM invoice_bench.supplier s
        WHERE (s.tax_country, s.tax_number) = (header.seller_country, header.seller_tax_number);
    END IF;
    IF supplier_key IS NULL THEN
        RAISE EXCEPTION 'Invoice seller does not match a configured supplier' USING ERRCODE = '22023';
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM invoice_bench.company c WHERE c.id = p_company_id
          AND (header.buyer_vat = c.vat_id OR (header.buyer_vat IS NULL AND header.buyer_name = c.name))
    ) THEN
        RAISE EXCEPTION 'Invoice buyer does not match the booking company' USING ERRCODE = '22023';
    END IF;

    INSERT INTO invoice_bench.invoice (
        request_key, company_id, supplier_id, profile, guideline_id, original_xml, invoice_number, issue_date,
        invoice_type, currency, seller_name, buyer_name, buyer_vat_id,
        line_total, net_total, vat_total, gross_total, paid, rounding, due
    ) VALUES (
        p_request_key, p_company_id, supplier_key, p_profile, header.guideline, p_xml, header.number,
        make_date(substr(header.issue_date, 1, 4)::integer, substr(header.issue_date, 5, 2)::integer,
                  substr(header.issue_date, 7, 2)::integer),
        header.type_code, header.currency, header.seller_name, header.buyer_name, header.buyer_vat,
        header.line_total, header.net_total, header.vat_total, header.gross_total, header.paid, header.rounding, header.due
    ) ON CONFLICT (request_key) DO NOTHING RETURNING id INTO invoice_key;

    IF invoice_key IS NULL THEN
        SELECT * INTO STRICT existing FROM invoice_bench.invoice WHERE request_key = p_request_key;
        IF (existing.company_id, existing.profile, existing.original_xml)
            IS DISTINCT FROM (p_company_id, p_profile, p_xml) THEN
            RAISE EXCEPTION 'Request key already identifies a different invoice' USING ERRCODE = '22023';
        END IF;
        RETURN existing.id;
    END IF;

    INSERT INTO invoice_bench.invoice_line
        (invoice_id, line_id, item_name, quantity, unit_code, unit_price, price_basis, net_amount, tax_category, rate)
    SELECT invoice_key, x.line_id, x.item_name, x.quantity, x.unit_code, x.unit_price, x.price_basis, x.net_amount,
           CASE WHEN x.tax_type = 'VAT' AND x.unsupported = 'false' THEN x.tax_category END, CASE WHEN x.tax_category = 'E' THEN coalesce(x.rate, 0) ELSE x.rate END
    FROM XMLTABLE(
        XMLNAMESPACES(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100' AS rsm,
            'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100' AS ram
        ),
        '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem'
        PASSING document
        COLUMNS
            line_id text PATH 'ram:AssociatedDocumentLineDocument/ram:LineID',
            item_name text PATH 'ram:SpecifiedTradeProduct/ram:Name',
            quantity invoice_bench.calculation_input PATH 'ram:SpecifiedLineTradeDelivery/ram:BilledQuantity',
            unit_code text PATH 'ram:SpecifiedLineTradeDelivery/ram:BilledQuantity/@unitCode',
            unit_price invoice_bench.calculation_input PATH 'ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount',
            price_basis invoice_bench.calculation_input PATH 'ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:BasisQuantity' DEFAULT 1,
            net_amount invoice_bench.cent_input PATH 'ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount',
            tax_type text PATH 'ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:TypeCode',
            tax_category text PATH 'ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:CategoryCode',
            rate invoice_bench.rate_input PATH 'ram:SpecifiedLineTradeSettlement/ram:ApplicableTradeTax/ram:RateApplicablePercent',
            unsupported text PATH 'boolean(ram:IncludedSubordinateTradeLineItem | ram:AssociatedDocumentLineDocument/ram:ParentLineID | ram:AssociatedDocumentLineDocument/ram:LineStatusCode | ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeAllowanceCharge)'
    ) AS x;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice must contain at least one line' USING ERRCODE = '22023';
    END IF;

    INSERT INTO invoice_bench.invoice_tax_breakdown
        (invoice_id, tax_category, rate, basis_amount, vat_amount, exemption_reason, exemption_code)
    SELECT invoice_key, CASE WHEN x.tax_type = 'VAT' THEN x.tax_category END,
           CASE WHEN x.tax_category = 'E' THEN coalesce(x.rate, 0) ELSE x.rate END,
           x.basis, x.vat, x.exemption_reason, x.exemption_code
    FROM XMLTABLE(
        XMLNAMESPACES(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100' AS rsm,
            'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100' AS ram
        ),
        '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax'
        PASSING document
        COLUMNS
            tax_type text PATH 'ram:TypeCode',
            tax_category text PATH 'ram:CategoryCode',
            rate invoice_bench.rate_input PATH 'ram:RateApplicablePercent',
            basis invoice_bench.cent_input PATH 'ram:BasisAmount',
            vat invoice_bench.cent_input PATH 'ram:CalculatedAmount',
            exemption_reason text PATH 'ram:ExemptionReason',
            exemption_code text PATH 'ram:ExemptionReasonCode'
    ) AS x;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invoice must contain at least one tax breakdown' USING ERRCODE = '22023';
    END IF;

    SELECT sum(basis_amount), sum(vat_amount) INTO basis_total, tax_total
    FROM invoice_bench.invoice_tax_breakdown WHERE invoice_id = invoice_key;
    IF EXISTS (
        SELECT 1
        FROM (
            SELECT tax_category, rate, sum(net_amount) AS basis
            FROM invoice_bench.invoice_line WHERE invoice_id = invoice_key GROUP BY tax_category, rate
        ) AS calculated
        FULL JOIN (
            SELECT tax_category, rate, basis_amount
            FROM invoice_bench.invoice_tax_breakdown WHERE invoice_id = invoice_key
        ) AS declared USING (tax_category, rate)
        WHERE calculated.basis IS DISTINCT FROM declared.basis_amount
    ) OR basis_total IS DISTINCT FROM header.line_total OR tax_total IS DISTINCT FROM header.vat_total
       OR header.net_total <> header.line_total OR header.gross_total <> header.net_total + header.vat_total
       OR header.due <> header.gross_total OR header.gross_total <= 0 THEN
        RAISE EXCEPTION 'Declared invoice totals do not reconcile' USING ERRCODE = '23514';
    END IF;

    INSERT INTO invoice_bench.invoice_event (invoice_id, kind) VALUES (invoice_key, 'imported');
    RETURN invoice_key;
END;
$$;

CREATE FUNCTION invoice_bench.tax_group_problem(p_category text, p_reason text, p_code text)
RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE SET search_path = pg_catalog, pg_temp
RETURN CASE
    WHEN p_category = 'E' AND nullif(btrim(p_reason), '') IS NULL AND nullif(btrim(p_code), '') IS NULL THEN 'BR-E-10'
    WHEN p_category IN ('S', 'Z') AND (p_reason IS NOT NULL OR p_code IS NOT NULL)
        THEN CASE p_category WHEN 'S' THEN 'BR-S-10' ELSE 'BR-Z-10' END
END;

CREATE FUNCTION invoice_bench.check_tax_groups(p_invoice_id bigint)
RETURNS jsonb
LANGUAGE sql STABLE SET search_path = pg_catalog, pg_temp
RETURN (
    SELECT jsonb_build_object(
        'taxAccepted', count(*) > 0 AND count(g.problem) = 0,
        'taxGroups', coalesce(jsonb_agg(
            jsonb_build_object('category', g.tax_category, 'rate', g.rate, 'problem', g.problem)
            ORDER BY g.tax_category, g.rate
        ), '[]'::jsonb)
    )
    FROM (
        SELECT tax_category, rate,
               invoice_bench.tax_group_problem(tax_category, exemption_reason, exemption_code) AS problem
        FROM invoice_bench.invoice_tax_breakdown WHERE invoice_id = p_invoice_id
    ) g
);

CREATE FUNCTION invoice_bench.post_invoice(p_invoice_id bigint, p_rule_revision integer)
RETURNS bigint
LANGUAGE plpgsql SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    current_invoice invoice_bench.invoice%ROWTYPE;
    existing invoice_bench.journal_entry%ROWTYPE;
    entry_key bigint;
    matched_groups bigint;
    tax_groups bigint;
    payable_count bigint;
    debit_total numeric;
    credit_total numeric;
BEGIN
    SELECT * INTO STRICT current_invoice
    FROM invoice_bench.invoice WHERE id = p_invoice_id FOR UPDATE;
    IF current_invoice.status = 'posted' THEN
        SELECT * INTO STRICT existing FROM invoice_bench.journal_entry WHERE invoice_id = p_invoice_id;
        IF existing.rule_revision IS DISTINCT FROM p_rule_revision THEN
            RAISE EXCEPTION 'Invoice was posted with a different rule revision' USING ERRCODE = '22023';
        END IF;
        RETURN existing.id;
    END IF;

    IF EXISTS (
        SELECT 1 FROM invoice_bench.invoice_tax_breakdown t
        WHERE t.invoice_id = p_invoice_id
          AND invoice_bench.tax_group_problem(t.tax_category, t.exemption_reason, t.exemption_code) IS NOT NULL
    ) THEN
        RAISE EXCEPTION 'Invoice % failed VAT group checks', p_invoice_id USING ERRCODE = '23514';
    END IF;

    INSERT INTO invoice_bench.journal_entry (invoice_id, rule_revision, posting_date)
    VALUES (p_invoice_id, p_rule_revision, current_invoice.issue_date) RETURNING id INTO entry_key;

    -- Use a single rule snapshot to validate and write the whole batch of journal lines.
    WITH mapped AS MATERIALIZED (
        SELECT t.basis_amount, t.vat_amount, r.expense_id, r.input_vat_id, r.payable_id
        FROM invoice_bench.invoice_tax_breakdown t
        LEFT JOIN (
            SELECT p.*
            FROM invoice_bench.posting_rule p
            JOIN invoice_bench.account expense ON expense.id = p.expense_id AND expense.kind = 'expense'
            LEFT JOIN invoice_bench.account vat ON vat.id = p.input_vat_id AND vat.kind = 'input_vat'
            JOIN invoice_bench.account liability ON liability.id = p.payable_id AND liability.kind = 'payable'
            WHERE p.input_vat_id IS NULL OR vat.id IS NOT NULL
        ) r ON r.company_id = current_invoice.company_id AND r.revision = p_rule_revision
           AND r.tax_category = t.tax_category AND r.rate = t.rate
        WHERE t.invoice_id = p_invoice_id
    ), mapping AS (
        SELECT count(*) AS groups, count(payable_id) AS matched,
               count(DISTINCT payable_id) AS liabilities, min(payable_id) AS liability_account
        FROM mapped
    ), debits AS (
        SELECT v.account_id, sum(v.amount) AS debit
        FROM mapped m
        CROSS JOIN LATERAL (VALUES (m.expense_id, m.basis_amount), (m.input_vat_id, m.vat_amount)) v(account_id, amount)
        GROUP BY v.account_id HAVING sum(v.amount) > 0
    ), entries AS (
        SELECT account_id, NULL::bigint AS supplier_id, debit, 0::numeric AS credit FROM debits
        UNION ALL
        SELECT m.liability_account, current_invoice.supplier_id, 0, current_invoice.due FROM mapping m
    ), written AS (
        INSERT INTO invoice_bench.journal_line (entry_id, line_no, account_id, supplier_id, debit, credit)
        SELECT entry_key, (row_number() OVER (ORDER BY e.credit, e.account_id))::integer,
               e.account_id, e.supplier_id, e.debit, e.credit
        FROM entries e CROSS JOIN mapping m
        WHERE m.groups > 0 AND m.matched = m.groups AND m.liabilities = 1
        RETURNING debit, credit
    )
    SELECT m.groups, m.matched, m.liabilities, totals.debit, totals.credit
    INTO tax_groups, matched_groups, payable_count, debit_total, credit_total
    FROM mapping m
    CROSS JOIN (SELECT sum(debit) AS debit, sum(credit) AS credit FROM written) totals;

    IF tax_groups = 0 OR matched_groups <> tax_groups OR payable_count <> 1 THEN
        RAISE EXCEPTION 'Missing or inconsistent posting rules for invoice %', p_invoice_id USING ERRCODE = '23514';
    END IF;
    IF debit_total IS DISTINCT FROM current_invoice.gross_total OR debit_total IS DISTINCT FROM credit_total THEN
        RAISE EXCEPTION 'Unbalanced journal entry for invoice %', p_invoice_id USING ERRCODE = '23514';
    END IF;
    UPDATE invoice_bench.invoice SET status = 'posted' WHERE id = p_invoice_id;
    INSERT INTO invoice_bench.invoice_event (invoice_id, kind) VALUES (p_invoice_id, 'posted');
    RETURN entry_key;
END;
$$;


-- Produce scalar facts for the portable FEEL gateways. This step does not post or select a route.
CREATE FUNCTION invoice_bench.inspect_cii(p_xml bytea)
RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path = pg_catalog, pg_temp AS $$
DECLARE
    source_text text;
    document xml;
    facts record;
    valid_numbers boolean;
    large_numbers boolean;
    outside_win1252 boolean := false;
BEGIN
    IF p_xml IS NULL OR octet_length(p_xml) NOT BETWEEN 1 AND 10485760 THEN
        RAISE EXCEPTION 'XML must be between 1 byte and 10 MiB' USING ERRCODE = '22023';
    END IF;
    source_text := convert_from(p_xml, 'UTF8');
    IF strpos(source_text, '<!DOCTYPE') > 0 THEN
        RAISE EXCEPTION 'DTD declarations are unsupported' USING ERRCODE = '22023';
    END IF;
    document := XMLPARSE(DOCUMENT source_text);

    SELECT * INTO STRICT facts
    FROM XMLTABLE(
        XMLNAMESPACES(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100' AS rsm,
            'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100' AS ram
        ),
        '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction' PASSING document
        COLUMNS
            line_count integer PATH 'count(ram:IncludedSupplyChainTradeLineItem)',
            tax_count integer PATH 'count(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax)',
            rate_19 boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="S" and ram:RateApplicablePercent=19])',
            rate_7 boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="S" and ram:RateApplicablePercent=7])',
            has_e boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="E"])',
            has_z boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="Z"])',
            has_ae boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="AE"])',
            has_k boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="K"])',
            has_other_tax boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[not(ram:CategoryCode="S" or ram:CategoryCode="E" or ram:CategoryCode="Z" or ram:CategoryCode="AE" or ram:CategoryCode="K")])',
            all_e_reasons boolean PATH 'not(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="E" and normalize-space(ram:ExemptionReason)="" and normalize-space(ram:ExemptionReasonCode)=""])',
            has_zero_reason boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="Z" or ram:CategoryCode="S"][ram:ExemptionReason or ram:ExemptionReasonCode])',
            mentions_small_business boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:ApplicableTradeTax[ram:CategoryCode="E" and (contains(ram:ExemptionReason,"§ 19") or contains(ram:ExemptionReason,"Kleinunternehmer"))])',
            seller_country text PATH 'ram:ApplicableHeaderTradeAgreement/ram:SellerTradeParty/ram:PostalTradeAddress/ram:CountryID',
            buyer_country text PATH 'ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:PostalTradeAddress/ram:CountryID',
            buyer_vat text PATH 'ram:ApplicableHeaderTradeAgreement/ram:BuyerTradeParty/ram:SpecifiedTaxRegistration/ram:ID[@schemeID="VA"]',
            buyer_reference text PATH 'ram:ApplicableHeaderTradeAgreement/ram:BuyerReference',
            has_discount_marker boolean PATH 'boolean(ram:ApplicableHeaderTradeSettlement/ram:SpecifiedTradePaymentTerms/ram:Description[contains(.,"#SKONTO#")])',
            visible_text text PATH 'string(.)'
    );
    SELECT coalesce(bool_and(lexeme ~ '^[+-]?([0-9]+([.][0-9]*)?|[.][0-9]+)$'), false),
           coalesce(bool_or(lexeme ~ '^[+-]?[0-9]{4,}([.]|$)'), false)
    INTO valid_numbers, large_numbers
    FROM XMLTABLE(
        XMLNAMESPACES(
            'urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100' AS rsm,
            'urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100' AS ram
        ),
        '/rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:ChargeAmount |
         /rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeAgreement/ram:NetPriceProductTradePrice/ram:BasisQuantity |
         /rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeDelivery/ram:BilledQuantity |
         /rsm:CrossIndustryInvoice/rsm:SupplyChainTradeTransaction/ram:IncludedSupplyChainTradeLineItem/ram:SpecifiedLineTradeSettlement/ram:SpecifiedTradeSettlementLineMonetarySummation/ram:LineTotalAmount'
        PASSING document COLUMNS lexeme text PATH 'normalize-space(.)'
    );
    BEGIN
        PERFORM convert_to(facts.visible_text, 'WIN1252');
    EXCEPTION WHEN untranslatable_character THEN
        outside_win1252 := true;
    END;
    RETURN jsonb_build_object(
        'lineCount', facts.line_count, 'taxGroupCount', facts.tax_count,
        'hasRate19', facts.rate_19, 'hasRate7', facts.rate_7,
        'hasExempt', facts.has_e, 'hasZero', facts.has_z,
        'hasReverseCharge', facts.has_ae, 'hasIntraCommunity', facts.has_k,
        'hasOtherTax', facts.has_other_tax, 'exemptReasonsComplete', facts.all_e_reasons,
        'prohibitedExemptionReason', facts.has_zero_reason, 'smallBusinessMarker', facts.mentions_small_business,
        'sellerCountry', coalesce(facts.seller_country, ''), 'buyerCountry', coalesce(facts.buyer_country, ''),
        'austrianVatMatches', coalesce(regexp_replace(facts.buyer_vat,'[[:space:]]','','g') ~ '^ATU[0-9]{8}$', false),
        'routingReferenceMatches', coalesce(facts.buyer_reference ~ '^[0-9]{2,12}-[A-Za-z0-9]{0,30}-[0-9]{2}$', false),
        'hasDiscountMarker', facts.has_discount_marker, 'decimalSyntaxValid', valid_numbers,
        'hasLargeNumber', large_numbers, 'outsideWindows1252', outside_win1252
    );
END;
$$;

COMMIT;
