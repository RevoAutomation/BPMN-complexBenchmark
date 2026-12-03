# Multi-engine benchmark run

November 29–30, 2026, Europe/Berlin. Intel Core i7-7820HQ under WSL2. Each engine ran sequentially on the same host. The load generator ran four Python processes with eight clients each. Each successful pairing used one 300-second measurement window.

![Throughput by engine for the measured workloads and the pending public Broker profile on linear axes starting at zero.](throughput.png)

The invoice panel shows the December 1 BPMN-PDF-INVOICE runs. RevoDB used 1,000 warm-up PDFs and 30,000 measured invoices. The Java runs were configured for 100 warm-up PDFs and 3,000 measured invoices. [BPMN-PDF-INVOICE run report](../2026-12-01-pdf-invoice/README.md)

Each panel uses its own linear scale, starting at zero. The chart includes the best Kogito results from the [60-second follow-up sweep](../2026-11-30-kogito-concurrency/README.md). The tables on this page preserve the original five-minute measurements.

| Workload | RevoDB | CIB seven | Operaton | Flowable | Kogito |
|---|---:|---:|---:|---:|---:|
| BPMN-Simple-A | 3,390.14 | 465.25 | 399.28* | 675.23 | 25.90 |
| BPMN-Simple-B | 3,080.46 | 339.07 | 337.85 | 448.56 | 32.47 |
| BPMN-Warehouse | 492.71 | 63.33 | 68.97 | No adapter | No adapter |

## Latency and resources

CPU time and hardware cycles are summed across the measured stack services. CPU costs exclude the external load generator. RAM includes the file cache charged to the containers. Peak RAM is the largest simultaneous sample across measured services.

| Workload | Engine | Completions | p95 (ms) | CPU (ms/completion) | Cycles (millions/completion) | RAM mean / peak (MiB) |
|---|---|---:|---:|---:|---:|---:|
| BPMN-Simple-A | RevoDB | 1,017,043 | 14.00 | 0.77 | 2.31 | 1,754.50 / 2,126.61 |
| BPMN-Simple-A | CIB seven | 139,575 | 115.00 | 13.18 | 37.58 | 2,734.45 / 2,822.91 |
| BPMN-Simple-A | Operaton* | 119,785 | 143.00 | 14.98 | 40.20 | 2,611.30 / 2,687.80 |
| BPMN-Simple-A | Flowable | 202,568 | 78.00 | 8.34 | 23.82 | 2,517.96 / 2,709.96 |
| BPMN-Simple-A | Kogito | 7,769 | 1,336.00 | 14.09 | 30.85 | 1,577.01 / 1,593.16 |
| BPMN-Simple-B | RevoDB | 924,137 | 16.00 | 0.91 | 2.80 | 1,989.28 / 2,203.88 |
| BPMN-Simple-B | CIB seven | 101,721 | 153.00 | 18.75 | 54.35 | 2,780.27 / 2,846.84 |
| BPMN-Simple-B | Operaton | 101,354 | 155.00 | 18.83 | 54.60 | 2,732.29 / 2,817.92 |
| BPMN-Simple-B | Flowable | 134,569 | 119.00 | 13.48 | 38.44 | 2,592.30 / 2,718.59 |
| BPMN-Simple-B | Kogito | 9,742 | 1,053.00 | 12.80 | 29.24 | 1,290.01 / 1,324.47 |
| BPMN-Warehouse | RevoDB | 147,814 | 263.00 | 4.19 | 12.07 | 2,292.14 / 2,491.36 |
| BPMN-Warehouse | CIB seven | 18,999 | 959.65 | 87.00 | 253.99 | 2,721.35 / 2,817.30 |
| BPMN-Warehouse | Operaton | 20,692 | 865.50 | 78.16 | 232.95 | 2,770.51 / 2,824.98 |

## Result validity

The [comparison rule](../../README.md#result-validity) requires 100% correct answers for every engine. A measurement window with an overload response, timeout, or incorrect answer is ineligible for throughput comparison.

The public synthetic Broker profile was introduced after these measurements.

## Measurement scope

- RevoDB warmed up for 120 seconds. CIB seven 2.2.0, Operaton 2.2.1, Flowable 8.0.0, and Kogito JVM 10.2.0 warmed up for 300 seconds.
- The compared stacks include their data services and any external task workers. The load driver uses each engine's execution interface. Results reflect the complete deployment and request path on this host.
- Warehouse used two warehouses and seed 42. Throughput counts committed business operations. The driver expected a rollback for some New Order requests.
- The relational data stores used synchronous commits. Kogito retained acknowledged process events in Apache Kafka with synchronous flushing. Kogito's audit checks retained event counts. History verification therefore differs across engines.
- An asterisk marks the Operaton Simple-A follow-up measurement on November 30. Docker Desktop in WSL could not bind the HTTP port for BPMN-Simple-A during the initial run. The follow-up kept the same engine images, load profile, and run durations.
- Flowable and Kogito have no Warehouse or Broker adapter in this run.
- The published Kogito values use the separate Kafka broker described above. The updated comparison runner uses Quarkus JVM with Kafgres 0.3.1 for both JDBC persistence and acknowledged process events. A Kafgres measurement is a separate configuration. [PiU reference deployment](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/blob/656f8f2524d6abff7459546313198d5385c4a267/k8s/kogito-jvm/kogito-jvm.yaml)

[Machine-readable results and configuration](comparison.json)

Regenerate the chart from the JSON with Matplotlib installed.

~~~sh
python results/2026-11-29-multi-engine/plot_throughput.py
~~~
