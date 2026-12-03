"""Run the timed e-invoice benchmark on Kogito with Kafgres history."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from functools import partial
import json
import math
import os
from pathlib import Path
import sys
from time import monotonic

import psycopg
from kafka import KafkaConsumer, TopicPartition

from pilot_common import (
    add_window_options, phase_lengths,
    read_corpus, reconcile, require_durable_commit, run_measurement, run_phase, stage, write_report,
)

PORTABLE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PORTABLE))
from worker import call

KOGITO_PROCESS = "BpmnPdfInvoice"
TOPIC = "kogito-processinstances-events"


def execute(url, token, timeout, variables):
    payload = {**variables, "benchmarkRequestId": variables["invoiceRequestKey"]}
    result = call(url, KOGITO_PROCESS, {"invoiceData": payload}, token=token, status=201, timeout=timeout)
    return {"status": "completed", "instanceId": result["id"], "variables": result["invoiceData"]}


def offsets(db):
    result = db.execute("""
        SELECT partition, coalesce(high_watermark, log_start_offset)
        FROM kafgres_partition_offsets(%s)
        """, (TOPIC,)).fetchall()
    if not result:
        raise ValueError(f"Create the Kafgres topic {TOPIC} before starting Kogito.")
    return {TopicPartition(TOPIC, partition): position for partition, position in result}


def verify_history(bootstrap, start, end, responses, timeout):
    expected = {response["instanceId"] for _, response, _ in responses}
    if len(expected) != len(responses):
        raise ValueError("Kogito returned duplicate process instance IDs.")
    if start.keys() != end.keys():
        raise ValueError("The Kafgres topic partitions changed during the benchmark.")
    completed = set()
    posted = set()
    partitions = [partition for partition in start if start[partition] < end[partition]]
    if not partitions:
        raise ValueError("Kafgres has no new Kogito history records.")
    with closing(KafkaConsumer(bootstrap_servers=bootstrap, enable_auto_commit=False, group_id=None,
                       request_timeout_ms=8000, api_version_auto_timeout_ms=5000)) as consumer:
        consumer.assign(partitions)
        for partition in partitions:
            consumer.seek(partition, start[partition])
        deadline = monotonic() + timeout
        while monotonic() < deadline and completed.intersection(posted) != expected:
            for partition, records in consumer.poll(timeout_ms=500).items():
                for record in records:
                    if record.offset >= end[partition]:
                        continue
                    event = json.loads(record.value)
                    data = event.get("data") or {}
                    instance = data.get("processInstanceId")
                    if instance not in expected or data.get("processId") != KOGITO_PROCESS:
                        continue
                    event_type = event.get("type")
                    # Kogito 10.2 uses eventType 2 for process end and for node exit.
                    if event_type == "ProcessInstanceStateDataEvent" and data.get("eventType") == 2 and data.get("state") == 2:
                        completed.add(instance)
                    if event_type == "ProcessInstanceNodeDataEvent" and data.get("eventType") == 2 and data.get("nodeDefinitionId") == "Posted":
                        posted.add(instance)
            if all(consumer.position(partition) >= end[partition] for partition in partitions):
                break
    if completed.intersection(posted) != expected:
        raise ValueError(f"Kafgres history verified {len(completed & posted)}/{len(expected)} booked "
                         f"instances ({len(completed)} completion records, {len(posted)} Posted events).")
    return len(expected)


def require_kafgres(db):
    require_durable_commit(db)
    version = db.execute("SELECT extversion FROM pg_extension WHERE extname = 'kafgres'").fetchone()
    if version is None:
        raise ValueError("Install Kafgres in the benchmark database.")
    storage = db.execute("SHOW kafgres.storage_engine").fetchone()[0]
    sync = db.execute("SHOW kafgres.fsync_before_ack").fetchone()[0]
    if storage != "segment" or sync != "on":
        raise ValueError("Use Kafgres segment storage with fsync_before_ack=on.")
    return {"version": version[0], "storageEngine": storage, "fsyncBeforeAck": sync}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("corpus", type=Path)
    parser.add_argument("validation", type=Path)
    parser.add_argument("result", type=Path)
    parser.add_argument("--clients", type=int, default=4)
    add_window_options(parser)
    parser.add_argument("--timeout", type=float, default=120)
    args = parser.parse_args()
    if args.clients < 1 or not math.isfinite(args.timeout) or args.timeout <= 0:
        parser.error("Use positive client and timeout settings.")
    url = os.environ.get("KOGITO_URL") or os.environ.get("BENCHMARK_ENGINE_URL")
    db_url = os.environ.get("BENCHMARK_DATABASE_URL")
    bootstrap = os.environ.get("KAFKA_BOOTSTRAP_SERVERS")
    if not all((url, db_url, bootstrap)):
        parser.error("Set KOGITO_URL, BENCHMARK_DATABASE_URL and KAFKA_BOOTSTRAP_SERVERS.")
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    call(url, "q/health/ready", method="GET", token=token, status=200)
    manifest, manifest_hash = read_corpus(args.corpus, args.validation)
    with psycopg.connect(db_url) as admin:
        kafgres = require_kafgres(admin)
        database = admin.execute("SELECT version()").fetchone()[0]
        start = offsets(admin)
        jobs = stage(admin, args.corpus, manifest, smoke=args.smoke, short=args.short)

    client = partial(execute, url, token, args.timeout)
    with ThreadPoolExecutor(max_workers=args.clients) as executor:
        clients = [client] * args.clients
        warm_seconds, measure_seconds = phase_lengths(args.smoke, args.short)
        warmup = run_phase(executor, clients, jobs["warmup"], warm_seconds)
        measurement, metrics = run_measurement(executor, clients, jobs["measure"], measure_seconds)

    responses = warmup.responses + measurement.responses
    with psycopg.connect(db_url) as admin:
        reconcile(admin, responses)
        end = offsets(admin)
    verified = verify_history(bootstrap, start, end, responses, args.timeout)
    properties = {"engineVersion": "Kogito 10.2.0 / Quarkus 3.27.2 JVM",
                  "databaseVersion": database, "clients": args.clients,
                  "history": "kafgres", "historyVerifiedInstances": verified, "kafgres": kafgres, **metrics}
    write_report(args.result, properties, manifest_hash, warmup, measurement, smoke=args.smoke)


if __name__ == "__main__":
    main()
