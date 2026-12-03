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

## PDF Invoice resource follow-up

Operaton, Flowable, and Kogito were rerun on the same laptop with four clients, the same validated corpus, synchronous commits, and the same 15-second warm-up and 60-second measurement as the original run. The follow-up included the required worker containers for Operaton and Flowable. All scored invoices were posted correctly.

| Engine | Run | Correct invoices | Invoices/s | CPU time (s) | CPU cycles (billions) | Mean RAM (MiB) | Peak RAM (MiB) | Read IOPS | Write IOPS |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| RevoDB | Original | 21,444 | 357.40 | 139.34 | 445.28 | 905.42 | 1,096.64 | 13.92 | 717.23 |
| CIB seven | Original | 587 | 9.78 | 284.39 | 861.84 | 1,295.49 | 1,489.61 | 9.50 | 474.52 |
| Operaton | Follow-up | 353 | 5.88 | 295.54 | 775.08 | 1,251.70 | 1,451.80 | 0.15 | 233.80 |
| Flowable | Follow-up | 181 | 3.02 | 318.05 | 834.04 | 904.71 | 989.45 | 0.43 | 177.25 |
| Kogito | Follow-up | 116 | 1.93 | 30.73 | 88.25 | 640.64 | 648.53 | 0.07 | 294.68 |

Each resource row uses the invoice count and throughput from the same measurement window. The follow-up ran at lower throughput for all three engines. The original throughput table and chart show the December 3 comparison.

## Validation and resource coverage

All 20 process cases recorded zero technical errors. The invoice runners reported the same count for correct and completed invoices in every case. The process cases checked 32 persisted witnesses per run where individual witness checks were available. Kogito Simple-A and Simple-B used an aggregate retained-event audit. Every case recorded synchronous commit and fsync enabled. Kogito additionally recorded segment fsync before acknowledgement. This run records sync settings and workload checks. Power-loss testing was outside its scope.

The [machine-readable report](comparison.json) contains the original 25 results, with resources for the 22 measured engine stacks. The three invoice reruns appear separately under `resourceFollowUp`. Resource records include the CPU cycle count for the window, mean and sampled peak RAM, and separate read and write operation counts and rates. Broker throughput counts whole trades, and its per-instance resource fields count the individual BPMN instances within those cycles.

[Five-panel throughput chart](throughput.svg) · [Benchmark overview](../../README.md#latest-results--december-3-2026--short-run)
