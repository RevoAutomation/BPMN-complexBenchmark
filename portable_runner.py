"""Provision and measure the portable Warehouse and Broker workloads."""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys

from run import BENCH, DOCKER, K6, ROOT, docker, readiness
from resource_report import BENCHMARK_UNITS, DockerSampler, Window, print_result_summary, write_report
from portable.benchmark_profiles import add_timing_options, configure_timing, timed_name

PORTABLE = BENCH / "portable"
sys.path.insert(0, str(PORTABLE))
from deploy import external
from kogito_api import (
    KAFGRES_IMAGE, KOGITO_IMAGE, KOGITO_AUDIT_IMAGE, audit_kogito, configure_kafgres, kogito_environment,
)
from worker import call

CASES = {"BPMN-Warehouse": ("warehouse", 5), "BPMN-Broker": ("broker", 4)}
FLOWABLE_IMAGE = "bpmn-complexbenchmark/flowable:8.0.0-656f8f2"
WORKER_IMAGE = "bpmn-complexbenchmark/external-worker:1"


def start_flowable(network, engine, worker, caps, secret, source, expected_models, args):
    docker("run", "-d", "--name", engine, "--network", network, "--network-alias", "engine",
           *caps, "-p", "127.0.0.1::8080",
           "-e", "SPRING_DATASOURCE_URL=jdbc:postgresql://pg:5432/postgres",
           "-e", "SPRING_DATASOURCE_USERNAME=postgres", "-e", "SPRING_DATASOURCE_PASSWORD=" + secret,
           "-e", f"SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE={args.pool_size}",
           "-e", "FLOWABLE_HISTORY_LEVEL=full", "-e", "JAVA_TOOL_OPTIONS=-Xmx1g", FLOWABLE_IMAGE)
    url = "http://" + address(engine, 8080)
    readiness(lambda: call(url, "process-api/repository/process-definitions", method="GET") is not None)
    models = sorted((source / "flowable").glob("*.flowable.bpmn"))
    if len(models) != expected_models:
        raise RuntimeError(f"Incomplete Flowable model set for {source.name}")
    for model in models:
        deployment = external(url, [model], "flowable")
        definition = call(url, f"process-api/repository/process-definitions?deploymentId={deployment['id']}",
                          method="GET")
        key = model.name.removesuffix(".flowable.bpmn")
        if [entry["key"] for entry in definition["data"]] != [key]:
            raise RuntimeError(f"Flowable did not deploy {key}")
    docker("run", "-d", "--name", worker, "--network", network, *caps,
           "-e", f"BENCHMARK_DATABASE_URL=postgresql://postgres:{secret}@pg:5432/postgres",
           "-e", f"WORKERS={args.workers}", "-v", f"{source / 'cibseven/connector.json'}:/app/connector.json:ro",
           WORKER_IMAGE, "bash", "-ec",
           'for ((i=0;i<WORKERS;i++)); do python worker.py flowable http://engine:8080 connector.json & done; wait -n')
    return url


def start_kogito(network, engine, caps, secret, source, pool):
    settings = kogito_environment("postgres", "postgres", secret, pool)
    docker("run", "-d", "--name", engine, "--network", network, *caps, "-p", "127.0.0.1::8080",
           *settings, "-v", f"{source / 'cibseven/connector.json'}:/app/connector.json:ro", KOGITO_IMAGE)
    url = "http://" + address(engine, 8080)
    readiness(lambda: call(url, "q/health/ready", method="GET") is not None)
    return url


def address(container, port):
    return docker("port", container, f"{port}/tcp").splitlines()[0]


def flowable_history(sql, observed):
    persisted, details = map(int, sql("""
        SELECT count(*), count(*) FILTER (WHERE EXISTS (
            SELECT FROM act_hi_detail d WHERE d.proc_inst_id_ = p.proc_inst_id_
                AND d.type_ = 'VariableUpdate' AND d.name_ = 'benchmarkRequestId'))
        FROM act_hi_procinst p WHERE p.end_time_ IS NOT NULL AND p.delete_reason_ IS NULL
    """).split("|"))
    return {"historyLevel": "full", "persistedInstances": persisted,
            "instancesWithVariableHistory": details, "passed": persisted >= observed and persisted > 0 and details == persisted}


def run_case(case, args, kind):
    family, expected_models = CASES[case]
    source = PORTABLE / family
    prefix = f"bpmn-{kind}-{secrets.token_hex(6)}"
    db, engine, worker = (f"{prefix}-{role}" for role in ("db", "engine", "worker"))
    caps = ["--cap-add", "PERFMON"] if args.cpu_cycles else []
    secret = secrets.token_hex(24)
    docker("network", "create", prefix)
    try:
        kogito = kind == "kogito"
        storage_image = KAFGRES_IMAGE if kogito else "postgres:17"
        storage_options = ["-c", "kafgres.database=postgres", "-c", "kafgres.advertised_host=pg",
                           "-c", "kafgres.storage_engine=segment", "-c", "kafgres.fsync_before_ack=on"] if kogito else []
        pooled = args.pool_size * 2 if kogito else args.pool_size + args.workers
        docker("run", "-d", "--name", db, "--network", prefix, "--network-alias", "pg",
               *caps, "-p", "127.0.0.1::5432", "-e", "POSTGRES_PASSWORD=" + secret,
               storage_image, "-c", "fsync=on", "-c", "synchronous_commit=on",
               "-c", f"max_connections={max(100, args.clients + pooled + 8)}", *storage_options)

        def sql(query):
            return docker("exec", "-i", db, "psql", "-XqAt", "-U", "postgres", "-v",
                          "ON_ERROR_STOP=1", source=query, timeout=300)

        readiness(lambda: subprocess.run([DOCKER, "exec", db, "pg_isready", "-h", "127.0.0.1", "-U", "postgres"],
                                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0)
        storage = json.loads(sql("""SELECT json_build_object('fsync', current_setting('fsync'),
            'synchronous_commit', current_setting('synchronous_commit'), 'version', current_setting('server_version'))"""))
        if storage["fsync"] != "on" or storage["synchronous_commit"] != "on":
            raise RuntimeError("The benchmark database must acknowledge durable commits.")
        kafgres = configure_kafgres(sql) if kogito else None
        sql((source / "schema.sql").read_text())
        sql((source / "cibseven/worker.sql").read_text())

        dsn = f"postgresql://postgres:{secret}@{address(db, 5432)}/postgres"
        if family == "warehouse":
            sql(f"\\set warehouses {args.warehouses}\n\\set seed 42\n" + (BENCH / "seed-oltp.sql").read_text())
            dataset = {"warehouses": args.warehouses, "seed": 42}
            command = [K6, "run", "--quiet", str(PORTABLE / "load.js")]
            clients = args.clients
        else:
            sql(f"\\set accounts {max(100, args.clients)}\n"
                f"\\set symbols {max(2, args.clients)}\n" + (source / "seed.sql").read_text())
            dataset = {"generator": "synthetic-broker-v1",
                       "customers": int(sql("SELECT count(*) FROM benchmark_broker.customer")),
                       "symbols": int(sql("SELECT count(*) FROM benchmark_broker.security"))}
            clients = args.clients

        services = {"engine": engine, "postgres": db}
        if kogito:
            url = start_kogito(prefix, engine, caps, secret, source, args.pool_size)
        else:
            url = start_flowable(prefix, engine, worker, caps, secret, source, expected_models, args)
            services["external_workers"] = worker
        env = dict(os.environ, ENGINE=kind, API_URL=url, BENCHMARK_DATABASE_URL=dsn,
                   RUN_ID=prefix, WAREHOUSES=str(args.warehouses), CLIENTS=str(clients),
                   SEED="42", THINK_SECONDS="0", BENCHMARK_ENGINE_TOKEN="",
                   WARMUP_SECONDS=str(args.warmup), MEASURE_SECONDS=str(args.measure))
        if family == "broker":
            command = [sys.executable, str(source / "load.py"), kind, url, "--clients", str(clients)]

        name = timed_name(case, args.warmup, args.measure)
        print(f"{name}: {clients} clients, {args.warmup}s warm-up, {args.measure}s measurement", flush=True)
        with ExitStack() as stack:
            sampler = DockerSampler(stack, services, args.cpu_cycles)
            result = sampler.run(Window.schedule(args.warmup, args.measure, args.lead), command,
                                 env, BENCHMARK_UNITS[case])
        observed = sum(result["processCompletions"].values()) if family == "broker" else result["completed"]
        if kogito:
            validation = audit_kogito(docker, prefix, sql, family, observed)
            version = "Kogito 10.2.0 / Quarkus 3.27.2 JVM"
            details = {"kafgres": kafgres, "actionPoolSize": args.pool_size}
        else:
            validation = flowable_history(sql, observed)
            version = "8.0.0"
            details = {"externalWorkerProcesses": args.workers}
        if not validation["passed"]:
            result["exit_code"] = 1
            result.pop("resources")
        return result | details | {"benchmark": case, "benchmarkName": name, "warmupSeconds": args.warmup,
                                   "measurementSeconds": args.measure, "engineVersion": version, "dataset": dataset,
                                   "postgres": storage, "clients": clients, "poolSize": args.pool_size,
                                   "validation": validation}
    except Exception:
        for container in ((engine,) if kogito else (engine, worker)):
            subprocess.run([DOCKER, "logs", "--tail", "30", container], stdout=sys.stderr,
                           check=False, timeout=15)
        raise
    finally:
        subprocess.run([DOCKER, "rm", "-fv", worker, engine, db], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, check=False)
        subprocess.run([DOCKER, "network", "rm", prefix], stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, check=False)


def main(kind):
    parser = argparse.ArgumentParser(description=f"Run BPMN-Warehouse and BPMN-Broker with {kind}.")
    parser.add_argument("--case", choices=CASES, nargs="+", default=list(CASES))
    add_timing_options(parser)
    parser.add_argument("--clients", type=int, default=32)
    parser.add_argument("--warehouses", type=int, default=2)
    parser.add_argument("--pool-size", type=int, default=32)
    if kind == "flowable":
        parser.add_argument("--workers", type=int, default=8)
    else:
        parser.set_defaults(workers=0)
    parser.add_argument("--lead", type=int, default=12)
    parser.add_argument("--cpu-cycles", action=argparse.BooleanOptionalAction, default=True)
    parser.add_argument("--output", type=Path, default=ROOT / "out" / kind)
    args = parser.parse_args()
    configure_timing(parser, args)
    if args.warmup < 0 or min(args.measure, args.clients, args.warehouses, args.pool_size, args.lead) < 1 or (kind == "flowable" and args.workers < 1):
        parser.error("Use positive limits and a non-negative warm-up.")
    images = [(FLOWABLE_IMAGE, "flowable"), (WORKER_IMAGE, "external-worker")]
    if kind == "kogito":
        if subprocess.run([DOCKER, "image", "inspect", KAFGRES_IMAGE],
                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode:
            subprocess.run(["bash", str(ROOT / "docker/prepare-kafgres.sh")], check=True)
        images = [(KOGITO_IMAGE, "kogito"), (KOGITO_AUDIT_IMAGE, "kogito-audit")]
    for image, file in images:
        subprocess.run([DOCKER, "build", "-t", image, "-f", str(ROOT / f"docker/{file}.Dockerfile"), str(ROOT)],
                       check=True)
    args.output.mkdir(parents=True, exist_ok=True)
    failed = False
    for case in args.case:
        result = run_case(case, args, kind)
        name = result["benchmarkName"]
        write_report(result, args.output / f"{name}.json")
        if not result["exit_code"]:
            print_result_summary(result)
        failed |= bool(result["exit_code"])
        if result["exit_code"]:
            print(f"{name}: invalid run (see JSON report)", flush=True)
        else:
            print(f"{name}: {result['resources']['completed']} verified completions", flush=True)
    return int(failed)
