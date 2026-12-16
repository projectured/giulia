#include "Runtime.h"
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

static size_t round_to_pages(size_t size) {
    size_t page = sysconf(_SC_PAGESIZE);
    return (size + page - 1) / page * page;
}

Program open_program(const char *code_path, int64_t slot_count) {
    if (slot_count < 0) fail("the number of slots is negative");
    int file = open(code_path, O_RDONLY | O_CLOEXEC);
    struct stat status;
    if (file < 0 || fstat(file, &status) < 0) fail("cannot open the code file");
    const char *code = mmap(NULL, status.st_size, PROT_READ | PROT_EXEC, MAP_SHARED, file, 0);
    if (code == MAP_FAILED) fail("cannot map the code file");
    close(file);

    size_t marks_size = round_to_pages(slot_count + 1);
    char *marks = map_memory(marks_size + (slot_count + 1) * sizeof(char *), PROT_READ | PROT_WRITE, MAP_PRIVATE);
    return (Program){code, status.st_size, (char **)(marks + marks_size), slot_count, marks, marks_size};
}

void set_entry(Program *program, int64_t slot, int64_t offset) {
    if (slot < 1 || slot > program->slot_count) fail("a slot is outside the table");
    program->table[slot] = (char *)get_code(program, offset);
}

const char *get_code(const Program *program, int64_t offset) {
    if (offset < 0 || offset >= program->code_size) fail("an offset is outside the code file");
    return program->code + offset;
}
