<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Measurement profiles

Each scored workload has two fixed-duration profiles. The suffix identifies the measurement window and its associated warm-up.

| Suffix | Warm-up | Measurement | Runner option |
| --- | ---: | ---: | --- |
| `-1M` | 15 seconds | 60 seconds | `--short` |
| `-10M` | 60 seconds | 600 seconds | Default |

Append the suffix to the workload in published results, for example `BPMN-Warehouse-1M` or `BPMN-PDF-INVOICE-10M`. Report the actual phase lengths and compare results within the same profile. The workload, correctness, durability, history and reporting requirements apply to both profiles. Divide verified completions by the actual measurement window as specified by the workload.

Label other timing combinations separately and preserve the original durations on archived results. Smoke tests are setup and correctness checks. They use separate timing and have no profile suffix. The scored suite consists of Simple-A, Simple-B, Warehouse, Broker and PDF-INVOICE.
