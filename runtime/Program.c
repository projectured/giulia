#include "Runtime.h"
#include <errno.h>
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

// The table of a program, and each list with the names of its slots, has a place for each slot that a program can have, and after them for each type that a run can
// make (`MadeType.h`). A table then has the value of each constant, at the number of its slot. Only the pages that a program writes use memory, so a table never moves.
static const size_t NAMES_SPACE = PLACE_COUNT * sizeof(char *);
static const size_t TABLE_SPACE = (PLACE_COUNT + SLOT_LIMIT + 1) * sizeof(char *);

static size_t compute_marks_space(void) { return round_to_pages(PLACE_COUNT); }

static Text **map_names(void) { return map_memory(NAMES_SPACE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE); }

static void set_slot_count(Program *program, int64_t slot_count) {
    program->slot_count = slot_count;
    program->marks_size = round_to_pages(slot_count + 1);
    program->marks = (char *)program->table - program->marks_size;
}

static void make_table(Program *program, int64_t slot_count) {
    char *memory = map_memory(compute_marks_space() + TABLE_SPACE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    program->table = (char **)(memory + compute_marks_space());
    program->names = map_names();
    set_slot_count(program, slot_count);
}

static void free_table(Program *program) { munmap((char *)program->table - compute_marks_space(), compute_marks_space() + TABLE_SPACE); }

static void free_names(Text **names, int64_t slot_count) {
    for (int64_t slot = 1; slot <= slot_count; slot++) free(names[slot]);
    munmap(names, NAMES_SPACE);
}

// Gives a table the values of the constants that another table has.
static void copy_constant_list(char **copy, char **table, int64_t slot_count) {
    char **values = get_constant_list(copy), *const *others = get_constant_list(table);
    for (int64_t slot = 1; slot <= slot_count; slot++)
        if (others[slot]) values[slot] = others[slot];
}

static void copy_names(Text **copy, Text *const *names, int64_t slot_count) {
    for (int64_t slot = 1; slot <= slot_count; slot++) {
        const Text *name = names[slot];
        if (!name) continue;
        copy[slot] = allocate(1, sizeof *name + name->count + 1);
        memcpy(copy[slot], name, sizeof *name + name->count);
    }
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

// Asks the system to read a part of a file, and does not wait for it. The system reads no more for one request than its own read ahead, which is 128 kB as a rule, so there is a request for each
// such piece. A piece that is in the memory of the system costs no read.
static void request_file_part(int file, int64_t place, int64_t size) {
    static const int64_t PIECE_SIZE = 128 << 10;
    for (int64_t piece = 0; piece < size; piece += PIECE_SIZE) posix_fadvise(file, place + piece, PIECE_SIZE, POSIX_FADV_WILLNEED);
}

// Maps the code in a part of a file, which starts at a full page, with an empty table. This code never grows. A start uses code from each part of a large program, and without the request the
// first start after a while waits for the disk at each such page.
Program open_program_part(int file, int64_t place, int64_t size, int64_t slot_count) {
    if (slot_count < 0 || slot_count > SLOT_LIMIT || size <= 0) fail("the program of this file is not complete");
    Program program = {.code_file = file, .code_size = size, .code_space = size};
    request_file_part(file, place, size);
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
    copy_constant_list(program->table, old.table, old.slot_count < slot_count ? old.slot_count : slot_count);
    free_table(&old);
    free_names(old.names, old.slot_count);
    if (old.field_names) free_names(old.field_names, old.slot_count);
    close(old.code_file);
    clear_selections();
    forget_frames();
}

// Lets the table of a program have functions whose code is not there yet. The result is the start of `size` bytes without access for the entries of these functions
// (`make_late_entries`). They lie in front of the code, so a walk over the calls that wait takes none of them for the start of a block. The second half of the range of
// the code is for `late_file`, which gets the blocks of these functions. No entry can be in the table before this call.
char *make_room_for_late_code(Program *program, size_t size, int late_file) {
    size_t room = round_to_pages(size), half = CODE_SPACE / 2;
    char *start = map_memory(room + CODE_SPACE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE), *code = start + room;
    if (mmap(code, half, PROT_READ | PROT_EXEC, MAP_SHARED | MAP_FIXED, program->code_file, 0) == MAP_FAILED ||
        mmap(code + half, half, PROT_READ | PROT_EXEC, MAP_SHARED | MAP_FIXED, late_file, 0) == MAP_FAILED)
        fail("cannot map the late code");
    munmap((void *)program->code, CODE_SPACE);
    program->code = code;
    return start;
}

// The block at a place of the file of the late code.
const char *get_late_code(const Program *program, int64_t place) { return program->code + CODE_SPACE / 2 + place; }

// The same code and the same names, with an empty table of its own.
Program copy_program(const Program *program) {
    Program copy = *program;
    make_table(&copy, program->slot_count);
    copy_names(copy.names, program->names, program->slot_count);
    if (program->field_names) {
        copy.field_names = map_names();
        copy_names(copy.field_names, program->field_names, program->slot_count);
    }
    return copy;
}

// The same entries and values of constants in a table of its own, for the slots of the program and for `made_count` types that the run made.
char **copy_table(const Program *program, int64_t made_count) {
    char *memory = map_memory(compute_marks_space() + TABLE_SPACE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    char **table = (char **)(memory + compute_marks_space());
    memcpy(table, program->table, (program->slot_count + 1) * sizeof(char *));
    memcpy(table + SLOT_LIMIT + 1, program->table + SLOT_LIMIT + 1, made_count * sizeof(char *));
    copy_constant_list(table, program->table, program->slot_count);
    return table;
}

// Lets the program have more slots.
void grow_table(Program *program, int64_t slot_count) {
    if (slot_count > SLOT_LIMIT) fail("the number of slots is outside of its limits");
    if (slot_count > program->slot_count) set_slot_count(program, slot_count);
}

// Reads a slot and an offset for each entry, and writes them into the table. A slot can get another method or another description of a type.
void read_entries(Program *program, int file, int64_t entry_count) {
    clear_near_rows();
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
    if (place < 0 && !program->field_names) program->field_names = map_names();
    if (program->field_names) clear_selections();
    Text **names = place < 0 ? program->field_names : program->names;
    int64_t slot = place < 0 ? -place : place;
    free(names[slot]);
    names[slot] = name;
}

// Gives the bytes of a file in small parts from larger pieces, because a program has two small parts for each name, and an editor has 100,000 names.
// A pipe can not take bytes back, so the reader takes no piece from it. A piece is small, because its pages on the stack stay in the process.
typedef struct {
    int file;
    bool takes_pieces;
    size_t place, end;                  // the bytes of the piece that the reader did not give yet
    char bytes[1 << 13];
} PieceReader;

// Gives false when the file ends before.
static bool take_bytes(PieceReader *reader, void *bytes, size_t size) {
    if (!reader->takes_pieces) return read_bytes(reader->file, bytes, size);
    while (size > 0) {
        if (reader->place == reader->end) {
            ssize_t count = read(reader->file, reader->bytes, sizeof reader->bytes);
            if (count < 0 && errno == EINTR) continue;
            if (count < 0) fail("cannot read");
            if (count == 0) {
                errno = 0;
                return false;
            }
            reader->place = 0;
            reader->end = count;
        }
        size_t part = reader->end - reader->place < size ? reader->end - reader->place : size;
        memcpy(bytes, reader->bytes + reader->place, part);
        reader->place += part;
        bytes = (char *)bytes + part;
        size -= part;
    }
    return true;
}

// Puts the place of the file behind the last byte that the reader gave.
static void end_pieces(PieceReader *reader) {
    if (reader->place < reader->end && lseek(reader->file, (off_t)reader->place - (off_t)reader->end, SEEK_CUR) < 0) fail("cannot go back in the file of the names");
}

// Reads the names after the entries: their count, and the place and the text of each one. The text of a name ends with a zero byte. The place of the
// file is then behind the last name.
void read_names(Program *program, int file) {
    PieceReader reader;
    reader.file = file;
    reader.takes_pieces = lseek(file, 0, SEEK_CUR) >= 0;
    if (!reader.takes_pieces) errno = 0;        // a pipe is no error of the system
    reader.place = reader.end = 0;
    int64_t count;
    if (!take_bytes(&reader, &count, sizeof count) || count < 0) fail("the request is not complete");
    for (int64_t index = 0; index < count; index++) {
        int64_t words[2];
        if (!take_bytes(&reader, words, sizeof words) || words[1] < 0) fail("the request is not complete");
        if (!has_name_place(words[0], program->slot_count)) fail("a name is outside the table");
        Text *name = allocate(1, sizeof *name + words[1] + 1);
        name->count = words[1];
        if (!take_bytes(&reader, name->bytes, words[1])) fail("the request is not complete");
        set_name(program, words[0], name);
    }
    end_pieces(&reader);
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
