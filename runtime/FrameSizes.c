// The calls that wait at a fault of an executable.
//
// The file of an executable has the size of the frame of each function (`server/FrameSizes.gl`), and no table with the calls and their names. So its run process
// goes from a call to the call that waits for it, as `WaitingCalls.c` does in a test, and gives each call as two numbers: the slot of its function, and the bytes from the
// start of the block of the function to the place after the call. The store has the name and the expression for them.

#include "Runtime.h"
#include <stdlib.h>
#include <unistd.h>

// The size of the frame from a place of the code on. It is one more than the words between the stack pointer and the return address, or 0 when nobody knows them.
typedef struct {
    int32_t place, block;               // from the start of the code: this place, and the start of the block
    int32_t slot;                       // 0 for the code that calls the start function
    int32_t size : 31;
    bool is_common : 1;                 // each call of the block has this size, and the function starts with the instructions that push registers
} FrameRow;

// A program can throw often, so the rows of the last places stay in a small table, each one at the index that its address gives.
enum { KNOWN_ROW_COUNT = 256 };

static struct {
    const Program *program;
    const int64_t *blocks;              // the slot and the place of each block, in the order of the places
    int64_t block_count, start_caller;
    int file;
    int64_t place, size;                // of the sizes in the file
    FrameRow *rows;                     // NULL before the first list
    int64_t row_count;
    struct { const char *instruction; const FrameRow *row; } known[KNOWN_ROW_COUNT];
} frames;

// Takes the blocks of an executable, and where the sizes lie in its file. The first list of calls reads them, so a run without a fault does not. `blocks` stays.
void prepare_frame_sizes(Program *program, const int64_t *blocks, int64_t block_count, int64_t start_caller, int file, int64_t place, int64_t size) {
    frames.program = program;
    frames.blocks = blocks;
    frames.block_count = block_count;
    frames.start_caller = start_caller;
    frames.file = file;
    frames.place = place;
    frames.size = size;
    program->add_waiting_calls = add_executable_calls;
    program->lists_each_fault = true;
}

static RARE void read_frame_sizes(void) {
    unsigned char *sizes = allocate(frames.size + 1, 1);
    if (pread(frames.file, sizes, frames.size, frames.place) != frames.size) fail("cannot read the program of this executable");
    frames.rows = allocate(frames.size + 1, sizeof *frames.rows);           // a row has at least one byte
    const unsigned char *next = sizes;
    for (int64_t index = 0; index <= frames.block_count; index++) {
        bool is_start = index == frames.block_count;
        FrameRow row = {.slot = is_start ? 0 : (int32_t)frames.blocks[2 * index], .block = (int32_t)(is_start ? frames.start_caller : frames.blocks[2 * index + 1])};
        row.place = row.block;
        int64_t number = read_packed_number(&next);
        if (number % 2 == 0) {
            row.size = (int32_t)(number / 2);
            row.is_common = true;
            frames.rows[frames.row_count++] = row;
        }
        for (int64_t count = number % 2 ? number / 2 : 0; count > 0; count--) {
            row.place += (int32_t)read_packed_number(&next);
            row.size = (int32_t)read_packed_number(&next);
            frames.rows[frames.row_count++] = row;
        }
    }
    free(sizes);
}

// The last row whose place is not behind an instruction in the code of the program.
static const FrameRow *find_row(const char *instruction) {
    size_t index = ((uintptr_t)instruction ^ (uintptr_t)instruction >> 8) % KNOWN_ROW_COUNT;
    if (frames.known[index].instruction == instruction) return frames.known[index].row;
    int64_t place = instruction - frames.program->code, first = 0, last = frames.row_count - 1;
    while (first < last) {
        int64_t middle = (first + last + 1) / 2;
        if (frames.rows[middle].place <= place) first = middle;
        else last = middle - 1;
    }
    frames.known[index].instruction = instruction;
    return frames.known[index].row = &frames.rows[first];
}

// The size of the frame at an instruction that is no call. In the instructions that push registers, the frame is not complete.
static int64_t find_running_size(const FrameRow *row, const char *instruction) {
    int64_t size = 1;
    for (const char *code = frames.program->code + row->place; row->is_common && code < instruction; code++, size++) {
        if (*code == 0x41) code++;                      // the registers from `r8` on
        if ((*code & 0xf8) != 0x50) return row->size;
    }
    return row->is_common ? size : row->size;
}

// Adds the calls that wait for an instruction. The parameters are those of `add_waiting_calls`.
void add_executable_calls(WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end) {
    if (!end) end = call_stack->end;
    if (!frames.rows) read_frame_sizes();
    while (is_program_code(frames.program, instruction)) {
        const FrameRow *row = find_row(instruction);
        int64_t size = is_waiting ? row->size : find_running_size(row, instruction);
        if (size == 0) return;
        if (is_waiting) add_waiting_call(list, row->slot, instruction + 1 - frames.program->code - row->block);
        stack += size - 1;
        if ((const char *)stack >= end) return;
        instruction = *stack++ - 1;     // the last byte of the call, because the place after it can lie behind the end of a function that never returns
        is_waiting = true;
    }
}
