"""Execute a code-generated Kogito benchmark model."""
import json

from worker import call


def execute_kogito(url, code, variables, token=None):
    endpoint = "".join(word.title() for word in code.split("-"))
    result = call(url, endpoint, {"benchmarkData": variables}, token=token, status=201)
    state = result["benchmarkData"]
    instance = result["id"]
    if not isinstance(state, dict) or not instance:
        raise RuntimeError(f"Kogito returned an incomplete result for {code}")
    return {"status": "completed", "instanceId": instance, "variables": state}


KAFGRES_IMAGE = "kafgres-postgres:0.3.1-pg16"
KOGITO_IMAGE = "bpmn-complexbenchmark/kogito:10.2.0"
KOGITO_AUDIT_IMAGE = "bpmn-complexbenchmark/kogito-history:1"


def kogito_environment(database, user, secret, pool):
    env = {
        "QUARKUS_DATASOURCE_JDBC_URL": f"jdbc:postgresql://pg:5432/{database}",
        "QUARKUS_DATASOURCE_USERNAME": user,
        "QUARKUS_DATASOURCE_PASSWORD": secret,
        "QUARKUS_DATASOURCE_JDBC_MAX_SIZE": str(pool),
        "KAFKA_BOOTSTRAP_SERVERS": "pg:9092",
        "JAVA_TOOL_OPTIONS": "-Xmx1g",
    }
    return [arg for key, value in env.items() for arg in ("-e", f"{key}={value}")]


def configure_kafgres(sql):
    storage = json.loads(sql("""SELECT json_build_object(
        'version', (SELECT extversion FROM pg_extension WHERE extname='kafgres'),
        'storageEngine', current_setting('kafgres.storage_engine'),
        'fsyncBeforeAck', current_setting('kafgres.fsync_before_ack'))"""))
    if storage != {"version": "0.3.1", "storageEngine": "segment", "fsyncBeforeAck": "on"}:
        raise RuntimeError(f"Unexpected Kafgres storage settings: {storage}")
    sql("""SELECT kafgres_create_topic('kogito-' || topic || '-events', partitions)
           FROM (VALUES ('processinstances',4), ('usertaskinstances',1), ('processdefinitions',1)) t(topic,partitions)""")
    return storage


def audit_kogito(docker, network, sql, family, observed, witnesses=()):
    offsets = sql("""SELECT json_object_agg(partition, coalesce(high_watermark, log_start_offset))
                     FROM kafgres_partition_offsets('kogito-processinstances-events')""")
    result = json.loads(docker("run", "--rm", "--network", network, KOGITO_AUDIT_IMAGE,
                              "pg:9092", "Bpmn" + family.title(), offsets, *sorted(witnesses), timeout=145))
    return {"mode": "durable Kafgres completion audit", **result,
            "passed": result["persistedInstances"] >= observed > 0 and result["verifiedWitnesses"] == len(witnesses)}
