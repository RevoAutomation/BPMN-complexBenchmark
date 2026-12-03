"""Common corpus staging, timed load and invoice checks."""
from contextlib import ExitStack
from collections import Counter
from dataclasses import dataclass
from hashlib import sha256
from io import BytesIO
import json
from math import ceil
import os
from pathlib import Path
from statistics import median
import sys
from threading import Lock
from time import perf_counter, sleep, time_ns

from facturx import get_xml_from_pdf

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from benchmark_profiles import SHORT_WINDOW as SHORT_WINDOWS, STANDARD_WINDOW as WINDOWS, timed_name

PROCESS = "BPMN-PDF-INVOICE"
SMOKE_WINDOWS = (2, 10)


@dataclass
class Phase:
    seconds: int
    completed: list
    drained: list

    @property
    def responses(self):
        return self.completed + self.drained


def add_window_options(parser):
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--short", action="store_true", help="Run the -1M profile (15 s warm-up, 60 s measurement).")
    mode.add_argument("--smoke", action="store_true", help="Run short, unscored test windows.")


def phase_lengths(smoke, short):
    return SHORT_WINDOWS if short else SMOKE_WINDOWS if smoke else WINDOWS


def warmup_reserve(total, smoke, short):
    warmup_seconds, measurement_seconds = phase_lengths(smoke, short)
    return ceil(total * warmup_seconds / (warmup_seconds + measurement_seconds))


def short_warmup_files(entries):
    counts = Counter(entry["case"] for entry in entries)
    if len(counts) != 4 or len(set(counts.values())) != 1:
        raise ValueError("The -1M invoice profile requires an equal number of fixtures per tax case.")
    quota = warmup_reserve(next(iter(counts.values())), False, True)
    used = Counter()
    warmup = set()
    for entry in entries:
        case = entry["case"]
        if used[case] < quota:
            warmup.add(entry["file"])
            used[case] += 1
    return warmup


def read_corpus(root, validation):
    manifest_bytes = (root / "manifest.json").read_bytes()
    manifest = json.loads(manifest_bytes)
    report = json.loads(validation.read_bytes())
    entries = manifest["files"]
    expected_pdfs = {entry["file"]: entry["pdfSha256"] for entry in entries}
    validated_pdfs = {entry["file"]: entry["sha256"] for entry in report["files"] if entry["valid"]}
    if (manifest["format"] != 1 or not report["valid"] or expected_pdfs != validated_pdfs
            or len(expected_pdfs) != len(entries) or len(validated_pdfs) != len(report["files"])):
        raise ValueError("The validation report must cover exactly the PDFs in the corpus manifest.")
    return manifest, sha256(manifest_bytes).hexdigest()


def stage(db, root, manifest, *, smoke=False, short=False):
    if db.execute("SELECT EXISTS (SELECT FROM invoice_bench.source_document)").fetchone()[0]:
        raise ValueError("Use a fresh benchmark database for each run.")
    buyer = manifest["buyer"]
    seller = manifest["seller"]
    company_id = db.execute(
        "INSERT INTO invoice_bench.company (name, vat_id) VALUES (%s, %s) RETURNING id",
        (buyer["name"], buyer["vatId"]),
    ).fetchone()[0]
    db.execute("INSERT INTO invoice_bench.supplier (name, vat_id) VALUES (%s, %s)",
               (seller["name"], seller["vatId"]))
    db.execute("""
        INSERT INTO invoice_bench.account (company_id, code, kind)
        SELECT %s, v.code, v.kind FROM (VALUES
            ('6000','expense'), ('1576','input_vat'), ('1571','input_vat'), ('1600','payable')
        ) AS v(code, kind)
        """, (company_id,))
    db.execute("""
        INSERT INTO invoice_bench.posting_rule
            (company_id, revision, tax_category, rate, expense_id, input_vat_id, payable_id)
        SELECT expense.company_id, 1, v.category, v.rate, expense.id, vat.id, payable.id
        FROM (VALUES ('S',19,'1576'), ('S',7,'1571'), ('E',0,NULL), ('Z',0,NULL)) AS v(category, rate, vat)
        JOIN invoice_bench.account AS expense ON expense.company_id = %s AND expense.code = '6000'
        JOIN invoice_bench.account AS payable ON payable.company_id = expense.company_id AND payable.code = '1600'
        LEFT JOIN invoice_bench.account AS vat ON vat.company_id = expense.company_id AND vat.code = v.vat
        """, (company_id,))

    jobs = {"warmup": [], "measure": []}
    entries = manifest["files"]
    if short:
        warmup_files = short_warmup_files(entries)
    elif smoke:
        split_at = warmup_reserve(len(entries), True, False)
    for index, entry in enumerate(entries):
        pdf_path = root / entry["file"]
        if pdf_path.parent != root or pdf_path.suffix != ".pdf":
            raise ValueError(f"Invalid source filename: {entry['file']}")
        pdf = pdf_path.read_bytes()
        if sha256(pdf).hexdigest() != entry["pdfSha256"]:
            raise ValueError(f"PDF digest differs from the manifest: {pdf_path.name}")
        _, xml = get_xml_from_pdf(BytesIO(pdf), check_xsd=False)
        if xml is None or sha256(xml).hexdigest() != entry["xmlSha256"]:
            raise ValueError(f"Embedded XML digest differs from the manifest: {pdf_path.name}")
        document_id = db.execute(
            "INSERT INTO invoice_bench.source_document (xml_bytes) VALUES (%s) RETURNING id", (xml,),
        ).fetchone()[0]
        variables = {
            "documentId": document_id, "companyId": company_id, "profile": manifest["profile"],
            "invoiceRequestKey": entry["invoiceNumber"], "ruleRevision": 1,
        }
        phase = entry["phase"]
        if short:
            phase = "warmup" if entry["file"] in warmup_files else "measure"
        elif smoke:
            phase = "warmup" if index < split_at else "measure"
        jobs[phase].append((entry, variables))
    return jobs


def run_phase(executor, clients, jobs, seconds, *, deadline=None):
    pending = iter(jobs)
    lock = Lock()
    if deadline is None:
        deadline = perf_counter() + seconds

    def execute_until_deadline(execute):
        completed, drained = [], []
        while True:
            with lock:
                started = perf_counter()
                if started >= deadline:
                    break
                job = next(pending, None)
                if job is None:
                    raise ValueError("The validated invoice corpus ran out before the phase ended.")
            entry, variables = job
            response = execute(variables)
            finished = perf_counter()
            target = completed if finished < deadline else drained
            target.append((entry, response, (finished - started) * 1000))
        return completed, drained

    tasks = [executor.submit(execute_until_deadline, execute) for execute in clients]
    phase = Phase(seconds, [], [])
    for task in tasks:
        completed, drained = task.result()
        phase.completed.extend(completed)
        phase.drained.extend(drained)
    return phase


def run_measurement(executor, clients, jobs, seconds):
    sync_dir = os.environ.get("BENCHMARK_RESOURCE_SYNC")
    if sync_dir:
        sync = Path(sync_dir)
        (sync / "ready").touch()
        wait_until = perf_counter() + 60
        plan = sync / "window.json"
        while not plan.is_file():
            if perf_counter() >= wait_until:
                raise TimeoutError("The host did not schedule resource sampling.")
            sleep(0.05)
        window = json.loads(plan.read_bytes())
        now = time_ns()
        delay = (window["start"] * 1_000_000 - now) / 1e9
        if delay <= 0 or window["end"] - window["start"] != seconds * 1000:
            raise ValueError("Invalid resource sampling window from the host.")
        deadline = perf_counter() + (window["end"] * 1_000_000 - now) / 1e9
        sleep(delay)
        return run_phase(executor, clients, jobs, seconds, deadline=deadline), {"measurementWindow": window}
    containers = os.environ.get("BENCHMARK_RESOURCE_CONTAINERS")
    if not containers:
        return run_phase(executor, clients, jobs, seconds), {}
    sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
    from resource_report import DockerSampler, Window, resource_report

    with ExitStack() as stack:
        sampler = DockerSampler(stack, json.loads(containers), True)
        window = Window.schedule(0, seconds, 3)
        now = time_ns()
        stop = perf_counter() + (window.end * 1_000_000 - now) / 1e9
        with sampler.capture(window) as samples:
            if (delay := (window.start * 1_000_000 - time_ns()) / 1e9) > 0:
                sleep(delay)
            measured = run_phase(executor, clients, jobs, seconds, deadline=stop)
    resources = resource_report(window, samples, len(measured.completed), "booked_invoice", True, True, {})
    if sampler.block_device:
        resources["block_device"] = sampler.block_device
    return measured, {"resources": resources}


def reconcile(db, responses):
    numbers = [entry["invoiceNumber"] for entry, _, _ in responses]
    rows = db.execute("""
        SELECT i.invoice_number, i.status, j.id, i.net_total * 100, i.vat_total * 100, i.gross_total * 100,
            (SELECT count(*) FROM invoice_bench.invoice_line l WHERE l.invoice_id = i.id),
            (SELECT jsonb_object_agg(a.code, jsonb_build_array((l.debit * 100)::bigint, (l.credit * 100)::bigint))
             FROM invoice_bench.journal_line l JOIN invoice_bench.account a ON a.id = l.account_id
             WHERE l.entry_id = j.id),
            (SELECT jsonb_agg(jsonb_build_object('category', t.tax_category, 'rate', t.rate,
                    'basisCents', (t.basis_amount * 100)::bigint, 'vatCents', (t.vat_amount * 100)::bigint)
                ORDER BY t.tax_category, t.rate)
             FROM invoice_bench.invoice_tax_breakdown t WHERE t.invoice_id = i.id)
        FROM invoice_bench.invoice i JOIN invoice_bench.journal_entry j ON j.invoice_id = i.id
        WHERE i.request_key = ANY(%s)
        """, (numbers,)).fetchall()
    booked = {number: values for number, *values in rows}
    if len(booked) != len(responses):
        raise ValueError("Persisted invoices or journal entries do not match the run.")
    for entry, response, _ in responses:
        expected = entry["expected"]
        number = entry["invoiceNumber"]
        state = response["variables"]
        journal_id = state["journalEntryId"]
        journal = {"6000": [expected["netCents"], 0], "1600": [0, expected["grossCents"]]}
        tax_accounts = {19: "1576", 7: "1571"}
        for group in expected["taxGroups"]:
            if group["category"] == "S":
                journal[tax_accounts[group["rate"]]] = [group["vatCents"], 0]
        expected_posting = [
            expected["outcome"], journal_id, expected["netCents"], expected["vatCents"], expected["grossCents"],
            expected["lineCount"], journal, expected["taxGroups"],
        ]
        if (response["status"] != "completed" or state["invoiceOutcome"] != expected["outcome"]
                or state["matchedChecks"] != expected["matchedChecks"] or booked[number] != expected_posting):
            raise ValueError(
                f"Unexpected result for {number}: checks={state['matchedChecks']}, "
                f"expected checks={expected['matchedChecks']}, posting={booked[number]}, expected={expected_posting}"
            )


def require_durable_commit(db):
    if (db.execute("SHOW synchronous_commit").fetchone()[0] != "on"
            or db.execute("SHOW fsync").fetchone()[0] != "on"):
        raise ValueError("Use synchronous_commit=on and fsync=on for the benchmark.")


def build_report(properties, manifest_hash, warmup, measurement, *, smoke=False):
    measured = measurement.completed
    count = len(measured)
    if not count:
        raise ValueError("No invoices completed within the measurement window.")
    latencies = sorted(latency for _, _, latency in measured)
    return {
        **properties, "process": PROCESS, "benchmarkName": timed_name(PROCESS, warmup.seconds, measurement.seconds),
        "manifestSha256": manifest_hash,
        "synchronousCommit": "on", "fsync": "on", "smoke": smoke, "scored": not smoke,
        "warmup": {"completed": len(warmup.completed), "seconds": warmup.seconds,
                   "completedAfterDeadline": len(warmup.drained)},
        "measurement": {
            "completed": count, "correct": count, "seconds": measurement.seconds,
            "completedAfterDeadline": len(measurement.drained),
            "invoicesPerSecond": None if smoke else count / measurement.seconds,
            "p50Ms": median(latencies), "p95Ms": latencies[ceil(count * 0.95) - 1],
            "grossCents": sum(entry["expected"]["grossCents"] for entry, _, _ in measured),
        },
    }


def write_report(result, properties, manifest_hash, warmup, measurement, *, smoke=False):
    report = build_report(properties, manifest_hash, warmup, measurement, smoke=smoke)
    output = json.dumps(report, indent=2) + "\n"
    result.write_text(output, encoding="utf-8")
    print(output, end="")
