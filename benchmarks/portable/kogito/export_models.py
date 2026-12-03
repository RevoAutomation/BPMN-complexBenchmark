"""Generate Kogito codegen resources from the canonical Warehouse and Broker models."""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

BPMN = "http://www.omg.org/spec/BPMN/20100524/MODEL"
DROOLS = "http://www.jboss.org/drools"
JAVA_PACKAGE = "com.revoautomation.benchmark.portableworkloads"
STATE = "benchmarkData"

for prefix, namespace in {
    "bpmn": BPMN, "drools": DROOLS, "bpmndi": "http://www.omg.org/spec/BPMN/20100524/DI",
    "dc": "http://www.omg.org/spec/DD/20100524/DC", "di": "http://www.omg.org/spec/DD/20100524/DI",
}.items():
    ET.register_namespace(prefix, namespace)


def tag(namespace, local):
    return f"{{{namespace}}}{local}"


def element(parent, local_name, text=None, **attributes):
    result = ET.SubElement(parent, tag(BPMN, local_name), attributes)
    result.text = text
    return result


def task_bindings(node, code):
    node_id = node.get("id")
    node.tag = tag(BPMN, "task")
    # Kogito uses the task name as part of a generated Java method name.
    node.set("name", node_id)
    node.set(tag(DROOLS, "taskName"), "BenchmarkOperation")
    specification = element(node, "ioSpecification")
    inputs = []
    for name in ("Process", "Node", "Input"):
        input_id = f"{node_id}_{name}"
        data = element(specification, "dataInput", id=input_id, name=name)
        data.set(tag(DROOLS, "dtype"), "java.util.Map" if name == "Input" else "java.lang.String")
        inputs.append(input_id)
    result_id = f"{node_id}_Result"
    result = element(specification, "dataOutput", id=result_id, name="Result")
    result.set(tag(DROOLS, "dtype"), "java.util.Map")
    input_set = element(specification, "inputSet")
    for input_id in inputs:
        element(input_set, "dataInputRefs", input_id)
    element(element(specification, "outputSet"), "dataOutputRefs", result_id)
    for input_id, value in zip(inputs[:2], (code, node_id), strict=True):
        mapping = element(node, "dataInputAssociation")
        element(mapping, "targetRef", input_id)
        assignment = element(mapping, "assignment")
        element(assignment, "from", value)
        element(assignment, "to", input_id)
    mapping = element(node, "dataInputAssociation")
    element(mapping, "sourceRef", STATE)
    element(mapping, "targetRef", inputs[2])
    mapping = element(node, "dataOutputAssociation")
    element(mapping, "sourceRef", result_id)
    element(mapping, "targetRef", STATE)


def java_predicate(expression):
    """Compile the string equality and OR subset used by the two packages."""
    clauses = []
    for term in re.split(r"\s+or\s+", expression.strip()):
        match = re.fullmatch(r'outcome\s*=\s*"([A-Za-z0-9_]+)"', term)
        if not match:
            raise ValueError(f"Unsupported gateway condition: {expression}")
        clauses.append(f'"{match[1]}".equals({STATE}.get("outcome"))')
    return "return " + " || ".join(clauses) + ";"


def export(source, output):
    definition = ET.parse(source)
    process = definition.find(tag(BPMN, "process"))
    code = process.get("id")
    if not re.fullmatch(r"BPMN-(?:WAREHOUSE|BROKER)(?:-[A-Z]+)+", code):
        raise ValueError(f"Unexpected benchmark ID: {code}")
    process_id = "".join(word.title() for word in code.split("-"))
    process.attrib.update({"id": process_id, "processType": "Public",
                           tag(DROOLS, "packageName"): JAVA_PACKAGE, tag(DROOLS, "version"): "1.0"})
    item = ET.Element(tag(BPMN, "itemDefinition"), id="BenchmarkDataType", structureRef="java.util.Map")
    definition.getroot().insert(list(definition.getroot()).index(process), item)
    variable = ET.Element(tag(BPMN, "property"), id=STATE, name=STATE, itemSubjectRef="BenchmarkDataType")
    process.insert(next(index for index, node in enumerate(process) if node.tag != tag(BPMN, "documentation")), variable)
    nodes = {node.get("id"): node for node in process}
    priorities = {}
    for flow in process.findall(tag(BPMN, "sequenceFlow")):
        flow_id = flow.get("id")
        source_id = flow.get("sourceRef")
        element(nodes[source_id], "outgoing", flow_id)
        element(nodes[flow.get("targetRef")], "incoming", flow_id)
        condition = flow.find(tag(BPMN, "conditionExpression"))
        if condition is not None:
            priorities[source_id] = priorities.get(source_id, 0) + 1
            flow.set(tag(DROOLS, "priority"), str(priorities[source_id]))
            condition.text = java_predicate(condition.text)
            condition.set("language", "http://www.java.com/java")
    for gateway in process.findall(tag(BPMN, "exclusiveGateway")):
        if gateway.get("default"):
            gateway.set("gatewayDirection", "Diverging")
    for task in process.findall(tag(BPMN, "serviceTask")):
        task_bindings(task, code)
    for node in definition.iter():
        if node.get("bpmnElement") == code:
            node.set("bpmnElement", process_id)
    definition.write(output / f"{process_id}.bpmn", encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    root, output = map(Path, sys.argv[1:])
    output.mkdir(parents=True, exist_ok=True)
    for family, expected in (("warehouse", 5), ("broker", 4)):
        models = sorted((root / family).glob("*.bpmn"))
        if len(models) != expected:
            raise ValueError(f"Expected {expected} canonical {family} BPMN models")
        for model in models:
            export(model, output)
