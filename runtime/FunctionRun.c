// Runs functions that get a text and give a text. Each call runs in a copy of this process, one after the other.
//
// The request holds 64-bit numbers and texts. A text is the number of its bytes and then the bytes.
//   the header
//   for each entry: a slot and an offset
//   for each C function: a slot, the library as a text, and the name as a text
//   for each call: the slot of the function, and the argument as a text
// The answer for each call: the outcome, the signal, the number of marks, the marked slots, and a text. The text is the result, or
// why the run ended.

#include "Runtime.h"
#include <dlfcn.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count, c_function_count, call_count;
    int64_t caller_offset;              // the code that calls a function with a text that gives a text
    int64_t time_limit;                 // in microseconds of processor time
    int64_t memory_limit;               // in bytes
} RequestHeader;

static RequestHeader header;
static Program program;

static void read_request(void *bytes, size_t size) {
    if (!read_bytes(STDIN_FILENO, bytes, size)) fail("the request is not complete");
}

static int64_t read_number(void) {
    int64_t number;
    read_request(&number, sizeof number);
    return number;
}

static Text *read_text(void) {
    int64_t count = read_number();
    Text *text = allocate(1, sizeof *text + count + 1);
    text->count = count;
    read_request(text->bytes, count);
    return text;
}

static void write_answer(enum Outcome outcome, int64_t signal, const char *text, int64_t size) {
    int64_t *answer = allocate(program.slot_count + 4, sizeof *answer), count = 3;
    answer[0] = outcome;
    answer[1] = signal;
    for (int64_t slot = 1; slot <= program.slot_count; slot++)
        if (((char *)program.table)[-slot]) answer[count++] = slot;
    answer[2] = count - 3;
    answer[count++] = size;
    write_bytes(STDOUT_FILENO, answer, count * sizeof *answer);
    write_bytes(STDOUT_FILENO, text, size);
    free(answer);
}

_Noreturn static void run_copy(int64_t slot, const Text *argument) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    const Text *result = NULL;
    enum Outcome outcome = call_function(&program, header.caller_offset, slot, &result, &argument, header.time_limit);
    int64_t size;
    const char *fault = get_fault(&size);
    if (outcome == COMPLETE) write_answer(outcome, 0, result->bytes, result->count);
    else write_answer(outcome, 0, fault, size);
    _exit(0);
}

// The address of a C function. The process keeps the library.
static void *find_c_function(const char *library, const char *name) {
    void *handle = dlopen(library, RTLD_NOW);
    void *address = handle ? dlsym(handle, name) : NULL;
    if (address) return address;
    fprintf(stderr, "%s\n", dlerror());
    fail("cannot find a C function");
}

void run_functions(const char *code_path) {
    signal(SIGCHLD, SIG_DFL);
    read_request(&header, sizeof header);
    program = open_program(code_path, header.slot_count);
    read_entries(&program, STDIN_FILENO, header.entry_count);
    for (int64_t index = 0; index < header.c_function_count; index++) {
        int64_t slot = read_number();
        Text *library = read_text(), *name = read_text();
        if (slot < 1 || slot > program.slot_count) fail("a slot is outside the table");
        program.table[slot] = find_c_function(library->bytes, name->bytes);
        free(library);
        free(name);
    }
    prepare_calls(header.memory_limit);
    for (int64_t index = 0; index < header.call_count; index++) {
        int64_t slot = read_number();
        Text *argument = read_text();
        if (slot < 1 || slot > program.slot_count || !program.table[slot]) fail("a function has no code");
        pid_t process = fork();
        if (process < 0) fail("cannot make a copy of the process");
        if (process == 0) run_copy(slot, argument);
        int status;
        if (waitpid(process, &status, 0) < 0) fail("cannot wait for a call");
        if (WIFSIGNALED(status)) write_answer(CRASHED, WTERMSIG(status), "", 0);
        else if (WEXITSTATUS(status) != 0) fail("a copy could not call its function");
        free(argument);
    }
}
