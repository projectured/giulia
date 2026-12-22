// What does `popfirst!` cost when the array starts at a later place of its block, and is the array right after each series of changes?
//
// An array is the address of its elements, their number and their room, and 16 bytes before the elements the block has its type and its room, as in
// `runtime/Runtime.h`. A drop of the first item moves the address of the elements by one item. The 8 bytes before the elements then hold the
// number of the dropped items as a negative number, in the memory of the item that was dropped last. So the array itself needs no new word. An array
// without a drop has the room of its block there, which is never negative. The rule needs items whose size is a multiple of 8 bytes. Other items move.
//
// It measures one `push!` and one drop for a queue, with the drop in the code of the caller, with the drop as a call, and with a move of all items.
// `drop-first-items.jl` measures the same in stock Julia.
//   cc -O2 -o /tmp/drop-first-items probe/drop-first-items.c && /tmp/drop-first-items
#include <assert.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef struct { char *elements; int64_t count, room; } Array;

static int64_t get_dropped(const Array *array) { int64_t word = ((const int64_t *)array->elements)[-1]; return word < 0 ? -word : 0; }
static int64_t *get_block(const Array *array, int64_t size) { return (int64_t *)(array->elements - get_dropped(array) * size) - 2; }

static char *make_elements(int64_t room, int64_t size) {
    int64_t *block = calloc(1, 16 + room * size);
    block[0] = -7;
    block[1] = room;
    return (char *)(block + 2);
}

// Gives a full array more room. Items that move to the start of their block need no new block: this happens when at least as many were dropped as live.
__attribute__((noinline)) static void grow(Array *array, int64_t size, bool can_drop) {
    int64_t dropped = can_drop ? get_dropped(array) : 0;
    int64_t *block = can_drop ? get_block(array, size) : (int64_t *)array->elements - 2;
    if (dropped > 0 && dropped >= array->count) {
        memmove(block + 2, array->elements, array->count * size);
        memset((char *)(block + 2) + array->count * size, 0, dropped * size);
        array->elements = (char *)(block + 2);
        array->room += dropped;
        return;
    }
    int64_t room = array->room < 4 ? 8 : 2 * array->room;
    char *elements = make_elements(room, size);
    memcpy(elements, array->elements, array->count * size);
    free(block);
    array->elements = elements;
    array->room = room;
}

static inline void push(Array *array, int64_t value, int64_t size, bool can_drop) {
    if (array->count == array->room) grow(array, size, can_drop);
    int64_t *place = (int64_t *)(array->elements + array->count++ * size);
    for (int64_t word = 0; word < size / 8; word++) place[word] = value + word;
}

// Clears the item, writes the number of the dropped items, and moves the start.
static inline __attribute__((always_inline)) void drop_first(Array *array, int64_t size) {
    int64_t dropped = get_dropped(array) + 1;
    int64_t *item = (int64_t *)array->elements;
    for (int64_t word = 0; word < size / 8 - 1; word++) item[word] = 0;
    item[size / 8 - 1] = -dropped;
    array->elements += size;
    array->count--;
    array->room--;
}

__attribute__((noinline)) static void call_drop_first(Array *array, int64_t size) { drop_first(array, size); }

// Each item moves by one place. The library does this today, with a loop in place of `memmove`.
__attribute__((noinline)) static void move_items(Array *array, int64_t size) {
    memmove(array->elements, array->elements + size, --array->count * size);
}

static uint64_t state = 88172645463325252u;
static uint64_t draw(void) { state ^= state << 13; state ^= state >> 7; state ^= state << 17; return state; }

static void check_series(int64_t size) {
    Array array = {make_elements(0, size), 0, 0};
    int64_t *model = malloc(8 * 4096), start = 0, end = 0, next = 1;
    for (int64_t step = 0; step < 3000; step++) {
        uint64_t kind = draw() % 100, wide = step / 500 % 2 ? 35 : 60;
        if (kind < wide) { push(&array, next, size, true); model[end++] = next++; }
        else if (end == start) continue;
        else if (kind < 95) { assert(*(int64_t *)array.elements == model[start]); drop_first(&array, size); start++; }
        else { array.count--; end--; }
        int64_t *block = get_block(&array, size);
        assert(array.count == end - start && block[0] == -7 && block[1] == get_dropped(&array) + array.room && array.count <= array.room);
        for (int64_t index = 0; index < array.count; index++)
            for (int64_t word = 0; word < size / 8; word++) assert(((int64_t *)(array.elements + index * size))[word] == model[start + index] + word);
        // No dropped place holds an old value, but for the number of the dropped items.
        for (int64_t *word = block + 2; word < (int64_t *)array.elements - 1; word++) assert(*word <= 0);
    }
    free(get_block(&array, size)); free(model);
}

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e9 + t.tv_nsec; }

enum Way { DROP_IN_PLACE, DROP_BY_CALL, MOVE_ITEMS };

// One `push!` and one drop, for a queue that holds `count` items.
static double measure_queue(int64_t count, int64_t size, enum Way way) {
    bool can_drop = way != MOVE_ITEMS;
    Array array = {make_elements(0, size), 0, 0};
    for (int64_t index = 0; index < count; index++) push(&array, index, size, can_drop);
    double best = 1e18;
    int64_t rounds = can_drop || count < 100 ? 200000 : 10000;
    for (int run = 0; run < 15; run++) {
        double start = now();
        for (int64_t round = 0; round < rounds; round++) {
            push(&array, round, size, can_drop);
            if (way == DROP_IN_PLACE) drop_first(&array, size);
            else if (way == DROP_BY_CALL) call_drop_first(&array, size);
            else move_items(&array, size);
        }
        double time = (now() - start) / rounds;
        if (time < best) best = time;
    }
    free(can_drop ? get_block(&array, size) : (int64_t *)array.elements - 2);
    return best;
}

int main(void) {
    for (int64_t series = 0; series < 1200; series++) check_series(8 * (1 + series % 4));
    printf("1200 series of 3000 changes, with items of 8 to 32 bytes: each array is right\n");
    printf("%8s %6s %16s %16s %16s\n", "items", "bytes", "drop in place", "drop by call", "the items move");
    int64_t counts[] = {10, 100, 1000, 10000, 100000};
    for (int index = 0; index < 5; index++)
        for (int64_t size = 8; size <= 24; size += 16)
            printf("%8ld %6ld %13.1f ns %13.1f ns %13.1f ns\n", counts[index], size, measure_queue(counts[index], size, DROP_IN_PLACE), measure_queue(counts[index], size, DROP_BY_CALL),
                   measure_queue(counts[index], size, MOVE_ITEMS));
}
