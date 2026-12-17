// Can an old address on the stack keep a dead value alive, so that a test of the editor fails?
//
// Run: cc -O2 -o /tmp/stack-words probe/stack-words.c && /tmp/stack-words
//
// Two tests of `test/kernel/cell/CellTest.jl` of projectured-julia, about cells that read a source and that nobody holds any more. The source names its
// readers only by weak references. The search counts each word of the stack and of the registers that could be an address of a value, also inside of it.
// A word that points to a value that was dead at the last search counts for nothing.
// `in a function`: the cells are made in a function of their own, as in the editor. `in the test`: the test makes them itself, so its frame can hold one.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef uint64_t Word;
enum { CELL, ELEMENTS, WEAK };
typedef struct Value { uint32_t type, size, is_live, is_old; } Value;               // before each value, in the place of the marks; `is_old`: it saw a search
typedef struct { Word count; void *elements[]; } Elements;
typedef struct Weak { void *value; } Weak;
typedef struct Cell { Word value, is_valid; struct Cell *source; Word added; Elements *readers; Word reader_count; } Cell;

static char *region, *next; static Value **values; static Word value_count, *stack_base, found_words;
static Value *get_head(const void *value) { return (Value *)value - 1; }
__attribute__((noinline)) static void *make_value(uint32_t type, Word size) {
    Value *head = (Value *)next; next += sizeof(Value) + size; *head = (Value){type, size, 1, 0}; memset(head + 1, 0, size); values[value_count++] = head; return head + 1;
}
static Value *find_value(Word word) {                                    // the values lie in the order of their addresses
    if (word < (Word)region || word >= (Word)next) return 0;
    Word low = 0, high = value_count; while (high - low > 1) { Word middle = (low + high) / 2; if ((Word)values[middle] <= word) low = middle; else high = middle; }
    return values[low]->is_live ? values[low] : 0;
}
static void mark(Value *head) {
    if (!head || head->is_old == 2) return;
    head->is_old = 2;
    if (head->type == CELL) { Cell *cell = (Cell *)(head + 1); if (cell->source) mark(get_head(cell->source)); if (cell->readers) mark(get_head(cell->readers)); }
    if (head->type == ELEMENTS) { Elements *elements = (Elements *)(head + 1); for (Word i = 0; i < elements->count; i++) if (elements->elements[i]) mark(get_head(elements->elements[i])); }
}
__attribute__((noinline)) static void mark_from_stack(void) {            // from its own frame, so the frame of `search` with the saved registers counts too
    for (Word *word = __builtin_frame_address(0); word < stack_base; word++) { Value *head = find_value(*word); if (head) { found_words++; mark(head); } }
}
__attribute__((noinline)) static void search(void) {
    __builtin_unwind_init(); found_words = 0;                            // this saves each register that a function must keep
    for (Word i = 0; i < value_count; i++) if (values[i]->is_live) values[i]->is_old = 1;
    mark_from_stack();
    for (Word i = 0; i < value_count; i++) values[i]->is_live = values[i]->is_old == 2;
    for (Word i = 0; i < value_count; i++) if (values[i]->is_live && values[i]->type == WEAK) { Weak *weak = (Weak *)(values[i] + 1); if (weak->value && !get_head(weak->value)->is_live) weak->value = 0; }
}

// ── the cells ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
__attribute__((noinline)) static Cell *make_cell(Word value, Cell *source, Word added) {
    Cell *cell = make_value(CELL, sizeof(Cell)); cell->value = value; cell->is_valid = !source; cell->source = source; cell->added = added; return cell;
}
static Elements *make_elements(Word count) { Elements *elements = make_value(ELEMENTS, 8 + 8 * count); elements->count = count; return elements; }
static Word count_live(const Cell *cell) { Word count = 0; for (Word i = 0; i < cell->reader_count; i++) count += ((Weak *)cell->readers->elements[i])->value != 0; return count; }
__attribute__((noinline)) static void add_reader(Cell *source, Cell *reader) {
    if (!source->readers || source->reader_count == source->readers->count) {       // the empty references go when the list is full
        Word live = count_live(source), at = 0; Elements *larger = make_elements(live * 2 + 8);
        for (Word i = 0; i < source->reader_count; i++) { Weak *weak = source->readers->elements[i]; if (weak->value) larger->elements[at++] = weak; }
        source->readers = larger; source->reader_count = at;
    }
    Weak *weak = make_value(WEAK, sizeof(Weak)); weak->value = reader; source->readers->elements[source->reader_count++] = weak;
}
__attribute__((noinline)) static Word read_cell(Cell *cell) {
    if (!cell->is_valid) { cell->value = read_cell(cell->source) + cell->added; cell->is_valid = 1; add_reader(cell->source, cell); }
    return cell->value;
}
static void write_cell(Cell *cell, Word value) {
    cell->value = value; for (Word i = 0; i < cell->reader_count; i++) { Cell *reader = ((Weak *)cell->readers->elements[i])->value; if (reader) reader->is_valid = 0; } cell->reader_count = 0;
}
static inline __attribute__((always_inline)) Weak *make_discarded(Cell *source, Word *registered) {
    Elements *cells = make_elements(100);
    for (Word i = 0; i < 100; i++) { Cell *cell = make_cell(0, source, 1); read_cell(cell); cells->elements[i] = cell; }
    *registered = count_live(source);
    Weak *weak = make_value(WEAK, sizeof(Weak)); weak->value = cells->elements[0]; return weak;
}
static inline __attribute__((always_inline)) void read_and_drop(Cell *source) { for (int i = 0; i < 50; i++) read_cell(make_cell(0, source, 1)); }
__attribute__((noinline)) static Weak *call_make_discarded(Cell *source, Word *registered) { return make_discarded(source, registered); }
__attribute__((noinline)) static void call_read_and_drop(Cell *source) { read_and_drop(source); }

static int is_right = 1;
static void expect(const char *what, int holds) { if (!holds) { printf("    does not hold: %s\n", what); is_right = 0; } }

__attribute__((noinline)) static void test_discarded(int is_called) {
    Cell *source = make_cell(1, 0, 0); Word registered; Weak *discarded = is_called ? call_make_discarded(source, &registered) : make_discarded(source, &registered);
    expect("all 100 registered", registered == 100);
    search(); Word words = found_words; search();
    printf("  after two searches: %lu of 100 dropped cells live, %lu and %lu words of the stack are addresses of values\n", count_live(source), words, found_words);
    expect("the first reader is gone", discarded->value == 0); expect("at most one lives", count_live(source) <= 1);
    Cell *keep = make_cell(0, source, 1); read_cell(keep); expect("the list is short", source->readers->count <= 2 * 100 + 8 + 1);
    write_cell(source, 41); expect("a live reader gets the change", read_cell(keep) == 42);
}
__attribute__((noinline)) static void test_list(int is_called) {
    Cell *source = make_cell(0, 0, 0); Elements *held = make_elements(10);
    for (Word i = 0; i < 10; i++) { held->elements[i] = make_cell(0, source, i + 1); read_cell(held->elements[i]); }
    Word most = 0;
    for (int i = 0; i < 20; i++) { if (is_called) call_read_and_drop(source); else read_and_drop(source); search(); Word live = count_live(source); if (live > most) most = live; }
    printf("  20 rounds with 50 dropped cells: at most %lu cells live after a search, 10 of them are held; the list has room for %lu\n", most, source->readers->count);
    expect("the list stays short", source->readers->count <= 2 * 60 + 8); expect("ten live", count_live(source) >= 10);
    write_cell(source, 1); Word sum = 0; for (Word i = 0; i < 10; i++) sum += read_cell(held->elements[i]); expect("the held readers follow", sum == 65);
}
__attribute__((noinline)) static void run(int is_called) {
    next = region; value_count = 0; memset(region, 0, 1 << 24);
    printf("%s\n", is_called ? "in a function" : "in the test"); test_discarded(is_called); test_list(is_called);
}
int main(void) {
    stack_base = __builtin_frame_address(0); region = malloc(1 << 24); values = malloc(8 << 20);
    run(1); run(0);
    printf("%s\n", is_right ? "each check holds" : "a check does not hold");
    return 0;
}
