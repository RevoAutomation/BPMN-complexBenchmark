"""Run BPMN-PDF-INVOICE against a local Camunda 8 evaluation stack."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from functools import partial
import math
import os
from pathlib import Path
import subprocess
import sys
from time import monotonic, sleep
from urllib.parse import urlsplit

import psycopg

from pilot_common import (PROCESS, add_window_options, phase_lengths, read_corpus,
                          reconcile, require_durable_commit, run_phase,
                          stage, write_report)

HERE = Path(__file__).resolve().parent
PORTABLE = HERE.parent
sys.path.insert(0, str(PORTABLE))
from deploy import external
from worker import call


def execute(url, token, definition, workers, timeout, variables):
    if any(worker.poll() is not None for worker in workers):
        raise RuntimeError("A local job worker exited.")
    result = call(url, "v2/process-instances", {
        "processDefinitionKey": definition,
        "variables": {**variables, "benchmarkRequestId": variables["invoiceRequestKey"]},
        "awaitCompletion": True,
        "requestTimeout": int(timeout * 1000),
    }, token=token, status=200, timeout=timeout + 5)
    return {"status": "completed", "instanceId": result["processInstanceKey"],
            "variables": result["variables"]}


def verify_history(db, definition, responses, timeout):
    instances = [int(result["instanceId"]) for _, result, _ in responses]
    if len(set(instances)) != len(instances):
        raise ValueError("Camunda returned duplicate process instance keys.")
    deadline = monotonic() + timeout
    while True:
        count = db.execute("""
            SELECT count(*) FROM public.process_instance AS process
            WHERE process.process_instance_key = ANY(%s) AND process.process_definition_key = %s
              AND process.state = 'COMPLETED' AND process.end_date IS NOT NULL
              AND EXISTS (SELECT FROM public.flow_node_instance AS node
                          WHERE node.process_instance_key = process.process_instance_key
                            AND node.flow_node_id = 'Posted' AND node.state = 'COMPLETED'
                            AND node.end_date IS NOT NULL)
            """, (instances, int(definition))).fetchone()[0]
        if count == len(instances):
            return
        if monotonic() >= deadline:
            raise TimeoutError(f"Camunda exported {count}/{len(instances)} completed bookings.")
        sleep(.25)


def stop_worker(worker):
    if worker.poll() is None:
        worker.terminate()
        try:
            worker.wait(timeout=5)
        except subprocess.TimeoutExpired:
            worker.kill()
            worker.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("result", type=Path)
    parser.add_argument("--clients", type=int, default=4)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--timeout", type=float, default=120)
    add_window_options(parser)
    args = parser.parse_args()
    url = os.environ.get("API_URL", "http://127.0.0.1:8080").rstrip("/")
    if urlsplit(url).hostname not in ("127.0.0.1", "::1", "localhost"):
        parser.error("Use a loopback address for the local Self-Managed evaluation.")
    dsn = os.environ.get("BENCHMARK_DATABASE_URL")
    if not dsn or min(args.clients, args.workers) < 1 or not math.isfinite(args.timeout) or args.timeout < 1:
        parser.error("Set BENCHMARK_DATABASE_URL and use positive clients, workers and timeout.")
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    model = HERE / "camunda8" / f"{PROCESS}.camunda8.bpmn"
    manifest, manifest_hash = read_corpus(args.corpus, args.validation)
    version = call(url, "v2/topology", method="GET", token=token)["gatewayVersion"]
    with psycopg.connect(dsn) as admin:
        require_durable_commit(admin)
        history = admin.execute("""
            SELECT to_regclass('public.process_instance'), to_regclass('public.flow_node_instance')
            """).fetchone()
        if not all(history):
            raise ValueError("Point BENCHMARK_DATABASE_URL to Camunda's PostgreSQL secondary store.")
        jobs = stage(admin, args.corpus, manifest, smoke=args.smoke, short=args.short)
    deployment = external(url, [model], "camunda8", token)
    definitions = [row["processDefinition"] for row in deployment["deployments"] if row.get("processDefinition")]
    if len(definitions) != 1 or definitions[0]["processDefinitionId"] != PROCESS:
        raise ValueError("Unexpected Camunda invoice model deployment.")
    definition = definitions[0]["processDefinitionKey"]
    with ExitStack() as stack:
        log = stack.enter_context(args.result.with_suffix(".workers.log").open("wb"))
        workers = []
        for _ in range(args.workers):
            worker = subprocess.Popen([sys.executable, "-u", str(PORTABLE / "worker.py"), "camunda8",
                                       url, str(model.with_name("connector.json"))], stdout=log,
                                      stderr=subprocess.STDOUT)
            workers.append(worker)
            stack.callback(stop_worker, worker)
        client = partial(execute, url, token, definition, workers, args.timeout)
        pool = stack.enter_context(ThreadPoolExecutor(max_workers=args.clients))
        clients = [client] * args.clients
        warm_seconds, measure_seconds = phase_lengths(args.smoke, args.short)
        warmup = run_phase(pool, clients, jobs["warmup"], warm_seconds)
        measurement = run_phase(pool, clients, jobs["measure"], measure_seconds)
    responses = warmup.responses + measurement.responses
    with psycopg.connect(dsn, autocommit=True) as admin:
        reconcile(admin, responses)
        verify_history(admin, definition, responses, args.timeout)
    properties = {"engineVersion": version, "clients": args.clients, "externalWorkers": args.workers,
                  "history": "rdbms", "localEvaluation": True}
    write_report(args.result, properties, manifest_hash, warmup, measurement, smoke=args.smoke)


if __name__ == "__main__":
    main()
