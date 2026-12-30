// Calls a function of a program. What the function does must not depend on the machine: its stack always
// has the same size, and its time limit counts processor time. A function that breaks a limit stops,
// and the process continues after the call. A full stack is an exception too: the run goes on at the last `try` that waits.

#include "Runtime.h"
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>

// The stack ends with one page without access. One page is enough, because the code of a program touches each page of its frames. The last
// part of the stack is the reserve: a function of the machine starts only above it, so it has this much stack, or more, for its work.
static const size_t STACK_SIZE = 8 << 20, RESERVE_SIZE = 128 << 10, STACK_LIMIT_SIZE = 4096, SIGNAL_STACK_SIZE = 64 << 10;

static CallStack stack;                 // of the first task of a run
static bool is_stack_full;              // the last run had a full stack, also when a `catch` took the exception

static struct {
    Program *program;
    SignatureCode *code;
    char **table;
    const char *function;
    void *result;
    const void *arguments;
    int64_t time_limit;
    int64_t time_left;                  // of the limit at the end of the run, or 0 without a limit
    ucontext_t caller;
    volatile enum Outcome outcome;
} call;

Program *get_called_program(void) { return call.program; }

static void (*follow_run)(const Program *program, bool is_start);

void follow_runs(void (*follow)(const Program *program, bool is_start)) { follow_run = follow; }

// The timer of the time limit. It counts the processor time of the thread that runs the program, and not that of the helpers of a search. A copy of a process
// has no timer of the process, so each process makes its own at its first run with a limit.
static timer_t limit_timer;
static long limit_thread;

static int64_t last_time;               // when the signal ends the run itself, in the processor time of the thread
static const int64_t LAST_TIME = 1000000, SIGNAL_PAUSE = 1000;      // in microseconds

static void set_timer(int64_t microseconds) {
    const long thread = syscall(SYS_gettid);
    if (limit_thread != thread) {
        if (microseconds <= 0) return;
        struct sigevent event = {.sigev_notify = SIGEV_THREAD_ID, .sigev_signo = SIGPROF};
        event.sigev_notify_thread_id = (int)thread;
        if (timer_create(CLOCK_THREAD_CPUTIME_ID, &event, &limit_timer) < 0) fail("cannot make the timer of the time limit");
        limit_thread = thread;
    }
    struct itimerspec limit = {.it_interval = {0, SIGNAL_PAUSE * 1000}, .it_value = {microseconds / 1000000, microseconds % 1000000 * 1000}};
    if (timer_settime(limit_timer, 0, &limit, NULL) < 0) fail("cannot set the time limit");
}

// Takes the time limit away. The result is the microseconds that were left of it, at least 1, or 0 without a limit.
static int64_t take_time_limit(void) {
    struct itimerspec none = {0}, limit = {0};
    if (limit_thread == syscall(SYS_gettid)) timer_settime(limit_timer, 0, &none, &limit);
    return (int64_t)limit.it_value.tv_sec * 1000000 + (limit.it_value.tv_nsec + 999) / 1000;
}

// Each run sets its limit at its start, and takes it away at its end, whichever way it ends. The mark goes after the timer changed, so none stays for later.
static void start_time_limit(int64_t microseconds) {
    if (follow_run) follow_run(call.program, true);
    set_timer(microseconds);
    is_time_over = false;
}

static void end_time_limit(void) {
    if (follow_run) follow_run(call.program, false);
    call.time_left = take_time_limit();
    is_time_over = false;
}

// Runs on the stack of the call. The limit ends here, so no signal can come after the return.
static void enter_function(void) {
    start_time_limit(call.time_limit);
    call.code(call.table, call.function, call.result, call.arguments);
    end_time_limit();
}

// Calls the function of the last `atexit` that did not run yet. Its value is only on this stack then, where the search for free memory finds it. It has the time that the run and
// the functions before it left, so functions that call `atexit` again and again end too.
static void enter_end_function(void) {
    char *function = take_end_function(call.table);
    start_time_limit(call.time_left);
    call_function_value(call.table, function);
    end_time_limit();
}

// Whether the last run had a full stack. How deep a program can call depends on the frames of its code, and on a function that could not start,
// which has no mark. So nobody can keep the result of such a run.
bool was_stack_full(void) { return is_stack_full; }

// Leaves the function. Its machine code holds nothing that a later call needs.
_Noreturn static void end_run(enum Outcome outcome) {
    end_time_limit();
    call.outcome = outcome;
    setcontext(&call.caller);
    fail("cannot leave a run");
}

// Ends the run from inside of the function.
static void leave_function(void) { end_run(get_fault()->kind == FAULT_STACK ? STACK_FULL : STOPPED); }

// The signal of the time limit. It can come at any instruction: in `malloc`, in a search, in a line of the answer. The process continues after the run, so no
// such work must stay half done. So the signal only sets a mark, and the run ends at its next check (`arrive_at_check` of `Machine.c`) or at its next sleep. The
// signal comes again until then, because a check can lose the mark (`ask_for_check`). A C function without an end never comes to a check, so the signal ends the
// run itself after `LAST_TIME` more. A search can need more time than this, and it always ends, so the signal does not end the run in one.
static void note_time_limit(int number) {
    (void)number;
    int64_t now = read_processor_time();
    if (!is_time_over) last_time = now + LAST_TIME;
    is_time_over = true;
    if (now > last_time && !is_searching()) end_run(TIME_OVER);
    ask_for_check();
}

// Ends a run whose time is over.
void end_at_time_limit(void) { end_run(TIME_OVER); }

// The call of a function whose code is not there yet
//
// Each such function has a small entry of its own, which the table gives in the place of the code. It takes the number of the function to `enter_late_call`, which waits
// for the code and goes to its start with each register as the call left it. A test can take each signal away from this process, so no signal has a part in this. The wait
// has a stack of its own, so a call at the end of the stack of a task needs no byte more than one of a function whose code is there.
enum { LATE_ENTRY_SIZE = 16 };
static const char *(*find_late_code)(int64_t index);
static const char *late_stack_end __attribute__((used));
static int64_t late_time;               // the nanoseconds that this process waited for late code

// Gives the code for a call, or ends the run when nobody can make it.
__attribute__((used)) static const char *wait_for_late_call(int64_t index) {
    int error = errno;
    int64_t start = read_steady_time();
    const char *code = find_late_code(index);
    if (!code) end_run(UNMADE);
    late_time += read_steady_time() - start;
    errno = error;
    return code;
}

// The number of the function is in `r11`. No argument of a function of the program is in `rax`, `r10` or `r11`, or in more of a vector register than `fxsave` keeps.
__attribute__((visibility("hidden"))) extern const char enter_late_call[];
__asm__(".pushsection .text\n"
        ".type enter_late_call, @function\n"
        "enter_late_call:\n"
        "\tmovq %rsp, %r10\n"
        "\tmovq late_stack_end(%rip), %rsp\n"
        "\tpushq %r10\n"
        "\tpushq %rdi\n\tpushq %rsi\n\tpushq %rdx\n\tpushq %rcx\n\tpushq %r8\n\tpushq %r9\n"
        "\tsubq $520, %rsp\n"           // 512 bytes for the vector registers, at a multiple of 16
        "\tfxsaveq (%rsp)\n"
        "\tmovq %r11, %rdi\n"
        "\tcall wait_for_late_call\n"
        "\tmovq %rax, %r11\n"
        "\tfxrstorq (%rsp)\n"
        "\taddq $520, %rsp\n"
        "\tpopq %r9\n\tpopq %r8\n\tpopq %rcx\n\tpopq %rdx\n\tpopq %rsi\n\tpopq %rdi\n"
        "\tpopq %rsp\n"
        "\tjmp *%r11\n"
        ".popsection\n");

size_t compute_late_entry_size(int64_t count) { return (count + 1) * LATE_ENTRY_SIZE; }

// The first entry goes to `enter_late_call`, which can be too far away for a short jump, and each other one goes there with its number.
const char *get_late_entry(const char *entries, int64_t index) { return entries + (index + 1) * LATE_ENTRY_SIZE; }

// Writes the entries of `count` functions to a place without access. `find` gives the code for the number of a function, or NULL when nobody can make it.
void make_late_entries(char *entries, int64_t count, const char *(*find)(int64_t index)) {
    size_t size = compute_late_entry_size(count);
    const char *target = enter_late_call;
    find_late_code = find;
    late_stack_end = (char *)map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE) + SIGNAL_STACK_SIZE;
    if (mprotect(entries, size, PROT_READ | PROT_WRITE) < 0) fail("cannot write the entries of the late functions");
    memcpy(entries, (unsigned char[]){0xff, 0x25, 0, 0, 0, 0}, 6);      // jmp *0(%rip), and then the address
    memcpy(entries + 6, &target, sizeof target);
    for (int64_t index = 0; index < count; index++) {
        char *entry = (char *)get_late_entry(entries, index);
        int32_t number = (int32_t)index, distance = (int32_t)(entries - (entry + 11));
        memcpy(entry, (unsigned char[]){0x41, 0xbb}, 2);                // movl $number, %r11d
        memcpy(entry + 2, &number, sizeof number);
        entry[6] = (char)0xe9;                                          // jmp entries
        memcpy(entry + 7, &distance, sizeof distance);
    }
    if (mprotect(entries, size, PROT_READ | PROT_EXEC) < 0) fail("this system lets no process write the entries of the late functions");
}

// Handles a place without access. A write into the value of a computed constant ends the run. When the
// place is the end of the stack, the run goes on at the last `try` that waits, as `jump_to_handler` of `Machine.c` does: the return of this function gives the
// processor the registers of the handler. A C function that needs more than the reserve can be in the middle of its work, so it ends the run.
static void handle_full_stack(int number, siginfo_t *information, void *context) {
    const char *address = information->si_addr;
    greg_t *registers = ((ucontext_t *)context)->uc_mcontext.gregs;
    if (address < call_stack->page || address >= call_stack->page + STACK_LIMIT_SIZE) {
        if (write_constant_fault(call.program, address, (const char *)registers[REG_RIP], (const char *const *)registers[REG_RSP])) end_run(STOPPED);
        finish_output(true);
        signal(number, SIG_DFL);        // a fault of the compiler; it happens again and ends the process
        return;
    }
    is_stack_full = true;
    const Handler *handler = throw_full_stack(call.program, (const char *)registers[REG_RIP], (const char *const *)registers[REG_RSP]);
    if (handler) {
        registers[REG_RIP] = (greg_t)handler->registers[1];
        registers[REG_RSP] = (greg_t)handler->registers[2];
        return;
    }
    end_run(STACK_FULL);
}

// The stop by a person.
//
// Ctrl-C in a terminal sends `SIGINT`. The first one asks the run for a stop, and the timer sends the signal again each millisecond until the stop arrived
// (`ask_for_stop` of `Machine.c`). A second one from the person ends the process, because a C function can hold the thread for ever. So does the first one
// while no function runs.
static volatile bool is_running;
static timer_t stop_timer;

static void set_stop_timer(long pause) {
    struct itimerspec times = {.it_interval = {0, pause}, .it_value = {0, pause}};
    timer_settime(stop_timer, 0, &times, NULL);
}

static void handle_interrupt(int number, siginfo_t *information, void *context) {
    (void)number;
    (void)context;
    int error = errno;
    bool is_repeated = information->si_code == SI_TIMER;
    if (is_repeated && !is_stop_asked) {
        set_stop_timer(0);
    } else if (is_repeated) {
        ask_for_stop();
    } else if (is_running && !is_stop_asked) {
        ask_for_stop();
        set_stop_timer(1000000);
    } else {
        end_at_signal(number);
    }
    errno = error;
}

// Ends the process as a signal without a handler does, so that a shell knows why. A handler of a signal can call this.
void end_at_signal(int number) {
    finish_output(true);
    signal(number, SIG_DFL);
    raise(number);
}

// From now on, `SIGINT` stops the function that runs. A process that ignores the signal, as one in the background of a shell, still ignores it.
void take_interrupts(void) {
    struct sigaction before, interrupt = {.sa_sigaction = handle_interrupt, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART};
    if (sigaction(SIGINT, NULL, &before) == 0 && before.sa_handler == SIG_IGN) return;
    struct sigevent event = {.sigev_notify = SIGEV_SIGNAL, .sigev_signo = SIGINT};
    if (timer_create(CLOCK_MONOTONIC, &event, &stop_timer) < 0 || sigaction(SIGINT, &interrupt, NULL) < 0) fail("cannot handle the signals");
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SIGINT);
    sigprocmask(SIG_UNBLOCK, &signals, NULL);
}

// The end by `SIGTERM`, which the commands `kill` and `timeout` send.
//
// As in Julia, the first one ends the run, and no `catch`, `finally` or `disable_sigint` of the program sees it. Then the functions of `atexit` run, and the process ends with the same
// signal. A second one ends the process at once. So does the first one when no run is in work.
//
// The run ends at its next check or in its next sleep, as at a time limit (`note_time_limit`), and the timer sends the signal again each millisecond until then. A C function without
// an end never comes to a check, so the signal ends the run itself after `LAST_WAIT`. It does not do this in a search, which always ends. In a write that waits, nobody reads the output any
// more, and a function of `atexit` that prints would wait too, so the signal ends the process.
enum { LAST_WAIT = 1 };                 // in seconds
static volatile int end_signal;         // the number of the signal, or 0
static volatile bool is_run_open;       // from the start of a run to the end of its functions of `atexit`
static struct timespec last_wait;       // when the signal ends the run itself
static timer_t end_timer;

static void set_end_timer(long pause) {
    struct itimerspec times = {.it_interval = {0, pause}, .it_value = {0, pause}};
    timer_settime(end_timer, 0, &times, NULL);
}

static bool is_wait_over(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec > last_wait.tv_sec || (now.tv_sec == last_wait.tv_sec && now.tv_nsec >= last_wait.tv_nsec);
}

// Ends the run that a signal asked to end.
void end_at_asked_signal(void) {
    is_end_asked = false;
    end_run(SIGNALLED);
}

static void handle_end_signal(int number, siginfo_t *information, void *context) {
    (void)context;
    int error = errno;
    bool is_repeated = information->si_code == SI_TIMER;
    if (is_repeated && !is_end_asked) {
        set_end_timer(0);
    } else if (is_repeated && is_wait_over() && !is_searching()) {
        if (is_running && !is_writing) end_at_asked_signal();
        end_at_signal(number);
    } else if (is_repeated) {
        ask_for_check();
    } else if (is_run_open && !end_signal) {
        end_signal = number;
        clock_gettime(CLOCK_MONOTONIC, &last_wait);
        last_wait.tv_sec += LAST_WAIT;
        is_end_asked = true;
        ask_for_check();
        set_end_timer(1000000);
    } else {
        end_at_signal(number);
    }
    errno = error;
}

// From now on, `SIGTERM` lets the functions of `atexit` run before the process ends. A process that ignores the signal still ignores it.
void take_end_signal(void) {
    struct sigaction before, end = {.sa_sigaction = handle_end_signal, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART};
    if (sigaction(SIGTERM, NULL, &before) == 0 && before.sa_handler == SIG_IGN) return;
    struct sigevent event = {.sigev_notify = SIGEV_SIGNAL, .sigev_signo = SIGTERM};
    if (timer_create(CLOCK_MONOTONIC, &event, &end_timer) < 0 || sigaction(SIGTERM, &end, NULL) < 0) fail("cannot handle the signals");
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SIGTERM);
    sigprocmask(SIG_UNBLOCK, &signals, NULL);
}

// Ends the process with the signal that ended its run, after the functions of `atexit`. Without such a signal, this does nothing.
void finish_end_signal(void) {
    if (end_signal) end_at_signal(end_signal);
}

// Copies of the process keep what this function does.
void prepare_calls(size_t memory_size) {
    prepare_pages(memory_size, leave_function);
    char *page = map_memory(STACK_LIMIT_SIZE + RESERVE_SIZE + STACK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
    if (mprotect(page + STACK_LIMIT_SIZE, RESERVE_SIZE + STACK_SIZE, PROT_READ | PROT_WRITE) < 0) fail("cannot make a stack");
    stack = (CallStack){.page = page, .limit = page + STACK_LIMIT_SIZE + RESERVE_SIZE, .end = page + STACK_LIMIT_SIZE + RESERVE_SIZE + STACK_SIZE};
    // The handler needs a stack of its own, because the stack of the function can be full.
    stack_t signal_stack = {.ss_sp = map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE), .ss_size = SIGNAL_STACK_SIZE};
    struct sigaction full_stack = {.sa_sigaction = handle_full_stack, .sa_flags = SA_SIGINFO | SA_ONSTACK};
    struct sigaction time_limit = {.sa_handler = note_time_limit, .sa_flags = SA_ONSTACK | SA_RESTART};
    if (sigaltstack(&signal_stack, NULL) < 0 || sigaction(SIGSEGV, &full_stack, NULL) < 0 || sigaction(SIGPROF, &time_limit, NULL) < 0)
        fail("cannot handle the signals");
    // The process that starts this one can block them.
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SIGSEGV);
    sigaddset(&signals, SIGPROF);
    sigprocmask(SIG_UNBLOCK, &signals, NULL);
}

// The processor time of this thread, in microseconds: the time that the limit of a call counts.
int64_t read_processor_time(void) {
    struct timespec now;
    clock_gettime(CLOCK_THREAD_CPUTIME_ID, &now);
    return (int64_t)now.tv_sec * 1000000 + now.tv_nsec / 1000;
}

// The nanoseconds of a clock that nobody sets. It stands still while the run waits for late code, so a test sees only its own time.
int64_t read_steady_time(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return (int64_t)now.tv_sec * 1000000000 + now.tv_nsec - late_time;
}

// Lets the thread sleep until a time of this clock, until one of some open files is ready, or until a signal. A sleep uses no processor time, so the limit of
// the run gets shorter by its time.
void sleep_in_run(int64_t end, struct pollfd *files, int64_t count) {
    finish_output(false);
    int64_t rest = take_time_limit(), start = read_steady_time();
    if (is_time_over) end_run(TIME_OVER);
    if (is_end_asked) end_at_asked_signal();
    bool is_limited = rest > 0;
    if (is_limited && (end - start) / 1000 > rest) end = start + rest * 1000;
    int64_t pause = end > start ? end - start : 0;
    struct timespec time = {.tv_sec = pause / 1000000000, .tv_nsec = pause % 1000000000};
    if (ppoll(files, count, &time, NULL) < 0 && errno != EINTR) fail("cannot wait for a file");
    if (is_end_asked) end_at_asked_signal();
    if (!is_limited) return;
    rest -= (read_steady_time() - start) / 1000;
    if (rest <= 0) end_run(TIME_OVER);
    set_timer(rest);
}

// Runs a function of this file on the stack of the first task, until it returns or the run leaves it.
static void run_on_stack(void (*enter)(void)) {
    call.outcome = COMPLETE;
    char *stack_start = (char *)stack.page + STACK_LIMIT_SIZE;
    ucontext_t function;
    getcontext(&function);
    function.uc_stack = (stack_t){.ss_sp = stack_start, .ss_size = RESERVE_SIZE + STACK_SIZE};
    function.uc_link = &call.caller;
    makecontext(&function, enter, 0);
    is_running = true;
    if (swapcontext(&call.caller, &function) < 0) fail("cannot call a function");
    is_running = false;
    if (call.outcome != COMPLETE || is_stack_full) madvise(stack_start, RESERVE_SIZE + STACK_SIZE, MADV_DONTNEED);     // more than 8 MB
}

// Calls the function in a slot with the code for its signature. `time_limit` is in microseconds.
enum Outcome call_function(Program *program, int64_t caller_offset, int64_t slot, void *result, const void *arguments, int64_t time_limit) {
    call.program = program;
    call.code = (SignatureCode *)get_code(program, caller_offset);
    call.table = program->table;
    call.function = program->table[slot];
    call.result = result;
    call.arguments = arguments;
    call.time_limit = time_limit;
    is_stack_full = false;
    is_run_open = true;
    start_run(program, &stack);
    prepare_walk(program, (const char *)call.code);
    run_on_stack(enter_function);
    if (call.outcome == COMPLETE) check_memory(program->table);
    return call.outcome;
}

// Writes why a function of `atexit` stopped, when the reason is no exception. The library writes each exception.
static void write_end_fault(void) {
    int64_t size;
    const char *reason = get_fault_reason(&size);
    finish_output(false);
    dprintf(STDERR_FILENO, "a function of `atexit` stopped: %.*s\n", (int)size, reason);
}

// Calls the functions of `atexit` at the end of the run of `call_function`, the last one first, also when an error or an `exit` ended the run. The fault of a function ends only
// this function. A limit of the time ends the run and all of them. The end of an instance is no part of its last request (`is_of_last_run` is false), so the functions have the whole
// limit of a request there, also when the last request went over it. The caller took the result and the fault of the run before, because these functions use the same memory.
// Gives the code of the last `exit` that ended one of them, or -1.
int64_t call_end_functions(bool is_of_last_run) {
    int64_t code = -1;
    if (!is_of_last_run) {
        call.outcome = COMPLETE;
        call.time_left = call.time_limit;
    }
    take_exit_code();                   // that of the run itself
    const bool is_limited = call.time_left > 0;
    int64_t time = read_processor_time();
    while (call.program && call.outcome != TIME_OVER && has_end_function(call.program->table)) {
        int64_t time_left = call.time_left;
        call.table = call.program->table;                   // an edit of an instance can move it
        restart_after_end(call.table);
        is_end_asked = false;                               // the signal ended the run before, and not this function
        run_on_stack(enter_end_function);
        if (call.outcome != COMPLETE) {
            int64_t other_code = take_exit_code();
            if (other_code >= 0) code = other_code;
            else if (call.outcome != TIME_OVER && call.outcome != SIGNALLED) write_end_fault();
        }
        if (!is_limited) continue;
        // The work around a function counts too, because a function can need less time than the timer can measure. The timer also has the time of a sleep.
        int64_t now = read_processor_time();
        time_left -= now - time;
        time = now;
        if (time_left < call.time_left) call.time_left = time_left;
        if (call.time_left <= 0) call.outcome = TIME_OVER;
    }
    is_run_open = false;
    return code;
}
