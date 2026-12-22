// What does a call of a value cost, such as `is_match(item)` with `is_match::Function`? `closure-costs.jl` builds and runs this program, beside the
// same work in Julia.
//
// A closure is a value with the number of its type in the 8 bytes before it, and then the variables that it uses. The program compares two ways to
// find its code: the description of its type names the entry for each number of arguments, or the table of selections has a row for the type of the
// closure and the types of the arguments. In both ways, the entry gets the closure and each argument as a pointer, and gives its result in a box.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef int64_t Int; typedef uint64_t Word; typedef uint32_t Number; typedef void *Table;
#define SEPARATE static __attribute__((noinline))
enum { CLOSURES = 400, INT = 1, ITEM = 2, ROW_SLOT = 3, FIRST_TYPE = 1000, FIRST_ENTRY = 8000, SLOTS = 9000, COUNT = 10000, ROUNDS = 300, SIZE = 8 << 20 };
static Table memory[2 * SLOTS], *const program = memory + SLOTS;
typedef struct { Number slot, types[2], entry; } Row;
typedef struct { char *next, *end; Row *rows; Word shift; } Machine;
static Machine machine;
#define MACHINE(table) ((Machine *)(table)[0])
#define MARK(table, slot) (((char *)(table))[-(slot)] = 1)
static inline Number get_type(const void *value) { return ((const Number *)value)[-2]; }
static inline void *make_value(Table *table, Number type, Word size) {
    Machine *m = MACHINE(table); char *value = m->next + 8;
    if (m->next + 8 + size > m->end) abort();
    m->next += 8 + size; *(Number *)(value - 8) = type; return value;
}
static inline Int *make_int(Table *table, Int number) { Int *value = make_value(table, INT, 8); *value = number; return value; }

// The code of 400 closures `item -> item.size + limit`, each with its own mark, and the entry of each one.
#define EACH_1(work, p) work(p##0) work(p##1) work(p##2) work(p##3) work(p##4) work(p##5) work(p##6) work(p##7) work(p##8) work(p##9)
#define EACH_2(work, p) EACH_1(work, p##0) EACH_1(work, p##1) EACH_1(work, p##2) EACH_1(work, p##3) EACH_1(work, p##4) EACH_1(work, p##5) EACH_1(work, p##6) EACH_1(work, p##7) EACH_1(work, p##8) EACH_1(work, p##9)
#define EACH(work) EACH_2(work, 10) EACH_2(work, 11) EACH_2(work, 12) EACH_2(work, 13)
typedef Int Body(Table *, Int, const Int *); typedef const Int *Entry(Table *, const Int *, const Int *);
#define DEFINE(n) SEPARATE Int body_##n(Table *table, Int limit, const Int *item) { MARK(table, n); return *item + limit + n % 7; } \
    SEPARATE const Int *entry_##n(Table *table, const Int *closure, const Int *item) { MARK(table, n + 1000); return make_int(table, body_##n(table, *closure, item)); }
EACH(DEFINE)
#define NAME_1(n) entry_##n,
static Entry *const entries[] = {EACH(NAME_1)};

// The way by the description: the third word is the place of the list of the calls, which has the number of the calls, and for each one the number of
// its arguments and the slot of its entry.
static inline Entry *find_by_description(Table *table, const Int *closure, Int count) {
    const Int *description = table[get_type(closure)], *calls = (const Int *)((const char *)description + description[2]);
    for (Int i = 0; i < calls[0]; i++) if (calls[1 + 2 * i] == count) return (Entry *)table[calls[2 + 2 * i]];
    abort();
}
// The way by the table of selections, with its search in the code of the caller.
static const Word FACTOR = 0x9e3779b97f4a7c15, OTHER = 0xe7037ed1a0b428db;
static inline Entry *find_by_table(Table *table, const Int *closure, const Int *item) {
    const Machine *m = MACHINE(table); Word key = (Word)get_type(closure) << 32 | ROW_SLOT; Number b = get_type(item);
    for (Word at = ((key ^ b * OTHER) * FACTOR) >> m->shift; ; at++) {
        const Row *row = &m->rows[at];
        if (*(const Word *)row == key && row->types[1] == b) return (Entry *)table[row->entry];
        if (row->slot == 0) abort();
    }
}
typedef struct { const Int **closures, **items; } Work;
static inline Int read_int(const Int *box) { if (get_type(box) != INT) abort(); return *box; }
SEPARATE Int sum_by_description(Table *table, const Work *work) { Int sum = 0; for (Int i = 0; i < COUNT; i++) sum += read_int(find_by_description(table, work->closures[i], 1)(table, work->closures[i], work->items[i])); return sum; }
SEPARATE Int sum_by_table(Table *table, const Work *work) { Int sum = 0; for (Int i = 0; i < COUNT; i++) sum += read_int(find_by_table(table, work->closures[i], work->items[i])(table, work->closures[i], work->items[i])); return sum; }
SEPARATE Int sum_direct(Table *table, const Work *work) { Int sum = 0; for (Int i = 0; i < COUNT; i++) sum += body_1000(table, *work->closures[i], work->items[i]); return sum; }

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }
static Number state = 1; static Number choose(Number count) { state ^= state << 13; state ^= state >> 17; state ^= state << 5; return (Word)state * count >> 32; }
#define MEASURE(name, work, right) do { double least = 1e18; char *kept = machine.next; Int sum = 0; \
    for (int round = 0; round < ROUNDS; round++) { machine.next = kept; double start = get_time(); sum = (work); double time = (get_time() - start) / COUNT; if (time < least) least = time; } \
    machine.next = kept; if (sum != (right)) { printf("WRONG %s\n", name); return 1; } printf("%s, %u closures\t%.2f\n", name, count, least); } while (0)
int main(void) {
    Table *table = program; char *region = malloc(SIZE); memset(region, 0, SIZE);
    machine = (Machine){region, region + SIZE, calloc((1 << 14) + 64, sizeof(Row)), 64 - 14}; table[0] = &machine;
    static Int descriptions[CLOSURES][6];
    for (Number i = 0; i < CLOSURES; i++) {
        memcpy(descriptions[i], (Int[]){1, 8, 24, 1, 1, FIRST_ENTRY + i}, 48); table[FIRST_TYPE + i] = descriptions[i]; table[FIRST_ENTRY + i] = (void *)entries[i];
        Word key = (Word)(FIRST_TYPE + i) << 32 | ROW_SLOT, at = ((key ^ ITEM * OTHER) * FACTOR) >> machine.shift;
        while (machine.rows[at].slot) at++;
        machine.rows[at] = (Row){ROW_SLOT, {FIRST_TYPE + i, ITEM}, FIRST_ENTRY + i};
    }
    __asm__ volatile("" : : "r"(table) : "memory");
    for (int kind = 0; kind < 4; kind++) {
        Number count = (Number[]){1, 2, 16, 400}[kind]; Work work = {malloc(8 * COUNT), malloc(8 * COUNT)}; Int right = 0;
        for (Int i = 0; i < COUNT; i++) {
            Number k = choose(count); Int *closure = make_value(table, FIRST_TYPE + k, 8), *item = make_value(table, ITEM, 8);
            *closure = i % 10; *item = 1 + i % 100; work.closures[i] = closure; work.items[i] = item; right += *closure + *item + (1000 + k) % 7;
        }
        if (count == 1) MEASURE("a direct call", sum_direct(table, &work), right);
        MEASURE("by the description", sum_by_description(table, &work), right);
        MEASURE("by the table of selections", sum_by_table(table, &work), right);
    }
    return 0;
}
