// Runs functions that get a text and give a text. Each call runs in a copy of this process, one after the other.
//
// The request holds 64-bit numbers and texts. A text is the number of its bytes and then the bytes.
//   the header
//   for each entry: a slot and an offset
//   the number of the names of the types among the entries, and for each one its slot and its text
//   for each call: the slot of the function, and the argument as a text
// The answer for each call: the outcome, the signal, the number of marks, the marked slots, the kind of the fault and its two numbers, the calls that
// waited at the fault (the count of them, and the slot and the place of each one that `WaitingCalls` holds), and a text. The text is the result, or the text of the fault. A call that ended well has no fault, of the kind 0.

#include "Runtime.h"
#include <signal.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count, call_count;
    int64_t caller_offset;              // the code that calls a function with a text that gives a text
    int64_t time_limit;                 // in microseconds of processor time
    int64_t memory_limit;               // in bytes
    int64_t text_type;                  // the number of the type of the arguments
    int64_t has_test_clock;             // 1 when each call has the clock, the random numbers and the files of a test
} RequestHeader;

static RequestHeader header;
static Program program;
static int answer_file;                 // the number of the file of the answers

static void write_answer(enum Outcome outcome, int64_t signal, const Fault *fault, const char *text, int64_t size) {
    static const WaitingCalls no_calls;
    int64_t *answer = allocate(program.slot_count + 7 + WAITING_CALL_NUMBERS, sizeof *answer), count = 3;
    answer[0] = outcome;
    answer[1] = signal;
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (((char *)program.table)[-slot]) answer[count++] = slot;
    answer[2] = count - 3;
    answer[count++] = fault ? fault->kind : 0;
    answer[count++] = fault ? fault->first : 0;
    answer[count++] = fault ? fault->second : 0;
    count += get_call_numbers(fault ? &fault->calls : &no_calls, answer + count);
    answer[count++] = size;
    write_bytes(answer_file, answer, count * sizeof *answer);
    write_bytes(answer_file, text, size);
    free(answer);
}

_Noreturn static void run_copy(int64_t slot, const Text *argument) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    empty_file(STDIN_FILENO);           // the rest of the request is no input of the function
    take_interrupts();                  // the functions of the tests send the signal
    use_test_clock(header.has_test_clock);
    const Text *result = NULL;
    enum Outcome outcome = call_function(&program, header.caller_offset, slot, &result, &argument, header.time_limit);
    const Fault *fault = get_fault();
    if (outcome == COMPLETE) write_answer(outcome, 0, NULL, result->bytes, result->count);
    else write_answer(outcome, 0, fault, fault->text, fault->size);
    _exit(0);
}

void run_functions(const char *code_path) {
    signal(SIGCHLD, SIG_DFL);
    answer_file = take_answer_file();
    read_request(&header, sizeof header);
    program = open_program(code_path, header.slot_count);
    read_entries(&program, STDIN_FILENO, header.entry_count);
    read_names(&program, STDIN_FILENO);
    prepare_calls(header.memory_limit);
    allow_made_types();
    for (int64_t index = 0; index < header.call_count; index++) {
        int64_t slot = read_number();
        int64_t size = read_number();
        Text *argument = allocate_object(header.text_type, sizeof *argument + size + 1);
        argument->count = size;
        read_request(argument->bytes, size);
        if (slot < 1 || slot > program.slot_count || !program.table[slot]) fail("a function has no code");
        pid_t process = fork();
        if (process < 0) fail("cannot make a copy of the process");
        if (process == 0) run_copy(slot, argument);
        int status;
        if (waitpid(process, &status, 0) < 0) fail("cannot wait for a call");
        if (WIFSIGNALED(status)) write_answer(CRASHED, WTERMSIG(status), NULL, "", 0);
        else if (WEXITSTATUS(status) != 0) fail("a copy could not call its function");
        free_object(argument);
    }
}
