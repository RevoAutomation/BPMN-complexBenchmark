# December 3, 2026 short benchmark run

The benchmark ran on an Intel Core i7-7820HQ laptop under WSL2. The runner executed cases sequentially, with one 15-second warm-up and one 60-second measurement per case. The results cover RevoDB, CIB seven, Operaton, Flowable, and Kogito.

| Workload | Load and fixture | Unit |
|---|---|---|
| BPMN-Simple-A-1M and BPMN-Simple-B-1M | 32 clients across four load-generator processes | Verified process instances |
| BPMN-Warehouse-1M | 32 clients across four processes, two warehouses, seed 42 | Committed business operations |
| BPMN-Broker-1M | 32 clients across four processes, local EGen 1.14.0 fixture with 5,000 accounts and 685 securities | Verified settled trade cycles |
| BPMN-PDF-INVOICE-1M | Four clients per engine and a shared validated corpus with reserves of 6,200 warm-up and 24,800 measured invoices | Correctly posted invoices |

Expected Warehouse rejections passed the response checks and contribute zero to throughput. The Broker fixture defines a separate profile. Scores for the [public synthetic Broker fixture](../../docs/bpmn-broker-specification.md#3-fixture-and-load) are pending.

## PDF Invoice results

Every engine used the full 60-second measurement window. The number of completed invoices varied with throughput.

| Engine | Warm-up invoices | Correct measured invoices | Invoices/s |
|---|---:|---:|---:|
| RevoDB | 4,803 | 21,444 | 357.40 |
| CIB seven | 95 | 587 | 9.78 |
| Operaton | 93 | 569 | 9.48 |
| Flowable | 39 | 328 | 5.47 |
| Kogito | 32 | 128 | 2.13 |

## Validation and resource coverage

All 20 process cases recorded zero technical errors. The invoice runners reported the same count for correct and completed invoices in every case. The process cases checked 32 persisted witnesses per run where individual witness checks were available. Kogito Simple-A and Simple-B used an aggregate retained-event audit. Every case recorded synchronous commit and fsync enabled. Kogito additionally recorded segment fsync before acknowledgement. This run records sync settings and workload checks. Power-loss testing was outside its scope.

The [machine-readable report](comparison.json) contains throughput, completion counts, available latency percentiles, and resource measurements. CPU time, memory and block I/O per BPMN instance are reported where collected. The Broker throughput counts whole trades, and the per-instance resource fields count the individual BPMN instances within those cycles. Invoice resource measurements are available for RevoDB and CIB seven.

[Five-panel throughput chart](throughput.svg) · [Benchmark overview](../../README.md#latest-results--december-3-2026)
