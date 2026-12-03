<!-- SPDX-License-Identifier: GPL-3.0-only -->

# BPMN resource measurement requirements

These requirements apply to BPMN-Simple-A, BPMN-Simple-B, BPMN-Warehouse,
BPMN-Broker, and BPMN-PDF-INVOICE. Hardware, runtime, operating-system,
and storage implementations may vary. Disclose the measurement boundary,
phase lengths, observation tools, and available counters for each result.

## Measurement boundary

- Use the same start and stop times for throughput and resource counters.
  Take cumulative counter differences across that interval. Observe memory
  throughout the interval and include both endpoints. The standard profile
  has 60 seconds of warm-up and 600 seconds of measurement.
- Include all services needed to complete the workload, including the engine,
  business and history stores, brokers, and required execution workers or
  connectors. Disclose their roles and report metrics per service and for
  the combined stack. Run the load generator outside that boundary and
  report its costs separately if collected. Run comparative measurements
  sequentially on the same host when practical.
- Use the verified completions defined by each workload. Warehouse excludes
  expected rollbacks from its denominator. Broker reports settled trade
  cycles as its primary unit and additionally reports BPMN instances from
  those cycles. Use the same attributed instance count for every per-instance
  metric. Each verified PDF invoice booking represents one instance.
  Exclude invalid runs from comparative scores.

## Required output

| Metric | Calculation |
| --- | --- |
| Instances/s | Verified BPMN instances divided by measurement seconds. |
| CPU ms/instance | Sum of CPU time for the measured services in milliseconds, divided by verified instances. Also report total CPU time and hardware cycles when available. |
| RAM MiB·s/instance | Time integral of the combined stack's memory in MiB, divided by verified instances. Also report time-weighted mean RAM, sampled peak RAM, and the sample interval. |
| Block I/O operations/instance | Sum of read and write operation counter deltas divided by verified instances. |
| Read IOPS and write IOPS | Divide the read and write operation deltas separately by measurement seconds. Report both rates, the raw operation counts, and I/O bytes when available. Count each operation at one device layer only. |

On Linux with LVM or device mapper, `io.stat` may include both a logical device and its backing device. Use `lsblk -o NAME,TYPE,MAJ:MIN,PKNAME` to identify the relevant backing device. Set `BPMN_BLOCK_DEVICE` to its exact `major:minor` value, for example `259:0`, when that single device contains the benchmark data. Record the device and accounting layer in the report. When I/O spans several devices and you cannot isolate a single layer, report the I/O result as unavailable until you can measure the relevant device set without double-counting.

Use `null` for an unavailable counter, including a stack total if a required
service lacks that counter. Zero denotes a measured zero. Report sample
scope, time interval, and units. Do not mix block-layer counts and host
physical-drive counts. The Linux Docker sampler uses cgroup v2
`cpu.stat`, `memory.current`, and `io.stat`. Memory includes file cache
charged to the container. Under virtualization, block I/O describes requests
at the guest block layer. A shared physical drive can also receive activity
from outside the benchmark. [Linux cgroup v2](https://docs.kernel.org/admin-guide/cgroup-v2.html)

## Driver result format

The standalone sampler takes `--benchmark BENCHMARK_ID`, a
`--service ROLE=CONTAINER` for each included service, and a load command
after `--`. The command receives `BENCH_WARMUP_AT_MS`,
`BENCH_MEASURE_AT_MS`, and `BENCH_STOP_AT_MS`, in Unix epoch milliseconds.
Finish setup and allow the command to be ready before warm-up. Print one
JSON object, optionally prefixed with `RESULT `, and exit nonzero on
verification failure. The object reports `measurementStartedAtMs`,
`measurementStoppedAtMs`, and `completed`. Warehouse also reports
`committed`, and Broker reports `processCompletions` by BPMN stage.
An independently prepared invoice driver reports both `completed` and
`verified` for the reconciled in-window bookings.

Each generated result contains a `summary` with the comparison metrics
and a `resources` object with the underlying counts and measurements.
`resource_report.py merge` preserves these summaries. Old reports without
block I/O counters show those values as unavailable.
