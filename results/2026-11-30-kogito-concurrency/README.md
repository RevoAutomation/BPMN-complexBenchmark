# Kogito concurrency sweep

November 30, 2026, Europe/Berlin. Kogito 10.2.0 on Quarkus JVM and Kafgres 0.3.1 ran on the same Intel Core i7-7820HQ WSL2 host as the multi-engine benchmark. Each workload and client count used a fresh stack, four Python load-generator processes, 60 seconds of warm-up, and 60 seconds of measurement. The JDBC pool limit was 32. PostgreSQL synchronous commits and Kafgres segment sync before acknowledgment stayed enabled.

| Concurrent clients | Simple-A completions/s | Simple-A p95 (ms) | Simple-B completions/s | Simple-B p95 (ms) |
|---:|---:|---:|---:|---:|
| 10 | 37.33 | 420.0 | 44.62 | 362.0 |
| 25 | 81.02 | 470.0 | 100.30 | 399.0 |
| 50 | **91.37** | 979.9 | **110.82** | 837.0 |
| 100 | 58.98 | 2,528.0 | 94.15 | 1,416.0 |

All eight scored runs passed the 100% correct response rule. Two attempts stopped before producing an eligible measurement. Simple-A at 50 clients exposed a fixed 32-client limit in the load generator. Simple-B at 100 clients stopped during its initial Kafgres setup. Both were rerun with fresh containers and complete measurement windows.

The [machine-readable summary](sweep.json) links to the eight raw reports with latency and resource measurements. The [cross-engine chart](../2026-11-29-multi-engine/throughput.png) uses each workload's best Kogito result from this sweep. The original multi-engine measurements have their [own report](../2026-11-29-multi-engine/README.md).

## Run the load against a prepared Kogito deployment

Use the [pinned PiU Kogito reference deployment](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/tree/656f8f2524d6abff7459546313198d5385c4a267) with the ScenarioA and ScenarioB endpoints and the matching rules file. For the measured JDBC pool limit, set QUARKUS_DATASOURCE_JDBC_MAX_SIZE=32 on the Kogito container. Keep PostgreSQL synchronous_commit and Kafgres fsync_before_ack enabled. Use a fresh Kogito/Kafgres stack for each invocation. Set KOGITO_URL to its HTTP endpoint and PIU_ROOT to the reference checkout. The [Python load generator](../../benchmarks/kogito_load.py) produces a client-side throughput, correctness, and latency report. The archived resource metrics were captured separately by the benchmark harness.

~~~sh
python benchmarks/kogito_load.py A "$KOGITO_URL" \
  --clients 50 --processes 4 --warmup 60 --measure 60 \
  --output out/kogito-A-50.json
~~~

To repeat the sweep, run A and B separately at 10, 25, 50, and 100 clients with a fresh stack for each run. For B, add the option --rules "$PIU_ROOT/load/scenario-b-rules.json" and select a different output path. The driver distributes clients across the requested processes, including uneven splits such as 7/6/6/6 for 25 clients. Each client waits for its response before sending the next request. Any incorrect response or request error invalidates the run.
