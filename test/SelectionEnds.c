// Ends the work on the table of selections after 1, 2, 3 … instructions, as the time limit of a run can do it, and then asks for each row, as the next step of a program does. A wrong answer,
// and a read or a write behind the end of the memory, is an error. `NearRowTest.jl` compiles this file, which has the code of `runtime/Machine.c` in it.
//
// The processor stops after each instruction (the trap flag). The memory comes from this file, so no end comes in the middle of a function of the C library. Each part of the memory ends at a
// page without access, and a part that was given back has no access.
#define _GNU_SOURCE
#include <setjmp.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <ucontext.h>
#include <unistd.h>
#include <x86intrin.h>

static void *take_memory(size_t count, size_t size);
static void *change_memory(void *memory, size_t size);
static void give_memory(void *memory);
#define allocate take_memory
#define reallocate change_memory
#define free give_memory
#include "../runtime/Machine.c"

// The other files of the run process are not here. The linker leaves out each function that needs them, but not this one.
void fail(const char *message) {
    puts(message);
    exit(3);
}

enum { MOST_PARTS = 200, MOST_ROWS = 60, MORE_ROWS = 60, OTHER_NUMBERS = 200, TRAP_FLAG = 0x100 };

static struct { char *start, *memory; size_t room, size; } parts[MOST_PARTS];
static int part_count;
static volatile bool is_in_memory;      // no end comes here

static void *map_part(size_t size) {
    if (part_count == MOST_PARTS) _exit(3);
    size_t room = (size + 4095) / 4096 * 4096;
    char *start = mmap(NULL, room + 4096, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (start == MAP_FAILED || mprotect(start + room, 4096, PROT_NONE) < 0) _exit(3);
    parts[part_count].start = start;
    parts[part_count].room = room;
    parts[part_count].size = size;
    return parts[part_count++].memory = start + room - size;
}

static void give_memory(void *memory) {
    if (!memory) return;
    is_in_memory = true;
    for (int index = 0; index < part_count; index++)
        if (parts[index].memory == memory) mprotect(parts[index].start, parts[index].room, PROT_NONE);
    is_in_memory = false;
}

static void *take_memory(size_t count, size_t size) {
    is_in_memory = true;
    void *memory = map_part(count * size);
    is_in_memory = false;
    return memory;
}

static void *change_memory(void *memory, size_t size) {
    is_in_memory = true;
    char *changed = map_part(size);
    for (int index = 0; index < part_count; index++)
        if (memory && parts[index].memory == memory) memcpy(changed, memory, parts[index].size < size ? parts[index].size : size);
    is_in_memory = false;
    // The old part keeps its access. The C library gives it back before it gives the new one, and no instruction of `Machine.c` lies between the two.
    return changed;
}

static sigjmp_buf next_step;
static volatile int64_t instructions_left;
static int64_t row_count, end_place;    // of this round, for the report

static void take_instruction(int number, siginfo_t *information, void *context) {
    (void)number, (void)information;
    if (is_in_memory || --instructions_left > 0) return;
    ((ucontext_t *)context)->uc_mcontext.gregs[REG_EFL] &= ~TRAP_FLAG;
    siglongjmp(next_step, 1);
}

static void report_access(int number) {
    (void)number;
    printf("with %" PRId64 " rows, an end after %" PRId64 " instructions: the next step uses memory that the table does not have\n", row_count, end_place);
    fflush(stdout);
    _exit(1);
}

static char *program_table[1];

// There are only two kinds of calls, so many keys differ only in their numbers.
static int64_t get_key_size(int64_t number) { return number % 2 + 1; }
static const int64_t *get_methods(int64_t number) { return (const int64_t *)(8 * (number % 2 + 1)); }      // only an address

// The row for a number in the table of selections, or NULL.
static const Selection *find_row(int64_t number) {
    int64_t count = get_key_size(number), *key = make_key_room(count);
    for (int64_t index = 0; index < count; index++) key[index] = 100 * number + index;
    const Selection *row = selection_room ? find_selection_row(program_table, get_methods(number), key, count) : NULL;
    return row && row->methods ? row : NULL;
}

// The answer for a number, as `find_called_row` finds one: first from the near rows, then from the table of selections, and else as a new row.
static __attribute__((noinline)) int64_t ask(int64_t number) {
    NearKey near_key = make_near_key(NEAR_FIELD, number + 1, number + 1, 0);
    const NearRow *near = find_near_row(program_table, near_key);
    if (near) return near->entry;
    const Selection *row = find_row(number);
    if (row) {
        write_near_row(program_table, near_key, row->entry, NULL);
        return row->entry;
    }
    add_selection_row(get_methods(number), get_key_size(number), 1000 + number, NULL, NULL);
    return 1000 + number;
}

static void start_program(void) {
    for (int index = 0; index < part_count; index++) munmap(parts[index].start, parts[index].room + 4096);
    part_count = 0;
    selections = NULL;
    selection_keys = NULL;
    selection_room = selection_count = selection_keys_count = selection_keys_room = 0;
    near_rows = no_near_rows;
    near_shift = 63;
    has_near_rows = false;
    memset(no_near_rows, 0, sizeof no_near_rows);
    near_table = program_table;
}

// Whether a new row is one of the first ones, or makes the table or the room of the keys grow. Each other one does the same work as these.
static bool is_other_work(int64_t number) {
    start_program();
    for (int64_t row = 0; row < number; row++) ask(row);
    return number < 5 || 4 * (selection_count + 1) > 3 * selection_room || selection_keys_count + get_key_size(number) > selection_keys_room;
}

int main(void) {
    static char stack[1 << 16];         // for the signals, so that a report needs nothing of the stack of the work
    sigaltstack(&(stack_t){.ss_sp = stack, .ss_size = sizeof stack}, NULL);
    sigaction(SIGTRAP, &(struct sigaction){.sa_sigaction = take_instruction, .sa_flags = SA_SIGINFO}, NULL);
    sigaction(SIGSEGV, &(struct sigaction){.sa_handler = report_access, .sa_flags = SA_ONSTACK}, NULL);
    int64_t end_count = 0;
    for (row_count = 0; row_count <= MOST_ROWS; row_count++) {
        if (!is_other_work(row_count)) continue;
        volatile bool is_complete = false;
        for (end_place = 1; !is_complete; end_place++) {
            start_program();
            for (int64_t number = 0; number < row_count; number++) ask(number);
            instructions_left = end_place;
            if (!sigsetjmp(next_step, 1)) {
                __writeeflags(__readeflags() | TRAP_FLAG);
                ask(row_count);         // a new row
                ask(row_count);         // and its near row
                __writeeflags(__readeflags() & ~TRAP_FLAG);
                is_complete = true;
            }
            clear_near_rows();          // as `start_run` does
            // This search adds no row, so each of these numbers can meet the row that the end left.
            for (int64_t number = row_count + 1; number <= row_count + OTHER_NUMBERS; number++) {
                if (!find_row(number)) continue;
                printf("with %" PRId64 " rows, an end after %" PRId64 " instructions: the next step finds a row for %" PRId64 ", which has none\n", row_count, end_place, number);
                return 1;
            }
            for (int64_t round = 0; round < 3; round++) {
                for (int64_t number = 0; number <= row_count + MORE_ROWS; number++) {
                    int64_t answer = ask(number);
                    if (answer == 1000 + number) continue;
                    printf("with %" PRId64 " rows, an end after %" PRId64 " instructions: the next step gets %" PRId64 " for %" PRId64 "\n", row_count, end_place, answer, number);
                    return 1;
                }
            }
            end_count++;
        }
    }
    printf("%" PRId64 " ends, and each next step got the right answers\n", end_count);
    return 0;
}
