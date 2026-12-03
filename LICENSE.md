# License for rules and examples

Copyright © 2026 RevoAutomation and the BPMN-complexBenchmark contributors.

The original project-authored source code, specifications, examples, documentation, charts, fixtures, and reports in this public release are licensed under the GNU General Public License, version 3 only (SPDX identifier **GPL-3.0-only**). You may copy, modify, and redistribute that material under the terms of the [complete license text](LICENSE).

| Covered material | Files |
|---|---|
| Benchmark rulebooks | [Measurement profiles](docs/bpmn-measurement-profiles.md), [Shared durability requirements](docs/bpmn-durability-requirements.md), [Shared resource measurement requirements](docs/bpmn-resource-measurement.md), [Simple benchmark specification](docs/bpmn-simple-specification.md), [Warehouse specification](docs/bpmn-warehouse-specification.md), [Broker specification](docs/bpmn-broker-specification.md) and [PDF invoice specification](docs/bpmn-pdf-invoice-specification.md) |
| Benchmark packages and implementation examples | All project-authored files under [Warehouse](benchmarks/portable/warehouse/), [Broker](benchmarks/portable/broker/), and [PDF invoice](benchmarks/portable/pdf-invoice/), including editable BPMN models, manifests, generated deployment examples, storage scripts, fixture utilities, drivers, and correctness checks |
| Shared example helpers | [Warehouse seed](benchmarks/seed-oltp.sql), [portable load driver](benchmarks/portable/load.js), [measurement window](benchmarks/measurement-window.js), [deployment helper](benchmarks/portable/deploy.py), and [external worker](benchmarks/portable/worker.py) |
| Additional adapters and fixtures | Project-authored [Flowable](run_flowable.py), [Kogito](run_kogito.py) and [invoice](run_invoice.py) runners, the shared portable runner and their adapter and container build files, and the synthetic PDF invoice corpora and manifests |

Each workload is independent of a particular engine or data-store implementation. The provided files are implementation examples.

Third-party material and separately distributed engines retain their own terms. See the [third-party notices](THIRD_PARTY_NOTICES.md) for attribution and scope.
