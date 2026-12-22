// What does a dictionary cost that keeps its entries in the order in which the program put them in?
//
// Run: cc -O2 -o /tmp/dictionary-in-order probe/dictionary-in-order.c && /tmp/dictionary-in-order
// `exception-and-dictionary-costs.jl` measures the same work with the `Dict` of Julia.
//
// The form: the entries in their order, the hash of each one beside them, and a table with a power of two of places. A place holds the number of an entry
// in its low bits and a part of its hash in the others, or 0. The entries have room for two thirds of the places. A delete leaves a gap in the entries, and
// moves the next places of the table back, so the table has no gaps. When the entries are full, the dictionary closes the gaps, or takes two times the room
// when less than a quarter are gaps.
//
// After an update of a live program, the hash of a key can differ. So the probe also measures two repairs for each entry: compute each hash again and compare it, and
// compute it and put each entry into the table again, which finds two keys that are equal now.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef uint64_t Word;
typedef struct { Word count; char bytes[]; } Text;
typedef struct { const Text *key; int64_t value; } Entry;                 // a gap has no key
typedef struct { Entry *entries; uint32_t *hashes, *places; uint32_t used, count, room, mask; } Table;

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }

// The hash of a text comes from its bytes only, so it is the same in each process.
static inline Word read_word(const char *bytes) { Word word; memcpy(&word, bytes, 8); return word; }
static inline Word mix(Word a, Word b) { __uint128_t product = (__uint128_t)a * b; return (Word)product ^ (Word)(product >> 64); }
static const Word P = 0xa0761d6478bd642f, Q = 0xe7037ed1a0b428db;
static uint32_t compute_hash(const Text *text) {                           // a text has zero bytes after its end until a multiple of 8
    Word count = text->count, sum = count ^ P, at = 0;
    for (; at + 16 < count; at += 16) sum = mix(read_word(text->bytes + at) ^ Q, read_word(text->bytes + at + 8) ^ sum);
    Word first = count > at ? read_word(text->bytes + at) : 0, second = count > at + 8 ? read_word(text->bytes + at + 8) : 0;
    return mix(mix(first ^ Q, second ^ sum), P ^ count) >> 32;
}
static int is_equal(const Text *a, const Text *b) { return a == b || (a->count == b->count && !memcmp(a->bytes, b->bytes, a->count)); }

static Table make_table(uint32_t size) {
    uint32_t room = (Word)size * 2 / 3;
    return (Table){malloc(room * sizeof(Entry)), malloc(room * 4), calloc(size, 4), 0, 0, room, size - 1};
}
static void free_table(Table *table) { free(table->entries); free(table->hashes); free(table->places); }
static Word get_memory(const Table *table) { return sizeof(Table) + (Word)table->room * (sizeof(Entry) + 4) + 4 * ((Word)table->mask + 1); }

static inline void put_place(Table *table, uint32_t hash, uint32_t number) {
    uint32_t at = hash & table->mask;
    while (table->places[at]) at = (at + 1) & table->mask;
    table->places[at] = (hash & ~table->mask) | number;
}
static inline int64_t find_place(const Table *table, const Text *key, uint32_t hash) {       // -1 when the key is not there
    for (uint32_t at = hash & table->mask; ; at = (at + 1) & table->mask) {
        uint32_t place = table->places[at];
        if (!place) return -1;
        if ((place ^ hash) <= table->mask && is_equal(table->entries[(place & table->mask) - 1].key, key)) return at;       // the high bits are equal
    }
}
static int64_t look_up(const Table *table, const Text *key) {
    int64_t at = find_place(table, key, compute_hash(key));
    return at < 0 ? -1 : table->entries[(table->places[at] & table->mask) - 1].value;
}
__attribute__((noinline)) static void make_room(Table *table) {
    int is_larger = (Word)table->count * 4 > (Word)table->room * 3;
    Table next = is_larger ? make_table(2 * (table->mask + 1)) : *table;
    if (!is_larger) memset(next.places, 0, 4 * ((Word)next.mask + 1));
    uint32_t used = 0;
    for (uint32_t i = 0; i < table->used; i++) {
        if (!table->entries[i].key) continue;
        next.entries[used] = table->entries[i]; next.hashes[used] = table->hashes[i];
        put_place(&next, next.hashes[used], used + 1); used++;
    }
    next.used = next.count = used;
    if (is_larger) free_table(table);
    *table = next;
}
static void put(Table *table, const Text *key, int64_t value) {
    uint32_t hash = compute_hash(key); int64_t at = find_place(table, key, hash);
    if (at >= 0) { table->entries[(table->places[at] & table->mask) - 1].value = value; return; }
    if (table->used == table->room) make_room(table);
    table->entries[table->used] = (Entry){key, value}; table->hashes[table->used] = hash;
    put_place(table, hash, ++table->used); table->count++;
}
static void delete(Table *table, const Text *key) {
    int64_t found = find_place(table, key, compute_hash(key));
    if (found < 0) return;
    uint32_t mask = table->mask, gap = found;
    table->entries[(table->places[gap] & mask) - 1].key = 0; table->count--;
    for (uint32_t at = (gap + 1) & mask; table->places[at]; at = (at + 1) & mask) {
        uint32_t home = table->hashes[(table->places[at] & mask) - 1] & mask;
        if (((at - home) & mask) >= ((at - gap) & mask)) { table->places[gap] = table->places[at]; gap = at; }
    }
    table->places[gap] = 0;
}

// ── the measures ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static Table fill(const Text **keys, int count) { Table table = make_table(8); for (int i = 0; i < count; i++) put(&table, keys[i], 1); return table; }
static Text *make_text(const char *format, int number) {
    char bytes[32]; Word count = sprintf(bytes, format, number); Text *text = calloc(1, 8 + ((count + 16) & -(Word)8)); text->count = count; memcpy(text->bytes, bytes, count); return text;
}
#define MEASURE(work) ({ double least = 1e18; for (int round = 0; round < 9; round++) { double start = get_time(); for (int r = 0; r < rounds; r++) { work; } \
    double time = (get_time() - start) / rounds / count; if (time < least) least = time; } least; })

static void check(void) {                                                  // random edits, beside a plain list
    enum { KEYS = 300 }; const Text *keys[KEYS]; int64_t values[KEYS]; int order[KEYS], count = 0; Table table = make_table(8);
    for (int i = 0; i < KEYS; i++) { keys[i] = make_text("key_%d", i); values[i] = -1; }
    for (int step = 0; step < 2000000; step++) {
        int key = rand() % (step % 100000 < 50000 ? KEYS : 20), kind = rand() % 3;
        if (kind == 0) {
            delete(&table, keys[key]);
            if (values[key] >= 0) { int i = 0; while (order[i] != key) i++; memmove(order + i, order + i + 1, sizeof(int) * (--count - i)); values[key] = -1; }
        } else if (kind == 1) { put(&table, keys[key], step); if (values[key] < 0) order[count++] = key; values[key] = step; }
        else if (look_up(&table, keys[key]) != values[key]) { printf("WRONG value\n"); exit(1); }
        if (step % 1000 == 0) {
            int i = 0;
            for (uint32_t e = 0; e < table.used; e++) if (table.entries[e].key) if (table.entries[e].key != keys[order[i++]]) { printf("WRONG order\n"); exit(1); }
            if (i != count || table.count != (uint32_t)count) { printf("WRONG count\n"); exit(1); }
        }
    }
    printf("2,000,000 random edits and questions give the values and the order of a plain list\n");
}

int main(void) {
    check();
    int counts[] = {8, 100, 10000};
    for (int c = 0; c < 3; c++) {
        int count = counts[c], rounds = 20000 / count; const Text **keys = malloc(8 * count); volatile int64_t sink = 0;
        for (int i = 0; i < count; i++) keys[i] = make_text("field_%d", i + 1);
        Table table = fill(keys, count);
        double filling = MEASURE(Table other = fill(keys, count); free_table(&other)), found = MEASURE(int64_t sum = 0; for (int i = 0; i < count; i++) sum += look_up(&table, keys[i]); sink += sum);
        double walked = MEASURE(int64_t sum = 0; for (uint32_t i = 0; i < table.used; i++) if (table.entries[i].key) sum += table.entries[i].value; sink += sum);
        double bytes = (double)get_memory(&table) / count;
        double edited = MEASURE(for (int i = 0; i < count; i++) { delete(&table, keys[i]); put(&table, keys[i], 1); });
        double checked = MEASURE(int64_t sum = 0; for (uint32_t i = 0; i < table.used; i++) if (table.entries[i].key) sum += compute_hash(table.entries[i].key) != table.hashes[i]; sink += sum);
        double ordered = MEASURE(memset(table.places, 0, 4 * ((Word)table.mask + 1)); for (uint32_t i = 0; i < table.used; i++) { \
            const Text *key = table.entries[i].key; if (!key) continue; \
            uint32_t hash = compute_hash(key); if (find_place(&table, key, hash) >= 0) { printf("WRONG: two equal keys\n"); exit(1); } table.hashes[i] = hash; put_place(&table, hash, i + 1); });
        printf("%d texts: compute each hash again %.1f ns, put the entries in order again %.1f ns\n", count, checked, ordered);
        printf("%d texts: fill %.1f ns, look up %.1f ns, walk %.1f ns, delete and put %.1f ns, %.1f bytes for each entry without the texts\n", count, filling, found, walked, edited, bytes);
    }
    double sum = 0; int steps = 0;                                         // the memory depends on how full the table is
    for (int count = 5000; count < 20000; count += 100, steps++) {
        uint32_t size = 8; while ((Word)size * 2 / 3 < (Word)count) size *= 2;
        Table table = make_table(size); sum += (double)get_memory(&table) / count; free_table(&table);
    }
    printf("5,000 to 20,000 entries: %.1f bytes for each one in the mean\n", sum / steps);
    return 0;
}
