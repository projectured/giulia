// The executable `giulia`. It sends the command of an agent to the server. For `giulia run`, it then runs
// the program itself. The server also starts it as the run process of tests. Both hold one program: the code
// file in shared memory, and a program table of their own.
//
// The entry of the slot `n` is the address at `table + 8n`, and the mark of the slot is the byte at
// `table - n`. A function writes 1 into its mark when it starts. The marks lie in pages of their own,
// directly before the table. The first slot is 1, and the entry of the slot 0 holds the machine of
// `Machine.c`.

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct {
    int code_file;
    const char *code;
    int64_t code_size;                  // what the process knows; the file can be larger now
    char **table;
    int64_t slot_count;
    char *marks;                        // the first page of the marks
    size_t marks_size;
} Program;

// A text of the language. A zero byte is after the bytes.
typedef struct {
    int64_t count;
    char bytes[];
} Text;

// Calls a function of one signature from outside of the language.
typedef void SignatureCode(char **table, const char *function, void *result, const void *arguments);

// How a call ended. A test passes when its call is complete and gives `true`. `STOPPED` is a program that ended its run, such as
// with `error` or with an index outside of an array.
enum Outcome { COMPLETE, PASSED = COMPLETE, FAILED, STACK_FULL, TIME_OVER, STOPPED, CRASHED };

// The memory that one run can use. It is the same on each machine, so that a run does not depend on the machine.
#define MEMORY_LIMIT ((size_t)4 << 30)

Program open_program(const char *code_path, int64_t slot_count);
void grow_table(Program *program, int64_t slot_count);
void read_entries(Program *program, int file, int64_t entry_count);
const char *get_code(Program *program, int64_t offset);

void prepare_calls(size_t memory_size);
enum Outcome call_function(Program *program, int64_t caller_offset, int64_t slot, void *result, const void *arguments, int64_t time_limit);

_Noreturn void stop_run(void);

void prepare_memory(size_t size);
void start_run(Program *program);
const char *get_fault(int64_t *size);

void run_tests(const char *code_path);
void run_functions(const char *code_path);
int run_client(int argument_count, char **arguments);
_Noreturn void run_program(int connection, const char *code_path);

bool read_bytes(int file, void *bytes, size_t size);
void write_bytes(int file, const void *bytes, size_t size);
void *allocate(size_t count, size_t size);
void *reallocate(void *memory, size_t size);
void *map_memory(size_t size, int protection, int flags);
_Noreturn void fail(const char *message);
