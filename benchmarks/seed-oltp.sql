\set ON_ERROR_STOP on
\if :{?warehouses}
\else
  \set warehouses 4
\endif
\if :{?seed}
\else
  \set seed 42
\endif

BEGIN;
LOCK TABLE oltp.warehouse IN SHARE ROW EXCLUSIVE MODE;

CREATE TEMP TABLE oltp_seed_settings(warehouses integer NOT NULL,seed bigint NOT NULL) ON COMMIT DROP;
INSERT INTO oltp_seed_settings VALUES (:'warehouses'::integer,:'seed'::bigint);
DO $$
BEGIN
    IF (SELECT warehouses FROM oltp_seed_settings) NOT BETWEEN 1 AND 32767 THEN
        RAISE EXCEPTION 'warehouses muss zwischen 1 und 32767 liegen.';
    END IF;
    IF EXISTS (SELECT 1 FROM oltp.warehouse) OR EXISTS (SELECT 1 FROM oltp.item) THEN
        RAISE EXCEPTION 'Der OLTP-Generator benötigt ein leeres oltp-Schema.';
    END IF;
END $$;

CREATE FUNCTION pg_temp.oltp_sample(p_seed bigint,p_stream text,p_low integer,p_high integer)
RETURNS integer LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT p_low+((hashtextextended(p_stream,p_seed) & 9223372036854775807) % (p_high-p_low+1))::integer;
$$;
CREATE FUNCTION pg_temp.oltp_last_name(p_index integer)
RETURNS text LANGUAGE sql IMMUTABLE STRICT AS $$
    SELECT words[p_index/100+1] || words[(p_index/10)%10+1] || words[p_index%10+1]
    FROM (VALUES (ARRAY['BAR','OUGHT','ABLE','PRI','PRES','ESE','ANTI','CALLY','ATION','EING'])) AS names(words);
$$;

INSERT INTO oltp.warehouse(id,name,tax,ytd)
SELECT w,'Lager '||w,pg_temp.oltp_sample(seed,'warehouse-tax:'||w,0,2000)/10000.0,300000
FROM oltp_seed_settings CROSS JOIN LATERAL generate_series(1,warehouses) w;
INSERT INTO oltp.district(warehouse_id,id,name,tax,ytd,next_order_id)
SELECT w.id,d,'Bezirk '||d,pg_temp.oltp_sample(seed,concat_ws(':','district-tax',w.id,d),0,2000)/10000.0,30000,3001
FROM oltp_seed_settings CROSS JOIN oltp.warehouse w CROSS JOIN generate_series(1,10) d;

INSERT INTO oltp.item(id,name,price,data)
SELECT i,'Artikel '||i,pg_temp.oltp_sample(seed,'price:'||i,100,10000)/100.0,
       left(md5(seed::text||':item:'||i),24) ||
       CASE WHEN pg_temp.oltp_sample(seed,'item-brand:'||i,1,10)=1 THEN 'ORIGINAL' ELSE '' END
FROM oltp_seed_settings CROSS JOIN generate_series(1,100000) i;

INSERT INTO oltp.stock(warehouse_id,item_id,quantity,ytd,order_count,remote_count,district_info,data)
SELECT w.id,i.id,pg_temp.oltp_sample(seed,concat_ws(':','stock',w.id,i.id),10,100),0,0,0,
    ARRAY(SELECT left(md5(concat_ws(':',seed,w.id,i.id,d)),24) FROM generate_series(1,10) d ORDER BY d),
    left(md5(concat_ws(':',seed,'stock-data',w.id,i.id)),24) ||
    CASE WHEN pg_temp.oltp_sample(seed,concat_ws(':','stock-brand',w.id,i.id),1,10)=1 THEN 'ORIGINAL' ELSE '' END
FROM oltp_seed_settings CROSS JOIN oltp.warehouse w CROSS JOIN oltp.item i;

INSERT INTO oltp.customer(warehouse_id,district_id,id,first_name,last_name,credit,credit_limit,
                          discount,balance,ytd_payment,payment_count,delivery_count,data)
SELECT d.warehouse_id,d.id,c.id,left(md5(concat_ws(':',seed,c.stream,'first')),16),
       pg_temp.oltp_last_name(CASE WHEN c.id<=1000 THEN c.id-1 ELSE
            ((pg_temp.oltp_sample(seed,c.stream||':last-a',0,255) |
              pg_temp.oltp_sample(seed,c.stream||':last-b',0,999)) +
              pg_temp.oltp_sample(seed,'last-constant',0,255)) % 1000 END),
       CASE WHEN pg_temp.oltp_sample(seed,c.stream||':credit',1,10)=1 THEN 'BC' ELSE 'GC' END,
       50000,pg_temp.oltp_sample(seed,c.stream||':discount',0,5000)/10000.0,-10,10,1,0,
       left(repeat(md5(concat_ws(':',seed,c.stream,'data')),16),pg_temp.oltp_sample(seed,c.stream||':data-length',300,500))
FROM oltp_seed_settings CROSS JOIN oltp.district d
CROSS JOIN LATERAL (SELECT i AS id,concat_ws(':',d.warehouse_id,d.id,i) AS stream FROM generate_series(1,3000) i) c;

INSERT INTO oltp.payment_history(warehouse_id,district_id,customer_warehouse_id,customer_district_id,customer_id,paid_at,amount,data)
SELECT warehouse_id,district_id,warehouse_id,district_id,id,timestamptz '2020-01-01 00:00:00+00',10,'Anfangszahlung'
FROM oltp.customer ORDER BY warehouse_id,district_id,id;

WITH permutation AS (
    SELECT c.warehouse_id,c.district_id,c.id AS customer_id,seed,
           row_number() OVER (PARTITION BY c.warehouse_id,c.district_id
             ORDER BY hashtextextended(concat_ws(':','order-customer',c.warehouse_id,c.district_id,c.id),seed),c.id) AS order_id
    FROM oltp_seed_settings CROSS JOIN oltp.customer c
)
INSERT INTO oltp.customer_order(warehouse_id,district_id,id,customer_id,created_at,carrier_id,line_count,all_local)
SELECT warehouse_id,district_id,order_id,customer_id,timestamptz '2020-01-01 00:00:00+00'+order_id*interval '1 second',
       CASE WHEN order_id<=2100 THEN pg_temp.oltp_sample(seed,concat_ws(':','carrier',warehouse_id,district_id,order_id),1,10) END,
       pg_temp.oltp_sample(seed,concat_ws(':','line-count',warehouse_id,district_id,order_id),5,15),true
FROM permutation ORDER BY warehouse_id,district_id,order_id;

INSERT INTO oltp.new_order(warehouse_id,district_id,order_id)
SELECT warehouse_id,district_id,id FROM oltp.customer_order WHERE id>2100;

INSERT INTO oltp.order_line(warehouse_id,district_id,order_id,position,supply_warehouse_id,item_id,delivered_at,quantity,amount,district_info)
SELECT o.warehouse_id,o.district_id,o.id,p,o.warehouse_id,i.item_id,
       CASE WHEN o.carrier_id IS NOT NULL THEN o.created_at END,5,
       CASE WHEN o.carrier_id IS NOT NULL THEN 0 ELSE pg_temp.oltp_sample(seed,i.stream||':amount',1,999999)/100.0 END,
       left(md5(i.stream||':info:'||seed),24)
FROM oltp_seed_settings CROSS JOIN oltp.customer_order o
CROSS JOIN LATERAL generate_series(1,o.line_count) p
CROSS JOIN LATERAL (SELECT concat_ws(':',o.warehouse_id,o.district_id,o.id,p) AS stream,
       pg_temp.oltp_sample(seed,concat_ws(':','line-item',o.warehouse_id,o.district_id,o.id,p),1,100000) AS item_id) i;

COMMIT;
ANALYZE oltp.warehouse,oltp.district,oltp.customer,oltp.item,oltp.stock,oltp.customer_order,oltp.new_order,oltp.order_line,oltp.payment_history;
