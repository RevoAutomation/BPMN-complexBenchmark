"""Run external BPMN service tasks using the operations generated from a benchmark package."""
import argparse
import json
import logging
import os
import re
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path


def call(url, path, data=None, *, method="POST", token=None, status=None, timeout=35):
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    request = urllib.request.Request(f"{url.rstrip('/')}/{path}", headers=headers, method=method,
                                     data=json.dumps(data).encode() if data is not None else None)
    with urllib.request.urlopen(request, timeout=timeout) as response:
        if status is not None and response.status != status:
            raise RuntimeError(f"{path}: unexpected HTTP status {response.status}")
        body = response.read()
    return json.loads(body) if body else None


def typed(variables):
    """Camunda 7 REST primitive variables. Use JSON text for composite values."""
    return {key: {"value": value, "type": (
        "Null" if value is None else "Boolean" if isinstance(value, bool) else
        "Long" if isinstance(value, int) else "Double" if isinstance(value, float) else "String"
    )} for key, value in variables.items()}


def cib_context(variables):
    flat = {key: value["value"] for key, value in variables.items()}
    payload = flat.pop("benchmarkJson", "{}")
    parts = flat.pop("benchmarkJsonParts", 0)
    if parts:
        payload = "".join(flat[f"benchmarkJsonPart{index}"] for index in range(parts))
    engine_values = {key: value for key, value in flat.items() if not key.startswith("benchmarkJsonPart")}
    # Keep exact operation values from JSON. DMN result variables occur only as engine scalars.
    return {**engine_values, **json.loads(payload)}


def cib_output(variables):
    payload = json.dumps(variables, ensure_ascii=True, allow_nan=False)
    result = {key: item for key, item in variables.items() if not isinstance(item, (list, dict))}
    if len(payload) <= 3500:
        result.update(benchmarkJson=payload, benchmarkJsonParts=0)
    else:
        chunks = [payload[i:i+3500] for i in range(0,len(payload),3500)]
        # The engine persists each String variable in a column with a finite length.
        result.update(benchmarkJson="", benchmarkJsonParts=len(chunks))
        result.update({f"benchmarkJsonPart{index}": chunk for index, chunk in enumerate(chunks)})
    return typed(result)


def execute_job(operation, variables, job_key, binding, execute):
    request_id = variables.get("benchmarkRequestId")
    if request_id is not None and (not isinstance(request_id, str) or not 1 <= len(request_id) <= 100):
        raise ValueError("benchmarkRequestId must be a string of 1 to 100 characters")
    # Retry of the same job or duplicate submission with the same benchmark request ID.
    identity = (f"{request_id}:{binding['process']}:{binding['node']}" if request_id
                else f"job:{job_key}")
    data = {key: value for key, value in variables.items() if key != "benchmarkRequestId"}
    result = execute(operation, data, identity)
    return {**variables, **result}


def poll_cib(url, worker, config, execute, token=None, batch=4, wait=500):
    jobs = call(url, "engine-rest/external-task/fetchAndLock", {
        "workerId": worker, "maxTasks": batch, "asyncResponseTimeout": wait,
        "topics": [{"topicName": topic, "lockDuration": 60000} for topic in config["topics"]]
    }, token=token)
    for job in jobs:
        path = f"engine-rest/external-task/{job['id']}"
        binding = config["topics"][job["topicName"]]
        try:
            data = execute_job(config["operations"][binding["operation"]], cib_context(job["variables"]),
                               job["id"], binding, execute)
        except Exception:
            logging.exception("Operation failed for %s", job["id"])
            call(url, f"{path}/failure", {"workerId": worker, "errorMessage": "Benchmark SQL operation failed",
                 "retries": max(0, (job["retries"] if job.get("retries") is not None else 3) - 1),
                 "retryTimeout": 1000}, token=token)
            continue
        call(url, f"{path}/complete", {"workerId": worker, "variables": cib_output(data)}, token=token)
    return len(jobs)


def poll_camunda8(url, worker, config, execute, token=None, batch=4):
    count = 0
    for topic, binding in config["topics"].items():
        jobs = call(url, "v2/jobs/activation", {"type": topic, "worker": worker, "timeout": 60000,
                    "maxJobsToActivate": batch}, token=token)["jobs"]
        for job in jobs:
            count += 1
            path = f"v2/jobs/{job['jobKey']}"
            try:
                data = execute_job(config["operations"][binding["operation"]], job["variables"],
                                   job["jobKey"], binding, execute)
            except Exception:
                logging.exception("Operation failed for %s", job["jobKey"])
                call(url, f"{path}/failure", {"errorMessage": "Benchmark SQL operation failed",
                                             "retries": max(0, job["retries"] - 1), "retryBackOff": 1000},
                     token=token)
                continue
            call(url, f"{path}/completion", {"variables": data}, token=token)
    return count


def flowable_output(variables):
    types = {str: "string", bool: "boolean", int: "long", float: "double", list: "json", dict: "json"}
    return [{"name": name, "value": value, "type": types.get(type(value))}
            for name, value in variables.items()]


def poll_flowable(url, worker, config, execute, token=None, batch=4):
    count = 0
    base = "external-job-api/acquire/jobs"
    for topic, binding in config["topics"].items():
        jobs = call(url, base, {"workerId": worker, "topic": topic,
                               "lockDuration": "PT1M", "numberOfTasks": batch}, token=token, status=200)
        for job in jobs:
            count += 1
            variables = {variable["name"]: variable["value"] for variable in job["variables"]}
            path = f"{base}/{job['id']}"
            try:
                result = execute_job(config["operations"][binding["operation"]], variables,
                                     job["id"], binding, execute)
            except Exception:
                logging.exception("Operation failed for %s", job["id"])
                retries = job.get("retries")
                call(url, f"{path}/fail", {"workerId": worker, "errorMessage": "Benchmark SQL operation failed",
                     "retries": max(0, (3 if retries is None else retries) - 1), "retryTimeout": "PT1S"},
                     token=token, status=204)
                continue
            call(url, f"{path}/complete", {"workerId": worker, "variables": flowable_output(result)},
                 token=token, status=204)
    return count


def postgres_executor(connection):
    from psycopg import sql
    from psycopg.types.json import Jsonb

    def execute(function, data, request_id):
        if not re.fullmatch(r"p_[a-f0-9]{24}_op[0-9]+", function):
            raise ValueError("Invalid compiled operation name")
        # The Worker calls a single statement and commits before it completes the job.
        return connection.execute(sql.SQL("SELECT workflow_bench.{}(%s,%s)").format(sql.Identifier(function)),
                                  (Jsonb(data), request_id)).fetchone()[0]
    return execute


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", choices=("cibseven", "camunda8", "flowable"))
    parser.add_argument("url")
    parser.add_argument("connector", type=Path)
    args = parser.parse_args()
    import psycopg

    logging.basicConfig(level=logging.INFO)
    config = json.loads(args.connector.read_text(encoding="utf-8"))
    if not config["topics"]:
        parser.error("The package has no external tasks")
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    worker_id = str(uuid.uuid4())
    poll = {"cibseven": poll_cib, "camunda8": poll_camunda8, "flowable": poll_flowable}[args.engine]
    while True:
        try:
            with psycopg.connect(os.environ["BENCHMARK_DATABASE_URL"], autocommit=True) as connection:
                execute = postgres_executor(connection)
                while True:
                    if not poll(args.url, worker_id, config, execute, token):
                        time.sleep(.05)
        except (OSError, psycopg.OperationalError):
            logging.exception("Worker lost its connection, retrying")
            time.sleep(1)


if __name__ == "__main__":
    main()
