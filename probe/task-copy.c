// Tests that a copy of a process (`fork`) can continue the tasks of the process, which run on many threads.
// Each task has a stack of its own in the memory of the program and looks for a stop in its loop. All threads stop, the process
// makes the copy, and the original and the copy each continue all tasks on threads: the original on its threads, the copy on new ones.
// One more task waits in a C function (`read` of an empty pipe). In the copy, the C function can not continue, so its call ends with an error.
// Run: cc -O2 -pthread probe/task-copy.c -o /tmp/task-copy && /tmp/task-copy [<copies>] [<megabytes of data>]
#define _GNU_SOURCE
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>

enum { TASKS = 64, THREADS = 4, STACK = 64 << 10, ROUNDS = 20000000 };
typedef struct { ucontext_t place, *back; uint64_t value; long round; int done; } Task;
typedef struct { ucontext_t place; volatile int in_c, failed, returned; } Waiter;

static Task tasks[TASKS];
static Waiter waiter;
static char *stacks;
static volatile int stop, next_task, stopped, finished_tasks;
static int pipe_ends[2];
static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t change = PTHREAD_COND_INITIALIZER;
static int generation;

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static uint64_t step(uint64_t x) { x ^= x << 13; x ^= x >> 7; return x ^ (x << 17); }

static void work(int index) {
    Task *task = &tasks[index];
    uint64_t x = index + 1;                       // these two live only on the stack of the task or in registers
    for (long round = 0; round < ROUNDS; round++) {
        if ((round & 1023) == 0 && stop) swapcontext(&task->place, task->back);
        x = step(x);
    }
    task->value = x;
    task->done = 1;
    swapcontext(&task->place, task->back);
}

static void *run_tasks(void *unused) {
    ucontext_t own;
    int seen = generation;
    for (;;) {
        int index;
        while (!stop && (index = __sync_fetch_and_add(&next_task, 1)) < TASKS) {
            if (tasks[index].done) continue;
            tasks[index].back = &own;
            swapcontext(&own, &tasks[index].place);
            if (tasks[index].done) __sync_fetch_and_add(&finished_tasks, 1);
        }
        pthread_mutex_lock(&lock);
        stopped++;
        pthread_cond_broadcast(&change);
        while (generation == seen) pthread_cond_wait(&change, &lock);
        seen = generation;
        pthread_mutex_unlock(&lock);
    }
    return unused;
}

static void *wait_in_c(void *unused) {            // the task that waits in C
    char byte;
    getcontext(&waiter.place);                    // the copy comes back to this place
    if (waiter.failed) { waiter.returned = -1; pause(); }
    waiter.in_c = 1;
    ssize_t count = read(pipe_ends[0], &byte, 1);
    waiter.in_c = 0;
    waiter.returned = (int)count;
    return unused;
}
static void *fail_waiter(void *unused) { waiter.failed = 1; setcontext(&waiter.place); return unused; }

static void wait_until_stopped(void) {
    pthread_mutex_lock(&lock);
    while (stopped < THREADS) pthread_cond_wait(&change, &lock);
    pthread_mutex_unlock(&lock);
}
static void finish(void) { while (finished_tasks < TASKS) usleep(200); }
static int count_wrong(const uint64_t *right) { int wrong = 0; for (int i = 0; i < TASKS; i++) wrong += tasks[i].value != right[i]; return wrong; }

int main(int count, char **arguments) {
    int copies = count > 1 ? atoi(arguments[1]) : 20;
    size_t megabytes = count > 2 ? atoi(arguments[2]) : 150;
    static uint64_t right[TASKS];
    for (int i = 0; i < TASKS; i++) { uint64_t x = i + 1; for (long r = 0; r < ROUNDS; r++) x = step(x); right[i] = x; }
    char *data = mmap(0, megabytes << 20, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    memset(data, 1, megabytes << 20);
    stacks = mmap(0, TASKS * STACK, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    for (int i = 0; i < TASKS; i++) {
        getcontext(&tasks[i].place);
        tasks[i].place.uc_stack.ss_sp = stacks + i * (size_t)STACK; tasks[i].place.uc_stack.ss_size = STACK;
        makecontext(&tasks[i].place, (void (*)(void))work, 1, i);
    }
    if (pipe(pipe_ends)) return 1;
    pthread_t thread, waiting;
    pthread_create(&waiting, 0, wait_in_c, 0);
    while (!waiter.in_c) usleep(100);
    for (int i = 0; i < THREADS; i++) pthread_create(&thread, 0, run_tasks, 0);
    double most_stop = 0, most_fork = 0, total_stop = 0, total_fork = 0;
    int bad_copies = 0, unfinished = 0;
    for (int copy = 0; copy < copies; copy++) {
        usleep(10000);
        double t0 = now();
        stop = 1; wait_until_stopped();
        double t1 = now();
        if (finished_tasks < TASKS) unfinished++;
        fflush(stdout);
        pid_t child = fork();
        double t2 = now();
        if (child == 0) {
            pthread_mutex_init(&lock, 0); pthread_cond_init(&change, 0);
            stop = 0; next_task = 0; stopped = 0;
            for (int i = 0; i < THREADS; i++) if (pthread_create(&thread, 0, run_tasks, 0)) _exit(3);
            if (pthread_create(&thread, 0, fail_waiter, 0)) _exit(4);
            finish();
            while (!waiter.returned) usleep(100);
            _exit(count_wrong(right) ? 1 : waiter.returned == -1 ? 0 : 2);
        }
        total_stop += t1 - t0; total_fork += t2 - t1;
        if (t1 - t0 > most_stop) most_stop = t1 - t0;
        if (t2 - t1 > most_fork) most_fork = t2 - t1;
        pthread_mutex_lock(&lock); stop = 0; next_task = 0; stopped = 0; generation++; pthread_cond_broadcast(&change); pthread_mutex_unlock(&lock);
    }
    finish();
    for (int status; wait(&status) > 0;)
        if (!WIFEXITED(status) || WEXITSTATUS(status)) { bad_copies++; printf("a copy ended with status %x\n", status); }
    if (write(pipe_ends[1], "x", 1) != 1) return 1;
    pthread_join(waiting, 0);
    printf("%d copies, %d of them while tasks computed, %zu MB\n", copies, unfinished, megabytes);
    printf("wrong copies: %d; wrong values in the original: %d; read in the original gave %d\n", bad_copies, count_wrong(right), waiter.returned);
    printf("stop of all threads: mean %.3f ms, most %.3f ms; fork: mean %.3f ms, most %.3f ms\n", total_stop / copies, most_stop, total_fork / copies, most_fork);
    return bad_copies != 0;
}
