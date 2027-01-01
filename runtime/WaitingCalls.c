// The list of the calls that wait for a place in the code.
//
// The code of a program does nothing for this list. The last part of each block of the code file is a table, which `server/CallTable.gl` writes and describes. It says for
// each place in the code how many words lie between the stack pointer and the return address of the function, and for each call which one it is. So the
// walk starts with a place in the code and the stack pointer there, and goes from each function to the one that called it. A sample of a run is such a walk too.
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

// The frames of some instructions, each at the index that its address gives. A deep recursion waits at the same few places. A sample can come while the
// walk of a fault writes a frame, so the samples have frames of their own.
enum { FRAME_COUNT = 1024 };
static LARGE_TABLE(frames) Frame frames[FRAME_COUNT], sampled_frames[FRAME_COUNT];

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
void forget_frames(void) {
    memset(frames, 0, sizeof frames);
    memset(sampled_frames, 0, sizeof sampled_frames);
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
    return block && place - block < read_block_sizes(block).code_size ? block : NULL;
}

static const unsigned char *get_call_table(const char *block) {
    BlockSizes sizes = read_block_sizes(block);
    return (const unsigned char *)block + sizes.code_size + sizes.frame_size;
}

// The words between the stack pointer and the return address at a place of a block, or -1 when nobody knows them.
int64_t read_block_distance(const char *block, int64_t offset) {
    const unsigned char *table = get_call_table(block);
    int64_t row_place = 0, found = -1;
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        int64_t distance = read_packed_number(&table) - 1;
        if (row_place <= offset) found = distance;
    }
    return found;
}

static Frame read_frame(const char *instruction) {
    Frame frame = {.instruction = instruction, .distance = -1};
    const char *block = find_block(instruction, &frame.slot);
    if (!block) return frame;
    int64_t offset = instruction - block;
    const unsigned char *table = get_call_table(block);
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

static const Frame *find_frame(Frame *known, const char *instruction) {
    Frame *frame = &known[((uintptr_t)instruction ^ (uintptr_t)instruction >> 10) % FRAME_COUNT];
    if (frame->instruction != instruction) *frame = read_frame(instruction);
    return frame;
}

// Adds the calls that wait for an instruction, from the function with the instruction to the function whose frame has the address `end`, or to the start of
// the task that runs when `end` is NULL. `instruction` is an address in the instruction, and `stack` is the stack pointer there. `is_waiting` says that the instruction is
// itself a call of the list.
void add_waiting_calls(WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end) {
    if (!end) end = call_stack->end;
    for (;;) {
        const Frame *frame = find_frame(frames, instruction);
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
        leave_list_frame(&instruction, &stack);
        is_waiting = true;
    }
}

// The register that the instruction before a place in the code saves on the stack, or -1.
static int find_saved_register(const char *place) {
    const unsigned char *code = (const unsigned char *)place;
    if (code[-2] == 0x41 && code[-1] >= 0x54 && code[-1] <= 0x57) return code[-1] - 0x54 + 2;      // `r12` to `r15`
    return code[-1] == 0x53 ? 0 : code[-1] == 0x55 ? 1 : -1;
}

// Reads the frame that waits for the call at an instruction. The table of a block has a row after each instruction that saves a register, so the code before the row says which one. Gives false when
// the instruction is not in the code of the program.
bool read_stack_frame(const char *instruction, StackFrame *frame) {
    static LARGE_TABLE(known) struct { const char *instruction; StackFrame frame; } known[FRAME_COUNT];      // a deep recursion waits at the same few places
    const uint64_t place = ((uintptr_t)instruction ^ (uintptr_t)instruction >> 10) % FRAME_COUNT;
    if (known[place].instruction != instruction) {
        StackFrame read = {.distance = -1};
        int64_t slot;
        const char *block = find_block(instruction, &slot);
        if (!block) return false;
        const Frame *waiting = find_frame(frames, instruction);
        const unsigned char *table = get_call_table(block);
        int64_t row_place = 0, last = 0;
        for (int64_t count = read_packed_number(&table); count > 0; count--) {
            row_place += read_packed_number(&table);
            const int64_t distance = read_packed_number(&table) - 1;
            if (row_place > instruction - block) break;
            const int number = distance == last + 1 && row_place > 1 ? find_saved_register(block + row_place) : -1;
            for (int index = 0; number >= 0 && index < SAVED_REGISTER_COUNT; index++)
                if (index == number || read.saved_depths[index] == distance) read.saved_depths[index] = index == number ? distance : 0;
            last = distance;
        }
        const unsigned char *chain = waiting->chain;
        for (int64_t copy_count = chain ? read_packed_number(&chain) : 0; copy_count > 0; copy_count--) {
            read_packed_number(&chain);
            read_packed_number(&chain);
        }
        read.slot = chain && read_packed_number(&chain) != 0 ? waiting->slot : 0;
        read.distance = waiting->distance;
        read.is_start = block == run.start_code;
        for (int index = 0; index < SAVED_REGISTER_COUNT; index++)
            if (read.saved_depths[index] > read.distance) read.saved_depths[index] = 0;
        known[place].instruction = instruction;
        known[place].frame = read;
    }
    *frame = known[place].frame;
    return frame->distance >= 0;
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

// ------------------------------------------------------------------------------------------------------------------------------ a sample

// The function and the frame of an instruction in the code of a program that is no call. Two things are not in the row of the table before it:
//
// The table has no rows for the instructions that pop a register at the end of a function. Each of them takes one word from the stack, so the next row and the
// number of these instructions before it give the distance.
//
// The copy of a small function that calls itself has code of its own in the block. The chain of each call there ends with this function. So the next chain
// before the next such code names it.
static Frame find_running_frame(const char *instruction) {
    Frame frame = {.instruction = instruction, .distance = -1};
    const char *block = find_block(instruction, &frame.slot);
    if (!block) return frame;
    int64_t offset = instruction - block;
    const unsigned char *table = get_call_table(block);
    int64_t row_place = 0;
    bool is_behind = false;
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        int64_t distance = read_packed_number(&table) - 1;
        if (row_place <= offset) frame.distance = distance;
        else if (!is_behind) {
            is_behind = true;
            const unsigned char *code = (const unsigned char *)instruction, *next = (const unsigned char *)block + row_place;
            int64_t pop_count = 0;
            for (; code < next; code++, pop_count++) {
                if (*code == 0x41) code++;                      // the registers from `r8` on
                if (*code < 0x58 || *code > 0x5f) break;
            }
            if (code == next && distance >= 0) frame.distance = distance + pop_count;
        }
    }
    row_place = 0;
    bool is_apart = false;              // in code behind that of the function of the block
    int64_t slot = 0;                   // the function of this code, when a call named it
    for (int64_t count = read_packed_number(&table); count > 0; count--) {
        row_place += read_packed_number(&table);
        int64_t copy_count = read_packed_number(&table), last_slot = 0;
        for (int64_t index = 0; index < copy_count; index++) {
            last_slot = read_packed_number(&table);
            read_packed_number(&table);
        }
        int64_t call = read_packed_number(&table);
        bool is_start = row_place > 0 && copy_count == 0 && call == 0;
        if (row_place > offset && (is_start || slot)) break;
        if (is_start) {
            is_apart = true;
            slot = 0;
        } else if (is_apart && call == 0) slot = last_slot;
    }
    if (slot) frame.slot = slot;
    return frame;
}

static void add_sampled_call(SampledCalls *list, int64_t slot, int64_t call) {
    int64_t index = list->count < SAMPLED_CALL_LIMIT ? list->count : SAMPLED_CALL_LIMIT - LAST_SAMPLED_CALLS + list->count % LAST_SAMPLED_CALLS;
    list->calls[index] = (SampledCall){(int32_t)slot, (int32_t)call};
    list->count++;
}

// Lists the calls that wait for an instruction, up to the start of the task that runs. `instruction` and `stack` are those of `add_waiting_calls`. Gives false
// when the walk does not come to the start, because a table knows no distance.
bool list_sampled_calls(SampledCalls *list, const char *instruction, bool is_waiting, const char *const *stack) {
    int64_t start_size = read_block_sizes(run.start_code).code_size;
    list->count = 0;
    Frame running;
    if (!is_waiting) running = find_running_frame(instruction);
    for (;;) {
        const Frame *frame = is_waiting ? find_frame(sampled_frames, instruction) : &running;
        if (frame->distance < 0) return false;
        if (!is_waiting) add_sampled_call(list, frame->slot, 0);
        else if (frame->chain) {
            const unsigned char *chain = frame->chain;
            for (int64_t copy_count = read_packed_number(&chain); copy_count > 0; copy_count--) {
                int64_t slot = read_packed_number(&chain);
                add_sampled_call(list, slot, read_packed_number(&chain));
            }
            // A call of a made slot, and one in the code of a copy, has no number.
            int64_t call = read_packed_number(&chain);
            if (call != 0) add_sampled_call(list, frame->slot, call);
        }
        if (instruction >= run.start_code && instruction < run.start_code + start_size) break;
        stack += frame->distance;
        if ((const char *)stack >= call_stack->end) return false;
        instruction = *stack++ - 1;
        leave_list_frame(&instruction, &stack);
        is_waiting = true;
        // The machine calls the function of a task, and the code that starts the run calls that of the first one.
        if (main_tasks.current != &main_tasks.first_record && !is_program_code(run.program, instruction)) break;
    }
    if (list->count > SAMPLED_CALL_LIMIT) {
        // The last calls lie in a ring, and their first one comes first in the list.
        SampledCall last[LAST_SAMPLED_CALLS];
        for (int64_t index = 0; index < LAST_SAMPLED_CALLS; index++) last[index] = list->calls[SAMPLED_CALL_LIMIT - LAST_SAMPLED_CALLS + (list->count + index) % LAST_SAMPLED_CALLS];
        memcpy(&list->calls[SAMPLED_CALL_LIMIT - LAST_SAMPLED_CALLS], last, sizeof last);
    }
    return true;
}
