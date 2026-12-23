// Calls a function of a program. What the function does must not depend on the machine: its stack always
// has the same size, and its time limit counts processor time. A function that breaks a limit stops,
// and the process continues after the call. A full stack is an exception too: the run goes on at the last `try` that waits.

#include "Runtime.h"
#include <signal.h>
#include <sys/mman.h>
#include <sys/time.h>
#include <time.h>
#include <ucontext.h>

// The stack ends with one page without access. One page is enough, because the code of a program touches each page of its frames. The last
// part of the stack is the reserve: a function of the machine starts only above it, so it has this much stack, or more, for its work.
static const size_t STACK_SIZE = 8 << 20, RESERVE_SIZE = 128 << 10, STACK_LIMIT_SIZE = 4096, SIGNAL_STACK_SIZE = 64 << 10;

static char *stack;                     // its first page is the limit, and the reserve follows
static bool is_stack_full;              // the last run had a full stack, also when a `catch` took the exception

static struct {
    const Program *program;
    SignatureCode *code;
    char **table;
    const char *function;
    void *result;
    const void *arguments;
    int64_t time_limit;
    ucontext_t caller;
    volatile enum Outcome outcome;
} call;

static void (*start_followed_run)(const Program *program), (*end_followed_run)(void);

void follow_runs(void (*start)(const Program *program), void (*end)(void)) {
    start_followed_run = start;
    end_followed_run = end;
}

static void set_time_limit(int64_t microseconds) {
    struct itimerval limit = {.it_value = {microseconds / 1000000, microseconds % 1000000}};
    if (setitimer(ITIMER_PROF, &limit, NULL) < 0) fail("cannot set the time limit");
}

// Runs on the stack of the call. The limit ends here, so no signal can come after the return.
static void enter_function(void) {
    set_time_limit(call.time_limit);
    if (start_followed_run) start_followed_run(call.program);
    call.code(call.table, call.function, call.result, call.arguments);
    if (end_followed_run) end_followed_run();
    set_time_limit(0);
}

// Whether the last run had a full stack. How deep a program can call depends on the frames of its code, and on a function that could not start,
// which has no mark. So nobody can keep the result of such a run.
bool was_stack_full(void) { return is_stack_full; }

// Leaves the function. Its machine code holds nothing that a later call needs.
_Noreturn static void end_run(enum Outcome outcome) {
    set_time_limit(0);
    if (end_followed_run) end_followed_run();
    call.outcome = outcome;
    setcontext(&call.caller);
    fail("cannot leave a run");
}

// Ends the run from inside of the function.
static void leave_function(void) { end_run(get_fault()->kind == FAULT_STACK ? STACK_FULL : STOPPED); }

static void stop_at_time_limit(int number) {
    (void)number;
    end_run(TIME_OVER);
}

// Handles a place without access. When it is the end of the stack, the run goes on at the last `try` that waits, as `jump_to_handler` of `Machine.c`
// does: the return of this function gives the processor the registers of the handler. A C function that needs more than the reserve can be in the
// middle of its work, so it ends the run.
static void handle_full_stack(int number, siginfo_t *information, void *context) {
    const char *address = information->si_addr;
    greg_t *registers = ((ucontext_t *)context)->uc_mcontext.gregs;
    if (address < stack || address >= stack + STACK_LIMIT_SIZE) {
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

// Copies of the process keep what this function does.
void prepare_calls(size_t memory_size) {
    prepare_pages(memory_size, leave_function);
    stack = map_memory(STACK_LIMIT_SIZE + RESERVE_SIZE + STACK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
    if (mprotect(stack + STACK_LIMIT_SIZE, RESERVE_SIZE + STACK_SIZE, PROT_READ | PROT_WRITE) < 0) fail("cannot make a stack");
    set_stack_limit(stack, stack + STACK_LIMIT_SIZE + RESERVE_SIZE);
    // The handler needs a stack of its own, because the stack of the function can be full.
    stack_t signal_stack = {.ss_sp = map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE), .ss_size = SIGNAL_STACK_SIZE};
    struct sigaction full_stack = {.sa_sigaction = handle_full_stack, .sa_flags = SA_SIGINFO | SA_ONSTACK};
    struct sigaction time_limit = {.sa_handler = stop_at_time_limit, .sa_flags = SA_ONSTACK};
    sigaddset(&full_stack.sa_mask, SAMPLE_SIGNAL);
    sigaddset(&time_limit.sa_mask, SAMPLE_SIGNAL);
    if (sigaltstack(&signal_stack, NULL) < 0 || sigaction(SIGSEGV, &full_stack, NULL) < 0 || sigaction(SIGPROF, &time_limit, NULL) < 0)
        fail("cannot handle the signals");
    // The process that starts this one can block them.
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SIGSEGV);
    sigaddset(&signals, SIGPROF);
    sigprocmask(SIG_UNBLOCK, &signals, NULL);
}

// The processor time of the process, in microseconds: the time that the limit of a call counts.
int64_t read_processor_time(void) {
    struct timespec now;
    clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &now);
    return (int64_t)now.tv_sec * 1000000 + now.tv_nsec / 1000;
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
    call.outcome = COMPLETE;
    is_stack_full = false;
    start_run(program, stack + STACK_LIMIT_SIZE + RESERVE_SIZE + STACK_SIZE);
    prepare_walk(program, (const char *)call.code, stack + STACK_LIMIT_SIZE + RESERVE_SIZE + STACK_SIZE);
    ucontext_t function;
    getcontext(&function);
    function.uc_stack = (stack_t){.ss_sp = stack + STACK_LIMIT_SIZE, .ss_size = RESERVE_SIZE + STACK_SIZE};
    function.uc_link = &call.caller;
    makecontext(&function, enter_function, 0);
    if (swapcontext(&call.caller, &function) < 0) fail("cannot call a function");
    if (call.outcome != COMPLETE || is_stack_full) madvise(stack + STACK_LIMIT_SIZE, RESERVE_SIZE + STACK_SIZE, MADV_DONTNEED);     // more than 8 MB
    if (call.outcome == COMPLETE) check_memory(program->table);
    return call.outcome;
}
