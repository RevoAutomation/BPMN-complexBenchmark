"""Run the timed e-invoice benchmark with an external-task engine."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager
from functools import partial
import math
import os
from pathlib import Path
import subprocess
import sys
from time import monotonic, sleep
from urllib.parse import quote, urlencode

import psycopg

from pilot_common import (
    add_window_options, phase_lengths, run_measurement,
    PROCESS, read_corpus, reconcile, require_durable_commit, run_phase, stage, write_report,
)

PORTABLE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PORTABLE))
from deploy import external
from worker import call, cib_context, cib_output, flowable_output


@contextmanager
def external_workers(engine, count, url, connector, log_path):
    with log_path.open("wb") as log:
        children = []
        try:
            container = os.environ.get("BENCHMARK_INVOICE_WORKER_CONTAINER")
            if container:
                command = [os.environ.get("DOCKER_BIN", "docker"), "exec", container, "python", "-u",
                           "/portable/worker.py", engine, "http://engine:8080", "/compiled/connector.json"]
            else:
                command = [sys.executable, "-u", str(PORTABLE / "worker.py"), engine, url, str(connector)]
            for _ in range(count):
                children.append(subprocess.Popen(
                    command, stdout=log, stderr=subprocess.STDOUT,
                ))
            yield children
        finally:
            for child in children:
                if child.poll() is None:
                    child.terminate()
            for child in children:
                try:
                    child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    child.kill()
                    child.wait()


def execute_cib(url, token, definition_id, children, interval, timeout, variables):
    key = variables["invoiceRequestKey"]
    payload = {**variables, "benchmarkRequestId": key}
    definition = quote(definition_id, safe="")
    started = call(url, f"engine-rest/process-definition/{definition}/start",
                   {"businessKey": key, "variables": cib_output(payload)}, token=token)
    instance = started["id"]
    deadline = monotonic() + timeout
    history_query = urlencode({"processInstanceId": instance, "finished": "true"})
    variable_query = urlencode({"processInstanceId": instance, "deserializeValues": "false"})
    while monotonic() < deadline:
        if any(child.poll() is not None for child in children):
            raise RuntimeError("An external-task worker exited. See the worker log.")
        history = call(url, f"engine-rest/history/process-instance?{history_query}", method="GET", token=token)
        if history:
            if len(history) != 1 or history[0]["id"] != instance or history[0]["state"] != "COMPLETED":
                raise RuntimeError(f"Unexpected process terminal status for {key}: {history}")
            values = call(url, f"engine-rest/history/variable-instance?{variable_query}", method="GET", token=token)
            return {"status": "completed", "instanceId": instance,
                    "variables": cib_context({item["name"]: item for item in values})}
        sleep(interval)
    raise TimeoutError(f"{key} did not complete within {timeout:g}s (instance {instance}).")


def verify_cib_history(db, definition, responses):
    instance_ids = [response["instanceId"] for _, response, _ in responses]
    count = db.execute("""
        SELECT count(*) FROM act_hi_procinst p
        WHERE p.id_ = ANY(%s) AND p.proc_def_id_ = %s AND p.end_time_ IS NOT NULL
            AND p.state_ = 'COMPLETED'
            AND EXISTS (SELECT FROM act_hi_actinst a WHERE a.proc_inst_id_ = p.id_
                AND a.act_id_ = 'Posted' AND a.end_time_ IS NOT NULL)
        """, (instance_ids, definition)).fetchone()[0]
    if count != len(responses):
        raise ValueError("Persisted process history does not match the successful bookings.")


def execute_camunda8(url, token, definition_id, children, timeout, variables):
    if any(child.poll() is not None for child in children):
        raise RuntimeError("An external-task worker exited. See the worker log.")
    result = call(url, "v2/process-instances", {
        "processDefinitionKey": definition_id,
        "variables": {**variables, "benchmarkRequestId": variables["invoiceRequestKey"]},
        "awaitCompletion": True,
        "requestTimeout": int(timeout * 1000),
    }, token=token, status=200, timeout=timeout + 5)
    return {"status": "completed", "instanceId": result["processInstanceKey"], "variables": result["variables"]}


def verify_camunda8_history(db, definition, responses, timeout):
    instance_ids = [int(response["instanceId"]) for _, response, _ in responses]
    if len(set(instance_ids)) != len(responses):
        raise ValueError("Camunda 8 returned duplicate process instance keys.")
    deadline = monotonic() + timeout
    while True:
        count = db.execute("""
            SELECT count(*) FROM public.process_instance p
            WHERE p.process_instance_key = ANY(%s) AND p.process_definition_key = %s
                AND p.state = 'COMPLETED' AND p.end_date IS NOT NULL
                AND EXISTS (SELECT FROM public.flow_node_instance n
                    WHERE n.process_instance_key = p.process_instance_key
                        AND n.flow_node_id = 'Posted' AND n.state = 'COMPLETED' AND n.end_date IS NOT NULL)
            """, (instance_ids, int(definition))).fetchone()[0]
        if count == len(responses):
            return
        if monotonic() >= deadline:
            raise TimeoutError(f"Camunda 8 exported {count}/{len(responses)} booked instances before the history deadline.")
        sleep(.25)


def execute_flowable(url, token, definition_id, children, interval, timeout, variables):
    key = variables["invoiceRequestKey"]
    payload = {**variables, "benchmarkRequestId": key}
    started = call(url, "process-api/runtime/process-instances", {
        "processDefinitionId": definition_id, "businessKey": key, "variables": flowable_output(payload),
    }, token=token, status=201)
    instance = started["id"]
    deadline = monotonic() + timeout
    history_path = f"process-api/history/historic-process-instances/{quote(instance, safe='')}"
    variable_query = urlencode({"processInstanceId": instance, "size": 100})
    while monotonic() < deadline:
        if any(child.poll() is not None for child in children):
            raise RuntimeError("An external-task worker exited. See the worker log.")
        history = call(url, history_path, method="GET", token=token)
        if history.get("endTime"):
            if history.get("deleteReason") or history["id"] != instance:
                raise RuntimeError(f"Unexpected Flowable terminal status for {key}: {history}")
            page = call(url, f"process-api/history/historic-variable-instances?{variable_query}",
                        method="GET", token=token)
            if page["total"] != len(page["data"]):
                raise RuntimeError(f"Incomplete Flowable variables for {key}.")
            values = [item["variable"] for item in page["data"]]
            return {"status": "completed", "instanceId": instance,
                    "variables": {variable["name"]: variable["value"] for variable in values}}
        sleep(interval)
    raise TimeoutError(f"{key} did not complete within {timeout:g}s (Flowable instance {instance}).")


def verify_flowable_history(db, definition, responses):
    instance_ids = [response["instanceId"] for _, response, _ in responses]
    count = db.execute("""
        SELECT count(*) FROM public.act_hi_procinst p
        WHERE p.proc_inst_id_ = ANY(%s) AND p.proc_def_id_ = %s AND p.end_time_ IS NOT NULL
            AND p.delete_reason_ IS NULL
            AND EXISTS (SELECT FROM public.act_hi_actinst a WHERE a.proc_inst_id_ = p.proc_inst_id_
                AND a.act_id_ = 'Posted' AND a.end_time_ IS NOT NULL)
            AND EXISTS (SELECT FROM public.act_hi_detail d WHERE d.proc_inst_id_ = p.proc_inst_id_
                AND d.type_ = 'VariableUpdate' AND d.name_ = 'invoiceOutcome')
        """, (instance_ids, definition)).fetchone()[0]
    if count != len(responses):
        raise ValueError(f"Flowable full history contains {count}/{len(responses)} booked instances.")


ENGINES = {"cibseven": ("CIB seven", "CIBSEVEN_URL"),
           "operaton": ("Operaton", "OPERATON_URL"),
           "camunda8": ("Camunda 8", "CAMUNDA8_URL"),
           "flowable": ("Flowable", "FLOWABLE_URL")}


def deploy_model(engine, url, model, token):
    if engine == "camunda8":
        version = call(url, "v2/topology", method="GET", token=token)["gatewayVersion"]
        deployment = external(url, [model], "camunda8", token)
        definitions = [item["processDefinition"] for item in deployment["deployments"] if item.get("processDefinition")]
        if len(definitions) == 1 and definitions[0]["processDefinitionId"] == PROCESS:
            return version, definitions[0]["processDefinitionKey"]
    elif engine == "flowable":
        version = call(url, "process-api/management/engine", method="GET", token=token)["version"]
        deployment = external(url, [model], "flowable", token)
        query = urlencode({"deploymentId": deployment["id"]})
        definitions = call(url, f"process-api/repository/process-definitions?{query}", method="GET", token=token)["data"]
        if len(definitions) == 1 and definitions[0]["key"] == PROCESS:
            return version, definitions[0]["id"]
    else:
        version = call(url, "engine-rest/version", method="GET", token=token)["version"]
        deployment = external(url, [model], "cibseven", token)
        definitions = list(deployment["deployedProcessDefinitions"].values())
        if len(definitions) == 1 and definitions[0]["key"] == PROCESS:
            return version, definitions[0]["id"]
    raise RuntimeError(f"Unexpected {ENGINES[engine][0]} deployment: {deployment}")


def require_history(db, engine):
    if engine == "camunda8":
        tables = db.execute("""
            SELECT to_regclass('public.process_instance'), to_regclass('public.flow_node_instance'),
                to_regclass('public.exporter_position')
            """).fetchone()
        if not all(tables):
            raise ValueError("Configure Camunda 8 RDBMS secondary storage in the benchmark database.")
        return
    if engine == "flowable":
        tables = db.execute("""
            SELECT to_regclass('public.act_hi_procinst'), to_regclass('public.act_hi_actinst'),
                to_regclass('public.act_hi_detail')
            """).fetchone()
        if not all(tables):
            raise ValueError("Configure Flowable history in the benchmark database.")
        return
    history = db.execute("SELECT value_ FROM act_ge_property WHERE name_ = 'historyLevel'").fetchone()
    if history != ("3",):
        raise ValueError(f"Configure {ENGINES[engine][0]} with full history in the benchmark database.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path, help="Compiler output containing the engine model and connector.json")
    parser.add_argument("corpus", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("result", type=Path)
    parser.add_argument("--engine", choices=ENGINES, default="cibseven")
    parser.add_argument("--clients", type=int, default=4)
    add_window_options(parser)
    parser.add_argument("--workers", type=int, default=4)
    parser.add_argument("--poll-interval", type=float, default=.02, help="Seconds between history queries for CIB seven, Operaton or Flowable")
    parser.add_argument("--timeout", type=float, default=120, help="Seconds to wait for each instance or for Camunda 8 history export")
    args = parser.parse_args()
    if (min(args.clients, args.workers) < 1
            or not math.isfinite(args.poll_interval) or args.poll_interval <= 0
            or not math.isfinite(args.timeout) or args.timeout < .001):
        parser.error("Use positive client and worker counts, a positive polling interval and a timeout of at least 1 ms.")
    engine = args.engine
    label, url_var = ENGINES[engine]
    url = os.environ.get(url_var) or os.environ.get("BENCHMARK_ENGINE_URL")
    db_url = os.environ.get("BENCHMARK_DATABASE_URL")
    if not url or not db_url:
        parser.error(f"Set {url_var} (or BENCHMARK_ENGINE_URL) and BENCHMARK_DATABASE_URL.")
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    worker_engine = "cibseven" if engine == "operaton" else engine
    model = args.build / f"{PROCESS}.{worker_engine}.bpmn"
    connector = args.build / "connector.json"
    if not model.is_file() or not connector.is_file():
        parser.error("Compile the BPMN package before running the benchmark.")
    manifest, manifest_hash = read_corpus(args.corpus, args.validation)
    with psycopg.connect(db_url) as admin:
        require_durable_commit(admin)
        require_history(admin, engine)
        database = admin.execute("SELECT version()").fetchone()[0]
        jobs = stage(admin, args.corpus, manifest, smoke=args.smoke, short=args.short)

    version, definition_id = deploy_model(engine, url, model, token)
    properties = {"engineVersion": f"{label} {version}", "databaseVersion": database,
                  "clients": args.clients, "externalWorkers": args.workers}
    with external_workers(worker_engine, args.workers, url, connector, args.result.with_suffix(".workers.log")) as workers:
        if engine == "camunda8":
            client = partial(execute_camunda8, url, token, definition_id, workers, args.timeout)
            properties["history"] = "rdbms"
        else:
            execute = execute_flowable if engine == "flowable" else execute_cib
            client = partial(execute, url, token, definition_id, workers, args.poll_interval, args.timeout)
            properties.update(history="full", historyPollIntervalMs=args.poll_interval * 1000)
        clients = [client] * args.clients
        with ThreadPoolExecutor(max_workers=args.clients) as executor:
            warm_seconds, measure_seconds = phase_lengths(args.smoke, args.short)
            warmup = run_phase(executor, clients, jobs["warmup"], warm_seconds)
            measurement, resources = run_measurement(executor, clients, jobs["measure"], measure_seconds)

    responses = warmup.responses + measurement.responses
    with psycopg.connect(db_url, autocommit=True) as admin:
        reconcile(admin, responses)
        if engine == "camunda8":
            verify_camunda8_history(admin, definition_id, responses, args.timeout)
        elif engine == "flowable":
            verify_flowable_history(admin, definition_id, responses)
        else:
            verify_cib_history(admin, definition_id, responses)
    write_report(args.result, properties | resources, manifest_hash, warmup, measurement, smoke=args.smoke)


if __name__ == "__main__":
    main()
