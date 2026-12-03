"""Drive BPMN-Broker through the actual engine API."""
import argparse
import json
import os
import sys
import time
import uuid
from decimal import Decimal
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from flowable import execute_flowable
from kogito_api import execute_kogito
from worker import call, cib_context, cib_output


class Engine:
    def __init__(self, kind, url, token=None):
        self.kind, self.url, self.token = kind, url, token

    def start(self, process, **payload):
        payload.setdefault("benchmarkRequestId", uuid.uuid4().hex)
        code = f"BPMN-BROKER-{process.upper()}"
        if self.kind in ("diefirma", "rapidoris"):
            result = call(self.url, f"api/processes/{code}/execute", {"variables": payload}, token=self.token)
            if result.get("status") != "completed":
                raise RuntimeError(f"Incomplete process {code}")
            return result["variables"]
        if self.kind == "camunda8":
            result = call(self.url, "v2/process-instances", {"processDefinitionId": code, "awaitCompletion": True,
                          "requestTimeout": 25000, "variables": payload}, token=self.token)
            return result["variables"]
        if self.kind == "kogito":
            return execute_kogito(self.url, code, payload, self.token)["variables"]
        if self.kind == "flowable":
            return execute_flowable(self.url, code, payload, self.token)["variables"]
        started = call(self.url, f"engine-rest/process-definition/key/{code}/start",
                       {"variables": cib_output(payload)}, token=self.token)
        pid = started["id"]
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            history = call(self.url, f"engine-rest/history/process-instance?processInstanceId={pid}&finished=true",
                           method="GET", token=self.token)
            if history:
                result = call(self.url, f"engine-rest/history/variable-instance?processInstanceId={pid}",
                              method="GET", token=self.token)
                return cib_context({item["name"]: item for item in result})
            time.sleep(.05)
        raise TimeoutError(f"Process {code} with instance {pid} did not complete")


class Market:
    def __init__(self, connection, engine):
        self.connection, self.engine = connection, engine

    def drain(self):
        # Run with one dispatcher. An interrupted delivery remains pending until the next invocation.
        results = []
        while event := self.connection.execute("""
            SELECT id,trade_id,kind FROM benchmark_broker.market_outbox
            WHERE delivered_at IS NULL ORDER BY id LIMIT 1
            """).fetchone():
            event_id, trade_id, kind = event
            if kind != "register_limit":
                result = self.engine.start("trade-result", marketEventId=event_id, tradeId=trade_id,
                                           benchmarkRequestId=f"market:{event_id}")
                if result.get("tradeStatus") != "completed" or result.get("tradeId") != trade_id:
                    raise RuntimeError(f"Market event {event_id} did not settle the expected trade")
                results.append((event_id, result))
            # Quotes are matched against committed pending orders by Market-Feed.
            self.connection.execute("UPDATE benchmark_broker.market_outbox SET delivered_at=clock_timestamp() WHERE id=%s", (event_id,))
        return results

    def quote(self, symbol, price, volume, request_id=None):
        payload = {"benchmarkRequestId": request_id} if request_id else {}
        return self.engine.start("market-feed", symbol=symbol, price=price, volume=volume, **payload)


def verify(engine, market):
    db = market.connection
    rows = lambda table: db.execute(f"SELECT count(*) FROM benchmark_broker.{table}").fetchone()[0]
    def owner(account):
        return {"accountId": account, "executorTaxId": f"PILOT-{account}", "executorFirstName": "Ada",
                "executorLastName": "Pilot"}

    order = {**owner(1), "symbol": "ACME", "side": "buy", "quantity": 10}
    counts = lambda: tuple(rows(table) for table in ("trade", "trade_history", "market_outbox", "settlement"))
    assert counts() == (0, 0, 0, 0), "Use freshly seeded pilot data"
    rejected = engine.start("trade-order", **order, orderType="market", rollBack=True)
    assert rejected["outcome"] == "rolled_back" and counts() == (0, 0, 0, 0)
    if "benchmarkTrace" in rejected:
        assert rejected["benchmarkTrace"][-1] == "Rejected"

    unauthorized = engine.start("trade-order", **{**order,"executorTaxId":"INVALID"}, orderType="market")
    assert unauthorized["outcome"] == "unauthorized" and counts() == (0, 0, 0, 0)
    placed = engine.start("trade-order", **{**order,"executorFirstName":"Alex",
                          "executorLastName":"Delegate","executorTaxId":"DELEGATE"}, orderType="market")
    trade_id = placed["tradeId"]
    assert placed["tradeStatus"] == "submitted"
    assert engine.start("trade-status", tradeId=trade_id)["history"] == ["submitted"]
    [(event_id, closed)] = market.drain()
    assert closed["tradeId"] == trade_id and closed["holdingAfter"] == 110
    assert Decimal(str(closed["cashAfter"])) == Decimal("98999")
    before = counts()
    replay = engine.start("trade-result", marketEventId=event_id, tradeId=trade_id)
    assert counts() == before and replay["holdingAfter"] == closed["holdingAfter"]
    db.execute("UPDATE benchmark_broker.market_outbox SET delivered_at=NULL WHERE id=%s", (event_id,))
    assert market.drain()[0][1]["cashAfter"] == closed["cashAfter"]

    limit = engine.start("trade-order", **owner(1), symbol="ACME", side="sell", quantity=5,
                         orderType="limit", limitPrice=110)
    limit_id = limit["tradeId"]
    assert limit["tradeStatus"] == "pending" and market.drain() == []
    assert market.quote("ACME", 109, 20)["triggeredTradeIds"] == []
    assert engine.start("trade-status", tradeId=limit_id)["tradeStatus"] == "pending"
    trigger_id = uuid.uuid4().hex
    assert market.quote("ACME", 110, 30, trigger_id)["triggeredTradeIds"] == [limit_id]
    assert market.quote("ACME", 110, 30, trigger_id)["triggeredTradeIds"] == [limit_id]
    assert db.execute("SELECT volume FROM benchmark_broker.security WHERE symbol=%s", ("ACME",)).fetchone()[0] == 50
    assert market.quote("ACME", 112, 3)["triggeredTradeIds"] == []
    [(_, fulfilled)] = market.drain()
    assert fulfilled["tradeId"] == limit_id and fulfilled["holdingAfter"] == 105
    assert Decimal(str(fulfilled["cashAfter"])) == Decimal("99548.45")
    final = engine.start("trade-status", tradeId=limit_id)
    assert final["history"] == ["pending", "submitted", "completed"]
    assert counts() == (2, 5, 3, 2)
    stop = engine.start("trade-order", **owner(2), symbol="ACME", side="sell", quantity=5,
                        orderType="stop_loss", limitPrice=95)
    margin = engine.start("trade-order", **owner(3), companyName="Acme", issue="COMMON", side="sell", quantity=5,
                          orderType="stop_loss", limitPrice=95, isMargin=True, isLifo=True)
    assert Decimal(str(margin["accountAssets"])) == Decimal("111200")
    assert market.drain() == []
    assert market.quote("ACME", 96, 1)["triggeredTradeIds"] == []
    batch = engine.start("market-feed", ticks=[{"symbol":"NOVA","price":49,"volume":2},
                                              {"symbol":"ACME","price":95,"volume":3}])
    assert batch["quoteCount"] == 2 and batch["triggeredTradeIds"] == [stop["tradeId"],margin["tradeId"]]
    settlements = {result["tradeId"]:result for _,result in market.drain()}
    fifo = settlements[stop["tradeId"]]
    lifo = settlements[margin["tradeId"]]
    assert Decimal(str(fifo["tax"])) == Decimal("15")
    assert Decimal(str(fifo["cashDelta"])) == Decimal("459.525")
    assert Decimal(str(lifo["tax"])) == Decimal("5") and lifo["cashDelta"] == 0
    assert Decimal(str(lifo["settlementAmount"])) == Decimal("474.525")
    assert db.execute("SELECT count(*) FROM benchmark_broker.cash_transaction WHERE trade_id=%s",(margin["tradeId"],)).fetchone()[0] == 0
    assert db.execute("SELECT quantity FROM benchmark_broker.holding_lot WHERE account_id=2 AND price=80").fetchone()[0] == 55
    assert db.execute("SELECT quantity FROM benchmark_broker.holding_lot WHERE account_id=3 AND price=90").fetchone()[0] == 35
    for side,quantity in (("sell",10),("buy",4)):
        engine.start("trade-order", **owner(4), symbol="NOVA", side=side, quantity=quantity, orderType="market")
        [(_,covered)] = market.drain()
    assert covered["holdingAfter"] == -6
    assert db.execute("SELECT trade_count FROM benchmark_broker.broker WHERE id=1").fetchone()[0] == 6
    db.execute("""INSERT INTO benchmark_broker.trade(account_id,symbol,side,order_type,quantity,status,executor_name,
        is_cash,is_lifo,trade_type,bid_price,charge,commission,tax,updated_at)
        SELECT 1,'ACME','buy','market',1,'submitted','Historical Pilot',true,false,'TMB',100,0,0,0,
               timestamp '2021-01-01' + n*interval '1 second' FROM generate_series(1,60) n""")
    latest = engine.start("trade-status", accountId=1)
    assert latest["numFound"] == 50 and latest["trades"][0]["tradeId"] == limit_id
    assert latest["trades"][0]["tradeTypeName"] == "Limit-Sell" and latest["trades"][0]["exchangeName"] == "Pilot Exchange"
    return {"engine": engine.kind, "marketOrder": trade_id, "limitOrder": limit_id,
            "cashAfter": str(fulfilled["cashAfter"]), "holdingAfter": fulfilled["holdingAfter"],
            "limitHistory": final["history"], "rollback": "verified", "redelivery": "verified",
            "fifoTax": str(fifo["tax"]), "lifoTax": str(lifo["tax"]), "statusRows":len(latest["trades"])}



def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", choices=("rapidoris", "diefirma", "cibseven", "camunda7", "camunda8", "flowable", "kogito"))
    parser.add_argument("url")
    parser.add_argument("command", choices=("verify", "drain"))
    args = parser.parse_args()
    import psycopg
    engine = Engine(args.engine, args.url, os.environ.get("BENCHMARK_ENGINE_TOKEN"))
    with psycopg.connect(os.environ["BENCHMARK_DATABASE_URL"], autocommit=True) as connection:
        market = Market(connection, engine)
        if args.command == "verify":
            report = verify(engine, market)
        else:
            report = market.drain()
        print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
