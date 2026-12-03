<!-- SPDX-License-Identifier: GPL-3.0-only -->

# BPMN-Warehouse benchmark specification

**Version 1.4 · December 3, 2026**

Licensed under [GNU GPL version 3 only](../LICENSE.md).

## 1. Scope and requirements

BPMN-Warehouse measures how many verified warehouse operations a system completes per second under concurrent load. The system under test includes the BPMN engine, its persistence services, the business data store, and any workers or connectors required to finish requests. The workload driver generates inputs and observes results.

**MUST** denotes a requirement, **SHOULD** denotes a recommended practice, and **MAY** denotes an option. Changes to the data scale, input distribution, pacing, or measurement protocol MUST be named and disclosed as a separate profile. Comparisons SHOULD use the same profile. Every scored profile MUST meet the shared durability requirements. The specification defines observable behavior and data relationships. Implementations MAY use any engine and any durable data store that satisfy the workload and verification requirements.

## 2. Processes and outcomes

The five [source BPMN models and task bindings](../benchmarks/portable/warehouse/package.json) define the workload. A system MUST execute the BPMN workflow, including its outcome routing, for every request. Engine-specific deployment annotations, variable encodings, native bindings, and external job workers MAY be used if the work, results, and side effects are equivalent. All required business work MUST be performed on the measured request path.

| Process | Required work and observable result |
|---|---|
| **New Order** | Read warehouse, district, customer, and item data. Allocate the district's next order number, create an order and a pending-order record, update stock, write the lines, and calculate the total. Return the order ID and processed lines. An injected invalid final item causes a rejection and rolls back order number allocation, order records, and any preceding stock and line writes. |
| **Payment** | Resolve the customer by ID or last name in the supplied warehouse and district. For surname lookups, order matches by first name and customer ID and choose the lower middle match for an even count. Update warehouse and district year-to-date amounts and the customer's balance and payment totals. Append payment history and return the payment ID. |
| **Order Status** | Resolve the customer using the same lookup rules. Read the latest order and return its status and lines. |
| **Delivery** | For each district in the warehouse, deliver the oldest pending order when one exists. Remove it from the pending queue, set its carrier and line delivery timestamps, and update the customer's balance and delivery count. Return the delivered orders at workflow completion. |
| **Stock Level** | Inspect the latest 20 orders in a district and count distinct items whose stock in the selected warehouse is below the supplied threshold. Return that count. |

The driver MUST check the expected outcome and output for each completed request. The reference checks the New Order ID and line count, Payment ID, Order Status line list, Delivery result list, and Stock Level count. Independent data checks are covered in §5.

## 3. Fixture and load

Each measured run starts with a fresh business fixture and empty workload process history. Generate deterministic start data from the warehouse count and seed. Preserve the logical data, identifiers, and relationships for the selected fixture across all implementations in a comparison. The reference uses **two warehouses and seed 42**, 10 districts per warehouse, 3,000 customers and initial orders per district, 900 initial pending orders per district, and 100,000 items with one stock record per item and warehouse.

Reference clients run in a closed loop with one request outstanding per client and **zero think time**. Assign home warehouses round-robin. Choose district IDs from 1–10 and customer IDs from 1–3,000. Use the same generator and distributions across engines. Keep a distinct request identifier for each logical operation and preserve it across any retry.

| Input | Reference distribution |
|---|---|
| Workflow mix | 45% New Order, 43% Payment, 4% Order Status, 4% Delivery, 4% Stock Level. These are draw probabilities. Report actual counts. |
| New Order | Draw 5–15 lines with item IDs from 1–100,000 and quantities from 1–10. Supply approximately 1% of lines remotely when multiple warehouses exist. Inject item 100,001 on the last line of approximately 1% of New Order requests. |
| Payment | Draw amounts between 1.00 and 5,000.00 in increments of 0.01. Choose a remote customer warehouse and district for approximately 15% of payments when multiple warehouses exist. |
| Customer lookup | Select a generated last name for approximately 60% of Payment and Order Status requests. Use a customer ID otherwise. |
| Delivery and Stock Level | Draw a carrier ID from 1–10 or a stock threshold from 10–20, respectively. |

Record the actual driver implementation and random-sequence method.

## 4. Measurement and scoring

Initialize engines, workers, and clients before warm-up. Apply the same workload in warm-up and measurement without restoring the fixture or clearing history between phases. The reference setup uses **32 clients across four processes, eight clients per process**, in both [measurement profiles](bpmn-measurement-profiles.md). Use `BPMN-Warehouse-1M` for 15 seconds of warm-up and 60 seconds of measurement, or `BPMN-Warehouse-10M` for 60 and 600 seconds respectively. Disclose the durations for each run. Client count MAY vary during saturation tests. Record each count separately and hold the other settings fixed.

Load and resource sampling MUST share the same measurement interval. Score by validated completion timestamp. Include completions at or after the start and before the stop, including operations started during warm-up. Drain in-flight operations after the cutoff and exclude their late completions. Latency includes all time from request start to validated result, including worker and polling time. The reference latency sample includes expected rejections. Disclose the scope of any alternative latency sample.

**Warehouse throughput = (verified completions − expected New Order rollbacks) ÷ measurement seconds.**

The unit is **committed business operations/s** and includes completed read-only workflows. Count a logical operation once. A correctly rejected New Order contributes zero to the numerator. Report committed New Orders and per-operation counts where collected, total expected rollbacks, and p50, p95, and p99 latency.

A run is eligible for comparison only with **100% correct responses**. Every response to a scored request MUST match the expected protocol status and business result. Wrong results, error responses including overload rejections, timeouts, and missing responses invalidate the entire run. A later successful retry does not cancel a failed response. Publish invalid runs with the failure reason and exclude their throughput from comparisons. An incomplete window or failed configured correctness check also invalidates the run. A deliberately rejected New Order counts as a correct response only when the expected rejection is confirmed.

All scored profiles MUST satisfy the [shared durability requirements](bpmn-durability-requirements.md). The reference profile requires active process history. Verify persisted completion history and report whether the check covered a sample or reconciled all instances.

## 5. Correctness and ACID evidence

Run reproducible checks on an isolated fixture using the tested engine and persistence configuration. Observations may use an application API or storage-specific inspection if both can establish the required outcome. Report the performance measurement and ACID coverage separately. Record the method, expected and observed outcome, and **passed**, **failed**, or **not run** for each case.

| Property | Correctness evidence |
|---|---|
| **Atomicity** | Test a committed Payment and a forced rollback, checking the affected business records. Verify that an invalid New Order leaves no partial order, stock change, or district number advance. A claim of joint rollback requires an injected history-write failure and a check that business data, the process instance, and operation receipt roll back together. For deployments that split business commits from process advancement, test redelivery after a committed worker action and check for duplicate effects. Report this recovery test separately from joint rollback. |
| **Consistency** | Check that warehouse year-to-date totals equal district totals, each district's next order number follows its latest order, nonempty pending queues are contiguous suffixes, and order-line totals reconcile by district. Check the seed and post-fault state. The suite also supports a read-only post-load check. |
| **Isolation** | Check Order Status visibility of an in-flight New Order before and after commit or rollback. Exercise two competing New Orders and concurrent Payment and Delivery on commit and rollback paths. Check IDs and balances after completion. |
| **Durability** | To claim process-crash recovery, abruptly stop the persistence service, restart it with the same durable data, and verify that committed business state and history survive and consistency checks pass. Record the case as not run if a disposable crash target is unavailable. |

Disclose separately whether repeatable price reads, phantom reads, physical media failures, and power failures were tested. Publish the case-level evidence with any ACID claim.

## 6. Result disclosure

Publish machine-readable measurements and identify:

- Specification version, source and fixture revisions, BPMN model and adapter, engine and storage service versions, and execution transformations or tuning.
- Host CPU and cores, RAM, storage, OS and VM limits, container and worker layout, network path, pool sizes, commit mode, and history settings.
- Warehouse count, seed, generator revision, client and process counts, pacing, measurement start and stop in UTC, phase durations, repetitions, and retries.
- Verified completions, expected rollbacks, committed throughput, latency percentiles, technical errors, and correctness and history results.
- Report resources under the [shared resource measurement requirements](bpmn-resource-measurement.md).

Show all valid repetitions or disclose how a representative value was selected. Mark reruns and their reasons. Prefer sequential comparisons on the same host with comparable resource limits and background load.
