<!-- SPDX-License-Identifier: GPL-3.0-only -->

# BPMN-PDF-INVOICE Benchmark Rulebook

**Version 1.2 · December 3, 2026**

This benchmark measures the number of incoming invoices correctly posted per second by an executable BPMN 2.0 workflow. The input is the structured invoice XML extracted from a fixed set of synthetic hybrid PDF invoices.

## 1. Workload

- Use the reference BPMN model, corpus manifest, and fixture validation report for the run. Record their versions or SHA-256 digests.
- Use a prevalidated corpus of distinct EUR invoices of type 380 in the ZUGFeRD/Factur-X EN 16931 profile. Prepare separate ordered reserves for warm-up and measurement with enough invoices for the fastest system. Each reserve contains equal numbers of four cases: standard 19% VAT, mixed 19% and 7% VAT, exemption (E), and mixed standard and zero-rated VAT (Z). For `-1M`, assign the first fifth of the invoices of each case to warm-up, rounded up, and the rest to measurement. Preserve manifest order within both reserves.
- Assign every invoice to exactly one phase. Use the same manifest order, tax rules, master data and expected outputs for every system in a direct comparison. The manifest identifies each invoice and contains hashes for its PDF and embedded XML.
- Provide the same buyer, supplier, accounts and posting rules in each fresh benchmark environment. Preserve the records written during warm-up for the measured phase.

## 2. Setup

- Validate the original PDFs once before the run or reuse a validation report for the exact same bytes. Validate the PDF/A-3 container and embedded invoice XML against the schema and business rules for its declared profile. Validation errors disqualify the affected corpus.
- Confirm the hashes, extract the embedded XML byte-for-byte, and stage it with stable document references. A process instance must read and process the staged XML when it runs. Setup may load source documents and master data.
- Finish setup, model deployment or compilation, engine and worker startup, and corpus staging before warm-up. PDF validation and attachment extraction are outside both phases.

## 3. Process execution

- Start one real BPMN process instance for each invoice. It must read the source, evaluate the applicable checks and XOR routes, import the invoice, verify its tax groups, and post its journal entry before reaching the successful booking end event.
- Keep the same task and routing semantics, including default paths, priority, and business outcomes. Engine-specific task bindings, expression compilation and semantically equivalent merge or split constructs are allowed. Evaluate the rules against the actual invoice variables during execution.
- Preserve invoice headers, lines and tax breakdowns. Reconcile net amounts, VAT and gross totals using exact decimal accounting. Post the expense, deductible VAT where applicable, and supplier liability according to the benchmark posting rules. The journal must balance and only one booking may count for each invoice.
- Run the same load profile for all systems in a comparison. The reference profile uses four concurrent clients, each with at most one outstanding invoice. Report the client count and any engine workers, pools, and other relevant concurrency settings. Do not retry a failed invoice as a fresh submission to replace a failed measurement.

## 4. Correctness and durability

The [shared durability requirements](bpmn-durability-requirements.md) also apply.

- A scored run requires **100% correct bookings** in both phases. For every invoice, verify the expected BPMN outcome and applicable case checks, persisted invoice totals, line count, tax groups, journal postings by account and completed process history at the successful booking end event. Check invoice and instance identities for duplicates.
- Persist acknowledged business writes and the primary workflow completion on durable storage before acknowledging success. Use synchronous durable writes and keep process history recording enabled. A RAM disk, an in-memory-only store, or a mode that acknowledges writes ahead of durable storage is ineligible.
- A secondary history projection may be asynchronous if the primary completion is durably acknowledged and the projection is checked after the measurement. Persisted end-state evidence must be verified for every instance before publishing a score.
- An aborted, incomplete, timed-out or incorrect run has no score. Archive its status separately from scored results.

## 5. Timing and reporting

1. Select the [measurement profile](bpmn-measurement-profiles.md). Warm up for 15 seconds for `BPMN-PDF-INVOICE-1M` or 60 seconds for `BPMN-PDF-INVOICE-10M`. Drain and verify in-flight warm-up work before measurement.
2. Measure for 60 seconds for `-1M` or 600 seconds for `-10M`. Count verified responses received at or after the start and before the cutoff. Include request handling, workflow execution, task and worker communication, and booking commits.
3. Stop submitting at the cutoff. Drain and audit in-flight work. Report late completions separately and exclude them from the score. Exhausting either invoice reserve before the cutoff invalidates the run.
4. Reconcile every result after timing. Report **correctly posted invoices confirmed within the measurement window ÷ measurement seconds** only when all checks pass. Use the [shared resource measurement requirements](bpmn-resource-measurement.md) to report resources per verified booking.

Publish the number of submitted, finished and verified invoices in each phase, elapsed measurement time, throughput, and any errors or retries. Include corpus, model, and rules versions, engine and runtime versions, storage and durability settings, history mode, client and worker counts, and hardware and operating-system details available for the run. Keep experiments using different cohorts or load profiles clearly identified.

The workload tests the defined synthetic invoices and posting rules. It is not a general test of tax treatment, regulatory compliance, or arbitrary electronic-invoice formats.

## License

This rulebook is licensed under the [GNU General Public License, version 3](../LICENSE.md) (GPL-3.0-only).
