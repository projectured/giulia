// Ends the work on the table of selections after 1, 2, 3 … instructions, as the time limit of a run can do it, and then asks for each row, as the next step of a program does. A wrong answer,
// and a read or a write behind the end of the memory, is an error. `NearRowTest.jl` compiles this file, which has the code of `runtime/Machine.c` in it.
//
// The processor stops after each instruction (the trap flag). The memory comes from this file, so no end comes in the middle of a function of the C library. Each part of the memory ends at a
// page without access, and a part that was given back has no access.
//
// Before that, it asks whether all calls of a loop keep their near rows, also when some of their keys have the same first place, and it compares random near rows with a model.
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
enum { LOOP_COUNT = 200, CALLS_OF_LOOP = 12, MODEL_CALLS = 1200, MODEL_ROWS = 900, MODEL_STEPS = 200000 };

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

// The near row of a key, at its first place or at the other one.
static const NearRow *find_kept_row(NearKey key) {
    const NearRow *row = find_near_row(program_table, key);
    return row ? row : find_moved_row(program_table, key);
}

// The answer for a number, as `find_called_row` finds one: first from the near rows, then from the table of selections, and else as a new row.
static __attribute__((noinline)) int64_t ask(int64_t number) {
    NearKey near_key = make_near_key(NEAR_FIELD, number + 1, number + 1, 0);
    const NearRow *near = find_kept_row(near_key);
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

// A random number below a limit, the same ones in each run of this file.
static uint64_t make_random(uint64_t limit) {
    static uint64_t state;
    uint64_t number = state += 0x9E3779B97F4A7C15u;
    number = (number ^ number >> 30) * 0xBF58476D1CE4E5B9u;
    number = (number ^ number >> 27) * 0x94D049BB133111EBu;
    return (number ^ number >> 31) % limit;
}

// Whether the calls of a loop keep their near rows, for `LOOP_COUNT` loops with `CALLS_OF_LOOP` random calls each. In most of the loops, some calls have the same first place.
static bool keep_near_rows(void) {
    start_program();
    for (int64_t row = 0; row < MOST_ROWS; row++) ask(row);
    for (int64_t loop = 0; loop < LOOP_COUNT; loop++) {
        clear_near_rows();
        NearKey keys[CALLS_OF_LOOP];
        for (int call = 0; call < CALLS_OF_LOOP; call++) keys[call] = make_near_key(make_random(3), make_random(3000) + 1, make_random(300), make_random(300));
        int miss_count = 0;
        for (int round = 0; round < 20; round++) {
            miss_count = 0;             // only the last round counts
            for (int call = 0; call < CALLS_OF_LOOP; call++) {
                if (find_kept_row(keys[call])) continue;
                write_near_row(program_table, keys[call], call, NULL);
                miss_count++;
            }
        }
        if (miss_count == 0) continue;
        printf("in the loop %" PRId64 ", %d calls find no near row in each round\n", loop, miss_count);
        return false;
    }
    return true;
}

// The calls of the model of the near rows. Of eight calls beside each other, the first four have the same hash, so both of their places are the same, and a chain of moves can come back to its
// start. The other four have the same first words as these, and differ from them only in the types behind the first one.
static NearKey model_keys[MODEL_CALLS];
static bool stands[MODEL_CALLS];        // whether the call has a near row
static int64_t model_version;           // each new version of the program gives another answer to each call

static int64_t get_model_entry(int64_t call) { return model_version * MODEL_CALLS + call; }
static const int64_t *get_model_selected(int64_t call) { return (const int64_t *)(8 * (get_model_entry(call) + 1)); }        // only an address

// Whether the near rows are those of the model after a new row for `new_call`: each row has the answer of its call and stands at one of its two places, no call has two rows, and at most one row is lost.
static bool has_rows_of_model(int64_t new_call) {
    static bool now[MODEL_CALLS];
    memset(now, 0, sizeof now);
    for (uint64_t place = 0; place >> (64 - near_shift) == 0; place++) {
        const NearRow *row = &near_rows[place];
        if (!row->key.place) continue;
        int64_t call = row->entry % MODEL_CALLS;
        uint64_t hash = hash_near_key(model_keys[call]), first = hash >> near_shift;
        if (!is_near_row(row, model_keys[call]) || row->entry != get_model_entry(call) || row->selected != get_model_selected(call)) return false;
        if ((place != first && place != get_other_place(hash, first)) || now[call]) return false;
        now[call] = true;
    }
    stands[new_call] = true;
    int lost_count = 0;
    for (int64_t call = 0; call < MODEL_CALLS; call++) {
        if (now[call] && !stands[call]) return false;
        lost_count += stands[call] && !now[call];
    }
    memcpy(stands, now, sizeof now);
    return lost_count <= 1;
}

// Compares random searches with the model, while new versions of the program come and the table grows from its first room to its last one.
static bool compare_with_model(void) {
    start_program();
    for (int64_t call = 0; call < MODEL_CALLS; call++) {
        uint64_t other = call % 8 * 0x100000001;
        if (call % 8 == 0) model_keys[call] = make_near_key(NEAR_SELECT, make_random(3000) + 1, make_random(300) + 1, 0);
        else if (call % 8 < 4) model_keys[call] = (NearKey){model_keys[call - call % 8].place ^ (other << 32 | other >> 32), other};
        else model_keys[call] = (NearKey){model_keys[call - 4].place, make_random(300) + 10};
    }
    int64_t row_count = 0, call_count = 8;
    for (int64_t step = 0; step < MODEL_STEPS; step++) {
        if (make_random(1000) == 0) {
            clear_near_rows();          // as each change of the program does
            model_version++;
            memset(stands, 0, sizeof stands);
        }
        if (make_random(500) == 0) call_count = 4 << make_random(9);
        if (row_count < MODEL_ROWS && make_random(MODEL_STEPS / MODEL_ROWS / 2) == 0) {
            const NearRow *old_rows = near_rows;
            ask(row_count++);           // a new row of the table of selections, which writes no near row
            if (near_rows != old_rows) memset(stands, 0, sizeof stands);
        }
        int64_t call = make_random(call_count);
        const NearRow *row = find_kept_row(model_keys[call]);
        bool is_right = row ? stands[call] && row->entry == get_model_entry(call) && row->selected == get_model_selected(call) : !stands[call];
        if (is_right && !row) {
            write_near_row(program_table, model_keys[call], get_model_entry(call), get_model_selected(call));
            is_right = has_rows_of_model(call);
        }
        if (is_right) continue;
        printf("after %" PRId64 " random searches, the near rows are not those of the model\n", step);
        return false;
    }
    if (near_shift == 64 - LAST_NEAR_BITS) return true;
    puts("the near rows did not get their last room");
    return false;
}

int main(void) {
    static char stack[1 << 16];         // for the signals, so that a report needs nothing of the stack of the work
    sigaltstack(&(stack_t){.ss_sp = stack, .ss_size = sizeof stack}, NULL);
    sigaction(SIGTRAP, &(struct sigaction){.sa_sigaction = take_instruction, .sa_flags = SA_SIGINFO}, NULL);
    sigaction(SIGSEGV, &(struct sigaction){.sa_handler = report_access, .sa_flags = SA_ONSTACK}, NULL);
    if (!keep_near_rows() || !compare_with_model()) return 1;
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
