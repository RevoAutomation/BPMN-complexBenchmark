BEGIN;

INSERT INTO invoice_bench.company (name, vat_id) VALUES ('Fixture Buyer', 'DE222222222');
INSERT INTO invoice_bench.supplier (name, vat_id, tax_country, tax_number)
VALUES ('Fixture Seller', 'DE111111111', 'DE', '25/123/45678');

INSERT INTO invoice_bench.account (company_id, code, kind)
SELECT c.id, v.code, v.kind FROM invoice_bench.company c
CROSS JOIN (VALUES ('6000','expense'), ('1576','input_vat'), ('1571','input_vat'), ('1600','payable')) v(code, kind)
WHERE c.vat_id = 'DE222222222';

INSERT INTO invoice_bench.posting_rule (company_id, revision, tax_category, rate, expense_id, input_vat_id, payable_id)
SELECT expense.company_id, 1, 'S', v.rate, expense.id, vat.id, liability.id
FROM (VALUES (19,'1576'), (7,'1571')) v(rate, code)
JOIN invoice_bench.account expense ON expense.code = '6000'
JOIN invoice_bench.account vat ON vat.company_id = expense.company_id AND vat.code = v.code
JOIN invoice_bench.account liability ON liability.company_id = expense.company_id AND liability.code = '1600'
JOIN invoice_bench.company c ON c.id = expense.company_id AND c.vat_id = 'DE222222222';

INSERT INTO invoice_bench.posting_rule (company_id, revision, tax_category, rate, expense_id, input_vat_id, payable_id)
SELECT expense.company_id, 1, v.category, 0, expense.id, NULL, liability.id
FROM (VALUES ('E'), ('Z')) v(category)
JOIN invoice_bench.account expense ON expense.code = '6000'
JOIN invoice_bench.account liability ON liability.company_id = expense.company_id AND liability.code = '1600'
JOIN invoice_bench.company c ON c.id = expense.company_id AND c.vat_id = 'DE222222222';

DO $test$
DECLARE
    buyer bigint;
    xml_text text;
    variant_xml text;
    exemption_xml text;
    invoice_key bigint;
    journal_key bigint;
    extended_key bigint;
    results jsonb;
BEGIN
    SELECT id INTO STRICT buyer FROM invoice_bench.company WHERE vat_id = 'DE222222222';

    -- Alternate prefixes intentionally differ from the XMLTABLE namespace aliases.
    xml_text := $xml$<?xml version="1.0" encoding="UTF-8"?>
<i:CrossIndustryInvoice xmlns:i="urn:un:unece:uncefact:data:standard:CrossIndustryInvoice:100"
    xmlns:b="urn:un:unece:uncefact:data:standard:ReusableAggregateBusinessInformationEntity:100"
    xmlns:t="urn:un:unece:uncefact:data:standard:UnqualifiedDataType:100">
  <i:ExchangedDocumentContext><b:GuidelineSpecifiedDocumentContextParameter>
    <b:ID>urn:cen.eu:en16931:2017</b:ID>
  </b:GuidelineSpecifiedDocumentContextParameter></i:ExchangedDocumentContext>
  <i:ExchangedDocument><b:ID>TEST-001</b:ID><b:TypeCode>380</b:TypeCode>
    <b:IssueDateTime><t:DateTimeString format="102">20261130</t:DateTimeString></b:IssueDateTime>
  </i:ExchangedDocument>
  <i:SupplyChainTradeTransaction>
    %s
    <b:ApplicableHeaderTradeAgreement>
      <b:SellerTradeParty><b:Name>Fixture Seller</b:Name><b:SpecifiedTaxRegistration><b:ID schemeID="VA">DE111111111</b:ID></b:SpecifiedTaxRegistration></b:SellerTradeParty>
      <b:BuyerTradeParty><b:Name>Fixture Buyer</b:Name><b:SpecifiedTaxRegistration><b:ID schemeID="VA">DE222222222</b:ID></b:SpecifiedTaxRegistration></b:BuyerTradeParty>
    </b:ApplicableHeaderTradeAgreement>
    <b:ApplicableHeaderTradeDelivery/>
    <b:ApplicableHeaderTradeSettlement><b:InvoiceCurrencyCode>EUR</b:InvoiceCurrencyCode>
      <b:ApplicableTradeTax><b:CalculatedAmount>19.00</b:CalculatedAmount><b:TypeCode>VAT</b:TypeCode><b:BasisAmount>100.00</b:BasisAmount><b:CategoryCode>S</b:CategoryCode><b:RateApplicablePercent>19</b:RateApplicablePercent></b:ApplicableTradeTax>
      <b:ApplicableTradeTax><b:CalculatedAmount>7.00</b:CalculatedAmount><b:TypeCode>VAT</b:TypeCode><b:BasisAmount>100.00</b:BasisAmount><b:CategoryCode>S</b:CategoryCode><b:RateApplicablePercent>7</b:RateApplicablePercent></b:ApplicableTradeTax>
      <b:SpecifiedTradeSettlementHeaderMonetarySummation>
        <b:LineTotalAmount>200.00</b:LineTotalAmount><b:TaxBasisTotalAmount>200.00</b:TaxBasisTotalAmount>
        <b:TaxTotalAmount currencyID="EUR">26.00</b:TaxTotalAmount><b:GrandTotalAmount>226.00</b:GrandTotalAmount>
        <b:DuePayableAmount>226.00</b:DuePayableAmount>
      </b:SpecifiedTradeSettlementHeaderMonetarySummation>
    </b:ApplicableHeaderTradeSettlement>
  </i:SupplyChainTradeTransaction>
</i:CrossIndustryInvoice>$xml$;

    SELECT format(xml_text, string_agg(format(
      $line$<b:IncludedSupplyChainTradeLineItem>
        <b:AssociatedDocumentLineDocument><b:LineID>%s</b:LineID></b:AssociatedDocumentLineDocument>
        <b:SpecifiedTradeProduct><b:Name>Article %s</b:Name></b:SpecifiedTradeProduct>
        <b:SpecifiedLineTradeAgreement><b:NetPriceProductTradePrice><b:ChargeAmount>%s</b:ChargeAmount>
          <b:BasisQuantity unitCode="H87">%s</b:BasisQuantity>
        </b:NetPriceProductTradePrice></b:SpecifiedLineTradeAgreement>
        <b:SpecifiedLineTradeDelivery><b:BilledQuantity unitCode="H87">%s</b:BilledQuantity></b:SpecifiedLineTradeDelivery>
        <b:SpecifiedLineTradeSettlement><b:ApplicableTradeTax><b:TypeCode>VAT</b:TypeCode><b:CategoryCode>S</b:CategoryCode>
          <b:RateApplicablePercent>%s</b:RateApplicablePercent></b:ApplicableTradeTax>
          <b:SpecifiedTradeSettlementLineMonetarySummation><b:LineTotalAmount>%s</b:LineTotalAmount></b:SpecifiedTradeSettlementLineMonetarySummation>
        </b:SpecifiedLineTradeSettlement>
      </b:IncludedSupplyChainTradeLineItem>$line$, number, number, price, basis, quantity, rate, net), E'\n' ORDER BY number))
    INTO xml_text
    FROM (VALUES (1,60,1,1,19,60), (2,200,10,2,19,40), (3,100,1,1,7,100)) rows(number, price, basis, quantity, rate, net);

    invoice_key := invoice_bench.import_cii('fixture-1', buyer, 'EN16931', convert_to(xml_text,'UTF8'));
    IF invoice_key IS DISTINCT FROM invoice_bench.import_cii('fixture-1', buyer, 'EN16931', convert_to(xml_text,'UTF8')) THEN
        RAISE EXCEPTION 'Import replay returned a different invoice';
    END IF;
    IF (SELECT count(*) FROM invoice_bench.invoice_line WHERE invoice_id = invoice_key) <> 3
       OR (SELECT original_xml FROM invoice_bench.invoice WHERE id = invoice_key) IS DISTINCT FROM convert_to(xml_text,'UTF8') THEN
        RAISE EXCEPTION 'Unexpected imported lines or XML';
    END IF;

    BEGIN
        PERFORM invoice_bench.post_invoice(invoice_key, 999);
        RAISE EXCEPTION 'Expected missing posting rule to be rejected';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM invoice_bench.journal_entry WHERE invoice_id = invoice_key) THEN
        RAISE EXCEPTION 'Failed posting left an entry';
    END IF;

    journal_key := invoice_bench.post_invoice(invoice_key, 1);
    IF journal_key IS DISTINCT FROM invoice_bench.post_invoice(invoice_key, 1) THEN
        RAISE EXCEPTION 'Posting replay returned a different journal entry';
    END IF;
    SELECT jsonb_object_agg(a.code, jsonb_build_array(l.debit,l.credit))
    INTO results FROM invoice_bench.journal_line l JOIN invoice_bench.account a ON a.id=l.account_id
    WHERE l.entry_id = journal_key;
    IF results IS DISTINCT FROM '{"6000":[200,0],"1576":[19,0],"1571":[7,0],"1600":[0,226]}'::jsonb
       OR (SELECT count(*) FROM invoice_bench.invoice_event WHERE invoice_id = invoice_key) <> 2
       OR (SELECT status FROM invoice_bench.invoice WHERE id = invoice_key) IS DISTINCT FROM 'posted' THEN
        RAISE EXCEPTION 'Unexpected posting or event log: %', results;
    END IF;

    extended_key := invoice_bench.import_cii('fixture-extended', buyer, 'EXTENDED', convert_to(
        replace(replace(xml_text, 'TEST-001', 'TEST-EXT'),
          'urn:cen.eu:en16931:2017', 'urn:cen.eu:en16931:2017#conformant#urn:factur-x.eu:1p0:extended'), 'UTF8'));
    PERFORM invoice_bench.post_invoice(extended_key, 1);

    BEGIN
        PERFORM invoice_bench.import_cii('fixture-bad', buyer, 'EN16931',
            convert_to(replace(replace(xml_text, 'TEST-001', 'TEST-BAD'), '226.00', '225.00'),'UTF8'));
        RAISE EXCEPTION 'Expected inconsistent totals to be rejected';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        PERFORM invoice_bench.import_cii('fixture-precision', buyer, 'EN16931',
            convert_to(replace(replace(xml_text, 'TEST-001', 'TEST-PREC'), '226.00', '226.001'),'UTF8'));
        RAISE EXCEPTION 'Expected excess precision to be rejected';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        PERFORM invoice_bench.import_cii('fixture-other-key', buyer, 'EN16931', convert_to(xml_text,'UTF8'));
        RAISE EXCEPTION 'Expected a duplicate invoice number to be rejected';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        PERFORM invoice_bench.import_cii('fixture-1', buyer, 'EN16931',
            convert_to(replace(xml_text, 'TEST-001', 'TEST-OTHER'),'UTF8'));
        RAISE EXCEPTION 'Expected changed replay input to be rejected';
    EXCEPTION WHEN invalid_parameter_value THEN NULL;
    END;
    variant_xml := regexp_replace(xml_text,
        '<b:CategoryCode>S</b:CategoryCode>[[:space:]]*<b:RateApplicablePercent>19</b:RateApplicablePercent>',
        '<b:CategoryCode>Z</b:CategoryCode><b:RateApplicablePercent>0</b:RateApplicablePercent>', 'g');
    variant_xml := replace(replace(replace(replace(variant_xml, 'TEST-001', 'TEST-MIXED'),
        '226.00', '207.00'), '26.00', '7.00'), '19.00', '0.00');
    invoice_key := invoice_bench.import_cii('fixture-mixed', buyer, 'EN16931', convert_to(variant_xml,'UTF8'));
    IF invoice_bench.check_tax_groups(invoice_key)->>'taxAccepted' IS DISTINCT FROM 'true' THEN
        RAISE EXCEPTION 'S/Z should pass tax checks';
    END IF;
    journal_key := invoice_bench.post_invoice(invoice_key, 1);
    SELECT jsonb_object_agg(a.code, jsonb_build_array(l.debit,l.credit))
    INTO results FROM invoice_bench.journal_line l JOIN invoice_bench.account a ON a.id=l.account_id
    WHERE l.entry_id = journal_key;
    IF results IS DISTINCT FROM '{"6000":[200,0],"1571":[7,0],"1600":[0,207]}'::jsonb THEN
        RAISE EXCEPTION 'Unexpected S/Z posting: %', results;
    END IF;

    variant_xml := replace(replace(variant_xml, 'TEST-MIXED', 'TEST-EXEMPT'), '<b:CategoryCode>Z', '<b:CategoryCode>E');
    variant_xml := replace(variant_xml,
        '<b:SpecifiedTaxRegistration><b:ID schemeID="VA">DE111111111</b:ID></b:SpecifiedTaxRegistration>',
        '<b:PostalTradeAddress><b:CountryID>DE</b:CountryID></b:PostalTradeAddress><b:SpecifiedTaxRegistration><b:ID schemeID="FC">25/123/45678</b:ID></b:SpecifiedTaxRegistration>');
    exemption_xml := replace(variant_xml, '<b:BasisAmount>100.00</b:BasisAmount><b:CategoryCode>E</b:CategoryCode>',
        '<b:BasisAmount>100.00</b:BasisAmount><b:CategoryCode>E</b:CategoryCode><b:ExemptionReason>Fixture exemption</b:ExemptionReason>');
    invoice_key := invoice_bench.import_cii('fixture-exempt', buyer, 'EN16931', convert_to(exemption_xml,'UTF8'));
    IF invoice_bench.check_tax_groups(invoice_key)->>'taxAccepted' IS DISTINCT FROM 'true' THEN
        RAISE EXCEPTION 'E with a reason should pass tax checks';
    END IF;
    PERFORM invoice_bench.post_invoice(invoice_key, 1);

    invoice_key := invoice_bench.import_cii('fixture-no-reason', buyer, 'EN16931',
        convert_to(replace(variant_xml, 'TEST-EXEMPT', 'TEST-NO-REASON'),'UTF8'));
    IF invoice_bench.check_tax_groups(invoice_key)->>'taxAccepted' IS DISTINCT FROM 'false' THEN
        RAISE EXCEPTION 'E without a reason should fail tax checks';
    END IF;
    BEGIN
        PERFORM invoice_bench.post_invoice(invoice_key, 1);
        RAISE EXCEPTION 'Expected failed E group to block direct booking';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    IF EXISTS (SELECT 1 FROM invoice_bench.journal_entry WHERE invoice_id = invoice_key) THEN
        RAISE EXCEPTION 'Rejected E group left a journal entry';
    END IF;
    IF invoice_bench.tax_group_problem('Z', NULL, 'fixture-code') IS DISTINCT FROM 'BR-Z-10' THEN
        RAISE EXCEPTION 'Z must reject an exemption code';
    END IF;

    IF (SELECT count(*) FROM invoice_bench.invoice) <> 5 THEN
        RAISE EXCEPTION 'Import failures left partial invoices';
    END IF;
END
$test$;

ROLLBACK;
