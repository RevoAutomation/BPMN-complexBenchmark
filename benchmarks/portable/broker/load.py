"""Measure complete market and limit trades for BPMN-Broker."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from decimal import Decimal
import json
import os
from threading import Barrier
import time
import uuid

import psycopg

from simulate import Engine


def complete_trade(start, database, order, price, is_limit, request):
    ticker = order["symbol"]
    if is_limit:
        order = {**order, "orderType": "limit", "limitPrice": float(price)}
    else:
        order = {**order, "orderType": "market"}
    placed = start("trade-order", **order, benchmarkRequestId=request + "-order")
    trade = placed["tradeId"]
    if placed["tradeStatus"] != ("pending" if is_limit else "submitted"):
        raise RuntimeError("Unexpected trade order status")
    if is_limit:
        quote = {"symbol": ticker, "price": float(price), "volume": 1}
        feed = start("market-feed", ticks=[quote] * 20, benchmarkRequestId=request + "-feed")
        if feed["quoteCount"] != 20 or feed["triggeredTradeIds"] != [trade]:
            raise RuntimeError("The market feed did not trigger the expected trade")
    event = database.execute("""
        SELECT id FROM benchmark_broker.market_outbox WHERE trade_id=%s AND kind=%s
        """, (trade, "trigger_limit" if is_limit else "market_order")).fetchone()
    if event is None:
        raise RuntimeError("No market event exists for the trade")
    settled = start("trade-result", tradeId=trade, marketEventId=event[0],
                           benchmarkRequestId=f"market:{event[0]}")
    if settled["tradeId"] != trade or settled["tradeStatus"] != "completed":
        raise RuntimeError("The expected trade was not settled")
    database.execute("UPDATE benchmark_broker.market_outbox SET delivered_at=clock_timestamp() WHERE trade_id=%s", (trade,))
    status = start("trade-status", tradeId=trade, benchmarkRequestId=request + "-status")
    history = ["pending", "submitted", "completed"] if is_limit else ["submitted", "completed"]
    if status["tradeStatus"] != "completed" or status["history"] != history:
        raise RuntimeError("The persisted trade has unexpected history")


def quantile(sorted_values, p):
    if not sorted_values:
        return None
    index = (len(sorted_values) - 1) * p
    lower = int(index)
    upper = min(lower + 1, len(sorted_values) - 1)
    return sorted_values[lower] + (sorted_values[upper] - sorted_values[lower]) * (index - lower)


def now_ms():
    return time.time_ns() // 1_000_000


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", choices=("rapidoris", "diefirma", "cibseven", "camunda7", "camunda8", "flowable", "kogito"))
    parser.add_argument("url")
    parser.add_argument("--clients", type=int, default=2)
    args = parser.parse_args()
    warmup = int(os.environ.get("WARMUP_SECONDS", "60"))
    measurement = int(os.environ.get("MEASURE_SECONDS", "600"))
    if args.clients <= 0 or warmup < 0 or measurement <= 0:
        parser.error("Invalid client count or timings.")
    dsn = os.environ["BENCHMARK_DATABASE_URL"]
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    with psycopg.connect(dsn, autocommit=True) as database:
        profiles = database.execute("""
            SELECT a.id,c.tax_id,c.first_name,c.last_name
            FROM benchmark_broker.account a JOIN benchmark_broker.customer c ON c.id=a.customer_id ORDER BY a.id LIMIT %s
            """, (args.clients,)).fetchall()
        securities = database.execute("SELECT symbol,last_price FROM benchmark_broker.security ORDER BY symbol LIMIT %s",
                                     (args.clients,)).fetchall()
    if len(profiles) != args.clients or len(securities) != args.clients:
        parser.error("The pilot requires a distinct account and symbol for each client.")

    warmup_at = int(os.environ.get("BENCH_WARMUP_AT_MS", now_ms() + 1000))
    measure_at = int(os.environ.get("BENCH_MEASURE_AT_MS", warmup_at + warmup * 1000))
    stop_at = int(os.environ.get("BENCH_STOP_AT_MS", measure_at + measurement * 1000))
    if measure_at != warmup_at + warmup * 1000 or stop_at != measure_at + measurement * 1000:
        parser.error("Shared benchmark window does not match the requested durations.")
    run_id = uuid.uuid4().hex[:12]
    barrier = Barrier(args.clients, timeout=10)

    def worker(index, profile, security):
        account, tax_id, first, last = profile
        ticker, price = security
        order = {"accountId": account, "executorTaxId": tax_id, "executorFirstName": first,
                 "executorLastName": last, "symbol": ticker, "side": "buy", "quantity": 1}
        engine = Engine(args.engine, args.url, token)
        transactions = {"trade_order": 0, "market_feed": 0, "trade_result": 0, "trade_status": 0}
        completed = {"market": 0, "limit": 0}
        timings = []
        sequence = 0

        def counted_start(process, **variables):
            result = engine.start(process, **variables)
            if measure_at <= now_ms() < stop_at:
                transactions[process.replace("-", "_")] += 1
            return result

        with psycopg.connect(dsn, autocommit=True) as database:
            barrier.wait()
            remaining = warmup_at - now_ms()
            if remaining <= 0:
                raise RuntimeError("Workload missed the scheduled startup. Increase --lead.")
            time.sleep(remaining / 1000)
            while (begin := now_ms()) < stop_at:
                limit = sequence % 2 == 1
                if limit:
                    price = max(Decimal("0.0100"), price - Decimal("0.0100"))
                request = f"{run_id}-{index}-{sequence}"
                sequence += 1
                complete_trade(counted_start, database, order, price, limit, request)
                end = now_ms()
                if measure_at <= end < stop_at:
                    completed["limit" if limit else "market"] += 1
                    timings.append(end - begin)
        return completed, transactions, timings

    with ThreadPoolExecutor(max_workers=args.clients) as pool:
        futures = [pool.submit(worker, index, profile, security)
                   for index, (profile, security) in enumerate(zip(profiles, securities, strict=True))]
        rows = [future.result() for future in futures]
    timings = sorted(value for _, _, times in rows for value in times)
    totals = lambda index: {key: sum(row[index][key] for row in rows) for key in rows[0][index]}
    report = {"engine": args.engine, "clients": args.clients, "warmupSeconds": warmup, "measureSeconds": measurement,
              "measurementStartedAtMs": measure_at, "measurementStoppedAtMs": stop_at,
              "completed": len(timings), "completedPerSecond": len(timings) / measurement,
              "tradeCycles": totals(0), "processCompletions": totals(1),
              "latencyMs": {f"p({p})": quantile(timings, p / 100) for p in (50, 95, 99)}}
    print(json.dumps(report, indent=2))
    raise SystemExit(0 if timings else 1)


if __name__ == "__main__":
    main()
