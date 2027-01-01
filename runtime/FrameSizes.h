// The calls that wait at a fault of an executable.
//
// The file of an executable has the size of the frame of each function (`server/FrameSizes.gl`), and no table with the calls and their names. So its run process
// goes from a call to the call that waits for it, as `WaitingCalls.c` does in a test, and gives each call as two numbers: the slot of its function, and the bytes from the
// start of the block of the function to the place after the call. The store has the name and the expression for them. `Executable.c` includes this file.

// The size of the frame from a place of the code on. It is one more than the words between the stack pointer and the return address, or 0 when nobody knows them.
typedef struct {
    int32_t place, block;               // from the start of the code: this place, and the start of the block
    int32_t slot;                       // 0 for the code that calls the start function
    int32_t size : 31;
    bool is_start : 1;                  // the size is 1 at this place, and the instructions that push registers for the whole frame can follow
} FrameRow;

static struct {
    const char *code;
    const BlockEntry *blocks;           // in the order of their places, and then the code that calls the start function
    int64_t block_count;
    int64_t code_size, place, size;     // the size of the code, and the place and the size of the other sizes in the file
    FrameRow *rows;                     // NULL before the first list
    int64_t row_count;
} frames;

enum { SIZE_AFTER_PUSH, FIRST_SIZE, SMALL_FUNCTION_SIZE };        // the kinds of a size behind the first one of a block

// The first list of calls reads the sizes, so a run without a fault does not.
static inline void read_frame_sizes(void) {
    unsigned char *sizes = allocate(frames.size + 1, 1);
    read_at(executable.file, sizes, frames.size, frames.place);
    frames.rows = allocate(frames.block_count + frames.size, sizeof *frames.rows);          // each size behind the first one has at least one byte
    const unsigned char *next = sizes;
    for (const BlockEntry *block = frames.blocks; block < frames.blocks + frames.block_count; block++) {
        int64_t number = block->frame;
        FrameRow row = {.place = block->place, .block = block->place, .slot = (int32_t)block->slot, .size = (int32_t)(number >> 2), .is_start = number & 2};
        const FrameRow *first = &frames.rows[frames.row_count];
        frames.rows[frames.row_count++] = row;
        while (number & 1) {
            number = read_packed_number(&next);
            row.place += (int32_t)(number >> 3);
            int kind = number >> 1 & 3;
            row.is_start = kind == SMALL_FUNCTION_SIZE;
            if (kind == SIZE_AFTER_PUSH) {
                row.size++;
            } else if (kind == FIRST_SIZE) {
                row.size = first->size;
            } else if (kind == SMALL_FUNCTION_SIZE) {
                row.size = 2;
            } else {
                int64_t other = read_packed_number(&next);
                row.size = (int32_t)(other >> 1);
                row.is_start = other & 1;
            }
            frames.rows[frames.row_count++] = row;
        }
    }
    free(sizes);
}

// The last row whose place is not behind an instruction in the code of the program.
static const FrameRow *find_row(const char *instruction) {
    int64_t place = instruction - frames.code, first = 0, last = frames.row_count - 1;
    while (first < last) {
        int64_t middle = (first + last + 1) / 2;
        if (frames.rows[middle].place <= place) first = middle;
        else last = middle - 1;
    }
    return &frames.rows[first];
}

// The size of the frame at an instruction that is no call. In the instructions that push registers, the frame is not complete.
static int64_t find_running_size(const FrameRow *row, const char *instruction) {
    if (!row->is_start) return row->size;
    int64_t size = 1;
    for (const char *code = frames.code + row->place; code < instruction; code++, size++) {
        if (*code == 0x41 && ++code == instruction) break;          // a byte before the push of a register from `r8` on, or the end of the instruction before
        if ((*code & 0xf8) != 0x50) return row->size;
    }
    return size;
}

// Adds the calls that wait for an instruction. The parameters are those of `add_waiting_calls`.
static void add_executable_calls(WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end) {
    if (!end) end = call_stack->end;
    if (!frames.rows) read_frame_sizes();
    while (instruction >= frames.code && instruction < frames.code + frames.code_size) {
        const FrameRow *row = find_row(instruction);
        int64_t size = is_waiting ? row->size : find_running_size(row, instruction);
        if (size == 0) return;
        if (is_waiting) add_waiting_call(list, row->slot, instruction + 1 - frames.code - row->block);
        stack += size - 1;
        if ((const char *)stack >= end) return;
        instruction = *stack++ - 1;     // the last byte of the call, because the place after it can lie behind the end of a function that never returns
        leave_list_frame(&instruction, &stack);
        is_waiting = true;
    }
}

// The words between the stack pointer and the return address at a call in the code of the file, or -1 when nobody knows them, and -2 for another address. `slot` gets the function of
// the call, or 0 for the code that calls the start function.
int64_t find_executable_frame(const char *instruction, int64_t *slot) {
    if (instruction < frames.code || instruction >= frames.code + frames.code_size) return -2;
    if (!frames.rows) read_frame_sizes();
    const FrameRow *row = find_row(instruction);
    *slot = row->slot;
    return row->size - 1;
}
