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
    program->names = allocate(slot_count + 1, sizeof(Text *));
}

static void free_program_names(Program *program) {
    for (int64_t slot = 0; slot <= program->slot_count; slot++) free(program->names[slot]);
    free(program->names);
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
    free_program_names(&old);
    close(old.code_file);
    clear_selections();
}

// The same code and the same names, with an empty table of its own.
Program copy_program(const Program *program) {
    Program copy = *program;
    make_table(&copy, program->slot_count);
    for (int64_t slot = 1; slot <= program->slot_count; slot++) {
        const Text *name = program->names[slot];
        if (!name) continue;
        copy.names[slot] = allocate(1, sizeof *name + name->count + 1);
        memcpy(copy.names[slot], name, sizeof *name + name->count);
    }
    return copy;
}

// Makes room for more slots. The table moves, so no function of the program can run meanwhile.
void grow_table(Program *program, int64_t slot_count) {
    if (slot_count <= program->slot_count) return;
    Program old = *program;
    make_table(program, slot_count);
    memcpy(program->table, old.table, (old.slot_count + 1) * sizeof(char *));
    memcpy(program->names, old.names, (old.slot_count + 1) * sizeof(Text *));
    munmap(old.marks, compute_table_size(&old));
    free(old.names);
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

// Gives a slot its name, in place of the one that it had.
void set_name(Program *program, int64_t slot, Text *name) {
    free(program->names[slot]);
    program->names[slot] = name;
}

// Reads the names of the slots after the entries: their count, and the slot and the text of each one. The text of a name ends with a zero byte.
void read_names(Program *program, int file) {
    int64_t count;
    if (!read_bytes(file, &count, sizeof count) || count < 0) fail("the request is not complete");
    for (int64_t index = 0; index < count; index++) {
        int64_t words[2];
        if (!read_bytes(file, words, sizeof words) || words[1] < 0) fail("the request is not complete");
        if (words[0] < 1 || words[0] > program->slot_count) fail("a name is outside the table");
        Text *name = allocate(1, sizeof *name + words[1] + 1);
        name->count = words[1];
        if (!read_bytes(file, name->bytes, words[1])) fail("the request is not complete");
        set_name(program, words[0], name);
    }
}

// The number of a type by the name that Julia prints of it, or 0 when the program has no slot of the type. No code of the program then reads the
// number.
int32_t find_type_number(const Program *program, const char *name) {
    size_t size = strlen(name);
    for (int64_t slot = 1; slot <= program->slot_count; slot++) {
        const Text *text = program->names[slot];
        if (text && (size_t)text->count == size && memcmp(text->bytes, name, size) == 0) return (int32_t)slot;
    }
    return 0;
}

// A value that a run process makes for a function of the program, outside of the region: the 8 bytes before it hold the number of its type,
// as for a value that the program makes. The search for free memory does not see memory outside of the region.
void *make_outside_value(int32_t type, size_t size) {
    char *memory = allocate(1, HEADER_SIZE + size);
    memcpy(memory, &type, sizeof type);
    return memory + HEADER_SIZE;
}

// A text for a function of the program, outside of the region, with a zero byte after it.
Text *make_outside_text(const Program *program, const char *bytes, int64_t count) {
    Text *text = make_outside_value(find_type_number(program, "String"), sizeof *text + (size_t)count + 1);
    text->count = count;
    memcpy(text->bytes, bytes, (size_t)count);
    return text;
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
