// An instance: a run process that keeps variables between its requests. The region of memory stays, so a value in a variable can point
// into it. A request is a function that the compiler made, in the form of a caller: it reads its arguments from a block and writes its value
// and the variables that it gives back into another block. `compiler/Request.gl` gives the offsets.
//
// A request takes effect completely, or not at all. Before the code runs, the instance makes a copy of itself, which waits on a pipe. When the
// code ends well, the instance writes `d` into the pipe, waits until the copy ends, and then answers. When it fails, the instance writes `f`,
// the outcome and why the run ended into the pipe, and ends. When the pipe closes before that message is complete, the instance died. In these
// two cases the copy is the instance now, with the variables from before the request: it answers that the request failed or that the instance
// crashed, and reads the next request. So each request gets one answer, and a death after `d` loses the instance with no answer.
//
// The request holds 64-bit numbers and texts. A text is the number of its bytes and then the bytes.
//   the start: the count of the slots and of the entries, the memory limit, and 1 when the instance makes a copy; then a slot and an
//              offset for each entry
//   evaluate:  1; the count of the slots, which can grow; the count of the new entries, and a slot and an offset for each, such as the
//              description of a type that the program did not make before; the offset of the code of the request; the time limit;
//              the count of the arguments and the size of their block; for each argument its name, offset and size; the size of the
//              value and the description of its type, which is empty when the request gives no value; the count of the variables that
//              it gives back and the size of the result block; for each of them its name, the offset of its flag, its offset and its size
//   forget:    2; the count of the names, and the names
//   state:     3
// The answers:
//   evaluate:  the outcome, the process, the count of the changed variables and their names, and a text: the value or why the run ended
//   forget:    the outcome and the process
//   state:     the process, the bytes of the region that the instance uses, the count of the variables and their names

#include "Runtime.h"
#include <errno.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

enum { REQUEST_EVALUATE = 1, REQUEST_FORGET = 2, REQUEST_STATE = 3 };

typedef struct {
    Text *name;
    char *bytes;
    int64_t size;
} Variable;

typedef struct {
    Text *name;
    int64_t flag_offset, offset, size;
} Place;

typedef struct {
    int64_t code_offset, time_limit;
    int64_t argument_count, argument_size;
    Place *arguments;                   // the flag offset of an argument is not used
    int64_t value_size;
    Text *description;
    int64_t result_count, result_size;
    Place *results;
} Evaluation;

static Program program;
static Variable *variables;
static int64_t variable_count;
static bool has_backup;

#ifdef TEST_POINTS
// A build for the tests stops the instance at the points that `GIULIA_TEST_POINTS` names, in its second request, as a kill from outside does. A list
// such as `2,13` stops the instance at one point and its copy at another.
static int64_t request_count;

static void stop_at_test_point(int point) {
    const char *points = getenv("GIULIA_TEST_POINTS");
    if (request_count != 2 || !points) return;
    for (const char *place = points; *place; place++)
        if ((place == points || place[-1] == ',') && atoi(place) == point) raise(SIGKILL);
}
#else
#define stop_at_test_point(point) ((void)0)
#endif

// Write into the pipe of the copy. A copy that is gone is no fault of the instance: return false.
static bool write_to_backup(int done, const void *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = write(done, bytes, size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0) return false;
        bytes = (const char *)bytes + count;
        size -= count;
    }
    return true;
}

static Variable *find_variable(const Text *name) {
    for (int64_t index = 0; index < variable_count; index++)
        if (variables[index].name->count == name->count && memcmp(variables[index].name->bytes, name->bytes, name->count) == 0)
            return &variables[index];
    return NULL;
}

static void set_variable(Text *name, const char *bytes, int64_t size) {
    Variable *variable = find_variable(name);
    if (!variable) {
        variables = reallocate(variables, (variable_count + 1) * sizeof *variables);
        variable = &variables[variable_count++];
        *variable = (Variable){.name = name};
    } else {
        free(name);
        free(variable->bytes);
    }
    variable->bytes = allocate(1, size);
    memcpy(variable->bytes, bytes, size);
    variable->size = size;
}

static void forget_variable(const Text *name) {
    Variable *variable = find_variable(name);
    if (!variable) return;
    free(variable->name);
    free(variable->bytes);
    *variable = variables[--variable_count];
}

// Give the bytes of all variables to the search for free memory, each at an offset of a multiple of 8, as on the stack: each value that a
// variable points to lives, and its page does not move. The bytes stay until the next call.
static void hold_variables(void) {
    static char *bytes;
    static int64_t room;
    int64_t size = 0;
    for (int64_t index = 0; index < variable_count; index++) size += (variables[index].size + 7) / 8 * 8;
    if (size > room) {
        room = 2 * size;
        bytes = reallocate(bytes, room);
    }
    if (size > 0) memset(bytes, 0, size);
    for (int64_t index = 0, offset = 0; index < variable_count; offset += (variables[index].size + 7) / 8 * 8, index++)
        memcpy(bytes + offset, variables[index].bytes, variables[index].size);
    hold_words(bytes, size);
}

static void write_number(int64_t number) { write_bytes(STDOUT_FILENO, &number, sizeof number); }

static void write_text(const char *bytes, int64_t size) {
    write_number(size);
    write_bytes(STDOUT_FILENO, bytes, size);
}

static Place *read_places(int64_t count, bool has_flag) {
    Place *places = allocate(count, sizeof *places);
    for (int64_t index = 0; index < count; index++) {
        places[index].name = read_text();
        places[index].flag_offset = has_flag ? read_number() : 0;
        places[index].offset = read_number();
        places[index].size = read_number();
    }
    return places;
}

static Evaluation read_evaluation(void) {
    grow_table(&program, read_number());
    read_entries(&program, STDIN_FILENO, read_number());
    Evaluation evaluation = {.code_offset = read_number(), .time_limit = read_number()};
    evaluation.argument_count = read_number();
    evaluation.argument_size = read_number();
    evaluation.arguments = read_places(evaluation.argument_count, false);
    evaluation.value_size = read_number();
    evaluation.description = read_text();
    evaluation.result_count = read_number();
    evaluation.result_size = read_number();
    evaluation.results = read_places(evaluation.result_count, true);
    return evaluation;
}

static void free_evaluation(Evaluation *evaluation) {
    for (int64_t index = 0; index < evaluation->argument_count; index++) free(evaluation->arguments[index].name);
    for (int64_t index = 0; index < evaluation->result_count; index++) free(evaluation->results[index].name);
    free(evaluation->arguments);
    free(evaluation->results);
    free(evaluation->description);
}

static void write_failure(enum Outcome outcome, const char *text, int64_t size) {
    write_number(outcome);
    write_number(getpid());
    write_number(0);
    write_text(text, size);
}

// The copy waits until the instance says how the request ended. Return only when the copy is the instance now. The copy writes the answer of
// a request that failed, so a death of the instance at any time gives one answer.
static void wait_as_backup(int done) {
    stop_at_test_point(12);
    char byte = 0;
    bool is_told = read_bytes(done, &byte, 1);
    if (is_told && byte == 'd') _exit(0);
    int64_t failure[2];
    char *fault = NULL;
    bool has_failure = is_told && read_bytes(done, failure, sizeof failure) && failure[1] >= 0 && (fault = malloc(failure[1] + 1)) &&
                       read_bytes(done, fault, failure[1]);
    close(done);
    stop_at_test_point(13);
    if (has_failure) write_failure((enum Outcome)failure[0], fault, failure[1]);
    else write_failure(CRASHED, "", 0);
    free(fault);
}

// Tell the copy that the request failed, and why, and end. The copy is the instance after this. When the copy is gone too, the instance ends
// with no answer, because its variables can hold a part of the request.
static _Noreturn void give_failure_to_backup(int done, enum Outcome outcome, const char *fault, int64_t size) {
    stop_at_test_point(9);
    int64_t failure[2] = {outcome, size};
    if (write_to_backup(done, "f", 1) && write_to_backup(done, failure, sizeof failure)) {
        stop_at_test_point(10);
        write_to_backup(done, fault, size);
    }
    stop_at_test_point(11);
    _exit(0);
}

static void evaluate(void) {
    Evaluation evaluation = read_evaluation();
    char *arguments = aligned_alloc(16, (evaluation.argument_size + 15) / 16 * 16 + 16);
    char *result = aligned_alloc(16, (evaluation.result_size + 15) / 16 * 16 + 16);
    if (!arguments || !result) fail("cannot get memory");
    memset(result, 0, evaluation.result_size);
    for (int64_t index = 0; index < evaluation.argument_count; index++) {
        Place *argument = &evaluation.arguments[index];
        Variable *variable = find_variable(argument->name);
        if (!variable || variable->size != argument->size) fail("the request names a variable that the instance does not have");
        memcpy(arguments + argument->offset, variable->bytes, argument->size);
    }
    int done[2] = {-1, -1};
#ifdef TEST_POINTS
    request_count++;
#endif
    stop_at_test_point(1);
    if (has_backup) {
        if (pipe(done) < 0) fail("cannot make a pipe");
        pid_t backup = fork();
        if (backup < 0) fail("cannot make a copy of the instance");
        if (backup == 0) {
            close(done[1]);
            wait_as_backup(done[0]);
            free(arguments);
            free(result);
            free_evaluation(&evaluation);
            return;
        }
        close(done[0]);
    }
    stop_at_test_point(2);
    hold_variables();
    enum Outcome outcome = call_function(&program, evaluation.code_offset, 0, result, arguments, evaluation.time_limit);
    if (outcome != COMPLETE) {
        int64_t size;
        const char *fault = get_fault(&size);
        if (has_backup) give_failure_to_backup(done[1], outcome, fault, size);
        write_failure(outcome, fault, size);
    } else {
        stop_at_test_point(3);
        // The print reads what the code made, so it comes before the first byte of the answer.
        char *text = NULL;
        size_t size = 0;
        if (evaluation.description->count > 0) print_value(evaluation.description->bytes, result, &text, &size);
        stop_at_test_point(4);
        // The copy ends before the first byte of the answer: after it, a death of the instance loses the instance, and no answer says that
        // the request took effect when it did not.
        if (has_backup) {
            write_to_backup(done[1], "d", 1);
            close(done[1]);
            stop_at_test_point(5);
            while (wait(NULL) < 0 && errno == EINTR) {}
        }
        stop_at_test_point(6);
        int64_t changed = 0;
        for (int64_t index = 0; index < evaluation.result_count; index++) changed += result[evaluation.results[index].flag_offset] & 1;
        write_number(COMPLETE);
        stop_at_test_point(7);
        write_number(getpid());
        write_number(changed);
        for (int64_t index = 0; index < evaluation.result_count; index++) {
            Place *place = &evaluation.results[index];
            if (result[place->flag_offset] & 1) {
                write_text(place->name->bytes, place->name->count);
                set_variable(place->name, result + place->offset, place->size);
                place->name = NULL;
            }
        }
        write_text(text ? text : "", size);
        free(text);
        stop_at_test_point(8);
    }
    free(arguments);
    free(result);
    free_evaluation(&evaluation);
}

static void answer_state(void) {
    write_number(getpid());
    write_number(get_used_memory());
    write_number(variable_count);
    for (int64_t index = 0; index < variable_count; index++) write_text(variables[index].name->bytes, variables[index].name->count);
}

void run_instance(const char *code_path) {
    signal(SIGCHLD, SIG_DFL);
    signal(SIGPIPE, SIG_IGN);           // a copy that is gone is no fault of the instance
    int64_t header[4];
    read_request(header, sizeof header);
    program = open_program(code_path, header[0]);
    read_entries(&program, STDIN_FILENO, header[1]);
    has_backup = header[3] != 0;
    prepare_calls(header[2]);
    keep_region();
    int64_t kind;
    while (read_bytes(STDIN_FILENO, &kind, sizeof kind)) {
        if (kind == REQUEST_EVALUATE) evaluate();
        else if (kind == REQUEST_FORGET) {
            int64_t count = read_number();
            for (int64_t index = 0; index < count; index++) {
                Text *name = read_text();
                forget_variable(name);
                free(name);
            }
            write_number(COMPLETE);
            write_number(getpid());
        } else if (kind == REQUEST_STATE) answer_state();
        else fail("the request has an unknown kind");
    }
}
