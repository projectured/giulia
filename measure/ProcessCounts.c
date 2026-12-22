// Runs a command, and counts what its process and each process that it starts use: the instructions in user mode, the processor time, the
// time, and the largest memory. A process that the command starts later counts too, also one that `clone` gives another parent.
// `test/run-measures.jl` and the probe `measure-spread.jl` build it and use it.
//
//   cc -O2 -o build/process-counts measure/ProcessCounts.c
//   process-counts [--fixed-addresses] [--processors <count>] <file of the counts> <command> [<argument>...]
//
// The file gets one line at each SIGUSR1, and one line when the command ends:
//
//   instructions 4000131650 processor_ns 174250000 time_ns 175770921
//   instructions 4000131650 processor_ns 174250000 time_ns 175770921 largest_kB 1536 status 0
//
// SIGTERM ends the command with SIGKILL. `--processors` lets the command use only <count> of the processors of this process, because a
// server that compiles with more processes counts more instructions. `--fixed-addresses` starts the command without the random addresses of Linux, as `setarch -R` does. The
// largest memory is that of the process of the command and of each process that it waited for.

#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <sched.h>
#include <linux/perf_event.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/personality.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

static void stop_with_error(const char *what) {
    perror(what);
    exit(2);
}

// A counter of the process and of each process that it starts after now. It starts when the process calls `exec`.
static int open_counter(pid_t process, unsigned type, unsigned long long config, int is_user_only) {
    struct perf_event_attr attributes;
    memset(&attributes, 0, sizeof attributes);
    attributes.size = sizeof attributes;
    attributes.type = type;
    attributes.config = config;
    attributes.disabled = 1;
    attributes.enable_on_exec = 1;
    attributes.inherit = 1;
    attributes.exclude_kernel = is_user_only;
    attributes.exclude_hv = 1;
    int file = (int)syscall(SYS_perf_event_open, &attributes, process, -1, -1, PERF_FLAG_FD_CLOEXEC);
    if (file < 0) stop_with_error("perf_event_open");
    return file;
}

static unsigned long long read_counter(int file) {
    unsigned long long value = 0;
    if (read(file, &value, sizeof value) != (ssize_t)sizeof value) stop_with_error("read of a counter");
    return value;
}

static long long get_time_ns(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec * 1000000000LL + now.tv_nsec;
}

static void write_counts(FILE *output, int instructions, int processor, long long start) {
    fprintf(output, "instructions %llu processor_ns %llu time_ns %lld", read_counter(instructions), read_counter(processor), get_time_ns() - start);
}

// Lets this process, and each process that it starts from now on, use only `count` of its processors. The process number says which one is the first,
// so commands that run at the same time do not all use the same ones.
static void keep_processors(int count) {
    cpu_set_t allowed, kept;
    if (sched_getaffinity(0, sizeof allowed, &allowed) != 0) stop_with_error("sched_getaffinity");
    CPU_ZERO(&kept);
    int allowed_count = CPU_COUNT(&allowed), first = getpid() % allowed_count;
    for (int processor = 0, place = 0; processor < CPU_SETSIZE; processor++)
        if (CPU_ISSET(processor, &allowed) && (place++ - first + allowed_count) % allowed_count < count) CPU_SET(processor, &kept);
    if (count < 1 || CPU_COUNT(&kept) < count) {
        fprintf(stderr, "process-counts: this process can use %d processors, and the command needs %d\n", CPU_COUNT(&allowed), count);
        exit(2);
    }
    if (sched_setaffinity(0, sizeof kept, &kept) != 0) stop_with_error("sched_setaffinity");
}

int main(int argument_count, char **arguments) {
    int first = 1;
    int is_fixed = 0;
    if (argument_count > 1 && strcmp(arguments[1], "--fixed-addresses") == 0) {
        is_fixed = 1;
        first = 2;
    }
    if (argument_count > first + 1 && strcmp(arguments[first], "--processors") == 0) {
        keep_processors(atoi(arguments[first + 1]));
        first += 2;
    }
    if (argument_count < first + 2) {
        fprintf(stderr, "usage: process-counts [--fixed-addresses] [--processors <count>] <file of the counts> <command> [<argument>...]\n");
        return 2;
    }
    FILE *output = fopen(arguments[first], "w");
    if (output == NULL) stop_with_error(arguments[first]);

    // The signals come one at a time through `sigwaitinfo`, so a signal that comes between two waits is not lost.
    sigset_t signals, before;
    sigemptyset(&signals);
    sigaddset(&signals, SIGUSR1);
    sigaddset(&signals, SIGTERM);
    sigaddset(&signals, SIGCHLD);
    sigprocmask(SIG_BLOCK, &signals, &before);

    // The command waits at the gate until its counters are open.
    int gate[2];
    if (pipe2(gate, O_CLOEXEC) != 0) stop_with_error("pipe2");
    pid_t process = fork();
    if (process < 0) stop_with_error("fork");
    if (process == 0) {
        char byte;
        sigprocmask(SIG_SETMASK, &before, NULL);
        close(gate[1]);
        if (read(gate[0], &byte, 1) != 1) _exit(127);
        if (is_fixed && personality(ADDR_NO_RANDOMIZE) == -1) _exit(127);
        execvp(arguments[first + 1], arguments + first + 1);
        perror(arguments[first + 1]);
        _exit(127);
    }
    close(gate[0]);
    int instructions = open_counter(process, PERF_TYPE_HARDWARE, PERF_COUNT_HW_INSTRUCTIONS, 1);
    int processor = open_counter(process, PERF_TYPE_SOFTWARE, PERF_COUNT_SW_TASK_CLOCK, 0);
    long long start = get_time_ns();
    if (write(gate[1], "x", 1) != 1) stop_with_error("write to the gate");
    close(gate[1]);

    int status = 0;
    struct rusage usage;
    while (1) {
        int signal_number = sigwaitinfo(&signals, NULL);
        if (signal_number < 0) {
            if (errno == EINTR) continue;
            stop_with_error("sigwaitinfo");
        }
        if (signal_number == SIGUSR1) {
            write_counts(output, instructions, processor, start);
            fputc('\n', output);
            fflush(output);
        } else if (signal_number == SIGTERM) {
            kill(process, SIGKILL);
        }
        // A process that `clone` gave this parent can end too, so the wait asks only for the command.
        pid_t ended = wait4(process, &status, WNOHANG, &usage);
        if (ended == process) break;
        if (ended < 0) stop_with_error("wait4");
    }
    write_counts(output, instructions, processor, start);
    int code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
    fprintf(output, " largest_kB %ld status %d\n", usage.ru_maxrss, code);
    fclose(output);
    return 0;
}
