# Local evaluation with Camunda 8 Self-Managed

Use this guide for internal, non-production evaluation with synthetic data.
Camunda's SaaS Trial terms prohibit benchmarking. The Self-Managed terms
describe internal performance evaluation. This project's published comparison
omits Camunda 8. Review the terms for your exact distribution and use.
[Camunda Legal Center](https://legal.camunda.com/licensing-and-other-legal-terms)

## Start Camunda locally

Download the 8.10 Docker Compose distribution and follow the
[official installation guide](https://docs.camunda.io/docs/8.10/self-managed/quickstart/developer-quickstart/docker-compose/install-start/).
Use the lightweight environment on your own machine and bind published ports
to loopback. Keep the distribution's configuration files and .env together.
From the unpacked distribution directory, run:

~~~sh
docker compose up -d
docker compose ps
curl --fail http://127.0.0.1:8080/v2/topology
~~~

If your Compose configuration publishes a different port, use that port below.
Run the remaining commands from the benchmark checkout with Python, k6 and
the project dependencies installed. No RevoDB binary is needed.

~~~sh
export API_URL=http://127.0.0.1:8080
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
mkdir -p out/camunda8
~~~

## BPMN-Simple-A and BPMN-Simple-B

Fetch the Camunda models from the same upstream revision used by the suite.
Deploy them to a fresh local stack. The models run their script and decision
tasks in the engine.

~~~sh
upstream=https://raw.githubusercontent.com/Marcin-Pankowski/camunda7-alternatives-benchmark/656f8f2524d6abff7459546313198d5385c4a267
ref=benchmarks/.scenario-b-reference
mkdir -p "$ref" out/camunda8/simple
python -c 'from run import references; references()'
curl --fail --location "$upstream/k8s/camunda8/scenario-a.bpmn" \
  -o out/camunda8/simple/scenario-a.camunda8.bpmn
cp "$ref/scenario-b.bpmn" out/camunda8/simple/scenario-b.camunda8.bpmn
cp "$ref/pricing.dmn" out/camunda8/simple/pricing.camunda8.dmn
python benchmarks/portable/deploy.py camunda8 "$API_URL" out/camunda8/simple

for scenario in A B; do
  ENGINE=camunda8 BENCH_SCENARIO="$scenario" VUS=32 \
    k6 run --quiet benchmarks/compare-cibseven.js > "out/camunda8/simple-$scenario.txt" || break
done
~~~

The standard window is 60 seconds of warm-up and 600 seconds of measurement.
For a first smoke test, set WARMUP_SECONDS=15 and MEASURE_SECONDS=60.
Compare only runs with equivalent workload and settings.

## BPMN-Warehouse and BPMN-Broker

For each workload, provision a fresh local PostgreSQL test database
with fsync and synchronous_commit enabled. The database holds the workload's
business data and the existing benchmark operations used by both external-task
adapters. It is separate from the Camunda engine's internal storage unless you
choose to configure them together. Set BENCHMARK_DATABASE_URL to its DSN.

For Warehouse, prepare and deploy the fixture:

~~~sh
package=benchmarks/portable/warehouse
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 \
  -f "$package/schema.sql" -f "$package/cibseven/worker.sql"
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 \
  --set=warehouses=2 --set=seed=42 -f benchmarks/seed-oltp.sql
python "$package/../deploy.py" camunda8 "$API_URL" "$package/camunda8"
python "$package/../worker.py" camunda8 "$API_URL" "$package/cibseven/connector.json"
~~~

In another terminal with the same environment, run:

~~~sh
ENGINE=camunda8 WAREHOUSES=2 CLIENTS=32 RUN_ID=local-camunda8-warehouse \
  k6 run --quiet benchmarks/portable/load.js > out/camunda8/warehouse.txt
~~~

Stop the Warehouse worker and set BENCHMARK_DATABASE_URL to a fresh business
database for Broker. For the two-client synthetic profile, prepare the stack:

~~~sh
package=benchmarks/portable/broker
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 \
  -f "$package/schema.sql" -f "$package/cibseven/worker.sql" -f "$package/seed.sql"
python benchmarks/portable/deploy.py camunda8 "$API_URL" "$package/camunda8"
python benchmarks/portable/worker.py camunda8 "$API_URL" "$package/cibseven/connector.json"
~~~

In another terminal with the same environment, run:

~~~sh
python benchmarks/portable/broker/load.py camunda8 "$API_URL" --clients 2 \
  > out/camunda8/broker.json
~~~

To collect container resource metrics for these four workloads, wrap the load
command with benchmarks/resource_report.py and list all required containers,
including worker containers for Warehouse and Broker. Keep the load generator
outside those containers. [Resource sampler protocol](bpmn-resource-measurement.md#driver-result-format)

## BPMN-PDF-INVOICE

Use Camunda's
[PostgreSQL secondary-storage setup](https://docs.camunda.io/docs/8.10/self-managed/quickstart/developer-quickstart/docker-compose/secondary-storage/)
for the lightweight environment. Expose that fresh test database on loopback,
keep fsync and synchronous_commit enabled, and set BENCHMARK_DATABASE_URL
to the same database used by Camunda's history exporter. Keep Zeebe's storage
on disk with CAMUNDA_CLUSTER_RAFT_FLUSHENABLED=true and
CAMUNDA_CLUSTER_RAFT_FLUSHDELAY=0s for durable acknowledgements.

Use Python 3.11 or newer for this workload. Install the invoice dependencies, make a synthetic corpus and validate the
PDFs with the Mustang CLI. Set MUSTANG_JAR to the local path of the validator
JAR and install the DejaVu Sans font or specify a TTF with --font.
The following example sizes the reserves for a short profile. Increase them
for faster systems or the standard profile.

~~~sh
invoice=benchmarks/portable/pdf-invoice
pip install -r "$invoice/requirements.txt"
python "$invoice/generate_fixtures.py" out/camunda8/corpus --warmup 600 --measure 3000
python "$invoice/validate_fixtures.py" --corpus-dir out/camunda8/corpus \
  --mustang-jar "$MUSTANG_JAR" --report out/camunda8/validation.json
psql "$BENCHMARK_DATABASE_URL" -X -v ON_ERROR_STOP=1 \
  -f "$invoice/schema.sql" -f "$invoice/functions.sql" -f "$invoice/camunda8/worker.sql"
python "$invoice/run_camunda8.py" out/camunda8/corpus out/camunda8/validation.json \
  out/camunda8/invoice.json --short
~~~

The invoice runner deploys the model, manages its own four job workers,
and reconciles bookings and exported process history before reporting
throughput. Omit --short for the standard window. Prepare a fresh
database and a fresh corpus directory for a new run.

Stop the local Camunda environment with docker compose down from its
distribution directory.
