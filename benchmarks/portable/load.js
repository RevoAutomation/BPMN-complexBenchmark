import http from 'k6/http';
import { sleep } from 'k6';
import { Counter, Trend } from 'k6/metrics';
import { measurementWindow } from '../measurement-window.js';

const engine = __ENV.ENGINE || 'diefirma';
const url = (__ENV.API_URL || 'http://127.0.0.1:5101').replace(/\/$/, '');
const warehouses = Number(__ENV.WAREHOUSES || 2);
const clients = Number(__ENV.CLIENTS || 8);
const thinkSeconds = Number(__ENV.THINK_SECONDS || 0);
const runId = __ENV.RUN_ID;
const warmup = Number(__ENV.WARMUP_SECONDS || 60);
const measure = Number(__ENV.MEASURE_SECONDS || 600);
const pollSeconds = Number(__ENV.POLL_SECONDS || 0.05);
const token = __ENV.BENCHMARK_ENGINE_TOKEN;
const headers = { 'Content-Type': 'application/json' };

if (token) headers.Authorization = 'Bearer ' + token;
if (!['diefirma', 'rapidoris', 'cibseven', 'camunda7', 'camunda8', 'flowable', 'kogito'].includes(engine) ||
    !Number.isInteger(warehouses) || warehouses < 1 || !Number.isInteger(clients) || clients < 1 ||
    !Number.isInteger(warmup) || warmup < 0 || !Number.isInteger(measure) || measure < 1 ||
    !Number.isFinite(thinkSeconds) || thinkSeconds < 0 || !Number.isFinite(pollSeconds) ||
    pollSeconds <= 0 || !/^[A-Za-z0-9_-]{1,50}$/.test(runId || '')) {
  throw new Error('Check ENGINE, WAREHOUSES, CLIENTS, timings and RUN_ID');
}

const window = measurementWindow(warmup, measure);

export function setup() { window.verify(); }

export const options = {
  scenarios: { benchmark: { executor: 'constant-vus', vus: clients,
    duration: window.duration, gracefulStop: '30s' } },
  thresholds: {
    'technical_errors{phase:measure}': ['count==0'],
    'workflows_completed{phase:measure}': ['count>0'],
    'new_orders_committed{phase:measure}': ['count>=0'],
    'expected_rollbacks{phase:measure}': ['count>=0'],
    'workflow_latency_ms{phase:measure}': ['p(95)>=0'],
  },
  summaryTrendStats: ['avg', 'med', 'p(95)', 'p(99)', 'max'],
};

const errors = new Counter('technical_errors');
const completed = new Counter('workflows_completed');
const rolledBack = new Counter('expected_rollbacks');
const newOrders = new Counter('new_orders_committed');
const latency = new Trend('workflow_latency_ms', true);
let state = 0;
let seeded = false;

function integer(low, high) {
  if (!seeded) {
    state = ((Number(__ENV.SEED || 42) ^ Math.imul(__VU, 0x9e3779b9)) >>> 0) || 1;
    seeded = true;
  }
  state ^= state << 13;
  state ^= state >>> 17;
  state ^= state << 5;
  return low + ((state >>> 0) % (high - low + 1));
}

function otherWarehouse(local) {
  return ((local + integer(0, warehouses - 2)) % warehouses) + 1;
}

const lastNameParts = ['BAR', 'OUGHT', 'ABLE', 'PRI', 'PRES', 'ESE', 'ANTI', 'CALLY', 'ATION', 'EING'];

function lookupCustomer(data) {
  if (integer(1, 100) <= 60) {
    delete data.customerId;
    const index = integer(0, 999);
    data.customerLastName = lastNameParts[Math.floor(index / 100)] +
      lastNameParts[Math.floor(index / 10) % 10] + lastNameParts[index % 10];
  }
  return data;
}

function nextInput() {
  const roll = integer(1, 100);
  const warehouseId = 1 + ((__VU - 1) % warehouses);
  const districtId = integer(1, 10);
  const customerId = integer(1, 3000);
  const base = { warehouseId, districtId, customerId };
  if (roll <= 45) {
    const invalid = integer(1, 100) === 1;
    const count = integer(5, 15);
    const lines = Array.from({ length: count }, (_, index) => ({
      itemId: invalid && index + 1 === count ? 100001 : integer(1, 100000),
      supplyWarehouseId: warehouses > 1 && integer(1, 100) === 1 ? otherWarehouse(warehouseId) : warehouseId,
      quantity: integer(1, 10),
    }));
    return ['NEW-ORDER', { ...base, lines }, invalid];
  }
  if (roll <= 88) {
    const data = { ...base, amount: integer(100, 500000) / 100 };
    if (warehouses > 1 && integer(1, 100) <= 15) {
      data.customerWarehouseId = otherWarehouse(warehouseId);
      data.customerDistrictId = integer(1, 10);
    }
    return ['PAYMENT', lookupCustomer(data), false];
  }
  if (roll <= 92) return ['ORDER-STATUS', lookupCustomer(base), false];
  if (roll <= 96) return ['DELIVERY', { warehouseId, carrierId: integer(1, 10) }, false];
  return ['STOCK-LEVEL', { warehouseId, districtId, threshold: integer(10, 20) }, false];
}

function request(method, path, data, name) {
  const reply = http.request(method, url + path, data == null ? null : JSON.stringify(data),
    { headers, timeout: '30s', tags: { name } });
  if (reply.status < 200 || reply.status >= 300) throw new Error(name + ' HTTP ' + reply.status);
  return reply.json();
}

function execute(code, variables) {
  if (engine === 'diefirma' || engine === 'rapidoris') {
    const response = request('POST', '/api/processes/' + code + '/execute', { variables }, 'execute');
    if (response.status !== 'completed') throw new Error('Process did not complete');
    return response.variables;
  }
  if (engine === 'camunda8') {
    return request('POST', '/v2/process-instances', {
      processDefinitionId: code, variables, awaitCompletion: true, requestTimeout: 25000,
    }, 'start_and_await').variables;
  }
  if (engine === 'kogito') {
    const endpoint = code.toLowerCase().split('-').map(word => word[0].toUpperCase() + word.slice(1)).join('');
    const response = request('POST', '/' + endpoint, { benchmarkData: variables }, 'execute');
    if (!response.id || !response.benchmarkData) throw new Error('Incomplete Kogito result');
    return response.benchmarkData;
  }
  if (engine === 'flowable') return executeFlowable(code, variables);
  const started = request('POST', '/engine-rest/process-definition/key/' + code + '/start', {
    variables: { benchmarkJson: { value: JSON.stringify(variables), type: 'String' } },
  }, 'start');
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    const parameters = '?processInstanceId=' + encodeURIComponent(started.id);
    if (request('GET', '/engine-rest/history/process-instance' + parameters + '&finished=true', null, 'completion').length) {
      const values = request('GET', '/engine-rest/history/variable-instance' + parameters +
        '&variableName=benchmarkJson', null, 'result');
      if (values.length !== 1) throw new Error('Missing process result');
      if (values[0].value) return JSON.parse(values[0].value);
      const variables = request('GET', '/engine-rest/history/variable-instance' + parameters, null, 'result_parts');
      const byName = Object.fromEntries(variables.map(item => [item.name, item.value]));
      return JSON.parse(Array.from({ length: byName.benchmarkJsonParts },
        (_, index) => byName['benchmarkJsonPart' + index]).join(''));
    }
    sleep(pollSeconds);
  }
  throw new Error('Process completion timed out');
}

function executeFlowable(code, variables) {
  const values = Object.entries(variables).map(([name, value]) => ({
    name, value, type: typeof value === 'string' ? 'string' :
      typeof value === 'number' ? (Number.isInteger(value) ? 'long' : 'double') :
      typeof value === 'boolean' ? 'boolean' : 'json',
  }));
  const started = request('POST', '/process-api/runtime/process-instances',
    { processDefinitionKey: code, variables: values }, 'start');
  const id = encodeURIComponent(started.id);
  const deadline = Date.now() + 25000;
  while (Date.now() < deadline) {
    const history = request('GET', '/process-api/history/historic-process-instances/' + id, null, 'completion');
    if (history.deleteReason) throw new Error('Flowable deleted process ' + id);
    if (history.endTime) {
      const page = request('GET', '/process-api/history/historic-variable-instances?processInstanceId=' +
        id + '&size=100', null, 'result');
      if (page.total !== page.data.length) throw new Error('Incomplete Flowable variables');
      return Object.fromEntries(page.data.map(({ variable }) => [variable.name, variable.value]));
    }
    sleep(pollSeconds);
  }
  throw new Error('Flowable process completion timed out');
}

export default function () {
  if (!window.begin()) return;
  const [scenario, variables, expectRollback] = nextInput();
  variables.benchmarkRequestId = [runId, __VU, __ITER].join('-');
  const start = Date.now();
  let failure;
  try {
    const result = execute('BPMN-WAREHOUSE-' + scenario, variables);
    const valid = expectRollback ? result.outcome === 'invalid_item' :
      result.outcome === 'ok' && ({
        'NEW-ORDER': () => Number.isInteger(result.orderId) && result.lines.length === variables.lines.length,
        'PAYMENT': () => Number.isInteger(result.paymentId),
        'ORDER-STATUS': () => Array.isArray(result.lines),
        'DELIVERY': () => Array.isArray(result.delivered),
        'STOCK-LEVEL': () => Number.isInteger(result.lowStock),
      })[scenario]();
    if (!valid) throw new Error('Unexpected result for ' + scenario);
  } catch (error) {
    failure = error;
  }
  const tags = { workflow: scenario, phase: window.phase() };
  errors.add(Number(!!failure), tags);
  completed.add(Number(!failure), tags);
  rolledBack.add(Number(!failure && expectRollback), tags);
  newOrders.add(Number(!failure && scenario === 'NEW-ORDER' && !expectRollback), tags);
  latency.add(Date.now() - start, tags);
  if (failure) console.error(String(failure));
  if (thinkSeconds > 0) sleep(thinkSeconds);
}


export function handleSummary(data) {
  const measured = (name) => data.metrics[name + '{phase:measure}']?.values || {};
  const result = {
    engine, runId, warehouses, clients, warmupSeconds: warmup, measureSeconds: measure, thinkSeconds, ...window.result,
    completed: measured('workflows_completed').count || 0,
    newOrdersCommitted: measured('new_orders_committed').count || 0,
    expectedRollbacks: measured('expected_rollbacks').count || 0,
    technicalErrors: measured('technical_errors').count || 0,
    latencyMs: measured('workflow_latency_ms'),
  };
  result.committed = result.completed - result.expectedRollbacks;
  result.completedPerSecond = result.completed / measure;
  const summary = JSON.stringify(result, null, 2) + '\n';
  return __ENV.RESULT_PATH ? { stdout: summary, [__ENV.RESULT_PATH]: summary } : { stdout: summary };
}
