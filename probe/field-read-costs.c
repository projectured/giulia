// What does the read of a field cost when the program finds the field by its name while it runs? `field-read-costs.jl` builds and runs this program, beside the
// same work in Julia.
//
// The form is that of the plan: a read with a known struct goes to the place of the field. Each other read looks into the table of selections of the process,
// with the type and the name as the key. Its row holds the place and the type of the field, or the code of the own `getproperty` of the struct. The first read for
// a type and a name finds the field in the description of the type and adds the row.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef int64_t Int; typedef uint64_t Word; typedef uint32_t Number;
#define SEPARATE static __attribute__((noinline))
#define JUMP __attribute__((musttail)) return

// ── the machine of the process ─────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { Number slot, types[3]; void *code; Word place; } Row;                           // for a field: `types` has the struct, the name and the type of the field
typedef struct { char *next, *end; Row *rows; Word shift, count; } Machine;
typedef struct { Number name, type, place, is_pointer; } Field;
typedef void *Table;
typedef const void *Getter(Table *, const char *, Number);
typedef struct { Number size, count; Field fields[3]; Getter *getproperty, *exact[3]; } Description;        // `exact`: the code of `getproperty` for each name, when it exists
enum { PROPERTY = 1, FIELD = 2, REST = 100 };                                                   // `x.name` and `getfield(x, name)` have rows of their own
enum { GETPROPERTY = 8, SLOTS = 40, STRUCTS = 20, INT = 1, TEXT, CELL, NOTHING, PLAIN = 1000, WITH_CELLS = 2000 };     // the types are PLAIN + 7n and WITH_CELLS + 7n
static Table memory[SLOTS + 64], *const program = memory + 64;
static Machine machine; static Description descriptions[WITH_CELLS + 7 * STRUCTS];
static Number title = 5001, size = 5002, color = 5003, selection = 5004;                         // a symbol is a number of the process, so the code reads it from memory
#define MACHINE(table) ((Machine *)(table)[0])
#define MARK(table, slot) (((char *)(table))[-(slot)] = 1)
static inline Number get_type(const void *value) { return ((const Number *)value)[-2]; }
static inline void *make_value(Table *table, Number type, Word bytes) {
    Machine *m = MACHINE(table); char *value = m->next + 8;
    if (m->next + 8 + bytes > m->end) abort();
    m->next += 8 + bytes; *(Number *)(value - 8) = type; return value;
}
static Int nothing_memory[2] = {NOTHING}; static const void *const nothing = nothing_memory + 1;

// ── the rows for names ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static const Word FACTOR = 0x9e3779b97f4a7c15, OTHER = 0xe7037ed1a0b428db;
static inline const Row *find_row(Table *table, Number slot, Number a, Number b) {
    const Machine *m = MACHINE(table); Word key = (Word)a << 32 | slot;
    for (Word at = ((key ^ b * OTHER) * FACTOR) >> m->shift; ; at++) {
        const Row *row = &m->rows[at];
        if (*(const Word *)row == key && row->types[1] == b) return row;
        if (row->slot == 0) return 0;
    }
}
static const Row *add_row(Table *table, Row row) {
    Machine *m = MACHINE(table); Word key = (Word)row.types[0] << 32 | row.slot, at = ((key ^ row.types[1] * OTHER) * FACTOR) >> m->shift;
    while (m->rows[at].slot) at++;
    m->rows[at] = row; m->count++; return &m->rows[at];
}
SEPARATE const Row *find_first(Table *table, Number slot, Number type, Number name) {       // the first read for this type and name
    const Description *d = &descriptions[type]; Number at = 0;
    while (at < d->count && d->fields[at].name != name) at++;
    if (slot == PROPERTY && d->getproperty) return add_row(table, (Row){slot, {type, name, 0}, at < d->count && d->exact[at] ? d->exact[at] : d->getproperty, 0});
    if (at == d->count) abort();                                          // the plan: a row with the answer "no field", and a `FieldError`
    return add_row(table, (Row){slot, {type, name, d->fields[at].type}, 0, (Word)d->fields[at].place << 1 | d->fields[at].is_pointer});
}
static inline const Row *find_field(Table *table, Number slot, Number type, Number name) { const Row *row = find_row(table, slot, type, name); return row ? row : find_first(table, slot, type, name); }
static inline const void *read_pointer(Table *table, const char *item, const Row *row) {    // what the field holds, as one pointer
    const char *place = item + (row->place >> 1);
    if (row->place & 1) return *(const void *const *)place;
    Word bytes = descriptions[row->types[2]].size; void *box = make_value(table, row->types[2], bytes);
    if (bytes == 8) *(Word *)box = *(const Word *)place; else memcpy(box, place, bytes);
    return box;
}
static inline Int get_int(const void *value) { if (get_type(value) != INT) abort(); return *(const Int *)value; }

// ── the functions of the system for a read by a name ───────────────────────────────────────────────────────────────────────────────────
SEPARATE const void *get_property(Table *table, const char *item, Number name) {             // `item.size`, when no type of the result is known
    const Row *row = find_field(table, PROPERTY, get_type(item), name);
    if (row->code) JUMP ((Getter *)row->code)(table, item, name);
    return read_pointer(table, item, row);
}
SEPARATE Int get_property_int(Table *table, const char *item, Number name) {                 // `item.size::Int`, or when each field with this name is an `Int`
    const Row *row = find_field(table, PROPERTY, get_type(item), name);
    if (row->types[2] == INT) return *(const Int *)(item + (row->place >> 1));
    return get_int(row->code ? ((Getter *)row->code)(table, item, name) : read_pointer(table, item, row));
}
SEPARATE const void *get_field(Table *table, const char *item, Number type, Number name) { return read_pointer(table, item, find_field(table, FIELD, type, name)); }      // `getfield(item, name)`
SEPARATE Int get_field_int(Table *table, const char *item, Number type, Number name) {
    const Row *row = find_field(table, FIELD, type, name);
    return row->types[2] == INT ? *(const Int *)(item + (row->place >> 1)) : get_int(read_pointer(table, item, row));
}
SEPARATE const void *get_field_pointer(Table *table, const char *item, Number type, Number name) { return *(const void *const *)(item + (find_field(table, FIELD, type, name)->place >> 1)); }     // each field of the struct is a pointer

// ── 20 structs with cells, each with its own `getproperty(x, name) = name === :selection ? nothing : getfield(x, name).value` ─────────────
typedef struct { const void *value; } Cell;
typedef struct { const void *title; Int size, color; } Plain;
typedef struct { const Cell *title, *size, *color; } WithCells;
#define EACH(work) work(0) work(1) work(2) work(3) work(4) work(5) work(6) work(7) work(8) work(9) work(10) work(11) work(12) work(13) work(14) work(15) work(16) work(17) work(18) work(19)
#define DEFINE(n) \
    SEPARATE const void *get_title_##n(Table *table, const char *x, Number name) { (void)name; MARK(table, GETPROPERTY + n); return ((const WithCells *)x)->title->value; } \
    SEPARATE const void *get_size_##n(Table *table, const char *x, Number name) { (void)name; MARK(table, GETPROPERTY + n); return ((const WithCells *)x)->size->value; } \
    SEPARATE const void *get_color_##n(Table *table, const char *x, Number name) { (void)name; MARK(table, GETPROPERTY + n); return ((const WithCells *)x)->color->value; } \
    SEPARATE const void *get_any_##n(Table *table, const char *x, Number name) { \
        MARK(table, GETPROPERTY + n); if (name == selection) return nothing; \
        return ((const Cell *)get_field_pointer(table, x, WITH_CELLS + 7 * n, name))->value; }
EACH(DEFINE)
#define EXACT(n) {get_title_##n, get_size_##n, get_color_##n},
#define GENERAL(n) get_any_##n,
static Getter *const exact[][3] = {EACH(EXACT)}; static Getter *const general[] = {EACH(GENERAL)};

// ── the callers, as the compiler would make them ───────────────────────────────────────────────────────────────────────────────────────
typedef struct { const char **elements; Int count, room; } Array;
#define CHECK(i, n) if ((Word)(i) >= (Word)(n)) abort()
#define SUM(expression) Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); const char *x = items->elements[i]; sum += (expression); } return sum
#define SUM_NAMES(expression) Int sum = 0; for (Int i = 0; i < items->count; i++) { CHECK(i, items->count); CHECK(i, names->count); const char *x = items->elements[i]; Number name = names->elements[i]; sum += (expression); } return sum
typedef struct { const Number *elements; Int count, room; } Names;
SEPARATE Int sum_known(Table *table, const Array *items) { (void)table; SUM(((const Plain *)x)->size); }
SEPARATE Int sum_known_cells_by_hand(Table *table, const Array *items) { (void)table; SUM(get_int(((const WithCells *)x)->size->value)); }
// The copy of `getproperty` in a caller that knows the struct. `at` is the number of the field when the caller knows the name, so the test of the name is gone.
static inline const void *copy_of_getproperty(Table *table, const char *x, int at) { MARK(table, GETPROPERTY); return (at == 0 ? ((const WithCells *)x)->title : at == 1 ? ((const WithCells *)x)->size : ((const WithCells *)x)->color)->value; }
SEPARATE Int sum_known_cells(Table *table, const Array *items) { SUM(get_int(copy_of_getproperty(table, x, 1))); }
SEPARATE Int sum_open(Table *table, const Array *items) { SUM(get_property_int(table, x, size)); }
SEPARATE Int sum_open_box(Table *table, const Array *items) { SUM(get_int(get_property(table, x, size))); }
SEPARATE Int sum_names(Table *table, const Array *items, const Names *names) { SUM_NAMES(get_property_int(table, x, name)); }
SEPARATE Int sum_known_names(Table *table, const Array *items, const Names *names) { SUM_NAMES(get_field_int(table, x, PLAIN, name)); }
SEPARATE Int sum_known_names_box(Table *table, const Array *items, const Names *names) { SUM_NAMES(get_int(get_field(table, x, PLAIN, name))); }
SEPARATE Int sum_known_cells_names(Table *table, const Array *items, const Names *names) {       // a copy of `getproperty`, with a name that is a value
    SUM_NAMES((MARK(table, GETPROPERTY), get_int(name == selection ? nothing : ((const Cell *)get_field_pointer(table, x, WITH_CELLS, name))->value)));
}

// ── the measures ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }
static Number state = 1; static Number choose(Number count) { state ^= state << 13; state ^= state >> 17; state ^= state << 5; return (Word)state * count >> 32; }
enum { ROUNDS = 400, REGION = 64 << 20, MOST = 100000 };
#define MEASURE(text, work, right) do { double least = 1e18; char *kept = machine.next; Int sum = 0; \
    for (int round = 0; round < ROUNDS; round++) { machine.next = kept; double start = get_time(); sum = (work); double time = (get_time() - start) / count; if (time < least) least = time; } \
    machine.next = kept; if (sum != (right)) { printf("WRONG %s: %ld\n", text, (long)sum); return 1; } printf("%s\t%s\t%.2f\n", order, text, least); } while (0)
static void clear(Table *table, int is_exact) {                           // an empty table, and then 8,000 rows of the rest of a program
    Machine *m = MACHINE(table); memset(m->rows, 0, ((1 << 14) + 64) * sizeof(Row)); m->count = 0;
    for (Number slot = REST; slot < REST + 20; slot++) for (Number i = 0; i < 400; i++) add_row(table, (Row){slot, {PLAIN + 7 * i, 0, 0}, 0, 0});
    for (Number n = 0; n < STRUCTS; n++) memcpy(descriptions[WITH_CELLS + 7 * n].exact, is_exact ? exact[n] : (Getter *[3]){0}, sizeof exact[n]);
}

int main(void) {
    Table *table = program; char *region = malloc(REGION); memset(region, 0, REGION);
    machine = (Machine){region, region + REGION, malloc(((1 << 14) + 64) * sizeof(Row)), 64 - 14, 0}; table[0] = &machine;
    __asm__ volatile("" : : "r"(table), "r"(&title), "r"(&size), "r"(&color), "r"(&selection) : "memory");       // the compiler knows no entry and no symbol
    descriptions[INT] = (Description){.size = 8};
    for (Number n = 0; n < STRUCTS; n++) {
        descriptions[PLAIN + 7 * n] = (Description){24, 3, {{title, TEXT, 0, 1}, {size, INT, 8, 0}, {color, INT, 16, 0}}, 0, {0}};
        descriptions[WITH_CELLS + 7 * n] = (Description){24, 3, {{title, CELL, 0, 1}, {size, CELL, 8, 1}, {color, CELL, 16, 1}}, general[n], {0}};
    }
    double first = 1e18;
    for (int round = 0; round < 200; round++) {
        clear(table, 1); double start = get_time();
        for (Number n = 0; n < STRUCTS; n++) { find_first(table, PROPERTY, PLAIN + 7 * n, size); find_first(table, PROPERTY, WITH_CELLS + 7 * n, color); }
        double time = (get_time() - start) / (2 * STRUCTS); if (time < first) first = time;
    }
    printf("\tthe first read for a struct and a name\t%.2f\n", first);
    char *start = machine.next;
    for (int by_chance = 0; by_chance < 2; by_chance++) for (int kind = 0; kind < 3; kind++) {
        const char *order = by_chance ? "by chance" : "in turn"; Int count = by_chance ? 10000 : 1000; int has_cells = kind > 0; clear(table, kind < 2);
        const char *kinds = (const char *[]){"without cells", "with cells", "with cells, general code"}[kind]; char text[120];
#define NAMED(...) (sprintf(text, "%s: ", kinds), sprintf(text + strlen(text), __VA_ARGS__), text)
        for (int c = 0; c < 3; c++) {
            Number structs = (Number[]){1, 4, 20}[c]; machine.next = start; Int right = 0, right_names = 0;
            Array items = {malloc(8 * count), count, count}; Number *chosen = malloc(4 * count); Names names = {chosen, count, count};
            for (Int i = 0; i < count; i++) {
                Number n = by_chance ? choose(structs) : i % structs; int is_size = by_chance ? choose(2) : !(i & 1); Int a = 1001 + i, b = 5 + a;
                if (has_cells) {
                    const Cell *cells[3]; Int *numbers[2] = {make_value(table, INT, 8), make_value(table, INT, 8)}; *numbers[0] = a; *numbers[1] = b;
                    for (int f = 0; f < 3; f++) { Cell *cell = make_value(table, CELL, 8); cell->value = f ? numbers[f - 1] : nothing; cells[f] = cell; }
                    memcpy((void *)(items.elements[i] = make_value(table, WITH_CELLS + 7 * n, 24)), cells, 24);
                } else { Plain *item = make_value(table, PLAIN + 7 * n, 24); *item = (Plain){nothing, a, b}; items.elements[i] = (char *)item; }
                chosen[i] = is_size ? size : color; right += a; right_names += is_size ? a : b;
            }
            if (c == 0 && kind == 0) {
                MEASURE(NAMED("the struct and the name are known"), sum_known(table, &items), right);
                MEASURE(NAMED("only the struct is known"), sum_known_names(table, &items, &names), right_names);
                MEASURE(NAMED("only the struct is known, and the result gets a box"), sum_known_names_box(table, &items, &names), right_names);
            }
            if (c == 0 && kind == 1) {
                MEASURE(NAMED("the struct and the name are known"), sum_known_cells(table, &items), right);
                MEASURE(NAMED("the struct and the name are known, the two reads without the method"), sum_known_cells_by_hand(table, &items), right);
                MEASURE(NAMED("only the struct is known"), sum_known_cells_names(table, &items, &names), right_names);
            }
            MEASURE(NAMED("%u structs, only the name is known", structs), sum_open(table, &items), right);
            if (kind == 0) MEASURE(NAMED("%u structs, only the name is known, and the result gets a box", structs), sum_open_box(table, &items), right);
            MEASURE(NAMED("%u structs, nothing is known", structs), sum_names(table, &items, &names), right_names);
        }
        if (kind == 0 && by_chance && machine.count != 8000 + 2 * STRUCTS + 2) { printf("WRONG number of rows: %lu\n", (unsigned long)machine.count); return 1; }
    }
    return 0;
}
