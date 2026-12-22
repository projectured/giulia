// What does an operation with values of open types cost, such as `a + b` and `items[i]`? `operation-costs.jl` builds and runs this program, beside the same
// work in Julia.
//
// The boxes, the arrays, the descriptions of the types and the table of selections have the form of `runtime/Runtime.h` and `runtime/Machine.c`. Each
// operation has up to three forms:
//   today    the code of `select +(Any, Any)` asks the table of selections for each call, as each other call with open types does today
//   slot     the code of `select +(Any, Any)` first tests for values of the language itself, and asks the table only for a value of the program. This is right
//            for each program, because no method of a program takes only types of the language (proposal P1 of the plan).
//   caller   the caller tests for two `Int` itself, and else calls the form "slot"
// The form "row" is the form "today" with another table of selections: a row holds up to four types itself. Today a row has the place of its types in a second
// array, and `memcmp` compares them. The forms "slot" and "caller" use the table of the form "row".
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef int64_t Int; typedef uint64_t Word; typedef void *Table;
#define SEPARATE static __attribute__((noinline))

// ── the run process ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { Int kind, size, place_count, places[]; } TypeDescription;
typedef struct { Int kind, type, seed, count, fields[]; } JuliaPart;
typedef struct { char *elements; Int count, room; } Array;
typedef struct Machine { char *next, *end; char *(*select_method)(Table *, Int, Int, const Int *, Int); void *(*add)(Table *, const void *, const void *); int (*is_less)(Table *, const void *, const void *); } Machine;
typedef struct { const Int *methods; Int select, entry, types_place, count; } Selection;
enum { DESCRIPTION_STRUCT = 1, DESCRIPTION_ARRAY };
enum { INT64, INT32, INT16, INT8, UINT64, UINT32, UINT16, UINT8, FLOAT64, FLOAT32, NUMBERS, STRUCT, ARRAY };             // the kinds, in the order of `operation-costs.jl`
enum { SELECT_ADD = 1, METHODS_ADD, OPEN_ADD_NUMBERS, OPEN_ADD_MONEY, SELECT_LESS, METHODS_LESS, OPEN_LESS_NUMBERS, OPEN_LESS_MONEY, SELECT_LENGTH, METHODS_LENGTH, OPEN_LENGTH_ARRAY, OPEN_LENGTH_LIST,
       SELECT_INDEX, METHODS_INDEX, OPEN_INDEX_ARRAY, OPEN_INDEX_LIST, SELECT_ROW, METHODS_ROW, SELECT_ROW_INDENT, METHODS_ROW_INDENT, READ_EXACT, READ_DEFAULT,
       SLOT_ADD, SLOT_LESS, SLOT_LENGTH, SLOT_INDEX, SLOT_INDEX_NUMBER, OPEN_ROW = 100, OPEN_ROW_INDENT = 200, TYPE = 1000, MONEY = 2000, LIST = 2007, ITEM = 2014, ITEMS = 16, ARRAY_TYPE = 3000, VECTOR_ANY = 3070, SLOTS = 4000 };
static Table memory[2 * SLOTS], *const program = memory + SLOTS;
static Machine machine;
#define MACHINE(table) ((Machine *)(table)[0])
#define MARK(table, slot) (((char *)(table))[-(slot)] = 1)
#define CALL(slot, type) ((type *)table[slot])
static inline Int get_type(const void *value) { return ((const Word *)value)[-1] & 0xffffffff; }
static inline const JuliaPart *find_julia_part(const TypeDescription *description) {
    const Int *word = description->places + description->place_count; word += 1 + word[0]; word += 2 + 2 * word[1]; return (const JuliaPart *)word;
}
static inline Int get_kind(Table *table, const void *value) { return find_julia_part(table[get_type(value)])->kind; }
static inline void *make_object(Table *table, Int type, Int size) {
    Machine *m = MACHINE(table); char *value = m->next, *after = value + ((size + 15) & -8);
    if (after > m->end) abort();
    m->next = after; *(Int *)value = type; return value + 8;
}
static inline void *make_int(Table *table, Int number) { Int *value = make_object(table, TYPE, 8); *value = number; return value; }

static Selection *selections; static Int selection_room, *selection_types, selection_types_count;
static Word hash_selection(const Int *methods, const Int *types, Int count) {
    Word hash = (Word)methods * 0x9E3779B97F4A7C15u;
    for (Int i = 0; i < count; i++) hash = (hash ^ (Word)types[i]) * 0x9E3779B97F4A7C15u;
    return hash ^ (hash >> 29);
}
static Selection *find_selection_row(const Int *methods, const Int *types, Int count) {
    Word i = hash_selection(methods, types, count) & (selection_room - 1);
    while (selections[i].methods) {
        Selection *row = &selections[i];
        if (row->methods == methods && row->count == count && memcmp(selection_types + row->types_place, types, count * sizeof *types) == 0) return row;
        i = (i + 1) & (selection_room - 1);
    }
    return &selections[i];
}
SEPARATE char *select_method(Table *table, Int select, Int methods, const Int *types, Int count) {
    (void)select; Selection *row = find_selection_row(table[methods], types, count);
    if (!row->methods) abort();
    return table[row->entry];
}

// The other table: a type number has 4 bytes, so two words of the row hold four types. A call with more types would use the table above.
typedef struct { const Int *methods; Word types[2]; Int entry; } RowSelection;
static RowSelection *row_selections;
static inline RowSelection *find_row(const Int *methods, Word first, Word second) {
    Word hash = ((Word)methods ^ first * 0xe7037ed1a0b428db ^ second * 0x8ebc6af09c88c6e3) * 0x9E3779B97F4A7C15u;
    for (Word i = hash >> (64 - 14); ; i = (i + 1) & (selection_room - 1)) {
        RowSelection *row = &row_selections[i];
        if (row->methods == methods && row->types[0] == first && row->types[1] == second) return row;
        if (!row->methods) return row;
    }
}
static inline Word pack(const Int *types, Int count, Int first) { return (first < count ? (Word)types[first] : 0) | (first + 1 < count ? (Word)types[first + 1] << 32 : 0); }
static void add_selection(Int select, const Int *methods, const Int *types, Int count, Int entry) {
    memcpy(selection_types + selection_types_count, types, count * sizeof *types);
    *find_selection_row(methods, types, count) = (Selection){methods, select, entry, selection_types_count, count}; selection_types_count += count;
    Word first = pack(types, count, 0), second = pack(types, count, 2); *find_row(methods, first, second) = (RowSelection){methods, {first, second}, entry};
}
SEPARATE char *select_method_in_row(Table *table, Int select, Int methods, const Int *types, Int count) {
    (void)select; RowSelection *row = find_row(table[methods], pack(types, count, 0), pack(types, count, 2));
    if (!row->methods) abort();
    return table[row->entry];
}

// ── the numbers ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static unsigned char sum_kinds[NUMBERS][NUMBERS]; static const Int SIZES[NUMBERS] = {8, 4, 2, 1, 8, 4, 2, 1, 8, 4};
static Int get_sum_kind(Int a, Int b) {                                   // the table of section 5 of the plan
    if (a >= FLOAT64 || b >= FLOAT64) return a == FLOAT64 || b == FLOAT64 ? FLOAT64 : FLOAT32;
    return SIZES[a] != SIZES[b] ? (SIZES[a] > SIZES[b] ? a : b) : a > b ? a : b;
}
static inline Word read_whole(Int kind, const void *value) {
    switch (kind) {
        case INT64: case UINT64: return *(const Word *)value; case INT32: return *(const int32_t *)value; case INT16: return *(const int16_t *)value; case INT8: return *(const int8_t *)value;
        case UINT32: return *(const uint32_t *)value; case UINT16: return *(const uint16_t *)value; default: return *(const uint8_t *)value;
    }
}
static inline double read_double(Int kind, const void *value) { return kind == FLOAT64 ? *(const double *)value : kind == FLOAT32 ? *(const float *)value : kind == UINT64 ? (double)read_whole(kind, value) : (double)(Int)read_whole(kind, value); }
static inline float read_single(Int kind, const void *value) { return kind == FLOAT32 ? *(const float *)value : kind == UINT64 ? (float)read_whole(kind, value) : (float)(Int)read_whole(kind, value); }
SEPARATE void *add_numbers(Table *table, const void *a, const void *b) {
    Int p = get_kind(table, a), q = get_kind(table, b), kind = sum_kinds[p][q]; void *result = make_object(table, TYPE + 7 * kind, SIZES[kind]);
    if (kind == FLOAT64) *(double *)result = read_double(p, a) + read_double(q, b);
    else if (kind == FLOAT32) *(float *)result = read_single(p, a) + read_single(q, b);
    else { Word sum = read_whole(p, a) + read_whole(q, b); switch (SIZES[kind]) { case 8: *(Word *)result = sum; break; case 4: *(uint32_t *)result = sum; break; case 2: *(uint16_t *)result = sum; break; default: *(uint8_t *)result = sum; } }
    return result;
}
static inline int is_whole_less(Int p, Word x, Int q, Word y) { int below = p < UINT64 && (Int)x < 0, other = q < UINT64 && (Int)y < 0; return below != other ? below : below ? (Int)x < (Int)y : x < y; }
static inline int compare_whole_float(Int p, Word x, double y) {           // -1, 0 or 1 by the exact values, and 2 for a `NaN`
    if (y != y) return 2;
    if (p == UINT64) { if (y >= 0x1p64) return -1; if (y < 0) return 1; Word t = (Word)y; return x < t ? -1 : x > t ? 1 : (double)t < y ? -1 : 0; }
    if (y >= 0x1p63) return -1;
    if (y < -0x1p63) return 1;
    Int t = (Int)y; return (Int)x < t ? -1 : (Int)x > t ? 1 : (double)t < y ? -1 : (double)t > y ? 1 : 0;
}
SEPARATE int is_less_numbers(Table *table, const void *a, const void *b) {
    Int p = get_kind(table, a), q = get_kind(table, b);
    if (p < FLOAT64 && q < FLOAT64) return is_whole_less(p, read_whole(p, a), q, read_whole(q, b));
    if (p >= FLOAT64 && q >= FLOAT64) return read_double(p, a) < read_double(q, b);
    return p < FLOAT64 ? compare_whole_float(p, read_whole(p, a), read_double(q, b)) == -1 : compare_whole_float(q, read_whole(q, b), read_double(p, a)) == 1;
}

// ── the code of the slots ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef void *Add(Table *, const void *, const void *); typedef int Less(Table *, const void *, const void *); typedef Int Length(Table *, const void *); typedef void *Index(Table *, const void *, const Int *); typedef void *IndexNumber(Table *, const void *, Int);
typedef Int Row(Table *, const Int *); typedef Int RowIndent(Table *, const Int *, const Int *);
#define SELECT_1(select, methods, a) ({ Int types[] = {get_type(a)}; MACHINE(table)->select_method(table, select, methods, types, 1); })
#define SELECT_2(select, methods, a, b) ({ Int types[] = {get_type(a), get_type(b)}; MACHINE(table)->select_method(table, select, methods, types, 2); })
SEPARATE void *add_money(Table *table, const Int *a, const Int *b) { MARK(table, OPEN_ADD_MONEY); Int *sum = make_object(table, MONEY, 8); *sum = *a + *b; return sum; }
SEPARATE int is_less_money(Table *table, const Int *a, const Int *b) { MARK(table, OPEN_LESS_MONEY); return *a < *b; }
SEPARATE void *select_add(Table *table, const void *a, const void *b) { MARK(table, SELECT_ADD); return ((Add *)SELECT_2(SELECT_ADD, METHODS_ADD, a, b))(table, a, b); }
SEPARATE int select_less(Table *table, const void *a, const void *b) { MARK(table, SELECT_LESS); return ((Less *)SELECT_2(SELECT_LESS, METHODS_LESS, a, b))(table, a, b); }
SEPARATE void *slot_add(Table *table, const void *a, const void *b) {
    MARK(table, SLOT_ADD); Int p = get_type(a), q = get_type(b);
    if (p == TYPE && q == TYPE) return make_int(table, *(const Int *)a + *(const Int *)b);
    if (p == TYPE + 7 * FLOAT64 && q == p) { double *sum = make_object(table, p, 8); *sum = *(const double *)a + *(const double *)b; return sum; }
    if (get_kind(table, a) < NUMBERS && get_kind(table, b) < NUMBERS) return MACHINE(table)->add(table, a, b);
    return ((Add *)SELECT_2(SELECT_ADD, METHODS_ADD, a, b))(table, a, b);
}
SEPARATE int slot_less(Table *table, const void *a, const void *b) {
    MARK(table, SLOT_LESS); Int p = get_type(a), q = get_type(b);
    if (p == TYPE && q == TYPE) return *(const Int *)a < *(const Int *)b;
    if (p == TYPE + 7 * FLOAT64 && q == p) return *(const double *)a < *(const double *)b;
    if (get_kind(table, a) < NUMBERS && get_kind(table, b) < NUMBERS) return MACHINE(table)->is_less(table, a, b);
    return ((Less *)SELECT_2(SELECT_LESS, METHODS_LESS, a, b))(table, a, b);
}
SEPARATE Int length_array(Table *table, const Array *items) { (void)table; return items->count; }
SEPARATE Int length_list(Table *table, const Array *const *list) { MARK(table, OPEN_LENGTH_LIST); return (*list)->count; }          // a struct of the program with an array
SEPARATE Int select_length(Table *table, const void *items) { MARK(table, SELECT_LENGTH); return ((Length *)SELECT_1(SELECT_LENGTH, METHODS_LENGTH, items))(table, items); }
SEPARATE Int slot_length(Table *table, const void *items) {
    MARK(table, SLOT_LENGTH); if (((const TypeDescription *)table[get_type(items)])->kind == DESCRIPTION_ARRAY) return ((const Array *)items)->count;
    return ((Length *)SELECT_1(SELECT_LENGTH, METHODS_LENGTH, items))(table, items);
}
static inline void *read_element(Table *table, const Array *items, Int index) {           // an element that is no address gets a box
    if ((Word)(index - 1) >= (Word)items->count) abort();
    const TypeDescription *description = table[get_type(items)];
    if (description->place_count == 1 && description->size == 8) return ((void **)items->elements)[index - 1];
    Int size = description->size, type = find_julia_part(description)->count; void *box = make_object(table, type, size); const char *element = items->elements + (index - 1) * size;
    if (size == 8) memcpy(box, element, 8); else if (size == 4) memcpy(box, element, 4); else if (size == 1) memcpy(box, element, 1); else memcpy(box, element, size);
    return box;
}
SEPARATE void *index_array(Table *table, const Array *items, const Int *index) { return read_element(table, items, *index); }
SEPARATE void *index_list(Table *table, const Array *const *list, const Int *index) { MARK(table, OPEN_INDEX_LIST); const Array *items = *list; if ((Word)(*index - 1) >= (Word)items->count) abort(); return ((void **)items->elements)[*index - 1]; }
SEPARATE void *select_index(Table *table, const void *items, const Int *index) { MARK(table, SELECT_INDEX); return ((Index *)SELECT_2(SELECT_INDEX, METHODS_INDEX, items, index))(table, items, index); }
SEPARATE void *slot_index(Table *table, const void *items, const Int *index) {
    MARK(table, SLOT_INDEX); if (((const TypeDescription *)table[get_type(items)])->kind == DESCRIPTION_ARRAY) return read_element(table, items, *index);
    return ((Index *)SELECT_2(SELECT_INDEX, METHODS_INDEX, items, index))(table, items, index);
}
SEPARATE void *slot_index_number(Table *table, const void *items, Int index) {                // the index comes as a number, and only the table needs its box
    MARK(table, SLOT_INDEX_NUMBER); if (((const TypeDescription *)table[get_type(items)])->kind == DESCRIPTION_ARRAY) return read_element(table, items, index);
    const Int *box = make_int(table, index); return ((Index *)SELECT_2(SELECT_INDEX, METHODS_INDEX, items, box))(table, items, box);
}

// `row(item::ItemN; indent::Int = 2)`: the small code for no keyword, and the entry for the keyword `indent`. Both hold a copy of the body.
#define EACH(work) work(0) work(1) work(2) work(3) work(4) work(5) work(6) work(7) work(8) work(9) work(10) work(11) work(12) work(13) work(14) work(15)
#define DEFINE(n) SEPARATE Int row_##n(Table *table, const Int *item) { MARK(table, OPEN_ROW + n); return *item + 2 + n % 7; } \
    SEPARATE Int row_indent_##n(Table *table, const Int *item, const Int *indent) { MARK(table, OPEN_ROW_INDENT + n); return *item + *indent + n % 7; }
EACH(DEFINE)
#define NAME(n) row_##n,
#define NAME_INDENT(n) row_indent_##n,
static Row *const rows[] = {EACH(NAME)}; static RowIndent *const rows_indent[] = {EACH(NAME_INDENT)};
SEPARATE Int select_row(Table *table, const Int *item) { MARK(table, SELECT_ROW); return ((Row *)SELECT_1(SELECT_ROW, METHODS_ROW, item))(table, item); }
SEPARATE Int select_row_indent(Table *table, const Int *item, const Int *indent) { MARK(table, SELECT_ROW_INDENT); return ((RowIndent *)SELECT_1(SELECT_ROW_INDENT, METHODS_ROW_INDENT, item))(table, item, indent); }
SEPARATE Int read_exact(Table *table, const Int *item) { MARK(table, READ_EXACT); return *item + 1; }
SEPARATE Int read_default(Table *table, const Int *item) { MARK(table, READ_DEFAULT); return *item + 1; }

// ── the callers, as the compiler would make them ──────────────────────────────────────────────────────────────────────────────────────
#define CHECK(i, n) if ((Word)(i) >= (Word)(n)) abort()
#define ITEM_AT(items, i) (((void **)(items)->elements)[i])
#define LOOP(first, work) for (Int i = first; i < items->count; i++) { CHECK(i, items->count); work }
SEPARATE void add_table(Table *table, const Array *items, const Array *out) { LOOP(1, CHECK(i, out->count); ITEM_AT(out, i) = CALL(SELECT_ADD, Add)(table, ITEM_AT(items, i - 1), ITEM_AT(items, i));) }
SEPARATE void add_slot(Table *table, const Array *items, const Array *out) { LOOP(1, CHECK(i, out->count); ITEM_AT(out, i) = CALL(SLOT_ADD, Add)(table, ITEM_AT(items, i - 1), ITEM_AT(items, i));) }
SEPARATE void add_caller(Table *table, const Array *items, const Array *out) {
    LOOP(1, CHECK(i, out->count); const Int *a = ITEM_AT(items, i - 1); const Int *b = ITEM_AT(items, i);
        ITEM_AT(out, i) = get_type(a) == TYPE && get_type(b) == TYPE ? make_int(table, *a + *b) : CALL(SLOT_ADD, Add)(table, a, b);)
}
SEPARATE Int less_table(Table *table, const Array *items) { Int count = 0; LOOP(1, count += CALL(SELECT_LESS, Less)(table, ITEM_AT(items, i - 1), ITEM_AT(items, i));) return count; }
SEPARATE Int less_slot(Table *table, const Array *items) { Int count = 0; LOOP(1, count += CALL(SLOT_LESS, Less)(table, ITEM_AT(items, i - 1), ITEM_AT(items, i));) return count; }
SEPARATE Int less_caller(Table *table, const Array *items) {
    Int count = 0; LOOP(1, const Int *a = ITEM_AT(items, i - 1); const Int *b = ITEM_AT(items, i); count += get_type(a) == TYPE && get_type(b) == TYPE ? *a < *b : CALL(SLOT_LESS, Less)(table, a, b);) return count;
}
SEPARATE Int length_table(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(SELECT_LENGTH, Length)(table, ITEM_AT(items, i));) return sum; }
SEPARATE Int length_slot(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(SLOT_LENGTH, Length)(table, ITEM_AT(items, i));) return sum; }
SEPARATE void index_table(Table *table, const Array *items, const Array *out) { LOOP(0, CHECK(i, out->count); ITEM_AT(out, i) = CALL(SELECT_INDEX, Index)(table, ITEM_AT(items, i), make_int(table, 1 + (i & 3)));) }
SEPARATE void index_slot(Table *table, const Array *items, const Array *out) { LOOP(0, CHECK(i, out->count); ITEM_AT(out, i) = CALL(SLOT_INDEX, Index)(table, ITEM_AT(items, i), make_int(table, 1 + (i & 3)));) }
SEPARATE void index_number(Table *table, const Array *items, const Array *out) { LOOP(0, CHECK(i, out->count); ITEM_AT(out, i) = CALL(SLOT_INDEX_NUMBER, IndexNumber)(table, ITEM_AT(items, i), 1 + (i & 3));) }
SEPARATE Int sum_rows(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(SELECT_ROW, Row)(table, ITEM_AT(items, i));) return sum; }
SEPARATE Int sum_rows_indent(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(SELECT_ROW_INDENT, RowIndent)(table, ITEM_AT(items, i), make_int(table, i));) return sum; }
SEPARATE Int sum_exact(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(READ_EXACT, Row)(table, ITEM_AT(items, i));) return sum; }
SEPARATE Int sum_invoke(Table *table, const Array *items) { Int sum = 0; LOOP(0, sum += CALL(READ_DEFAULT, Row)(table, ITEM_AT(items, i));) return sum; }
static inline int is_below(Table *table, const void *value, Int type) {
    const TypeDescription *description = table[get_type(value)]; const Int *above = description->places + description->place_count;
    for (Int i = 1; i <= above[0]; i++) if (above[i] == type) return 1;
    return 0;
}
SEPARATE Int sum_invoke_tested(Table *table, const Array *items) { Int sum = 0; LOOP(0, const Int *item = ITEM_AT(items, i); if (!is_below(table, item, 77)) abort(); sum += CALL(READ_DEFAULT, Row)(table, item);) return sum; }

// ── the measures ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }
static uint32_t state = 1; static uint32_t choose(uint32_t count) { state ^= state << 13; state ^= state >> 17; state ^= state << 5; return (Word)state * count >> 32; }
enum { COUNT = 10000, ROUNDS = 300, SIZE = 64 << 20 };
static Word read_bits(Table *table, const void *value) {                  // the bits and the kind of a result, for the comparison with Julia
    Int type = get_type(value), kind = type == MONEY ? STRUCT : get_kind(table, value); Word bits = 0; memcpy(&bits, value, kind < NUMBERS ? SIZES[kind] : 8); return bits * (kind + 1);
}
#define MEASURE_TABLE(name, work, right) do { machine.select_method = select_method; MEASURE(name, "today", work, right); machine.select_method = select_method_in_row; MEASURE(name, "row", work, right); } while (0)
#define MEASURE(name, form, work, right) do { double least = 1e18; char *kept = machine.next; Word sum = 0; \
    for (int round = 0; round < ROUNDS; round++) { machine.next = kept; double start = get_time(); Int given = 0; work; double time = (get_time() - start) / COUNT; if (time < least) least = time; sum = given; } \
    sum = right; printf("%s\t%s\t%.2f\t%llu\n", name, form, least, (unsigned long long)sum); machine.next = kept; } while (0)
static Word add_bits(Table *table, const Array *out, Int first) { Word sum = 0; for (Int i = first; i < out->count; i++) sum += read_bits(table, ITEM_AT(out, i)); return sum; }
static void describe(Int type, Int kind, Int size, Int places, Int is_item, Int julia_kind, Int count) {
    Int *words = calloc(32, 8), *word = words; *word++ = kind; *word++ = size; *word++ = places; for (Int i = 0; i < places; i++) *word++ = 0;
    *word++ = is_item; if (is_item) *word++ = 77;
    *word++ = 1; *word++ = 1; *word++ = 0; *word++ = size;                // how `===` compares, and one part
    *word++ = julia_kind; *word++ = type; *word++ = 1; *word++ = count; program[type] = words;
}
static void *make_number(Table *table, Int kind, Int n) {
    void *box = make_object(table, TYPE + 7 * kind, SIZES[kind]);
    if (kind == FLOAT64) *(double *)box = n + 0.25; else if (kind == FLOAT32) *(float *)box = n + 0.25f; else memcpy(box, &n, SIZES[kind]);
    return box;
}
static Array *make_array(Table *table, Int type, Int count, Int size) { Array *a = make_object(table, type, 24); *a = (Array){malloc(count * size + 8), count, count}; return a; }

int main(void) {
    Table *table = program; char *region = malloc(SIZE); memset(region, 0, SIZE);
    machine = (Machine){region, region + SIZE, select_method, add_numbers, is_less_numbers}; table[0] = &machine;
    selection_room = 1 << 14; selections = calloc(selection_room, sizeof *selections); row_selections = calloc(selection_room, sizeof *row_selections); selection_types = calloc(1 << 16, 8);
    for (Int a = 0; a < NUMBERS; a++) for (Int b = 0; b < NUMBERS; b++) sum_kinds[a][b] = get_sum_kind(a, b);
#define SET(slot, code) table[slot] = (void *)(code)
    SET(SELECT_ADD, select_add); SET(OPEN_ADD_NUMBERS, add_numbers); SET(OPEN_ADD_MONEY, add_money); SET(SELECT_LESS, select_less); SET(OPEN_LESS_NUMBERS, is_less_numbers); SET(OPEN_LESS_MONEY, is_less_money);
    SET(SELECT_LENGTH, select_length); SET(OPEN_LENGTH_ARRAY, length_array); SET(OPEN_LENGTH_LIST, length_list); SET(SELECT_INDEX, select_index); SET(OPEN_INDEX_ARRAY, index_array); SET(OPEN_INDEX_LIST, index_list);
    SET(SELECT_ROW, select_row); SET(SELECT_ROW_INDENT, select_row_indent); SET(READ_EXACT, read_exact); SET(READ_DEFAULT, read_default);
    SET(SLOT_ADD, slot_add); SET(SLOT_LESS, slot_less); SET(SLOT_LENGTH, slot_length); SET(SLOT_INDEX, slot_index); SET(SLOT_INDEX_NUMBER, slot_index_number);
    static Int blocks[6][8]; SET(METHODS_ADD, blocks[0]); SET(METHODS_LESS, blocks[1]); SET(METHODS_LENGTH, blocks[2]); SET(METHODS_INDEX, blocks[3]); SET(METHODS_ROW, blocks[4]); SET(METHODS_ROW_INDENT, blocks[5]);
    for (Int n = 0; n < ITEMS; n++) { SET(OPEN_ROW + n, rows[n]); SET(OPEN_ROW_INDENT + n, rows_indent[n]); describe(ITEM + 7 * n, DESCRIPTION_STRUCT, 8, 0, 1, STRUCT, 1); }
    __asm__ volatile("" : : "r"(table) : "memory");                       // the compiler knows no entry
    for (Int kind = 0; kind < NUMBERS; kind++) { describe(TYPE + 7 * kind, DESCRIPTION_STRUCT, SIZES[kind], 0, 0, kind, 0); describe(ARRAY_TYPE + 7 * kind, DESCRIPTION_ARRAY, SIZES[kind], 0, 0, ARRAY, TYPE + 7 * kind); }
    describe(MONEY, DESCRIPTION_STRUCT, 8, 0, 0, STRUCT, 1); describe(LIST, DESCRIPTION_STRUCT, 8, 1, 0, STRUCT, 1); describe(VECTOR_ANY, DESCRIPTION_ARRAY, 8, 1, 0, ARRAY, 5);
    for (Int a = 0; a < NUMBERS; a++) for (Int b = 0; b < NUMBERS; b++) { Int types[] = {TYPE + 7 * a, TYPE + 7 * b}; add_selection(SELECT_ADD, table[METHODS_ADD], types, 2, OPEN_ADD_NUMBERS); add_selection(SELECT_LESS, table[METHODS_LESS], types, 2, OPEN_LESS_NUMBERS); }
    { Int types[] = {MONEY, MONEY}; add_selection(SELECT_ADD, table[METHODS_ADD], types, 2, OPEN_ADD_MONEY); add_selection(SELECT_LESS, table[METHODS_LESS], types, 2, OPEN_LESS_MONEY); }
    for (Int kind = 0; kind <= NUMBERS; kind++) { Int types[] = {ARRAY_TYPE + 7 * kind, TYPE}; add_selection(SELECT_LENGTH, table[METHODS_LENGTH], types, 1, OPEN_LENGTH_ARRAY); add_selection(SELECT_INDEX, table[METHODS_INDEX], types, 2, OPEN_INDEX_ARRAY); }
    { Int types[] = {LIST, TYPE}; add_selection(SELECT_LENGTH, table[METHODS_LENGTH], types, 1, OPEN_LENGTH_LIST); add_selection(SELECT_INDEX, table[METHODS_INDEX], types, 2, OPEN_INDEX_LIST); }
    for (Int n = 0; n < ITEMS; n++) { Int types[] = {ITEM + 7 * n}; add_selection(SELECT_ROW, table[METHODS_ROW], types, 1, OPEN_ROW + n); add_selection(SELECT_ROW_INDENT, table[METHODS_ROW_INDENT], types, 1, OPEN_ROW_INDENT + n); }
    static Int others[7000]; for (Int i = 0; i < 7000; i++) { Int types[] = {i}; add_selection(1, others + i, types, 1, 1); }                 // the rows of the rest of a program

    Array *out = make_array(table, VECTOR_ANY, COUNT, 8), *items = make_array(table, VECTOR_ANY, COUNT, 8); char *start = machine.next;
    static const char *const NAMES[] = {"two `Int`", "two `Float64`", "`Int` or `Float64`, by chance", "ten types of numbers, by chance", "a struct of the program"};
    for (int kind = 0; kind < 5; kind++) {
        machine.next = start; state = 1; char name[80];
        for (Int i = 0; i < COUNT; i++) {
            Int chosen = kind == 0 ? INT64 : kind == 1 ? FLOAT64 : kind == 2 ? (choose(2) ? FLOAT64 : INT64) : kind == 3 ? choose(NUMBERS) : STRUCT, n = 1000 + choose(1000);
            if (chosen == STRUCT) { Int *money = make_object(table, MONEY, 8); *money = n; ITEM_AT(items, i) = money; } else ITEM_AT(items, i) = make_number(table, chosen, n);
        }
#define NAMED(text) (snprintf(name, sizeof name, "%s, %s", text, NAMES[kind]), name)
        MEASURE_TABLE(NAMED("`a + b`"), add_table(table, items, out), add_bits(table, out, 1));
        MEASURE(NAMED("`a + b`"), "slot", add_slot(table, items, out), add_bits(table, out, 1));
        MEASURE(NAMED("`a + b`"), "caller", add_caller(table, items, out), add_bits(table, out, 1));
        MEASURE_TABLE(NAMED("`a < b`"), given = less_table(table, items), sum);
        MEASURE(NAMED("`a < b`"), "slot", given = less_slot(table, items), sum);
        MEASURE(NAMED("`a < b`"), "caller", given = less_caller(table, items), sum);
    }
    static const char *const ARRAYS[] = {"`Vector{Int}`", "`Vector{Any}`", "four types of arrays, by chance", "a struct of the program"};
    for (int kind = 0; kind < 4; kind++) {
        machine.next = start; state = 1; char name[80]; static Array *arrays[64][4]; static Array **lists[64];
        static const Int KINDS[] = {INT64, FLOAT64, UINT8, NUMBERS};
        for (Int n = 0; n < 64; n++) {
            for (Int k = 0; k < 4; k++) {                                 // 64 arrays of each type, with 4 to 11 elements
                Int element = KINDS[k], count = 4 + n % 8; Array *array = arrays[n][k] = make_array(table, ARRAY_TYPE + 7 * element, count, element == NUMBERS ? 8 : SIZES[element]);
                for (Int i = 0; i < count; i++) { void *value = make_number(table, element == NUMBERS ? INT64 : element, 1000 + 10 * n + i); if (element == NUMBERS) ITEM_AT(array, i) = value; else memcpy(array->elements + i * SIZES[element], value, SIZES[element]); }
            }
            lists[n] = make_object(table, LIST, 8); *lists[n] = arrays[n][3];
        }
        for (Int i = 0; i < COUNT; i++) { Int k = kind == 0 ? 0 : kind == 1 ? 3 : kind == 2 ? choose(4) : 4, n = choose(64); ITEM_AT(items, i) = k == 4 ? (void *)lists[n] : arrays[n][k]; }
#define NAMED_2(text) (snprintf(name, sizeof name, "%s, %s", text, ARRAYS[kind]), name)
        MEASURE_TABLE(NAMED_2("`length(x)`"), given = length_table(table, items), sum);
        MEASURE(NAMED_2("`length(x)`"), "slot", given = length_slot(table, items), sum);
        MEASURE_TABLE(NAMED_2("`x[i]`"), index_table(table, items, out), add_bits(table, out, 0));
        MEASURE(NAMED_2("`x[i]`"), "slot", index_slot(table, items, out), add_bits(table, out, 0));
        MEASURE(NAMED_2("`x[i]`"), "number", index_number(table, items, out), add_bits(table, out, 0));
    }
    for (int kind = 0; kind < 3; kind++) {
        machine.next = start; state = 1; char name[80]; Int count = (Int[]){1, 2, 16}[kind];
        for (Int i = 0; i < COUNT; i++) { Int *item = make_object(table, ITEM + 7 * choose(count), 8); *item = 1 + i % 100; ITEM_AT(items, i) = item; }
#define NAMED_3(text) (snprintf(name, sizeof name, "%s, %ld types", text, (long)count), name)
        MEASURE_TABLE(NAMED_3("`row(x)`, no keyword"), given = sum_rows(table, items), sum);
        MEASURE_TABLE(NAMED_3("`row(x; indent = i)`"), given = sum_rows_indent(table, items), sum);
        if (kind == 0) {
            MEASURE("a call with an exact type", "today", given = sum_exact(table, items), sum);
            MEASURE("`invoke` with the written type `Any`", "today", given = sum_invoke(table, items), sum);
            MEASURE("`invoke` with an abstract type, which the caller tests", "today", given = sum_invoke_tested(table, items), sum);
        }
    }
    return 0;
}
