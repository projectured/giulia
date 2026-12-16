// The executable `giulia`. It sends the command of an agent to the server. The server also starts it as
// the run process, which holds one program and runs its code. A program is the code file in shared
// memory and a program table of its own.
//
// The entry of the slot `n` is the address at `table + 8n`, and the mark of the slot is the byte at
// `table - n`. A function writes 1 into its mark when it starts. The marks lie in pages of their own,
// directly before the table.

#include <stddef.h>
#include <stdint.h>

typedef struct {
    const char *code;
    int64_t code_size;
    char **table;
    int64_t slot_count;
    char *marks;                        // the first page of the marks
    size_t marks_size;
} Program;

// Calls a function of one signature from outside of the language.
typedef void SignatureCode(char **table, const char *function, void *result, const void *arguments);

Program open_program(const char *code_path, int64_t slot_count);
void set_entry(Program *program, int64_t slot, int64_t offset);
const char *get_code(const Program *program, int64_t offset);

void run_tests(const char *code_path);
int run_client(int argument_count, char **arguments);

void read_numbers(int64_t *numbers, size_t count);
void write_numbers(const int64_t *numbers, size_t count);
void *allocate(size_t count, size_t size);
void *reallocate(void *memory, size_t size);
void *map_memory(size_t size, int protection, int flags);
_Noreturn void fail(const char *message);
