// A search for free memory without a program: the process makes values, leaves their addresses on the stack, and searches.
//
//   MemorySearch <way>       the count of the values that live after a search without a root. The way is `search`, or `request` for the call of `GC.gc()`
//
// `MemorySearchTest.jl` compiles it with the files of `runtime/`. It contains `Machine.c`, so it can start a search and read what it found.

#include "../runtime/Machine.c"

enum { NODE = 2, SLOT_COUNT = 3, ADDRESS_COUNT = 4096 };
typedef struct Node { struct Node *next; int64_t number; } Node;

// A description, with room for the parts behind it that only other functions read.
static struct { _Alignas(8) TypeDescription description; int64_t rest[16]; } node_type = {{.kind = DESCRIPTION_STRUCT, .size = sizeof(Node), .place_count = 1}, {0}};
static char *table[SLOT_COUNT];
static Text *names[SLOT_COUNT];
static Program program = {.table = table, .slot_count = SLOT_COUNT, .names = names};

static _Noreturn void leave(void) { fail("the run stopped"); }

// Writes the address of a dead value into each word of the 32 KB of the stack below the caller, as a deep call leaves them when it returns.
static __attribute__((noinline)) void leave_addresses(void) {
    char *volatile addresses[ADDRESS_COUNT];
    for (int64_t index = 0; index < ADDRESS_COUNT; index++) addresses[index] = make_object(table, NODE, sizeof(Node));
}

int main(int count, char **arguments) {
    if (count != 2) fail("say `search` or `request`");
    prepare_pages((size_t)1 << 30, leave);
    table[NODE] = (char *)&node_type;
    CallStack stack = {.end = (const char *)__builtin_frame_address(0)};
    start_run(&program, &stack);
    memory.values_between_searches = 0;
    memory.limit = INT64_MAX;
    leave_addresses();
    if (!strcmp(arguments[1], "request")) search_on_request(table);
    else search_memory(table, INT64_MAX);
    printf("%" PRId64 "\n", memory.live_values);
    return 0;
}
