BEGIN;

CREATE SCHEMA invoice_bench;

CREATE TYPE invoice_bench.invoice_profile AS ENUM
    ('MINIMUM', 'BASIC_WL', 'BASIC', 'EN16931', 'XRECHNUNG', 'EXTENDED');

-- Use unscaled input types to reject excess decimal places before insertion.
CREATE DOMAIN invoice_bench.cent_input AS numeric
    CHECK (VALUE BETWEEN -999999999999.99 AND 999999999999.99 AND VALUE = trunc(VALUE, 2));
CREATE DOMAIN invoice_bench.calculation_input AS numeric
    CHECK (VALUE BETWEEN 0 AND 999999999999.99999999 AND VALUE = trunc(VALUE, 8));
CREATE DOMAIN invoice_bench.rate_input AS numeric
    CHECK (VALUE BETWEEN 0 AND 100 AND VALUE = trunc(VALUE, 4));

CREATE TABLE invoice_bench.company (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name text NOT NULL,
    vat_id text NOT NULL UNIQUE
);

CREATE TABLE invoice_bench.supplier (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    vat_id text UNIQUE CHECK (btrim(vat_id) <> ''),
    tax_country text CHECK (tax_country ~ '^[A-Z]{2}$'),
    tax_number text CHECK (btrim(tax_number) <> ''),
    name text NOT NULL,
    UNIQUE (tax_country, tax_number),
    CHECK ((tax_country IS NULL) = (tax_number IS NULL)),
    CHECK (vat_id IS NOT NULL OR tax_number IS NOT NULL)
);

CREATE TABLE invoice_bench.source_document (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    xml_bytes bytea NOT NULL CHECK (octet_length(xml_bytes) BETWEEN 1 AND 10485760)
);

CREATE TABLE invoice_bench.account (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    company_id bigint NOT NULL REFERENCES invoice_bench.company,
    code text NOT NULL,
    kind text NOT NULL CHECK (kind IN ('expense', 'input_vat', 'payable')),
    UNIQUE (company_id, code),
    UNIQUE (company_id, id)
);

CREATE TABLE invoice_bench.posting_rule (
    company_id bigint NOT NULL REFERENCES invoice_bench.company,
    revision integer NOT NULL CHECK (revision > 0),
    tax_category text NOT NULL,
    rate numeric(7,4) NOT NULL,
    expense_id bigint NOT NULL,
    input_vat_id bigint,
    payable_id bigint NOT NULL,
    PRIMARY KEY (company_id, revision, tax_category, rate),
    CHECK ((tax_category = 'S' AND rate > 0 AND rate <= 100 AND input_vat_id IS NOT NULL)
        OR (tax_category IN ('E', 'Z') AND rate = 0 AND input_vat_id IS NULL)),
    FOREIGN KEY (company_id, expense_id) REFERENCES invoice_bench.account(company_id, id),
    FOREIGN KEY (company_id, input_vat_id) REFERENCES invoice_bench.account(company_id, id),
    FOREIGN KEY (company_id, payable_id) REFERENCES invoice_bench.account(company_id, id)
);

CREATE TABLE invoice_bench.invoice (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    request_key text NOT NULL UNIQUE CHECK (length(request_key) BETWEEN 1 AND 200),
    company_id bigint NOT NULL REFERENCES invoice_bench.company,
    supplier_id bigint NOT NULL REFERENCES invoice_bench.supplier,
    profile invoice_bench.invoice_profile NOT NULL,
    guideline_id text NOT NULL,
    original_xml bytea NOT NULL,
    invoice_number text NOT NULL CHECK (btrim(invoice_number) <> ''),
    issue_date date NOT NULL,
    invoice_type text NOT NULL,
    currency text NOT NULL,
    seller_name text NOT NULL CHECK (btrim(seller_name) <> ''),
    buyer_name text NOT NULL CHECK (btrim(buyer_name) <> ''),
    buyer_vat_id text,
    -- These are declared XML values. Calculations are checked separately.
    line_total decimal(14,2) NOT NULL,
    net_total decimal(14,2) NOT NULL,
    vat_total decimal(14,2) NOT NULL,
    gross_total decimal(14,2) NOT NULL,
    paid decimal(14,2) NOT NULL,
    rounding decimal(14,2) NOT NULL,
    due decimal(14,2) NOT NULL,
    status text NOT NULL DEFAULT 'checked' CHECK (status IN ('checked', 'posted')),
    UNIQUE (company_id, supplier_id, invoice_number)
);

CREATE TABLE invoice_bench.invoice_line (
    invoice_id bigint NOT NULL REFERENCES invoice_bench.invoice,
    line_id text NOT NULL CHECK (btrim(line_id) <> ''),
    item_name text NOT NULL CHECK (btrim(item_name) <> ''),
    quantity decimal(20,8) NOT NULL CHECK (quantity > 0),
    unit_code text NOT NULL CHECK (btrim(unit_code) <> ''),
    unit_price decimal(20,8) NOT NULL CHECK (unit_price >= 0),
    price_basis decimal(20,8) NOT NULL CHECK (price_basis > 0),
    net_amount decimal(14,2) NOT NULL CHECK (net_amount >= 0),
    tax_category text NOT NULL CHECK (tax_category IN ('S', 'E', 'Z')),
    rate decimal(7,4) NOT NULL CHECK (rate BETWEEN 0 AND 100),
    PRIMARY KEY (invoice_id, line_id),
    CHECK ((tax_category = 'S') = (rate > 0)),
    -- Compute cent rounding from an exact quotient and remainder.
    CHECK (net_amount * 100 = div(quantity * unit_price * 100, price_basis)
        + CASE WHEN 2 * mod(quantity * unit_price * 100, price_basis) >= price_basis THEN 1 ELSE 0 END)
);

CREATE TABLE invoice_bench.invoice_tax_breakdown (
    invoice_id bigint NOT NULL REFERENCES invoice_bench.invoice,
    tax_category text NOT NULL CHECK (tax_category IN ('S', 'E', 'Z')),
    rate decimal(7,4) NOT NULL CHECK (rate BETWEEN 0 AND 100),
    basis_amount decimal(14,2) NOT NULL CHECK (basis_amount >= 0),
    vat_amount decimal(14,2) NOT NULL,
    exemption_reason text,
    exemption_code text,
    PRIMARY KEY (invoice_id, tax_category, rate),
    CHECK ((tax_category = 'S') = (rate > 0)),
    CHECK (vat_amount = round(basis_amount * rate * 0.01, 2))
);

CREATE TABLE invoice_bench.journal_entry (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    invoice_id bigint NOT NULL UNIQUE REFERENCES invoice_bench.invoice,
    rule_revision integer NOT NULL,
    posting_date date NOT NULL,
    posted_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

CREATE TABLE invoice_bench.journal_line (
    entry_id bigint NOT NULL REFERENCES invoice_bench.journal_entry,
    line_no integer NOT NULL,
    account_id bigint NOT NULL REFERENCES invoice_bench.account,
    supplier_id bigint REFERENCES invoice_bench.supplier,
    debit decimal(14,2) NOT NULL DEFAULT 0 CHECK (debit >= 0),
    credit decimal(14,2) NOT NULL DEFAULT 0 CHECK (credit >= 0),
    PRIMARY KEY (entry_id, line_no),
    CHECK ((debit > 0) <> (credit > 0))
);

CREATE TABLE invoice_bench.invoice_event (
    invoice_id bigint NOT NULL REFERENCES invoice_bench.invoice,
    kind text NOT NULL CHECK (kind IN ('imported', 'posted')),
    recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (invoice_id, kind)
);
COMMIT;
