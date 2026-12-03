// Adapted from the Apache-2.0 Scenario A and B k6 drivers. See THIRD_PARTY_NOTICES.md for the pinned sources and changes.
import http from 'k6/http';
import { check } from 'k6';
import { Counter, Trend } from 'k6/metrics';
import { measurementWindow } from './measurement-window.js';

const engine = __ENV.ENGINE;
const names = { A: 'BPMN-Simple-A', B: 'BPMN-Simple-B' };
const scenario = Object.keys(names).find(id => names[id] === __ENV.BENCH_SCENARIO) || __ENV.BENCH_SCENARIO;
const api = __ENV.API_URL;
const vus = Number(__ENV.VUS || 10);
const warmup = Number(__ENV.WARMUP_SECONDS || 60);
const measure = Number(__ENV.MEASURE_SECONDS || 600);
const window = measurementWindow(warmup, measure);
const duration = new Trend('benchmark_response_time', true);
const requests = new Counter('benchmark_requests');
const phase = '{phase:measure}';
const completed = new Counter('completed_processes');
const rules = scenario === 'B' ? JSON.parse(open('./.scenario-b-reference/scenario-b-rules.json')) : [];
const countries = ['DE', 'AT', 'CH', 'FR', 'NL'];
const customerTypes = ['standard', 'premium', 'business', 'student'];

const java7 = ['cibseven', 'camunda7'].includes(engine);
const camunda8 = engine === 'camunda8';
if (!['cibseven', 'camunda7', 'camunda8', 'diefirma', 'rapidoris'].includes(engine) || !['A', 'B'].includes(scenario))
    throw new Error('Set ENGINE and BENCH_SCENARIO.');
if ((engine === 'diefirma' || engine === 'rapidoris') && !__ENV.API_TOKEN)
    throw new Error('API_TOKEN required for dieFirma or RevoDB.');

export const options = {
    scenarios: { load: { executor: 'constant-vus', vus, duration: window.duration } },
    thresholds: {
        ['benchmark_response_time' + phase]: ['p(95)>=0'],
        ['benchmark_requests' + phase]: ['count>0'],
        ['checks' + phase]: ['rate==1'],
        ['completed_processes' + phase]: ['count>0'],
    },
    summaryTrendStats: ['med', 'p(95)', 'p(99)'],
};

export function setup() { window.verify(); }

function parameters() {
    if (scenario === 'A') return { counter: 0 };
    const between = (lo, hi) => lo + Math.floor(Math.random() * (hi - lo + 1));
    const pick = items => items[between(0, items.length - 1)];
    return { age: between(18, 99), amount: between(0, 100000), country: pick(countries),
        customerType: pick(customerTypes) };
}

function expected(variables) {
    if (scenario === 'A') return 3;
    const within = (range, value) => range === null || (range[0] <= value && value <= range[1]);
    return rules.reduce((sum, rule) =>
        within(rule.age, variables.age) && within(rule.amount, variables.amount) &&
        (rule.country === null || rule.country === variables.country) &&
        (rule.customerType === null || rule.customerType === variables.customerType)
            ? sum + rule.fee : sum, 0);
}

export default function () {
    if (!window.begin()) return;
    const variables = parameters();
    const key = scenario === 'A' ? 'counter' : 'fee';
    const value = expected(variables);
    const headers = { 'Content-Type': 'application/json' };
    let path, body;
    if (__ENV.API_TOKEN) headers.Authorization = 'Bearer ' + __ENV.API_TOKEN;
    const processId = __ENV.BENCH_PROCESS_ID || 'Scenario' + scenario;
    if (java7) {
        path = '/engine-rest/process-definition/key/' + encodeURIComponent(processId) + '/start';
        const typed = {};
        for (const name of Object.keys(variables))
            typed[name] = { value: variables[name], type: typeof variables[name] === 'number' ? 'Integer' : 'String' };
        body = { variables: typed, withVariablesInReturn: true };
    } else if (camunda8) {
        path = '/v2/process-instances';
        body = { processDefinitionId: processId, variables, awaitCompletion: true };
    } else {
        path = '/api/processes/SCENARIO-' + scenario + '/execute';
        body = { variables };
    }
    const response = http.post(api + path, JSON.stringify(body), { headers });
    const tags = { phase: window.phase() };
    duration.add(response.timings.duration, tags);
    requests.add(1, tags);
    const valid = check(response, {
        'completed with the expected result': result => {
            try {
                if (camunda8)
                    return result.status === 200 && result.json('variables.' + key) === value;
                if (result.status !== 200) return false;
                if (java7)
                    return result.json('ended') === true && Number(result.json('variables.' + key + '.value')) === value;
                return result.json('status') === 'completed' && result.json('variables.' + key) === value;
            } catch (_) { return false; }
        },
    }, tags);
    completed.add(valid ? 1 : 0, tags);
}

export function handleSummary(data) {
    const metrics = name => data.metrics[name + phase]?.values || {};
    const duration = metrics('benchmark_response_time');
    const count = metrics('completed_processes').count || 0;
    return { stdout: 'RESULT ' + JSON.stringify({
        engine, scenario, benchmarkName: names[scenario], vus, ...window.result,
        requests: metrics('benchmark_requests').count || 0,
        completed: count,
        completed_per_second: count / measure,
        p50_ms: duration.med,
        p95_ms: duration['p(95)'],
        p99_ms: duration['p(99)'],
        ok_rate: metrics('checks').rate || 0,
    }) + '\n' };
}
