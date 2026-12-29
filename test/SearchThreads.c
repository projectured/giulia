// A search for free memory on many threads, without a program: the process makes random values, searches, and checks each value after it.
//
//   search-threads random <seed> <count>         random graphs of values: nodes, arrays with holes, long arrays, chains and trees. The last number of the line that it prints is a
//                                                sum over the place of each value after each search, so it is the same with each number of threads
//   search-threads processors <numbers> <count>  the threads after real steps of two threads, on one processor and on all, and those that each of `count` long
//                                                searches chooses, for each of the numbers of free processors, such as `8,1,8`
//   search-threads times <shape> <count>         the time of the marks for `tree`, `chain`, `array` and `mixed` with 1, 2, 4 and 8 threads, in ms
//
// `GIULIA_CHECK_MEMORY` and `GIULIA_SEARCH_THREADS` count as in each run process. The test compiles it a second time with `-fsanitize=thread`, which finds two threads that use one place of
// the memory without an order.

#include "../runtime/Machine.c"

enum { NODE = 2, NODES = 3, SLOT_COUNT = 4 };
typedef struct Node { struct Node *left, *right; Array *more; int64_t number; } Node;

// A description, with room for the parts behind it that only other functions read.
typedef struct { _Alignas(8) TypeDescription description; int64_t rest[16]; } Described;
static Described node_type = {{.kind = DESCRIPTION_STRUCT, .size = sizeof(Node), .place_count = 3}, {0, 8, 16}};
static Described nodes_type = {{.kind = DESCRIPTION_ARRAY, .size = 8, .place_count = 1}, {0}};

static char *table[SLOT_COUNT];
static Text *names[SLOT_COUNT];
static Program tried_program = {.table = table, .slot_count = SLOT_COUNT, .names = names};
static uint64_t random_state;

static uint64_t draw(uint64_t count) {
    random_state ^= random_state << 13, random_state ^= random_state >> 7, random_state ^= random_state << 17;
    return random_state % count;
}

static _Noreturn void leave(void) { fail("the run stopped"); }

// The values that a test names. They are held words, so a search keeps them and what they reach.
enum { ROOT_COUNT = 64 };
static char *roots[ROOT_COUNT];

static Node *make_node(int64_t number) {
    Node *node = (Node *)make_object(table, NODE, sizeof *node);
    *node = (Node){.number = number};
    return node;
}

static Array *make_nodes(int64_t count) { return make_undefined_array(table, NODES, count, 8, NULL); }

// What a test knows about each node that it made. The memory of this list is outside of the run.
typedef struct { int64_t left, right, more_count; int64_t *more; } Known;
static Known *known;
static int64_t known_count;
static Node **places;       // the address of each node, which the walk over the values finds

static uint64_t place_sum;  // over the places of all values after each search

static void add_place(const void *value) { place_sum = (place_sum ^ (uint64_t)((const char *)value - memory.region)) * 1099511628211u; }

// Walks from the roots with a list of its own, and compares each value with what the test knows. Gives the number of the nodes that it reached.
static int64_t check_graph(void) {
    int64_t *work = malloc((known_count + 1) * sizeof *work), count = 0, reached = 0;
    memset(places, 0, known_count * sizeof *places);
#define VISIT(node, expected) do { \
        Node *found = (node); int64_t number = (expected); \
        if ((found == NULL) != (number < 0) || (found && found->number != number)) fail("a pointer names another value after the search"); \
        if (found && places[number] && places[number] != found) fail("a value has two addresses after the search"); \
        if (found && !places[number]) places[number] = found, work[count++] = number; \
    } while (0)
    for (int64_t index = 0; index < ROOT_COUNT; index++) if (roots[index]) VISIT((Node *)roots[index], ((Node *)roots[index])->number);
    while (count > 0) {
        int64_t number = work[--count];
        const Known *known_node = &known[number];
        reached++;
        add_place(places[number]);
        VISIT(places[number]->left, known_node->left);
        VISIT(places[number]->right, known_node->right);
        const Array *more = places[number]->more;
        if ((more == NULL) != (known_node->more_count < 0) || (more && more->count != known_node->more_count)) fail("an array has another length after the search");
        if (more) add_place(more), add_place(more->elements);
        for (int64_t index = 0; more && index < more->count; index++) VISIT(((Node **)more->elements)[index], known_node->more[index]);
    }
    free(work);
    return reached;
}

static void forget_graph(void) {
    for (int64_t index = 0; index < known_count; index++) free(known[index].more);
    known_count = 0;
    memset(roots, 0, sizeof roots);
}

// One random graph. No value moves while it grows, because no search starts.
static void try_graph(void) {
    memory.limit = INT64_MAX;
    int64_t count = 1 + draw(draw(3) ? 3000 : 60000), shape = draw(4);
    known = realloc(known, count * sizeof *known);
    places = realloc(places, count * sizeof *places);
    known_count = count;
    for (int64_t number = 0; number < count; number++) {
        places[number] = make_node(number);
        known[number] = (Known){-1, -1, -1, NULL};
        if (draw(8) == 0) make_nodes(draw(40));     // garbage between the values, so pages become nearly empty
    }
    for (int64_t number = 0; number < count; number++) {
        Node *node = places[number];
        Known *known_node = &known[number];
        int64_t left = shape == 0 ? number + 1 : shape == 1 ? 2 * number + 1 : draw(4) ? (int64_t)draw(count) : -1, right = shape == 1 ? 2 * number + 2 : shape == 0 || draw(2) ? -1 : (int64_t)draw(count);
        known_node->left = left < count ? left : -1;
        known_node->right = right < count ? right : -1;
        node->left = known_node->left < 0 ? NULL : places[known_node->left];
        node->right = known_node->right < 0 ? NULL : places[known_node->right];
        if (shape < 2 || draw(400)) continue;
        int64_t length = draw(6) ? draw(200) : draw(9000);
        node->more = make_nodes(length);
        known_node->more = malloc((length + 1) * sizeof *known_node->more);
        known_node->more_count = length;
        for (int64_t index = 0; index < length; index++) {
            int64_t named = draw(3) ? (int64_t)draw(count) : -1;
            known_node->more[index] = named;
            ((Node **)node->more->elements)[index] = named < 0 ? NULL : places[named];
        }
    }
    for (int64_t index = 0, held = 1 + draw(ROOT_COUNT - 1); index < held; index++) roots[index] = (char *)places[index == 0 ? 0 : draw(count)];
}

static void run_random(uint64_t seed, int64_t count) {
    random_state = seed * 2654435761 + 1;
    int64_t reached = 0, searches = 0;
    for (int64_t round = 0; round < count; round++) {
        try_graph();
        for (int64_t turn = draw(3); turn >= 0; turn--) {
            search_memory(table, INT64_MAX);
            check_memory(table);
            int64_t live = check_graph();
            if (live > memory.live_values) fail("the search counted fewer values than live");
            reached += live, searches++;
            roots[draw(ROOT_COUNT)] = NULL;         // the next search frees a part
        }
        forget_graph();
    }
    printf("%" PRId64 " graphs, %" PRId64 " searches, %" PRId64 " live nodes, places %016" PRIx64 "\n", count, searches, reached, place_sum);
}

// ---------------------------------------------------------------------------------------------------------------------------------------------------------- the times

static Node *make_tree(int64_t depth) {
    Node *node = make_node(depth);
    if (depth > 0) node->left = make_tree(depth - 1), node->right = make_tree(depth - 1);
    return node;
}

static void make_shape(const char *shape, int64_t count) {
    if (!strcmp(shape, "tree")) {
        roots[0] = (char *)make_tree(count);
    } else if (!strcmp(shape, "chain")) {
        for (int64_t number = 0; number < count; number++) {
            Node *node = make_node(number);
            node->left = (Node *)roots[0];
            roots[0] = (char *)node;
        }
    } else {
        // An array that names its nodes in a random order. In `mixed`, each node also names two others.
        Node **nodes = malloc(count * sizeof *nodes);
        for (int64_t number = 0; number < count; number++) nodes[number] = make_node(number);
        for (int64_t number = count - 1; number > 0; number--) {
            int64_t other = draw(number + 1);
            Node *node = nodes[number];
            nodes[number] = nodes[other], nodes[other] = node;
        }
        if (!strcmp(shape, "mixed")) {
            for (int64_t number = 0; number < count; number++) {
                nodes[number]->left = 2 * number + 1 < count ? nodes[2 * number + 1] : NULL;
                nodes[number]->right = nodes[draw(count)];
            }
            roots[0] = (char *)nodes[0];
        } else {
            Node *first = make_node(0);
            first->more = make_nodes(count);
            memcpy(first->more->elements, nodes, count * sizeof *nodes);
            roots[0] = (char *)first;
        }
        free(nodes);
    }
}

// The marks alone, as `search_pages` makes them. They change no value, so each turn does the same work.
static double time_marks(int64_t threads) {
    memory.thread_count = threads;
    memory.alone_size = threads == 1 ? INT64_MAX : ALONE_SIZE;
    together.next_threads = 0;
    close_room(get_machine(table));
    memory.covered_size = memory.page_count * PAGE_SIZE;
    find_held_values(table);
    clear_marks();
    for (int64_t page = 0; page < memory.page_count; page++) memory.pages[page].live = 0;
    int64_t start = read_steady_time();
    mark_values(table, INT64_MAX);
    return (read_steady_time() - start) / 1e6;
}

static int compare_times(const void *first, const void *second) { return (*(const double *)first > *(const double *)second) - (*(const double *)first < *(const double *)second); }

static void run_times(const char *shape, int64_t count) {
    enum { TURNS = 9 };
    static const int64_t THREADS[] = {1, 2, 4, 8};
    double times[4][TURNS];
    random_state = 1;
    make_shape(shape, count);
    for (int turn = -1; turn < TURNS; turn++)
        for (int index = 0; index < 4; index++) {
            double time = time_marks(THREADS[index]);
            if (turn >= 0) times[index][turn] = time;
        }
    printf("%-6s %9" PRId64 " values:", shape, memory.live_values);
    for (int index = 0; index < 4; index++) {
        qsort(times[index], TURNS, sizeof **times, compare_times);
        printf("  %" PRId64 " threads %8.3f", THREADS[index], times[index][TURNS / 2]);
        if (index) printf(" (%.2f)", times[0][TURNS / 2] / times[index][TURNS / 2]);
    }
    printf("\n");
}

// The processor time of all threads of a real step, and the time in which they worked.
static _Atomic int64_t real_processor_time, real_start, real_end;

// Works for 10 ms, with or without a processor.
static void work_for_some_time(SearchThread *thread) {
    (void)thread;
    int64_t start = read_steady_time(), time = start, none = 0;
    const int64_t end = start + 10000000, processor_start = read_processor_time();
    atomic_compare_exchange_strong(&real_start, &none, start);
    while (time < end) time = read_steady_time();
    atomic_fetch_add(&real_processor_time, read_processor_time() - processor_start);
    for (int64_t last = real_end; last < time && !atomic_compare_exchange_weak(&real_end, &last, time);) {}
}

// Runs a real step of two threads, and returns the threads that it must propose: 3 when they had at least one and a half processors, and 1 when they shared one. The
// step itself measures a time between `shortest` and `longest`, so near the limit between the two answers it returns 0, and a busy computer gives no wrong answer.
static int64_t run_real_step(void) {
    real_processor_time = real_start = real_end = 0;
    const int64_t start = read_steady_time();
    run_together(table, 2, work_for_some_time);
    const int64_t longest = (read_steady_time() - start) / 1000, shortest = (real_end - real_start) / 1000;
    return 2 * real_processor_time >= 3 * longest ? 3 : 10 * real_processor_time <= 13 * shortest ? 1 : 0;
}

// Runs real steps until one of them must propose `wanted` threads. Each clear step on the way must give the right proposal.
static void show_real_steps(const char *title, int64_t wanted) {
    enum { MOST_STEPS = 200 };
    int64_t right = 0;
    for (int turn = 0; turn < MOST_STEPS && right != wanted; turn++) {
        right = run_real_step();
        if (right != 0 && together.next_threads != right) fail("a real step proposes a wrong number of threads");
    }
    if (right == wanted) printf("%s: %" PRId64 "\n", title, together.next_threads);
    else printf("%s: no such step\n", title);
}

// First real steps of two threads, on one processor and on all. Then steps of 10 ms whose threads share the free processors.
static void show_thread_counts(const char *numbers, int64_t count) {
    uint64_t all[128] = {0}, one[128] = {0};
    const long size = syscall(SYS_sched_getaffinity, 0, sizeof all, all);
    if (size <= 0) fail("the system does not tell the processors of the process");
    long word = 0;
    while (all[word] == 0) word++;
    one[word] = all[word] & -all[word];
    if (syscall(SYS_sched_setaffinity, 0, size, one) != 0) fail("the process can not choose its processor");
    show_real_steps("after a step on 2 threads that share a processor", 1);
    syscall(SYS_sched_setaffinity, 0, size, all);
    show_real_steps("after a step on 2 threads with a processor for each", 3);
    together.next_threads = 0;
    const int64_t time = 10000;
    for (const char *number = numbers; *number; number += strspn(number, "0123456789"), number += *number == ',') {
        const int64_t free = read_count(number);
        printf("%" PRId64 " free:", free);
        for (int64_t turn = 0; turn < count; turn++) {
            const int64_t threads = find_thread_count();
            printf(" %" PRId64, threads);
            if (threads > 1) propose_threads(threads, (threads < free ? threads : free) * time, time);
        }
        printf("\n");
    }
}

__attribute__((noinline)) static void run_command(char **arguments) {
    if (!strcmp(arguments[1], "random")) run_random(strtoull(arguments[2], NULL, 10), atoll(arguments[3]));
    else if (!strcmp(arguments[1], "times")) run_times(arguments[2], atoll(arguments[3]));
    else if (!strcmp(arguments[1], "processors")) show_thread_counts(arguments[2], atoll(arguments[3]));
    else fail("say `random`, `times` or `processors`");
}

int main(int count, char **arguments) {
    if (count != 4) fail("say `random <seed> <count>`, `times <shape> <count>` or `processors <numbers> <count>`");
    prepare_pages((size_t)2 << 30, leave);
    // A run of this process never starts a search by itself.
    memory.limit = INT64_MAX;
    table[NODE] = (char *)&node_type;
    table[NODES] = (char *)&nodes_type;
    CallStack stack = {.end = (const char *)__builtin_frame_address(0)};
    start_run(&tried_program, &stack);
    memory.limit = INT64_MAX;
    hold_words((const char *)roots, sizeof roots);
    run_command(arguments);
    return 0;
}
