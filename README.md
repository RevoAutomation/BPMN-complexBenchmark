# BPMN-complexBenchmark

BPMN-complexBenchmark is an open benchmark suite for comparing workflow execution on your own hardware. Its workloads range from a counter update to persistent business processes with concurrent clients, history checks, and durable writes.

Please feel free to critisize, suggest improvements or comment on this attempt to create a benchmark for execution time and ressource usage of BPMN workflow engines.

Bevor these benchmark results can be used to judge the execution speed and/or ressource usage, more input from the community is needed, more tests on different hardware and/or more different parameters must be tested. Right now, its just a starting point in the hope, to build a community of experts. 

**BPMN-Warehouse** exercises ordering, payments, fulfillment, and inventory. **BPMN-Broker** exercises order submission, market triggers, settlement, and persisted trade status against a reproducible synthetic market.

Five workloads for benchmarking BPMN execution on your own hardware, with reference measurements for RevoDB, CIB seven, Operaton, Flowable, and Kogito.[^camunda8] The suite measures throughput, p95 latency, CPU time, hardware cycles, memory, and block I/O. Resource costs are reported per service and per successful completion.

| Benchmark | Workflow | Unit of completion |
|---|---|---|
| BPMN-Simple-A | Three service tasks increment a counter from 0 to 3. | Process instance |
| BPMN-Simple-B | A business rule task calculates a fee from age, amount, country, and customer type. The DMN table sums the contributions of matching rules. | Process instance |
| BPMN-Warehouse | Five BPMN processes cover new orders, payments, order status, deliveries, and stock levels. | Committed business operation |
| BPMN-Broker | A trade proceeds through order submission, market feed when needed, settlement, and status lookup. | Settled trade cycle. Individual BPMN completions are also reported. |
| BPMN-PDF-INVOICE | Reads the structured invoice XML, checks tax groups, and posts a balanced journal entry. | Correctly posted incoming invoice |

BPMN-Simple-A and BPMN-Simple-B are based on the Camunda 7 alternatives comparison suite. The runner fetches the model and reference rules for BPMN-Simple-B from a pinned commit. [Upstream benchmark](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/tree/656f8f2524d6abff7459546313198d5385c4a267)

## Benchmark specifications

The versioned rulebooks define the workload, fixtures, scoring, correctness checks, and evidence to publish with a result. Their requirements apply to engines with relational or non-relational storage.

- [BPMN-Simple-A and BPMN-Simple-B specification v1.2](docs/bpmn-simple-specification.md)
- [BPMN-Warehouse specification v1.4](docs/bpmn-warehouse-specification.md)
- [BPMN-Broker specification v1.5](docs/bpmn-broker-specification.md)
- [BPMN-PDF-INVOICE specification](docs/bpmn-pdf-invoice-specification.md)
- [Resource measurement requirements for all workloads](docs/bpmn-resource-measurement.md)

The rulebooks and repository-authored benchmark examples use GNU GPL version 3 only. [License and covered files](LICENSE.md)

RevoAutomation maintains this repository and develops RevoDB. The same scoring and disclosure rules apply to every participating engine. See [Contributing](CONTRIBUTING.md) to submit adapters, corrections, or reproducible measurements.

## Result validity

The **100% correct response rule** applies to all engines and all workloads. The driver checks the expected output for every scored response. An incorrect answer, unexpected protocol status, overload rejection, timeout, or missing response invalidates the entire run. Report the reason and omit that run from throughput comparisons. A later successful retry cannot make it eligible. A New Order rejection prescribed by the workload is correct when it returns the expected outcome. It contributes zero to Warehouse throughput.

The **durable acknowledgement rule** applies to all workloads. The system must confirm required writes on non-volatile storage before reporting success. Runs using a RAM disk as durable storage or confirming writes before sync are ineligible for comparison. [Shared durability requirements](docs/bpmn-durability-requirements.md)

## Latest results · December 3, 2026 · short run

The five engines ran sequentially on an Intel Core i7-7820HQ with 8GB RAM under WSL2. Each case used the same **-1M** window of **15 seconds of warm-up and 60 seconds of measurement**. The first four workloads used 32 clients in four load-generator processes. PDF Invoice used four clients and the same validated corpus across engines.

![Five linear throughput charts from the December 3 short run](results/2026-12-03-1m/throughput.svg)

| Workload | RevoDB | CIB seven | Operaton | Flowable | Kogito |
|---|---:|---:|---:|---:|---:|
| BPMN-Simple-A-1M | 3,784.18 | 308.20 | 337.57 | 474.12 | 126.28 |
| BPMN-Simple-B-1M | 3,380.25 | 230.33 | 233.37 | 311.82 | 152.20 |
| BPMN-Warehouse-1M | 631.05 | 40.12 | 42.48 | 39.47 | 64.67 |
| BPMN-Broker-1M (local EGen fixture) | 448.93 | 14.23 | 14.63 | 14.75 | 42.67 |
| BPMN-PDF-INVOICE-1M | 357.40 | 9.78 | 9.48 | 5.47 | 2.13 |

Rates are verified completions per second in the units listed above. The PDF Invoice counts vary because all engines ran for the same duration. The Broker row uses the **local EGen fixture**. Results for the public synthetic Broker profile remain pending.

[Run report and validation notes](results/2026-12-03-1m/README.md) · [Machine-readable results and resource metrics](results/2026-12-03-1m/comparison.json)

### Resource usage

Values cover the measured engine stack over each 60-second window. CPU cycles are totals, RAM is the time-weighted mean and sampled peak, and IOPS are block operations per second.

| Workload | Engine | CPU cycles (billions) | Mean RAM (MiB) | Peak RAM (MiB) | Read IOPS | Write IOPS |
|---|---|---:|---:|---:|---:|---:|
| BPMN-Simple-A-1M | RevoDB | 503.75 | 680.97 | 833.63 | 3.08 | 772.20 |
| BPMN-Simple-A-1M | CIB seven | 1,108.40 | 1,360.87 | 1,554.98 | 1.35 | 498.52 |
| BPMN-Simple-A-1M | Operaton | 1,149.03 | 1,567.47 | 1,817.23 | 2.52 | 502.67 |
| BPMN-Simple-A-1M | Flowable | 1,072.85 | 1,123.33 | 1,459.80 | 0.03 | 577.20 |
| BPMN-Simple-A-1M | Kogito | 278.82 | 780.59 | 867.63 | 0.00 | 711.22 |
| BPMN-Simple-B-1M | RevoDB | 551.77 | 696.76 | 859.14 | 0.48 | 745.65 |
| BPMN-Simple-B-1M | CIB seven | 1,235.02 | 1,394.62 | 1,600.71 | 3.35 | 507.33 |
| BPMN-Simple-B-1M | Operaton | 1,215.07 | 1,436.90 | 1,710.85 | 3.08 | 493.95 |
| BPMN-Simple-B-1M | Flowable | 1,144.40 | 1,122.95 | 1,425.74 | 0.03 | 478.65 |
| BPMN-Simple-B-1M | Kogito | 378.83 | 677.60 | 768.25 | 0.00 | 730.83 |
| BPMN-Warehouse-1M | RevoDB | 416.91 | 1,234.59 | 1,382.80 | 32.97 | 1,631.17 |
| BPMN-Warehouse-1M | CIB seven | 1,017.93 | 1,770.70 | 1,892.43 | 86.47 | 642.83 |
| BPMN-Warehouse-1M | Operaton | 993.71 | 1,939.25 | 2,031.66 | 74.85 | 650.63 |
| BPMN-Warehouse-1M | Flowable | 1,067.35 | 1,854.17 | 1,932.24 | 51.00 | 567.30 |
| BPMN-Warehouse-1M | Kogito | 226.45 | 1,450.49 | 1,489.67 | 2.35 | 561.97 |
| BPMN-Broker-1M (local EGen) | RevoDB | 898.81 | 1,078.88 | 1,335.12 | 1.12 | 708.00 |
| BPMN-Broker-1M (local EGen) | CIB seven | 1,081.44 | 1,579.09 | 1,783.67 | 4.57 | 354.37 |
| BPMN-Broker-1M (local EGen) | Operaton | 1,082.29 | 1,571.50 | 1,844.20 | 3.85 | 364.85 |
| BPMN-Broker-1M (local EGen) | Flowable | 1,090.23 | 1,488.49 | 1,713.91 | 0.02 | 409.70 |
| BPMN-Broker-1M (local EGen) | Kogito | 470.12 | 982.95 | 1,087.28 | 0.00 | 894.90 |
| BPMN-PDF-INVOICE-1M | RevoDB | 445.28 | 905.42 | 1,096.64 | 13.92 | 717.23 |
| BPMN-PDF-INVOICE-1M | CIB seven | 861.84 | 1,295.49 | 1,489.61 | 9.50 | 474.52 |
| BPMN-PDF-INVOICE-1M | Operaton † | 775.08 | 1,251.70 | 1,451.80 | 0.15 | 233.80 |
| BPMN-PDF-INVOICE-1M | Flowable † | 834.04 | 904.71 | 989.45 | 0.43 | 177.25 |
| BPMN-PDF-INVOICE-1M | Kogito † | 88.25 | 640.64 | 648.53 | 0.07 | 294.68 |

† The Operaton, Flowable, and Kogito invoice resource values come from separate follow-up runs. Their matching throughput and invoice counts are in the [PDF Invoice resource follow-up](results/2026-12-03-1m/README.md#pdf-invoice-resource-follow-up).

Earlier results remain available in the [November multi-engine run](results/2026-11-29-multi-engine/README.md), the [Kogito concurrency sweep](results/2026-11-30-kogito-concurrency/README.md), and the [December 1 fixed-count invoice run](results/2026-12-01-pdf-invoice/README.md).

[^camunda8]: Camunda 8 is excluded from the benchmark runners and published comparisons. The archived Self-Managed guide is available for internal evaluation under the applicable license terms. [Camunda terms](https://legal.camunda.com/licensing-and-other-legal-terms) · [Archived Self-Managed evaluation guide](https://github.com/RevoAutomation/BPMN-complexBenchmark/blob/1e31f65971fe0e8d92bfb65f95acbc8c15a220c3/docs/camunda8-local-evaluation.md)

## BPMN diagrams

### BPMN-Simple-A · Counter increments

![BPMN-Simple-A starts, increments the counter in three service tasks, and ends.](docs/bpmn/scenario-a.png)

### BPMN-Simple-B · Pricing decision

![BPMN-Simple-B starts, evaluates the Pricing DMN decision in one business rule task, and ends.](docs/bpmn/scenario-b.png)

### BPMN-Warehouse

The load generator selects one of five independently deployed processes. The numbered panels show the operations performed inside each service task. New Order includes an invalid-item case that rolls back its database changes after processing the earlier order lines. [Warehouse BPMN models and operations](benchmarks/portable/warehouse)

![Warehouse process flows and service-task operations for New Order, Payment, Order Status, Delivery, and Stock Level. New Order reads master data, allocates an order number, processes 5–15 order lines, and calculates the total. A simulated invalid last item rolls back the order and follows the rejection branch.](docs/bpmn/warehouse.png)

### BPMN-Broker

The Python load driver calls the independently deployed models in sequence. Market orders proceed directly from Trade Order to Trade Result. Limit orders go through Market Feed before settlement. Both paths end with a Trade Status lookup. [Broker BPMN models and operations](benchmarks/portable/broker)

![Broker process flows and service-task operations. Trade Order checks authorization, estimates costs and queues an event. Market Feed updates quotes and triggers eligible orders. Trade Result matches positions and posts settlement. Trade Status reads the persisted outcome.](docs/bpmn/broker.png)

## Setup and first run

Use Linux x86-64 or WSL2 on x86-64 with Docker running Linux containers and cgroup v2. Install Git, curl, tar, gzip, Python 3.10 or later with `venv`, and a C compiler with static libc for the resource sampler. On Debian or Ubuntu, the Python and compiler packages are `python3`, `python3-venv`, `gcc`, and `libc6-dev`. Install k6 for Simple-A, Simple-B and Warehouse. [k6 installation](https://grafana.com/docs/k6/latest/set-up/install-k6/)

Clone the public repository and prepare the Python environment in a Linux shell.

~~~sh
git clone https://github.com/RevoAutomation/BPMN-complexBenchmark.git
cd BPMN-complexBenchmark
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
~~~

For a first run with Flowable, use the synthetic two-client Broker fixture. This command builds the engine and worker images and provisions a fresh test database.

~~~sh
python run_flowable.py --case BPMN-Broker --clients 2 --workers 2 \
  --warmup 5 --measure 15 --output out/flowable-smoke
~~~

For the four packaged RevoDB workloads, follow the checksum and installation steps for the [four-workload demo](https://github.com/RevoAutomation/RevoDB-Demo/releases/tag/v0.1.0-demo.2). Accept the evaluation agreement in the installer. Then start with Simple-A from the benchmark checkout.

~~~sh
python run.py --case BPMN-Simple-A --clients 2 --warmup 2 --measure 10 --output out/revodb-smoke
~~~

Once Simple-A passes, drop `--case BPMN-Simple-A` to check all four workloads. The reference results above were collected with a development runtime and an internal multi-engine runner. Treat these short setup checks as function tests with their own profile.

The runner builds local images from the release binaries. Each workload runs in isolated containers with a fresh test database. The runner validates the business results, writes a JSON file per workload, and removes the test containers and their volumes. If needed under WSL, set `DOCKER_BIN=docker.exe`. Use `K6_BIN` to select a different k6 binary.

## Run your own measurements

Run the `-1M` profile with `--short` for **15 seconds of warm-up and 60 seconds of measurement**. The default `-10M` profile uses **60 seconds of warm-up and 600 seconds of measurement**. Both use the same workload eligibility rules. [Measurement profiles](docs/bpmn-measurement-profiles.md)

~~~sh
python run.py --short --clients 32 --pool-size 32 --output out/short
python run.py --clients 32 --pool-size 32 --output out/full

python benchmarks/resource_report.py merge --output out/full/combined.json \
  out/full/BPMN-Simple-A-10M.json out/full/BPMN-Simple-B-10M.json \
  out/full/BPMN-Warehouse-10M.json out/full/BPMN-Broker-10M.json
~~~

Use `--case BPMN-Simple-A BPMN-Simple-B` to select the two simple workloads. Their short IDs A and B are also accepted. Use the same option to select the other workloads and `--warehouses` to set the Warehouse data scale. For Broker, use `--broker-clients 32` for the public 32-client reference data scale or `--broker-clients 2` for a smoke test. The runner seeds enough distinct synthetic accounts and securities for the selected client count.

### Portable adapter runs

The Flowable 8.0.0 and Kogito 10.2.0 JVM runners build their images and start isolated stacks. They use the shared Warehouse and Broker models and the same example business operations. Install `requirements.txt` and make k6 available for Warehouse.

~~~sh
python run_flowable.py --clients 2 --workers 2 --warmup 5 --measure 15 --output out/flowable-smoke
python run_kogito.py --clients 2 --warmup 5 --measure 15 --output out/kogito-smoke
~~~

Select a workload with `--case BPMN-Warehouse` or `--case BPMN-Broker`. Use `--short` for `-1M` or the default duration for `-10M`. For Broker at 32 clients, pass `--clients 32` to generate the matching synthetic fixture. The standalone adapters use k6 for Warehouse and a threaded Python driver for Broker. Record those load-generator settings when comparing them to the historical four-process runs.

### PDF invoice runs

Use the [PDF invoice setup](benchmarks/portable/pdf-invoice/README.md) for the canonical BPMN model, the validated fixture downloads and the runners for RevoDB 19, CIB seven, Operaton, Flowable and Kogito. RevoDB 19 has its own demo package for this workload.

For `-1M`, use `python run_invoice.py --short` with the same corpus and engine options as the `-10M` default. Keep results from historical fixed-count invoice runs separate from both profiles.

Both scored timing profiles collect CPU time, hardware cycles, RAM and separate read and write block IOPS for the engine stack. The console and JSON `summary` include per-instance CPU and RAM costs, mean and sampled peak RAM, IOPS and combined block operations per instance. The JSON `resources` object includes per-service measurements. Broker retains settled trade cycles per second as its primary score and reports BPMN instance metrics separately. Hardware counting uses `CAP_PERFMON`. Missing counters are reported as `null` in JSON. The load generator runs outside the measured services. [Resource measurement requirements and reporting protocol](docs/bpmn-resource-measurement.md)

## Business workloads

Warehouse and Broker use individual BPMN 2.0 processes for business operations. Service tasks perform the operations and gateways route business outcomes. Compare the same workflow, fixture scale and measurement profile across engines.

### Warehouse ordering and fulfillment

New Order reads customer and item data, allocates an order number, creates order lines and adjusts inventory. An invalid final item exercises rollback. Payment posts and records a customer payment. Order Status retrieves the order and its lines, Delivery fulfills pending orders, and Stock Level checks recent items for low inventory. The score counts committed business operations per second across these five paths. The ACID checks cover the observable guarantees described in the [Warehouse rulebook](docs/bpmn-warehouse-specification.md).

### Broker order lifecycle

Concurrent clients alternate market and limit buys using distinct accounts and securities. A qualifying quote releases a pending limit order. A durable event links order submission to settlement, where the system updates holdings and financial records. The driver reads back trade status and checks the ordered history before scoring a cycle. The score counts verified settled trade cycles per second. The report includes individual BPMN completions. [Broker rulebook and fixture](docs/bpmn-broker-specification.md)

## Optional implementation examples

The following SQL-based examples use a relational data store. You can implement an equivalent adapter with a different storage model and use the same rulebooks and BPMN models.

### Run against your own CIB seven test instance

The included runner provisions RevoDB. The same load drivers also work with a prepared CIB seven instance. For Warehouse or Broker, provision a fresh relational business data store, set `BENCHMARK_DATABASE_URL`, and apply `schema.sql`, `cibseven/worker.sql`, and the matching seed.

~~~sh
package=benchmarks/portable/warehouse
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 -f "$package/schema.sql" -f "$package/cibseven/worker.sql"
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 --set=warehouses=2 --set=seed=42 -f benchmarks/seed-oltp.sql
python benchmarks/portable/deploy.py cibseven "$API_URL" "$package/cibseven"
python benchmarks/portable/worker.py cibseven "$API_URL" "$package/cibseven/connector.json"
~~~

Run the worker in a separate terminal or container. For a resource comparison, include the worker containers with `--service`. You can then start Warehouse in another terminal.

~~~sh
mkdir -p out
ENGINE=cibseven API_URL="$API_URL" WAREHOUSES=2 CLIENTS=32 RUN_ID=cib-warehouse-01 \
  python benchmarks/resource_report.py --benchmark BPMN-Warehouse --warmup 60 --measure 600 \
  --service engine=cibseven --service postgres=postgres --service worker=worker \
  --output out/cib-warehouse.json -- k6 run --quiet benchmarks/portable/load.js
~~~

Use `benchmarks/portable/broker` and its synthetic seed for Broker. Its load driver is `python benchmarks/portable/broker/load.py cibseven "$API_URL" --clients 2`.

For BPMN-Simple-A and BPMN-Simple-B, deploy the upstream CIB seven models and DMN decision with process IDs `ScenarioA` and `ScenarioB`. Run `python -c 'from run import references; references()'` to fetch the reference rules for BPMN-Simple-B. Set `ENGINE=cibseven` and set `BENCH_SCENARIO` to the selected workload. Use `--benchmark BPMN-Simple-A` or `--benchmark BPMN-Simple-B` with `k6 run --quiet benchmarks/compare-cibseven.js`.

### Measure an independently prepared BPMN-PDF-INVOICE deployment

Prepare a deployment and validated corpus as described in the PDF invoice specification. Run the sampler with `--benchmark BPMN-PDF-INVOICE` and your load driver in place of the k6 command above. Include every container required for invoice processing and persistence. The driver must use the shared timestamps and return the audited counts in the documented format. [Invoice workload](docs/bpmn-pdf-invoice-specification.md) · [Driver result format](docs/bpmn-resource-measurement.md#driver-result-format)

## BPMN-Warehouse ACID verification

The RevoDB runner can run the ACID checks in a fresh seeded test database.

~~~sh
python run.py --acid --output out/acid-rapidoris
~~~

For a prepared deployment, use a dedicated test database with the Warehouse seed and deployed models. The CIB seven test adapter handles its own external tasks during these checks. Keep the regular workers and load generators disconnected from this database during the test. Set `BENCHMARK_DATABASE_URL` to the test database and `BENCHMARK_ENGINE_TOKEN` when the API requires a token.

~~~sh
python3 benchmarks/portable/warehouse/acid.py rapidoris "$RAPIDORIS_URL" \
  --isolated-test-db --postgres-container "$RAPIDORIS_PG" \
  --output results/warehouse-acid-rapidoris/acid.json

python3 benchmarks/portable/warehouse/acid.py cibseven "$CIB_URL" \
  --isolated-test-db --connector benchmarks/portable/warehouse/cibseven/connector.json --postgres-container "$CIB_PG" \
  --output results/warehouse-acid-cibseven/acid.json
~~~

The `--postgres-container` option enables an abrupt database process stop and restart with the same volume. The suite verifies that the DSN points to the selected container before stopping it. The recovery test reports `not_run` when this option is omitted. Under WSL, `DOCKER_BIN` can point to `docker.exe`. Use `--consistency-only` to check the same invariants read-only after a load test.

Each case reports `passed`, `failed`, or `not_run`. The suite checks four Warehouse invariants, business transactions, concurrent calls, and crash recovery. The RevoDB profile also tests joint rollback of business data and process history. The CIB seven profile checks task redelivery after the worker's database commit. The reports identify the additional cases for repeatable price reads, phantom rows, media failures, and power failures. [RevoDB ACID report](results/warehouse-acid-rapidoris/acid.json) · [CIB seven ACID report](results/warehouse-acid-cibseven/acid.json)

## Repository and release

Authorized evaluators can obtain the runtime separately from the [RevoDB Demo downloads](https://github.com/RevoAutomation/RevoDB-Demo/releases). The build recipes fetch the required Docker base images from their respective providers.

Use [GitHub Releases](https://github.com/RevoAutomation/BPMN-complexBenchmark/releases) for versioned source and approved fixtures. Share a reproducible measurement through the [benchmark result form](https://github.com/RevoAutomation/BPMN-complexBenchmark/issues/new?template=benchmark-result.yml). [Contributing](CONTRIBUTING.md) · [Private vulnerability reporting](SECURITY.md)
