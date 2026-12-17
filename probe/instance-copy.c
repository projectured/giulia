// Compares three ways to run a request so that a crash of its code leaves no half-done state in an instance:
//   takes over: the code runs in a copy of the instance (`fork`), and the copy becomes the instance
//   trial:      the code runs in a copy, the copy is thrown away, and then the code runs again in the instance
//   backup:     the code runs in the instance, and a copy that only waits becomes the instance after a crash
// Each request changes 1 MB of the memory of the instance in place. Each sixth request crashes after its change.
// Run: cc -O2 probe/instance-copy.c -o /tmp/instance-copy && /tmp/instance-copy [<milliseconds that the code computes>]
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum Way { TAKES_OVER, TRIAL, BACKUP, WAYS };
typedef struct { long state; int crashed; pid_t process; } Answer;

static const char *way_names[] = {"takes over", "trial", "backup"};
static char *memory;
static long memory_size, state, *run_count, work_time;

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static int compare_times(const void *a, const void *b) { double d = *(const double *)a - *(const double *)b; return (d > 0) - (d < 0); }
static void write_all(int file, const void *bytes, size_t size) { if (write(file, bytes, size) != (ssize_t)size) _exit(3); }

static void run_code(char request) {
    ++*run_count;
    for (long index = 0; index < 1 << 20; index += 64) memory[(state * 4096 + index) % memory_size]++;
    for (double end = get_time() + work_time; get_time() < end;) ;
    if (request == 'c') abort();
    state++;
}

_Noreturn static void serve_instance(int input, int output, enum Way way) {
    char request, is_done;
    while (read(input, &request, 1) == 1) {
        int done[2];
        if (pipe(done) < 0) _exit(3);
        pid_t copy = fork();
        if ((way == BACKUP) == (copy != 0)) {           // this process runs the code
            close(done[0]);
            run_code(request);
            write_all(done[1], "k", 1), close(done[1]);
            if (way == TRIAL) _exit(0);
            write_all(output, &(Answer){state, 0, getpid()}, sizeof(Answer));
            if (way == BACKUP) waitpid(copy, NULL, 0);
            continue;
        }
        close(done[1]);
        int is_good = read(done[0], &is_done, 1) == 1;  // nothing comes when the other process crashed
        close(done[0]);
        if (is_good && way != TRIAL) _exit(0);
        if (way != BACKUP) waitpid(copy, NULL, 0);
        if (is_good) run_code(request);
        write_all(output, &(Answer){state, !is_good, getpid()}, sizeof(Answer));
    }
    _exit(0);
}

static void measure_way(enum Way way, long megabytes, int count) {
    int input[2], output[2], good_count = 0, crash_count = 0, new_processes = 0;
    double good[300], crashes[60];
    memory_size = megabytes << 20, state = 0, *run_count = 0;
    if (pipe(input) < 0 || pipe(output) < 0) exit(3);
    if (!fork()) {
        close(input[1]), close(output[0]);
        prctl(PR_SET_DUMPABLE, 0);                      // a crash makes no report
        memory = mmap(NULL, memory_size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        memset(memory, 1, memory_size);
        serve_instance(input[0], output[1], way);
    }
    close(input[0]), close(output[1]);
    Answer answer;
    pid_t process = 0;
    for (int index = -1; index < count; index++) {      // the first request only waits for the instance
        int crashes_now = index % 6 == 5;
        usleep(2000);
        double start = get_time();
        write_all(input[1], crashes_now ? "c" : "r", 1);
        if (read(output[0], &answer, sizeof answer) != sizeof answer || answer.crashed != crashes_now) exit(1);
        double time = get_time() - start;
        if (index >= 0 && crashes_now) crashes[crash_count++] = time;
        if (index >= 0 && !crashes_now) good[good_count++] = time, new_processes += answer.process != process;
        process = answer.process;
    }
    close(input[1]);
    while (wait(NULL) > 0) ;
    close(output[0]);
    qsort(good, good_count, sizeof *good, compare_times), qsort(crashes, crash_count, sizeof *crashes, compare_times);
    printf("%5ld MB  %-10s  good %7.2f ms  crash %7.2f ms  state %s  runs of the code: %ld for %d requests  good requests with a new process: %d\n",
           megabytes, way_names[way], good[good_count / 2], crashes[crash_count / 2], answer.state == good_count + 1 ? "correct" : "WRONG",
           *run_count, count + 1, new_processes);
}

int main(int count, char **arguments) {
    work_time = count > 1 ? atol(arguments[1]) : 0;
    prctl(PR_SET_CHILD_SUBREAPER, 1);                   // an instance can end before its copy
    run_count = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    printf("medians, the code computes for %ld ms\n", work_time);
    for (long megabytes = 10; megabytes <= 1000; megabytes *= 10)
        for (enum Way way = 0; way < WAYS; way++) measure_way(way, megabytes, work_time ? 24 : 240);
}
