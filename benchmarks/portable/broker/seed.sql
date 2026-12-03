\set ON_ERROR_STOP on
\if :{?accounts}
\else
\set accounts 100
\endif
\if :{?symbols}
\else
\set symbols 2
\endif
BEGIN;
INSERT INTO benchmark_broker.broker VALUES (1,'Pilot Broker',0,0);
INSERT INTO benchmark_broker.customer
SELECT id,1,'PILOT-'||id,'Ada','Pilot' FROM generate_series(1,:accounts::integer) AS id;
INSERT INTO benchmark_broker.account(id,cash,customer_id,broker_id,tax_status)
SELECT id,100000,id,1,CASE id WHEN 2 THEN 1 WHEN 3 THEN 2 ELSE 0 END FROM benchmark_broker.customer;
INSERT INTO benchmark_broker.account_permission VALUES (1,'DELEGATE','Alex','Delegate','1111');
INSERT INTO benchmark_broker.tax_rate VALUES ('PILOT',0.2);
INSERT INTO benchmark_broker.customer_tax_rate SELECT id,'PILOT' FROM benchmark_broker.customer WHERE id IN (2,3);
INSERT INTO benchmark_broker.company VALUES (1,'Acme'),(2,'Nova');
INSERT INTO benchmark_broker.exchange VALUES ('PILOT','Pilot Exchange');
INSERT INTO benchmark_broker.status_type VALUES ('CMPT','Completed'),('CNCL','Canceled'),('PNDG','Pending'),('SBMT','Submitted');
INSERT INTO benchmark_broker.trade_type VALUES ('TMB','Market-Buy'),('TMS','Market-Sell'),('TLB','Limit-Buy'),
('TLS','Limit-Sell'),('TSL','Stop-Loss');
INSERT INTO benchmark_broker.security(symbol,last_price,name,exchange_id,company_id,issue)
VALUES ('ACME',100,'Acme','PILOT',1,'COMMON'),('NOVA',50,'Nova','PILOT',2,'COMMON');
INSERT INTO benchmark_broker.company
SELECT id, 'Synthetic Company ' || id FROM generate_series(3, :symbols::integer) AS id;
INSERT INTO benchmark_broker.security(symbol,last_price,name,exchange_id,company_id,issue)
SELECT 'SIM-' || lpad(id::text, 10, '0'), 50 + id % 51, name, 'PILOT', id, 'COMMON'
FROM benchmark_broker.company WHERE id >= 3;
INSERT INTO benchmark_broker.charge SELECT code,tier,0 FROM unnest(ARRAY['TMB','TMS','TLB','TLS','TSL']) AS code
CROSS JOIN generate_series(1,3) AS tier;
INSERT INTO benchmark_broker.commission_rate SELECT tier,trade_type,'PILOT',1,1000000,0.1 FROM benchmark_broker.charge;
INSERT INTO benchmark_broker.holding(account_id,symbol,quantity) SELECT id,'ACME',100 FROM benchmark_broker.account;
INSERT INTO benchmark_broker.holding_lot(account_id,symbol,acquired_at,price,quantity)
SELECT id,'ACME',timestamp '2020-01-01',80,60 FROM benchmark_broker.account
UNION ALL SELECT id,'ACME',timestamp '2020-01-02',90,40 FROM benchmark_broker.account;
COMMIT;
