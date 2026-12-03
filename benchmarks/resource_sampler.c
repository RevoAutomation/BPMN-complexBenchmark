#define _GNU_SOURCE
#include <fcntl.h>
#include <inttypes.h>
#include <linux/perf_event.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#define CGROUP "/sys/fs/cgroup"

struct perf_read {
    uint64_t count, enabled, running;
};

static int64_t epoch_ms(void) {
    struct timespec time;
    clock_gettime(CLOCK_REALTIME, &time);
    return (int64_t)time.tv_sec * 1000 + time.tv_nsec / 1000000;
}

static int wait_until(int64_t ms) {
    struct timespec deadline = { .tv_sec = ms / 1000, .tv_nsec = (ms % 1000) * 1000000 };
    return clock_nanosleep(CLOCK_REALTIME, TIMER_ABSTIME, &deadline, NULL);
}

static uint64_t read_cpu(void) {
    FILE *file = fopen(CGROUP "/cpu.stat", "r");
    uint64_t value;
    if (!file || fscanf(file, "usage_usec %" SCNu64, &value) != 1) {
        fputs("Cannot read cgroup cpu.stat\n", stderr);
        exit(2);
    }
    fclose(file);
    return value;
}

static uint64_t read_memory(void) {
    FILE *file = fopen(CGROUP "/memory.current", "r");
    uint64_t value;
    if (!file || fscanf(file, "%" SCNu64, &value) != 1) {
        fputs("Cannot read cgroup memory.current\n", stderr);
        exit(2);
    }
    fclose(file);
    return value;
}

static void print_io(int64_t target) {
    FILE *file = fopen(CGROUP "/io.stat", "r");
    if (!file) return;
    uint64_t totals[4] = {0};
    const char *names[] = {"rios", "wios", "rbytes", "wbytes"};
    const char *selected = getenv("BPMN_BLOCK_DEVICE");
    int found = 0;
    char *line = NULL;
    size_t capacity = 0;
    while (getline(&line, &capacity, file) >= 0) {
        char *state;
        const char *device = strtok_r(line, " \n", &state);
        if (!device || (selected && strcmp(device, selected))) continue;
        found = 1;
        for (char *field; (field = strtok_r(NULL, " \n", &state));) {
            char *separator = strchr(field, '=');
            if (!separator) continue;
            *separator = '\0';
            for (size_t i = 0; i < 4; i++) {
                if (!strcmp(field, names[i])) totals[i] += strtoull(separator + 1, NULL, 10);
            }
        }
    }
    if (!ferror(file) && (!selected || found))
        printf("io %" PRId64 " %" PRIu64 " %" PRIu64 " %" PRIu64 " %" PRIu64 "\n",
               target, totals[0], totals[1], totals[2], totals[3]);
    free(line);
    fclose(file);
}

static int open_counters(int fds[CPU_SETSIZE]) {
    cpu_set_t available;
    if (sched_getaffinity(0, sizeof(available), &available) < 0) return 0;
    int group = open(CGROUP, O_DIRECTORY | O_RDONLY);
    if (group < 0) return 0;
    struct perf_event_attr attr = {
        .size = sizeof(attr), .type = PERF_TYPE_HARDWARE, .config = PERF_COUNT_HW_CPU_CYCLES,
        .exclude_hv = 1,
        .read_format = PERF_FORMAT_TOTAL_TIME_ENABLED | PERF_FORMAT_TOTAL_TIME_RUNNING,
    };
    int count = 0;
    for (int cpu = 0; cpu < CPU_SETSIZE; cpu++) {
        if (!CPU_ISSET(cpu, &available)) continue;
        int fd = syscall(SYS_perf_event_open, &attr, group, cpu, -1, PERF_FLAG_PID_CGROUP);
        if (fd < 0) {
            while (count) close(fds[--count]);
            break;
        }
        fds[count++] = fd;
    }
    close(group);
    return count;
}

static int snapshot(const int *fds, int count, struct perf_read *values) {
    for (int i = 0; i < count; i++) {
        if (read(fds[i], &values[i], sizeof(values[i])) != sizeof(values[i])) return 0;
    }
    return 1;
}

static void print_cycles(const struct perf_read *first, const struct perf_read *last, int count, uint64_t duration_ms) {
    long double cycles = 0;
    uint64_t enabled_total = 0, running_total = 0;
    for (int i = 0; i < count; i++) {
        if (last[i].count < first[i].count || last[i].enabled < first[i].enabled ||
            last[i].running < first[i].running) return;
        uint64_t enabled = last[i].enabled - first[i].enabled;
        uint64_t running = last[i].running - first[i].running;
        uint64_t raw = last[i].count - first[i].count;
        if (enabled == 0 && running == 0 && raw == 0) continue;
        if (running == 0 || running > enabled || enabled > duration_ms * UINT64_C(1100000))
            return;
        cycles += (long double)raw * enabled / running;
        enabled_total += enabled;
        running_total += running;
    }
    if (running_total && cycles > 0)
        printf("cycles %.0Lf %.6f\n", cycles, (double)running_total / enabled_total);
}

int main(int argc, char **argv) {
    if (argc != 5) return 1;
    int64_t start = strtoll(argv[1], NULL, 10);
    int64_t end = strtoll(argv[2], NULL, 10);
    int64_t interval = strtoll(argv[3], NULL, 10);
    if (start <= epoch_ms() || end <= start || interval <= 0) {
        fputs("Resource sampler missed the start of the measurement window\n", stderr);
        return 2;
    }
    int fds[CPU_SETSIZE];
    struct perf_read first[CPU_SETSIZE], last[CPU_SETSIZE];
    int count = !strcmp(argv[4], "cycles") ? open_counters(fds) : 0;
    for (int64_t target = start;;) {
        if (wait_until(target)) return 3;
        int64_t actual = epoch_ms();
        if (target == start && !snapshot(fds, count, first)) count = 0;
        if (target == end && count && snapshot(fds, count, last))
            print_cycles(first, last, count, end - start);
        printf("sample %" PRId64 " %" PRId64 " %" PRIu64 " %" PRIu64 "\n",
               target, actual, read_cpu(), read_memory());
        if (target == start || target == end) print_io(target);
        if (target == end) break;
        target += interval;
        if (target > end) target = end;
    }
    return 0;
}
