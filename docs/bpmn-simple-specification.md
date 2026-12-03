<!-- SPDX-License-Identifier: GPL-3.0-only -->

# BPMN-Simple-A and BPMN-Simple-B benchmark specification

**Version 1.2 · December 3, 2026**

Licensed under [GNU GPL version 3 only](../LICENSE.md).

## Workloads

| Benchmark | Input and process | Required response |
|---|---|---|
| **BPMN-Simple-A** | Start with a fresh counter set to zero. Execute three sequential BPMN service tasks, each incrementing the counter by one, and reach the end event. | The process has finished successfully and returns the numeric counter value **3**. |
| **BPMN-Simple-B** | Supply age 18–99, amount 0–100,000, country from DE/AT/CH/FR/NL, and customer type from standard/premium/business/student. Draw each input independently from its specified range or set. Execute one BPMN business rule task evaluating the 100-rule Pricing decision table with DMN COLLECT SUM, then reach the end event. | The process has finished successfully and returns the exact numeric sum of **all** matching fees. The driver computes the expected result independently from the reference rules, including the always-matching rule. |

Execute the BPMN model for every request. Adapters may use engine-specific API and model annotations when the observable workflow and output stay equivalent. Use the fixed reference model and rules for comparisons. [Pinned upstream models and rules](https://github.com/Marcin-Pankowski/camunda7-alternatives-benchmark/tree/656f8f2524d6abff7459546313198d5385c4a267)

## Measurement and validity

All scored profiles MUST satisfy the [shared durability requirements](bpmn-durability-requirements.md).

- Use closed-loop clients with one outstanding request per client. The reference setup uses 32 concurrent clients in both [measurement profiles](bpmn-measurement-profiles.md). Use `-1M` for 15 seconds of warm-up and 60 seconds of measurement, or `-10M` for 60 and 600 seconds respectively. Disclose the driver, warm-up duration, storage durability, and history settings.
- An eligible run MUST deliver **100% correct responses**. Check both the successful protocol status and the expected business result for every measured request. A wrong value, incomplete process, error response, overload rejection, timeout, or missing response invalidates the **entire run**. A successful retry does not erase the failed response.
- Count each valid process completion once when its verified response arrives within the measurement window. Divide the count by measurement seconds to obtain **verified process instances per second**. Report end-to-end p95 latency, the actual counts, and the measurement configuration. Record invalid runs with their reason and exclude them from comparative throughput scores. Report resources under the [shared resource measurement requirements](bpmn-resource-measurement.md).
