"""Publish a compiled benchmark package to an explicitly selected test engine."""
import argparse
import hashlib
import json
import os
import urllib.error
import urllib.request
import uuid
from pathlib import Path

from worker import call


def external(url, paths, engine, token=None):
    if engine == "flowable" and len(paths) != 1:
        raise ValueError("Flowable accepts one BPMN resource per deployment.")
    boundary = uuid.uuid4().hex
    parts = []
    if engine == "cibseven":
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="deployment-name"\r\n\r\nbenchmark-{boundary}\r\n'.encode())
    for path in paths:
        name = {"cibseven": path.name, "flowable": "file", "camunda8": "resources"}[engine]
        parts.append(f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"; filename="{path.name}"\r\n'
                     'Content-Type: application/xml\r\n\r\n'.encode() + path.read_bytes() + b"\r\n")
    endpoint = {"cibseven": "engine-rest/deployment/create", "camunda8": "v2/deployments",
                "flowable": "process-api/repository/deployments"}[engine]
    headers = {"Content-Type": f"multipart/form-data; boundary={boundary}"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(f"{url.rstrip('/')}/{endpoint}",
                                 b"".join(parts) + f"--{boundary}--\r\n".encode(), headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"{endpoint}: HTTP {error.code}: {error.read().decode()}") from error


def native(request, models):
    deployments = {}
    definitions = {item["code"]: item for item in request("GET", "processes")}
    for model in models:
        code = model.name.removesuffix(".diefirma.bpmn")
        definition = definitions.get(code)
        if definition is None:
            definition = request("POST", "processes", {"code": code, "name": code, "area": "Benchmark", "revision": 0})
        if definition["area"] != "Benchmark":
            raise ValueError(f"Existing process {code} belongs to a different area")
        payload = model.read_bytes()
        name = f"{code} · {hashlib.sha256(payload).hexdigest()[:16]}"
        variants = request("GET", f"bpmn?processDefinitionId={definition['id']}")
        variant = next((item for item in variants if not item["archived"] and item["name"] == name), None)
        if variant is not None:
            detail = request("GET", f"bpmn/{variant['id']}")
            variant = detail["model"] if detail["xml"] == payload.decode() else None
        if variant is None:
            variant = request("POST", "bpmn", {"name": name, "xml": payload.decode(), "revision": 0,
                              "processDefinitionId": definition["id"], "transitionActions": []})
        if definition["activeVariantId"] != variant["id"]:
            request("POST", f"processes/{definition['id']}/variants/{variant['id']}/activate",
                    {"definitionRevision": definition["revision"], "variantRevision": variant["revision"]})
        deployments[code] = variant["id"]
    return deployments


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine", choices=("diefirma", "cibseven", "camunda8", "flowable"))
    parser.add_argument("url")
    parser.add_argument("build", type=Path)
    args = parser.parse_args()
    token = os.environ.get("BENCHMARK_ENGINE_TOKEN")
    models = sorted(args.build.glob(f"*.{args.engine}.bpmn"))
    if not models:
        parser.error("No compiled BPMN files found for the selected engine")
    if args.engine == "diefirma":
        if not token:
            parser.error("BENCHMARK_ENGINE_TOKEN must authorize bpmn:manage")
        result = native(lambda method, path, data=None: call(args.url, f"api/{path}", data, method=method, token=token),
                        models)
    elif args.engine == "flowable":
        result = {path.name: external(args.url, [path], args.engine, token) for path in models}
    else:
        result = external(args.url, [*models, *sorted(args.build.glob(f"*.{args.engine}.dmn"))], args.engine, token)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
