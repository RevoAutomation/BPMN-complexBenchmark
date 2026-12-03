CREATE SCHEMA IF NOT EXISTS oltp;
COMMENT ON SCHEMA oltp IS 'Isolierte Geschäfts- und Generatordaten für BPMN-Warehouse.';

CREATE TABLE IF NOT EXISTS oltp.warehouse (
    id integer PRIMARY KEY,
    name text NOT NULL,
    tax numeric(4,4) NOT NULL,
    ytd numeric(16,2) NOT NULL
);
CREATE TABLE IF NOT EXISTS oltp.district (
    warehouse_id integer NOT NULL REFERENCES oltp.warehouse(id),
    id smallint NOT NULL CHECK (id BETWEEN 1 AND 10),
    name text NOT NULL,
    tax numeric(4,4) NOT NULL,
    ytd numeric(16,2) NOT NULL,
    next_order_id bigint NOT NULL CHECK (next_order_id>0),
    PRIMARY KEY (warehouse_id,id)
);
CREATE TABLE IF NOT EXISTS oltp.customer (
    warehouse_id integer NOT NULL,
    district_id smallint NOT NULL,
    id integer NOT NULL,
    first_name text COLLATE "C" NOT NULL,
    last_name text COLLATE "C" NOT NULL,
    credit text NOT NULL CHECK (credit IN ('BC','GC')),
    credit_limit numeric(14,2) NOT NULL,
    discount numeric(4,4) NOT NULL,
    balance numeric(16,2) NOT NULL,
    ytd_payment numeric(16,2) NOT NULL,
    payment_count integer NOT NULL,
    delivery_count integer NOT NULL,
    data text NOT NULL,
    PRIMARY KEY (warehouse_id,district_id,id),
    FOREIGN KEY (warehouse_id,district_id) REFERENCES oltp.district(warehouse_id,id)
);
CREATE INDEX IF NOT EXISTS oltp_customer_by_name ON oltp.customer(warehouse_id,district_id,last_name,first_name,id);
CREATE TABLE IF NOT EXISTS oltp.item (
    id integer PRIMARY KEY,
    name text NOT NULL,
    price numeric(8,2) NOT NULL,
    data text NOT NULL
);
CREATE TABLE IF NOT EXISTS oltp.stock (
    warehouse_id integer NOT NULL REFERENCES oltp.warehouse(id),
    item_id integer NOT NULL REFERENCES oltp.item(id),
    quantity integer NOT NULL CHECK (quantity>=0),
    ytd bigint NOT NULL,
    order_count integer NOT NULL,
    remote_count integer NOT NULL,
    district_info text[] NOT NULL CHECK (cardinality(district_info)=10),
    data text NOT NULL,
    PRIMARY KEY (warehouse_id,item_id)
);
CREATE TABLE IF NOT EXISTS oltp.customer_order (
    warehouse_id integer NOT NULL,
    district_id smallint NOT NULL,
    id bigint NOT NULL,
    customer_id integer NOT NULL,
    created_at timestamptz NOT NULL,
    carrier_id smallint CHECK (carrier_id BETWEEN 1 AND 10),
    line_count smallint NOT NULL CHECK (line_count BETWEEN 5 AND 15),
    all_local boolean NOT NULL,
    PRIMARY KEY (warehouse_id,district_id,id),
    FOREIGN KEY (warehouse_id,district_id,customer_id) REFERENCES oltp.customer(warehouse_id,district_id,id)
);
CREATE INDEX IF NOT EXISTS oltp_order_by_customer ON oltp.customer_order(warehouse_id,district_id,customer_id,id DESC);
CREATE TABLE IF NOT EXISTS oltp.new_order (
    warehouse_id integer NOT NULL,
    district_id smallint NOT NULL,
    order_id bigint NOT NULL,
    PRIMARY KEY (warehouse_id,district_id,order_id),
    FOREIGN KEY (warehouse_id,district_id,order_id) REFERENCES oltp.customer_order(warehouse_id,district_id,id)
);
CREATE TABLE IF NOT EXISTS oltp.order_line (
    warehouse_id integer NOT NULL,
    district_id smallint NOT NULL,
    order_id bigint NOT NULL,
    position smallint NOT NULL CHECK (position BETWEEN 1 AND 15),
    supply_warehouse_id integer NOT NULL,
    item_id integer NOT NULL,
    delivered_at timestamptz,
    quantity smallint NOT NULL CHECK (quantity BETWEEN 1 AND 10),
    amount numeric(12,2) NOT NULL,
    district_info text NOT NULL,
    PRIMARY KEY (warehouse_id,district_id,order_id,position),
    FOREIGN KEY (warehouse_id,district_id,order_id) REFERENCES oltp.customer_order(warehouse_id,district_id,id),
    FOREIGN KEY (supply_warehouse_id,item_id) REFERENCES oltp.stock(warehouse_id,item_id)
);
CREATE TABLE IF NOT EXISTS oltp.payment_history (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    warehouse_id integer NOT NULL,
    district_id smallint NOT NULL,
    customer_warehouse_id integer NOT NULL,
    customer_district_id smallint NOT NULL,
    customer_id integer NOT NULL,
    paid_at timestamptz NOT NULL,
    amount numeric(10,2) NOT NULL,
    data text NOT NULL,
    FOREIGN KEY (warehouse_id,district_id) REFERENCES oltp.district(warehouse_id,id),
    FOREIGN KEY (customer_warehouse_id,customer_district_id,customer_id) REFERENCES oltp.customer(warehouse_id,district_id,id)
);

CREATE OR REPLACE FUNCTION oltp.required_int(p_data jsonb,p_key text,p_min integer,p_max integer)
RETURNS integer LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog,pg_temp AS $$
DECLARE amount numeric;
BEGIN
    IF jsonb_typeof(p_data->p_key)='number' THEN
        amount := (p_data->>p_key)::numeric;
        IF amount=trunc(amount) AND amount BETWEEN p_min AND p_max THEN
            RETURN amount::integer;
        END IF;
    END IF;
    RAISE EXCEPTION '% muss eine Ganzzahl zwischen % und % sein.',p_key,p_min,p_max USING ERRCODE='invalid_parameter_value';
END $$;
