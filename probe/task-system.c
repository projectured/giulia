// The tasks of the run process, as the plan "a program has tasks, files and processes" describes them, in C and without the
// compiler. Each task has a stack of its own, and a few threads run many tasks. A thread looks for a stop at a check. One list of
// waits holds each task that waits for a timer, for data of a pipe, for the end of a program or for the change of a file, on the
// functions of Linux. A test runs its tasks on one thread in a fixed order, with a clock of its own. An instance makes a backup
// before a request, and when the request fails, the backup continues all tasks from the time of the copy.
//
// The parts, each a word of the command line:
//   costs   the costs of tasks, locks, channels and programs, the same as probe/task-costs.jl in Julia (measures 1 and 2)
//   stop    the stop of all threads while 4 threads compute, first where Linux puts the threads, then each thread on a processor of
//           its own (measure 3)
//   order   random programs run as tests, 10 times each, the last 5 times while other work takes all processors; the example of
//           section 9; 1,000 tests that sleep 10 s (measure 7); a test that starts a program; a test whose tasks wait for each other;
//           the cost of a check in a test and outside of one, for a check that reads a word and for one that counts down a word
//   backup  an instance with 150 MB and 20 tasks in each state of section 10 fails a request, and its backup continues them (measure 4)
//   all     the four parts, each in a process of its own
// A number after `order` is the count of programs (200), and a number after `backup` is the count of runs (20).
//
// Run: cc -O2 -pthread -fcf-protection=none probe/task-system.c -o /tmp/task-system && /tmp/task-system all
// The switch of a stack is a few instructions of the machine, which the shadow stack of the processor does not allow.
#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <fcntl.h>
#include <linux/futex.h>
#include <poll.h>
#include <pthread.h>
#include <sched.h>
#include <signal.h>
#include <spawn.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/eventfd.h>
#include <sys/inotify.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#ifndef P_PIDFD
#define P_PIDFD 3
#endif

extern char **environ;

enum {
    MOST_WORKERS = 16,
    STACK_SIZE = 4 << 20,          // the addresses that a stack reserves; it takes memory only for the pages that it uses
    PAGE_SIZE = 4096,
    CHECKS_FOR_A_TURN = 10000,     // a task of a test gives way to the next one after this many checks
    SPIN_NANOSECONDS = 30000,      // a thread without a task looks for one this long, and then it sleeps
    BACKUP_WORKERS = 8,
    BACKUP_TASKS = 20,
};
static const int64_t TEST_CLOCK_START = 1767225600LL * 1000000000LL;   // 2026-01-01 00:00:00 UTC, in ns

// The place of a task: the registers that a call keeps, the stack pointer, and the address where the task continues.
// `save_place` gives 0 when it saves, and the value of `jump_to_place` when a jump comes back to the place.
typedef struct { uint64_t rbx, rbp, r12, r13, r14, r15, rsp, rip; } Place;
int save_place(Place *place) __attribute__((returns_twice));
_Noreturn void jump_to_place(const Place *place, int value);
void begin_task(void);
__asm__(".text\n"
        ".globl save_place\n"
        "save_place:\n"
        "    movq %rbx, 0(%rdi)\n"
        "    movq %rbp, 8(%rdi)\n"
        "    movq %r12, 16(%rdi)\n"
        "    movq %r13, 24(%rdi)\n"
        "    movq %r14, 32(%rdi)\n"
        "    movq %r15, 40(%rdi)\n"
        "    leaq 8(%rsp), %rdx\n"
        "    movq %rdx, 48(%rdi)\n"
        "    movq (%rsp), %rdx\n"
        "    movq %rdx, 56(%rdi)\n"
        "    xorl %eax, %eax\n"
        "    ret\n"
        ".globl jump_to_place\n"
        "jump_to_place:\n"
        "    movq 0(%rdi), %rbx\n"
        "    movq 8(%rdi), %rbp\n"
        "    movq 16(%rdi), %r12\n"
        "    movq 24(%rdi), %r13\n"
        "    movq 32(%rdi), %r14\n"
        "    movq 40(%rdi), %r15\n"
        "    movq 48(%rdi), %rsp\n"
        "    movl %esi, %eax\n"
        "    jmpq *56(%rdi)\n"
        ".globl begin_task\n"
        "begin_task:\n"                  // the first place of a task holds the task in rbx
        "    movq %rbx, %rdi\n"
        "    call run_task_body\n"
        "    ud2\n");

typedef struct Task Task;
typedef struct Worker Worker;
typedef void (*TaskBody)(Task *self);
typedef struct { Task *first, *last; } Queue;

enum TaskState { READY, RUNNING, WAITING, DONE };
enum Wait { WAIT_NONE, WAIT_TASK, WAIT_LOCK, WAIT_CHANNEL, WAIT_TIMER, WAIT_DATA, WAIT_FILE, WAIT_PROGRAM };
static const char *const WAIT_NAMES[] = {"nothing", "a task", "a lock", "a channel", "a timer", "data", "a file", "a program"};
enum Exception { NO_EXCEPTION, C_CALL_ENDED, PROGRAM_LOST };
enum After { AFTER_YIELD, AFTER_PARK, AFTER_CHECK, AFTER_END, AFTER_WAIT_FILE, AFTER_FAILURE };
enum Run { RUNS, STOPPED, OUTSIDE };            // OUTSIDE: in a C function or in a wait of the system, so it counts as stopped
enum Mode { BUSY, SPINNING, SLEEPING, POLLING };

struct Task {
    Place place;                // where the task continues
    Place c_place;              // where it continues in a backup when it was inside a C function
    int number, state, home, wait, wait_file, error, in_c, checks, has_continued;
    int64_t wait_until;
    uint64_t timer_order;
    TaskBody body;
    void *argument;
    long value, carried;        // the result, and a value that a channel hands over
    Task *next, *next_of_all, *previous_of_all;
    Queue waiters;              // the tasks that wait for the end of this one
    char *stack;
    Worker *worker;
};

struct Worker {
    Place place;                // the place of the loop of the thread
    int number, after;
    Task *current, *resume;
    char *spare_stack;          // the stack of the last task that ended here
    Queue own;                  // tasks of `@async`, which run only on this thread
    _Atomic int run, mode;
    _Atomic uint32_t bell;
    pthread_t thread;
};

static Worker workers[MOST_WORKERS];
static int worker_count;
static atomic_int big;                       // the lock of the queues, of the lists of waits and of the timers
static Queue shared;                         // tasks of `@spawn`, which each thread can take
static uint32_t pending_bells;               // threads to wake when `big` is free
static int pending_poll_bell;
static atomic_int stop_word, quit_word;      // the word that each check reads
static _Atomic uint32_t stop_bell;
static int poll_list = -1, poll_bell = -1, poller = -1, fd_wait_count;
static int64_t poll_deadline = INT64_MAX;
static Task **timers;
static int timer_count, timer_room;
static uint64_t timer_order_counter;
static Task *all_tasks, *free_tasks;
static int task_counter, live_tasks;
static char **free_stacks;
static int free_stack_count, free_stack_room;
static int test_mode, outside_allowed, test_failed;
static int64_t test_clock;
static uint64_t trace;
static long turn_ends, clock_jumps;
static char test_failure[200];
static int is_backup, continue_target;
static atomic_int continued_count;
static _Atomic int64_t continued_time;

void run_task_body(Task *self);

static _Noreturn void fail(const char *what) {
    fprintf(stderr, "task-system: %s: %s\n", what, strerror(errno));
    _exit(2);
}
static int64_t read_monotonic(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return time.tv_sec * 1000000000LL + time.tv_nsec;
}
static void wait_for_bell(_Atomic uint32_t *bell, uint32_t value) { syscall(SYS_futex, bell, FUTEX_WAIT_PRIVATE, value, NULL, NULL, 0); }
static void ring_bell(_Atomic uint32_t *bell, int count) { syscall(SYS_futex, bell, FUTEX_WAKE_PRIVATE, count, NULL, NULL, 0); }
static uint64_t mix(uint64_t x) {
    x ^= x << 13;
    x ^= x >> 7;
    return x ^ (x << 17);
}
static int compare_doubles(const void *a, const void *b) {
    double difference = *(const double *)a - *(const double *)b;
    return (difference > 0) - (difference < 0);
}

static void push_task(Queue *queue, Task *task) {
    task->next = NULL;
    if (queue->last) queue->last->next = task;
    else __atomic_store_n(&queue->first, task, __ATOMIC_RELEASE);
    queue->last = task;
}
static Task *pop_task(Queue *queue) {
    Task *task = queue->first;
    if (task) {
        __atomic_store_n(&queue->first, task->next, __ATOMIC_RELAXED);
        if (!task->next) queue->last = NULL;
    }
    return task;
}
static int is_queue_empty(Queue *queue) { return __atomic_load_n(&queue->first, __ATOMIC_RELAXED) == NULL; }

// `big` is a lock that spins. A thread that must wake another one notes it, and wakes it after it gave the lock back.
static void take_big(void) {
    while (atomic_exchange_explicit(&big, 1, memory_order_acquire))
        while (atomic_load_explicit(&big, memory_order_relaxed)) __builtin_ia32_pause();
}
static void give_big(void) {
    uint32_t bells = pending_bells;
    int has_poll_bell = pending_poll_bell;
    pending_bells = 0;
    pending_poll_bell = 0;
    atomic_store_explicit(&big, 0, memory_order_release);
    for (; bells; bells &= bells - 1) ring_bell(&workers[__builtin_ctz(bells)].bell, 1);
    uint64_t one = 1;
    if (has_poll_bell && write(poll_bell, &one, sizeof one) < 0 && errno != EAGAIN) fail("write of the bell of the list of waits");
}

static void wake_worker_locked(Worker *worker) {
    int mode = atomic_load(&worker->mode);
    if (mode == SLEEPING) {
        atomic_store(&worker->mode, SPINNING);
        atomic_fetch_add(&worker->bell, 1);
        pending_bells |= 1u << worker->number;
    } else if (mode == POLLING) pending_poll_bell = 1;
}
static void wake_some_worker_locked(void) {
    for (int index = 0; index < worker_count; index++)
        if (atomic_load(&workers[index].mode) == SPINNING) return;
    for (int index = 0; index < worker_count; index++)
        if (atomic_load(&workers[index].mode) == SLEEPING) {
            wake_worker_locked(&workers[index]);
            return;
        }
    if (poller >= 0) pending_poll_bell = 1;
}
// A new wait for the outside needs a thread in the list of waits, or an earlier end of its wait.
static void wake_poller_locked(int64_t deadline) {
    if (test_mode) return;
    if (poller >= 0) {
        if (deadline < poll_deadline) pending_poll_bell = 1;
        return;
    }
    for (int index = 0; index < worker_count; index++)
        if (atomic_load(&workers[index].mode) == SLEEPING) {
            wake_worker_locked(&workers[index]);
            return;
        }
}
static void make_ready_locked(Task *task) {
    task->wait = WAIT_NONE;
    __atomic_store_n(&task->state, READY, __ATOMIC_RELAXED);
    if (test_mode) push_task(&workers[0].own, task);
    else if (task->home >= 0) {
        push_task(&workers[task->home].own, task);
        wake_worker_locked(&workers[task->home]);
    } else {
        push_task(&shared, task);
        wake_some_worker_locked();
    }
}

// The timers are a heap, ordered by the time of their end, and then by the order in which the tasks asked for them.
static int is_timer_before(const Task *a, const Task *b) {
    return a->wait_until < b->wait_until || (a->wait_until == b->wait_until && a->timer_order < b->timer_order);
}
static void push_timer_locked(Task *task) {
    if (timer_count == timer_room) {
        timer_room = timer_room ? 2 * timer_room : 64;
        if (!(timers = realloc(timers, timer_room * sizeof *timers))) fail("realloc of the timers");
    }
    int index = timer_count++;
    for (; index > 0 && is_timer_before(task, timers[(index - 1) / 2]); index = (index - 1) / 2) timers[index] = timers[(index - 1) / 2];
    timers[index] = task;
}
static Task *pop_timer_locked(void) {
    Task *first = timers[0], *last = timers[--timer_count];
    int index = 0;
    for (;;) {
        int child = 2 * index + 1;
        if (child >= timer_count) break;
        if (child + 1 < timer_count && is_timer_before(timers[child + 1], timers[child])) child++;
        if (!is_timer_before(timers[child], last)) break;
        timers[index] = timers[child];
        index = child;
    }
    if (timer_count) timers[index] = last;
    return first;
}
static void release_due_timers_locked(int64_t now) {
    while (timer_count && timers[0]->wait_until <= now) make_ready_locked(pop_timer_locked());
}

// The stop of all threads. A thread that runs stops at its next check; a thread in C or in a wait of the system counts as stopped,
// and when it comes back while a stop lasts, it waits and touches nothing.
static void wait_while_stopped(void) {
    for (int round = 0; round < 4096; round++) {
        if (!atomic_load_explicit(&stop_word, memory_order_acquire)) return;
        __builtin_ia32_pause();
    }
    for (;;) {
        uint32_t bell = atomic_load(&stop_bell);
        if (!atomic_load(&stop_word)) return;
        wait_for_bell(&stop_bell, bell);
    }
}
static void stop_here(Worker *worker) {
    while (atomic_load(&stop_word)) {
        atomic_store(&worker->run, STOPPED);
        wait_while_stopped();
        atomic_store(&worker->run, RUNS);
    }
}
static void enter_outside(Worker *worker) {
    if (!test_mode) atomic_store(&worker->run, OUTSIDE);
}
static void leave_outside(Worker *worker) {
    if (test_mode) return;
    for (;;) {
        atomic_store(&worker->run, RUNS);
        if (!atomic_load(&stop_word)) return;
        atomic_store(&worker->run, OUTSIDE);
        wait_while_stopped();
    }
}
// The second form of the check counts down a word of the thread. A stop then writes 0 into the word of each thread that runs, again
// and again until the thread stops, because the thread can write over it once.
static int checks_count_down;
static __thread long thread_countdown = LONG_MAX / 2;
static long *countdown_words[MOST_WORKERS];
static void stop_all_threads(void) {
    atomic_store(&stop_word, 1);
    for (int index = 0; index < worker_count; index++)
        while (atomic_load(&workers[index].run) == RUNS) {
            if (checks_count_down) __atomic_store_n(countdown_words[index], 0, __ATOMIC_RELEASE);
            __builtin_ia32_pause();
        }
}
static void resume_all_threads(void) {
    atomic_store(&stop_word, 0);
    atomic_fetch_add(&stop_bell, 1);
    ring_bell(&stop_bell, INT32_MAX);
}

static void switch_to_loop(Task *self, int after) {
    Worker *worker = self->worker;
    worker->after = after;
    if (save_place(&self->place) == 0) jump_to_place(&worker->place, 1);
}
static void yield_task(Task *self) { switch_to_loop(self, AFTER_YIELD); }
static void park_locked(Task *self, int wait) {     // the loop gives `big` back after the place of the task is saved
    self->wait = wait;
    __atomic_store_n(&self->state, WAITING, __ATOMIC_RELAXED);
    switch_to_loop(self, AFTER_PARK);
}

// A check reads one word. The word is not 0 while a stop lasts, and during the whole run of a test, where each check counts.
static __attribute__((noinline)) void arrive_at_check(Task *self) {
    if (!test_mode) switch_to_loop(self, AFTER_CHECK);
    else if (++self->checks >= CHECKS_FOR_A_TURN) {
        turn_ends++;
        switch_to_loop(self, AFTER_YIELD);
    }
}
static inline void check(Task *self) {
    if (__builtin_expect(atomic_load_explicit(&stop_word, memory_order_relaxed), 0)) arrive_at_check(self);
}
static __attribute__((noinline)) void arrive_at_counted_check(Task *self) {
    __atomic_store_n(&thread_countdown, LONG_MAX / 2, __ATOMIC_RELAXED);
    if (atomic_load(&stop_word)) switch_to_loop(self, AFTER_CHECK);
}
static inline void count_down_check(Task *self) {
    long rest = __atomic_load_n(&thread_countdown, __ATOMIC_ACQUIRE) - 1;
    __atomic_store_n(&thread_countdown, rest, __ATOMIC_RELAXED);
    if (__builtin_expect(rest < 0, 0)) arrive_at_counted_check(self);
}

static void note_continued(Task *task) {
    task->has_continued = 1;
    if (atomic_fetch_add(&continued_count, 1) + 1 == continue_target) atomic_store(&continued_time, read_monotonic());
}

static char *make_stack(void) {
    char *stack = mmap(NULL, STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_STACK, -1, 0);
    if (stack == MAP_FAILED) fail("mmap of a stack");
    if (mprotect(stack, PAGE_SIZE, PROT_NONE)) fail("mprotect of the end of a stack");   // a full stack ends in a fault
    return stack;
}
static void put_stack_locked(char *stack) {
    if (free_stack_count == free_stack_room) {
        free_stack_room = free_stack_room ? 2 * free_stack_room : 256;
        if (!(free_stacks = realloc(free_stacks, free_stack_room * sizeof *free_stacks))) fail("realloc of the stacks");
    }
    free_stacks[free_stack_count++] = stack;
}

// A task gets its stack when it runs for the first time: the stack of the last task that ended on the thread, or one of the pool.
static void give_stack(Worker *worker, Task *task) {
    char *stack = worker->spare_stack;
    worker->spare_stack = NULL;
    if (!stack) {
        take_big();
        stack = free_stack_count ? free_stacks[--free_stack_count] : NULL;
        give_big();
        if (!stack) stack = make_stack();
    }
    task->stack = stack;
    task->place.rsp = (uint64_t)(stack + STACK_SIZE);
}

// Make a task and put it into the line. `home` is the thread of a task of `@async`, or -1 for a task of `@spawn`.
static Task *make_task(TaskBody body, void *argument, int home) {
    take_big();
    Task *task = free_tasks;
    if (task) free_tasks = task->next;
    give_big();
    if (!task && !(task = malloc(sizeof *task))) fail("malloc of a task");
    memset(task, 0, sizeof *task);
    task->body = body;
    task->argument = argument;
    task->home = home;
    task->place.rip = (uint64_t)begin_task;
    task->place.rbx = (uint64_t)task;
    take_big();
    task->number = ++task_counter;
    live_tasks++;
    task->next_of_all = all_tasks;
    if (all_tasks) all_tasks->previous_of_all = task;
    all_tasks = task;
    make_ready_locked(task);
    give_big();
    return task;
}
static void forget_task(Task *task) {     // after its end, when nobody looks at it any more
    take_big();
    if (task->previous_of_all) task->previous_of_all->next_of_all = task->next_of_all;
    else all_tasks = task->next_of_all;
    if (task->next_of_all) task->next_of_all->previous_of_all = task->previous_of_all;
    task->next = free_tasks;
    free_tasks = task;
    give_big();
}
static int is_task_done(Task *task) { return __atomic_load_n(&task->state, __ATOMIC_ACQUIRE) == DONE; }

void run_task_body(Task *self) {
    check(self);
    self->body(self);
    take_big();
    __atomic_store_n(&self->state, DONE, __ATOMIC_RELEASE);
    live_tasks--;
    for (Task *waiter; (waiter = pop_task(&self->waiters));) make_ready_locked(waiter);
    switch_to_loop(self, AFTER_END);
    __builtin_unreachable();
}
static long wait_task(Task *self, Task *other) {
    take_big();
    if (other->state != DONE) {
        push_task(&other->waiters, self);
        park_locked(self, WAIT_TASK);
    } else give_big();
    return other->value;
}

static void run_task(Worker *worker, Task *next) {
    worker->current = next;
    next->worker = worker;
    __atomic_store_n(&next->state, RUNNING, __ATOMIC_RELAXED);
    next->checks = 0;
    if (is_backup && !next->has_continued) note_continued(next);
    if (!next->stack) give_stack(worker, next);
    if (save_place(&worker->place) == 0) jump_to_place(&next->place, 1);
    Task *task = worker->current;      // the task that came back to the loop
    worker->current = NULL;
    if (test_mode) trace = (trace ^ (uint64_t)(task->number * 8 + worker->after)) * 0x100000001b3ULL;
    switch (worker->after) {
    case AFTER_YIELD:
        take_big();
        make_ready_locked(task);
        give_big();
        break;
    case AFTER_PARK:
        give_big();
        break;
    case AFTER_CHECK:
        worker->resume = task;
        break;
    case AFTER_END:
        if (worker->spare_stack) put_stack_locked(task->stack);
        else worker->spare_stack = task->stack;
        task->stack = NULL;
        give_big();
        break;
    case AFTER_WAIT_FILE: {
        struct epoll_event event = {.events = EPOLLIN | EPOLLONESHOT, .data.ptr = task};
        int file = task->wait_file;
        take_big();
        fd_wait_count++;
        wake_poller_locked(INT64_MAX);
        give_big();
        if (epoll_ctl(poll_list, EPOLL_CTL_ADD, file, &event)) fail("epoll_ctl of a wait");
        break;
    }
    case AFTER_FAILURE:
        break;
    }
}

static Task *find_task(Worker *worker) {
    Task *task = worker->resume;
    if (task) {
        worker->resume = NULL;
        return task;
    }
    if (is_queue_empty(&worker->own) && is_queue_empty(&shared)) return NULL;
    take_big();
    task = pop_task(&worker->own);
    if (!task) task = pop_task(&shared);
    if (task) atomic_store(&worker->mode, BUSY);
    give_big();
    return task;
}
static int has_task(Worker *worker) { return !is_queue_empty(&worker->own) || !is_queue_empty(&shared); }

// The thread waits in the list of waits for the outside. It enters with `big`, and gives it back.
static void poll_outside(Worker *worker) {
    poller = worker->number;
    atomic_store(&worker->mode, POLLING);
    int64_t deadline = timer_count ? timers[0]->wait_until : INT64_MAX;
    poll_deadline = deadline;
    give_big();
    struct timespec limit, *limit_pointer = NULL;
    if (deadline != INT64_MAX) {
        int64_t rest = deadline - read_monotonic();
        if (rest < 0) rest = 0;
        limit = (struct timespec){rest / 1000000000, rest % 1000000000};
        limit_pointer = &limit;
    }
    struct epoll_event events[64];
    enter_outside(worker);
    int count = epoll_pwait2(poll_list, events, 64, limit_pointer, NULL);
    leave_outside(worker);
    if (count < 0) {
        if (errno != EINTR) fail("epoll_pwait2");
        count = 0;
    }
    for (int index = 0; index < count; index++) {
        Task *task = events[index].data.ptr;
        uint64_t rings;
        if (!task) {
            if (read(poll_bell, &rings, sizeof rings) < 0 && errno != EAGAIN) fail("read of the bell of the list of waits");
        } else if (epoll_ctl(poll_list, EPOLL_CTL_DEL, task->wait_file, NULL)) fail("epoll_ctl of the end of a wait");
    }
    take_big();
    for (int index = 0; index < count; index++) {
        Task *task = events[index].data.ptr;
        if (task) {
            fd_wait_count--;
            make_ready_locked(task);
        }
    }
    release_due_timers_locked(read_monotonic());
    poller = -1;
    poll_deadline = INT64_MAX;
    atomic_store(&worker->mode, SPINNING);
    give_big();
}

static void wait_for_task(Worker *worker) {
    atomic_store(&worker->mode, SPINNING);
    int64_t end = read_monotonic() + SPIN_NANOSECONDS;
    do {
        for (int round = 0; round < 64; round++) {
            if (has_task(worker) || atomic_load_explicit(&stop_word, memory_order_relaxed) ||
                atomic_load_explicit(&quit_word, memory_order_relaxed))
                return;
            __builtin_ia32_pause();
        }
    } while (read_monotonic() < end);
    take_big();
    if (has_task(worker) || atomic_load(&stop_word) || atomic_load(&quit_word)) {
        give_big();
        return;
    }
    if (poller < 0 && (timer_count || fd_wait_count)) {
        poll_outside(worker);
        return;
    }
    atomic_store(&worker->mode, SLEEPING);
    uint32_t bell = atomic_load(&worker->bell);
    give_big();
    enter_outside(worker);
    wait_for_bell(&worker->bell, bell);
    leave_outside(worker);
    atomic_store(&worker->mode, SPINNING);
}

static void *run_worker(void *argument) {
    Worker *worker = argument;
    countdown_words[worker->number] = &thread_countdown;
    for (;;) {
        if (atomic_load_explicit(&stop_word, memory_order_relaxed)) stop_here(worker);
        if (atomic_load_explicit(&quit_word, memory_order_relaxed)) return NULL;
        Task *task = find_task(worker);
        if (task) run_task(worker, task);
        else wait_for_task(worker);
    }
}
static void prepare_workers(int count) {
    worker_count = count;
    for (int index = 0; index < count; index++) workers[index].number = index;
}
static void start_worker_threads(void) {
    for (int index = 0; index < worker_count; index++)
        if ((errno = pthread_create(&workers[index].thread, NULL, run_worker, &workers[index]))) fail("pthread_create");
}
static void make_poll_list(void) {
    if ((poll_list = epoll_create1(EPOLL_CLOEXEC)) < 0) fail("epoll_create1");
    if ((poll_bell = eventfd(0, EFD_CLOEXEC | EFD_NONBLOCK)) < 0) fail("eventfd");
    struct epoll_event event = {.events = EPOLLIN, .data.ptr = NULL};
    if (epoll_ctl(poll_list, EPOLL_CTL_ADD, poll_bell, &event)) fail("epoll_ctl of the bell");
}

// A lock: 0 free, 1 taken, 2 taken while a task can wait for it.
typedef struct { _Atomic int word; Queue waiters; } Lock;
static void take_lock(Task *self, Lock *lock) {
    int expected = 0;
    if (atomic_compare_exchange_strong(&lock->word, &expected, 1)) return;
    while (atomic_exchange(&lock->word, 2) != 0) {
        take_big();
        if (atomic_load(&lock->word) == 2) {
            push_task(&lock->waiters, self);
            park_locked(self, WAIT_LOCK);
        } else give_big();
    }
}
static void give_lock(Lock *lock) {
    if (atomic_exchange(&lock->word, 0) != 2) return;
    take_big();
    Task *waiter = pop_task(&lock->waiters);
    if (waiter) make_ready_locked(waiter);
    give_big();
}

// A channel with room for `capacity` values; with no room, `put_value` waits for a task that takes the value.
typedef struct { long *values; int capacity, count, first; Queue takers, putters; } Channel;
static void put_value(Task *self, Channel *channel, long value) {
    take_big();
    Task *taker = pop_task(&channel->takers);
    if (taker) {
        taker->carried = value;
        make_ready_locked(taker);
        give_big();
        return;
    }
    if (channel->count < channel->capacity) {
        channel->values[(channel->first + channel->count++) % channel->capacity] = value;
        give_big();
        return;
    }
    self->carried = value;
    push_task(&channel->putters, self);
    park_locked(self, WAIT_CHANNEL);
}
static long take_value(Task *self, Channel *channel) {
    take_big();
    if (channel->count) {
        long value = channel->values[channel->first];
        channel->first = (channel->first + 1) % channel->capacity;
        channel->count--;
        Task *putter = pop_task(&channel->putters);
        if (putter) {
            channel->values[(channel->first + channel->count++) % channel->capacity] = putter->carried;
            make_ready_locked(putter);
        }
        give_big();
        return value;
    }
    Task *putter = pop_task(&channel->putters);
    if (putter) {
        long value = putter->carried;
        make_ready_locked(putter);
        give_big();
        return value;
    }
    push_task(&channel->takers, self);
    park_locked(self, WAIT_CHANNEL);
    return self->carried;
}

// The clock: the clock of the test, which moves by 1 µs at each read, or the real one.
static int64_t read_clock(void) {
    if (test_mode && !outside_allowed) return test_clock += 1000;
    struct timespec time;
    clock_gettime(CLOCK_REALTIME, &time);
    return time.tv_sec * 1000000000LL + time.tv_nsec;
}
static void sleep_until(Task *self, int64_t deadline) {
    take_big();
    self->wait_until = deadline;
    self->timer_order = timer_order_counter++;
    push_timer_locked(self);
    wake_poller_locked(deadline);
    park_locked(self, WAIT_TIMER);
}
static void sleep_seconds(Task *self, double seconds) {
    int64_t now = test_mode && !outside_allowed ? read_clock() : read_monotonic();
    sleep_until(self, now + (int64_t)(seconds * 1e9));
}

// The end of a test that used the outside without a declaration. Nobody continues the task.
static _Noreturn void fail_test(Task *self, const char *use, const char *function) {
    test_failed = 1;
    snprintf(test_failure, sizeof test_failure, "{\"use\": \"%s\", \"function\": \"%s\"}", use, function);
    switch_to_loop(self, AFTER_FAILURE);
    __builtin_unreachable();
}

static void wait_for_file(Task *self, int file, int kind) {
    self->wait_file = file;
    self->wait = kind;
    __atomic_store_n(&self->state, WAITING, __ATOMIC_RELAXED);
    switch_to_loop(self, AFTER_WAIT_FILE);
}
// A read of a file that does not wait: when it has no data, the task waits in the list.
static long read_data(Task *self, int file, void *buffer, size_t size, int kind) {
    for (;;) {
        long count = read(file, buffer, size);
        if (count >= 0 || errno != EAGAIN) return count;
        wait_for_file(self, file, kind);
        if (self->error) return -1;
    }
}
// A C function that can wait for long holds its thread, which counts as stopped. A backup continues the task after the call, with
// an exception.
static long read_in_c(Task *self, int file, void *buffer, size_t size) {
    if (save_place(&self->c_place)) return -1;
    Worker *worker = self->worker;
    self->in_c = 1;
    enter_outside(worker);
    long count = read(file, buffer, size);
    leave_outside(worker);
    self->in_c = 0;
    return count;
}
static int start_program(Task *self, char *const arguments[], int output, const char *function) {
    if (test_mode && !outside_allowed) {
        char use[160];
        snprintf(use, sizeof use, "starts the program %s", arguments[0]);
        fail_test(self, use, function);
    }
    posix_spawn_file_actions_t actions;
    posix_spawn_file_actions_init(&actions);
    if (output >= 0) posix_spawn_file_actions_adddup2(&actions, output, 1);
    pid_t process;
    int error = posix_spawn(&process, arguments[0], &actions, NULL, arguments, environ);
    posix_spawn_file_actions_destroy(&actions);
    if (error) {
        errno = error;
        fail("posix_spawn");
    }
    int file = (int)syscall(SYS_pidfd_open, process, 0);
    if (file < 0) fail("pidfd_open");
    return file;
}
static int wait_for_program(Task *self, int file) {
    wait_for_file(self, file, WAIT_PROGRAM);
    if (self->error) {
        close(file);
        return -1;
    }
    siginfo_t information;
    if (waitid(P_PIDFD, file, &information, WEXITED)) fail("waitid");
    close(file);
    return information.si_status;
}

// ---- A test: one thread, a fixed order, the clock of the test ----

enum Outcome { TEST_DONE, TEST_STOPPED, TEST_FAILED };
static const char *const OUTCOME_NAMES[] = {"done", "stopped", "failed"};
typedef struct {
    int outcome;
    long value, turn_ends, clock_jumps;
    uint64_t trace;
    int64_t clock;
    char text[400];
} TestResult;

static void run_test_loop(Worker *worker) {
    for (;;) {
        Task *task = pop_task(&worker->own);
        if (task) {
            run_task(worker, task);
            if (test_failed) return;
            continue;
        }
        if (outside_allowed) {
            if (!timer_count && !fd_wait_count) return;
            take_big();
            poll_outside(worker);
            continue;
        }
        if (!timer_count) return;     // each task ended, or each one waits for another
        if (timers[0]->wait_until > test_clock) {
            test_clock = timers[0]->wait_until;
            clock_jumps++;
        }
        take_big();
        release_due_timers_locked(test_clock);
        give_big();
    }
}
static void describe_waiting_tasks(char *text, size_t size) {
    size_t used = 0;
    for (int number = 1; number <= task_counter; number++)
        for (Task *task = all_tasks; task; task = task->next_of_all)
            if (task->number == number && task->state != DONE && used < size)
                used += snprintf(text + used, size - used, "%stask %d waits for %s", used ? "; " : "", number, WAIT_NAMES[task->wait]);
}
static void clean_test(void) {
    while (all_tasks) {
        Task *task = all_tasks;
        all_tasks = task->next_of_all;
        if (task->stack) put_stack_locked(task->stack);
        task->next = free_tasks;
        free_tasks = task;
    }
    live_tasks = timer_count = fd_wait_count = 0;
    workers[0].own = (Queue){NULL, NULL};
    workers[0].current = workers[0].resume = NULL;
}
static void run_test(TaskBody body, void *argument, int allow, TestResult *result) {
    test_mode = 1;
    outside_allowed = allow;
    test_failed = 0;
    test_clock = TEST_CLOCK_START;
    trace = 0xcbf29ce484222325ULL;
    turn_ends = clock_jumps = 0;
    task_counter = 0;
    timer_order_counter = 0;
    prepare_workers(1);
    atomic_store(&stop_word, 1);
    Task *root = make_task(body, argument, 0);
    run_test_loop(&workers[0]);
    memset(result, 0, sizeof *result);
    result->outcome = test_failed ? TEST_FAILED : live_tasks ? TEST_STOPPED : TEST_DONE;
    result->value = root->value;
    result->trace = trace;
    result->clock = test_clock - TEST_CLOCK_START;
    result->turn_ends = turn_ends;
    result->clock_jumps = clock_jumps;
    if (test_failed) snprintf(result->text, sizeof result->text, "%s", test_failure);
    else if (live_tasks) describe_waiting_tasks(result->text, sizeof result->text);
    clean_test();
    atomic_store(&stop_word, 0);
    test_mode = outside_allowed = 0;
}

// ---- Part `costs` ----

typedef void (*Work)(Task *self, long count);
static atomic_int part_done;
static long tasks_on_another_thread;
static Lock cost_lock;
static long cost_count;
static Channel there, back, buffer;
static char *true_arguments[] = {"/usr/bin/true", NULL};
static char *echo_arguments[] = {"/usr/bin/echo", "a", NULL};

static void do_nothing(Task *self) { (void)self; }
static void note_thread(Task *self) { self->value = self->worker->number; }
static void repeat_async(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        Task *task = make_task(do_nothing, NULL, self->worker->number);
        wait_task(self, task);
        forget_task(task);
    }
}
static void repeat_spawn(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        Task *task = make_task(note_thread, NULL, -1);
        tasks_on_another_thread += wait_task(self, task) != self->worker->number;
        forget_task(task);
    }
}
static void repeat_on_another_thread(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        Task *task = make_task(do_nothing, NULL, 1);
        wait_task(self, task);
        forget_task(task);
    }
}
static void start_many(Task *self, long count) {
    Task **tasks = malloc(count * sizeof *tasks);
    for (long index = 0; index < count; index++) tasks[index] = make_task(do_nothing, NULL, -1);
    for (long index = 0; index < count; index++) wait_task(self, tasks[index]);
    for (long index = 0; index < count; index++) forget_task(tasks[index]);
    free(tasks);
}
static void answer_values(Task *self) {
    for (long index = 0; index < (long)self->argument; index++) put_value(self, &back, take_value(self, &there));
}
static void switch_tasks(Task *self, long count) {
    Task *other = make_task(answer_values, (void *)count, self->worker->number);
    for (long index = 0; index < count; index++) {
        put_value(self, &there, index);
        take_value(self, &back);
    }
    wait_task(self, other);
    forget_task(other);
}
static void use_lock(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        take_lock(self, &cost_lock);
        cost_count++;
        give_lock(&cost_lock);
    }
}
static void use_channel(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        put_value(self, &buffer, index);
        take_value(self, &buffer);
    }
}
static void sleep_shortly(Task *self, long count) {
    for (long index = 0; index < count; index++) sleep_seconds(self, 0.001);
}
static void run_program(Task *self, long count) {
    for (long index = 0; index < count; index++)
        if (wait_for_program(self, start_program(self, true_arguments, -1, "run_program")) != 0) fail("a run of true");
}
static void run_program_without_tasks(Task *self, long count) {     // the same with only the functions of Linux, which hold the thread
    (void)self;
    for (long index = 0; index < count; index++) {
        pid_t process;
        int status;
        if (posix_spawn(&process, true_arguments[0], NULL, NULL, true_arguments, environ) || waitpid(process, &status, 0) != process)
            fail("a run of true");
    }
}
static void read_program(Task *self, long count) {
    for (long index = 0; index < count; index++) {
        int ends[2];
        if (pipe2(ends, O_CLOEXEC) || fcntl(ends[0], F_SETFL, O_NONBLOCK)) fail("pipe2");
        int program = start_program(self, echo_arguments, ends[1], "read_program");
        close(ends[1]);
        char text[64];
        long size = 0, count_read;
        while ((count_read = read_data(self, ends[0], text + size, sizeof text - size, WAIT_DATA)) > 0) size += count_read;
        close(ends[0]);
        if (wait_for_program(self, program) != 0 || size != 2) fail("a run of echo");
    }
}
static void show_cost(Task *self, const char *name, Work work, long count, const char *limit) {
    work(self, count);
    double times[9];
    for (int round = 0; round < 9; round++) {
        int64_t start = read_monotonic();
        work(self, count);
        times[round] = (double)(read_monotonic() - start) / count;
    }
    qsort(times, 9, sizeof *times, compare_doubles);
    printf("%-58s %10.0f %10.0f %10s\n", name, times[4], times[0], limit);
}
static void measure_costs(Task *self) {
    printf("costs, 4 threads, ns for each, the median and the least of 9 rounds after one more\n");
    printf("%-58s %10s %10s %10s\n", "", "median", "least", "limit");
    show_cost(self, "start `@async` and wait for it", repeat_async, 10000, "480");
    show_cost(self, "start `@spawn` and wait for it", repeat_spawn, 10000, "1,500");
    printf("    %.0f %% of these tasks ran on another thread\n", 100.0 * tasks_on_another_thread / (10 * 10000));
    show_cost(self, "start a task on a given other thread and wait for it", repeat_on_another_thread, 10000, "1,500");
    show_cost(self, "start 10,000 tasks, then wait for all", start_many, 10000, "");
    show_cost(self, "a value to another task of the same thread and back", switch_tasks, 10000, "1,400");
    show_cost(self, "take a free lock and give it back", use_lock, 1000000, "12");
    show_cost(self, "put a value into a channel with room and take it", use_channel, 1000000, "");
    show_cost(self, "`sleep(0.001)`", sleep_shortly, 100, "");
    show_cost(self, "run a program that does nothing", run_program, 50, "190,000");
    show_cost(self, "    the same with `posix_spawn` and `waitpid` on the thread", run_program_without_tasks, 50, "");
    show_cost(self, "run a program and read its text", read_program, 50, "");
    atomic_store(&part_done, 1);
}
static void run_costs_part(void) {
    make_poll_list();
    prepare_workers(4);
    buffer.capacity = 1024;
    buffer.values = calloc(buffer.capacity, sizeof *buffer.values);
    make_task(measure_costs, NULL, 0);
    start_worker_threads();
    while (!atomic_load(&part_done)) usleep(1000);
}

// ---- Part `stop` ----

static atomic_int quit_tasks;
static void compute_until_quit(Task *self) {
    uint64_t x = self->number + 1;
    for (long pass = 0;; pass++) {
        if ((pass & 1023) == 0) {
            if (checks_count_down) count_down_check(self);
            else check(self);
            if (atomic_load_explicit(&quit_tasks, memory_order_relaxed)) break;
        }
        x = mix(x);
    }
    self->value = (long)x;
}
// Fix each thread that computes, and the thread that stops them, on a processor of its own.
static void fix_threads_on_processors(void) {
    cpu_set_t allowed, one;
    if (sched_getaffinity(0, sizeof allowed, &allowed)) fail("sched_getaffinity");
    int processors[CPU_SETSIZE], count = 0;
    for (int processor = 0; processor < CPU_SETSIZE; processor++)
        if (CPU_ISSET(processor, &allowed)) processors[count++] = processor;
    if (count < worker_count + 1) printf("    only %d processors for %d threads\n", count, worker_count + 1);
    for (int index = 0; index <= worker_count; index++) {
        CPU_ZERO(&one);
        CPU_SET(processors[index % count], &one);
        pthread_t thread = index < worker_count ? workers[index].thread : pthread_self();
        if ((errno = pthread_setaffinity_np(thread, sizeof one, &one))) fail("pthread_setaffinity_np");
    }
}
static void measure_stops(const char *placement) {
    enum { STOPS = 1000 };
    static double times[STOPS];
    int late = 0;
    usleep(50000);
    for (int index = 0; index < STOPS; index++) {
        usleep(1000);
        int64_t start = read_monotonic();
        stop_all_threads();
        times[index] = (read_monotonic() - start) / 1e3;
        resume_all_threads();
        late += times[index] > 1000;
    }
    qsort(times, STOPS, sizeof *times, compare_doubles);
    printf("    %s: median %.1f µs, 99 %% below %.1f µs, most %.1f µs; %d stops longer than the limit of 1 ms\n", placement,
           times[STOPS / 2], times[STOPS * 99 / 100], times[STOPS - 1], late);
}
static void run_stop_part(void) {
    enum { THREADS = 4 };
    make_poll_list();
    prepare_workers(THREADS);
    for (int index = 0; index < THREADS; index++) make_task(compute_until_quit, NULL, index);
    start_worker_threads();
    printf("stop of all threads, %d threads that compute with a check after each 1,024 passes, 1,000 stops, 1 ms apart\n", THREADS);
    measure_stops("the threads where Linux puts them");
    fix_threads_on_processors();
    measure_stops("each thread on a processor of its own");
    checks_count_down = 1;
    measure_stops("the same with a check that counts down a word of the thread");
    atomic_store(&quit_tasks, 1);
}

// ---- Part `order` ----

enum StepKind { CALLS, COMPUTE_PASSES, TAKE_LOCK, GIVE_LOCK, PUT, TAKE, SLEEP_MILLISECONDS, YIELD, SPAWN, WAIT_CHILD, READ_CLOCK };
enum { MOST_STEPS = 64, MOST_SCRIPTS = 16, CHANNEL_ROOM = 64 };
typedef struct { int kind, number; } Step;
typedef struct { Step steps[MOST_STEPS]; int count; } Script;
typedef struct Program Program;
typedef struct { Program *program; int script; } ScriptRun;
struct Program {
    Script scripts[MOST_SCRIPTS];
    int task_count, script_count, capacities[2];
    Lock locks[2];
    Channel channels[2];
    long values[2][CHANNEL_ROOM], sums[MOST_SCRIPTS];
    ScriptRun runs[MOST_SCRIPTS];
};
static uint64_t random_state;
static uint64_t make_random(void) {
    uint64_t z = (random_state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}
static int pick(int below) { return (int)(make_random() % (uint64_t)below); }

static void make_script(Program *program, int index, int can_spawn, int can_take) {
    Script *script = &program->scripts[index];
    int held[2] = {0, 0}, order[2], held_count = 0, length = 5 + pick(20);
    while (script->count < length) {
        Step step = {0, 0};
        int choice = pick(100);
        if (choice < 15) step = (Step){CALLS, pick(4) == 0 ? 5000 + pick(30000) : pick(200)};
        else if (choice < 25) step = (Step){COMPUTE_PASSES, pick(100000)};
        else if (choice < 33) {
            int lock = pick(2);
            if (held[lock]) continue;
            held[lock] = 1;
            order[held_count++] = lock;
            step = (Step){TAKE_LOCK, lock};
        } else if (choice < 40) {
            if (!held_count) continue;
            int lock = order[--held_count];
            held[lock] = 0;
            step = (Step){GIVE_LOCK, lock};
        } else if (choice < 53) step = (Step){PUT, pick(2)};
        else if (choice < 64) step = (Step){can_take ? TAKE : PUT, pick(2)};
        else if (choice < 76) step = (Step){SLEEP_MILLISECONDS, pick(20000)};
        else if (choice < 84) step = (Step){YIELD, 0};
        else if (choice < 90) step = (Step){READ_CLOCK, 0};
        else if (choice < 95 && can_spawn && program->script_count < MOST_SCRIPTS) {
            int child = program->script_count++;
            make_script(program, child, 0, can_take);
            step = (Step){SPAWN, child};
        } else if (can_spawn) step = (Step){WAIT_CHILD, 0};
        else continue;
        script->steps[script->count++] = step;
    }
    while (held_count) script->steps[script->count++] = (Step){GIVE_LOCK, order[--held_count]};
}
// One more task puts and takes values so that each channel gets as many values as its tasks take, in a random order.
static void balance_channels(Program *program) {
    int balance[2] = {0, 0};
    for (int index = 0; index < program->script_count; index++)
        for (int step = 0; step < program->scripts[index].count; step++) {
            Step *each = &program->scripts[index].steps[step];
            if (each->kind == PUT) balance[each->number]++;
            if (each->kind == TAKE) balance[each->number]--;
        }
    Script *script = &program->scripts[program->script_count];
    for (int channel = 0; channel < 2; channel++)
        for (; balance[channel] && script->count < MOST_STEPS; balance[channel] += balance[channel] > 0 ? -1 : 1) {
            int place = pick(script->count + 1);
            memmove(&script->steps[place + 1], &script->steps[place], (script->count++ - place) * sizeof *script->steps);
            script->steps[place] = (Step){balance[channel] > 0 ? TAKE : PUT, channel};
        }
    if (!script->count) return;
    // The task of the balance runs as one of the first tasks; the spawned scripts move one place behind it.
    Script balanced = *script;
    memmove(&program->scripts[program->task_count + 1], &program->scripts[program->task_count],
            (program->script_count - program->task_count) * sizeof *script);
    program->scripts[program->task_count] = balanced;
    for (int index = 0; index <= program->script_count; index++)
        for (int step = 0; step < program->scripts[index].count; step++)
            if (program->scripts[index].steps[step].kind == SPAWN) program->scripts[index].steps[step].number++;
    program->task_count++;
    program->script_count++;
}
static void make_program(Program *program, uint64_t seed) {
    random_state = seed;
    memset(program, 0, sizeof *program);
    program->task_count = program->script_count = 2 + pick(4);
    // Half of the programs only put into channels with room for all values, and the task of the balance takes them.
    int can_take = pick(2);
    program->capacities[0] = can_take ? pick(3) : CHANNEL_ROOM;
    program->capacities[1] = can_take ? pick(3) : CHANNEL_ROOM;
    for (int index = 0; index < program->task_count; index++) make_script(program, index, 1, can_take);
    if (program->script_count < MOST_SCRIPTS) balance_channels(program);
}
static void prepare_program(Program *program, const Program *pattern) {
    memcpy(program, pattern, sizeof *program);
    for (int index = 0; index < 2; index++)
        program->channels[index] = (Channel){.values = program->values[index], .capacity = program->capacities[index]};
    for (int index = 0; index < MOST_SCRIPTS; index++) program->runs[index] = (ScriptRun){program, index};
}
static __attribute__((noinline)) long call_small_function(Task *self, long value) {
    check(self);
    return value * 6364136223846793005L + 1442695040888963407L;
}
static void run_script(Task *self) {
    ScriptRun *run = self->argument;
    Program *program = run->program;
    Script *script = &program->scripts[run->script];
    long sum = run->script + 1;
    Task *child = NULL;
    for (int index = 0; index < script->count; index++) {
        check(self);
        Step step = script->steps[index];
        switch (step.kind) {
        case CALLS:
            for (int call = 0; call < step.number; call++) sum = call_small_function(self, sum);
            break;
        case COMPUTE_PASSES:
            for (long pass = 0; pass < step.number; pass++) {
                if ((pass & 1023) == 0) check(self);
                sum = (long)mix((uint64_t)sum | 1);
            }
            break;
        case TAKE_LOCK: take_lock(self, &program->locks[step.number]); break;
        case GIVE_LOCK: give_lock(&program->locks[step.number]); break;
        case PUT: put_value(self, &program->channels[step.number], sum & 0xffff); break;
        case TAKE: sum = sum * 31 + take_value(self, &program->channels[step.number]); break;
        case SLEEP_MILLISECONDS: sleep_seconds(self, step.number * 1e-3); break;
        case YIELD: yield_task(self); break;
        case SPAWN: child = make_task(run_script, &program->runs[step.number], -1); break;
        case WAIT_CHILD:
            if (child) sum = sum * 31 + wait_task(self, child);
            break;
        case READ_CLOCK: sum = sum * 31 + (read_clock() - TEST_CLOCK_START) / 1000; break;
        }
    }
    program->sums[run->script] = sum;
    self->value = sum;
}
static void run_program_root(Task *self) {
    Program *program = self->argument;
    Task *tasks[MOST_SCRIPTS];
    for (int index = 0; index < program->task_count; index++) tasks[index] = make_task(run_script, &program->runs[index], -1);
    long sum = 0;
    for (int index = 0; index < program->task_count; index++) sum = sum * 31 + wait_task(self, tasks[index]);
    self->value = sum;
}
static uint64_t sign_result(const TestResult *result, const Program *program) {
    uint64_t hash = 0xcbf29ce484222325ULL;
    uint64_t parts[] = {result->outcome, (uint64_t)result->value, result->trace, (uint64_t)result->clock, (uint64_t)result->turn_ends,
                        (uint64_t)result->clock_jumps};
    for (size_t index = 0; index < sizeof parts / sizeof *parts; index++) hash = (hash ^ parts[index]) * 0x100000001b3ULL;
    for (int index = 0; index < MOST_SCRIPTS; index++) hash = (hash ^ (uint64_t)program->sums[index]) * 0x100000001b3ULL;
    for (const char *letter = result->text; *letter; letter++) hash = (hash ^ (unsigned char)*letter) * 0x100000001b3ULL;
    return hash;
}

static void spin_forever(void) {
    for (volatile uint64_t x = 1;; x = mix(x)) {}
}
static void *spin_thread(void *unused) {
    spin_forever();
    return unused;
}
static pid_t start_load(void) {    // other work that takes each processor
    pid_t process = fork();
    if (process < 0) fail("fork of the load");
    if (process == 0) {
        long count = sysconf(_SC_NPROCESSORS_ONLN);
        pthread_t thread;
        for (long index = 1; index < count; index++) pthread_create(&thread, NULL, spin_thread, NULL);
        spin_forever();
    }
    return process;
}
static void stop_load(pid_t process) {
    kill(process, SIGKILL);
    waitpid(process, NULL, 0);
}

static void load_document(Task *self) {
    sleep_seconds(self, 0.2);
    self->value = 42;
}
static void test_load(Task *self) {      // the example of section 9
    Task *task = make_task(load_document, NULL, -1);
    int64_t limit = read_clock() + 10000000000LL;
    while (!is_task_done(task) && read_clock() < limit) sleep_seconds(self, 0.01);
    self->value = is_task_done(task) && wait_task(self, task) == 42;
}
static void test_sleep(Task *self) {
    sleep_seconds(self, 10);
    self->value = 1;
}
static void test_program(Task *self) { self->value = wait_for_program(self, start_program(self, true_arguments, -1, "test_program()")); }
static Lock first_lock, second_lock;
static void take_first_then_second(Task *self) {
    take_lock(self, &first_lock);
    sleep_seconds(self, 1);
    take_lock(self, &second_lock);
}
static void take_second_then_first(Task *self) {
    take_lock(self, &second_lock);
    sleep_seconds(self, 1);
    take_lock(self, &first_lock);
}
static void test_wait_for_each_other(Task *self) {
    Task *first = make_task(take_first_then_second, NULL, -1), *second = make_task(take_second_then_first, NULL, -1);
    wait_task(self, first);
    wait_task(self, second);
}
// A second form of the check: it counts down a word of the thread, and only a word below 0 leads to the run process. A test sets the
// word to 10,000 at the start of each turn; outside of a test, the word is large, and a stop sets it to 0.
static long countdown;
static __attribute__((noinline)) void arrive_at_countdown(Task *self) {
    if (!test_mode || !atomic_load_explicit(&stop_word, memory_order_relaxed)) {
        countdown = INT64_MAX / 2;
        return;
    }
    countdown = CHECKS_FOR_A_TURN;
    turn_ends++;
    switch_to_loop(self, AFTER_YIELD);
}
static __attribute__((noinline)) long call_small_counting_function(Task *self, long value) {
    if (__builtin_expect(--countdown < 0, 0)) arrive_at_countdown(self);
    return value * 6364136223846793005L + 1442695040888963407L;
}
static double check_costs[4];
static void measure_checks(Task *self) {
    enum { CALLS_COUNT = 20000000 };
    long sum = 1;
    for (int round = 0; round < 4; round++) {
        if (round % 2 == 1) atomic_store(&stop_word, 0);     // as outside of a test: the word is 0, and the checks count nothing
        countdown = round % 2 ? INT64_MAX / 2 : CHECKS_FOR_A_TURN;
        int64_t start = read_monotonic();
        if (round < 2)
            for (int call = 0; call < CALLS_COUNT; call++) sum = call_small_function(self, sum);
        else
            for (int call = 0; call < CALLS_COUNT; call++) sum = call_small_counting_function(self, sum);
        check_costs[round] = (double)(read_monotonic() - start) / CALLS_COUNT;
        atomic_store(&stop_word, 1);
    }
    self->value = sum;
}

static void run_order_part(long program_count) {
    enum { RUNS = 10, RUNS_WITHOUT_LOAD = 5 };
    make_poll_list();
    Program *patterns = calloc(program_count, sizeof *patterns), *program = calloc(1, sizeof *program);
    uint64_t *signatures = calloc(program_count * RUNS, sizeof *signatures);
    TestResult *first_results = calloc(program_count, sizeof *first_results), result;
    for (long index = 0; index < program_count; index++) make_program(&patterns[index], 1000 + index);
    long differences = 0, outcomes[3] = {0, 0, 0}, all_turn_ends = 0, all_clock_jumps = 0;
    double test_seconds = 0, real_seconds[2] = {0, 0};
    pid_t load = 0;
    for (int run = 0; run < RUNS; run++) {
        if (run == RUNS_WITHOUT_LOAD) load = start_load();
        int64_t start = read_monotonic();
        for (long index = 0; index < program_count; index++) {
            prepare_program(program, &patterns[index]);
            run_test(run_program_root, program, 0, &result);
            signatures[index * RUNS + run] = sign_result(&result, program);
            if (run == 0) {
                first_results[index] = result;
                outcomes[result.outcome]++;
                all_turn_ends += result.turn_ends;
                all_clock_jumps += result.clock_jumps;
                test_seconds += result.clock / 1e9;
            } else if (signatures[index * RUNS + run] != signatures[index * RUNS]) {
                if (differences++ < 5)
                    printf("    program %ld differs in run %d: %s / %s\n", index, run, OUTCOME_NAMES[result.outcome], result.text);
            }
        }
        real_seconds[run >= RUNS_WITHOUT_LOAD] += (read_monotonic() - start) / 1e9;
    }
    stop_load(load);
    printf("the fixed order of a test: %ld random programs with tasks, locks, channels and timers, %d runs each, the last %d while %ld "
           "threads of other work run\n",
           program_count, RUNS, RUNS - RUNS_WITHOUT_LOAD, sysconf(_SC_NPROCESSORS_ONLN));
    printf("    runs that differ from the first run of their program: %ld\n", differences);
    printf("    outcomes: %ld done, %ld stopped because all tasks wait for each other, %ld failed\n", outcomes[0], outcomes[1], outcomes[2]);
    printf("    turns that ended after 10,000 checks: %ld; jumps of the clock: %ld; time of the test clocks %.0f s, real time %.2f s "
           "without load and %.2f s with load\n",
           all_turn_ends, all_clock_jumps, test_seconds, real_seconds[0], real_seconds[1]);
    for (long index = 0; index < program_count; index++)
        if (first_results[index].outcome == TEST_STOPPED) {
            printf("    for example, program %ld stopped: %s\n", index, first_results[index].text);
            break;
        }

    int64_t start = read_monotonic();
    run_test(test_load, NULL, 0, &result);
    printf("the example of section 9: %s, value %ld, test clock %.3f s, real time %.3f ms\n", OUTCOME_NAMES[result.outcome], result.value,
           result.clock / 1e9, (read_monotonic() - start) / 1e6);

    start = read_monotonic();
    long right = 0;
    for (int index = 0; index < 1000; index++) {
        run_test(test_sleep, NULL, 0, &result);
        right += result.outcome == TEST_DONE && result.value == 1 && result.clock >= 10000000000LL;
    }
    printf("1,000 tests that each call sleep(10): %ld right, real time %.1f ms in all (limit 1 s)\n", right, (read_monotonic() - start) / 1e6);

    run_test(test_program, NULL, 0, &result);
    printf("a test that starts a program: %s %s\n", OUTCOME_NAMES[result.outcome], result.text);
    run_test(test_program, NULL, 1, &result);
    printf("    the same test with allow_outside!: %s, the program ended with %ld\n", OUTCOME_NAMES[result.outcome], result.value);

    first_lock = second_lock = (Lock){0};
    run_test(test_wait_for_each_other, NULL, 0, &result);
    printf("a test whose tasks wait for each other: %s: %s\n", OUTCOME_NAMES[result.outcome], result.text);

    run_test(measure_checks, NULL, 0, &result);
    printf("a call of a small function with a check that reads a word: %.2f ns in a test, where each check counts; %.2f ns outside of a test\n",
           check_costs[0], check_costs[1]);
    printf("    with a check that counts down a word of the thread: %.2f ns in a test; %.2f ns outside of a test\n", check_costs[2],
           check_costs[3]);
}

// ---- Part `backup` ----

enum Role {
    COMPUTE, HOLD_LOCK, WAIT_FOR_LOCK, FEED_CHANNEL, TAKE_FROM_CHANNEL, SLEEP, READ_PIPE, WATCH_FILE, READ_IN_C, WAIT_FOR_PROGRAM,
    WAIT_FOR_TASK, ROLE_COUNT
};
static const char *const ROLE_NAMES[] = {
    "computes; continues after its check",
    "holds a lock and waits for a timer; the timer ends at the same time",
    "waits for a lock; waits again",
    "waits for a timer, then puts into a channel",
    "waits for a channel; waits again",
    "waits for a timer; the timer ends at the same time",
    "waits for data of a pipe; waits again",
    "waits for the change of a file; waits again",
    "is inside a C function (read); gets an exception",
    "waits for the end of a program that it started; gets an exception",
    "waits for another task; waits again",
};
static const int ROLE_OF_TASK[BACKUP_TASKS] = {
    COMPUTE,   COMPUTE,   COMPUTE,    HOLD_LOCK,  WAIT_FOR_LOCK, WAIT_FOR_LOCK, FEED_CHANNEL,     TAKE_FROM_CHANNEL, SLEEP,         SLEEP,
    READ_PIPE, READ_PIPE, WATCH_FILE, WATCH_FILE, READ_IN_C,     READ_IN_C,     WAIT_FOR_PROGRAM, WAIT_FOR_PROGRAM,  WAIT_FOR_TASK, WAIT_FOR_TASK,
};
enum { COMPUTE_PASSES_OF_A_TASK = 150000000, BACKUP_MEGABYTES = 150 };
typedef struct { int role, index, exception; long value; int64_t time; atomic_int done; } RoleOutcome;
typedef struct {
    int data[2][2], silent[2], report[2];
    char folder[64], files[2][96];
    int64_t start, lock_until, channel_until, sleep_until;
} BackupSetup;
static BackupSetup setup;
static uint64_t right_values[3];
static RoleOutcome role_outcomes[BACKUP_TASKS];
static Task *role_tasks[BACKUP_TASKS];
static Lock backup_lock;
static Channel backup_channel;
static atomic_int tasks_in_state;
static char *sleep_arguments[] = {"/usr/bin/sleep", "0.5", NULL};

static void play_role(Task *self) {
    RoleOutcome *outcome = self->argument;
    int index = outcome->index;
    switch (outcome->role) {
    case COMPUTE: {
        uint64_t x = index + 1;
        atomic_fetch_add(&tasks_in_state, 1);
        for (long pass = 0; pass < COMPUTE_PASSES_OF_A_TASK; pass++) {
            if ((pass & 1023) == 0) check(self);
            x = mix(x);
        }
        outcome->value = self->value = (long)x;
        break;
    }
    case HOLD_LOCK:
        take_lock(self, &backup_lock);
        atomic_fetch_add(&tasks_in_state, 1);
        sleep_until(self, setup.lock_until);
        outcome->time = read_monotonic();
        give_lock(&backup_lock);
        break;
    case WAIT_FOR_LOCK:
        while (atomic_load(&backup_lock.word) == 0) yield_task(self);
        atomic_fetch_add(&tasks_in_state, 1);
        take_lock(self, &backup_lock);
        outcome->time = read_monotonic();
        give_lock(&backup_lock);
        break;
    case FEED_CHANNEL:
        atomic_fetch_add(&tasks_in_state, 1);
        sleep_until(self, setup.channel_until);
        put_value(self, &backup_channel, 42);
        break;
    case TAKE_FROM_CHANNEL:
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = take_value(self, &backup_channel);
        outcome->time = read_monotonic();
        break;
    case SLEEP:
        atomic_fetch_add(&tasks_in_state, 1);
        sleep_until(self, setup.sleep_until);
        outcome->time = read_monotonic();
        break;
    case READ_PIPE: {
        char byte = 0;
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = read_data(self, setup.data[index % 2][0], &byte, 1, WAIT_DATA) == 1 ? byte : -1;
        break;
    }
    case WATCH_FILE: {
        int note = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        if (note < 0 || inotify_add_watch(note, setup.files[index % 2], IN_MODIFY) < 0) fail("inotify");
        char events[4096];
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = read_data(self, note, events, sizeof events, WAIT_FILE) > 0;
        break;
    }
    case READ_IN_C: {
        char byte;
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = read_in_c(self, setup.silent[0], &byte, 1);
        break;
    }
    case WAIT_FOR_PROGRAM: {
        int program = start_program(self, sleep_arguments, -1, "play_role");
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = wait_for_program(self, program);
        break;
    }
    case WAIT_FOR_TASK:
        atomic_fetch_add(&tasks_in_state, 1);
        outcome->value = wait_task(self, role_tasks[index % 3]);
        break;
    }
    outcome->exception = self->error;
    atomic_store(&outcome->done, 1);
}

static int is_role_right(const RoleOutcome *outcome, int64_t *lateness) {
    *lateness = 0;
    switch (outcome->role) {
    case COMPUTE: return !outcome->exception && (uint64_t)outcome->value == right_values[outcome->index];
    case HOLD_LOCK: *lateness = outcome->time - setup.lock_until; return *lateness >= 0 && *lateness < 5000000;
    case WAIT_FOR_LOCK: return outcome->time >= setup.lock_until;
    case FEED_CHANNEL: return !outcome->exception;
    case TAKE_FROM_CHANNEL: return outcome->value == 42 && outcome->time >= setup.channel_until;
    case SLEEP: *lateness = outcome->time - setup.sleep_until; return *lateness >= 0 && *lateness < 5000000;
    case READ_PIPE: return outcome->value == 'x';
    case WATCH_FILE: return outcome->value == 1;
    case READ_IN_C: return outcome->exception == C_CALL_ENDED && outcome->value == -1;
    case WAIT_FOR_PROGRAM: return outcome->exception == PROGRAM_LOST;
    case WAIT_FOR_TASK: return outcome->value == (long)right_values[outcome->index % 3];
    }
    return 0;
}

// The copy is the instance now. It makes a new list of waits from the tasks that wait, gives an exception to each task that it can not
// continue, and starts new threads.
static void restart_tasks(int *at_checks, int *in_c) {
    close(poll_list);
    close(poll_bell);
    make_poll_list();
    atomic_store(&stop_word, 0);
    poller = -1;
    poll_deadline = INT64_MAX;
    fd_wait_count = 0;
    pending_bells = 0;
    pending_poll_bell = 0;
    is_backup = 1;
    continue_target = live_tasks;
    *at_checks = *in_c = 0;
    take_big();
    for (int index = 0; index < worker_count; index++) {
        Worker *worker = &workers[index];
        Task *task = worker->current;
        if (task && task->in_c) {
            task->in_c = 0;
            task->error = C_CALL_ENDED;
            task->place = task->c_place;
            make_ready_locked(task);
            ++*in_c;
        }
        *at_checks += worker->resume != NULL;
        worker->current = NULL;
        atomic_store(&worker->run, RUNS);
        atomic_store(&worker->mode, BUSY);
        atomic_store(&worker->bell, 0);
    }
    for (Task *task = all_tasks; task; task = task->next_of_all) {
        if (task->state == DONE || task->has_continued) continue;
        if (task->wait == WAIT_DATA || task->wait == WAIT_FILE) {
            struct epoll_event event = {.events = EPOLLIN | EPOLLONESHOT, .data.ptr = task};
            if (epoll_ctl(poll_list, EPOLL_CTL_ADD, task->wait_file, &event)) fail("epoll_ctl in the backup");
            fd_wait_count++;
            note_continued(task);
        } else if (task->wait == WAIT_PROGRAM) {    // Linux gives the end of a program only to the process that started it
            task->error = PROGRAM_LOST;
            make_ready_locked(task);
        } else if (task->wait != WAIT_NONE) note_continued(task);    // its list is in the memory of the copy
    }
    give_big();
    start_worker_threads();
}

static _Noreturn void run_backup(int done, int64_t stop_nanoseconds) {
    int64_t message[2];
    struct pollfd source = {.fd = done, .events = POLLIN};
    while (poll(&source, 1, -1) < 0)
        if (errno != EINTR) fail("poll of the backup");
    long count = read(done, message, sizeof message);
    int64_t failure = count == sizeof message ? message[1] : read_monotonic();
    int at_checks, in_c;
    restart_tasks(&at_checks, &in_c);
    while (atomic_load(&continued_count) < continue_target || !atomic_load(&continued_time)) {
        if (read_monotonic() > failure + 2000000000LL) break;
        usleep(20);
    }
    int64_t fork_nanoseconds = count == sizeof message ? message[0] : -1;
    dprintf(setup.report[1], "backup %d\ncopy %lld %lld\ncontinued %lld %d %d %d %d\n", getpid(), (long long)stop_nanoseconds,
            (long long)fork_nanoseconds, (long long)(atomic_load(&continued_time) - failure), atomic_load(&continued_count),
            continue_target, at_checks, in_c);
    int64_t limit = read_monotonic() + 5000000000LL;
    for (int index = 0; index < BACKUP_TASKS; index++)
        while (!atomic_load(&role_outcomes[index].done) && read_monotonic() < limit) usleep(1000);
    for (int index = 0; index < BACKUP_TASKS; index++) {
        int64_t lateness = 0;
        RoleOutcome *outcome = &role_outcomes[index];
        int right = atomic_load(&outcome->done) && is_role_right(outcome, &lateness);
        dprintf(setup.report[1], "role %d %d %lld\n", outcome->role, right, (long long)lateness);
    }
    _exit(0);
}

static _Noreturn void run_instance(void) {
    size_t size = (size_t)BACKUP_MEGABYTES << 20;
    char *data = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (data == MAP_FAILED) fail("mmap of the data");
    memset(data, 1, size);
    make_poll_list();
    prepare_workers(BACKUP_WORKERS);
    setup.start = read_monotonic();
    setup.lock_until = setup.start + 250000000;
    setup.channel_until = setup.start + 260000000;
    setup.sleep_until = setup.start + 270000000;
    backup_channel = (Channel){0};
    int role_counts[ROLE_COUNT] = {0};
    for (int index = 0; index < BACKUP_TASKS; index++) {
        int role = ROLE_OF_TASK[index];
        role_outcomes[index] = (RoleOutcome){.role = role, .index = role_counts[role]++};
        role_tasks[index] = make_task(play_role, &role_outcomes[index], -1);
    }
    start_worker_threads();
    while (atomic_load(&tasks_in_state) < BACKUP_TASKS)
        if (read_monotonic() > setup.start + 1000000000) fail("the tasks did not reach their states");
    usleep(20000);
    // A request comes: all tasks stop, the process makes its backup, and the tasks continue.
    int64_t start = read_monotonic();
    stop_all_threads();
    int64_t stopped = read_monotonic();
    int done[2];
    if (pipe2(done, O_CLOEXEC)) fail("pipe2");
    pid_t backup = fork();
    if (backup < 0) fail("fork of the backup");
    if (backup == 0) {
        close(done[1]);
        run_backup(done[0], stopped - start);
    }
    int64_t copied = read_monotonic();
    resume_all_threads();
    close(done[0]);
    // The code of the request computes for 5 ms, and then it fails.
    while (read_monotonic() < copied + 5000000) {}
    int64_t message[2] = {copied - stopped, read_monotonic()};
    if (write(done[1], message, sizeof message) != sizeof message) fail("write of the failure");
    _exit(1);
}

static void run_backup_part(int runs) {
    if (prctl(PR_SET_CHILD_SUBREAPER, 1)) fail("prctl");    // the backup becomes a child of this process when the instance ends
    for (int index = 0; index < 3; index++) {
        uint64_t x = index + 1;
        for (long pass = 0; pass < COMPUTE_PASSES_OF_A_TASK; pass++) x = mix(x);
        right_values[index] = x;
    }
    double *copy_stops = calloc(runs, sizeof(double)), *copy_forks = calloc(runs, sizeof(double)),
           *continued = calloc(runs, sizeof(double));
    int right[ROLE_COUNT] = {0}, total[ROLE_COUNT] = {0}, wrong_counts = 0, at_checks = 0, in_c = 0;
    long long most_lateness[ROLE_COUNT] = {0};
    for (int run = 0; run < runs; run++) {
        for (int index = 0; index < 2; index++) {
            if (pipe2(setup.data[index], O_CLOEXEC) || fcntl(setup.data[index][0], F_SETFL, O_NONBLOCK)) fail("pipe2 of the data");
        }
        if (pipe2(setup.silent, O_CLOEXEC) || pipe2(setup.report, O_CLOEXEC)) fail("pipe2");
        strcpy(setup.folder, "/tmp/task-system-XXXXXX");
        if (!mkdtemp(setup.folder)) fail("mkdtemp");
        for (int index = 0; index < 2; index++) {
            snprintf(setup.files[index], sizeof setup.files[index], "%s/watched-%d", setup.folder, index);
            int file = open(setup.files[index], O_CREAT | O_WRONLY | O_CLOEXEC, 0600);
            if (file < 0) fail("open of a watched file");
            close(file);
        }
        fflush(stdout);
        pid_t instance = fork();
        if (instance < 0) fail("fork of the instance");
        if (instance == 0) run_instance();
        close(setup.report[1]);
        int status;
        if (waitpid(instance, &status, 0) != instance) fail("waitpid of the instance");
        // The outside changes after the instance ended: the backup must see it.
        for (int index = 0; index < 2; index++) {
            if (write(setup.data[index][1], "x", 1) != 1) fail("write of the data");
            int file = open(setup.files[index], O_WRONLY | O_APPEND | O_CLOEXEC);
            if (file < 0 || write(file, "x", 1) != 1) fail("write of a watched file");
            close(file);
        }
        char report[8192];
        size_t used = 0;
        for (long count; used < sizeof report - 1 && (count = read(setup.report[0], report + used, sizeof report - 1 - used)) > 0;)
            used += count;
        report[used] = 0;
        int backup = 0, task_count = 0;
        for (char *line = strtok(report, "\n"); line; line = strtok(NULL, "\n")) {
            long long first, second;
            int role, is_right, count_continued, target, checks, c_calls;
            if (sscanf(line, "backup %d", &backup) == 1) continue;
            if (sscanf(line, "copy %lld %lld", &first, &second) == 2) {
                copy_stops[run] = first / 1e6;
                copy_forks[run] = second / 1e6;
            } else if (sscanf(line, "continued %lld %d %d %d %d", &first, &count_continued, &target, &checks, &c_calls) == 5) {
                continued[run] = count_continued == target && target == BACKUP_TASKS ? first / 1e6 : 1e9;
                at_checks += checks;
                in_c += c_calls;
            } else if (sscanf(line, "role %d %d %lld", &role, &is_right, &first) == 3) {
                total[role]++;
                right[role] += is_right;
                if (first > most_lateness[role]) most_lateness[role] = first;
                task_count++;
            }
        }
        if (!backup || task_count != BACKUP_TASKS) {
            wrong_counts++;
            printf("    run %d: the backup gave no full report (%d tasks)\n", run, task_count);
        }
        if (backup) waitpid(backup, &status, 0);
        for (int index = 0; index < 2; index++) {
            close(setup.data[index][0]);
            close(setup.data[index][1]);
            unlink(setup.files[index]);
        }
        close(setup.silent[0]);
        close(setup.silent[1]);
        close(setup.report[0]);
        rmdir(setup.folder);
    }
    while (waitpid(-1, NULL, 0) > 0) {}     // the programs of the tasks, which ended after their instance
    qsort(copy_stops, runs, sizeof(double), compare_doubles);
    qsort(copy_forks, runs, sizeof(double), compare_doubles);
    qsort(continued, runs, sizeof(double), compare_doubles);
    printf("backup of an instance: %d runs, %d MB, %d threads, %d tasks\n", runs, BACKUP_MEGABYTES, BACKUP_WORKERS, BACKUP_TASKS);
    printf("    the copy before the request: stop of all threads median %.3f ms, most %.3f ms; fork median %.3f ms, most %.3f ms\n",
           copy_stops[runs / 2], copy_stops[runs - 1], copy_forks[runs / 2], copy_forks[runs - 1]);
    printf("    from the failure to the moment when 20 tasks continue in the backup: median %.3f ms, most %.3f ms (limit 20 ms)\n",
           continued[runs / 2], continued[runs - 1]);
    printf("    in the copies, %d tasks were at a check and %d inside a C function; %d runs without a full report\n", at_checks, in_c,
           wrong_counts);
    for (int role = 0; role < ROLE_COUNT; role++) {
        printf("    a task that %s: %d of %d right", ROLE_NAMES[role], right[role], total[role]);
        if (role == HOLD_LOCK || role == SLEEP) printf(", at most %.3f ms late", most_lateness[role] / 1e6);
        printf("\n");
    }
}

static void run_part(const char *part, long number) {
    if (!strcmp(part, "costs")) run_costs_part();
    else if (!strcmp(part, "stop")) run_stop_part();
    else if (!strcmp(part, "order")) run_order_part(number ? number : 200);
    else if (!strcmp(part, "backup")) run_backup_part(number ? (int)number : 20);
    else {
        fprintf(stderr, "usage: task-system costs|stop|order|backup|all [<count>]\n");
        _exit(2);
    }
    fflush(stdout);
    _exit(0);
}

int main(int count, char **arguments) {
    const char *part = count > 1 ? arguments[1] : "all";
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (strcmp(part, "all")) run_part(part, count > 2 ? atol(arguments[2]) : 0);
    const char *parts[] = {"costs", "stop", "order", "backup"};
    int failures = 0;
    for (int index = 0; index < 4; index++) {
        pid_t process = fork();
        if (process < 0) fail("fork of a part");
        if (process == 0) run_part(parts[index], 0);
        int status;
        waitpid(process, &status, 0);
        if (!WIFEXITED(status) || WEXITSTATUS(status)) {
            printf("the part %s ended with the status %x\n", parts[index], status);
            failures++;
        }
    }
    return failures != 0;
}
