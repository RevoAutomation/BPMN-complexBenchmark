<!-- SPDX-License-Identifier: GPL-3.0-only -->

# BPMN-Broker benchmark specification

**Version 1.5 · December 3, 2026**

Licensed under [GNU GPL version 3 only](../LICENSE.md).

## 1. Scope and requirements

BPMN-Broker measures how many trades a BPMN system can submit, settle, and verify per second under concurrent load. The measured system includes the engine, its persistence services, the business data store, and any required workers. The market simulator in the load driver triggers the process chain and delivers events through a durable event outbox.

**MUST** denotes a requirement, **SHOULD** denotes a recommended practice, and **MAY** denotes an option. Changes to data scale, trade mix, quote batch, pacing, or measurement protocol MUST be named and disclosed as a separate profile. Comparisons SHOULD use the same profile. Every scored profile MUST meet the shared durability requirements. The specification defines observable behavior and data relationships. Implementations MAY use any engine and any durable data store that satisfy the workload and verification requirements.

## 2. Processes and business state

The four [source BPMN models and task bindings](../benchmarks/portable/broker/package.json) are individually deployed. Each invocation MUST execute the BPMN workflow and preserve its observable outcome and side effects. Engine-specific variable encodings, native bindings, and workers MAY be used. Reading and acknowledging the outbox are part of the driver protocol. The outbox is a logical interface. Any implementation MAY supply equivalent durable event lookup, correlation, and acknowledgement. All required business work MUST be performed on the measured request path.

| Process | Required work and observable result |
|---|---|
| **Trade Order** | Resolve the account, security, and executor authorization. Estimate costs for the trade. Record the order and its initial history. Market orders enter the submitted state and emit an event. Limit orders stay pending until triggered by Market Feed. Unauthorized or deliberately rolled-back orders return the corresponding rejection and leave no trade effects. |
| **Market Feed** | Process the quote batch, update security prices and volumes, and identify pending trades eligible for submission. Append status history and emit outbox events for newly triggered trades. Return the quote count and triggered trade IDs. Repeating the same logical request must not apply the batch twice. |
| **Trade Result** | Settle the submitted trade identified by the market event. Match holding lots, update aggregate holdings, calculate charges, commission and applicable tax, and post settlement. For cash trades record the cash movement. Update broker totals and mark the trade completed. Retrying settlement must preserve the posted settlement and financial effects. |
| **Trade Status** | Read the persisted trade, status history, and settlement details. The reference driver verifies the completed trade and the ordered history for the selected path. |

The source models run as separate process instances. The outbox event links settlement to the trade ID. Trade Order finishes after order submission or rejection.

## 3. Fixture and load

Start from a fresh fixture free of effects from prior load. The public reference profile uses the [synthetic seed](../benchmarks/portable/broker/seed.sql) `synthetic-broker-v1`, with 100 accounts and 32 securities for 32 clients. The seed includes deterministic opening balances, starting quotes, holding lots and fees. Disclose the fixture revision and account and security counts. Results for other fixtures and scales belong to separate profiles.

Use a closed-loop driver with one in-flight cycle per client and **zero think time**. Assign a distinct account and security to each client. The driver takes accounts ordered by ID and securities ordered by symbol. The account owner is the executor. The fixture MUST contain enough distinct accounts and securities for the requested client count. Clients alternate market and limit **buys of one share**, starting with a market buy. This targets a 50/50 mix. Report actual market and limit counts.

| Step | Market buy | Limit buy |
|---|---|---|
| Submit | Start Trade Order and verify **submitted**. | Start Trade Order at the client's quote price and verify **pending**. For each limit cycle lower the client's previous quote by 0.01 from the seeded starting price, with a floor of 0.0100. |
| Trigger | Find the trade's **market_order** outbox event. | Send one Market Feed invocation with 20 copies of the qualifying quote, each of volume one. Verify the quote count and that exactly the intended trade was triggered. Find its **trigger_limit** outbox event. |
| Settle | Start Trade Result with the same trade ID and event ID. Verify that it completed the trade, then mark the outbox event delivered. | Apply the same settlement and delivery checks. |
| Verify persisted result | Run Trade Status and verify **submitted → completed**. | Run Trade Status and verify **pending → submitted → completed**. |

Use distinct request IDs for new actions and stable IDs for retries. Key Trade Result retries by market event. Preserve the link between the submitted trade, event, posted settlement, and status through the cycle. Sell, stop-loss, delegated authorization, and other supported paths are exercised in correctness tests outside the reference throughput mix.

## 4. Measurement and scoring

Initialize engines, workers, and clients before warm-up. Exercise the same workload in warm-up and measurement without restoring the fixture or clearing history between phases. The reference setup uses **32 clients across four processes, eight clients per process**, in both [measurement profiles](bpmn-measurement-profiles.md). Use `BPMN-Broker-1M` for 15 seconds of warm-up and 60 seconds of measurement, or `BPMN-Broker-10M` for 60 and 600 seconds respectively. Disclose the durations for each run. Client count MAY vary in separately reported saturation tests.

Load and resource sampling MUST share the same measurement interval. Count a cycle once if its last validated step finishes at or after the measurement start and before the stop. This includes cycles started during warm-up. Drain in-flight cycles after the cutoff and exclude their late completions. Latency runs from the first request to verified Trade Status and includes transport, worker execution, Market Feed when applicable, and outbox work.

**Broker throughput = verified settled trade cycles ÷ measurement seconds.**

A market cycle contains three workflows. A limit cycle contains four. Publish stage counts and explain how they were attributed. For the reference benchmark run, attribute stages to the measured cycle they belong to. If stage counts use each stage's completion timestamp, report that distinction. Only verified settled cycles contribute to primary throughput. Report market and limit counts and p50, p95, and p99 end-to-end latency.

A run is eligible for comparison only with **100% correct responses**. Every response to a scored request MUST match the expected protocol status and business result. Wrong results, error responses including overload rejections, timeouts, and missing responses invalidate the entire run. A later successful retry does not cancel a failed response. Publish invalid runs with the failure reason and exclude their throughput from comparisons. An incomplete window or failed configured correctness check also invalidates the run. A duplicate settlement invalidates the run.

All scored profiles MUST satisfy the [shared durability requirements](bpmn-durability-requirements.md). The reference profile requires active process history. Verify persisted history and disclose its coverage. Business trade history and engine process history are separate records.

## 5. Correctness and recovery evidence

Run reproducible checks on an isolated, fresh fixture. Use controlled inputs for the cases below. Publish expected and observed results with status **passed**, **failed**, or **not run** for each case.

| Check | Correctness evidence |
|---|---|
| Rejection and rollback | Verify that unauthorized and explicitly rolled-back orders leave trade, history, settlement, and outbox state unchanged. |
| Limit triggering and replay | A nonqualifying quote leaves an order pending. A qualifying quote triggers it once. Repeating the same quote request or redelivering the settlement event produces no duplicate volume, holding, cash, or settlement effect. |
| Settlement and accounting | Verify that holdings and lot quantities reconcile with the fixture. Cash, tax, fees, broker totals, and settlements match expected outcomes. Include cash and margin trades, FIFO and LIFO, and short-position behavior. |
| Persistence and status | Read back the ordered state transitions and reported settlement with Trade Status. Check that they match the selected trade path. |
| Crash and storage durability | Record restart, crash, media, and power-loss checks separately when performed. The defined Broker checks cover business behavior and replay safety. A full ACID fault matrix and atomic rollback across the entire multi-process cycle are outside their scope. |

## 6. Result disclosure

Publish machine-readable measurements and verification evidence. Identify:

- Specification, source and model revisions, engine and adapter versions, storage services, transformations, and tuning.
- Host CPU and cores, RAM, storage, OS and VM limits, engine and worker layout, network path, connection pools, commit mode, and history settings.
- Fixture type, generation parameters, imported counts, driver revision, assignment of accounts and symbols, client and process counts, pacing, measurement start and stop in UTC, phase durations, and repetitions.
- Total verified cycles, throughput, market and limit counts, stage counts and attribution, latency percentiles, errors, history verification, and correctness coverage.
- Report resources under the [shared resource measurement requirements](bpmn-resource-measurement.md).

Show all valid repetitions or disclose how a representative value was selected. Mark follow-up measurements and their reasons. Prefer sequential comparisons on the same host with comparable resource limits and background load.
