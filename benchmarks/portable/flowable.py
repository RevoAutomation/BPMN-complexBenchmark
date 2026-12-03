"""Start a Flowable instance and read its committed process result."""
from time import monotonic, sleep
from urllib.parse import quote, urlencode

from worker import call, flowable_output


def execute_flowable(url, code, variables, token=None, interval=.05, timeout=25):
    started = call(url, "process-api/runtime/process-instances", {
        "processDefinitionKey": code, "variables": flowable_output(variables),
    }, token=token, status=201)
    instance = started["id"]
    deadline = monotonic() + timeout
    history_path = f"process-api/history/historic-process-instances/{quote(instance, safe='')}"
    query = urlencode({"processInstanceId": instance, "size": 100})
    while monotonic() < deadline:
        history = call(url, history_path, method="GET", token=token, status=200)
        if history.get("deleteReason"):
            raise RuntimeError(f"Flowable deleted {code} instance {instance}")
        if history.get("endTime"):
            page = call(url, f"process-api/history/historic-variable-instances?{query}",
                        method="GET", token=token, status=200)
            if page["total"] != len(page["data"]):
                raise RuntimeError(f"Incomplete Flowable variables for instance {instance}")
            return {"status": "completed", "instanceId": instance, "variables": {
                item["variable"]["name"]: item["variable"]["value"] for item in page["data"]
            }}
        sleep(interval)
    raise TimeoutError(f"Flowable instance {instance} of {code} did not complete")
