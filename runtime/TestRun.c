// Runs tests. Each test runs in a copy of this process, so a test that crashes or never ends stops
// alone. The result of a test must depend on its code only: the time limit counts processor time, and
// the stack of a test always has the same size.
//
// The request and the answers are 64-bit numbers:
//   request: the header, then a slot and an offset for each entry, then the slot of each test
//   answer, one for each test when it ends: slot, outcome, signal, number of marks, marked slots

#include "Runtime.h"
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <ucontext.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count, test_count;
    int64_t caller_offset;              // the code that calls a function without arguments that gives a Bool
    int64_t time_limit;                 // in microseconds of processor time
    int64_t copy_count;                 // the number of tests that run at the same time
} RequestHeader;

enum Outcome { PASSED, FAILED, STACK_FULL, TIME_OVER, CRASHED };

// A copy of this process that runs one test. `process` is 0 when no test runs in this place.
typedef struct {
    pid_t process;
    int64_t slot;
    char *marks;                        // memory that this process and the copy share
} TestCopy;

// The limit is one page without access, at the end of the stack. One page is enough, because each
// function touches each page of its frame.
static const size_t STACK_SIZE = 8 << 20, STACK_LIMIT_SIZE = 4096, SIGNAL_STACK_SIZE = 64 << 10;

// What the copy needs after it changed to the stack of the test.
static struct {
    Program program;
    RequestHeader header;
    char *stack;                        // its first page is the limit
    int64_t slot;
} test;

static void enter_test(void) {
    SignatureCode *call = (SignatureCode *)get_code(&test.program, test.header.caller_offset);
    unsigned char result = 0;
    call(test.program.table, test.program.table[test.slot], &result, NULL);
    _exit(result ? PASSED : FAILED);
}

// Without `SA_RESETHAND`, a fault at another place would come here again and again.
static void handle_fault(int signal, siginfo_t *information, void *context) {
    (void)signal, (void)context;
    char *address = information->si_addr;
    if (address >= test.stack && address < test.stack + STACK_LIMIT_SIZE) _exit(STACK_FULL);
}

_Noreturn static void run_copy(const TestCopy *copy) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    if (mremap(copy->marks, test.program.marks_size, test.program.marks_size, MREMAP_MAYMOVE | MREMAP_FIXED, test.program.marks) == MAP_FAILED)
        fail("cannot move the marks");
    test.slot = copy->slot;

    // The handler needs a stack of its own, because the stack of the test is full when it runs.
    stack_t signal_stack = {.ss_sp = map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE), .ss_size = SIGNAL_STACK_SIZE};
    struct sigaction action = {.sa_sigaction = handle_fault, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESETHAND};
    sigaltstack(&signal_stack, NULL);
    sigaction(SIGSEGV, &action, NULL);

    struct itimerval limit = {.it_value = {test.header.time_limit / 1000000, test.header.time_limit % 1000000}};
    if (setitimer(ITIMER_PROF, &limit, NULL) < 0) fail("cannot set the time limit");

    ucontext_t context;
    getcontext(&context);
    context.uc_stack = (stack_t){.ss_sp = test.stack + STACK_LIMIT_SIZE, .ss_size = STACK_SIZE};
    makecontext(&context, enter_test, 0);
    setcontext(&context);
    fail("cannot start a test");
}

static TestCopy *find_copy(TestCopy *copies, pid_t process) {
    for (int64_t index = 0; index < test.header.copy_count; index++)
        if (copies[index].process == process) return &copies[index];
    return NULL;
}

static void start_test(TestCopy *copy, int64_t slot) {
    if (slot < 1 || slot > test.program.slot_count || !test.program.table[slot]) fail("a test has no code");
    memset(copy->marks, 0, test.program.marks_size);
    copy->slot = slot;
    copy->process = fork();
    if (copy->process < 0) fail("cannot make a copy of the process");
    if (copy->process == 0) run_copy(copy);
}

static void write_answer(const TestCopy *copy, int status, int64_t *answer) {
    int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    if (!signal && WEXITSTATUS(status) > STACK_FULL) fail("a copy could not run its test");
    answer[0] = copy->slot;
    answer[1] = signal == 0 ? WEXITSTATUS(status) : signal == SIGPROF ? TIME_OVER : CRASHED;
    answer[2] = answer[1] == CRASHED ? signal : 0;
    answer[3] = 0;
    for (int64_t slot = 1; slot <= test.program.slot_count; slot++)
        if (copy->marks[test.program.marks_size - slot]) answer[4 + answer[3]++] = slot;
    write_numbers(answer, 4 + answer[3]);
}

void run_tests(const char *code_path) {
    read_numbers((int64_t *)&test.header, sizeof test.header / sizeof(int64_t));
    RequestHeader header = test.header;
    if (header.copy_count < 1 || header.time_limit < 1) fail("the request has no limit");
    test.program = open_program(code_path, header.slot_count);
    int64_t *entries = allocate(header.entry_count, 2 * sizeof(int64_t)), *tests = allocate(header.test_count, sizeof(int64_t));
    read_numbers(entries, 2 * header.entry_count);
    read_numbers(tests, header.test_count);
    for (int64_t index = 0; index < header.entry_count; index++) set_entry(&test.program, entries[2 * index], entries[2 * index + 1]);

    test.stack = map_memory(STACK_LIMIT_SIZE + STACK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
    if (mprotect(test.stack + STACK_LIMIT_SIZE, STACK_SIZE, PROT_READ | PROT_WRITE) < 0) fail("cannot make the stack of the tests");
    TestCopy *copies = allocate(header.copy_count, sizeof(TestCopy));
    for (int64_t index = 0; index < header.copy_count; index++)
        copies[index].marks = map_memory(test.program.marks_size, PROT_READ | PROT_WRITE, MAP_SHARED);
    int64_t *answer = allocate(4 + header.slot_count, sizeof(int64_t));

    for (int64_t started = 0, ended = 0; ended < header.test_count;) {
        TestCopy *free_copy = find_copy(copies, 0);
        if (free_copy && started < header.test_count) {
            start_test(free_copy, tests[started++]);
            continue;
        }
        int status;
        pid_t process = wait(&status);
        if (process < 0 && errno == EINTR) continue;
        TestCopy *copy = process < 0 ? NULL : find_copy(copies, process);
        if (!copy) fail("cannot wait for a test");
        write_answer(copy, status, answer);
        copy->process = 0;
        ended++;
    }
}
