// The list of the calls that wait for a place in the code.
//
// The code of a program does nothing for this list. Behind each block of code lies a table, which `server/CallTable.gl` writes and describes. It says for
// each place in the code how many words lie between the stack pointer and the return address of the function, and for each call which one it is. So the
// walk starts with a place in the code and the stack pointer there, and goes from each function to the one that called it.
//
//   the stack pointer at a call of g:   | locals of g | the place in f after the call | locals of f | the place in e after the call | …
//                                       the distance ^                                the distance ^

#include "Runtime.h"
#include <string.h>

// What the table of a block says about an instruction: the function, the words between the stack pointer and the return address, or -1 when nobody knows them,
// and the chain of the call there, or NULL. The chain is the number of the copies around the call, for each copy the number of its slot and its call, the
// inner copy first, and then the call of the function itself.
typedef struct {
    const char *instruction;
    int64_t slot;                       // 0 for the code of a request and for the code that calls a function from outside
    int64_t distance;
    const unsigned char *chain;
} Frame;

// The frames of some instructions, each at the index that its address gives. A deep recursion waits at the same few places.
enum { FRAME_COUNT = 1024 };
static Frame frames[FRAME_COUNT];

static struct {
    const Program *program;
    const char *start_code;             // the code that started the run, which no slot has
} run;

// Starts the lists of a run.
void prepare_walk(const Program *program, const char *start_code) {
    run.program = program;
    run.start_code = start_code;
}

// After this, another code file can have other code at an old address.
void forget_frames(void) { memset(frames, 0, sizeof frames); }

static int64_t read_packed_number(const unsigned char **table) {
    int64_t number = 0;
    for (int shift = 0;; shift += 7) {
        unsigned char byte = *(*table)++;
        number |= (int64_t)(byte & 127) << shift;
        if (byte < 128) return number;
    }
}

// The start of the block with a place, and its slot, or NULL.
static const char *find_block(const char *place, int64_t *slot) {
    const Program *program = run.program;
    if (!is_program_code(program, place)) return NULL;
    const char *block = run.start_code <= place ? run.start_code : NULL;
    *slot = 0;
    for (int64_t index = 1; index <= program->slot_count; index++) {
        const char *start = program->table[index];
        if (start <= place && start > block && start >= program->code) {
            block = start;
            *slot = index;
        }
    }
    int64_t size;
    if (!block) return NULL;
    memcpy(&size, block - sizeof size, sizeof size);
    return place - block < size ? block : NULL;
}

static Frame read_frame(const char *instruction) {
    Frame frame = {.instruction = instruction, .distance = -1};
    const char *block = find_block(instruction, &frame.slot);
    if (!block) return frame;
    int64_t offset = instruction - block, size;
    memcpy(&size, block - sizeof size, sizeof size);
    const unsigned char *table = (const unsigned char *)block + size;
    int64_t row_place = 0;
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        int64_t distance = read_packed_number(&table) - 1;
        if (row_place <= offset) frame.distance = distance;
    }
    row_place = 0;
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        if (row_place <= offset) frame.chain = table;
        int64_t copy_count = read_packed_number(&table);
        for (int64_t number = 0; number < 2 * copy_count + 1; number++) read_packed_number(&table);
    }
    return frame;
}

static const Frame *find_frame(const char *instruction) {
    Frame *frame = &frames[((uintptr_t)instruction ^ (uintptr_t)instruction >> 10) % FRAME_COUNT];
    if (frame->instruction != instruction) *frame = read_frame(instruction);
    return frame;
}

// The place of the first of the last calls. A later call takes this place, and then the next one is the first.
static int64_t get_last_place(const WaitingCalls *list) { return WAITING_CALL_LIMIT - LAST_CALL_COUNT + list->count % LAST_CALL_COUNT; }

// A call of a made slot has the number 0, because it belongs to no expression.
static void add_waiting_call(WaitingCalls *list, int64_t slot, int64_t call) {
    if (slot == 0 || call == 0) return;
    int64_t index = list->count < WAITING_CALL_LIMIT ? list->count : get_last_place(list);
    list->calls[index].slot = (int32_t)slot;
    list->calls[index].call = (int32_t)call;
    list->count++;
}

// Adds the calls that wait for an instruction, from the function with the instruction to the function whose frame has the address `end`, or to the start of
// the task that runs when `end` is NULL. `instruction` is an address in the instruction, and `stack` is the stack pointer there. `is_waiting` says that the instruction is
// itself a call of the list.
void add_waiting_calls(WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end) {
    if (!end) end = call_stack->end;
    for (;;) {
        const Frame *frame = find_frame(instruction);
        if (frame->distance < 0) return;
        if (is_waiting && frame->chain) {
            const unsigned char *chain = frame->chain;
            for (int64_t copy_count = read_packed_number(&chain); copy_count > 0; copy_count--) {
                int64_t slot = read_packed_number(&chain);
                add_waiting_call(list, slot, read_packed_number(&chain));
            }
            add_waiting_call(list, frame->slot, read_packed_number(&chain));
        }
        stack += frame->distance;
        if ((const char *)stack >= end) return;
        instruction = *stack++ - 1;     // the last byte of the call, because the place after it can lie behind the end of a function that never returns
        is_waiting = true;
    }
}

// The index of the call at a place of a list, in the order of the calls.
static int64_t find_call_index(int64_t count, int64_t place) {
    int64_t first_last = WAITING_CALL_LIMIT - LAST_CALL_COUNT;
    return count <= WAITING_CALL_LIMIT || place < first_last ? place : first_last + (count + place - first_last) % LAST_CALL_COUNT;
}

// Writes the numbers of a list, and gives how many they are.
int64_t get_call_numbers(const WaitingCalls *list, int64_t *numbers) {
    int64_t count = 0;
    numbers[count++] = list->count;
    for (int64_t place = 0; place < list->count && place < WAITING_CALL_LIMIT; place++) {
        int64_t index = find_call_index(list->count, place);
        numbers[count++] = list->calls[index].slot;
        numbers[count++] = list->calls[index].call;
    }
    return count;
}

// Makes the list with the numbers that `get_call_numbers` wrote.
void read_call_numbers(WaitingCalls *list, const int64_t *numbers) {
    list->count = *numbers++;
    for (int64_t place = 0; place < list->count && place < WAITING_CALL_LIMIT; place++) {
        int64_t index = find_call_index(list->count, place);
        list->calls[index].slot = (int32_t)*numbers++;
        list->calls[index].call = (int32_t)*numbers++;
    }
}
