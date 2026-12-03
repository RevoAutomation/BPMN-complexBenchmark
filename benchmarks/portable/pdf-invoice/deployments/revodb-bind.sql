BEGIN;
GRANT USAGE ON SCHEMA invoice_bench, workflow_bench TO rapidoris_execute_owner;
GRANT SELECT ON ALL TABLES IN SCHEMA invoice_bench TO rapidoris_execute_owner;
GRANT INSERT ON invoice_bench.invoice, invoice_bench.invoice_line, invoice_bench.invoice_tax_breakdown,
    invoice_bench.invoice_event, invoice_bench.journal_entry, invoice_bench.journal_line TO rapidoris_execute_owner;
GRANT UPDATE (status) ON invoice_bench.invoice TO rapidoris_execute_owner;
GRANT SELECT, INSERT, UPDATE ON workflow_bench.operation_receipt TO rapidoris_execute_owner;
GRANT USAGE ON ALL SEQUENCES IN SCHEMA invoice_bench TO rapidoris_execute_owner;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA workflow_bench TO rapidoris_execute_owner;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op0(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op0(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:InspectCii')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op0(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op0(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op0', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op0(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op1(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op1(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case01')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op1(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op1(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op1', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op1(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op2(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op2(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case02')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op2(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op2(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op2', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op2(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op3(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op3(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case03')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op3(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op3(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op3', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op3(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op4(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op4(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case04')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op4(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op4(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op4', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op4(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op5(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op5(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case05')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op5(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op5(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op5', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op5(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op6(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op6(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case06')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op6(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op6(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op6', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op6(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op7(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op7(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case07')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op7(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op7(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op7', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op7(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op8(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op8(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case08')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op8(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op8(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op8', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op8(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op9(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op9(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case09')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op9(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op9(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op9', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op9(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op10(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op10(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case10')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op10(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op10(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op10', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op10(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op11(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op11(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case11')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op11(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op11(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op11', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op11(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op12(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op12(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case12')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op12(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op12(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op12', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op12(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op13(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op13(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case13')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op13(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op13(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op13', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op13(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op14(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op14(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:Case14')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op14(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op14(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op14', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op14(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op15(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op15(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:RejectTax')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op15(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op15(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op15', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op15(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op16(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op16(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:MarkReview')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op16(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op16(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op16', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op16(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op17(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op17(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:ImportCii')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op17(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op17(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op17', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op17(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op18(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op18(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:CheckTaxGroups')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op18(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op18(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op18', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op18(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;


CREATE OR REPLACE FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op19(data jsonb)
RETURNS jsonb LANGUAGE sql SET search_path=pg_catalog,pg_temp AS $action$
    SELECT workflow_bench.p_b6726da805263170d7835548_op19(data-'benchmarkRequestId',
           (data->>'benchmarkRequestId') || ':BPMN-PDF-INVOICE:BookInvoice')
$action$;
REVOKE ALL ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op19(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION workflow_bench.invoice_p_b6726da805263170d7835548_op19(jsonb) TO rapidoris_execute_owner;
INSERT INTO workflow.sync_sql_action(action_key, revision, function_ref)
VALUES ('pdf_invoice.p_b6726da805263170d7835548_op19', 1, 'workflow_bench.invoice_p_b6726da805263170d7835548_op19(jsonb)'::regprocedure)
ON CONFLICT (action_key, revision) DO NOTHING;

SELECT rapidoris.publish_source('BPMN-PDF-INVOICE','BPMN-PDF-INVOICE','<?xml version=''1.0'' encoding=''utf-8''?>
<bpmn:definitions xmlns:bpmn="http://www.omg.org/spec/BPMN/20100524/MODEL" xmlns:bpmndi="http://www.omg.org/spec/BPMN/20100524/DI" xmlns:dc="http://www.omg.org/spec/DD/20100524/DC" xmlns:di="http://www.omg.org/spec/DD/20100524/DI" id="BPMN-PDF-INVOICE-definitions" targetNamespace="urn:benchmark:pdf-invoice">
  <bpmn:process id="BPMN-PDF-INVOICE" name="E-Rechnung prüfen und buchen" isExecutable="true">
    <bpmn:documentation>Die nummerierten Pfade können sich überlappen. Sie dokumentieren fachliche und technische Prüffälle. Die Bedingungen stehen als FEEL an den Sequenzflüssen. AE und K gehen im Pilot zur fachlichen Klärung.</bpmn:documentation>
    <bpmn:startEvent id="Start" name="CII-XML bereit" />
    <bpmn:serviceTask id="InspectCii" name="XML und Rechnungsmerkmale lesen">
      <bpmn:documentation>Liest überprüfbare Fakten aus CII. Die Pfadentscheidungen folgen in FEEL.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Begin" sourceRef="Start" targetRef="InspectCii" />
    <bpmn:sequenceFlow id="InspectDone" sourceRef="InspectCii" targetRef="Check01" />
    <bpmn:exclusiveGateway id="Check01" name="Fall 01 zutreffend?" default="Skip01" gatewayDirection="Diverging">
      <bpmn:documentation>Eine einzelne Steuergruppe mit 19 %. Positionssummen und Steuerbetrag werden beim Import abgeglichen.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case01" name="01  Regelrechnung · 19 %">
      <bpmn:documentation>Eine einzelne Steuergruppe mit 19 %. Positionssummen und Steuerbetrag werden beim Import abgeglichen.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply01" sourceRef="Check01" targetRef="Case01" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasRate19 = true and taxGroupCount = 1</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip01" sourceRef="Check01" targetRef="Check02" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded01" sourceRef="Case01" targetRef="Check02" />
    <bpmn:exclusiveGateway id="Check02" name="Fall 02 zutreffend?" default="Skip02" gatewayDirection="Diverging">
      <bpmn:documentation>Beide Steuergruppen bleiben für Prüfung und Vorsteuerkontierung getrennt.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case02" name="02  Gemischte Steuersätze · 19 % und 7 %">
      <bpmn:documentation>Beide Steuergruppen bleiben für Prüfung und Vorsteuerkontierung getrennt.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply02" sourceRef="Check02" targetRef="Case02" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasRate19 = true and hasRate7 = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip02" sourceRef="Check02" targetRef="Check03" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded02" sourceRef="Case02" targetRef="Check03" />
    <bpmn:exclusiveGateway id="Check03" name="Fall 03 zutreffend?" default="Skip03" gatewayDirection="Diverging">
      <bpmn:documentation>Der Hinweis im Befreiungstext löst diesen Prüfpfad aus. Eine Steuernummer kann die Lieferantenzuordnung ermöglichen.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case03" name="03  Kleinunternehmer · § 19 UStG">
      <bpmn:documentation>Der Hinweis im Befreiungstext löst diesen Prüfpfad aus. Eine Steuernummer kann die Lieferantenzuordnung ermöglichen.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply03" sourceRef="Check03" targetRef="Case03" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasExempt = true and smallBusinessMarker = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip03" sourceRef="Check03" targetRef="Check04" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded03" sourceRef="Case03" targetRef="Check04" />
    <bpmn:exclusiveGateway id="Check04" name="Fall 04 zutreffend?" default="Skip04" gatewayDirection="Diverging">
      <bpmn:documentation>Sonstige E-Gruppen einschließlich des §-4-Musters brauchen einen Befreiungstext oder -code. Der Pfad bestätigt keine rechtliche Befreiung.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case04" name="04  Steuerfreie Leistung · § 4 UStG">
      <bpmn:documentation>Sonstige E-Gruppen einschließlich des §-4-Musters brauchen einen Befreiungstext oder -code. Der Pfad bestätigt keine rechtliche Befreiung.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply04" sourceRef="Check04" targetRef="Case04" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasExempt = true and smallBusinessMarker = false</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip04" sourceRef="Check04" targetRef="Check05" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded04" sourceRef="Case04" targetRef="Check05" />
    <bpmn:exclusiveGateway id="Check05" name="Fall 05 zutreffend?" default="Skip05" gatewayDirection="Diverging">
      <bpmn:documentation>Der AE-Code eines deutschen Verkäufers löst den Prüfpfad aus. Die Umsatzsteuer des Käufers ist im Pilot gesondert zu klären.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case05" name="05  Bauleistung · Reverse Charge im Inland">
      <bpmn:documentation>Der AE-Code eines deutschen Verkäufers löst den Prüfpfad aus. Die Umsatzsteuer des Käufers ist im Pilot gesondert zu klären.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply05" sourceRef="Check05" targetRef="Case05" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasReverseCharge = true and sellerCountry = "DE"</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip05" sourceRef="Check05" targetRef="Check06" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded05" sourceRef="Case05" targetRef="Check06" />
    <bpmn:exclusiveGateway id="Check06" name="Fall 06 zutreffend?" default="Skip06" gatewayDirection="Diverging">
      <bpmn:documentation>Die Kombination aus K und österreichischem Käufer wird sichtbar. Die Erwerbsbesteuerung folgt der späteren fachlichen Klärung.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case06" name="06  Innergemeinschaftliche Lieferung nach Österreich">
      <bpmn:documentation>Die Kombination aus K und österreichischem Käufer wird sichtbar. Die Erwerbsbesteuerung folgt der späteren fachlichen Klärung.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply06" sourceRef="Check06" targetRef="Case06" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasIntraCommunity = true and buyerCountry = "AT"</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip06" sourceRef="Check06" targetRef="Check07" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded06" sourceRef="Case06" targetRef="Check07" />
    <bpmn:exclusiveGateway id="Check07" name="Fall 07 zutreffend?" default="Skip07" gatewayDirection="Diverging">
      <bpmn:documentation>Der strukturierte Skontohinweis im CII wird erkannt. Der Zahlbetrag bei einem späteren Zahlungsvorgang ist außerhalb dieses Modells.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case07" name="07  Rechnung mit Skonto">
      <bpmn:documentation>Der strukturierte Skontohinweis im CII wird erkannt. Der Zahlbetrag bei einem späteren Zahlungsvorgang ist außerhalb dieses Modells.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply07" sourceRef="Check07" targetRef="Case07" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasDiscountMarker = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip07" sourceRef="Check07" targetRef="Check08" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded07" sourceRef="Case07" targetRef="Check08" />
    <bpmn:exclusiveGateway id="Check08" name="Fall 08 zutreffend?" default="Skip08" gatewayDirection="Diverging">
      <bpmn:documentation>Die Käuferreferenz passt zum Leitweg-ID-Muster. Dieser Pilot prüft die Form und nimmt keine amtliche Prüfziffern- oder Empfängerprüfung vor.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case08" name="08  Behördenrechnung · Leitweg-ID">
      <bpmn:documentation>Die Käuferreferenz passt zum Leitweg-ID-Muster. Dieser Pilot prüft die Form und nimmt keine amtliche Prüfziffern- oder Empfängerprüfung vor.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply08" sourceRef="Check08" targetRef="Case08" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">routingReferenceMatches = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip08" sourceRef="Check08" targetRef="Check09" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded08" sourceRef="Case08" targetRef="Check09" />
    <bpmn:exclusiveGateway id="Check09" name="Fall 09 zutreffend?" default="Skip09" gatewayDirection="Diverging">
      <bpmn:documentation>Eine Z-Gruppe wird unabhängig von vorhandenen S-Gruppen geprüft. Z erzeugt keine Vorsteuerzeile.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case09" name="09  Photovoltaik · Nullsatz">
      <bpmn:documentation>Eine Z-Gruppe wird unabhängig von vorhandenen S-Gruppen geprüft. Z erzeugt keine Vorsteuerzeile.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply09" sourceRef="Check09" targetRef="Case09" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasZero = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip09" sourceRef="Check09" targetRef="Check10" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded09" sourceRef="Case09" targetRef="Check10" />
    <bpmn:exclusiveGateway id="Check10" name="Fall 10 zutreffend?" default="Skip10" gatewayDirection="Diverging">
      <bpmn:documentation>Nach der UTF-8- und XML-Analyse markiert der Pfad umfangreiche Rechnungen. XML-Sonderzeichen bleiben als Text erhalten.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case10" name="10  34 Positionen und Sonderzeichen">
      <bpmn:documentation>Nach der UTF-8- und XML-Analyse markiert der Pfad umfangreiche Rechnungen. XML-Sonderzeichen bleiben als Text erhalten.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply10" sourceRef="Check10" targetRef="Case10" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">lineCount &gt;= 34</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip10" sourceRef="Check10" targetRef="Check11" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded10" sourceRef="Case10" targetRef="Check11" />
    <bpmn:exclusiveGateway id="Check11" name="Fall 11 zutreffend?" default="Skip11" gatewayDirection="Diverging">
      <bpmn:documentation>Nach Entfernen von Leerzeichen entspricht die Kennung formal ATU mit acht Ziffern. Die ursprüngliche Eingabeschreibweise ist im fertigen XML nicht belegbar.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case11" name="11  Österreichische USt-IdNr. · Leerzeichen">
      <bpmn:documentation>Nach Entfernen von Leerzeichen entspricht die Kennung formal ATU mit acht Ziffern. Die ursprüngliche Eingabeschreibweise ist im fertigen XML nicht belegbar.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply11" sourceRef="Check11" targetRef="Case11" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">buyerCountry = "AT" and austrianVatMatches = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip11" sourceRef="Check11" targetRef="Check12" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded11" sourceRef="Case11" targetRef="Check12" />
    <bpmn:exclusiveGateway id="Check12" name="Fall 12 zutreffend?" default="Skip12" gatewayDirection="Diverging">
      <bpmn:documentation>Große Beträge oder Mengen werden aus XML-Dezimalwerten gelesen. Ein Dezimalpunkt hat im XML seine XML-Bedeutung; die ursprüngliche formatierte Eingabe ist nicht vorhanden.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case12" name="12  Tausenderdarstellung · Preis oder Menge">
      <bpmn:documentation>Große Beträge oder Mengen werden aus XML-Dezimalwerten gelesen. Ein Dezimalpunkt hat im XML seine XML-Bedeutung; die ursprüngliche formatierte Eingabe ist nicht vorhanden.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply12" sourceRef="Check12" targetRef="Case12" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasLargeNumber = true and decimalSyntaxValid = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip12" sourceRef="Check12" targetRef="Check13" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded12" sourceRef="Case12" targetRef="Check13" />
    <bpmn:exclusiveGateway id="Check13" name="Fall 13 zutreffend?" default="Skip13" gatewayDirection="Diverging">
      <bpmn:documentation>Die Kombination aus AE und österreichischem Verkäufer führt zur steuerlichen Klärung.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case13" name="13  Österreichischer Verkäufer · Reverse Charge">
      <bpmn:documentation>Die Kombination aus AE und österreichischem Verkäufer führt zur steuerlichen Klärung.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply13" sourceRef="Check13" targetRef="Case13" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasReverseCharge = true and sellerCountry = "AT"</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip13" sourceRef="Check13" targetRef="Check14" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded13" sourceRef="Case13" targetRef="Check14" />
    <bpmn:exclusiveGateway id="Check14" name="Fall 14 zutreffend?" default="Skip14" gatewayDirection="Diverging">
      <bpmn:documentation>Die lesbare XML-Fassung enthält Zeichen außerhalb Windows-1252. Die Originalbytes bleiben erhalten.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="Case14" name="14  Polnische Sonderzeichen · außerhalb Windows-1252">
      <bpmn:documentation>Die lesbare XML-Fassung enthält Zeichen außerhalb Windows-1252. Die Originalbytes bleiben erhalten.</bpmn:documentation>
    </bpmn:serviceTask>
    <bpmn:sequenceFlow id="Apply14" sourceRef="Check14" targetRef="Case14" name="Ja">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">buyerCountry = "PL" and outsideWindows1252 = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="Skip14" sourceRef="Check14" targetRef="Route" name="Weiter" />
    <bpmn:sequenceFlow id="Recorded14" sourceRef="Case14" targetRef="Route" />
    <bpmn:exclusiveGateway id="Route" name="Buchungsweg?" default="ReadyToImport" gatewayDirection="Diverging">
      <bpmn:documentation>Ungültige Zahlen oder Steuergruppen werden abgelehnt. AE, K oder weitere Kategorien werden fachlich geklärt.</bpmn:documentation>
    </bpmn:exclusiveGateway>
    <bpmn:serviceTask id="RejectTax" name="Beanstandung festhalten" />
    <bpmn:serviceTask id="MarkReview" name="Steuerfall zur Klärung markieren" />
    <bpmn:endEvent id="Rejected" name="Abgelehnt" />
    <bpmn:endEvent id="NeedsReview" name="Fachliche Klärung" />
    <bpmn:serviceTask id="ImportCii" name="Geprüfte Rechnung importieren" />
    <bpmn:serviceTask id="CheckTaxGroups" name="Steuergruppen protokollieren" />
    <bpmn:serviceTask id="BookInvoice" name="Buchung schreiben" />
    <bpmn:endEvent id="Posted" name="Gebucht" />
    <bpmn:sequenceFlow id="InvalidFields" sourceRef="Route" targetRef="RejectTax" name="Ungültig">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">decimalSyntaxValid = false or lineCount &lt; 1 or taxGroupCount &lt; 1 or exemptReasonsComplete = false or prohibitedExemptionReason = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="ComplexTax" sourceRef="Route" targetRef="MarkReview" name="AE, K oder weitere">
      <bpmn:conditionExpression language="https://www.omg.org/spec/DMN/20191111/FEEL/">hasReverseCharge = true or hasIntraCommunity = true or hasOtherTax = true</bpmn:conditionExpression>
    </bpmn:sequenceFlow>
    <bpmn:sequenceFlow id="ReadyToImport" sourceRef="Route" targetRef="ImportCii" name="Buchbar" />
    <bpmn:sequenceFlow id="RejectDone" sourceRef="RejectTax" targetRef="Rejected" />
    <bpmn:sequenceFlow id="ReviewDone" sourceRef="MarkReview" targetRef="NeedsReview" />
    <bpmn:sequenceFlow id="ImportDone" sourceRef="ImportCii" targetRef="CheckTaxGroups" />
    <bpmn:sequenceFlow id="AuditDone" sourceRef="CheckTaxGroups" targetRef="BookInvoice" />
    <bpmn:sequenceFlow id="PostedDone" sourceRef="BookInvoice" targetRef="Posted" />
  </bpmn:process>
  <bpmndi:BPMNDiagram id="BPMN-PDF-INVOICE-diagram">
    <bpmndi:BPMNPlane id="BPMN-PDF-INVOICE-plane" bpmnElement="BPMN-PDF-INVOICE">
      <bpmndi:BPMNShape id="Start_di" bpmnElement="Start">
        <dc:Bounds x="82" y="29" width="36" height="36" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="12.0" y="72" width="176" height="24" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="InspectCii_di" bpmnElement="InspectCii">
        <dc:Bounds x="14" y="104" width="172" height="58" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Begin_di" bpmnElement="Begin">
        <di:waypoint x="100" y="65" />
        <di:waypoint x="100" y="104" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="InspectDone_di" bpmnElement="InspectDone">
        <di:waypoint x="100" y="162" />
        <di:waypoint x="100" y="212" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check01_di" bpmnElement="Check01">
        <dc:Bounds x="80" y="212" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case01_di" bpmnElement="Case01">
        <dc:Bounds x="236" y="206" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply01_di" bpmnElement="Apply01">
        <di:waypoint x="120" y="232" />
        <di:waypoint x="236" y="232" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="212" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip01_di" bpmnElement="Skip01">
        <di:waypoint x="100" y="252" />
        <di:waypoint x="100" y="300" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded01_di" bpmnElement="Recorded01">
        <di:waypoint x="492" y="258" />
        <di:waypoint x="492" y="284" />
        <di:waypoint x="100" y="284" />
        <di:waypoint x="100" y="300" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check02_di" bpmnElement="Check02">
        <dc:Bounds x="80" y="300" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case02_di" bpmnElement="Case02">
        <dc:Bounds x="236" y="294" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply02_di" bpmnElement="Apply02">
        <di:waypoint x="120" y="320" />
        <di:waypoint x="236" y="320" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="300" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip02_di" bpmnElement="Skip02">
        <di:waypoint x="100" y="340" />
        <di:waypoint x="100" y="388" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded02_di" bpmnElement="Recorded02">
        <di:waypoint x="492" y="346" />
        <di:waypoint x="492" y="372" />
        <di:waypoint x="100" y="372" />
        <di:waypoint x="100" y="388" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check03_di" bpmnElement="Check03">
        <dc:Bounds x="80" y="388" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case03_di" bpmnElement="Case03">
        <dc:Bounds x="236" y="382" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply03_di" bpmnElement="Apply03">
        <di:waypoint x="120" y="408" />
        <di:waypoint x="236" y="408" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="388" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip03_di" bpmnElement="Skip03">
        <di:waypoint x="100" y="428" />
        <di:waypoint x="100" y="476" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded03_di" bpmnElement="Recorded03">
        <di:waypoint x="492" y="434" />
        <di:waypoint x="492" y="460" />
        <di:waypoint x="100" y="460" />
        <di:waypoint x="100" y="476" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check04_di" bpmnElement="Check04">
        <dc:Bounds x="80" y="476" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case04_di" bpmnElement="Case04">
        <dc:Bounds x="236" y="470" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply04_di" bpmnElement="Apply04">
        <di:waypoint x="120" y="496" />
        <di:waypoint x="236" y="496" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="476" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip04_di" bpmnElement="Skip04">
        <di:waypoint x="100" y="516" />
        <di:waypoint x="100" y="564" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded04_di" bpmnElement="Recorded04">
        <di:waypoint x="492" y="522" />
        <di:waypoint x="492" y="548" />
        <di:waypoint x="100" y="548" />
        <di:waypoint x="100" y="564" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check05_di" bpmnElement="Check05">
        <dc:Bounds x="80" y="564" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case05_di" bpmnElement="Case05">
        <dc:Bounds x="236" y="558" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply05_di" bpmnElement="Apply05">
        <di:waypoint x="120" y="584" />
        <di:waypoint x="236" y="584" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="564" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip05_di" bpmnElement="Skip05">
        <di:waypoint x="100" y="604" />
        <di:waypoint x="100" y="652" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded05_di" bpmnElement="Recorded05">
        <di:waypoint x="492" y="610" />
        <di:waypoint x="492" y="636" />
        <di:waypoint x="100" y="636" />
        <di:waypoint x="100" y="652" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check06_di" bpmnElement="Check06">
        <dc:Bounds x="80" y="652" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case06_di" bpmnElement="Case06">
        <dc:Bounds x="236" y="646" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply06_di" bpmnElement="Apply06">
        <di:waypoint x="120" y="672" />
        <di:waypoint x="236" y="672" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="652" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip06_di" bpmnElement="Skip06">
        <di:waypoint x="100" y="692" />
        <di:waypoint x="100" y="740" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded06_di" bpmnElement="Recorded06">
        <di:waypoint x="492" y="698" />
        <di:waypoint x="492" y="724" />
        <di:waypoint x="100" y="724" />
        <di:waypoint x="100" y="740" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check07_di" bpmnElement="Check07">
        <dc:Bounds x="80" y="740" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case07_di" bpmnElement="Case07">
        <dc:Bounds x="236" y="734" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply07_di" bpmnElement="Apply07">
        <di:waypoint x="120" y="760" />
        <di:waypoint x="236" y="760" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="740" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip07_di" bpmnElement="Skip07">
        <di:waypoint x="100" y="780" />
        <di:waypoint x="100" y="828" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded07_di" bpmnElement="Recorded07">
        <di:waypoint x="492" y="786" />
        <di:waypoint x="492" y="812" />
        <di:waypoint x="100" y="812" />
        <di:waypoint x="100" y="828" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check08_di" bpmnElement="Check08">
        <dc:Bounds x="80" y="828" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case08_di" bpmnElement="Case08">
        <dc:Bounds x="236" y="822" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply08_di" bpmnElement="Apply08">
        <di:waypoint x="120" y="848" />
        <di:waypoint x="236" y="848" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="828" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip08_di" bpmnElement="Skip08">
        <di:waypoint x="100" y="868" />
        <di:waypoint x="100" y="916" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded08_di" bpmnElement="Recorded08">
        <di:waypoint x="492" y="874" />
        <di:waypoint x="492" y="900" />
        <di:waypoint x="100" y="900" />
        <di:waypoint x="100" y="916" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check09_di" bpmnElement="Check09">
        <dc:Bounds x="80" y="916" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case09_di" bpmnElement="Case09">
        <dc:Bounds x="236" y="910" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply09_di" bpmnElement="Apply09">
        <di:waypoint x="120" y="936" />
        <di:waypoint x="236" y="936" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="916" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip09_di" bpmnElement="Skip09">
        <di:waypoint x="100" y="956" />
        <di:waypoint x="100" y="1004" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded09_di" bpmnElement="Recorded09">
        <di:waypoint x="492" y="962" />
        <di:waypoint x="492" y="988" />
        <di:waypoint x="100" y="988" />
        <di:waypoint x="100" y="1004" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check10_di" bpmnElement="Check10">
        <dc:Bounds x="80" y="1004" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case10_di" bpmnElement="Case10">
        <dc:Bounds x="236" y="998" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply10_di" bpmnElement="Apply10">
        <di:waypoint x="120" y="1024" />
        <di:waypoint x="236" y="1024" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="1004" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip10_di" bpmnElement="Skip10">
        <di:waypoint x="100" y="1044" />
        <di:waypoint x="100" y="1092" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded10_di" bpmnElement="Recorded10">
        <di:waypoint x="492" y="1050" />
        <di:waypoint x="492" y="1076" />
        <di:waypoint x="100" y="1076" />
        <di:waypoint x="100" y="1092" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check11_di" bpmnElement="Check11">
        <dc:Bounds x="80" y="1092" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case11_di" bpmnElement="Case11">
        <dc:Bounds x="236" y="1086" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply11_di" bpmnElement="Apply11">
        <di:waypoint x="120" y="1112" />
        <di:waypoint x="236" y="1112" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="1092" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip11_di" bpmnElement="Skip11">
        <di:waypoint x="100" y="1132" />
        <di:waypoint x="100" y="1180" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded11_di" bpmnElement="Recorded11">
        <di:waypoint x="492" y="1138" />
        <di:waypoint x="492" y="1164" />
        <di:waypoint x="100" y="1164" />
        <di:waypoint x="100" y="1180" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check12_di" bpmnElement="Check12">
        <dc:Bounds x="80" y="1180" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case12_di" bpmnElement="Case12">
        <dc:Bounds x="236" y="1174" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply12_di" bpmnElement="Apply12">
        <di:waypoint x="120" y="1200" />
        <di:waypoint x="236" y="1200" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="1180" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip12_di" bpmnElement="Skip12">
        <di:waypoint x="100" y="1220" />
        <di:waypoint x="100" y="1268" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded12_di" bpmnElement="Recorded12">
        <di:waypoint x="492" y="1226" />
        <di:waypoint x="492" y="1252" />
        <di:waypoint x="100" y="1252" />
        <di:waypoint x="100" y="1268" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check13_di" bpmnElement="Check13">
        <dc:Bounds x="80" y="1268" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case13_di" bpmnElement="Case13">
        <dc:Bounds x="236" y="1262" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply13_di" bpmnElement="Apply13">
        <di:waypoint x="120" y="1288" />
        <di:waypoint x="236" y="1288" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="1268" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip13_di" bpmnElement="Skip13">
        <di:waypoint x="100" y="1308" />
        <di:waypoint x="100" y="1356" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded13_di" bpmnElement="Recorded13">
        <di:waypoint x="492" y="1314" />
        <di:waypoint x="492" y="1340" />
        <di:waypoint x="100" y="1340" />
        <di:waypoint x="100" y="1356" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Check14_di" bpmnElement="Check14">
        <dc:Bounds x="80" y="1356" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Case14_di" bpmnElement="Case14">
        <dc:Bounds x="236" y="1350" width="512" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="Apply14_di" bpmnElement="Apply14">
        <di:waypoint x="120" y="1376" />
        <di:waypoint x="236" y="1376" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="157" y="1356" width="28" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Skip14_di" bpmnElement="Skip14">
        <di:waypoint x="100" y="1396" />
        <di:waypoint x="100" y="1444" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="Recorded14_di" bpmnElement="Recorded14">
        <di:waypoint x="492" y="1402" />
        <di:waypoint x="492" y="1428" />
        <di:waypoint x="100" y="1428" />
        <di:waypoint x="100" y="1444" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNShape id="Route_di" bpmnElement="Route">
        <dc:Bounds x="80" y="1444" width="40" height="40" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="RejectTax_di" bpmnElement="RejectTax">
        <dc:Bounds x="236" y="1438" width="195" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="MarkReview_di" bpmnElement="MarkReview">
        <dc:Bounds x="500" y="1504" width="248" height="52" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Rejected_di" bpmnElement="Rejected">
        <dc:Bounds x="605" y="1446" width="36" height="36" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="535.0" y="1489" width="176" height="24" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="NeedsReview_di" bpmnElement="NeedsReview">
        <dc:Bounds x="852" y="1512" width="36" height="36" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="782.0" y="1555" width="176" height="24" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="ImportCii_di" bpmnElement="ImportCii">
        <dc:Bounds x="14" y="1573" width="172" height="58" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="CheckTaxGroups_di" bpmnElement="CheckTaxGroups">
        <dc:Bounds x="14" y="1664" width="172" height="58" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="BookInvoice_di" bpmnElement="BookInvoice">
        <dc:Bounds x="14" y="1755" width="172" height="58" />
      </bpmndi:BPMNShape>
      <bpmndi:BPMNShape id="Posted_di" bpmnElement="Posted">
        <dc:Bounds x="82" y="1850" width="36" height="36" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="12.0" y="1893" width="176" height="24" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNShape>
      <bpmndi:BPMNEdge id="InvalidFields_di" bpmnElement="InvalidFields">
        <di:waypoint x="120" y="1464" />
        <di:waypoint x="236" y="1464" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="137" y="1444" width="82" height="20" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="ComplexTax_di" bpmnElement="ComplexTax">
        <di:waypoint x="100" y="1484" />
        <di:waypoint x="100" y="1530" />
        <di:waypoint x="500" y="1530" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="229" y="1506" width="172" height="21" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="ReadyToImport_di" bpmnElement="ReadyToImport">
        <di:waypoint x="80" y="1464" />
        <di:waypoint x="40" y="1464" />
        <di:waypoint x="40" y="1549" />
        <di:waypoint x="100" y="1549" />
        <di:waypoint x="100" y="1573" />
        <bpmndi:BPMNLabel>
          <dc:Bounds x="5" y="1512" width="61" height="18" />
        </bpmndi:BPMNLabel>
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="RejectDone_di" bpmnElement="RejectDone">
        <di:waypoint x="431" y="1464" />
        <di:waypoint x="605" y="1464" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="ReviewDone_di" bpmnElement="ReviewDone">
        <di:waypoint x="748" y="1530" />
        <di:waypoint x="852" y="1530" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="ImportDone_di" bpmnElement="ImportDone">
        <di:waypoint x="100" y="1631" />
        <di:waypoint x="100" y="1664" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="AuditDone_di" bpmnElement="AuditDone">
        <di:waypoint x="100" y="1722" />
        <di:waypoint x="100" y="1755" />
      </bpmndi:BPMNEdge>
      <bpmndi:BPMNEdge id="PostedDone_di" bpmnElement="PostedDone">
        <di:waypoint x="100" y="1813" />
        <di:waypoint x="100" y="1850" />
      </bpmndi:BPMNEdge>
    </bpmndi:BPMNPlane>
  </bpmndi:BPMNDiagram>
</bpmn:definitions>
',p_bindings=>'{"InspectCii": {"key": "pdf_invoice.p_b6726da805263170d7835548_op0", "revision": 1}, "Case01": {"key": "pdf_invoice.p_b6726da805263170d7835548_op1", "revision": 1}, "Case02": {"key": "pdf_invoice.p_b6726da805263170d7835548_op2", "revision": 1}, "Case03": {"key": "pdf_invoice.p_b6726da805263170d7835548_op3", "revision": 1}, "Case04": {"key": "pdf_invoice.p_b6726da805263170d7835548_op4", "revision": 1}, "Case05": {"key": "pdf_invoice.p_b6726da805263170d7835548_op5", "revision": 1}, "Case06": {"key": "pdf_invoice.p_b6726da805263170d7835548_op6", "revision": 1}, "Case07": {"key": "pdf_invoice.p_b6726da805263170d7835548_op7", "revision": 1}, "Case08": {"key": "pdf_invoice.p_b6726da805263170d7835548_op8", "revision": 1}, "Case09": {"key": "pdf_invoice.p_b6726da805263170d7835548_op9", "revision": 1}, "Case10": {"key": "pdf_invoice.p_b6726da805263170d7835548_op10", "revision": 1}, "Case11": {"key": "pdf_invoice.p_b6726da805263170d7835548_op11", "revision": 1}, "Case12": {"key": "pdf_invoice.p_b6726da805263170d7835548_op12", "revision": 1}, "Case13": {"key": "pdf_invoice.p_b6726da805263170d7835548_op13", "revision": 1}, "Case14": {"key": "pdf_invoice.p_b6726da805263170d7835548_op14", "revision": 1}, "RejectTax": {"key": "pdf_invoice.p_b6726da805263170d7835548_op15", "revision": 1}, "MarkReview": {"key": "pdf_invoice.p_b6726da805263170d7835548_op16", "revision": 1}, "ImportCii": {"key": "pdf_invoice.p_b6726da805263170d7835548_op17", "revision": 1}, "CheckTaxGroups": {"key": "pdf_invoice.p_b6726da805263170d7835548_op18", "revision": 1}, "BookInvoice": {"key": "pdf_invoice.p_b6726da805263170d7835548_op19", "revision": 1}}'::jsonb);
COMMIT;
