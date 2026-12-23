// Starts an executable: the small run process with a program of the language behind the end of its file, which `giulia build`
// (`server/Build.gl`) writes. The last 16 bytes of the file are the place of the list and the mark. The list has the header, a slot and a
// place for each block, the functions for the texts of values, the names of the types and of the blocks of methods for the texts of the run, the source, and the conditions that the
// code checks. The code starts at a full page. A file without the mark has no program.

#include "Runtime.h"
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdio.h>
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
    int64_t start_slot, start_caller;   // the start function, and the place in the code of the code that calls it from C
    int64_t form;
    int64_t code_place, code_size;      // in the file
    int64_t source_size;
    int64_t condition_size;             // the bytes of the conditions, behind the source
    int64_t text_type, array_type;      // the numbers of the types of the arguments, or 0 when the function takes none
    int64_t end_text_count;             // the functions for the texts of values
} ExecutableHeader;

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

// Ends a run that broke, with a line for the reason and a line for the program that the file holds, so that an agent can find its source.
_Noreturn static void stop_run(const char *reason, int reason_size) {
    char *source = allocate(executable.source_size + 1, 1);
    read_at(executable.file, source, executable.source_size, executable.source_place);
    source[executable.source_size] = 0;
    int program_size, branch_size;
    const char *program = find_source_line(source, "program ", &program_size);
    const char *branch = find_source_line(source, "branch ", &branch_size);
    // The reason is written with fwrite, because the text of an error can hold a 0 byte.
    fprintf(stderr, "%s: ", executable.name);
    fwrite(reason, 1, reason_size, stderr);
    fprintf(stderr, "\n%s: made from program %.*s of %.*s\n", executable.name, program_size, program, branch_size, branch);
    exit(1);
}

// Writes the text of a `print` to the standard output. The signal `SIGPIPE` ends the process when nobody reads a pipe any more. Another error, such as a full
// disk, ends the run, and no `catch` of the program sees it.
static void write_output(const char *bytes, int64_t size) {
    while (size > 0) {
        ssize_t count = write(STDOUT_FILENO, bytes, size);
        if (count >= 0) {
            bytes += count;
            size -= count;
        } else if (errno == EAGAIN) {
            // The process that started this one made the output a file without a wait.
            poll(&(struct pollfd){.fd = STDOUT_FILENO, .events = POLLOUT}, 1, -1);
        } else if (errno != EINTR) {
            char reason[120];
            stop_run(reason, snprintf(reason, sizeof reason, "cannot write the output: %.80s", strerror(errno)));
        }
    }
}

// Gives the text of a value with the function of the program for its type, which calls `showerror`. The build finds the types of the values that a run can need. For
// another one, such as an exception of the language in a field of a task, the text is the name of the type.
static void write_end_text(char **table, const char *value, char **text, size_t *size) {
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

// The reason of a broken condition or of a broken declaration with the names of the program of the build, from the conditions of the file: as
// the server writes it, for a `provides` with a value, with the name of the result and this value, and for a declaration that a call of a
// function broke, with the name of this function. NULL when the fault is none of these that the file has.
static char *describe_method_fault(int file, int64_t place, int64_t size, int64_t *reason_size) {
    const Fault *fault = get_fault();
    if (fault->kind != FAULT_REQUIRES && fault->kind != FAULT_PROVIDES && fault->kind != FAULT_DECLARES) return NULL;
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
        if (entry.kind != FAULT_PROVIDES || entry.name_size == 0 || fault->size == 0) {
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

// Runs the program behind the end of this file with the arguments of the command line, and ends the process with the exit code that the start
// function gives. Returns only when the file has no program.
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
    int64_t *entries = allocate(header.entry_count, 2 * sizeof *entries);
    read_at(file, entries, header.entry_count * 2 * sizeof *entries, list + sizeof header);
    for (int64_t index = 0; index < header.entry_count; index++) {
        int64_t slot = entries[2 * index], place = entries[2 * index + 1];
        if (slot < 1 || slot > program.slot_count || place < 0 || place >= header.code_size) fail("the list of this executable is not complete");
        program.table[slot] = (char *)program.code + place;
    }
    free(entries);
    int64_t texts_place = list + (int64_t)sizeof header + header.entry_count * 2 * (int64_t)sizeof(int64_t);
    executable.end_text_count = header.end_text_count;
    executable.end_texts = allocate(header.end_text_count + 1, sizeof(EndText));
    read_at(file, executable.end_texts, header.end_text_count * sizeof(EndText), texts_place);
    if (lseek(file, texts_place + header.end_text_count * (int64_t)sizeof(EndText), SEEK_SET) < 0) fail("cannot read the program of this executable");
    read_names(&program, file);
    executable.name = strrchr(arguments[0], '/') ? strrchr(arguments[0], '/') + 1 : arguments[0];
    executable.file = file;
    executable.source_place = lseek(file, 0, SEEK_CUR);
    executable.source_size = header.source_size;
    prepare_calls(find_region_size());
    set_output(write_output);
    set_value_print(write_end_text);
    take_interrupts();
    atexit(report_searches);

    Array *values = make_arguments(&header, argument_count - 1, arguments + 1);
    int64_t result = 0;
    enum Outcome outcome = call_function(&program, header.start_caller, header.start_slot, &result,
                                         header.form & TAKES_ARGUMENTS ? &values : NULL, 0);
    if (outcome != COMPLETE) {
        int64_t size;
        const char *reason = describe_method_fault(file, executable.source_place + header.source_size, header.condition_size, &size);
        if (!reason) reason = get_fault_reason(&size);
        stop_run(reason, (int)size);
    }
    if (!(header.form & GIVES_NUMBER)) exit(0);
    if (result < 0 || result > 255) {
        char reason[80];
        int size = snprintf(reason, sizeof reason, "the exit code %lld is not from 0 to 255", (long long)result);
        stop_run(reason, size);
    }
    exit((int)result);
}
