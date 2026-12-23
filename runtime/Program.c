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
    if (!program->field_names) return;
    for (int64_t slot = 0; slot <= program->slot_count; slot++) free(program->field_names[slot]);
    free(program->field_names);
}

static Text **copy_names(Text *const *names, int64_t slot_count) {
    Text **copy = allocate(slot_count + 1, sizeof *copy);
    for (int64_t slot = 1; slot <= slot_count; slot++) {
        const Text *name = names[slot];
        if (!name) continue;
        copy[slot] = allocate(1, sizeof *name + name->count + 1);
        memcpy(copy[slot], name, sizeof *name + name->count);
    }
    return copy;
}

Program open_program(const char *code_path, int64_t slot_count) {
    if (slot_count < 0 || slot_count > SLOT_LIMIT) fail("the number of slots is outside of its limits");
    Program program = {.code_file = open(code_path, O_RDONLY | O_CLOEXEC), .add_waiting_calls = add_waiting_calls};
    if (program.code_file < 0) fail("cannot open the code file");
    // A new server waits for this lock before it writes into the place of old code, and `collect` deletes no
    // code file that a process holds this lock of.
    if (flock(program.code_file, LOCK_SH) < 0) fail("cannot lock the code file");
    program.code_space = CODE_SPACE;
    program.code = mmap(NULL, CODE_SPACE, PROT_READ | PROT_EXEC, MAP_SHARED, program.code_file, 0);
    if (program.code == MAP_FAILED) fail("cannot map the code file");
    make_table(&program, slot_count);
    return program;
}

// Maps the code in a part of a file, which starts at a full page, with an empty table. This code never grows.
Program open_program_part(int file, int64_t place, int64_t size, int64_t slot_count) {
    if (slot_count < 0 || slot_count > SLOT_LIMIT || size <= 0) fail("the program of this file is not complete");
    Program program = {.code_file = file, .code_size = size, .code_space = size};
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
    forget_frames();
}

// The same code and the same names, with an empty table of its own.
Program copy_program(const Program *program) {
    Program copy = *program;
    make_table(&copy, program->slot_count);
    free(copy.names);
    copy.names = copy_names(program->names, program->slot_count);
    if (program->field_names) copy.field_names = copy_names(program->field_names, program->slot_count);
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
    if (!old.field_names) return;
    program->field_names = allocate(slot_count + 1, sizeof(Text *));
    memcpy(program->field_names, old.field_names, (old.slot_count + 1) * sizeof(Text *));
    free(old.field_names);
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

// Whether a program has the place of a name: the name of a slot, or with the negative number of the slot of a type the names of its fields.
bool has_name_place(int64_t place, int64_t slot_count) { return place != 0 && place >= -slot_count && place <= slot_count; }

// Puts a name into its place, instead of the one that was there. The table of selections holds the places of the fields for the old names, so it
// starts again.
void set_name(Program *program, int64_t place, Text *name) {
    if (place < 0 && !program->field_names) program->field_names = allocate(program->slot_count + 1, sizeof(Text *));
    if (program->field_names) clear_selections();
    Text **names = place < 0 ? program->field_names : program->names;
    int64_t slot = place < 0 ? -place : place;
    free(names[slot]);
    names[slot] = name;
}

// Reads the names after the entries: their count, and the place and the text of each one. The text of a name ends with a zero byte.
void read_names(Program *program, int file) {
    int64_t count;
    if (!read_bytes(file, &count, sizeof count) || count < 0) fail("the request is not complete");
    for (int64_t index = 0; index < count; index++) {
        int64_t words[2];
        if (!read_bytes(file, words, sizeof words) || words[1] < 0) fail("the request is not complete");
        if (!has_name_place(words[0], program->slot_count)) fail("a name is outside the table");
        Text *name = allocate(1, sizeof *name + words[1] + 1);
        name->count = words[1];
        if (!read_bytes(file, name->bytes, words[1])) fail("the request is not complete");
        set_name(program, words[0], name);
    }
}

// Whether an address lies in the code of the program, and not in a C function.
bool is_program_code(const Program *program, const char *address) { return address >= program->code && address < program->code + program->code_space; }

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
