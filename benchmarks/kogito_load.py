"""Run a correctness-checked Simple-A or Simple-B load test against a prepared Kogito API."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import multiprocessing
from pathlib import Path
import time
import urllib.request

from portable.benchmark_profiles import add_timing_options, configure_timing, timed_name

def now_ms():
    return time.monotonic_ns() // 1_000_000


def integers(worker):
    state = (42 ^ (worker * 0x9E3779B9)) & 0xFFFFFFFF
    state = state or 1
    while True:
        state ^= (state << 13) & 0xFFFFFFFF
        state ^= state >> 17
        state ^= (state << 5) & 0xFFFFFFFF
        yield state


def client(worker, case, url, rules, gate, abort, start, measure, end):
    values = integers(worker)
    durations = []
    error = None
    try:
        gate.wait(timeout=10)
        if now_ms() >= start:
            raise RuntimeError("Client missed the shared warm-up deadline")
        time.sleep(max(0, start - now_ms()) / 1000)
        while not abort.is_set() and (started := now_ms()) < end:
            if case == "A":
                payload = {"counter": 0}
                field, expected = "counter", 3
            else:
                age = 18 + next(values) % 82
                amount = next(values) % 100001
                country = ("DE", "AT", "CH", "FR", "NL")[next(values) % 5]
                customer = ("standard", "premium", "business", "student")[next(values) % 4]
                payload = dict(age=age, amount=amount, country=country, customerType=customer)
                field = "fee"
                expected = sum(
                    row["fee"] for row in rules
                    if (row["age"] is None or row["age"][0] <= age <= row["age"][1])
                    and (row["amount"] is None or row["amount"][0] <= amount <= row["amount"][1])
                    and (row["country"] is None or row["country"] == country)
                    and (row["customerType"] is None or row["customerType"] == customer)
                )
            request = urllib.request.Request(
                url, data=json.dumps(payload).encode(), headers={"Content-Type": "application/json", "Accept": "application/json"}
            )
            with urllib.request.urlopen(request, timeout=35) as response:
                if response.status != 201 or json.load(response).get(field) != expected:
                    raise RuntimeError(f"Expected HTTP 201 and {field}={expected}")
            finished = now_ms()
            if measure <= finished < end:
                durations.append(finished - started)
    except Exception as failure:
        abort.set()
        gate.abort()
        error = f"Client {worker}: {failure}"
    return durations, error


def load_process(indices, args, rules, gate, abort, window, output):
    url = args.url.rstrip("/") + "/Scenario" + args.case
    with ThreadPoolExecutor(max_workers=len(indices)) as pool:
        jobs = [
            pool.submit(client, worker, args.case, url, rules, gate, abort, *window)
            for worker in indices
        ]
        output.send([job.result() for job in jobs])
    output.close()


def quantile(latencies, percentile):
    if not latencies:
        return None
    index = (len(latencies) - 1) * percentile
    lower = int(index)
    upper = min(lower + 1, len(latencies) - 1)
    return latencies[lower] + (latencies[upper] - latencies[lower]) * (index - lower)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("case", choices=("A", "B"))
    parser.add_argument("url", help="Base URL of the prepared Kogito API")
    parser.add_argument("--clients", type=int, required=True)
    parser.add_argument("--processes", type=int, default=4)
    add_timing_options(parser)
    parser.add_argument("--rules", type=Path, help="Reference scenario-b-rules.json")
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    configure_timing(parser, args)
    if not 1 <= args.processes <= args.clients or args.warmup < 0 or args.measure < 1:
        parser.error("Require 1 <= processes <= clients, warm-up >= 0 and measurement >= 1")
    if args.case == "B" and args.rules is None:
        parser.error("Simple-B requires --rules")
    rules = json.loads(args.rules.read_text()) if args.case == "B" else []
    context = multiprocessing.get_context("spawn")
    gate = context.Barrier(args.clients)
    abort = context.Event()
    per_process, remainder = divmod(args.clients, args.processes)
    group_sizes = [per_process + (index < remainder) for index in range(args.processes)]
    start = now_ms() + 10_000
    measure = start + args.warmup * 1000
    end = measure + args.measure * 1000
    children = []
    first = 1
    for size in group_sizes:
        receiver, sender = context.Pipe(duplex=False)
        indices = range(first, first + size)
        first = indices.stop
        process = context.Process(
            target=load_process, args=(indices, args, rules, gate, abort, (start, measure, end), sender)
        )
        process.start()
        sender.close()
        children.append((process, receiver))

    errors, latencies = [], []
    for process, receiver in children:
        try:
            if not receiver.poll(max(0, (end - now_ms()) / 1000) + 40):
                raise TimeoutError("Load process exceeded its deadline")
            for durations, error in receiver.recv():
                latencies.extend(durations)
                if error:
                    errors.append(error)
        except (EOFError, TimeoutError) as failure:
            abort.set()
            errors.append(f"Load process {process.pid}: {failure!r}")
        finally:
            receiver.close()
            process.join(timeout=5)
            if process.is_alive():
                process.terminate()
                process.join()
            if process.exitcode:
                errors.append(f"Load process {process.pid} exit status: {process.exitcode}")

    if not latencies:
        errors.append("No successful responses during measurement")
    latencies.sort()
    result = {
        "engine": "kogito", "benchmark": args.case,
        "benchmarkName": timed_name(f"BPMN-Simple-{args.case}", args.warmup, args.measure),
        "clients": args.clients,
        "loadProcesses": args.processes, "clientsPerProcess": group_sizes,
        "warmupSeconds": args.warmup, "measureSeconds": args.measure,
        "completed": len(latencies),
        "completedPerSecond": len(latencies) / args.measure if not errors else None,
        "technicalErrors": len(errors), "errors": errors,
        "latencyMs": {f"p({p})": quantile(latencies, p / 100) for p in (50, 95, 99)},
    }
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result, indent=2))
    return int(bool(errors))


if __name__ == "__main__":
    raise SystemExit(main())
