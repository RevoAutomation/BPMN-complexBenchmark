# BPMN-PDF-INVOICE results

December 1, 2026

The standard run uses 100 warm-up invoices and 3,000 measured invoices from the same validated synthetic corpus. The systems ran sequentially on the same host under WSL 2 with four concurrent clients. CIB seven, Operaton, and Flowable used four external workers each. Kogito used the Quarkus JVM with Kafgres segment storage. These preliminary measurements record the sync settings exercised by the runners. They include no independent power-loss test.

| Engine | Correct measured bookings | Measurement time | Correct bookings/s |
| --- | ---: | ---: | ---: |
| CIB seven 2.2.0 | 3,000 / 3,000 | 294.38 s | 10.19 |
| Operaton 2.2.1 | 3,000 / 3,000 | 305.37 s | 9.82 |
| Flowable 8.0.0 | 3,000 / 3,000 | 647.53 s | 4.63 |
| Kogito 10.2.0 | 3,000 / 3,000 | 1,476.86 s | 2.03 |

Every scored system passed the booking and persisted history checks. Synchronous commit and fsync were enabled, including segment sync before acknowledgement for Kafgres. The elapsed time excludes setup, PDF validation and XML extraction, warm-up, and post-run reconciliation.

Manifest SHA-256: `bf1adeed17692715c4ceede958b62b2fb9d6015e56f0c1d0fdec6f0a88c86e3e`.

## Earlier RevoDB run

The RevoDB 0.1 development build correctly posted 30,000 measured invoices in 82.46 seconds, or 363.82 bookings/s, after 1,000 warm-up invoices. This was an earlier run with a different measurement cohort and is reported separately from the standard run.

[Benchmark rulebook](../../docs/bpmn-pdf-invoice-specification.md) · [Standard run machine-readable results](java-3100.json) · [Earlier RevoDB run](revodb-31000.json)
