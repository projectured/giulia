// What does a call cost that selects its method when the program runs, and what does general code cost? `selection-costs.jl` builds and runs this program,
// beside the same work in Julia.
//
// The form is that of the plan: a value whose type the caller does not know is a pointer. The 8 bytes before the value start with the number of its type. The
// call goes through the program table to a small code for its slot. This code looks into one table of selections for the process, with the slot and the
// types of the open arguments as the key, and jumps to the code of the method.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef int64_t Int; typedef uint64_t Word; typedef uint32_t Number;
#define SEPARATE static __attribute__((noinline))
#define JUMP __attribute__((musttail)) return

// ── the machine of the process ─────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { Number slot, types[3]; void *code; const void *list; } Row;                   // `list`: the values of the type parameters, for general code
typedef struct { char *next, *end; Row *rows; Word shift; } Machine;
typedef struct { Number size, depth, is_pointer, above[5]; } Description;                        // `above`: the abstract types above a type, from `Any` down
typedef void *Table;
enum { WIDTH = 8, WIDTH_AND, WIDTH_BOX, MEET, IS_SMALLER, COUNT_SMALLER, AREA, AREA_2, SLOTS };
enum { METHODS = 400, PAIRS = 20, INT = 1, LABEL = 2, ITEM = 3, FIRST_TYPE = 1000 };              // the types of the items are FIRST_TYPE + 7i
static Table memory[SLOTS + 64], *const program = memory + 64;
static Machine machine; static Description descriptions[FIRST_TYPE + 7 * METHODS + 1];
#define MACHINE(table) ((Machine *)(table)[0])
#define MARK(table, slot) (((char *)(table))[-(slot)] = 1)
static Number get_type(const void *value) { return ((const Number *)value)[-2]; }
static inline void *make_value(Table *table, Number type, Word size) {
    Machine *m = MACHINE(table); char *value = m->next + 8;
    if (m->next + 8 + size > m->end) abort();
    m->next += 8 + size; *(Number *)(value - 8) = type; return value;
}
static inline void *make_int(Table *table, Int number) { Int *value = make_value(table, INT, 8); *value = number; return value; }

// ── the table of selections ────────────────────────────────────────────────────────────────────────────────────────────────────────────
static const Word FACTOR = 0x9e3779b97f4a7c15, OTHER = 0xe7037ed1a0b428db;
static inline const Row *find_row(Table *table, Number slot, Number a, Number b) {
    const Machine *m = MACHINE(table); Word key = (Word)a << 32 | slot;
    for (Word at = ((key ^ b * OTHER) * FACTOR) >> m->shift; ; at++) {
        const Row *row = &m->rows[at];
        if (*(const Word *)row == key && row->types[1] == b) return row;
        if (row->slot == 0) return 0;
    }
}
static void add_row(Table *table, Number slot, Number a, Number b, void *code, const void *list) {
    Machine *m = MACHINE(table); Word key = (Word)a << 32 | slot, at = ((key ^ b * OTHER) * FACTOR) >> m->shift;
    while (m->rows[at].slot) at++;
    m->rows[at] = (Row){slot, {a, b, 0}, code, list};
}
// The methods that the first call of a list of types looks at: each has a type for an argument, which can be abstract.
typedef struct { Number types[2]; void *code; } Method;
static Method methods[METHODS + 1]; static Word method_count;
static int fits(Number type, Number declared) {                           // a type is below an abstract type when this stands at its depth
    const Description *below = &descriptions[type], *above = &descriptions[declared];
    return type == declared || (above->depth < below->depth && below->above[above->depth] == declared);
}
SEPARATE void *select_method(Table *table, Number slot, Number a) {       // the rule: the one that each other method accepts too
    const Method *best = 0;
    for (Word i = 0; i < method_count; i++) if (fits(a, methods[i].types[0]) && (!best || fits(methods[i].types[0], best->types[0]))) best = &methods[i];
    if (!best) abort();
    for (Word i = 0; i < method_count; i++) if (fits(a, methods[i].types[0]) && !fits(best->types[0], methods[i].types[0])) abort();
    add_row(table, slot, a, 0, best->code, 0);
    return best->code;
}

// ── the code of the slots ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef Int Width(Table *, const Int *); typedef Int WidthAnd(Table *, const Int *, const Int *); typedef const Int *WidthBox(Table *, const Int *);
SEPARATE Int call_width(Table *table, const Int *item) {
    const Row *row = find_row(table, WIDTH, get_type(item), 0);
    JUMP ((Width *)(row ? row->code : select_method(table, WIDTH, get_type(item))))(table, item);
}
SEPARATE Int call_width_and(Table *table, const Int *item, const Int *more) { const Row *row = find_row(table, WIDTH_AND, get_type(item), 0); if (!row) abort(); JUMP ((WidthAnd *)row->code)(table, item, more); }
SEPARATE const Int *call_width_box(Table *table, const Int *item) { const Row *row = find_row(table, WIDTH_BOX, get_type(item), 0); if (!row) abort(); JUMP ((WidthBox *)row->code)(table, item); }
SEPARATE Int call_meet(Table *table, const Int *a, const Int *b) { const Row *row = find_row(table, MEET, get_type(a), get_type(b)); if (!row) abort(); JUMP ((WidthAnd *)row->code)(table, a, b); }
SEPARATE Int call_is_smaller(Table *table, const Int *a, const Int *b) { const Row *row = find_row(table, IS_SMALLER, get_type(a), get_type(b)); if (!row) abort(); JUMP ((WidthAnd *)row->code)(table, a, b); }
#define CALL(slot, type) ((type *)table[slot])

// ── 400 methods of each function ───────────────────────────────────────────────────────────────────────────────────────────────────────
#define EACH_1(work, p) work(p##0) work(p##1) work(p##2) work(p##3) work(p##4) work(p##5) work(p##6) work(p##7) work(p##8) work(p##9)
#define EACH_2(work, p) EACH_1(work, p##0) EACH_1(work, p##1) EACH_1(work, p##2) EACH_1(work, p##3) EACH_1(work, p##4) EACH_1(work, p##5) EACH_1(work, p##6) EACH_1(work, p##7) EACH_1(work, p##8) EACH_1(work, p##9)
#define EACH(work) EACH_2(work, 10) EACH_2(work, 11) EACH_2(work, 12) EACH_2(work, 13)
#define DEFINE(n) \
    SEPARATE Int width_##n(Table *table, const Int *item) { MARK(table, WIDTH); return *item + n % 7; } \
    SEPARATE Int width_and_##n(Table *table, const Int *item, const Int *more) { MARK(table, WIDTH_AND); return *item + *more + n % 7; } \
    SEPARATE const Int *width_box_##n(Table *table, const Int *item) { MARK(table, WIDTH_BOX); return make_int(table, *item + n % 7); } \
    SEPARATE Int meet_##n(Table *table, const Int *a, const Int *b) { MARK(table, MEET); return *a + *b + n % 7; }
EACH(DEFINE)
#define NAME_1(n) width_##n,
#define NAME_2(n) width_and_##n,
#define NAME_3(n) width_box_##n,
#define NAME_4(n) meet_##n,
static Width *const widths[] = {EACH(NAME_1)}; static WidthAnd *const widths_and[] = {EACH(NAME_2)}; static WidthBox *const width_boxes[] = {EACH(NAME_3)}; static WidthAnd *const meets[] = {EACH(NAME_4)};

// ── the callers, as the compiler would make them ───────────────────────────────────────────────────────────────────────────────────────
typedef struct { char *elements; Int count, room; } Array;
#define CHECK(i, n) if ((Word)(i) >= (Word)(n)) abort()
SEPARATE Int sum_direct(Table *table, const Array *items) { Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); sum += CALL(AREA, Width)(table, ((Int **)items->elements)[i]); } return sum; }
SEPARATE Int sum_width(Table *table, const Array *items) { Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); sum += CALL(WIDTH, Width)(table, ((Int **)items->elements)[i]); } return sum; }
SEPARATE Int sum_tested(Table *table, const Array *items) {              // what Julia does for two methods: the caller has both types in its code
    Int sum = 0;
    for (Int i = 0; i < items->count; i++) {
        CHECK(i, items->count); const Int *item = ((Int **)items->elements)[i];
        if (get_type(item) == FIRST_TYPE) sum += CALL(AREA, Width)(table, item); else if (get_type(item) == FIRST_TYPE + 7) sum += CALL(AREA_2, Width)(table, item); else abort();
    }
    return sum;
}
SEPARATE Int sum_width_and(Table *table, const Array *items) { Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); sum += CALL(WIDTH_AND, WidthAnd)(table, ((Int **)items->elements)[i], make_int(table, i)); } return sum; }
SEPARATE Int sum_width_box(Table *table, const Array *items) { Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); const Int *width = CALL(WIDTH_BOX, WidthBox)(table, ((Int **)items->elements)[i]); if (get_type(width) != INT) abort(); sum += *width; } return sum; }
SEPARATE Int sum_meet(Table *table, const Array *items) { Int sum = 0; for (Int i = 1; i < items->count; i++) { CHECK(i, items->count); sum += CALL(MEET, WidthAnd)(table, ((Int **)items->elements)[i - 1], ((Int **)items->elements)[i]); } return sum; }
SEPARATE Int count_items(Table *table, const Array *items) {              // `x isa Item`
    (void)table; Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); sum += descriptions[get_type(((Int **)items->elements)[i])].above[1] == ITEM; } return sum;
}

// `count_smaller(items::Vector{T}, limit::T) where {T}`: exact code for `Int` and for `Label`, and one general code.
SEPARATE Int is_smaller_int(Table *table, Int a, Int b) { MARK(table, IS_SMALLER); return a < b; }
SEPARATE Int is_smaller_label(Table *table, const Int *a, const Int *b) { MARK(table, IS_SMALLER); return *a < *b; }
SEPARATE Int is_smaller_int_open(Table *table, const Int *a, const Int *b) { return is_smaller_int(table, *a, *b); }       // the entry for a caller that has pointers
SEPARATE Int count_smaller_int(Table *table, const Array *items, Int limit) { Int count = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); MARK(table, IS_SMALLER); count += ((Int *)items->elements)[i] < limit; } return count; }
SEPARATE Int count_smaller_label(Table *table, const Array *items, const Int *limit) { Int count = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); MARK(table, IS_SMALLER); count += *((Int **)items->elements)[i] < *limit; } return count; }
SEPARATE Int count_smaller_general(Table *table, const Number *list, const Array *items, const Int *limit) {
    Int count = 0; const Description *element = &descriptions[list[0]];
    for (Int i = 0; i < items->count; i++) {
        CHECK(i, items->count); const Int *item;
        if (element->is_pointer) item = ((Int **)items->elements)[i];
        else { void *box = make_value(table, list[0], (element->size + 7) & -8); memcpy(box, items->elements + i * element->size, element->size); item = box; }
        count += CALL(IS_SMALLER, WidthAnd)(table, item, limit);
    }
    return count;
}

// ── the measures ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }
static Number state = 1; static Number choose(Number count) { state ^= state << 13; state ^= state >> 17; state ^= state << 5; return (Word)state * count >> 32; }
#ifndef COUNT
#define COUNT 10000
#endif
enum { ROUNDS = 200, SIZE = 64 << 20 };
#define MEASURE(name, work, right) do { double least = 1e18; char *kept = machine.next; Int sum = 0; \
    for (int round = 0; round < ROUNDS; round++) { machine.next = kept; double start = get_time(); sum = (work); double time = (get_time() - start) / COUNT; if (time < least) least = time; } \
    machine.next = kept; if (sum != (right)) { printf("WRONG %s: %ld\n", name, (long)sum); return 1; } printf("%s\t%.2f\n", name, least); } while (0)

int main(void) {
    Table *table = program; char *region = malloc(SIZE); memset(region, 0, SIZE);
    machine = (Machine){region, region + SIZE, calloc((1 << 14) + 64, sizeof(Row)), 64 - 14}; table[0] = &machine;
    void *codes[] = {call_width, call_width_and, call_width_box, call_meet, call_is_smaller, count_smaller_general, widths[0], widths[1]}; memcpy(table + WIDTH, codes, sizeof codes);
    __asm__ volatile("" : : "r"(table) : "memory");                       // the compiler knows no entry
    for (Number i = 0; i < METHODS; i++) descriptions[FIRST_TYPE + 7 * i] = (Description){8, 2, 1, {0, ITEM}};
    descriptions[INT] = (Description){8, 1, 0, {0}}; descriptions[LABEL] = (Description){8, 2, 1, {0, ITEM}}; descriptions[ITEM] = (Description){0, 1, 1, {0}};
    for (Number i = 0; i < METHODS; i++) methods[i] = (Method){{FIRST_TYPE + 7 * i, 0}, widths[i]};
    methods[METHODS] = (Method){{ITEM, 0}, widths[0]}; method_count = METHODS + 1;                 // one more for each item
    double first = 1e18;
    for (int round = 0; round < 50; round++) {
        memset(machine.rows, 0, ((1 << 14) + 64) * sizeof(Row)); double start = get_time();
        for (Number i = 0; i < METHODS; i++) select_method(table, WIDTH, FIRST_TYPE + 7 * i);
        double time = (get_time() - start) / METHODS; if (time < first) first = time;
    }
    printf("first selection, one of 401 methods\t%.2f\n", first);
    for (Number i = 0; i < METHODS; i++) { add_row(table, WIDTH_AND, FIRST_TYPE + 7 * i, 0, widths_and[i], 0); add_row(table, WIDTH_BOX, FIRST_TYPE + 7 * i, 0, width_boxes[i], 0); }
    for (Number i = 0; i < METHODS; i++) add_row(table, MEET, FIRST_TYPE + 7 * (i / PAIRS), FIRST_TYPE + 7 * (i % PAIRS), meets[i], 0);
    for (Number slot = 100; slot < 100 + 8000 / METHODS; slot++) for (Number i = 0; i < METHODS; i++) add_row(table, slot, FIRST_TYPE + 7 * i, 0, 0, 0);        // the rows of the rest of a program
    for (Number kind = 0; kind < 4; kind++) {
        Number count = (Number[]){1, 2, 16, 400}[kind], *kinds = malloc(4 * COUNT); Array items = {malloc(8 * COUNT), COUNT, COUNT}; Int right = 0, right_and = 0, right_meet = 0; char name[80];
        for (Int i = 0; i < COUNT; i++) {
            kinds[i] = choose(count); Int *item = make_value(table, FIRST_TYPE + 7 * kinds[i], 8); *item = 1 + i % 100; ((Int **)items.elements)[i] = item;
            Int width = *item + (1000 + kinds[i]) % 7; right += width; right_and += width + i;
        }
#define NAMED(text) (sprintf(name, "%s, %u types", text, count), name)
        if (count == 1) MEASURE("direct call through the program table", sum_direct(table, &items), right);
        MEASURE(NAMED("select"), sum_width(table, &items), right);
        if (count == 2) MEASURE("a test of the type in the caller, 2 types", sum_tested(table, &items), right);
        MEASURE(NAMED("select, an `Int` as one more argument"), sum_width_and(table, &items), right_and);
        MEASURE(NAMED("select, the result has no known type"), sum_width_box(table, &items), right);
        if (count != 400) {
            for (Int i = 1; i < COUNT; i++) right_meet += *((Int **)items.elements)[i - 1] + *((Int **)items.elements)[i] + (1000 + kinds[i - 1] * PAIRS + kinds[i]) % 7;
            MEASURE(NAMED("select with two arguments"), sum_meet(table, &items), right_meet);
        }
        if (count == 400) MEASURE("`isa` an abstract type", count_items(table, &items), COUNT);
    }
    Number list_int[] = {INT}, list_label[] = {LABEL}; Array numbers = {malloc(8 * COUNT), COUNT, COUNT}, labels = {malloc(8 * COUNT), COUNT, COUNT}; Int right = 0;
    for (Int i = 0; i < COUNT; i++) { Int number = choose(1000); ((Int *)numbers.elements)[i] = number; Int *label = make_value(table, LABEL, 8); *label = number; ((Int **)labels.elements)[i] = label; right += number < 500; }
    add_row(table, IS_SMALLER, INT, INT, is_smaller_int_open, 0); add_row(table, IS_SMALLER, LABEL, LABEL, is_smaller_label, 0);
    Int *limit = make_value(table, LABEL, 8), *limit_box = make_int(table, 500); *limit = 500;
    MEASURE("type parameter, `Int`, exact code", count_smaller_int(table, &numbers, 500), right);
    MEASURE("type parameter, `Int`, general code", CALL(COUNT_SMALLER, __typeof__(count_smaller_general))(table, list_int, &numbers, limit_box), right);
    MEASURE("type parameter, `Label`, exact code", count_smaller_label(table, &labels, limit), right);
    MEASURE("type parameter, `Label`, general code", CALL(COUNT_SMALLER, __typeof__(count_smaller_general))(table, list_label, &labels, limit), right);
    return 0;
}
