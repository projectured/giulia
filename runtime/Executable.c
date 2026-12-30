// Starts an executable: the small run process with a program of the language behind the end of its file, which `giulia build`
// (`server/Build.gl`) writes. The last 16 bytes of the file are the place of the list and the mark. The list has the header, a slot and a
// place for each block, the functions for the texts of values, the names of the types and of the blocks of methods for the texts of the run, the source, and the conditions that the
// code checks. The code starts at a full page. A file without the mark has no program.

#include "Runtime.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdio_ext.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

#define EXECUTABLE_MARK "giulia:1"
enum { END_SIZE = 16, MARK_SIZE = 8 };
static const size_t SMALLEST_REGION_SIZE = 1 << 20;
enum Form { TAKES_ARGUMENTS = 1, GIVES_NUMBER = 2 };

typedef struct {
    int64_t slot_count, entry_count;
    int64_t start_slot;
    int32_t start_caller, start_frame;  // the place in the code of the code that calls the start function from C, and the number of its frame
    int64_t form;
    int64_t code_place, code_size;      // in the file
    int64_t source_size;
    int64_t condition_size;             // the bytes of the conditions, behind the source
    int64_t text_type, array_type;      // the numbers of the types of the arguments, or 0 when the function takes none
    int64_t end_text_count;             // the functions for the texts of values
    int64_t instruction_sets;           // those of the processor that the code is for, or 0 for the code of each x86-64 processor
    int64_t frame_size;                 // the bytes of the other sizes of the frames, behind the conditions
    int64_t search_threads;             // the option `--search-threads` of the build, or 0
} ExecutableHeader;

// The block of a function: its slot, its place in the code, and the number of its first frame (`FrameSizes.h`).
typedef struct {
    int64_t slot;
    int32_t place, frame;
} BlockEntry;

// The function of the program that gives the text of a value in the reason of the end of a run: the number of the type, or 0 for each type, and the slot.
typedef struct {
    int64_t type, slot;
} EndText;

// A condition or a declaration that the code checks, as the build writes it: the kind of its fault, its first number, and the sizes of the
// reason and of the name of the result, which follow it. The reason of a declaration ends before the name of the C function.
typedef struct {
    int64_t kind, first, reason_size, name_size;
} ConditionEntry;

// The executable that runs: the name of its command, its file, and the place of its source.
static struct {
    const char *name;
    int file;
    int64_t source_place, source_size;
    EndText *end_texts;
    int64_t end_text_count;
} executable;

static void read_at(int file, void *bytes, size_t size, int64_t place) {
    if (pread(file, bytes, size, place) != (ssize_t)size) fail("cannot read the program of this executable");
}

// The file of this program. Without `/proc`, the path that started it.
static int open_own_file(void) {
    int file = open("/proc/self/exe", O_RDONLY | O_CLOEXEC);
    if (file < 0) file = open((const char *)getauxval(AT_EXECFN), O_RDONLY | O_CLOEXEC);
    return file;
}

// The place of the list of the program behind the end of a file, or -1 when the file has no program.
static int64_t find_list(int file) {
    struct stat status;
    char end[END_SIZE];
    if (fstat(file, &status) < 0 || status.st_size < END_SIZE) return -1;
    read_at(file, end, END_SIZE, status.st_size - END_SIZE);
    if (memcmp(end + END_SIZE - MARK_SIZE, EXECUTABLE_MARK, MARK_SIZE) != 0) return -1;
    int64_t place;
    memcpy(&place, end, sizeof place);
    return place;
}

// The arguments of the command line as a `Vector{String}`. They lie outside of the region, because a call starts with an empty region.
static Array *make_arguments(const ExecutableHeader *header, int count, char **texts) {
    Array *array = allocate_object(header->array_type, sizeof *array);
    int64_t *block = allocate_object(-header->array_type, ELEMENTS_START - HEADER_SIZE + count * sizeof(Text *));
    block[0] = count;
    Text **elements = (Text **)(block + 1);
    for (int index = 0; index < count; index++) {
        size_t size = strlen(texts[index]);
        elements[index] = allocate_object(header->text_type, sizeof(Text) + size + 1);
        elements[index]->count = size;
        memcpy(elements[index]->bytes, texts[index], size);
    }
    *array = (Array){(char *)elements, count, count};
    return array;
}

// The size of the region: the memory of the machine. When the system gives fewer addresses, because of `ulimit -v` or of the strict count of
// `vm.overcommit_memory = 2`, the half of the largest size that it gives. The other half is for the stack, the C libraries and the memory of C.
static size_t find_region_size(void) {
    size_t page = (size_t)sysconf(_SC_PAGESIZE);
    size_t size = (size_t)sysconf(_SC_PHYS_PAGES) * page;
    for (bool is_limited = false; size >= SMALLEST_REGION_SIZE; size = size / 2 / page * page, is_limited = true) {
        void *region = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
        if (region != MAP_FAILED) {
            munmap(region, size);
            return is_limited ? size / 2 / page * page : size;
        }
    }
    fail("the system gives no memory for the program");
}

#include "FrameSizes.h"

// The text of a line of the source, such as `main` of `branch main`.
static const char *find_source_line(const char *source, const char *head, int *size) {
    for (const char *line = source; *line; line = strchr(line, '\n') + 1) {
        const char *end = strchr(line, '\n');
        if (!end) break;
        if (strncmp(line, head, strlen(head)) == 0) {
            *size = (int)(end - line - strlen(head));
            return line + strlen(head);
        }
    }
    *size = 0;
    return "";
}

static bool empty_output_buffer(void);

// Writes the calls that waited at a fault, the innermost one first: the slot of each function, and the place behind the call in its code. When each task waits for
// another one, these are the calls of each task. Two points before a call say that the calls between it and the one before it are not known, because a `catch`
// threw the exception again. `giulia explain-fault` gives the names of the calls.
static void write_calls(const Fault *fault) {
    const WaitingCalls *list = fault->tasks.count ? fault->tasks.calls : &fault->calls;
    const char *start = "; calls";
    for (int64_t rest = fault->tasks.count ? fault->tasks.count : fault->calls.count > 0; rest > 0 && list < fault->tasks.calls + WAITING_TASK_LIMIT; rest--, list++) {
        fprintf(stderr, "%s", start);
        start = " |";
        for (int64_t place = 0; place < list->count && place < WAITING_CALL_LIMIT; place++) {
            int64_t index = find_call_index(list->count, place);
            int call = list->calls[index].call;
            fprintf(stderr, " %s%d:%x", call < 0 ? ".." : "", list->calls[index].slot, abs(call));
        }
        if (list->count > WAITING_CALL_LIMIT) fprintf(stderr, " (of %d)", (int)list->count);
    }
}

// Writes why a run broke: a line for the reason, which starts with `start`, and a line for the program that the file holds, so that an agent can find its source.
static void write_reason(const char *start, const char *reason, int reason_size, const Fault *fault) {
    empty_output_buffer();              // the text of the program comes before the reason
    char *source = allocate(executable.source_size + 1, 1);
    read_at(executable.file, source, executable.source_size, executable.source_place);
    source[executable.source_size] = 0;
    int program_size, branch_size;
    const char *program = find_source_line(source, "program ", &program_size);
    const char *branch = find_source_line(source, "branch ", &branch_size);
    // The reason is written with fwrite, because the text of an error can hold a 0 byte.
    fprintf(stderr, "%s: %s", executable.name, start);
    fwrite(reason, 1, reason_size, stderr);
    fprintf(stderr, "\n%s: made from program %.*s of %.*s", executable.name, program_size, program, branch_size, branch);
    if (fault) write_calls(fault);
    fprintf(stderr, "\n");
    free(source);
}

static void write_stop(const char *reason, int reason_size, const Fault *fault) { write_reason("", reason, reason_size, fault); }

// Writes a missing form that a handler takes, so that it does not stay hidden when a `catch` lets the program go on. A program can come to the same form at each key press, so a
// place comes one time. A call in a function of the library can miss a form for many types, so the place is the call with the text of the reason.
enum { MISSING_FORM_LIMIT = 1000 };
static void write_missing_form(const Fault *fault, const char *place) {
    static uint64_t written[MISSING_FORM_LIMIT];
    static int written_count;
    uint64_t number = (uint64_t)(uintptr_t)place;
    for (int64_t index = 0; index < fault->size; index++) number = (number ^ (unsigned char)fault->text[index]) * 1099511628211u;      // as FNV-1a
    for (int index = 0; index < written_count; index++)
        if (written[index] == number) return;
    if (written_count == MISSING_FORM_LIMIT) return;
    written[written_count++] = number;
    write_reason("a missing form: ", fault->text, (int)fault->size, fault);
    if (written_count == MISSING_FORM_LIMIT) fprintf(stderr, "%s: the program came to %d places with a missing form, and it writes no more of them\n", executable.name, written_count);
}

// Ends the process because the program can not go on.
_Noreturn static void stop_run(const char *reason, int reason_size) {
    write_stop(reason, reason_size, NULL);
    exit(1);
}

// The code in each empty place of the table. The build leaves a method out when the program can make no value for it, and the code of an open call still names its slot. So a run that
// comes here shows a fault of the build, and it must end with a clear reason, and not with a jump to a wrong address.
_Noreturn static void stop_at_missing_method(void) {
    const char *reason = "internal error: this file has no code for a method that the program selected. Please report it, and use `giulia run` for this program.";
    stop_run(reason, (int)strlen(reason));
}

const char *get_missing_method(void) { return (const char *)stop_at_missing_method; }

bool is_missing_method(const char *entry) { return entry == (const char *)stop_at_missing_method; }

static void fill_empty_places(Program *program) {
    for (int64_t slot = 1; slot <= program->slot_count; slot++)
        if (!program->table[slot]) program->table[slot] = (char *)stop_at_missing_method;
}

// The output of the program.
//
// The buffer is that of `stdout` of the C library, so the texts of the program and of a C library that uses `printf` come in the order of their calls. This
// process gives the memory of the buffer and also empties it: the C library loses text when a pipe does not wait, and it gives no reason at a full disk.
static char output_buffer[64 << 10];
static bool is_output_buffered;
static volatile bool is_writing;                             // a write of the file 1 is in work, so nobody knows how much of its text is out
enum { SAFE_PIECE_SIZE = 4096, SIGNAL_PATIENCE = 100 };      // a pipe with room takes this many bytes without a wait; milliseconds

// Writes all bytes into the file 1 or 2, and gives false at an error. The signal `SIGPIPE` ends the process when nobody reads a pipe any more.
static bool write_all(int file, const char *bytes, int64_t size) {
    is_writing = file == STDOUT_FILENO;
    while (size > 0) {
        ssize_t count = write(file, bytes, size);
        if (count >= 0) {
            bytes += count;
            size -= count;
        } else if (errno == EAGAIN) {
            // The process that started this one made the output a file without a wait.
            poll(&(struct pollfd){.fd = file, .events = POLLOUT}, 1, -1);
        } else if (errno != EINTR) {
            break;
        }
    }
    is_writing = false;
    return size == 0;
}

// Writes what the buffer holds. The code of a program can give `stdout` another buffer, and then the C library empties it.
static bool empty_output_buffer(void) {
    if (__fbufsize(stdout) != sizeof output_buffer) return fflush(stdout) == 0;
    size_t size = __fpending(stdout);
    if (size == 0) return true;
    bool is_written = write_all(STDOUT_FILENO, output_buffer, size);
    int error = errno;
    __fpurge(stdout);
    errno = error;
    return is_written;
}

// An error such as a full disk ends the run, and no `catch` of the program sees it.
_Noreturn static void stop_at_output_error(void) {
    char reason[120];
    int size = snprintf(reason, sizeof reason, "cannot write the output: %.80s", strerror(errno));
    if (errno == EPIPE) end_at_closed_pipe();
    __fpurge(stdout);
    stop_run(reason, size);
}

// Writes the buffer before the process ends by a signal, such as the `SIGTERM` of the command `timeout`. A pipe that nobody reads must not hold the process,
// so each piece goes out only when it needs no wait. A signal in the middle of a write leaves the rest of its text out, because no text must come twice. A
// handler of a signal can call all functions here.
static void write_last_output(void) {
    if (is_writing) return;
    const char *bytes = output_buffer;
    size_t size = __fbufsize(stdout) == sizeof output_buffer ? __fpending(stdout) : 0;
    while (size > 0 && poll(&(struct pollfd){.fd = STDOUT_FILENO, .events = POLLOUT}, 1, SIGNAL_PATIENCE) == 1) {
        ssize_t count = write(STDOUT_FILENO, bytes, size < SAFE_PIECE_SIZE ? size : SAFE_PIECE_SIZE);
        if (count <= 0) return;
        bytes += count;
        size -= count;
    }
}

static void finish_program_output(bool is_signal) {
    if (is_signal) write_last_output();
    else if (!empty_output_buffer()) stop_at_output_error();
}

// Takes the text of a `print`. A terminal gets it at once.
static void write_output(const char *bytes, int64_t size) {
    size_t room = __fbufsize(stdout);
    if (!is_output_buffered || size > (int64_t)(room - __fpending(stdout))) finish_program_output(false);
    if (is_output_buffered && size < (int64_t)room) fwrite_unlocked(bytes, 1, size, stdout);
    else if (!write_all(STDOUT_FILENO, bytes, size)) stop_at_output_error();
}

// Takes a text for `stderr`, which goes out at once. Nobody can read a text that the system does not take.
static void write_error_output(const char *bytes, int64_t size) {
    if (!write_all(STDERR_FILENO, bytes, size) && errno == EPIPE) end_at_closed_pipe();
}

static void end_at_signal(int number) {
    write_last_output();
    signal(number, SIG_DFL);
    raise(number);
}

static void prepare_output(void) {
    is_output_buffered = !isatty(STDOUT_FILENO);
    if (is_output_buffered) setvbuf(stdout, output_buffer, _IOFBF, sizeof output_buffer);
    set_output(write_output, write_error_output, finish_program_output);
    static const int signals[] = {SIGTERM, SIGHUP, SIGABRT, SIGBUS, SIGFPE, SIGILL};
    for (size_t index = 0; is_output_buffered && index < sizeof signals / sizeof *signals; index++) {
        struct sigaction before, end = {.sa_handler = end_at_signal, .sa_flags = SA_ONSTACK};
        if (sigaction(signals[index], NULL, &before) == 0 && before.sa_handler == SIG_DFL) sigaction(signals[index], &end, NULL);
    }
}

// Gives the text of a value with the function of the program for its type, which calls `showerror`. The build finds the types of the values that a run can need. For
// another one, such as an exception of the language in a field of a task, the text is the name of the type.
static void write_end_text(char **table, const char *value, char **text, size_t *size) {
    finish_output(false);               // the function can end the process, and then the text of the program is out
    int64_t type = *(const int32_t *)(value - HEADER_SIZE);
    for (int64_t index = 0; index < executable.end_text_count; index++) {
        const EndText *end_text = &executable.end_texts[index];
        if (end_text->type != type && end_text->type != 0) continue;
        const Text *made = ((const Text *(*)(char **, const char *))table[end_text->slot])(table, value);
        *size = (size_t)made->count;
        *text = reallocate(NULL, *size + 1);
        memcpy(*text, made->bytes, *size + 1);
        return;
    }
    *text = make_type_name(table, value);
    *size = *text ? strlen(*text) : 0;
}

// The reason of a broken condition, of a broken declaration or of the fault of a computed constant with the names of the program of the build, from the conditions of the file: as
// the server writes it, for a `provides` or the condition of a struct with a value, with the name of this value, and for a declaration that a call of a
// function broke, with the name of this function. NULL when the fault is none of these that the file has.
static char *describe_method_fault(int file, int64_t place, int64_t size, int64_t *reason_size) {
    const Fault *fault = get_fault();
    if (fault->kind != FAULT_REQUIRES && fault->kind != FAULT_PROVIDES && fault->kind != FAULT_MAINTAINS && fault->kind != FAULT_DECLARES &&
        fault->kind != FAULT_CONSTANT) return NULL;
    char *conditions = allocate(size + 1, 1);
    read_at(file, conditions, size, place);
    for (int64_t offset = 0; offset + (int64_t)sizeof(ConditionEntry) <= size;) {
        ConditionEntry entry;
        memcpy(&entry, conditions + offset, sizeof entry);
        const char *reason = conditions + offset + sizeof entry, *name = reason + entry.reason_size;
        offset += sizeof entry + entry.reason_size + entry.name_size;
        if (entry.kind != fault->kind || entry.first != fault->first) continue;
        if (entry.kind == FAULT_DECLARES && fault->size > 0) {
            char *text = allocate(entry.reason_size + fault->size + 4, 1);
            *reason_size = snprintf(text, entry.reason_size + fault->size + 4, "%.*s `%.*s`", (int)entry.reason_size, reason, (int)fault->size, fault->text);
            return text;
        }
        if ((entry.kind != FAULT_PROVIDES && entry.kind != FAULT_MAINTAINS) || entry.name_size == 0 || fault->size == 0) {
            *reason_size = entry.reason_size;
            return (char *)reason;
        }
        int64_t value_size = fault->size < 300 ? fault->size : 300;
        char *text = allocate(entry.reason_size + entry.name_size + value_size + 16, 1);
        int count = snprintf(text, entry.reason_size + entry.name_size + value_size + 16, "%.*s, with %.*s = %.*s", (int)entry.reason_size, reason,
                             (int)entry.name_size, name, (int)value_size, fault->text);
        *reason_size = count;
        return text;
    }
    return NULL;
}

// The reason of a fault that names no condition. The text of a thrown tuple starts with the name of its type, and the reason leaves this name out.
static const char *get_end_reason(int64_t *size) {
    const char *reason = get_fault_reason(size);
    const int64_t name_size = get_fault()->kind == FAULT_THROWN ? get_fault()->first / CONDITION_PLACE_UNIT : 0;
    *size -= name_size;
    return reason + name_size;
}

// Ends the process when the code of the file can use an instruction that this processor does not have.
static void check_processor(int64_t needed) {
    int64_t missing = needed & ~read_instruction_sets();
    if (!missing) return;
    char names[400], reason[600];
    write_instruction_sets(missing, names, sizeof names);
    int size = snprintf(reason, sizeof reason, "this processor does not have %s, and the code of this file is for the processor of the machine that built it; "
                        "`giulia build` with `--processor x86-64` makes a file for each x86-64 processor", names);
    stop_run(reason, size);
}

// Runs the program behind the end of this file with the arguments of the command line, then the functions of `atexit`, and ends the process with the exit code that the start
// function or an `exit` gives. Returns only when the file has no program.
void run_executable(int argument_count, char **arguments) {
    int file = open_own_file();
    if (file < 0) return;
    int64_t list = find_list(file);
    if (list < 0) {
        close(file);
        return;
    }
    ExecutableHeader header;
    read_at(file, &header, sizeof header, list);
    Program program = open_program_part(file, header.code_place, header.code_size, header.slot_count);
    BlockEntry *entries = allocate(header.entry_count + 1, sizeof *entries);
    read_at(file, entries, header.entry_count * sizeof *entries, list + sizeof header);
    for (int64_t index = 0; index < header.entry_count; index++) {
        int64_t slot = entries[index].slot, place = entries[index].place;
        if (slot < 1 || slot > program.slot_count || place < 0 || place >= header.code_size) fail("the list of this executable is not complete");
        program.table[slot] = (char *)program.code + place;
    }
    fill_empty_places(&program);
    int64_t texts_place = list + (int64_t)sizeof header + header.entry_count * (int64_t)sizeof *entries;
    executable.end_text_count = header.end_text_count;
    executable.end_texts = allocate(header.end_text_count + 1, sizeof(EndText));
    read_at(file, executable.end_texts, header.end_text_count * sizeof(EndText), texts_place);
    if (lseek(file, texts_place + header.end_text_count * (int64_t)sizeof(EndText), SEEK_SET) < 0) fail("cannot read the program of this executable");
    read_names(&program, file);
    executable.name = strrchr(arguments[0], '/') ? strrchr(arguments[0], '/') + 1 : arguments[0];
    executable.file = file;
    executable.source_place = lseek(file, 0, SEEK_CUR);
    executable.source_size = header.source_size;
    frames.code = program.code;
    entries[header.entry_count] = (BlockEntry){.place = header.start_caller, .frame = header.start_frame};
    frames.blocks = entries;
    frames.block_count = header.entry_count + 1;
    frames.code_size = header.code_size;
    frames.place = executable.source_place + header.source_size + header.condition_size;
    frames.size = header.frame_size;
    program.add_waiting_calls = add_executable_calls;
    program.lists_each_fault = true;
    check_processor(header.instruction_sets);
    allow_made_types();                 // the program of an executable never changes
    prepare_calls(find_region_size());
    if (!get_search_threads()) set_search_threads(header.search_threads);     // the variable of the person who runs the file is stronger
    prepare_output();
    set_value_print(write_end_text);
    // With the value `stop`, a missing form ends the run, also when a `catch` waits. So a comparison with stock Julia sees that the program went no other way.
    const char *missing_form = getenv("GIULIA_MISSING_FORM");
    if (!missing_form || strcmp(missing_form, "stop") != 0) throw_missing_forms(write_missing_form);
    take_interrupts();
    atexit(report_searches);

    Array *values = make_arguments(&header, argument_count - 1, arguments + 1);
    int64_t result = 0;
    enum Outcome outcome = call_function(&program, header.start_caller, header.start_slot, &result,
                                         header.form & TAKES_ARGUMENTS ? &values : NULL, 0);
    int64_t code = take_exit_code();
    if (code < 0 && outcome != COMPLETE) {
        int64_t size;
        const char *reason = describe_method_fault(file, executable.source_place + header.source_size, header.condition_size, &size);
        if (!reason) reason = get_end_reason(&size);
        write_stop(reason, (int)size, get_fault());
        code = 1;
    } else if (code < 0 && header.form & GIVES_NUMBER && (result < 0 || result > 255)) {
        char reason[80];
        int size = snprintf(reason, sizeof reason, "the exit code %lld is not from 0 to 255", (long long)result);
        write_stop(reason, size, NULL);
        code = 1;
    } else if (code < 0) code = header.form & GIVES_NUMBER ? result : 0;
    int64_t last_code = call_end_functions(true);
    finish_program_output(false);
    exit((int)(last_code < 0 ? code : last_code));
}
