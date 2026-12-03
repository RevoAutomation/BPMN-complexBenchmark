"""Build an isolated local RevoDB stack from release binaries and run the selected workloads."""
import argparse
from contextlib import ExitStack
import json
import os
from pathlib import Path
import secrets
import subprocess
import sys
import time
import urllib.request

ROOT = Path(__file__).resolve().parent
BENCH = ROOT / "benchmarks"
BINARY = ROOT / ".rapidoris"
sys.path.insert(0, str(BENCH))
from resource_report import BENCHMARK_NAMES, BENCHMARK_UNITS, DockerSampler, Window, benchmark_id, print_result_summary, write_report
from portable.benchmark_profiles import add_timing_options, configure_timing, timed_name

DOCKER = os.environ.get("DOCKER_BIN", "docker")
K6 = os.environ.get("K6_BIN", "k6")
IMAGES = {"api": "bpmn-complexbenchmark/rapidoris:0.1.0", "postgres": "bpmn-complexbenchmark/postgres:0.1.0"}
UPSTREAM = "https://raw.githubusercontent.com/Marcin-Pankowski/camunda7-alternatives-benchmark/656f8f2524d6abff7459546313198d5385c4a267"
REFERENCE = BENCH / ".scenario-b-reference"
PACKAGED_CASES = ("A", "B", "BPMN-Warehouse", "BPMN-Broker")


def docker(*args, source=None, timeout=120):
    return subprocess.check_output([DOCKER,*args], input=source, text=True, timeout=timeout).strip()


def readiness(check):
    deadline = time.monotonic() + 90
    while time.monotonic() < deadline:
        try:
            if check():
                return
        except OSError:
            pass
        time.sleep(.3)
    raise RuntimeError("Benchmark service did not start.")


def api(url,secret,path,method="GET",body=None):
    data = json.dumps(body).encode() if body is not None else None
    headers = {"Authorization": "Bearer " + secret, "Content-Type":"application/json"}
    request = urllib.request.Request(url+path,data=data,method=method,headers=headers)
    with urllib.request.urlopen(request,timeout=20) as response:
        return json.load(response)


def publish(url, secret, code, xml, dmn=None):
    model={"name":BENCHMARK_NAMES.get(code.removeprefix("SCENARIO-"),code),"bpmnXml":xml}
    if dmn is not None:
        model["dmnXml"]=dmn
    result=api(url,secret,f"/api/processes/{code}","PUT",model)
    if result["version"] != 1:
        raise RuntimeError(f"Expected a fresh model for {code}.")


def references():
    REFERENCE.mkdir(exist_ok=True)
    for relative in ("k8s/camunda8/scenario-b.bpmn","k8s/camunda8/pricing.dmn","load/scenario-b-rules.json"):
        file=REFERENCE/Path(relative).name
        if not file.is_file():
            with urllib.request.urlopen(f"{UPSTREAM}/{relative}",timeout=30) as response:
                data=response.read()
            temp=file.with_suffix(file.suffix + ".pending")
            temp.write_bytes(data)
            temp.replace(file)


def run_case(case,args):
    prefix=f"bpmn-bench-{secrets.token_hex(6)}"
    db,service=prefix+"-db",prefix+"-api"
    secret=secrets.token_hex(24)
    caps=["--cap-add","PERFMON"] if args.cpu_cycles else []
    docker("network","create",prefix)
    try:
        docker("run","-d","--name",db,"--network",prefix,"--network-alias","pg",*caps,
               "-p","127.0.0.1::5432","-e","POSTGRES_USER=hugo_admin","-e","POSTGRES_DB=hugo",
               "-e","POSTGRES_PASSWORD="+secret,"-e","RAPIDORIS_RUNTIME_PASSWORD="+secret,
               IMAGES["postgres"],"-c",f"max_connections={max(80,args.pool_size+8)}","-c","synchronous_commit=on")

        def sql(source):
            return docker("exec","-i",db,"psql","-XqAt","-v","ON_ERROR_STOP=1","-U","hugo_admin","-d","hugo",
                          source=source,timeout=300)

        readiness(lambda: subprocess.run([DOCKER,"exec",db,"pg_isready","-h","127.0.0.1","-U","hugo_admin"],
                                          stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0)
        docker("run","-d","--name",service,"--network",prefix,*caps,"-p","127.0.0.1::8080",
               "-e","RAPIDORIS_DB_HOST=pg","-e","RAPIDORIS_API_KEY="+secret,"-e","RAPIDORIS_RUNTIME_PASSWORD="+secret,
               "-e",f"RAPIDORIS_POOL_SIZE={args.pool_size}",IMAGES["api"])
        address=lambda name,port: docker("port",name,f"{port}/tcp").splitlines()[0]
        url="http://"+address(service,8080)
        readiness(lambda: api(url,secret,"/health")["product"]=="Rapidoris")
        env=dict(os.environ,DOCKER_BIN=DOCKER,API_URL=url,API_TOKEN=secret,ENGINE="rapidoris",
                 WARMUP_SECONDS=str(args.warmup),MEASURE_SECONDS=str(args.measure),VUS=str(args.clients),CLIENTS=str(args.clients),
                 BENCHMARK_ENGINE_TOKEN=secret,BENCHMARK_DATABASE_URL=f"postgresql://hugo_admin:{secret}@{address(db,5432)}/hugo")
        postgres=json.loads(sql("""SELECT json_object_agg(name,current_setting(name)) FROM pg_settings
                                   WHERE name IN ('server_version','synchronous_commit','shared_buffers','checkpoint_timeout',
                                                  'max_connections','max_wal_size')"""))
        dataset={}
        if case in ("A","B"):
            code=f"SCENARIO-{case}"
            if case=="A":
                publish(url,secret,code,(BENCH/"scenario-a.bpmn").read_text())
                data,field,expected={"counter":0},"counter",3
            else:
                references()
                publish(url,secret,code,(REFERENCE/"scenario-b.bpmn").read_text(),(REFERENCE/"pricing.dmn").read_text())
                data,field,expected={"age":65,"amount":30000,"country":"FR","customerType":"business"},"fee",1254
            result=api(url,secret,f"/api/processes/{code}/execute","POST",{"variables":data})
            if result["status"]!="completed" or result["variables"][field]!=expected:
                raise RuntimeError("Reference output did not match.")
            dataset["reference_output"]=expected
            env["BENCH_SCENARIO"]=case
            command=[K6,"run","--quiet",str(BENCH/"compare-cibseven.js")]
        else:
            family="warehouse" if case=="BPMN-Warehouse" else "broker"
            source=BENCH/"portable"/family
            subprocess.run([str(BINARY/"install-fixture"),family,db],env=env,check=True)
            if family=="warehouse":
                sql(f"\\set warehouses {args.warehouses}\n\\set seed 42\n"+(BENCH/"seed-oltp.sql").read_text())
                dataset={"warehouses":args.warehouses,"seed":42,"customers":int(sql("SELECT count(*) FROM oltp.customer"))}
                env.update(WAREHOUSES=str(args.warehouses),RUN_ID=prefix,THINK_SECONDS="0",SEED="42")
                command=[K6,"run","--quiet",str(BENCH/"portable"/"load.js")]
            else:
                sql(f"\\set accounts {max(100, args.broker_clients)}\n"
                    f"\\set symbols {max(2, args.broker_clients)}\n" + (source/"seed.sql").read_text())
                dataset={"generator":"synthetic-broker-v1",
                         "customers":int(sql("SELECT count(*) FROM benchmark_broker.customer")),
                         "symbols":int(sql("SELECT count(*) FROM benchmark_broker.security"))}
                command=[sys.executable,str(source/"load.py"),"rapidoris",url,"--clients",str(args.broker_clients)]
            schema="oltp" if family=="warehouse" else "benchmark_broker"
            sql(f"""
                GRANT USAGE ON SCHEMA {schema}, workflow_bench TO hugo_runtime;
                GRANT SELECT,INSERT,UPDATE,DELETE ON ALL TABLES IN SCHEMA {schema}, workflow_bench TO hugo_runtime;
                GRANT USAGE,SELECT ON ALL SEQUENCES IN SCHEMA {schema}, workflow_bench TO hugo_runtime;
                GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA {schema}, workflow_bench TO hugo_runtime;
            """)
            models=sorted((BINARY/"fixtures"/family).glob("*.rapidoris.bpmn"))
            if len(models)!=(5 if family=="warehouse" else 4):
                raise RuntimeError("Incomplete benchmark fixtures in the release archive.")
            for model in models:
                publish(url,secret,model.name.removesuffix(".rapidoris.bpmn"),model.read_text())
        if args.acid:
            subprocess.run([sys.executable,str(BENCH/"portable"/"warehouse"/"acid.py"),"rapidoris",url,
                            "--isolated-test-db","--postgres-container",db,"--output",str(args.output/"acid.json")],
                           env=env,check=True)
            return None
        name = timed_name(BENCHMARK_NAMES.get(case, case), args.warmup, args.measure)
        print(f"{name}: {args.warmup}s warmup, {args.measure}s measurement",flush=True)
        with ExitStack() as stack:
            sampler=DockerSampler(stack,{"engine":service,"postgres":db},args.cpu_cycles)
            row=sampler.run(Window.schedule(args.warmup,args.measure,args.lead),command,env,BENCHMARK_UNITS[case])
        return row | {"benchmark": case, "benchmarkName": name, "warmupSeconds": args.warmup,
                      "measurementSeconds": args.measure, "postgres": postgres, "dataset": dataset}
    finally:
        subprocess.run([DOCKER,"rm","-fv",service,db],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        subprocess.run([DOCKER,"network","rm",prefix],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case",type=benchmark_id,choices=PACKAGED_CASES,nargs="+",
                        metavar="{" + ",".join(BENCHMARK_NAMES.get(case, case) for case in PACKAGED_CASES) + "}")
    parser.add_argument("--acid",action="store_true",help="Run the Warehouse ACID profile on a fresh database")
    add_timing_options(parser)
    parser.add_argument("--clients",type=int,default=32)
    parser.add_argument("--broker-clients",type=int)
    parser.add_argument("--pool-size",type=int,default=32)
    parser.add_argument("--warehouses",type=int,default=2)
    parser.add_argument("--lead",type=int,default=8)
    parser.add_argument("--cpu-cycles", action=argparse.BooleanOptionalAction, default=True)
    parser.add_argument("--output",type=Path,default=ROOT/"out")
    args=parser.parse_args()
    configure_timing(parser, args)
    if args.acid and args.case not in (None,["BPMN-Warehouse"]):
        parser.error("--acid is only supported for BPMN-Warehouse.")
    cases=args.case or (["BPMN-Warehouse"] if args.acid else PACKAGED_CASES)
    args.output=args.output.resolve()
    if args.broker_clients is None:
        args.broker_clients=args.clients
    if min(args.measure,args.clients,args.broker_clients,args.pool_size,args.warehouses,args.lead)<=0 or args.warmup<0:
        parser.error("Invalid benchmark limits.")
    if not (BINARY/"api/rapidoris").is_file():
        parser.error("Extract the release archive into .rapidoris/ first.")
    os.chdir(ROOT)
    args.output.mkdir(parents=True,exist_ok=True)
    for kind,image in IMAGES.items():
        subprocess.run([DOCKER,"build","-t",image,"-f",f"docker/{kind}.Dockerfile","."],check=True)
    for case in cases:
        result=run_case(case,args)
        if args.acid:
            continue
        write_report(result, args.output / f"{result['benchmarkName']}.json")
        if result["exit_code"]!=0:
            raise SystemExit(result["exit_code"])
        print_result_summary(result)


if __name__=="__main__":
    main()
