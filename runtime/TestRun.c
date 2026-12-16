// Runs tests. Each test runs in a copy of this process, so a test that crashes stops alone.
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
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count, test_count;
    int64_t caller_offset;              // the code that calls a function without arguments that gives a Bool
    int64_t time_limit;                 // in microseconds of processor time
    int64_t copy_count;                 // the number of tests that run at the same time
} RequestHeader;

// A copy of this process that runs one test. `process` is 0 when no test runs in this place.
typedef struct {
    pid_t process;
    int64_t slot;
    char *marks;                        // memory that this process and the copy share
} TestCopy;

static RequestHeader header;
static Program program;

_Noreturn static void run_copy(const TestCopy *copy) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    if (mremap(copy->marks, program.marks_size, program.marks_size, MREMAP_MAYMOVE | MREMAP_FIXED, program.marks) == MAP_FAILED)
        fail("cannot move the marks");
    unsigned char result = 0;
    enum Outcome outcome = call_function(&program, header.caller_offset, copy->slot, &result, NULL, header.time_limit);
    _exit(outcome == COMPLETE && !result ? FAILED : outcome);
}

static TestCopy *find_copy(TestCopy *copies, pid_t process) {
    for (int64_t index = 0; index < header.copy_count; index++)
        if (copies[index].process == process) return &copies[index];
    return NULL;
}

static void start_test(TestCopy *copy, int64_t slot) {
    if (slot < 1 || slot > program.slot_count || !program.table[slot]) fail("a test has no code");
    memset(copy->marks, 0, program.marks_size);
    copy->slot = slot;
    copy->process = fork();
    if (copy->process < 0) fail("cannot make a copy of the process");
    if (copy->process == 0) run_copy(copy);
}

static void write_answer(const TestCopy *copy, int status, int64_t *answer) {
    int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    if (!signal && WEXITSTATUS(status) >= CRASHED) fail("a copy could not run its test");
    answer[0] = copy->slot;
    answer[1] = signal ? CRASHED : WEXITSTATUS(status);
    answer[2] = signal;
    answer[3] = 0;
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (copy->marks[program.marks_size - slot]) answer[4 + answer[3]++] = slot;
    write_bytes(STDOUT_FILENO, answer, (4 + answer[3]) * sizeof *answer);
}

void run_tests(const char *code_path) {
    signal(SIGCHLD, SIG_DFL);           // without this, `wait` finds no copy when the parent process ignores the signal
    if (!read_bytes(STDIN_FILENO, &header, sizeof header)) fail("the request is not complete");
    if (header.copy_count < 1 || header.time_limit < 1) fail("the request has no limit");
    program = open_program(code_path, header.slot_count);
    read_entries(&program, STDIN_FILENO, header.entry_count);
    int64_t *tests = allocate(header.test_count, sizeof *tests);
    if (!read_bytes(STDIN_FILENO, tests, header.test_count * sizeof *tests)) fail("the request is not complete");

    prepare_calls(MEMORY_LIMIT);
    TestCopy *copies = allocate(header.copy_count, sizeof *copies);
    for (int64_t index = 0; index < header.copy_count; index++)
        copies[index].marks = map_memory(program.marks_size, PROT_READ | PROT_WRITE, MAP_SHARED);
    int64_t *answer = allocate(4 + header.slot_count, sizeof *answer);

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
