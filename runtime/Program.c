#include "Runtime.h"
#include <fcntl.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

// The compiler puts new code at the end of the code file while a program runs. So the process maps a
// range of addresses that is much larger than the file. It uses no memory for the part after the end.
static const size_t CODE_SPACE = (size_t)64 << 30;

static size_t round_to_pages(size_t size) {
    size_t page = sysconf(_SC_PAGESIZE);
    return (size + page - 1) / page * page;
}

static size_t compute_table_size(const Program *program) {
    return program->marks_size + (program->slot_count + 1) * sizeof(char *);
}

static void make_table(Program *program, int64_t slot_count) {
    program->slot_count = slot_count;
    program->marks_size = round_to_pages(slot_count + 1);
    program->marks = map_memory(compute_table_size(program), PROT_READ | PROT_WRITE, MAP_PRIVATE);
    program->table = (char **)(program->marks + program->marks_size);
}

Program open_program(const char *code_path, int64_t slot_count) {
    if (slot_count < 0) fail("the number of slots is negative");
    Program program = {.code_file = open(code_path, O_RDONLY | O_CLOEXEC)};
    if (program.code_file < 0) fail("cannot open the code file");
    // A new server waits for this lock before it writes into the place of old code, and `collect` deletes no
    // code file that a process holds this lock of.
    if (flock(program.code_file, LOCK_SH) < 0) fail("cannot lock the code file");
    program.code = mmap(NULL, CODE_SPACE, PROT_READ | PROT_EXEC, MAP_SHARED, program.code_file, 0);
    if (program.code == MAP_FAILED) fail("cannot map the code file");
    make_table(&program, slot_count);
    return program;
}

// Maps the code in a part of a file, which starts at a full page, with an empty table. This code never grows.
Program open_program_part(int file, int64_t place, int64_t size, int64_t slot_count) {
    if (slot_count < 0 || size <= 0) fail("the program of this file is not complete");
    Program program = {.code_file = file, .code_size = size};
    program.code = mmap(NULL, size, PROT_READ | PROT_EXEC, MAP_PRIVATE, file, place);
    if (program.code == MAP_FAILED) fail("cannot map the code");
    make_table(&program, slot_count);
    return program;
}

// Takes the code of another code file, with an empty table. The code of the old file can not run after this, so
// its lock ends.
void replace_code(Program *program, const char *code_path, int64_t slot_count) {
    Program old = *program;
    *program = open_program(code_path, slot_count);
    munmap((void *)old.code, CODE_SPACE);
    munmap(old.marks, compute_table_size(&old));
    close(old.code_file);
    clear_selections();
}

// The same code with an empty table of its own.
Program copy_program(const Program *program) {
    Program copy = *program;
    make_table(&copy, program->slot_count);
    return copy;
}

// Makes room for more slots. The table moves, so no function of the program can run meanwhile.
void grow_table(Program *program, int64_t slot_count) {
    if (slot_count <= program->slot_count) return;
    Program old = *program;
    make_table(program, slot_count);
    memcpy(program->table, old.table, (old.slot_count + 1) * sizeof(char *));
    munmap(old.marks, compute_table_size(&old));
}

// Reads a slot and an offset for each entry, and writes them into the table.
void read_entries(Program *program, int file, int64_t entry_count) {
    int64_t *entries = allocate(entry_count, 2 * sizeof(int64_t));
    if (!read_bytes(file, entries, entry_count * 2 * sizeof(int64_t))) fail("the request is not complete");
    for (int64_t index = 0; index < entry_count; index++) {
        int64_t slot = entries[2 * index];
        if (slot < 1 || slot > program->slot_count) fail("a slot is outside the table");
        program->table[slot] = (char *)get_code(program, entries[2 * index + 1]);
    }
    free(entries);
}

// Whether an offset lies in the code file.
bool has_code(Program *program, int64_t offset) {
    if (offset >= program->code_size) {
        struct stat status;
        if (fstat(program->code_file, &status) < 0) fail("cannot read the size of the code file");
        program->code_size = status.st_size;
    }
    return offset >= 0 && offset < program->code_size;
}

const char *get_code(Program *program, int64_t offset) {
    if (!has_code(program, offset)) fail("an offset is outside the code file");
    return program->code + offset;
}
