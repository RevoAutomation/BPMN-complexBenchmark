<!-- SPDX-License-Identifier: GPL-3.0-only -->

# Benchmark durability requirements

**Version 1.1 · December 1, 2026**

Licensed under [GNU GPL version 3 only](../LICENSE.md).

These requirements apply to BPMN-Simple-A, BPMN-Simple-B, BPMN-Warehouse, BPMN-Broker, and BPMN-PDF-INVOICE in every scored profile. **MUST** denotes a requirement.

## Durable acknowledgement

- The system under test **MUST** confirm that data needed for an acknowledged outcome have reached non-volatile storage before reporting success. This applies to authoritative workflow state, committed business changes, and workflow history and events required by the workload. It also applies to required intermediate acknowledgements, such as accepting a trade or recording an event the rest of the workflow depends on.
- The acknowledged outcome **MUST** survive a process crash, an operating-system crash, or a sudden loss of power, provided the non-volatile storage remains intact. The confirmation may use a synchronously flushed transaction log, a synchronous durable replication protocol, or another storage mechanism with the same guarantee. Batch commits are eligible when all covered operations wait for the durable confirmation.
- Asynchronous history export and derived views are eligible when the authoritative record is durable before acknowledgement and the required history can be recovered from it. The workload's history verification still applies.

## Eligible storage configuration

- A RAM disk, memory-backed volume, or volatile write-back cache **MUST NOT** serve as the durable copy of required state. Volatile caches and scratch space may be used alongside a durable copy.
- A configuration that acknowledges writes before the required durable confirmation is **ineligible**. This includes asynchronous commit, disabled write or log sync on the authoritative path, and broker acknowledgements issued while the sole copy is still in a volatile cache. The storage guarantees must hold across the filesystem, virtualization layer, storage controller, and any external service involved in the acknowledgement.
- A run **MUST** disclose the effective storage and sync settings for each authoritative store, the component that confirms the durable write, and any replication or caching relevant to that guarantee. If the settings or guarantee cannot be established, the run is ineligible. Runs under weaker durability may be documented as diagnostics in a separate section and **MUST** be excluded from benchmark rankings and comparative throughput charts.

Record any process, operating-system, or power-loss tests and their coverage separately. A successful readback or a process-restart test alone cannot establish power-loss survival.
