"""Exercise BPMN-Warehouse ACID properties in an isolated, seeded test database."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from contextlib import contextmanager, suppress
from datetime import datetime, timezone
from decimal import Decimal
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import uuid

import psycopg
from psycopg import sql
from psycopg.conninfo import conninfo_to_dict, make_conninfo

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from worker import call, cib_context, cib_output, execute_job, postgres_executor


PREFIX = "BPMN-WAREHOUSE-"
PAYMENT_AMOUNT = Decimal("25.35")


def verify(condition, message):
    if not condition:
        raise AssertionError(message)


def wait_for(probe, seconds=20):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        result = probe()
        if result:
            return result
        time.sleep(.05)
    raise TimeoutError("Expected synchronization point was not reached.")


def payment(customer=1):
    return {"warehouseId": 1, "districtId": 1, "customerId": customer,
            "amount": float(PAYMENT_AMOUNT), "benchmarkRequestId": f"acid-{uuid.uuid4().hex}"}


def order(customer=1, invalid=False):
    return {"warehouseId": 1, "districtId": 1, "customerId": customer, "benchmarkRequestId": f"acid-{uuid.uuid4().hex}",
            "lines": [{"itemId": 100001 if item == 5 and invalid else item, "supplyWarehouseId": 1, "quantity": 2}
                      for item in range(1, 6)]}


class Rapidoris:
    def __init__(self, url, token):
        self.url, self.token = url, token

    def execute(self, kind, data):
        response = call(self.url, f"api/processes/{PREFIX}{kind}/execute", {"variables": data}, token=self.token)
        verify(response["status"] == "completed", "RevoDB returned an incomplete instance.")
        return response["instanceId"], response["variables"]

    def finished(self, instance):
        response = call(self.url, f"api/instances/{instance}", method="GET", token=self.token)
        return response["status"] == "completed" and bool(response["events"])


class CibSeven:
    def __init__(self, url, token, dsn, connector):
        self.url, self.token, self.dsn, self.connector = url, token, dsn, connector

    def request(self, path, body=None, method="POST"):
        return call(self.url, f"engine-rest/{path}", body, method=method, token=self.token)

    def begin(self, kind, data):
        process = self.request(f"process-definition/key/{PREFIX}{kind}/start", {"variables": cib_output(data)})["id"]
        tasks = self.request(f"external-task?processInstanceId={urllib.parse.quote(process, safe='')}", method="GET")
        verify(len(tasks) == 1, f"Expected one external task for {kind}, found {len(tasks)}.")
        return process, tasks[0]

    def attempt(self, process, task, worker, lock_ms=60_000):
        task_id = task["id"]
        self.request(f"external-task/{task_id}/lock", {"workerId": worker, "lockDuration": lock_ms})
        variables = self.request(f"process-instance/{process}/variables?deserializeValues=false", method="GET")
        binding = self.connector["topics"][task["topicName"]]
        operation = self.connector["operations"][binding["operation"]]
        with psycopg.connect(self.dsn, autocommit=True) as connection:
            return execute_job(operation, cib_context(variables), task_id, binding, postgres_executor(connection))

    def complete(self, task, worker, result):
        self.request(f"external-task/{task['id']}/complete", {"workerId": worker, "variables": cib_output(result)})

    def finished(self, instance):
        history = self.request(f"history/process-instance/{instance}", method="GET")
        return history.get("endTime") is not None and history.get("state") == "COMPLETED"

    def execute(self, kind, data):
        process, task = self.begin(kind, data)
        worker = f"acid-{uuid.uuid4().hex}"
        try:
            result = self.attempt(process, task, worker)
            self.complete(task, worker, result)
            verify(self.finished(process), "CIB seven did not finish the process.")
            return process, result
        except (psycopg.Error, OSError):
            with suppress(OSError):
                self.request(f"process-instance/{process}", method="DELETE")
            raise


class Warehouse:
    def __init__(self, args, engine):
        self.args, self.engine = args, engine
        self.key = uuid.uuid4().int % 1_000_000_000 + 1

    @contextmanager
    def connected(self):
        with psycopg.connect(self.args.dsn, autocommit=True) as db:
            yield db

    def rows(self, statement, parameters=()):
        with self.connected() as db:
            return db.execute(statement, parameters).fetchall()

    def scalar(self, statement, parameters=()):
        return self.rows(statement, parameters)[0][0]

    def next_order_id(self):
        return self.scalar("SELECT next_order_id FROM oltp.district WHERE (warehouse_id,id)=(1,1)")

    def payment_state(self, customer):
        return self.rows("""
            SELECT w.ytd,d.ytd,c.balance,c.ytd_payment,c.payment_count,c.data,
                   (SELECT count(*) FROM oltp.payment_history p
                    WHERE (p.customer_warehouse_id,p.customer_district_id,p.customer_id)=(1,1,c.id))
            FROM oltp.warehouse w JOIN oltp.district d ON (d.warehouse_id,d.id)=(w.id,1)
            JOIN oltp.customer c ON (c.warehouse_id,c.district_id,c.id)=(w.id,d.id,%s)
            WHERE w.id=1
            """, (customer,))[0]

    def verify_paid(self, before, after, result, customer):
        expected = (before[0]+PAYMENT_AMOUNT,before[1]+PAYMENT_AMOUNT,
                    before[2]-PAYMENT_AMOUNT,before[3]+PAYMENT_AMOUNT,before[4]+1)
        verify(after[:5] == expected and after[6] == before[6]+1, f"Payment delta mismatch: {before} -> {after}.")
        persisted = self.rows("""SELECT warehouse_id,district_id,customer_warehouse_id,customer_district_id,
                                        customer_id,amount
                                 FROM oltp.payment_history WHERE id=%s""",(result["paymentId"],))
        verify(persisted == [(1,1,1,1,customer,PAYMENT_AMOUNT)], "Payment history has an incorrect row.")

    @contextmanager
    def trigger(self, table, event, body, name="acid_probe"):
        verify(event in ("INSERT","UPDATE"), "Unsupported trigger operation.")
        function = sql.Identifier("oltp", f"{name}_{self.key}")
        trigger = sql.Identifier(name)
        table = sql.Identifier(*table.split("."))
        with self.connected() as db:
            db.execute(sql.SQL("CREATE FUNCTION {}() RETURNS trigger LANGUAGE plpgsql AS {}")
                       .format(function, sql.Literal("BEGIN " + body + " RETURN NEW; END;")))
            try:
                db.execute(sql.SQL("CREATE TRIGGER {} AFTER {} ON {} FOR EACH ROW EXECUTE FUNCTION {}()")
                           .format(trigger, sql.SQL(event), table, function))
                try:
                    yield
                finally:
                    with self.connected() as cleanup:
                        cleanup.execute(sql.SQL("DROP TRIGGER IF EXISTS {} ON {}").format(trigger,table))
            finally:
                with self.connected() as cleanup:
                    cleanup.execute(sql.SQL("DROP FUNCTION IF EXISTS {}()").format(function))

    @contextmanager
    def latch(self, table, event, condition, *, rollback=False):
        reject = "RAISE EXCEPTION 'ACID controlled rollback' USING ERRCODE='P2001';" if rollback else ""
        body = f"IF {condition} THEN PERFORM pg_advisory_xact_lock({self.key}); {reject} END IF;"
        with self.trigger(table,event,body):
            with self.connected() as guard, ThreadPoolExecutor(max_workers=2) as threads:
                guard.execute("SELECT pg_advisory_lock(%s::bigint)",(self.key,))
                try:
                    yield threads, lambda: guard.execute("SELECT pg_advisory_unlock(%s::bigint)",(self.key,))
                finally:
                    with suppress(psycopg.OperationalError):
                        guard.execute("SELECT pg_advisory_unlock(%s::bigint)",(self.key,))

    def waiting(self):
        return wait_for(lambda: self.scalar("""SELECT min(pid) FROM pg_locks WHERE locktype='advisory'
                          AND classid=0 AND objid=%s AND objsubid=1 AND NOT granted""",(self.key,)))

    def blocks_other(self, blocker):
        return wait_for(lambda: self.scalar("""SELECT EXISTS (SELECT FROM pg_stat_activity
                          WHERE datname=current_database() AND %s=ANY(pg_blocking_pids(pid)))""",(blocker,)))

    def receipt(self, request):
        return self.scalar("SELECT count(*) FROM workflow_bench.operation_receipt WHERE starts_with(request_id,%s)",(request+":",))

    @staticmethod
    def check_fault(operation, sqlstate, message):
        try:
            operation()
        except urllib.error.HTTPError as error:
            verify(error.code == 409 and json.load(error)["error"] == message, "Unexpected HTTP error.")
        except psycopg.Error as error:
            verify(error.sqlstate == sqlstate and error.diag.message_primary == message, "Unexpected database error.")
        else:
            raise AssertionError(f"The operation succeeded despite the injected fault: {message}.")

    def payment_atomicity(self):
        committed = payment()
        before = self.payment_state(1)
        _, result = self.engine.execute("PAYMENT",committed)
        after = self.payment_state(1)
        self.verify_paid(before,after,result,1)
        rejected = payment()
        with self.trigger("oltp.payment_history","INSERT",
                          "IF NEW.customer_id=1 THEN RAISE EXCEPTION 'ACID controlled Payment failure' USING ERRCODE='P0001'; END IF;"):
            self.check_fault(lambda: self.engine.execute("PAYMENT",rejected),"P0001","ACID controlled Payment failure")
        verify(self.payment_state(1)==after,"A failed Payment changed business rows.")
        verify(self.receipt(rejected["benchmarkRequestId"])==0,"A failed Payment leaked an operation receipt.")
        return {"expected":"one exact Payment plus full rollback on injected history failure",
                "observed":{"payment_id":result["paymentId"],"saldo_before":before[2],"saldo_after":after[2],"failed_receipt_count":0}}

    def new_order_atomicity(self):
        rejected=order(invalid=True)
        next_id=self.next_order_id()
        def fingerprint():
            return (
                self.next_order_id(),
                self.rows("""SELECT item_id,quantity,ytd,order_count,remote_count FROM oltp.stock
                              WHERE warehouse_id=1 AND item_id BETWEEN 1 AND 5 ORDER BY item_id"""),
                self.scalar("SELECT count(*) FROM oltp.customer_order WHERE (warehouse_id,district_id,id)=(1,1,%s)",(next_id,)),
                self.scalar("SELECT count(*) FROM oltp.new_order WHERE (warehouse_id,district_id,order_id)=(1,1,%s)",(next_id,)),
                self.scalar("SELECT count(*) FROM oltp.order_line WHERE (warehouse_id,district_id,order_id)=(1,1,%s)",(next_id,)),
            )
        before=fingerprint()
        instance,result=self.engine.execute("NEW-ORDER",rejected)
        verify(result["outcome"]=="invalid_item" and self.engine.finished(instance),"Expected a completed business rejection.")
        verify(fingerprint()==before,"The rejected New-Order left partially written business rows.")
        return {"expected":"invalid_item with unchanged order, lines, new-order queue, district and touched stock rows",
                "observed":{"outcome":result["outcome"],"next_order_id":next_id,"instance_id":instance,"stock_rows_compared":len(before[1])}}

    def rap_history_rollback(self):
        rejected=payment()
        before=self.payment_state(1)
        instances=self.scalar("SELECT count(*) FROM workflow.sync_instance")
        with self.trigger("workflow.sync_events","INSERT",
                          "RAISE EXCEPTION 'ACID controlled history failure' USING ERRCODE='P0001';"):
            self.check_fault(lambda: self.engine.execute("PAYMENT",rejected),"P0001","ACID controlled history failure")
        verify(self.payment_state(1)==before,"History failure did not roll back the business update.")
        verify(self.scalar("SELECT count(*) FROM workflow.sync_instance")==instances,"History failure left a process instance.")
        verify(self.receipt(rejected["benchmarkRequestId"])==0,"History failure left an operation receipt.")
        return {"expected":"business data, instance and receipt roll back together",
                "observed":{"business_rows_unchanged":True,"instance_count":instances,"failed_receipt_count":0}}

    def consistency(self):
        rows=self.rows("""
           WITH orders AS (SELECT warehouse_id,district_id,max(id) last_id,sum(line_count) lines
                           FROM oltp.customer_order GROUP BY 1,2),
                pending AS (SELECT warehouse_id,district_id,min(order_id) first_id,max(order_id) last_id,count(*) n
                            FROM oltp.new_order GROUP BY 1,2),
                items AS (SELECT warehouse_id,district_id,count(*) n FROM oltp.order_line GROUP BY 1,2)
           SELECT 'warehouse_ytd',count(*) FROM oltp.warehouse w
             WHERE w.ytd IS DISTINCT FROM (SELECT sum(d.ytd) FROM oltp.district d WHERE d.warehouse_id=w.id)
           UNION ALL
           SELECT 'next_order_id',count(*) FROM oltp.district d
             LEFT JOIN orders o ON (o.warehouse_id,o.district_id)=(d.warehouse_id,d.id)
             LEFT JOIN pending p ON (p.warehouse_id,p.district_id)=(d.warehouse_id,d.id)
             WHERE d.next_order_id-1 IS DISTINCT FROM o.last_id OR (p.n>0 AND p.last_id<>o.last_id)
           UNION ALL
           SELECT 'pending_order_gaps',count(*) FROM pending WHERE last_id-first_id+1<>n
           UNION ALL
           SELECT 'district_line_count',count(*) FROM orders o LEFT JOIN items i USING (warehouse_id,district_id)
             WHERE o.lines IS DISTINCT FROM i.n
           """)
        observed=dict(rows)
        verify(all(count==0 for count in observed.values()),f"Invariants violated: {observed}")
        return {"expected":{key:0 for key in observed},"observed":observed}

    def visibility(self, rollback):
        data=order()
        lookup={"warehouseId":1,"districtId":1,"customerId":data["customerId"]}
        old=self.engine.execute("ORDER-STATUS",lookup)[1]["orderId"]
        next_id=self.next_order_id()
        condition=f"(NEW.warehouse_id,NEW.district_id,NEW.order_id,NEW.position)=(1,1,{next_id},5)"
        with self.latch("oltp.order_line","INSERT",condition,rollback=rollback) as (pool,release):
            requested=pool.submit(self.engine.execute,"NEW-ORDER",data)
            try:
                self.waiting()
                visible=self.engine.execute("ORDER-STATUS",lookup)[1]["orderId"]
                verify(visible==old,"Order-Status read an order that had not committed.")
            finally:
                release()
            result=requested.result(timeout=15)[1]
        after=self.engine.execute("ORDER-STATUS",lookup)[1]["orderId"]
        expected=old if rollback else next_id
        verify(after==expected and result["outcome"]==("invalid_item" if rollback else "ok"),"Incorrect visibility after completion.")
        return {"expected":{"while_uncommitted":old,"after":expected},
                "observed":{"while_uncommitted":visible,"after":after,"outcome":result["outcome"]}}

    def competing_orders(self, rollback=False):
        first_id=self.next_order_id()
        condition=(f"(NEW.warehouse_id,NEW.district_id,NEW.order_id,NEW.position)=(1,1,{first_id},5)"
                   " AND EXISTS (SELECT FROM oltp.customer_order o WHERE "
                   "(o.warehouse_id,o.district_id,o.id,o.customer_id)=(NEW.warehouse_id,NEW.district_id,NEW.order_id,1))")
        with self.latch("oltp.order_line","INSERT",condition,rollback=rollback) as (pool,release):
            first=pool.submit(self.engine.execute,"NEW-ORDER",order(1))
            try:
                blocker=self.waiting()
                second=pool.submit(self.engine.execute,"NEW-ORDER",order(2))
                self.blocks_other(blocker)
            finally:
                release()
            first_result, second_result = (job.result(timeout=15)[1] for job in (first, second))
            verify(first_result["outcome"]==("invalid_item" if rollback else "ok") and second_result["outcome"]=="ok",
                   "Unexpected outcome from competing New-Order operations.")
            orders=[second_result["orderId"]] if rollback else [first_result["orderId"],second_result["orderId"]]
        expected_orders=[first_id] if rollback else [first_id,first_id+1]
        observed={"orders":orders,"next":self.next_order_id(),"observed_lock_wait":True}
        expected={"orders":expected_orders,"next":first_id+len(expected_orders),"observed_lock_wait":True}
        verify(observed==expected,"Concurrent New-Order operations did not serialize order IDs.")
        return {"expected":expected,"observed":observed}

    def payment_delivery(self, rollback=False):
        customer,total=self.rows("""
            WITH pending AS (SELECT min(order_id) id FROM oltp.new_order WHERE (warehouse_id,district_id)=(1,1))
            SELECT o.customer_id,sum(l.amount) FROM pending p
            JOIN oltp.customer_order o ON (o.warehouse_id,o.district_id,o.id)=(1,1,p.id)
            JOIN oltp.order_line l ON (l.warehouse_id,l.district_id,l.order_id)=(1,1,p.id) GROUP BY o.customer_id
            """)[0]
        before=self.payment_state(customer)[2]
        condition=f"(NEW.warehouse_id,NEW.district_id,NEW.id)=(1,1,{customer}) AND NEW.delivery_count<>OLD.delivery_count"
        with self.latch("oltp.customer","UPDATE",condition,rollback=rollback) as (pool,release):
            delivery=pool.submit(self.engine.execute,"DELIVERY",{"warehouseId":1,"carrierId":2})
            try:
                blocker=self.waiting()
                pay=pool.submit(self.engine.execute,"PAYMENT",payment(customer))
                self.blocks_other(blocker)
            finally:
                release()
            if rollback:
                self.check_fault(lambda: delivery.result(timeout=15),"P2001","ACID controlled rollback")
            else:
                verify(delivery.result(timeout=15)[1]["outcome"]=="ok","Delivery failed.")
            verify(pay.result(timeout=15)[1]["outcome"]=="ok","Concurrent Payment failed.")
        observed=self.payment_state(customer)[2]
        expected=before+(0 if rollback else total)-PAYMENT_AMOUNT
        verify(observed==expected,"Concurrent Payment and Delivery lost a customer balance update.")
        return {"expected":{"balance":expected},"observed":{"balance":observed,"observed_lock_wait":True}}

    def redelivery(self):
        data=payment()
        before=self.payment_state(1)
        instance,task=self.engine.begin("PAYMENT",data)
        first=self.engine.attempt(instance,task,"acid-first",lock_ms=500)
        saved=self.payment_state(1)
        self.verify_paid(before,saved,first,1)
        verify(not self.engine.finished(instance),"Process completed before the worker acknowledged it.")

        def attempt_again():
            try:
                return self.engine.attempt(instance,task,"acid-replacement")
            except urllib.error.HTTPError as error:
                if error.code in (400,409):
                    return None
                raise

        replay=wait_for(attempt_again,seconds=5)
        verify(replay["paymentId"]==first["paymentId"],"The replacement worker did not retrieve the committed result.")
        self.engine.complete(task,"acid-replacement",replay)
        verify(self.engine.finished(instance) and self.payment_state(1)==saved,"Redelivery did not finish exactly once.")
        verify(self.receipt(data["benchmarkRequestId"])==1,"Unexpected receipt count after redelivery.")
        return {"expected":"one committed Payment and one completed process after the task was redelivered",
                "observed":{"payment_id":first["paymentId"],"completed_instance":instance,"receipts":1,"balance":saved[2]}}

    def verify_crash_target(self):
        name=self.args.postgres_container
        verify(name and not name.startswith("-"),"Invalid Docker container identifier.")
        cli=os.environ.get("DOCKER_BIN","docker")
        user=self.scalar("SELECT current_user")
        database=self.scalar("SELECT current_database()")
        fingerprint="SELECT system_identifier || '|' || extract(epoch FROM pg_postmaster_start_time()) FROM pg_control_system()"
        identity=self.scalar(fingerprint)
        remote=subprocess.check_output([cli,"exec",name,"psql","-XAt","-U",user,"-d",database,
                                       "-c",fingerprint],
                                       text=True,timeout=12).strip()
        verify(identity==remote,
               "Docker container and SQL session refer to different clusters.")
        directory=self.scalar("SHOW data_directory")
        mounts=json.loads(subprocess.check_output([cli,"inspect","--format","{{json .Mounts}}",name],text=True,timeout=12))
        verify(any(directory==m["Destination"] or directory.startswith(m["Destination"].rstrip("/")+"/")
                   for m in mounts if m["Type"] in ("volume","bind")), "PostgreSQL data is not on a persistent Docker mount.")
        return cli,name

    @staticmethod
    def published_port(cli, name):
        result=subprocess.run([cli,"port",name,"5432/tcp"],text=True,capture_output=True,timeout=10)
        ports={address.rsplit(":",1)[-1] for address in result.stdout.splitlines() if address}
        return ports.pop() if len(ports)==1 else None

    def follow_postgres_port(self, cli, name, previous):
        config=conninfo_to_dict(self.args.dsn)
        if previous is None or config.get("host") not in ("localhost","127.0.0.1","::1") or config.get("port","5432")!=previous:
            return
        port=wait_for(lambda: self.published_port(cli,name),seconds=15)
        if port!=previous:
            self.args.dsn=make_conninfo(self.args.dsn,port=port)
            if isinstance(self.engine,CibSeven):
                self.engine.dsn=self.args.dsn

    def durability(self):
        cli,name=self.verify_crash_target()
        previous_port=self.published_port(cli,name)
        settings={key:self.scalar(f"SHOW {key}") for key in ("fsync","synchronous_commit","full_page_writes")}
        verify(settings["fsync"]=="on" and settings["full_page_writes"]=="on" and
               settings["synchronous_commit"] in ("on","local","remote_apply","remote_write"),f"Unsafe durability settings: {settings}")
        before_start=self.scalar("SELECT pg_postmaster_start_time()")
        completed,paid=self.engine.execute("PAYMENT",payment(11))
        after=self.payment_state(11)
        ledger={"instance_id":completed,"payment_id":paid["paymentId"],"state":list(after)}
        undone=payment(12)
        pending_state=self.payment_state(12)
        with tempfile.TemporaryFile(mode="w+") as acknowledgments:
            json.dump(ledger,acknowledgments,default=str)
            acknowledgments.flush()
            os.fsync(acknowledgments.fileno())
            with self.latch("oltp.payment_history","INSERT","NEW.customer_id=12") as (pool,_):
                in_flight=pool.submit(self.engine.execute,"PAYMENT",undone)
                self.waiting()
                try:
                    subprocess.run([cli,"kill","--signal","KILL",name],check=True,capture_output=True,timeout=20)
                finally:
                    subprocess.run([cli,"start",name],check=True,capture_output=True,timeout=30)
                self.follow_postgres_port(cli,name,previous_port)
                try:
                    in_flight.result(timeout=40)
                except (OSError,psycopg.Error):
                    pass
                else:
                    raise AssertionError("In-flight Payment was acknowledged across the kill.")
                def postgres_recovered():
                    try:
                        return self.scalar("SELECT pg_postmaster_start_time()")>before_start
                    except psycopg.OperationalError:
                        return False
                wait_for(postgres_recovered,seconds=45)
            acknowledgments.seek(0)
            stored=json.load(acknowledgments)
        verify(self.rows("SELECT customer_id,amount FROM oltp.payment_history WHERE id=%s",(stored["payment_id"],))
               ==[(11,PAYMENT_AMOUNT)],"An acknowledged Payment disappeared after restart.")
        verify(self.payment_state(11)==after and self.payment_state(12)==pending_state,
               "Recovery lost a committed change or retained an uncommitted change.")
        verify(self.receipt(undone["benchmarkRequestId"])==0,"Uncommitted receipt survived recovery.")
        def recovered_history():
            try:
                return self.engine.finished(stored["instance_id"])
            except OSError:
                return False
        wait_for(recovered_history,seconds=30)
        return {"expected":"confirmed payment and process survive, in-flight transaction rolls back",
                "observed":{"acknowledgment":stored,"in_flight_rolled_back":True,"postgres_restarted":True,"settings":settings}}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("engine",choices=("rapidoris","cibseven"))
    parser.add_argument("url")
    parser.add_argument("--connector",type=Path,help="Compiled CIB seven connector.json")
    parser.add_argument("--postgres-container",help="Disposable PostgreSQL Docker container for crash recovery")
    parser.add_argument("--isolated-test-db",action="store_true",help="Confirm that the database and engine are isolated test services")
    parser.add_argument("--consistency-only",action="store_true",help="Run only the read-only consistency checks")
    parser.add_argument("--output",type=Path,default=Path("acid.json"))
    args=parser.parse_args()
    args.dsn=os.environ.get("BENCHMARK_DATABASE_URL")
    token=os.environ.get("BENCHMARK_ENGINE_TOKEN")
    if not args.dsn:
        parser.error("Set BENCHMARK_DATABASE_URL.")
    if not args.consistency_only and not args.isolated_test_db:
        parser.error("Use --isolated-test-db for tests that change data or stop PostgreSQL.")
    if not args.consistency_only and args.engine=="cibseven" and not args.connector:
        parser.error("Use --connector for CIB seven.")
    if not args.consistency_only and args.engine=="rapidoris" and not token:
        parser.error("Set BENCHMARK_ENGINE_TOKEN.")
    engine=Rapidoris(args.url,token) if args.engine=="rapidoris" else CibSeven(
        args.url,token,args.dsn,json.loads(args.connector.read_text()) if args.connector else {})
    suite=Warehouse(args,engine)
    report={"engine":args.engine,"benchmark":"BPMN-Warehouse","generated_at":datetime.now(timezone.utc).isoformat(),
            "tests":[]}

    def check(name, category, callback=None, reason=None):
        row={"id":name,"category":category,"status":"not_run"}
        if callback:
            began=time.monotonic()
            try:
                row.update(callback(),status="passed")
            except Exception as error:
                row.update(status="failed",error=f"{type(error).__name__}: {error}")
            row["duration_ms"]=round((time.monotonic()-began)*1000)
        else:
            row["reason"]=reason
        report["tests"].append(row)
        args.output.parent.mkdir(parents=True,exist_ok=True)
        temporary=args.output.with_suffix(".tmp")
        temporary.write_text(json.dumps(report,indent=2,default=str)+"\n")
        temporary.replace(args.output)
        print(f"{name}: {row['status']}",flush=True)
        return row["status"]=="passed"

    baseline=check("warehouse_consistency_initial","consistency",suite.consistency)
    if not args.consistency_only:
        cases=[
            ("payment_commit_and_rollback","atomicity",suite.payment_atomicity),
            ("new_order_business_rollback","atomicity",suite.new_order_atomicity),
            ("history_failure_rollback","atomicity",suite.rap_history_rollback) if isinstance(engine,Rapidoris)
            else ("external_task_redelivery","workflow_recovery",suite.redelivery),
            ("order_status_commit_visibility","isolation",lambda: suite.visibility(False)),
            ("order_status_rollback_visibility","isolation",lambda: suite.visibility(True)),
            ("concurrent_new_orders_commit","isolation",suite.competing_orders),
            ("concurrent_new_orders_rollback","isolation",lambda: suite.competing_orders(True)),
            ("concurrent_payment_delivery_commit","isolation",suite.payment_delivery),
            ("concurrent_payment_delivery_rollback","isolation",lambda: suite.payment_delivery(True)),
            ("warehouse_consistency_after_cases","consistency",suite.consistency),
        ]
        for name, category, callback in cases:
            check(name,category,callback if baseline else None,reason="Initial consistency check failed.")
        crash_ready=baseline and args.postgres_container
        recovered=check("postgres_crash_recovery","durability",suite.durability if crash_ready else None,
                        reason="Initial consistency failed or no disposable PostgreSQL container was selected.")
        check("warehouse_consistency_after_recovery","consistency",suite.consistency if recovered else None,
              reason="Recovery was not verified.")
    if not args.consistency_only:
        check("repeatable_price_and_phantom_reads","isolation",reason="Extended isolation cases are outside this initial profile.")
        check("physical_media_and_power_failures","durability",reason="This profile exercises database process crash recovery.")
    raise SystemExit(any(row["status"]=="failed" for row in report["tests"]))


if __name__=="__main__":
    main()
