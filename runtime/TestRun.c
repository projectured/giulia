// Runs tests. Each test runs in a copy of this process, so a test that crashes stops alone.
//
// The request and the answers are 64-bit numbers:
//   request: the header, then a slot and an offset for each entry, then the names of the types among them (their count, and the slot, the
//   size and the bytes of each name), then for each test its slot, and 1 when it declares an effect outside of the program, or 0
//   answer, one for each test when it ends: slot, outcome, signal, how long the outcome holds (`RESULT_STAYS` and the others), the kind of the
//   fault and its two numbers, size of the text of the fault, number of marks, number of the numbers of the selections, size of the inputs, marked
//   slots, the selections, the inputs, the calls that waited (the count of them, and the slot and the place of each one that `WaitingCalls` holds), and
//   then the text of the fault. The inputs and this text are bytes that fill whole numbers. A test that did not stop has no fault, of the kind 0. A test with a full stack has no fault
//   either, but it has the calls. The outcome of a test whose stack was full, also when a `catch` took the exception, holds only for this run, because it depends on the
//   size of the frames in the code.
//
// With late code, the server makes the code of some functions only when a test calls them (`LateCode.c`). They have no entry in the request, because the exchange
// has their slots. A test that calls such a function whose code the server can not make has the outcome `UNMADE`, and the first number of its fault is the slot.
//
// A selection is a row that a call with values of open types added to the table of selections: the slot of `select`, the number of the
// places of the call, and the type at each place. A row with the slot 0 says what a type that the test made is (`record_made_types`). An input is a question of the test about a file of the machine (`Input.c`).

#include "Runtime.h"
#include <errno.h>
#include <signal.h>
#include <stdio.h>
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

enum { ANSWER_HEADER_COUNT = 11 };      // the numbers before the marked slots
enum { FAULT_TEXT_LIMIT = 1024 };       // a longer text of a fault loses its end
enum { SELECTION_LIMIT = 1 << 20 };     // the numbers of the selections of one test; a test that needs more stops
enum { INPUT_SIZE = 1 << 24 };          // the bytes of the inputs of one test; a test that needs more stops

// A copy of this process that runs one test. `process` is 0 when no test runs in this place. The copy and this process share the
// memory of the marks, of the selections, of the inputs and of the fault. The first number of `selections` is the number of the numbers after it, and that of
// `inputs` the number of the bytes after it. The selections can name types that the test made, and the rows that say what these are come only at the end of the run. So a
// copy without `has_record` gives no selections, and its outcome holds only for this run: one that crashed, one that a C function ended, or one whose record can not name
// something, has no room, or would name made types with very long names.
typedef struct {
    pid_t process;
    int64_t slot;
    char *marks;
    int64_t *selections, *inputs;
    struct { bool has_record, has_failed, read_types; int64_t unmade_slot, validity, kind, first, second, size; WaitingCalls calls; WaitingTasks tasks; char bytes[FAULT_TEXT_LIMIT]; } *fault;
} TestCopy;

// How long the outcome of a test holds: until a name of its record changes, or the same for a run that used something outside of the program or whose search for free
// memory made a `WeakRef` empty. Each other number is an outcome that holds only for this run, with the reason: the copy did not come to the end of its work, its stack was
// full, the names of its made types are very long, or its record can not name something.
enum { RESULT_STAYS, RESULT_CAN_BE_OLD, RESULT_FOR_ONE_RUN, RESULT_OF_FULL_STACK, RESULT_OF_LONG_NAMES, RESULT_OF_UNNAMED_TYPE };

static RequestHeader header;
// A test of the request. One that declares an effect outside of the program has the clocks of the system.
typedef struct { int64_t slot, has_outside_effect; } RequestedTest;

static Program program;
static struct {
    Exchange *exchange;                 // NULL without late code
    int64_t taken_count;                // how many of the late functions that are ready the table has
} late;
static int answer_file;                 // the number of the file of the answers; a copy closes it

static const TestCopy *running_test;    // in the process of a test and in each copy that the test makes of it

// Gives the code of a late function that a test calls. Each copy of the process has a table of its own.
static const char *find_late_function(int64_t index) {
    int64_t slot = get_late_slot(late.exchange, index), place = wait_for_late_code(late.exchange, index);
    if (place < 0) {
        running_test->fault->unmade_slot = slot;
        return NULL;
    }
    return program.table[slot] = (char *)get_late_code(&program, place);
}

static void prepare_late_code(int exchange_file, int late_file) {
    late.exchange = open_exchange(exchange_file);
    int64_t count = count_late_functions(late.exchange);
    char *entries = make_room_for_late_code(&program, compute_late_entry_size(count), late_file);
    make_late_entries(entries, count, find_late_function);
    close(exchange_file);
    close(late_file);
    for (int64_t index = 0; index < count; index++) {
        int64_t slot = get_late_slot(late.exchange, index);
        if (slot < 1 || slot > program.slot_count) fail("a slot is outside the table");
        program.table[slot] = (char *)get_late_entry(entries, index);
    }
}

// Puts the late functions that are ready into the table, so that the next test does not ask for them.
static void take_late_code(void) {
    for (int64_t index; (index = get_ready_function(late.exchange, late.taken_count)) >= 0; late.taken_count++)
        program.table[get_late_slot(late.exchange, index)] = (char *)get_late_code(&program, get_late_place(late.exchange, index));
}

_Noreturn static void run_copy(const TestCopy *copy, bool has_outside_effect) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    mark_failure(&copy->fault->has_failed);
    close(answer_file);
    if (has_outside_effect) end_programs_with_process();
    if (mremap(copy->marks, program.marks_size, program.marks_size, MREMAP_MAYMOVE | MREMAP_FIXED, program.marks) == MAP_FAILED)
        fail("cannot move the marks");
    record_selections(copy->selections, SELECTION_LIMIT);
    record_inputs((char *)copy->inputs, INPUT_SIZE);
    use_test_clock(!has_outside_effect);
    running_test = copy;
    unsigned char result = 0;
    enum Outcome outcome = call_function(&program, header.caller_offset, copy->slot, &result, NULL, header.time_limit);
    if (outcome == UNMADE) _exit(UNMADE);
    const Fault *fault = get_fault();
    if (outcome == STOPPED || outcome == STACK_FULL) copy->fault->calls = fault->calls;
    if (outcome == STOPPED) {
        copy->fault->kind = fault->kind;
        copy->fault->first = fault->first;
        copy->fault->second = fault->second;
        copy->fault->tasks = fault->tasks;
        copy->fault->size = fault->size < FAULT_TEXT_LIMIT ? fault->size : FAULT_TEXT_LIMIT;
        memcpy(copy->fault->bytes, fault->text, copy->fault->size);
    }
    // They are a part of the test, but only its function says whether it passed.
    call_end_functions(true);
    record_made_types();
    copy->fault->validity = was_stack_full() ? RESULT_OF_FULL_STACK : has_long_names() ? RESULT_OF_LONG_NAMES : has_unnamed_need() ? RESULT_OF_UNNAMED_TYPE :
                            was_reference_emptied() || was_outside_used() ? RESULT_CAN_BE_OLD : RESULT_STAYS;
    copy->fault->has_record = !has_long_names() && !has_unnamed_need();
    copy->fault->read_types = has_known_types();
    _exit(outcome == COMPLETE && !result ? FAILED : outcome);
}

static TestCopy *find_copy(TestCopy *copies, pid_t process) {
    for (int64_t index = 0; index < header.copy_count; index++)
        if (copies[index].process == process) return &copies[index];
    return NULL;
}

static void start_test(TestCopy *copy, const RequestedTest *test) {
    int64_t slot = test->slot;
    if (late.exchange) take_late_code();
    if (slot < 1 || slot > program.slot_count || !program.table[slot]) fail("a test has no code");
    memset(copy->marks, 0, program.marks_size);
    memset(copy->fault, 0, sizeof *copy->fault);
    copy->fault->validity = RESULT_FOR_ONE_RUN;
    copy->selections[0] = copy->inputs[0] = 0;
    copy->slot = slot;
    copy->process = make_copy();
    if (copy->process == 0) run_copy(copy, test->has_outside_effect);
}

static void write_answer(const TestCopy *copy, int status, int64_t *answer) {
    int signal = WIFSIGNALED(status) ? WTERMSIG(status) : 0;
    bool is_unmade = copy->fault->unmade_slot != 0;     // also when only a process that the test made called the function
    if (!is_unmade && copy->fault->has_failed) fail("a copy could not run its test");
    // The copy did not come to the end of its work, so its status is that of a C function such as `exit`, and the function of the test gave no value.
    bool has_c_end = !is_unmade && !signal && copy->fault->validity == RESULT_FOR_ONE_RUN;
    if (has_c_end && !copy->fault->kind) {
        copy->fault->kind = FAULT_FILE;
        copy->fault->size = snprintf(copy->fault->bytes, FAULT_TEXT_LIMIT, "a C function ended the process of the test with the status %d", WEXITSTATUS(status));
    }
    answer[0] = copy->slot;
    answer[1] = signal ? CRASHED : has_c_end ? STOPPED : WEXITSTATUS(status);
    answer[2] = signal;
    answer[3] = copy->fault->validity;
    answer[4] = copy->fault->kind;
    answer[5] = copy->fault->first;
    answer[6] = copy->fault->second;
    answer[7] = copy->fault->size;
    if (is_unmade) {
        answer[1] = UNMADE;
        answer[5] = copy->fault->unmade_slot;
    }
    int64_t mark_count = 0;
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (copy->marks[program.marks_size - slot]) answer[ANSWER_HEADER_COUNT + mark_count++] = slot;
    answer[8] = mark_count;
    answer[9] = copy->fault->has_record ? copy->selections[0] : 0;
    answer[10] = copy->inputs[0];
    write_bytes(answer_file, answer, (ANSWER_HEADER_COUNT + mark_count) * sizeof *answer);
    write_bytes(answer_file, copy->selections + 1, answer[9] * sizeof *answer);
    write_bytes(answer_file, copy->inputs + 1, (answer[10] + 7) / 8 * 8);
    int64_t calls[WAITING_CALL_NUMBERS];
    write_bytes(answer_file, calls, get_call_numbers(&copy->fault->calls, calls) * sizeof *calls);
    const WaitingTasks *tasks = &copy->fault->tasks;
    write_bytes(answer_file, &tasks->count, sizeof tasks->count);
    for (int64_t index = 0; index < tasks->count && index < WAITING_TASK_LIMIT; index++)
        write_bytes(answer_file, calls, get_call_numbers(&tasks->calls[index], calls) * sizeof *calls);
    write_bytes(answer_file, copy->fault->bytes, (copy->fault->size + 7) / 8 * 8);
}

void run_tests(const char *code_path, const char *agent_folder, int exchange_file, int late_file) {
    signal(SIGCHLD, SIG_DFL);           // without this, `wait` finds no copy when the parent process ignores the signal
    if (!read_bytes(STDIN_FILENO, &header, sizeof header)) fail("the request is not complete");
    if (header.copy_count < 1 || header.time_limit < 1) fail("the request has no limit");
    program = open_program(code_path, header.slot_count);
    if (exchange_file >= 0) prepare_late_code(exchange_file, late_file);
    enter_agent_folder(agent_folder);
    read_entries(&program, STDIN_FILENO, header.entry_count);
    read_names(&program, STDIN_FILENO);
    RequestedTest *tests = allocate(header.test_count, sizeof *tests);
    if (!read_bytes(STDIN_FILENO, tests, header.test_count * sizeof *tests)) fail("the request is not complete");
    empty_file(STDIN_FILENO);
    answer_file = take_answer_file();

    prepare_calls(MEMORY_LIMIT);
    allow_made_types();
    TestCopy *copies = allocate(header.copy_count, sizeof *copies);
    for (int64_t index = 0; index < header.copy_count; index++) {
        copies[index].marks = map_memory(program.marks_size, PROT_READ | PROT_WRITE, MAP_SHARED);
        copies[index].selections = map_memory(SELECTION_LIMIT * sizeof(int64_t), PROT_READ | PROT_WRITE, MAP_SHARED);
        copies[index].inputs = map_memory(INPUT_SIZE, PROT_READ | PROT_WRITE, MAP_SHARED);
        copies[index].fault = map_memory(sizeof *copies[index].fault, PROT_READ | PROT_WRITE, MAP_SHARED);
    }
    int64_t *answer = allocate(ANSWER_HEADER_COUNT + header.slot_count, sizeof *answer);

    for (int64_t started = 0, ended = 0; ended < header.test_count;) {
        TestCopy *free_copy = find_copy(copies, 0);
        if (free_copy && started < header.test_count) {
            start_test(free_copy, &tests[started++]);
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
        // Most requests have no test that makes a type. After the first such test, the next copies get the types of the program from here.
        if (copy->fault->read_types && started < header.test_count && !has_known_types()) read_known_types(&program);
    }
}
