"""Run the timed e-invoice benchmark on RevoDB."""

import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import ExitStack
from functools import partial
from hashlib import sha256
import json
import os
from pathlib import Path

import psycopg
from psycopg.types.json import Jsonb

from pilot_common import (
    add_window_options, phase_lengths, run_measurement,
    PROCESS, build_report, read_corpus, reconcile, require_durable_commit, run_phase, stage,
)


def execute(connection, variables):
    return connection.execute("SELECT rapidoris.execute(%s, %s)", (PROCESS, Jsonb(variables))).fetchone()[0]


def verify_history(db, responses, *, process=PROCESS, verify_path=None):
    instance_ids = [response["instanceId"] for _, response, _ in responses]
    if len(set(instance_ids)) != len(responses):
        raise ValueError("The workflow returned duplicate instance IDs.")
    paths = dict(db.execute("""
        SELECT i.id, jsonb_agg(jsonb_build_array(e.node_id, e.kind) ORDER BY e.event_no)
        FROM workflow.sync_instance i
        JOIN workflow.sync_release r ON r.id = i.release_id
        JOIN workflow.process_bpmn b ON b.id = r.variant_id
        JOIN workflow.process_definition d ON d.id = b.process_definition_id
        JOIN workflow.sync_events e ON e.instance_id = i.id
        WHERE i.id = ANY(%s) AND i.finished_at IS NOT NULL AND d.code = %s
        GROUP BY i.id
        """, (instance_ids, process)).fetchall())
    history = []
    for entry, response, _ in responses:
        path = paths.get(response["instanceId"])
        if not path or path[0][1] != "start" or path[-1] != ["Posted", "end"]:
            raise ValueError("Persisted RevoDB process history does not match the run.")
        if verify_path:
            verify_path(entry, path)
        history.append((entry["invoiceNumber"], path))
    return sha256(json.dumps(sorted(history), separators=(",", ":")).encode()).hexdigest()


def run(corpus, validated, admin_url, runner_url, clients_count, *, measure_wal=False, smoke=False, short=False):
    manifest, manifest_hash = validated
    with psycopg.connect(admin_url) as admin:
        engine_version = admin.execute("SELECT version()").fetchone()[0]
        jobs = stage(admin, corpus, manifest, smoke=smoke, short=short)
    if not jobs["measure"]:
        raise ValueError("The corpus must include at least one measured invoice.")

    properties = {"engineVersion": engine_version, "clients": clients_count}
    with ExitStack() as stack:
        connections = [stack.enter_context(psycopg.connect(runner_url, autocommit=True))
                       for _ in range(clients_count)]
        for connection in connections:
            require_durable_commit(connection)
        clients = [partial(execute, connection) for connection in connections]
        executor = stack.enter_context(ThreadPoolExecutor(max_workers=clients_count))
        if measure_wal:
            observer = stack.enter_context(psycopg.connect(admin_url, autocommit=True))
            settings = observer.execute("""
                SELECT name, setting FROM pg_settings
                WHERE name IN ('fsync', 'full_page_writes', 'wal_level', 'wal_compression',
                               'synchronous_standby_names')
                """).fetchall()
            properties["walSettings"] = dict(settings)
            if properties["walSettings"]["full_page_writes"] != "on":
                raise ValueError("The verifier requires full_page_writes=on.")
        warm_seconds, measure_seconds = phase_lengths(smoke, short)
        warmup = run_phase(executor, clients, jobs["warmup"], warm_seconds)
        if measure_wal:
            first_lsn = observer.execute("SELECT pg_current_wal_insert_lsn()").fetchone()[0]
        measurement, resources = run_measurement(executor, clients, jobs["measure"], measure_seconds)
        if measure_wal:
            wal_bytes = int(observer.execute(
                "SELECT pg_wal_lsn_diff(pg_current_wal_insert_lsn(), %s)", (first_lsn,)
            ).fetchone()[0])

    with psycopg.connect(admin_url) as admin:
        reconcile(admin, warmup.responses + measurement.responses)
        history_hash = verify_history(admin, warmup.responses + measurement.responses)
    result = build_report(properties, manifest_hash, warmup, measurement, smoke=smoke)
    result.update(resources)
    if measure_wal:
        result["historySha256"] = history_hash
        result["measurement"]["walBytes"] = wal_bytes
        result["measurement"]["walBytesPerBooking"] = wal_bytes / len(measurement.responses)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("result", type=Path)
    parser.add_argument("--clients", type=int, default=4)
    add_window_options(parser)
    args = parser.parse_args()
    if args.clients < 1:
        parser.error("--clients must be positive.")
    admin_url = os.environ.get("BENCHMARK_DATABASE_URL")
    runner_url = os.environ.get("REVODB_RUNNER_URL")
    if not admin_url or not runner_url:
        parser.error("Set BENCHMARK_DATABASE_URL and REVODB_RUNNER_URL.")
    result = run(args.corpus, read_corpus(args.corpus, args.validation), admin_url, runner_url,
                 args.clients, smoke=args.smoke, short=args.short)
    output = json.dumps(result, indent=2) + "\n"
    args.result.write_text(output, encoding="utf-8")
    print(output, end="")


if __name__ == "__main__":
    main()
