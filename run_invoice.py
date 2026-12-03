"""Run the timed PDF invoice benchmark in fresh containers for each engine."""
import argparse
from collections import Counter
from hashlib import sha256
import json
import os
from pathlib import Path
import secrets
import signal
import socket
import subprocess
import sys
from contextlib import ExitStack, contextmanager, nullcontext
import time
import traceback
import tempfile
from urllib.error import URLError

from datetime import datetime, timezone

from run import BENCH, DOCKER
from resource_report import DockerSampler, Window, print_result_summary, resource_report, result_summary
from portable_runner import FLOWABLE_IMAGE, WORKER_IMAGE, address

HERE = Path(__file__).resolve().parent
PORTABLE = BENCH / "portable"
INVOICE = PORTABLE / "pdf-invoice"
sys.path.insert(0, str(PORTABLE))
sys.path.insert(0, str(INVOICE))
from kogito_api import KAFGRES_IMAGE, configure_kafgres
from benchmark_profiles import timed_name
from pilot_common import PROCESS, phase_lengths, short_warmup_files
from worker import call

ENGINES = ("revodb", "cibseven", "operaton", "flowable", "kogito")
ADAPTERS = {
    "cibseven": "diefirma-bench-cibseven:2.2.0-feel1.19.6",
    "operaton": "rapidoris-bench-operaton:656f8f2",
    "flowable": FLOWABLE_IMAGE,
}
KOGITO_APP = "bpmn-complexbenchmark/kogito-invoice:10.2.0"
KOGITO_DRIVER = "bpmn-complexbenchmark/kogito-invoice-driver:1"
REVODB_IMAGE = os.environ.get("REVODB_BENCH_IMAGE", "revodb:invoice-demo")


def fixtures(root, *, short=False):
    manifest = json.loads((root / "corpus/manifest.json").read_bytes())
    validation = json.loads((root / "fixture-validation.json").read_bytes())
    counts = Counter(entry["phase"] for entry in manifest["files"])
    accepted = {entry["file"]: entry["sha256"] for entry in validation["files"] if entry["valid"]}
    declared = {entry["file"]: entry["pdfSha256"] for entry in manifest["files"]}
    if (set(counts) != {"warmup", "measure"} or not validation["valid"]
            or accepted != declared or len(accepted) != len(manifest["files"])
            or len(validation["files"]) != len(declared)
            or not all((root / "corpus" / name).is_file() for name in declared)):
        raise ValueError(f"{root} does not contain the expected validated corpus.")
    if short:
        warmup_count = len(short_warmup_files(manifest["files"]))
        return {"warmup": warmup_count, "measure": len(declared) - warmup_count}
    return dict(counts)


def docker(*args, input=None, timeout=120):
    return subprocess.check_output([DOCKER, *args], input=input, text=True, timeout=timeout).strip()


def cleanup(command):
    subprocess.run(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False, timeout=30)


def utc():
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def save(path, data):
    pending = path.with_suffix(".tmp")
    pending.write_text(json.dumps(data, indent=2) + "\n")
    pending.replace(path)


def wait_for(probe, service, timeout=90):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        try:
            if probe():
                return
        except (OSError, URLError):
            pass
        time.sleep(0.3)
    raise RuntimeError(f"Timed out waiting for {service}")


def tcp_ready(address):
    host, port = address.rsplit(":", 1)
    with socket.create_connection((host, int(port)), timeout=2):
        return True


def app_environment(engine, password):
    jdbc = "jdbc:postgresql://pg:5432/hugo"
    if engine == "kogito":
        return {"QUARKUS_DATASOURCE_JDBC_URL": jdbc, "QUARKUS_DATASOURCE_USERNAME": "hugo_admin",
                "QUARKUS_DATASOURCE_PASSWORD": password, "QUARKUS_DATASOURCE_JDBC_MAX_SIZE": "32",
                "KAFKA_BOOTSTRAP_SERVERS": "pg:9092"}
    return {"SPRING_DATASOURCE_URL": jdbc, "SPRING_DATASOURCE_USERNAME": "hugo_admin",
            "SPRING_DATASOURCE_PASSWORD": password, "SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE": "32"}


def prepare(engines):
    for engine in engines:
        if engine in ("cibseven", "operaton"):
            docker("build", "--build-arg", f"ENGINE={engine}", "-t", ADAPTERS[engine],
                   "-f", str(HERE / "docker/invoice-spring.Dockerfile"), str(HERE), timeout=1800)
        elif engine == "flowable":
            docker("build", "-t", FLOWABLE_IMAGE, "-f", str(HERE / "docker/flowable.Dockerfile"), str(HERE), timeout=1800)
        elif engine == "kogito":
            subprocess.run(["bash", str(HERE / "docker/prepare-kafgres.sh")], check=True)
            docker("build", "-t", KOGITO_APP, "-f", str(HERE / "docker/invoice-kogito.Dockerfile"),
                   str(INVOICE / "kogito"), timeout=1800)
            docker("build", "-t", KOGITO_DRIVER, "-f", str(HERE / "docker/invoice-driver.Dockerfile"),
                   str(INVOICE), timeout=600)
    if set(engines) & ADAPTERS.keys():
        docker("pull", "postgres:17", timeout=600)
    if set(engines) & ADAPTERS.keys():
        docker("build", "-t", WORKER_IMAGE, "-f", str(HERE / "docker/external-worker.Dockerfile"), str(HERE), timeout=600)


def selected_images(engines):
    names = {}
    if set(engines) - {"revodb", "kogito"}:
        names["postgres"] = "postgres:17"
    for engine in engines:
        if engine == "revodb":
            names[engine] = REVODB_IMAGE
        elif engine == "kogito":
            names |= {"kafgres": KAFGRES_IMAGE, "kogito": KOGITO_APP, "kogitoDriver": KOGITO_DRIVER}
        else:
            names[engine] = ADAPTERS[engine]
    if set(engines) & ADAPTERS.keys():
        names["externalWorker"] = WORKER_IMAGE
    return {name: {"tag": image, "id": docker("image", "inspect", image, "--format", "{{.Id}}")}
            for name, image in names.items()}


def run_pilot(command, env, budget, observe=None):
    deadline = time.monotonic() + budget
    with subprocess.Popen(command, env=env, start_new_session=True) as process:
        try:
            with observe(process, deadline) if observe else nullcontext():
                status = process.wait(timeout=max(0, deadline - time.monotonic()))
                if status:
                    raise subprocess.CalledProcessError(status, command[0])
        except BaseException:
            for stop_signal in (signal.SIGTERM, signal.SIGKILL):
                try:
                    os.killpg(process.pid, stop_signal)
                except ProcessLookupError:
                    break
                if stop_signal == signal.SIGTERM:
                    try:
                        process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        pass
            raise



@contextmanager
def observe_kogito(process, deadline, sync, services, seconds, result):
    with ExitStack() as stack:
        sampler = DockerSampler(stack, services, True)
        while not (sync / "ready").exists():
            if process.poll() is not None:
                raise RuntimeError("The Kogito driver exited before resource sampling could start.")
            if time.monotonic() >= deadline:
                raise TimeoutError("The Kogito driver did not reach its measurement window.")
            time.sleep(0.05)
        window = Window.schedule(0, seconds, 3)
        with sampler.capture(window) as samples:
            save(sync / "window.json", {"start": window.start, "end": window.end})
            yield
        report = json.loads(result.read_bytes())
        if report["measurementWindow"] != {"start": window.start, "end": window.end}:
            raise ValueError("The Kogito driver and sampler used different measurement windows.")
        report["resources"] = resource_report(
            window, samples, report["measurement"]["correct"], "booked_invoice", True, True, {})
        if getattr(sampler, "block_device", None):
            report["resources"]["block_device"] = sampler.block_device
        save(result, report)


def invoice_case(engine, root, build, result, budget, instance_timeout, *, smoke, short):
    prefix = f"overnight-invoice-{engine}-{secrets.token_hex(5)}"
    database, api, driver = (f"{prefix}-{role}" for role in ("db", "api", "driver"))
    worker = f"{prefix}-worker"
    measure_resources = not smoke
    services = {"postgres": database}
    password = secrets.token_hex(24)
    database_image = {"revodb": REVODB_IMAGE, "kogito": KAFGRES_IMAGE}.get(engine, "postgres:17")
    settings = ["-c", "fsync=on", "-c", "synchronous_commit=on",
                "-c", "listen_addresses=*", "-c", "max_connections=100"]
    if engine == "kogito":
        settings += ["-c", "kafgres.database=hugo", "-c", "kafgres.advertised_host=pg",
                     "-c", "kafgres.storage_engine=segment", "-c", "kafgres.fsync_before_ack=on"]
    docker("network", "create", prefix)
    started = []
    caps = ["--cap-add", "PERFMON"] if measure_resources else []
    try:
        docker("run", "-d", "--name", database, "--network", prefix, "--network-alias", "pg", *caps,
               "-p", "127.0.0.1::5432", "-e", "POSTGRES_USER=hugo_admin", "-e", "POSTGRES_DB=hugo",
               "-e", "POSTGRES_PASSWORD=" + password, database_image, *settings)
        started.append(database)

        def sql(query):
            return docker("exec", "-i", database, "psql", "-XqAt", "-U", "hugo_admin", "-d", "hugo",
                          "-v", "ON_ERROR_STOP=1", input=query, timeout=300)

        wait_for(lambda: subprocess.run([DOCKER, "exec", database, "pg_isready", "-h", "127.0.0.1",
                                        "-U", "hugo_admin", "-d", "hugo"], stdout=subprocess.DEVNULL,
                                       stderr=subprocess.DEVNULL).returncode == 0, "invoice database")
        if sql("SELECT current_setting('fsync') || ':' || current_setting('synchronous_commit')") != "on:on":
            raise RuntimeError("The PDF invoice benchmark requires durable commits")
        if engine == "kogito":
            configure_kafgres(sql)
        for file in (INVOICE / "schema.sql", INVOICE / "functions.sql",
                     build / "worker.sql", INVOICE / "smoke.sql"):
            sql(file.read_text())

        db_address = address(database, 5432)
        url = f"postgresql://hugo_admin:{password}@{db_address}/hugo"
        env = os.environ.copy()
        for key in ("BENCHMARK_ENGINE_TOKEN", "CIBSEVEN_URL", "OPERATON_URL", "FLOWABLE_URL",
                    "KOGITO_URL", "BENCHMARK_ENGINE_URL"):
            env.pop(key, None)
        env["BENCHMARK_DATABASE_URL"] = url
        corpus = [str(root / "corpus"), str(root / "fixture-validation.json"), str(result)]
        if engine == "revodb":
            runner_secret = secrets.token_hex(24)
            sql((build / "revodb-bind.sql").read_text())
            sql(f"""CREATE ROLE invoice_benchmark_runner LOGIN PASSWORD '{runner_secret}' IN ROLE rapidoris_runner;
                    INSERT INTO rapidoris.actor_login(login_role, actor_id)
                    VALUES ('invoice_benchmark_runner', '00000000-0000-4000-8000-000000000001');""")
            env["REVODB_RUNNER_URL"] = f"postgresql://invoice_benchmark_runner:{runner_secret}@{address(database, 5432)}/hugo"
            command = [sys.executable, str(INVOICE / "pilot_revodb.py"), *corpus, "--clients", "4"]
        else:
            props = app_environment(engine, password)
            if engine == "kogito":
                props["JAVA_TOOL_OPTIONS"] = "-Xmx1g"
            if engine == "flowable":
                props["FLOWABLE_HISTORY_LEVEL"] = "full"
            options = [arg for key, value in props.items() for arg in ("-e", f"{key}={value}")]
            docker("run", "-d", "--name", api, "--network", prefix, "--network-alias", "engine", *caps,
                   "-p", "127.0.0.1::8080", *options, KOGITO_APP if engine == "kogito" else ADAPTERS[engine])
            started.append(api)
            endpoint = "http://" + address(api, 8080)
            env["BENCHMARK_ENGINE_URL"] = endpoint
            check = {"kogito": "q/health/ready", "flowable": "process-api/management/engine"}.get(engine, "engine-rest/version")
            wait_for(lambda: call(endpoint, check, method="GET") is not None, f"{engine} invoice API", 180)
            services["api"] = api
            if engine == "kogito":
                command = [DOCKER, "run", "--rm", "--name", driver, "--network", prefix,
                           "--user", f"{os.getuid()}:{os.getgid()}",
                           "-v", f"{PORTABLE}:/portable:ro", "-v", f"{root}:/fixtures:ro",
                           "-v", f"{result.parent}:/results",
                           "-e", f"BENCHMARK_DATABASE_URL=postgresql://hugo_admin:{password}@pg:5432/hugo",
                           "-e", "BENCHMARK_ENGINE_URL=http://engine:8080",
                           "-e", "KAFKA_BOOTSTRAP_SERVERS=pg:9092", KOGITO_DRIVER,
                           "python", "/portable/pdf-invoice/pilot_kogito.py", "/fixtures/corpus",
                           "/fixtures/fixture-validation.json", "/results/" + result.name,
                           "--clients", "4", "--timeout", str(instance_timeout)]
            else:
                if measure_resources:
                    dsn = f"postgresql://hugo_admin:{password}@pg:5432/hugo"
                    docker("run", "-d", "--name", worker, "--network", prefix, *caps,
                           "-v", f"{PORTABLE}:/portable:ro", "-v", f"{build}:/compiled:ro",
                           "-e", "BENCHMARK_DATABASE_URL=" + dsn, "--entrypoint", "sleep",
                           WORKER_IMAGE, "infinity")
                    started.append(worker)
                    services["external_workers"] = worker
                    env["BENCHMARK_INVOICE_WORKER_CONTAINER"] = worker
                command = [sys.executable, str(INVOICE / "pilot_external.py"), str(build), *corpus,
                           "--engine", engine, "--clients", "4", "--workers", "4",
                           "--timeout", str(instance_timeout)]
        if measure_resources and engine != "kogito":
            env["BENCHMARK_RESOURCE_CONTAINERS"] = json.dumps(services)
        if short:
            command.append("--short")
        if smoke:
            command.append("--smoke")
        if engine != "kogito":
            wait_for(lambda: tcp_ready(db_address), f"invoice database at {db_address}", 30)
        if measure_resources and engine == "kogito":
            with tempfile.TemporaryDirectory(prefix="invoice-sampling-") as directory:
                sync = Path(directory)
                command[2:2] = ["-v", f"{sync}:/sampling", "-e", "BENCHMARK_RESOURCE_SYNC=/sampling"]
                _, measure_seconds = phase_lengths(smoke, short)
                run_pilot(command, env, budget, lambda process, deadline: observe_kogito(
                    process, deadline, sync, services, measure_seconds, result))
        else:
            run_pilot(command, env, budget)
    except BaseException:
        for name in started:
            subprocess.run([DOCKER, "logs", "--tail", "30", name], check=False, timeout=15)
        raise
    finally:
        cleanup([DOCKER, "rm", "-fv", driver, worker, api, database])
        cleanup([DOCKER, "network", "rm", prefix])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    parser.add_argument("--engines", nargs="+", choices=ENGINES, default=ENGINES)
    parser.add_argument("--corpus", type=Path, help="Directory with corpus/ and fixture-validation.json")
    parser.add_argument("--budget-minutes", type=int, default=90, help="Invoice phase maximum per engine")
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--prepare", action="store_true")
    action.add_argument("--check", action="store_true")
    action.add_argument("--smoke", action="store_true")
    parser.add_argument("--short", action="store_true", help="Run the -1M profile (15 s warm-up, 60 s measurement).")
    args = parser.parse_args()
    if args.short and (args.smoke or args.prepare):
        parser.error("--short selects a scored profile and cannot be used with --smoke or --prepare.")
    if args.prepare:
        prepare(args.engines)
        return 0
    if args.budget_minutes < 1:
        parser.error("--budget-minutes must be positive")
    configured = args.corpus or os.environ.get("BPMN_INVOICE_CORPUS")
    if not configured:
        parser.error("Set --corpus or BPMN_INVOICE_CORPUS.")
    root = Path(configured).resolve()
    if not (root / "corpus/manifest.json").is_file() or not (root / "fixture-validation.json").is_file():
        parser.error(f"No validated corpus at {root}. Set BPMN_INVOICE_CORPUS or --corpus.")
    reserve = fixtures(root, short=args.short)
    warmup, measured = phase_lengths(args.smoke, args.short)
    benchmark_name = timed_name(PROCESS, warmup, measured)
    if args.budget_minutes * 60 <= warmup + measured:
        parser.error("The safety timeout must exceed the combined phase lengths.")
    images = selected_images(args.engines)
    if args.check:
        print(f"{benchmark_name}: {warmup} s warm-up, {measured} s measurement. "
              f"Validated corpus reserve: {reserve['warmup']} warm-up, {reserve['measure']} measurement.")
        return 0
    if args.output is None:
        parser.error("--output is required for a run")
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=True)
    manifest_hash = sha256((root / "corpus/manifest.json").read_bytes()).hexdigest()
    config = {"images": images, "benchmarkName": benchmark_name, "warmupSeconds": warmup,
              "measureSeconds": measured, "clients": 4, "smoke": args.smoke,
              "maxMinutesPerEngine": args.budget_minutes, "manifestSha256": manifest_hash,
              "blockDevice": os.environ.get("BPMN_BLOCK_DEVICE"),
              "sourceSha256": {str(file.relative_to(HERE)): sha256(file.read_bytes()).hexdigest()
                               for file in sorted([Path(__file__), BENCH / "resource_report.py",
                                                   BENCH / "resource_sampler.c", PORTABLE / "worker.py",
                                                   PORTABLE / "deploy.py", PORTABLE / "benchmark_profiles.py", *INVOICE.glob("*.py"),
                                                   *INVOICE.glob("*.sql"), *INVOICE.glob("*.bpmn"),
                                                   INVOICE / "package.json", *INVOICE.glob("sql/*.sql"),
                                                   *INVOICE.glob("deployments/*")])}}
    state_path = out / f"{benchmark_name}-suite.json"
    if state_path.exists():
        state = json.loads(state_path.read_bytes())
        if state["configuration"] != json.loads(json.dumps(config)):
            raise ValueError("Use a fresh output directory after changing fixtures, images or timing.")
    else:
        state = {"configuration": config, "cases": {}, "startedAt": utc()}
    with nullcontext(INVOICE / "deployments") as build:
        for engine in args.engines:
            result = out / f"{benchmark_name}-{engine}.json"
            previous = state["cases"].get(engine, {})
            if previous.get("status") == "completed" and result.exists():
                continue
            attempt = int(previous.get("attempt", 0)) + 1
            state["cases"][engine] = {"status": "running", "startedAt": utc(), "attempt": attempt}
            save(state_path, state)
            print(f"{utc()} {benchmark_name} {engine}, attempt {attempt}", flush=True)
            try:
                invoice_case(engine, root, build, result,
                             args.budget_minutes * 60, 30 if args.smoke else 120, smoke=args.smoke, short=args.short)
                report = json.loads(result.read_bytes())
                measurement = report["measurement"]
                if (report["benchmarkName"] != benchmark_name or report["manifestSha256"] != manifest_hash
                        or report["warmup"]["seconds"] != warmup
                        or measurement["seconds"] != measured
                        or measurement["completed"] < 1
                        or measurement["correct"] != measurement["completed"]
                        or report["scored"] != (not args.smoke)
                        or measurement["invoicesPerSecond"] != (
                            None if args.smoke else measurement["correct"] / measured)):
                    raise ValueError("Incorrect or incomplete invoice run")
                if not args.smoke:
                    resources = report["resources"]
                    if resources["completed"] != measurement["correct"] or resources["window_seconds"] != measured:
                        raise ValueError("Incorrect invoice resource measurement window or denominator")
                    report.update(benchmark=PROCESS, summary=result_summary(resources))
                    save(result, report)
                    print_result_summary(report)
                state["cases"][engine].update(status="completed", result=result.name,
                    measured=measurement["correct"], invoicesPerSecond=measurement["invoicesPerSecond"])
            except KeyboardInterrupt:
                state["cases"][engine].update(status="interrupted", finishedAt=utc())
                save(state_path, state)
                return 130
            except subprocess.TimeoutExpired:
                state["cases"][engine].update(status="timeout", error=f"Exceeded {args.budget_minutes} minutes")
                print(f"{utc()} {engine}: time budget exceeded", file=sys.stderr, flush=True)
            except Exception:
                state["cases"][engine].update(status="failed", error="See the run log")
                traceback.print_exc()
            state["cases"][engine]["finishedAt"] = utc()
            save(state_path, state)
    return int(any(state["cases"][engine]["status"] != "completed" for engine in args.engines))


if __name__ == "__main__":
    def interrupt(_signum, _frame):
        raise KeyboardInterrupt()
    signal.signal(signal.SIGTERM, interrupt)
    raise SystemExit(main())
