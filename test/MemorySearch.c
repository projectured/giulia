// A search for free memory without a program: the process makes values, leaves their addresses on the stack, and searches.
//
//   MemorySearch <way>       the count of the values that live after a search without a root. The way is `search`, or `request` for the call of `GC.gc()`
//
//   MemorySearch copies      whether a search finds shared pages before the process makes a copy of itself, while the copy lives, in the copy, and after its end. Each time, it
//                            compares the pages that it read with a read of all pages. With `direct` in place of `copies`, the system makes the copy without the C library
//
//   MemorySearch spare       whether `get_spare_memory` counts the garbage and the free pages, and not the values that live, also in a copy of the process
//
// `MemorySearchTest.jl` compiles it with the files of `runtime/`. It contains `Machine.c`, so it can start a search and read what it found.

#include "../runtime/Machine.c"
#include <sys/wait.h>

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

static Node *first_node;

static bool has_shared_pages(void) {
    find_shared_pages();
    bool has_shared = false, *is_shared = calloc(memory.page_count, 1);
    for (int64_t page = 0; page < memory.page_count; page++) has_shared |= is_shared[page] = memory.pages[page].is_shared;
    memory.has_new_copy = true;
    find_shared_pages();
    for (int64_t page = 0; page < memory.page_count; page++) {
        if (is_shared[page] != memory.pages[page].is_shared) fail("a search did not read each page that a copy shares");
        memory.pages[page].is_fixed = false;
    }
    free(is_shared);
    return has_shared;
}

static void show_copies(bool is_direct) {
    enum { NODE_COUNT = 100000 };
    for (int64_t index = 0; index < NODE_COUNT; index++) {
        Node *node = (Node *)make_object(table, NODE, sizeof(Node));
        *node = (Node){first_node, index};
        first_node = node;
    }
    int ends[2];
    char byte = 0;
    has_shared_pages();                 // the first search of a run reads all pages
    printf("before %d\n", has_shared_pages());
    fflush(stdout);
    if (pipe(ends) < 0) fail("cannot make a pipe");
    if (is_direct) note_copy();
    pid_t copy = is_direct ? syscall(SYS_clone, SIGCHLD, NULL, NULL, NULL, NULL) : fork();
    if (copy == 0) {
        if (read(ends[0], &byte, 1) != 1) fail("cannot read a pipe");
        printf("in the copy %d\n", has_shared_pages());
        fflush(stdout);
        _exit(0);
    }
    printf("beside the copy %d\n", has_shared_pages());
    fflush(stdout);
    if (write(ends[1], &byte, 1) != 1 || waitpid(copy, NULL, 0) != copy) fail("the copy failed");
    printf("after the copy %d\n", has_shared_pages());
}

static Node *make_nodes(void) {
    enum { NODE_COUNT = 100000 };
    Node *last = NULL;
    for (int64_t index = 0; index < NODE_COUNT; index++) {
        Node *node = (Node *)make_object(table, NODE, sizeof(Node));
        *node = (Node){last, index};
        last = node;
    }
    return last;
}

// The nodes need at least 24 bytes each, so 100,000 of them are more than 2 MB.
static void show_spare(const char *moment) {
    enum { MUCH = 2000000 };
    printf("%s: written %s, spare %s\n", moment, get_written_memory() > MUCH ? "much" : "little", get_spare_memory() > MUCH ? "much" : get_spare_memory() > 0 ? "little" : "none");
    fflush(stdout);
}

static void show_spare_memory(void) {
    first_node = make_nodes();
    hold_words((const char *)&first_node, sizeof first_node);
    show_spare("before a search");
    search_memory(table, INT64_MAX);
    give_back_free_memory();
    show_spare("only living values");
    const pid_t copy = fork();
    if (copy == 0) {
        show_spare("in a copy");
        _exit(0);
    }
    if (waitpid(copy, NULL, 0) != copy) fail("the copy failed");
    make_nodes();
    show_spare("with garbage");
    search_memory(table, INT64_MAX);
    show_spare("with free pages");
    give_back_free_memory();
    show_spare("after the pages went back");
}

int main(int count, char **arguments) {
    if (count != 2) fail("say `search`, `request`, `copies`, `direct` or `spare`");
    prepare_pages((size_t)1 << 30, leave);
    table[NODE] = (char *)&node_type;
    CallStack stack = {.end = (const char *)__builtin_frame_address(0)};
    start_run(&program, &stack);
    memory.values_between_searches = 0;
    memory.limit = INT64_MAX;
    const bool is_direct = !strcmp(arguments[1], "direct");
    if (is_direct || !strcmp(arguments[1], "copies")) {
        show_copies(is_direct);
        return 0;
    }
    if (!strcmp(arguments[1], "spare")) {
        show_spare_memory();
        return 0;
    }
    leave_addresses();
    if (!strcmp(arguments[1], "request")) search_on_request(table);
    else search_memory(table, INT64_MAX);
    printf("%" PRId64 "\n", memory.live_values);
    return 0;
}
