// The list of the calls that waited when a run ended.
//
// The code of a program does nothing for this list. Behind each block of code lies a table, which `server/CallTable.gl` writes and describes. It says for
// each place in the code how many words lie between the stack pointer and the return address of the function, and for each call which one it is. So the
// walk starts with a place in the code and the stack pointer there, and goes from each function to the one that called it, until the start of the run.
//
//   the stack pointer at a call of g:   | locals of g | the place in f after the call | locals of f | the place in e after the call | …
//                                       the distance ^                                the distance ^

#include "Runtime.h"
#include <string.h>

// What the table of a block says about a place: the function, the words between the stack pointer and the return address, or -1 when nobody knows them, and the
// chain of the call there, or NULL. The chain is the number of the copies around the call, for each copy the number of its slot and its call, the inner
// copy first, and then the call of the function itself.
typedef struct {
    const char *place;
    int64_t slot;                       // 0 for the code of a request and for the code that calls a function from outside
    int64_t distance;
    const unsigned char *chain;
} Frame;

// The frames of some places after a call, each at the index that its address gives. A deep recursion returns to the same few places.
enum { FRAME_COUNT = 1024 };
static Frame frames[FRAME_COUNT];

static struct {
    const Program *program;             // NULL when the run has no list
    const char *start_code;             // the code that started the run, which no slot has
    const char *stack_end;
} run;

// Starts the list of a run. A program whose blocks have no tables has no list.
void prepare_walk(const Program *program, const char *start_code, const char *stack_end) {
    run.program = program->has_call_tables ? program : NULL;
    run.start_code = start_code;
    run.stack_end = stack_end;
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

// `place` is the start of an instruction that did not run, or the place after a call. Such a place can lie behind the end of a function that never returns, so the last byte of
// the call says where it is.
static Frame read_frame(const char *place, bool is_after_call) {
    Frame frame = {.place = place, .distance = -1};
    const char *instruction = place - is_after_call, *block = find_block(instruction, &frame.slot);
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
    if (!is_after_call) return frame;
    row_place = 0;
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        if (row_place <= offset) frame.chain = table;
        int64_t copy_count = read_packed_number(&table);
        for (int64_t number = 0; number < 2 * copy_count + 1; number++) read_packed_number(&table);
    }
    return frame;
}

static const Frame *find_frame(const char *place) {
    Frame *frame = &frames[((uintptr_t)place ^ (uintptr_t)place >> 10) % FRAME_COUNT];
    if (frame->place != place) *frame = read_frame(place, true);
    return frame;
}

// A call of a made slot has the number 0, because it belongs to no expression. Behind the first calls, the last ones take turns in the rest of the list.
static void add_waiting_call(WaitingCalls *list, int64_t slot, int64_t call) {
    if (slot == 0 || call == 0) return;
    int64_t index = list->count < WAITING_CALL_LIMIT ? list->count : WAITING_CALL_LIMIT - LAST_CALL_COUNT + (list->count - WAITING_CALL_LIMIT) % LAST_CALL_COUNT;
    list->calls[index].slot = slot;
    list->calls[index].call = call;
    list->count++;
}

// Puts the last calls into their order.
static void order_last_calls(WaitingCalls *list) {
    if (list->count <= WAITING_CALL_LIMIT) return;
    WaitingCalls old = *list;
    for (int64_t index = 0; index < LAST_CALL_COUNT; index++)
        list->calls[WAITING_CALL_LIMIT - LAST_CALL_COUNT + index] = old.calls[WAITING_CALL_LIMIT - LAST_CALL_COUNT + (list->count + index) % LAST_CALL_COUNT];
}

// Writes the numbers of a list, and gives how many they are.
int64_t get_call_numbers(const WaitingCalls *list, int64_t *numbers) {
    int64_t count = 0;
    numbers[count++] = list->count;
    for (int64_t index = 0; index < list->count && index < WAITING_CALL_LIMIT; index++) {
        numbers[count++] = list->calls[index].slot;
        numbers[count++] = list->calls[index].call;
    }
    return count;
}

// Lists the calls that wait at a place in the code. `stack` is the stack pointer there. The place is an instruction that did not run, or the place after a call.
void list_waiting_calls(const char *place, bool is_after_call, const char *const *stack, WaitingCalls *list) {
    list->count = 0;
    if (!run.program) return;
    Frame first = {0};
    if (!is_after_call) first = read_frame(place, false);
    for (const Frame *frame = is_after_call ? find_frame(place) : &first; frame->distance >= 0; frame = find_frame(place)) {
        if (frame->chain) {
            const unsigned char *chain = frame->chain;
            for (int64_t copy_count = read_packed_number(&chain); copy_count > 0; copy_count--) {
                int64_t slot = read_packed_number(&chain);
                add_waiting_call(list, slot, read_packed_number(&chain));
            }
            add_waiting_call(list, frame->slot, read_packed_number(&chain));
        }
        stack += frame->distance;
        if ((const char *)(stack + 1) > run.stack_end) break;
        place = *stack++;
    }
    order_last_calls(list);
}
