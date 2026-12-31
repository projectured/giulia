// Runs a program: `make_state` gives the first state, and `advance` gives each next one. The process prints
// one line of JSON for each state, one for each `print` of the program, before the line of the state of its step, and one for each new program of the
// branch. It takes a new program
// between two calls of `advance`, so one call never sees two versions.
//
// When `advance` stops at a limit, the state before the call is still there. The process then waits for
// an edit that changes the code, and calls `advance` with this state again.
//
// The server sends 64-bit numbers and texts:
//   at the start: the header, the place of each value in a state, the text of a state, and the name of the code file
//   then for each program: the message header, the name of a new code file or none, a slot and an offset for each entry
//   that changes, the names of the types and of the blocks of methods that the run reaches (their count, and the slot and the
//   text of each one), and the line to print
//
// A message with a new code file has an entry for each slot that the run can call, because each block has another
// offset in the new file.

#include "Runtime.h"
#include <errno.h>
#include <inttypes.h>
#include <math.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <time.h>

typedef struct {
    int64_t make_slot, make_caller;     // `make_state`, and the offset of the code for its signature
    int64_t advance_slot, advance_caller;
    int64_t pause;                      // in milliseconds, from the start of one call to the start of the next
    int64_t time_limit;                 // in microseconds of processor time, for each call
    int64_t search_threads;             // the option `--search-threads`, or 0
    int64_t state_size, value_count, text_size;
    int64_t name_size;                  // of the code file in the folder of the store
} RunHeader;

typedef struct {
    int64_t slot_count, entry_count, line_size;
    int64_t name_size;                  // of a new code file, or 0
    int64_t advance_caller;             // the offset of the code for the signature of `advance` in the new code file
} MessageHeader;

static int server;
static const char *store_folder;        // with a `/` at its end
static RunHeader header;
static Program program;
static int64_t *places;
static char *state_text;                // JSON, with the byte of its type in the place of each value
static int64_t called_step;             // the step of the state that the program computes now

static void read_from_server(void *bytes, size_t size) {
    if (!read_bytes(server, bytes, size)) fail("the server stopped, so the program stops too");
}

// The path of the code file whose name comes next from the server.
static char *read_code_path(int64_t name_size) {
    size_t folder_size = strlen(store_folder);
    char *path = allocate(folder_size + name_size + 1, 1);
    memcpy(path, store_folder, folder_size);
    read_from_server(path + folder_size, name_size);
    path[folder_size + name_size] = 0;
    return path;
}

static void end_line(void) {
    if (putchar('\n') == EOF || fflush(stdout) == EOF) fail("cannot write");
}

// Ends the line of a step. It is the last step when a person stopped it, also when the step ended before the stop arrived.
static void end_step_line(void) {
    end_line();
    if (has_stop_ended_run()) end_at_signal(SIGINT);
}

// The bytes are those of `STATE_TYPES` in `src/ProgramRun.jl`.
enum StateType { TYPE_INT = 1, TYPE_BOOL, TYPE_UINT8, TYPE_INT32, TYPE_UINT32, TYPE_UINT64, TYPE_INT8, TYPE_INT16, TYPE_UINT16, TYPE_FLOAT64,
                 TYPE_FLOAT32, TYPE_CHAR, TYPE_SYMBOL, TYPE_ADDRESS };

// A float in the form of `string` of Julia, which is a number of JSON. JSON has no number for `NaN`, `Inf` and `-Inf`, so they are texts.
static void print_float(double value, bool is_single) {
    char bytes[40];
    size_t size = write_float_text(bytes, value, is_single, false, 'e', false);
    bool is_number = isfinite(value);
    if (!is_number) putchar('"');
    fwrite(bytes, 1, size, stdout);
    if (!is_number) putchar('"');
}

// A text of `repr` as a text of JSON. The text of `repr` has no byte below 0x20.
static void print_json_text(const char *bytes, size_t size) {
    putchar('"');
    for (size_t index = 0; index < size; index++) {
        if (bytes[index] == '"' || bytes[index] == '\\') putchar('\\');
        putchar(bytes[index]);
    }
    putchar('"');
}

// A character as the text of JSON with `repr` of Julia, such as `"'a'"`.
static void print_character(uint32_t bits) {
    char bytes[24];
    print_json_text(bytes, write_character_text(bytes, bits));
}

// A symbol as the text of JSON with `repr` of Julia, such as `":size"`.
static void print_symbol(const Text *symbol) {
    size_t size;
    char *bytes = make_symbol_text(symbol, &size);
    print_json_text(bytes, size);
    free(bytes);
}

static void print_state(int64_t step, const char *state) {
    printf("{\"step\": %" PRId64 ", \"state\": ", step);
    const int64_t *place = places;
    for (int64_t index = 0; index < header.text_size; index++) {
        char character = state_text[index];
        const char *value = character < TYPE_INT || character > TYPE_ADDRESS ? NULL : state + *place++;
        switch (character) {
        case TYPE_INT: printf("%" PRId64, *(const int64_t *)value); break;
        case TYPE_BOOL: fputs(*value ? "true" : "false", stdout); break;
        case TYPE_UINT8: printf("%" PRIu8, *(const uint8_t *)value); break;
        case TYPE_INT32: printf("%" PRId32, *(const int32_t *)value); break;
        case TYPE_UINT32: printf("%" PRIu32, *(const uint32_t *)value); break;
        case TYPE_UINT64: printf("%" PRIu64, *(const uint64_t *)value); break;
        case TYPE_INT8: printf("%" PRId8, *(const int8_t *)value); break;
        case TYPE_INT16: printf("%" PRId16, *(const int16_t *)value); break;
        case TYPE_UINT16: printf("%" PRIu16, *(const uint16_t *)value); break;
        case TYPE_FLOAT64: print_float(*(const double *)value, false); break;
        case TYPE_FLOAT32: print_float(*(const float *)value, true); break;
        case TYPE_CHAR: print_character(*(const uint32_t *)value); break;
        case TYPE_SYMBOL: print_symbol(*(const Text *const *)value); break;
        case TYPE_ADDRESS: printf("0x%016" PRIx64, *(const uint64_t *)value); break;
        default: putchar(character);
        }
    }
    putchar('}');
    end_step_line();
}

// The number of bytes of the UTF-8 character at the start of some bytes, or 0 when there is none.
static int64_t get_character_size(const char *bytes, int64_t size) {
    unsigned char first = bytes[0], second = size > 1 ? bytes[1] : 0;
    int64_t count = first < 0x80 ? 1 : first < 0xc2 ? 0 : first < 0xe0 ? 2 : first < 0xf0 ? 3 : first < 0xf5 ? 4 : 0;
    // The second byte says whether the form is the shortest one, whether the code point is a half of a UTF-16 pair, and whether it is too large.
    if (count > size || (first == 0xe0 && second < 0xa0) || (first == 0xed && second > 0x9f) || (first == 0xf0 && second < 0x90) ||
        (first == 0xf4 && second > 0x8f))
        return 0;
    for (int64_t index = 1; index < count; index++)
        if (((unsigned char)bytes[index] & 0xc0) != 0x80) return 0;
    return count;
}

// The inside of a text of JSON for any bytes. A byte that is no part of a character becomes U+FFFD.
static void print_json_bytes(const char *bytes, int64_t size) {
    for (int64_t index = 0; index < size;) {
        int64_t count = get_character_size(bytes + index, size - index);
        if (count == 0) fputs("\\ufffd", stdout);
        else if (bytes[index] == '\n') fputs("\\n", stdout);
        else if (bytes[index] == '"' || bytes[index] == '\\') printf("\\%c", bytes[index]);
        else if ((unsigned char)bytes[index] < ' ') printf("\\u%04x", bytes[index]);
        else fwrite(bytes + index, 1, count, stdout);
        index += count > 0 ? count : 1;
    }
}

// The line of one text of the program.
static void print_text(const char *field, const char *bytes, int64_t size) {
    is_writing = true;
    printf("{\"step\": %" PRId64 ", \"%s\": \"", called_step, field);
    print_json_bytes(bytes, size);
    fputs("\"}", stdout);
    end_line();
    is_writing = false;
}

static void print_output(const char *bytes, int64_t size) { print_text("output", bytes, size); }
static void print_error_output(const char *bytes, int64_t size) { print_text("error_output", bytes, size); }

static void print_fault(int64_t step, enum Outcome outcome) {
    const char *name = outcome == STACK_FULL ? "stack_full" : outcome == TIME_OVER ? "time_over" : "stopped";
    printf("{\"step\": %" PRId64 ", \"fault\": \"%s\"", step, name);
    if (outcome == STOPPED) {
        int64_t size;
        const char *text = get_fault_reason(&size);
        fputs(", \"reason\": \"", stdout);
        print_json_bytes(text, size);
        putchar('"');
    }
    putchar('}');
    end_step_line();
}

// Prints the fault of the process of the server, whose first bytes are in the place of the header of a message, and ends the program.
static _Noreturn void end_with_fault(const MessageHeader *message) {
    fwrite((const char *)message + 2, 1, sizeof *message - 2, stdout);
    for (char byte; read_bytes(server, &byte, 1);) putchar(byte);
    exit(1);
}

// Takes a new program of the branch. Gives whether it changes code of the program that runs.
static bool take_message(void) {
    MessageHeader message;
    read_from_server(&message, sizeof message);
    if (!memcmp(&message, FAULT_START, sizeof FAULT_START - 1)) end_with_fault(&message);
    if (message.name_size > 0) {
        char *path = read_code_path(message.name_size);
        replace_code(&program, path, message.slot_count);
        free(path);
        header.advance_caller = message.advance_caller;
    } else grow_table(&program, message.slot_count);
    read_entries(&program, server, message.entry_count);
    read_names(&program, server);
    // The server can now take the old code away. When it stopped, the next read tells this.
    send(server, "", 1, MSG_NOSIGNAL);
    char *line = allocate(message.line_size, 1);
    read_from_server(line, message.line_size);
    fwrite(line, 1, message.line_size, stdout);
    end_line();
    free(line);
    return message.entry_count > 0;
}

static int64_t get_time(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return time.tv_sec * 1000 + time.tv_nsec / 1000000;
}

// Takes each message until the time of the next call. After a fault, this is the time of a change.
static void wait_for_call(int64_t time, bool has_fault) {
    for (;;) {
        int64_t rest = time - get_time();
        struct pollfd source = {.fd = server, .events = POLLIN};
        int count = poll(&source, 1, has_fault ? -1 : rest > 0 ? rest : 0);
        if (count < 0 && errno != EINTR) fail("cannot wait for the server");
        if (count == 0) return;
        if (count > 0 && take_message()) has_fault = false;
    }
}

// Calls the functions of `atexit` at the end of a step, whose values go away with it. An `exit` of one ends the program.
static void end_step(void) {
    int64_t code = call_end_functions(true);
    SERVER_PROGRAMS.take_outputs((const Machine *)program.table[0]);
    if (code >= 0) exit((int)code);
    finish_end_signal();
}

// Calls a function of the program. The text of the programs that it started comes before the text about the step. An `exit` ends the program with its code.
static enum Outcome call_step(int64_t caller, int64_t slot, char *result, const char *state) {
    enum Outcome outcome = call_function(&program, caller, slot, result, state, header.time_limit);
    SERVER_PROGRAMS.take_outputs((const Machine *)program.table[0]);
    int64_t code = take_exit_code();
    if (code >= 0 || outcome == SIGNALLED) {
        end_step();
        exit((int)code);
    }
    return outcome;
}

_Noreturn void run_program(int connection, const char *folder) {
    server = connection;
    store_folder = folder;
    read_from_server(&header, sizeof header);
    places = allocate(header.value_count, sizeof *places);
    read_from_server(places, header.value_count * sizeof *places);
    state_text = allocate(header.text_size, 1);
    read_from_server(state_text, header.text_size);
    char *code_path = read_code_path(header.name_size);
    program = open_program(code_path, 0);
    free(code_path);
    take_message();
    prepare_calls(MEMORY_LIMIT);
    if (header.search_threads) set_search_threads(header.search_threads);
    set_output(print_output, print_error_output, NULL);
    take_interrupts();
    take_end_signal();

    char *state = allocate(header.state_size, 1), *next_state = allocate(header.state_size, 1);
    enum Outcome outcome = call_step(header.make_caller, header.make_slot, state, NULL);
    if (outcome != COMPLETE) {
        print_fault(0, outcome);        // there is no state to wait with
        end_step();
        exit(1);
    }
    print_state(0, state);
    end_step();
    int64_t time = get_time();
    for (int64_t step = 1;;) {
        time += header.pause;
        wait_for_call(time, outcome != COMPLETE);
        time = get_time();
        called_step = step;
        outcome = call_step(header.advance_caller, header.advance_slot, next_state, state);
        if (outcome != COMPLETE) {
            print_fault(step, outcome);
            end_step();
            continue;
        }
        char *old_state = state;
        state = next_state;
        next_state = old_state;
        print_state(step++, state);
        end_step();
    }
}
