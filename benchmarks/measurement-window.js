import { sleep } from 'k6';
import execution from 'k6/execution';

export function measurementWindow(warmupSeconds, measureSeconds) {
    const scheduled = !!__ENV.BENCH_WARMUP_AT_MS;
    const warmupAt = Number(__ENV.BENCH_WARMUP_AT_MS);
    const measureAt = Number(__ENV.BENCH_MEASURE_AT_MS);
    const stopAt = Number(__ENV.BENCH_STOP_AT_MS);
    if (scheduled && (!Number.isSafeInteger(warmupAt) || measureAt !== warmupAt + warmupSeconds * 1000 ||
        stopAt !== measureAt + measureSeconds * 1000)) {
        throw new Error('Invalid shared benchmark window.');
    }
    const start = () => scheduled ? measureAt : execution.scenario.startTime + warmupSeconds * 1000;
    const end = () => scheduled ? stopAt : start() + measureSeconds * 1000;
    return {
        duration: (scheduled ? Math.max(1, Math.ceil((stopAt - Date.now()) / 1000)) : warmupSeconds + measureSeconds) + 's',
        verify() {
            if (scheduled && Date.now() >= warmupAt) throw new Error('Workload missed the scheduled startup. Increase --lead.');
        },
        begin() {
            if (scheduled && Date.now() < warmupAt) sleep((warmupAt - Date.now()) / 1000);
            if (Date.now() < end()) return true;
            sleep(0.1);
            return false;
        },
        phase() {
            const now = Date.now();
            if (now >= end()) return 'drain';
            return now >= start() ? 'measure' : 'warmup';
        },
        result: scheduled ? { measurementStartedAtMs: measureAt, measurementStoppedAtMs: stopAt } : {},
    };
}
