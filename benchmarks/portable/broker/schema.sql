BEGIN;
CREATE SCHEMA IF NOT EXISTS benchmark_broker;
CREATE TABLE IF NOT EXISTS benchmark_broker.customer (
    id bigint PRIMARY KEY, tier smallint NOT NULL CHECK (tier BETWEEN 1 AND 3),
    tax_id text NOT NULL, first_name text NOT NULL, last_name text NOT NULL
);
CREATE TABLE IF NOT EXISTS benchmark_broker.broker (
    id bigint PRIMARY KEY, name text NOT NULL,
    commission_total numeric(20,4) NOT NULL, trade_count bigint NOT NULL
);
CREATE TABLE IF NOT EXISTS benchmark_broker.account (
    id bigint PRIMARY KEY,
    cash numeric(20,4) NOT NULL,
    customer_id bigint NOT NULL REFERENCES benchmark_broker.customer(id),
    broker_id bigint NOT NULL REFERENCES benchmark_broker.broker(id),
    tax_status smallint NOT NULL CHECK (tax_status BETWEEN 0 AND 2)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.account_permission (
    account_id bigint REFERENCES benchmark_broker.account(id), tax_id text NOT NULL,
    first_name text NOT NULL, last_name text NOT NULL, acl text NOT NULL,
    PRIMARY KEY (account_id,tax_id)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.tax_rate (
    id text PRIMARY KEY, rate numeric(12,8) NOT NULL CHECK (rate>=0)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.customer_tax_rate (
    customer_id bigint REFERENCES benchmark_broker.customer(id), rate_id text REFERENCES benchmark_broker.tax_rate(id),
    PRIMARY KEY (customer_id,rate_id)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.charge (
    trade_type text, tier smallint, amount numeric(16,4) NOT NULL,
    PRIMARY KEY (trade_type,tier)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.commission_rate (
    tier smallint, trade_type text, exchange_id text, min_quantity integer,
    max_quantity integer NOT NULL CHECK (max_quantity>=min_quantity), rate numeric(12,8) NOT NULL,
    PRIMARY KEY (tier,trade_type,exchange_id,min_quantity)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.company (id bigint PRIMARY KEY, name text NOT NULL);
CREATE INDEX IF NOT EXISTS benchmark_broker_company_name ON benchmark_broker.company(name);
CREATE TABLE IF NOT EXISTS benchmark_broker.exchange (id text PRIMARY KEY, name text NOT NULL);
CREATE TABLE IF NOT EXISTS benchmark_broker.trade_type (id text PRIMARY KEY, name text NOT NULL);
CREATE TABLE IF NOT EXISTS benchmark_broker.status_type (id text PRIMARY KEY, name text NOT NULL);
CREATE TABLE IF NOT EXISTS benchmark_broker.security (
    symbol text PRIMARY KEY,
    last_price numeric(16,4) NOT NULL CHECK (last_price>0),
    name text NOT NULL,
    exchange_id text NOT NULL REFERENCES benchmark_broker.exchange(id),
    company_id bigint NOT NULL REFERENCES benchmark_broker.company(id),
    issue text NOT NULL,
    UNIQUE (company_id,issue),
    updated_at timestamp NOT NULL DEFAULT (clock_timestamp() AT TIME ZONE 'UTC'),
    volume bigint NOT NULL DEFAULT 0 CHECK (volume>=0)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.holding (
    account_id bigint REFERENCES benchmark_broker.account(id),
    symbol text REFERENCES benchmark_broker.security(symbol),
    quantity bigint NOT NULL,
    PRIMARY KEY (account_id,symbol)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.trade (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    account_id bigint NOT NULL REFERENCES benchmark_broker.account(id),
    symbol text NOT NULL REFERENCES benchmark_broker.security(symbol),
    side text NOT NULL CHECK (side IN ('buy','sell')),
    order_type text NOT NULL CHECK (order_type IN ('market','limit','stop_loss')),
    quantity integer NOT NULL CHECK (quantity>0),
    limit_price numeric(16,4) CHECK (limit_price>0),
    status text NOT NULL CHECK (status IN ('pending','submitted','completed','canceled')),
    executor_name text NOT NULL,
    is_cash boolean NOT NULL,
    is_lifo boolean NOT NULL,
    trade_type text NOT NULL REFERENCES benchmark_broker.trade_type(id),
    bid_price numeric(16,4) NOT NULL CHECK (bid_price>0),
    trade_price numeric(16,4),
    charge numeric(20,4) NOT NULL,
    commission numeric(20,4) NOT NULL,
    tax numeric(20,4) NOT NULL,
    updated_at timestamp NOT NULL DEFAULT (clock_timestamp() AT TIME ZONE 'UTC'),
    CHECK (order_type<>'stop_loss' OR side='sell'),
    CHECK ((order_type<>'market')=(limit_price IS NOT NULL)),
    CHECK (status<>'pending' OR order_type<>'market')
);
CREATE INDEX IF NOT EXISTS benchmark_broker_pending_limit ON benchmark_broker.trade(symbol,side,limit_price,id) WHERE status='pending';
CREATE INDEX IF NOT EXISTS benchmark_broker_account_trade ON benchmark_broker.trade(account_id,updated_at DESC,id DESC);
CREATE TABLE IF NOT EXISTS benchmark_broker.trade_history (
    trade_id bigint REFERENCES benchmark_broker.trade(id),
    status text CHECK (status IN ('pending','submitted','completed','canceled')),
    recorded_at timestamp NOT NULL DEFAULT (clock_timestamp() AT TIME ZONE 'UTC'),
    PRIMARY KEY (trade_id,status)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.settlement (
    trade_id bigint PRIMARY KEY REFERENCES benchmark_broker.trade(id),
    price numeric(16,4) NOT NULL CHECK (price>0),
    commission numeric(20,4) NOT NULL CHECK (commission>=0),
    cash_delta numeric(20,4) NOT NULL,
    cash_after numeric(20,4),
    holding_after bigint,
    tax numeric(20,4) NOT NULL,
    charge numeric(20,4) NOT NULL,
    amount numeric(20,4) NOT NULL,
    due_on date NOT NULL
);
CREATE TABLE IF NOT EXISTS benchmark_broker.holding_lot (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, source_trade_id bigint REFERENCES benchmark_broker.trade(id),
    account_id bigint NOT NULL REFERENCES benchmark_broker.account(id),
    symbol text NOT NULL REFERENCES benchmark_broker.security(symbol),
    acquired_at timestamp NOT NULL, price numeric(16,4) NOT NULL CHECK (price>0),
    quantity bigint NOT NULL CHECK (quantity<>0)
);
CREATE INDEX IF NOT EXISTS benchmark_broker_lots_by_account ON benchmark_broker.holding_lot(account_id,symbol,acquired_at,id);
CREATE TABLE IF NOT EXISTS benchmark_broker.holding_history (
    lot_id bigint NOT NULL, source_trade_id bigint REFERENCES benchmark_broker.trade(id),
    trade_id bigint REFERENCES benchmark_broker.trade(id),
    before_quantity bigint NOT NULL, after_quantity bigint NOT NULL,
    PRIMARY KEY (lot_id,trade_id)
);
CREATE TABLE IF NOT EXISTS benchmark_broker.cash_transaction (
    trade_id bigint PRIMARY KEY REFERENCES benchmark_broker.trade(id),
    amount numeric(20,4) NOT NULL, recorded_at timestamp NOT NULL, description text NOT NULL
);
CREATE TABLE IF NOT EXISTS benchmark_broker.market_outbox (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    trade_id bigint NOT NULL REFERENCES benchmark_broker.trade(id),
    kind text NOT NULL CHECK (kind IN ('market_order','register_limit','trigger_limit')),
    price numeric(16,4) NOT NULL CHECK (price>0),
    delivered_at timestamptz,
    UNIQUE (trade_id,kind)
);
CREATE INDEX IF NOT EXISTS benchmark_broker_outbox_pending ON benchmark_broker.market_outbox(id) WHERE delivered_at IS NULL;
CREATE OR REPLACE FUNCTION benchmark_broker.match_lots(p_account bigint,p_symbol text,p_qty integer,p_side text,p_lifo boolean)
RETURNS TABLE(id bigint,source_trade_id bigint,quantity bigint,price numeric,closed integer)
LANGUAGE sql STABLE SET search_path=pg_catalog,pg_temp AS $$
    WITH lots AS (
        SELECT l.*,coalesce(sum(abs(l.quantity)) OVER (
            ORDER BY CASE WHEN p_lifo THEN l.acquired_at END DESC,
                     CASE WHEN NOT p_lifo THEN l.acquired_at END ASC,
                     CASE WHEN p_lifo THEN l.id END DESC,l.id
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING),0) AS used
        FROM benchmark_broker.holding_lot l WHERE (l.account_id,l.symbol)=(p_account,p_symbol)
            AND ((p_side='sell' AND l.quantity>0) OR (p_side='buy' AND l.quantity<0))
    )
    SELECT l.id,l.source_trade_id,l.quantity,l.price,least(p_qty-l.used,abs(l.quantity))::integer
    FROM lots l WHERE l.used<p_qty ORDER BY l.used;
$$;
CREATE OR REPLACE FUNCTION benchmark_broker.fees(p_tier smallint,p_type text,p_exchange text,p_quantity integer,p_price numeric)
RETURNS TABLE(charge numeric,commission numeric)
LANGUAGE sql STABLE SET search_path=pg_catalog,pg_temp AS $$
    SELECT c.amount,round(p_quantity*p_price*r.rate/100,4)
    FROM benchmark_broker.charge c JOIN benchmark_broker.commission_rate r USING(tier,trade_type)
    WHERE (c.tier,c.trade_type,r.exchange_id)=(p_tier,p_type,p_exchange)
        AND p_quantity BETWEEN r.min_quantity AND r.max_quantity;
$$;
CREATE OR REPLACE FUNCTION benchmark_broker.trade_tax(p_customer bigint,p_status smallint,p_gain numeric)
RETURNS numeric LANGUAGE sql STABLE SET search_path=pg_catalog,pg_temp AS $$
    SELECT CASE WHEN p_status=0 OR p_gain<=0 THEN 0
                ELSE round(p_gain*coalesce(sum(r.rate),0),4) END
    FROM benchmark_broker.customer_tax_rate c JOIN benchmark_broker.tax_rate r ON r.id=c.rate_id
    WHERE c.customer_id=p_customer;
$$;
COMMIT;
