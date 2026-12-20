// Calls a function of a program. What the function does must not depend on the machine: its stack always
// has the same size, and its time limit counts processor time. A function that breaks a limit stops,
// and the process continues after the call.

#include "Runtime.h"
#include <signal.h>
#include <sys/mman.h>
#include <sys/time.h>
#include <time.h>
#include <ucontext.h>

// The stack ends with one page without access. One page is enough, because each function touches each
// page of its frame.
static const size_t STACK_SIZE = 8 << 20, STACK_LIMIT_SIZE = 4096, SIGNAL_STACK_SIZE = 64 << 10;

static char *stack;                     // its first page is the limit

static struct {
    SignatureCode *code;
    char **table;
    const char *function;
    void *result;
    const void *arguments;
    int64_t time_limit;
    ucontext_t caller;
    volatile enum Outcome outcome;
} call;

static void set_time_limit(int64_t microseconds) {
    struct itimerval limit = {.it_value = {microseconds / 1000000, microseconds % 1000000}};
    if (setitimer(ITIMER_PROF, &limit, NULL) < 0) fail("cannot set the time limit");
}

// Runs on the stack of the call. The limit ends here, so no signal can come after the return.
static void enter_function(void) {
    set_time_limit(call.time_limit);
    call.code(call.table, call.function, call.result, call.arguments);
    set_time_limit(0);
}

// Leaves the function. Its machine code holds nothing that a later call needs.
static void stop_function(int number, siginfo_t *information, void *context) {
    (void)context;
    char *address = information->si_addr;
    if (number == SIGSEGV && (address < stack || address >= stack + STACK_LIMIT_SIZE)) {
        signal(number, SIG_DFL);        // a fault of the compiler; it happens again and ends the process
        return;
    }
    set_time_limit(0);
    call.outcome = number == SIGPROF ? TIME_OVER : STACK_FULL;
    setcontext(&call.caller);
}

// Ends the run from inside of the function.
static void leave_function(void) {
    set_time_limit(0);
    call.outcome = STOPPED;
    setcontext(&call.caller);
}

// Copies of the process keep what this function does.
void prepare_calls(size_t memory_size) {
    prepare_pages(memory_size, leave_function);
    stack = map_memory(STACK_LIMIT_SIZE + STACK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
    if (mprotect(stack + STACK_LIMIT_SIZE, STACK_SIZE, PROT_READ | PROT_WRITE) < 0) fail("cannot make a stack");
    // The handler needs a stack of its own, because the stack of the function can be full.
    stack_t signal_stack = {.ss_sp = map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE), .ss_size = SIGNAL_STACK_SIZE};
    struct sigaction action = {.sa_sigaction = stop_function, .sa_flags = SA_SIGINFO | SA_ONSTACK};
    if (sigaltstack(&signal_stack, NULL) < 0 || sigaction(SIGSEGV, &action, NULL) < 0 || sigaction(SIGPROF, &action, NULL) < 0)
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
    call.code = (SignatureCode *)get_code(program, caller_offset);
    call.table = program->table;
    call.function = program->table[slot];
    call.result = result;
    call.arguments = arguments;
    call.time_limit = time_limit;
    call.outcome = COMPLETE;
    start_run(program, stack + STACK_LIMIT_SIZE + STACK_SIZE);
    ucontext_t function;
    getcontext(&function);
    function.uc_stack = (stack_t){.ss_sp = stack + STACK_LIMIT_SIZE, .ss_size = STACK_SIZE};
    function.uc_link = &call.caller;
    makecontext(&function, enter_function, 0);
    if (swapcontext(&call.caller, &function) < 0) fail("cannot call a function");
    if (call.outcome != COMPLETE) madvise(stack + STACK_LIMIT_SIZE, STACK_SIZE, MADV_DONTNEED);     // a full stack has 8 MB
    if (call.outcome == COMPLETE) check_memory(program->table);
    return call.outcome;
}
