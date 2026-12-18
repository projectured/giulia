// Starts an executable: this program with a program of the language behind the end of its file, which `giulia build` (`server/Build.gl`)
// writes. The last 16 bytes of the file are the place of the list and the mark. The list has the header, a slot and a place for each block,
// and the source. The code starts at a full page. A file without the mark is the command `giulia`.

#include "Runtime.h"
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <sys/stat.h>
#include <unistd.h>

#define EXECUTABLE_MARK "giulia:1"
enum { END_SIZE = 16, MARK_SIZE = 8 };
enum Form { TAKES_ARGUMENTS = 1, GIVES_NUMBER = 2 };

typedef struct {
    int64_t slot_count, entry_count;
    int64_t start_slot, start_caller;   // the start function, and the place in the code of the code that calls it from C
    int64_t form;
    int64_t code_place, code_size;      // in the file
    int64_t source_size;
} ExecutableHeader;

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
static Array *make_arguments(int count, char **texts) {
    Array *array = allocate(1, sizeof *array);
    Text **elements = allocate(count, sizeof *elements);
    for (int index = 0; index < count; index++) {
        size_t size = strlen(texts[index]);
        elements[index] = allocate(1, sizeof(Text) + size + 1);
        elements[index]->count = size;
        memcpy(elements[index]->bytes, texts[index], size);
    }
    *array = (Array){(char *)elements, count, count};
    return array;
}

static size_t get_machine_memory(void) { return (size_t)sysconf(_SC_PHYS_PAGES) * sysconf(_SC_PAGESIZE); }

_Noreturn static void stop_run(const char *name, enum Outcome outcome) {
    int64_t size;
    const char *text = get_fault(&size);
    if (outcome == STACK_FULL) text = "the stack is full", size = strlen(text);
    fprintf(stderr, "%s: %.*s\n", name, (int)size, text);
    exit(1);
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
    prepare_calls(get_machine_memory());

    const char *name = strrchr(arguments[0], '/') ? strrchr(arguments[0], '/') + 1 : arguments[0];
    Array *values = make_arguments(argument_count - 1, arguments + 1);
    int64_t result = 0;
    enum Outcome outcome = call_function(&program, header.start_caller, header.start_slot, &result,
                                         header.form & TAKES_ARGUMENTS ? &values : NULL, 0);
    if (outcome != COMPLETE) stop_run(name, outcome);
    if (!(header.form & GIVES_NUMBER)) exit(0);
    if (result < 0 || result > 255) {
        fprintf(stderr, "%s: the exit code %lld is not from 0 to 255\n", name, (long long)result);
        exit(1);
    }
    exit((int)result);
}
