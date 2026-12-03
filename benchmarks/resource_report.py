"""Report resource costs for one bounded BPMN benchmark run."""
import argparse
from contextlib import ExitStack, contextmanager
from dataclasses import dataclass
import io
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tarfile
import tempfile
import time
import uuid

if __package__:
    from .portable.benchmark_profiles import add_timing_options, configure_timing, timed_name
else:
    from portable.benchmark_profiles import add_timing_options, configure_timing, timed_name


BENCHMARK_UNITS = {
    "A": "process_instance",
    "B": "process_instance",
    "BPMN-Warehouse": "committed_workflow",
    "BPMN-Broker": "settled_trade_cycle",
    "BPMN-PDF-INVOICE": "booked_invoice",
}
BENCHMARK_NAMES = {"A": "BPMN-Simple-A", "B": "BPMN-Simple-B"}
BENCHMARK_OPTIONS = tuple(BENCHMARK_NAMES.get(name, name) for name in BENCHMARK_UNITS)
BENCHMARK_ALIASES = {name: short for short, name in BENCHMARK_NAMES.items()}
LEGACY_REPORT_NAMES = BENCHMARK_ALIASES


def benchmark_id(name):
    return BENCHMARK_ALIASES.get(name, name)


@dataclass(frozen=True)
class Window:
    warmup_at: int
    start: int
    end: int

    @classmethod
    def schedule(cls, warmup, measure, lead):
        warmup_at = time.time_ns() // 1_000_000 + lead * 1000
        return cls(warmup_at, warmup_at + warmup * 1000, warmup_at + (warmup + measure) * 1000)

    def environment(self):
        return {"BENCH_WARMUP_AT_MS": str(self.warmup_at),
                "BENCH_MEASURE_AT_MS": str(self.start), "BENCH_STOP_AT_MS": str(self.end)}

    @property
    def seconds(self):
        return (self.end - self.start) / 1000


class DockerSampler:
    def __init__(self, stack, services, cycles, interval_ms=1000):
        if not services or "total" in services or len(set(services.values())) != len(services):
            raise ValueError("Use at least one service and list each container only once.")
        self.services = services
        self.cycles = cycles
        self.interval_ms = interval_ms
        self.block_device = os.environ.get("BPMN_BLOCK_DEVICE")
        if self.block_device is not None and not re.fullmatch(r"[0-9]+:[0-9]+", self.block_device):
            raise ValueError("BPMN_BLOCK_DEVICE must be a major:minor device number.")
        self.path = f"/tmp/bpmn-resources-{uuid.uuid4().hex}"
        self.docker = os.environ.get("DOCKER_BIN", "docker")
        self.stack = stack
        compiler = os.environ.get("CC", "cc")
        directory = Path(stack.enter_context(tempfile.TemporaryDirectory(prefix="bpmn-resources-")))
        binary = directory / Path(self.path).name
        subprocess.run([compiler, "-O2", "-static", str(Path(__file__).with_name("resource_sampler.c")),
                        "-o", str(binary)], check=True)
        archive = io.BytesIO()
        with tarfile.open(fileobj=archive, mode="w") as tar:
            tar.add(binary, arcname=binary.name, recursive=False)
        for container in services.values():
            subprocess.run([self.docker, "cp", "-", f"{container}:/tmp"], input=archive.getvalue(), check=True)
            stack.callback(subprocess.run, [self.docker, "exec", "-u", "0", container, "rm", "-f", self.path],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False, timeout=10)

    @contextmanager
    def capture(self, window):
        traces, samples = {}, {}
        with ExitStack() as stack:
            for role, container in self.services.items():
                log = stack.enter_context(tempfile.TemporaryFile(mode="w+"))
                settings = ["-e", f"BPMN_BLOCK_DEVICE={self.block_device}"] if self.block_device else []
                proc = subprocess.Popen([self.docker, "exec", "-u", "0", *settings, container, self.path,
                                         str(window.start), str(window.end), str(self.interval_ms),
                                         "cycles" if self.cycles else "cpu"], stdout=log, text=True)
                traces[role] = (proc, log)
            try:
                yield samples
            except BaseException:
                for proc, _ in traces.values():
                    if proc.poll() is None:
                        proc.terminate()
                raise
            for role, (proc, log) in traces.items():
                timeout = max(10, (window.end - time.time_ns() // 1_000_000) / 1000 + 10)
                if proc.wait(timeout=timeout) != 0:
                    raise RuntimeError(f"Could not sample Docker cgroup for {role}.")
                log.seek(0)
                samples[role] = parse_trace(log, window)

    def run(self, window, command, env, unit):
        with self.capture(window) as samples:
            run_env = env | window.environment()
            run = subprocess.run(command(run_env) if callable(command) else command,
                                 env=run_env, stdout=subprocess.PIPE, text=True)
        try:
            report = parse_report(run.stdout)
        except json.JSONDecodeError as error:
            raise RuntimeError(f"The workload returned no usable JSON result (exit {run.returncode}).") from error
        if report.get("measurementStartedAtMs") != window.start or report.get("measurementStoppedAtMs") != window.end:
            raise ValueError("The workload did not confirm the same timing as the resource sampler.")
        completed = report["committed" if unit == "committed_workflow" else "completed"]
        if type(completed) is not int or completed < 0:
            raise ValueError("The workload did not report a valid completion count.")
        if unit == "booked_invoice" and run.returncode == 0 and report.get("verified") != completed:
            raise ValueError("The invoice driver must reconcile every scored booking.")
        valid = run.returncode == 0 and not report.get("technicalErrors") and report.get("valid", True)
        secondary = {}
        if unit == "settled_trade_cycle":
            secondary["bpmn_process"] = sum(report["processCompletions"].values())
        report["resources"] = resource_report(window, samples, completed, unit, valid,
                                              self.cycles, secondary)
        if self.block_device:
            report["resources"]["block_device"] = self.block_device
        report["exit_code"] = run.returncode or int(not valid)
        return report


def parse_trace(lines, window):
    samples = []
    io_snapshots = {}
    cycles = ratio = None
    for line in lines:
        kind, *values = line.split()
        if kind == "sample":
            target, actual, cpu, memory = map(int, values)
            if abs(target - actual) > 100:
                raise ValueError(f"Resource sampling missed its timing by {actual-target} ms.")
            samples.append((target, cpu, memory))
        elif kind == "io":
            target, reads, writes, read_bytes, written_bytes = map(int, values)
            io_snapshots[target] = (reads, writes, read_bytes, written_bytes)
        elif kind == "cycles":
            cycles = int(values[0])
            ratio = float(values[1])
    if len(samples) < 2 or samples[0][0] != window.start or samples[-1][0] != window.end:
        raise ValueError("Incomplete resource sampling window.")
    io_deltas = None
    if window.start in io_snapshots and window.end in io_snapshots:
        io_deltas = tuple(end - start for start, end in zip(
            io_snapshots[window.start], io_snapshots[window.end], strict=True))
        if min(io_deltas) < 0:
            raise ValueError("An I/O counter was reset during the benchmark.")
    return {"samples": samples, "cycles": cycles, "ratio": ratio, "io": io_deltas}


def parse_report(stdout):
    line = next((line[7:] for line in stdout.splitlines() if line.startswith("RESULT ")), None)
    return json.loads(line if line is not None else stdout)


def resource_report(window, traces, observed_completed, unit, success, cycles_requested, secondary):
    completed = observed_completed if success and observed_completed else None
    parts, io_deltas = {}, {}
    shared_targets = [row[0] for row in next(iter(traces.values()))["samples"]]
    for role, trace in traces.items():
        series = trace["samples"]
        if [row[0] for row in series] != shared_targets:
            raise ValueError("Services reported different memory sampling grids.")
        cpu = series[-1][1] - series[0][1]
        if cpu < 0:
            raise ValueError("A CPU counter was reset during the benchmark.")
        memory = [row[2] for row in series]
        parts[role] = (cpu, trace["cycles"], trace["ratio"], memory)
        io_deltas[role] = trace.get("io")
    available_io = list(io_deltas.values())
    io_deltas["total"] = (tuple(map(sum, zip(*available_io, strict=True)))
                          if all(value is not None for value in available_io) else None)
    parts["total"] = (sum(data[0] for data in parts.values()),
                      sum(data[1] for data in parts.values()) if all(data[1] is not None for data in parts.values()) else None,
                      min(data[2] for data in parts.values()) if all(data[2] is not None for data in parts.values()) else None,
                      [sum(values) for values in zip(*(data[3] for data in parts.values()), strict=True)])
    results = {}
    for role, (cpu, cycles, ratio, memory) in parts.items():
        # Samples are aligned by their target times. Peaks sum simultaneous samples.
        memory_byte_ms = sum((right - left) * (current + following) / 2
                             for left, right, current, following in zip(shared_targets[:-1], shared_targets[1:],
                                                                       memory[:-1], memory[1:], strict=True))
        memory_mib_seconds = memory_byte_ms / 1000 / 2**20

        io_counts = io_deltas[role]
        reads, writes, read_bytes, written_bytes = io_counts or (None,) * 4

        def per_completion(count):
            return {
                "cpu_usec_per_completion": cpu / count if count else None,
                "cpu_ms_per_completion": cpu / count / 1000 if count else None,
                "cpu_cycles_per_completion": cycles / count if count and cycles is not None else None,
                "ram_mib_seconds_per_completion": memory_mib_seconds / count if count else None,
                "block_read_ops_per_completion": reads / count if count and reads is not None else None,
                "block_write_ops_per_completion": writes / count if count and writes is not None else None,
                "block_io_ops_per_completion": ((reads + writes) / count
                                                 if count and io_counts is not None else None),
            }

        results[role] = {
            "cpu_usec": cpu,
            "block_read_ops": reads, "block_write_ops": writes,
            "block_read_bytes": read_bytes, "block_write_bytes": written_bytes,
            "block_iops": (reads + writes) / window.seconds if io_counts is not None else None,
            "block_read_iops": reads / window.seconds if io_counts is not None else None,
            "block_write_iops": writes / window.seconds if io_counts is not None else None,
            "cpu_cycles": cycles,
            "pmu_running_fraction": ratio,
            "ram_mean_mib": memory_mib_seconds / window.seconds,
            "ram_sampled_peak_mib": max(memory) / 2**20,
            **per_completion(completed),
        }
        if secondary:
            results[role]["per_unit"] = {kind: per_completion(count if success else None)
                                        for kind, count in secondary.items()}
    return {"window_seconds": window.seconds, "completed": observed_completed, "completion_unit": unit,
            "valid": bool(completed),
            "memory_sample_interval_ms": max(right - left for left, right in zip(shared_targets, shared_targets[1:])),
            "additional_completion_counts": secondary, "cpu_cycles_requested": cycles_requested, "services": results}


def merge(args):
    parser = argparse.ArgumentParser(description="Combine BPMN benchmark reports into a flat JSON run list.")
    parser.add_argument("--output", type=Path)
    parser.add_argument("inputs", type=Path, nargs="+")
    options = parser.parse_args(args)
    runs, sources = [], []
    for path in options.inputs:
        document = json.loads(path.read_text())
        if "series" in document:
            source = {key: value for key, value in document.items() if key != "series"}
            for series in document["series"]:
                benchmark = series["scenario"]
                for row in series["runs"]:
                    runs.append({**row, "benchmark": benchmark, "source": len(sources)})
        elif "runs" in document:
            source = {"sources": document.get("sources", [])}
            runs.extend({**row, "source": len(sources)} for row in document["runs"])
        else:
            source = {}
            runs.append({**document, "source": len(sources)})
        sources.append({"file": str(path), **source})
    for row in runs:
        name = row.get("benchmark")
        row["benchmark"] = LEGACY_REPORT_NAMES.get(name, name)
        row.setdefault("benchmarkName", BENCHMARK_NAMES.get(row["benchmark"], row["benchmark"]))
    if not runs or any(row["benchmark"] not in BENCHMARK_UNITS or
                       "resources" not in row for row in runs):
        parser.error("Each input must contain resource measurements from a supported benchmark.")
    write_report({"sources": sources, "runs": runs}, options.output)


def io_rate(total, operation, seconds):
    count = total.get(f"block_{operation}_ops")
    return count / seconds if count is not None and seconds > 0 else None


def result_summary(resources):
    total = resources["services"]["total"]
    valid = resources.get("valid", total.get("cpu_usec_per_completion") is not None)
    instances = resources["completed"]
    metrics = total
    extras = resources.get("additional_completion_counts", {})
    if resources["completion_unit"] == "settled_trade_cycle" and "bpmn_process" in extras:
        instances = extras["bpmn_process"]
        metrics = total.get("per_unit", {}).get("bpmn_process", {})
    valid = valid and instances > 0
    cpu_usec = metrics.get("cpu_usec_per_completion")
    return {
        "instances": instances if valid else None,
        "instances_per_second": instances / resources["window_seconds"] if valid else None,
        "cpu_ms_per_instance": cpu_usec / 1000 if valid and cpu_usec is not None else None,
        "cpu_cycles_per_instance": metrics.get("cpu_cycles_per_completion") if valid else None,
        "ram_mean_mib": total.get("ram_mean_mib") if valid else None,
        "ram_sampled_peak_mib": total.get("ram_sampled_peak_mib") if valid else None,
        "block_read_iops": io_rate(total, "read", resources["window_seconds"]) if valid else None,
        "block_write_iops": io_rate(total, "write", resources["window_seconds"]) if valid else None,
        "ram_mib_seconds_per_instance": metrics.get("ram_mib_seconds_per_completion") if valid else None,
        "block_io_ops_per_instance": metrics.get("block_io_ops_per_completion") if valid else None,
    }


def print_result_summary(report, *, file=sys.stdout):
    summary = result_summary(report["resources"])

    def value(key):
        number = summary[key]
        return f"{number:.3f}" if number is not None else "n/a"

    name = report.get("benchmarkName", report["benchmark"])
    print(f"{name} | {value('instances_per_second')} instances/s"
          f" | {value('cpu_ms_per_instance')} CPU ms/instance"
          f" | {value('cpu_cycles_per_instance')} CPU cycles/instance"
          f" | {value('ram_mean_mib')} mean RAM MiB"
          f" | {value('ram_sampled_peak_mib')} peak RAM MiB"
          f" | {value('block_read_iops')} read IOPS"
          f" | {value('block_write_iops')} write IOPS"
          f" | {value('ram_mib_seconds_per_instance')} RAM MiB·s/instance"
          f" | {value('block_io_ops_per_instance')} block I/O ops/instance", file=file, flush=True)


def write_report(report, output):
    for row in report.get("runs", [report]):
        if "resources" in row:
            row["summary"] = result_summary(row["resources"])
    payload = json.dumps(report, indent=2) + "\n"
    if output:
        output.write_text(payload)
    else:
        print(payload, end="")


def main():
    if sys.argv[1:2] == ["merge"]:
        return merge(sys.argv[2:])
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--benchmark", type=benchmark_id, choices=BENCHMARK_UNITS,
                        metavar="{" + ",".join(BENCHMARK_OPTIONS) + "}", required=True)
    parser.add_argument("--service", action="append", required=True, metavar="ROLE=CONTAINER")
    add_timing_options(parser)
    parser.add_argument("--lead", type=int, default=6, help="Seconds reserved for workload and sampler startup")
    parser.add_argument("--cpu-cycles", action=argparse.BooleanOptionalAction, default=True)
    parser.add_argument("--output", type=Path)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    configure_timing(parser, args)
    if args.warmup < 0 or min(args.measure, args.lead) <= 0:
        parser.error("Invalid warmup, measurement or lead time.")
    services = dict(item.partition("=")[::2] for item in args.service)
    if len(services) != len(args.service) or any(not key or not value for key, value in services.items()) or "total" in services:
        parser.error("Provide each unique service as ROLE=CONTAINER.")
    command = args.command[1:] if args.command[:1] == ["--"] else args.command
    if not command:
        parser.error("Supply the workload command after --.")
    unit = BENCHMARK_UNITS[args.benchmark]
    env = dict(os.environ, WARMUP_SECONDS=str(args.warmup), MEASURE_SECONDS=str(args.measure))
    if args.benchmark in ("A", "B"):
        env["BENCH_SCENARIO"] = args.benchmark
    with ExitStack() as stack:
        sampler = DockerSampler(stack, services, args.cpu_cycles)
        row = sampler.run(Window.schedule(args.warmup, args.measure, args.lead), command, env, unit)
    row.update(benchmark=args.benchmark,
               benchmarkName=timed_name(BENCHMARK_NAMES.get(args.benchmark, args.benchmark), args.warmup, args.measure),
               warmupSeconds=args.warmup, measurementSeconds=args.measure)
    write_report(row, args.output)
    if args.output:
        print_result_summary(row)
    raise SystemExit(row["exit_code"])


if __name__ == "__main__":
    main()
