"""Count durable process finishes and verify witness IDs in the Kafgres log."""
import argparse
from contextlib import closing
import json
from time import monotonic

from kafka import KafkaConsumer, TopicPartition

TOPIC = "kogito-processinstances-events"


def audit(bootstrap, prefix, end, witnesses):
    partitions = {TopicPartition(TOPIC, int(partition)): offset
                  for partition, offset in end.items() if offset > 0}
    completed = set()
    if not partitions:
        raise ValueError("There are no durable Kogito history records")
    with closing(KafkaConsumer(bootstrap_servers=bootstrap, enable_auto_commit=False,
                              group_id=None, request_timeout_ms=8000, api_version_auto_timeout_ms=5000)) as consumer:
        consumer.assign(partitions)
        for partition in partitions:
            consumer.seek(partition, 0)
        pending = set(partitions)
        deadline = monotonic() + 120
        while pending:
            if monotonic() >= deadline:
                raise TimeoutError("Kafgres did not return the full history window")
            for partition, records in consumer.poll(timeout_ms=500).items():
                for record in records:
                    if record.offset >= partitions[partition]:
                        continue
                    event = json.loads(record.value)
                    data = event.get("data") or {}
                    if (event.get("type") == "ProcessInstanceStateDataEvent"
                        and str(data.get("processId", "")).startswith(prefix)
                        and data.get("eventType") == 2 and data.get("state") == 2):
                        completed.add(data["processInstanceId"])
            pending = {partition for partition in pending if consumer.position(partition) < partitions[partition]}
            if pending:
                consumer.pause(*(set(partitions) - pending))
    return {"persistedInstances": len(completed), "verifiedWitnesses": len(completed & witnesses)}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bootstrap")
    parser.add_argument("prefix")
    parser.add_argument("end", type=json.loads)
    parser.add_argument("witnesses", nargs="*")
    args = parser.parse_args()
    print(json.dumps(audit(args.bootstrap, args.prefix, args.end, set(args.witnesses))))
