// Measures what the calls of Giulia cost in code like that of a compiler: many small functions that read
// characters, look up names, build a tree and find types. Each build has the same source and checks each
// index. CALLS selects how a function calls another one:
//   0  direct calls, and the optimizer copies small functions into their callers
//   1  each call goes through the program table, and each function marks its slot (the prototype)
//   2  as 1, but a small function is copied into its caller, with its mark
//   3  as 1 without the marks, which shows the price of the marks alone
// probe/call-speed.jl builds and runs all of them, with the same program in Julia.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
typedef int64_t Int;
typedef struct { const uint8_t *text; Int size, at; Int *names, name_count, name_room; Int *kinds, *firsts, *seconds; Int node_count, node_room; Int *types; } Reader;
enum { IS_LETTER = 1, IS_DIGIT, PEEK, STEP, SKIP, HASH, SAME, FIND, NODE, NAME, NUMBER, PRIMARY, OPERATOR, EXPRESSION, STATEMENT, GET, RANK, CHECK, SLOTS };
#if CALLS == 0
#define SMALL static
#define LARGE static
#define CALL(f, slot) f
#else
#define LARGE static __attribute__((noinline))
#define THROUGH(f, slot) ((__typeof__(&f))table[slot])
#define CALL(f, slot) THROUGH(f, slot)
#if CALLS == 2
#define SMALL static __attribute__((always_inline)) inline
#else
#define SMALL static __attribute__((noinline))
#endif
#endif
#if CALLS == 2
#define CALL_SMALL(f, slot) f
#else
#define CALL_SMALL(f, slot) CALL(f, slot)
#endif
#if CALLS == 1 || CALLS == 2
#define MARK(slot) ((char *)table)[-slot] = 1
#else
#define MARK(slot)
#endif
#define T void **table
static _Noreturn void fail(void) { puts("index"); exit(1); }
#define CHECK_INDEX(i, n) if ((uint64_t)(i) >= (uint64_t)(n)) fail()

SMALL Int is_letter(T, Int c) { MARK(IS_LETTER); return (c >= 'a' && c <= 'z') || c == '_'; }
SMALL Int is_digit(T, Int c) { MARK(IS_DIGIT); return c >= '0' && c <= '9'; }
SMALL Int peek(T, Reader *r) { MARK(PEEK); if (r->at >= r->size) return 0; CHECK_INDEX(r->at, r->size); return r->text[r->at]; }
SMALL void step(T, Reader *r) { MARK(STEP); r->at = r->at + 1; }
LARGE void skip(T, Reader *r) { MARK(SKIP); while (CALL_SMALL(peek, PEEK)(table, r) == ' ') CALL_SMALL(step, STEP)(table, r); }
SMALL Int hash_step(T, Int h, Int c) { MARK(HASH); return (h ^ c) * 1099511628211; }
LARGE Int is_same(T, Reader *r, Int a, Int b, Int n) {
    MARK(SAME); for (Int i = 0; i < n; i++) { CHECK_INDEX(a + i, r->size); CHECK_INDEX(b + i, r->size); if (r->text[a + i] != r->text[b + i]) return 0; } return 1;
}
LARGE Int find_name(T, Reader *r, Int start, Int n, Int h) {  // a name is its first place in the text and its length
    MARK(FIND); Int i = h & (r->name_room - 1);
    for (;;) {
        CHECK_INDEX(2 * i + 1, 2 * r->name_room);
        if (r->names[2 * i + 1] == 0) { r->names[2 * i] = start; r->names[2 * i + 1] = n; r->name_count += 1; return i; }
        if (r->names[2 * i + 1] == n && CALL(is_same, SAME)(table, r, r->names[2 * i], start, n)) return i;
        i = (i + 1) & (r->name_room - 1);
    }
}
SMALL Int add_node(T, Reader *r, Int kind, Int first, Int second) {
    MARK(NODE); Int n = r->node_count; CHECK_INDEX(n, r->node_room); r->kinds[n] = kind; r->firsts[n] = first; r->seconds[n] = second; r->node_count = n + 1; return n;
}
LARGE Int read_name(T, Reader *r) {
    MARK(NAME); Int start = r->at, h = 1469598103934665603;
    while (CALL_SMALL(is_letter, IS_LETTER)(table, CALL_SMALL(peek, PEEK)(table, r)) || CALL_SMALL(is_digit, IS_DIGIT)(table, CALL_SMALL(peek, PEEK)(table, r))) {
        h = CALL_SMALL(hash_step, HASH)(table, h, CALL_SMALL(peek, PEEK)(table, r)); CALL_SMALL(step, STEP)(table, r);
    }
    return CALL_SMALL(add_node, NODE)(table, r, 1, CALL(find_name, FIND)(table, r, start, r->at - start, h), 0);
}
LARGE Int read_number(T, Reader *r) {
    MARK(NUMBER); Int v = 0;
    while (CALL_SMALL(is_digit, IS_DIGIT)(table, CALL_SMALL(peek, PEEK)(table, r))) { v = v * 10 + CALL_SMALL(peek, PEEK)(table, r) - '0'; CALL_SMALL(step, STEP)(table, r); }
    return CALL_SMALL(add_node, NODE)(table, r, 2, v, 0);
}
static Int read_expression(T, Reader *r, Int level);
LARGE Int read_primary(T, Reader *r) {
    MARK(PRIMARY); CALL(skip, SKIP)(table, r); Int c = CALL_SMALL(peek, PEEK)(table, r);
    if (CALL_SMALL(is_letter, IS_LETTER)(table, c)) return CALL(read_name, NAME)(table, r);
    if (CALL_SMALL(is_digit, IS_DIGIT)(table, c)) return CALL(read_number, NUMBER)(table, r);
    if (c == '(') { CALL_SMALL(step, STEP)(table, r); Int e = CALL(read_expression, EXPRESSION)(table, r, 0); CALL(skip, SKIP)(table, r); CALL_SMALL(step, STEP)(table, r); return e; }
    fail();
}
SMALL Int get_level(T, Int c) { MARK(OPERATOR); return c == '<' ? 1 : c == '+' || c == '-' ? 2 : c == '*' ? 3 : 0; }
LARGE Int read_expression(T, Reader *r, Int level) {
    MARK(EXPRESSION); Int left = CALL(read_primary, PRIMARY)(table, r);
    for (;;) {
        CALL(skip, SKIP)(table, r); Int c = CALL_SMALL(peek, PEEK)(table, r), l = CALL_SMALL(get_level, OPERATOR)(table, c);
        if (l <= level) return left;
        CALL_SMALL(step, STEP)(table, r); left = CALL_SMALL(add_node, NODE)(table, r, 2 + l, left, CALL(read_expression, EXPRESSION)(table, r, l));
    }
}
LARGE Int read_statement(T, Reader *r) {
    MARK(STATEMENT); CALL(skip, SKIP)(table, r); Int name = CALL(read_name, NAME)(table, r); CALL(skip, SKIP)(table, r); CALL_SMALL(step, STEP)(table, r);
    Int value = CALL(read_expression, EXPRESSION)(table, r, 0); CALL_SMALL(step, STEP)(table, r); return CALL_SMALL(add_node, NODE)(table, r, 9, name, value);
}
SMALL Int get_item(T, const Int *items, Int count, Int i) { MARK(GET); CHECK_INDEX(i, count); return items[i]; }
SMALL Int is_number(T, Int type) { MARK(RANK); return type == 1; }
LARGE Int check(T, Reader *r, Int n) {  // 1 is Int, 2 is Bool, 3 is an error
    MARK(CHECK); Int kind = CALL_SMALL(get_item, GET)(table, r->kinds, r->node_count, n), a = CALL_SMALL(get_item, GET)(table, r->firsts, r->node_count, n), b = CALL_SMALL(get_item, GET)(table, r->seconds, r->node_count, n);
    if (kind == 1) { Int t = CALL_SMALL(get_item, GET)(table, r->types, r->name_room, a); return t == 0 ? 1 : t; }
    if (kind == 2) return 1;
    if (kind == 9) { Int t = CALL(check, CHECK)(table, r, b); r->types[CALL_SMALL(get_item, GET)(table, r->firsts, r->node_count, a)] = t == 2 ? 1 : t; return t; }
    Int x = CALL(check, CHECK)(table, r, a), y = CALL(check, CHECK)(table, r, b);
    if (!CALL_SMALL(is_number, RANK)(table, x) || !CALL_SMALL(is_number, RANK)(table, y)) return 3;
    return kind == 3 ? 2 : 1;
}
int main(int n, char **a) {
    static void *memory[64]; void **table = memory + 8;
    void *code[SLOTS] = {0, is_letter, is_digit, peek, step, skip, hash_step, is_same, find_name, add_node, read_name, read_number, read_primary, get_level, read_expression, read_statement, get_item, is_number, check};
    memcpy(table, code, sizeof code); __asm__ volatile("" : : "r"(table) : "memory");
    FILE *f = fopen(a[1], "rb"); fseek(f, 0, SEEK_END); Int size = ftell(f); rewind(f); uint8_t *text = malloc(size); if (fread(text, 1, size, f) != (size_t)size) return 1;
    double best = 1e9; Int result = 0;
    for (int round = 0; round < atoi(a[2]); round++) {
        Reader r = {text, size, 0, calloc(1 << 17, 8), 0, 1 << 16, malloc(8 * size), malloc(8 * size), malloc(8 * size), 0, size, calloc(1 << 16, 8)};
        struct timespec s, e; clock_gettime(CLOCK_MONOTONIC, &s); result = 0;
        while (r.at < r.size) { Int node = CALL(read_statement, STATEMENT)(table, &r); result = result * 31 + CALL(check, CHECK)(table, &r, node) + r.node_count; }
        clock_gettime(CLOCK_MONOTONIC, &e); double t = (e.tv_sec - s.tv_sec) * 1e3 + (e.tv_nsec - s.tv_nsec) * 1e-6; if (t < best) best = t;
        result ^= r.name_count; free(r.names); free(r.kinds); free(r.firsts); free(r.seconds); free(r.types);
    }
    printf("%.3f %ld\n", best, (long)result);
}
