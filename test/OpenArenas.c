// Random blocks with arenas, without a program: the process makes values, writes them into older ones, searches, ends blocks and throws exceptions. After each step it compares all values that a
// block can reach with what it knows about them.
//
//   open-arenas hold <seed> <count>      `count` random programs. With an odd seed, no write needs a copy or a join, so the searches of the arenas have the most work
//   open-arenas times <blocks>           the time of an empty block, of a block with one value and of the check of a write, in ns, and the time of the end of a block with 1 GB and of
//                                        one with one value after the run wrote 1 GB, in µs
//
// `GIULIA_CHECK_MEMORY`, `GIULIA_SEARCH_THREADS`, `GIULIA_JOIN_EACH` and `GIULIA_ARENAS` count as in each run process.
//
// A value that can change has the number of a `Known`, which has what the value refers to now. A value that can not change has a number too, and each of its copies has the same one.

#include "../runtime/Machine.c"
#include <setjmp.h>

enum { NODE = 2, NODES, TEXT, PAIR, WEAK, NOTHING, SLOT_COUNT };
typedef struct Node { char *left, *right; Array *more; int64_t number; } Node;      // it can change
typedef struct { char *first, *second; int64_t number; } Pair;                       // it can not change

// A description, with its supertypes, its identity and its part for Julia behind the places. `find_identity` and `find_julia_part` read them.
typedef struct { _Alignas(8) TypeDescription description; int64_t rest[24]; } Described;
static Described node_type = {{.kind = DESCRIPTION_STRUCT, .size = sizeof(Node), .place_count = 3}, {0, 8, 16, 0, IDENTITY_ADDRESS}};
static Described nodes_type = {{.kind = DESCRIPTION_ARRAY, .size = 8, .place_count = 1}, {0, 0, IDENTITY_ADDRESS}};
static Described text_type = {{.kind = DESCRIPTION_TEXT}, {0, IDENTITY_ADDRESS}};
static Described pair_type = {{.kind = DESCRIPTION_STRUCT, .size = sizeof(Pair), .place_count = 2}, {0, 8, 0, IDENTITY_CONTENTS, 1, 16, 8}};
static Described weak_type = {{.kind = DESCRIPTION_WEAK, .size = 8, .place_count = 1}, {0, 0, IDENTITY_ADDRESS}};

static char *table[SLOT_COUNT];
static Text *names[SLOT_COUNT];
static Program tried_program = {.table = table, .slot_count = SLOT_COUNT, .names = names};
static uint64_t random_state;

static uint64_t draw(uint64_t count) {
    random_state ^= random_state << 13, random_state ^= random_state >> 7, random_state ^= random_state << 17;
    return random_state % count;
}

static _Noreturn void leave(void) { fail("the run stopped"); }

// ------------------------------------------------------------------------------------------------------------------ what the test knows

enum { NONE = -1 };
typedef struct {
    int32_t type;
    int64_t parts[2];                   // of a node, of a pair and of a weak reference: the numbers of the values, or NONE
    int64_t *more, more_count, more_room;       // of a node: the elements of its array. The count is NONE without an array
    int64_t size;                       // of a text
    uint32_t object_number;             // of a node: its number of `objectid`, or 0
    char *c_address;                    // the address that C has, or NULL
    const char *place;                  // where the last walk found it
    int64_t walk;
} Known;
static Known *known;
static int64_t known_count, known_room, walk_number;

static int64_t add_known(Known value) {
    if (known_count == known_room) known = realloc(known, (known_room = 2 * known_room + 1024) * sizeof *known);
    known[known_count] = value;
    return known_count++;
}

// A frame of a block. The addresses lie on the stack of the process, where a search reads them, and the numbers lie outside of the memory of the run.
enum { WORD_COUNT = 6 };
typedef struct Frame {
    struct Frame *before;
    char *volatile words[WORD_COUNT];
    int64_t numbers[WORD_COUNT];
    int64_t kind;
} Frame;
enum { FRAME_CALL, FRAME_ARENA, FRAME_BESIDE };
static Frame *frames;
static bool only_right_writes;
static uint64_t search_share;           // of 4: how many of the steps that can search do so in this program
static bool has_large_values;            // many texts and arrays of this program have pages of their own
static int64_t steps, arenas, results, throws;
static int64_t fixed_number = NONE;     // the value whose address is fixed

static int64_t read_number_of(const char *value) {
    const int32_t type = get_type(value);
    if (type == NODE) return ((const Node *)value)->number;
    if (type == PAIR) return ((const Pair *)value)->number;
    if (type == TEXT) return *(const int64_t *)((const Text *)value)->bytes;
    if (type == WEAK) return NONE;
    fail("a reference leads to no value");
}

typedef struct { const char *value; int64_t number; } Visit;
static Visit *visits;
static int64_t visit_count, visit_room;

static void visit(const char *value, int64_t number) {
    if (!value != (number < 0)) fail("a reference is empty in one of the two only");
    if (!value) return;
    if (get_type(value) != known[number].type) fail("a reference leads to a value of another type");
    if (known[number].type != WEAK && read_number_of(value) != number) fail("a reference leads to another value");
    if (visit_count == visit_room) visits = realloc(visits, (visit_room = 2 * visit_room + 1024) * sizeof *visits);
    visits[visit_count++] = (Visit){value, number};
}

// Walks through all values that a frame can reach.
static void check_values(void) {
    walk_number++;
    visit_count = 0;
    for (const Frame *frame = frames; frame; frame = frame->before)
        for (int index = 0; index < WORD_COUNT; index++) visit(frame->words[index], frame->numbers[index]);
    while (visit_count > 0) {
        const Visit next = visits[--visit_count];
        Known *value = &known[next.number];
        const bool can_change = value->type == NODE;
        if (value->walk == walk_number) {
            if (can_change && value->place != next.value) fail("a value that can change exists two times");
            if (value->place == next.value) continue;
        }
        value->walk = walk_number;
        value->place = next.value;
        if (value->c_address && value->c_address != next.value) fail("C has the address of the old place of a value");
        if (value->type == TEXT) {
            const Text *text = (const Text *)next.value;
            if (text->count != value->size || text->bytes[text->count - 1] != (char)next.number) fail("a text has other bytes");
        } else if (value->type == PAIR) {
            visit(((const Pair *)next.value)->first, value->parts[0]);
            visit(((const Pair *)next.value)->second, value->parts[1]);
        } else if (value->type == NODE) {
            const Node *node = (const Node *)next.value;
            if (value->object_number && (*get_flags((char *)next.value) & ~C_ADDRESS_BIT) != value->object_number) fail("the number of `objectid` changed");
            visit(node->left, value->parts[0]);
            visit(node->right, value->parts[1]);
            if (!node->more != (value->more_count < 0) || (node->more && node->more->count != value->more_count)) fail("an array has another length");
            for (int64_t index = 0; node->more && index < node->more->count; index++) visit(((char *const *)node->more->elements)[index], value->more[index]);
        }
    }
    // A weak reference leads to its value while another reference does, and else to its value or to `nothing`.
    for (int64_t number = 0; number < known_count; number++) {
        const Known *weak = &known[number];
        if (weak->type != WEAK || weak->walk != walk_number) continue;
        const char *value = *(char *const *)weak->place;
        const Known *target = &known[weak->parts[0]];
        if (value == empty_value.data) {
            // Julia copies a struct that can not change where it wants, so another copy of it says nothing about the one of the weak reference.
            if (target->walk == walk_number && target->type != PAIR) fail("a weak reference is empty, but its value is in use");
        } else if (get_type(value) != target->type || read_number_of(value) != weak->parts[0]) {
            fail("a weak reference leads to another value");
        } else if (target->type == NODE && target->walk == walk_number && target->place != value) {
            fail("a weak reference leads to the old place of its value");
        }
    }
}

// ---------------------------------------------------------------------------------------------------------------------- the operations

// Takes a random value that a frame has, or one that such a value refers to. The address goes into `*place`, which lies in the frame of the caller.
static int64_t pick_value(char *volatile *place) {
    const Frame *frame = frames;
    for (int64_t depth = draw(4); depth > 0 && frame->before; depth--) frame = frame->before;
    const int index = draw(WORD_COUNT);
    char *value = frame->words[index];
    int64_t number = frame->numbers[index];
    for (int64_t step = draw(4); step > 0 && value; step--) {
        char *part = NULL;
        int64_t part_number = NONE;
        if (known[number].type == PAIR) {
            const int side = draw(2);
            part = side ? ((Pair *)value)->second : ((Pair *)value)->first, part_number = known[number].parts[side];
        } else if (known[number].type == NODE) {
            const Node *node = (const Node *)value;
            const int side = draw(3);
            if (side < 2) part = side ? node->right : node->left, part_number = known[number].parts[side];
            else if (node->more && node->more->count) {
                const int64_t element = draw(node->more->count);
                part = ((char **)node->more->elements)[element], part_number = known[number].more[element];
            }
        }
        if (!part) break;
        value = part, number = part_number;
    }
    *place = value;
    return value ? number : NONE;
}

static int64_t pick_of_type(char *volatile *place, int32_t type) {
    for (int turn = 0; turn < 8; turn++) {
        const int64_t number = pick_value(place);
        if (number >= 0 && known[number].type == type) return number;
    }
    *place = NULL;
    return NONE;
}

static bool can_refer(const char *owner, const char *value) { return get_depth(find_memory(value)) <= get_depth(find_memory(owner)); }

// The value that an older value gets. The first values of a new value have no check, also in a block of `make_beside`.
static char *check_write(const char *owner, char *value) { return value ? keep_reference(table, owner, value) : NULL; }

static int64_t make_value(char *volatile *place) {
    char *volatile parts[2] = {NULL, NULL};
    int64_t numbers[2] = {NONE, NONE};
    const int kind = draw(10);
    if (kind < 3) {
        static const int64_t SIZES[] = {8, 24, 100, 1000, 20000, 200000};
        const int64_t size = SIZES[draw(draw(has_large_values ? 2 : 8) ? 4 : 6)], number = add_known((Known){.type = TEXT, .size = size, .more_count = NONE});
        Text *text = (Text *)make_object(table, TEXT, sizeof(Text) + size + 1);
        text->count = size;
        memcpy(text->bytes, &number, 8);
        if (size > 8) text->bytes[size - 1] = (char)number;
        else known[number].size = 9, text->count = 9, text->bytes[8] = (char)number;
        *place = (char *)text;
        return number;
    }
    for (int index = 0; index < 2; index++)
        if (draw(3)) numbers[index] = pick_value(&parts[index]);
    if (kind == 3) {
        if (numbers[0] < 0 || known[numbers[0]].type == WEAK) return *place = NULL, NONE;
        char **weak = (char **)make_object(table, WEAK, 8);
        *place = (char *)weak;
        *weak = parts[0];
        return add_known((Known){.type = WEAK, .parts = {numbers[0], NONE}, .more_count = NONE});
    }
    if (kind < 6) {
        const int64_t number = add_known((Known){.type = PAIR, .parts = {numbers[0], numbers[1]}, .more_count = NONE});
        Pair *pair = (Pair *)make_object(table, PAIR, sizeof *pair);
        *place = (char *)pair;
        pair->number = number;
        pair->first = parts[0];
        pair->second = parts[1];
        return number;
    }
    // Some nodes get a copy of the array of the left value. No check looks at the elements of the copy.
    const Known *left = numbers[0] < 0 ? NULL : &known[numbers[0]];
    const bool has_copy = kind == 9 && left && left->type == NODE && left->more_count >= 0;
    char *volatile more = has_copy ? (char *)copy_array(table, ((Node *)parts[0])->more, 8) : NULL;
    const int64_t number = add_known((Known){.type = NODE, .parts = {numbers[0], numbers[1]}, .more_count = NONE});
    Node *node = (Node *)make_object(table, NODE, sizeof *node);
    *place = (char *)node;
    *node = (Node){parts[0], parts[1], (Array *)more, number};
    if (has_copy) {
        Known *list = &known[number], *copied = &known[numbers[0]];
        list->more_count = list->more_room = copied->more_count;
        if (list->more_count > 0) memcpy(list->more = malloc(list->more_count * sizeof *list->more), copied->more, list->more_count * sizeof *list->more);
    }
    return number;
}

// `push!` into the array of a node, whose first call makes the array. The value goes into it `count` times.
static void push_into_node(char *volatile owner, char *volatile value, int64_t new_number, int64_t count) {
    Node *node = (Node *)owner;
    Known *list = &known[node->number];
    if (!node->more) {
        const uint16_t before = enter_memory_of(&machine, owner);
        Array *array = make_undefined_array(table, NODES, 0, 8, NULL);
        leave_memory(&machine, before);
        node->more = array;
        list->more_count = 0;
    }
    for (; count > 0; count--) {
        char *volatile kept = check_write((char *)node->more, value);
        if (node->more->count == node->more->room) grow_array(table, node->more, 8);
        ((char **)node->more->elements)[node->more->count++] = kept;
        if (list->more_count == list->more_room) list->more = realloc(list->more, (list->more_room = 2 * list->more_room + 8) * sizeof *list->more);
        list->more[list->more_count++] = new_number;
    }
}

static void write_into_node(void) {
    char *volatile owner, *volatile value = NULL;
    const int64_t number = pick_of_type(&owner, NODE);
    if (number < 0) return;
    const int64_t new_number = draw(6) ? pick_value(&value) : NONE;
    if (only_right_writes && value && !can_refer(owner, value)) return;
    Node *node = (Node *)owner;
    const int side = draw(3);
    if (side < 2) {
        char *kept = check_write(owner, value);
        if (side) node->right = kept;
        else node->left = kept;
        known[number].parts[side] = new_number;
        return;
    }
    // A long array has pages of its own.
    push_into_node(owner, value, new_number, draw(has_large_values ? 20 : 500) || known[number].more_count > 1000 ? 1 : 2500);
}

static void drop_elements(void) {
    char *volatile owner;
    const int64_t number = pick_of_type(&owner, NODE);
    if (number < 0 || known[number].more_count < 1) return;
    Array *more = ((Node *)owner)->more;
    ((char **)more->elements)[--more->count] = NULL;
    known[number].more_count--;
}

static void ask_object_number(void) {
    char *volatile value;
    const int64_t number = pick_of_type(&value, NODE);
    if (number < 0) return;
    const uint32_t object_number = (uint32_t)compute_object_number(table, value);
    if (known[number].object_number && known[number].object_number != object_number) fail("`objectid` gives another number");
    known[number].object_number = object_number;
}

static void free_fixed_value(void) {
    free_address(table, known[fixed_number].c_address);
    known[fixed_number].c_address = NULL;
    fixed_number = NONE;
}

// Gives C the address of a value, or fixes one value for some time.
static void give_address(void) {
    char *volatile value;
    if (draw(3) == 0) {
        const int64_t number = draw(2) ? pick_of_type(&value, NODE) : pick_of_type(&value, TEXT);
        // The run can have more than one copy of a text before, and C then has the address of one of them.
        if (number < 0 || known[number].c_address || (known[number].type == TEXT && *get_flags(value) & COPIED_BIT)) return;
        set_c_address_bit(value);
        known[number].c_address = value;
        return;
    }
    if (fixed_number >= 0) return free_fixed_value();
    const int64_t number = pick_of_type(&value, NODE);
    if (number < 0 || known[number].c_address) return;
    fix_address(table, value);
    known[number].c_address = value;
    fixed_number = number;
}

static __attribute__((noinline)) void run_frame(int64_t kind, int64_t length, char *volatile *result, int64_t *result_number, const char *owner);

// The handler of a `try`, with the place where the process goes on.
typedef struct { Handler handler; jmp_buf place; } Catch;
static int64_t thrown_number;

// Throws the exception of the machine, as `jump_to_handler` does it.
static _Noreturn void throw_value(void) {
    Catch *catch = (Catch *)machine.handler;
    machine.handler = get_handler_before(&catch->handler);
    leave_blocks(table, &catch->handler);
    longjmp(catch->place, 1);
}

// Runs a block that can end with an exception. The code of a `catch` continues with the exception in the machine.
static __attribute__((noinline)) void run_block(int64_t kind, int64_t length, char *volatile *result, int64_t *result_number, const char *owner) {
    Catch catch = {.handler = {.registers = {[2] = __builtin_frame_address(0)}, .before = (uintptr_t)machine.handler}};
    Frame *const kept_frames = frames;
    if (setjmp(catch.place) == 0) {
        machine.handler = &catch.handler;
        run_frame(kind, length, result, result_number, owner);
        machine.handler = get_handler_before(&catch.handler);
        return;
    }
    frames = kept_frames;
    *result = machine.exception;
    *result_number = thrown_number;
    throws++;
}

#ifdef CHECK_EACH_STEP
static int last_step;
static int64_t stop_at;            // the debugger stops after this step
#endif
// Each step does one operation in the innermost block.
static void run_steps(Frame *frame, int64_t length) {
    for (; length > 0; length--) {
        const int index = draw(WORD_COUNT), step = draw(100);
        char *volatile value = NULL;
        int64_t number = NONE;
        steps++;
        if (step < 34) {
            number = make_value(&value);
            if (value) frame->words[index] = value, frame->numbers[index] = number;
        } else if (step < 38) {
            frame->words[index] = NULL, frame->numbers[index] = NONE;
        } else if (step < 44) {
            number = pick_value(&value);
            frame->words[index] = value, frame->numbers[index] = number;
        } else if (step < 72) {
            write_into_node();
        } else if (step < 74) {
            drop_elements();
        } else if (step < 77) {
            ask_object_number();
        } else if (step < 78) {
            if (!only_right_writes) give_address();
        } else if (step < 90 && draw(4) >= search_share) {
            continue;
        } else if (step < 82) {
            search_memory(table, INT64_MAX);
            check_memory(table);
        } else if (step < 90) {
            search_from(table, choose_tried_arena(&machine), INT64_MAX);
            check_memory(table);
        } else if (step < 92) {
            arrive_at_check(table);
        } else if (step < 97 && machine.checks_left >= 0) {
            int64_t depth = 0;
            for (const Frame *other = frames; other; other = other->before) depth++;
            if (depth > 6) continue;
            const int kind = draw(5);
            const char *owner = NULL;
            if (kind == 4) {
                number = pick_of_type(&value, NODE);
                owner = value;
                if (!owner) continue;
            }
            value = NULL, number = NONE;
            run_block(kind == 4 ? FRAME_BESIDE : kind == 3 ? FRAME_CALL : FRAME_ARENA, 1 + draw(60), &value, &number, owner);
            frame->words[index] = value, frame->numbers[index] = number;
        } else if (step < 98 && machine.handler) {
            number = pick_value(&value);
            if (value) {
                thrown_number = number;
                machine.exception = value;
                throw_value();
            }
        }
        // The walk through long arrays takes most of the time of a program that has them.
        if (!has_large_values || steps % 16 == 0) check_values();
#ifdef CHECK_EACH_STEP
        last_step = step;
        check_memory(table);
        if (stop_at && steps >= stop_at) {
            stop_at = 0;
            __asm__("int3");
        }
#endif
    }
}

static __attribute__((noinline)) void run_frame(int64_t kind, int64_t length, char *volatile *result, int64_t *result_number, const char *owner) {
    Frame frame = {.before = frames, .kind = kind, .numbers = {NONE, NONE, NONE, NONE, NONE, NONE}};
    if (kind == FRAME_ARENA) start_arena_block(table, draw(8) ? 0 : 1 << draw(20)), arenas++;
    if (kind == FRAME_BESIDE) {
        // The new values of some blocks start directly behind the elements of a full array, and then the array gets one more.
        const bool has_full_array = !draw(3);
        if (has_full_array) push_into_node((char *)owner, NULL, NONE, 1);
        const Array *more = ((const Node *)owner)->more;
        if (has_full_array) push_into_node((char *)owner, NULL, NONE, more->room - more->count);
        start_beside_block(table, owner);
        if (has_full_array) push_into_node((char *)owner, NULL, NONE, 1);
    }
    frames = &frame;
    run_steps(&frame, length);
    const int index = draw(WORD_COUNT);
    char *data = frame.words[index];
    const int64_t number = frame.numbers[index];
    frames = frame.before;
    if (kind != FRAME_CALL) end_block(table, (char *)&data, END_ADDRESS);
    *result = data;
    *result_number = number;
    results += data != NULL;
}

static char *make_node(char *left, char *right) {
    char *volatile parts[2] = {left, right};
    Node *node = (Node *)make_object(table, NODE, sizeof *node);
    *node = (Node){parts[0], parts[1], NULL, 0};
    return (char *)node;
}

static void end_checked_block(void) {
    end_block(table, NULL, END_PLAIN);
    check_memory(table);
}

// Elements with pages of their own that a `make_beside` makes, and that refer to a younger arena.
static __attribute__((noinline)) void try_large_elements(void) {
    enum { ELEMENT_COUNT = 10000 };
    char *volatile owner = make_node(NULL, NULL);
    start_arena_block(table, 0);
    Array *volatile young = make_undefined_array(table, NODES, ELEMENT_COUNT, 8, NULL);
    for (int64_t index = 0; index < ELEMENT_COUNT; index++) {
        char *const node = make_node(NULL, NULL);
        ((char **)young->elements)[index] = node;
    }
    start_beside_block(table, owner);
    Array *const copy = copy_array(table, young, 8);
    ((Node *)owner)->more = copy;
    end_checked_block();
    end_checked_block();
    *(Node *)owner = (Node){0};         // an old word of the stack can keep the owner
}

// A text whose pages end the chain of an arena goes to the common memory while a `make_beside` adds pages with loose values behind them.
static __attribute__((noinline)) void try_used_chain(void) {
    enum { TEXT_SIZE = 200000, NODE_COUNT = 3000 };
    char *volatile owner = make_node(NULL, NULL);
    start_arena_block(table, 0);
    char *volatile middle = make_node(NULL, NULL);
    char *volatile text = make_object(table, TEXT, sizeof(Text) + TEXT_SIZE + 1);
    ((Text *)text)->count = TEXT_SIZE;
    start_arena_block(table, 0);
    char *volatile young = make_node(NULL, NULL);
    start_beside_block(table, middle);
    ((Node *)owner)->left = check_write(owner, text);
    char *volatile made = NULL;
    for (int64_t index = 0; index < 2 * NODE_COUNT; index++) made = make_node(index < NODE_COUNT ? NULL : young, made);
    ((Node *)middle)->right = made;
    end_checked_block();
    end_checked_block();
    ((Node *)middle)->right = NULL;
    end_checked_block();
    *(Node *)owner = (Node){0};
}

// An arena joins the common memory while a `make_beside` puts values into it that refer to a younger arena. The values behind the join lie in pages that no chain has.
static __attribute__((noinline)) void try_loose_join(void) {
    enum { NODE_COUNT = 6000 };
    char *volatile owner = make_node(NULL, NULL);
    start_arena_block(table, 0);
    char *volatile middle = make_node(NULL, NULL);
    start_arena_block(table, 0);
    char *volatile young = make_node(NULL, NULL);
    start_beside_block(table, middle);
    char *volatile made = NULL;
    ((Node *)owner)->left = check_write(owner, middle);
    for (int64_t index = 0; index < NODE_COUNT; index++) made = make_node(young, made);
    ((Node *)middle)->right = made;
    end_checked_block();
    end_checked_block();
    end_checked_block();
    *(Node *)owner = (Node){0};
}

static void run_random(uint64_t seed, int64_t count) {
    // Three cases that a random program almost never has.
    try_large_elements();
    try_used_chain();
    try_loose_join();
    search_memory(table, INT64_MAX);
    only_right_writes = seed % 2;
#ifdef CHECK_EACH_STEP
    if (getenv("STOP_AT")) stop_at = atoll(getenv("STOP_AT"));
#endif
    for (int64_t round = 0; round < count; round++) {
        random_state = (seed * 1000003 + round) * 2654435761 + 1;
        search_share = draw(5);
        has_large_values = draw(8) == 0;
        char *volatile result = NULL;
        int64_t number = NONE;
        run_block(FRAME_CALL, 20 + draw(300), &result, &number, NULL);
        if (fixed_number >= 0) free_fixed_value();
        if (machine.blocks || memory.current != COMMON_MEMORY || memory.arena_since || memory.arena_live) fail("a block stayed open");
        for (int64_t index = 0; index < known_count; index++) free(known[index].more);
        known_count = 0;
        if (round % 8 == 7) search_memory(table, INT64_MAX);
    }
    printf("%" PRId64 " programs, %" PRId64 " steps, %" PRId64 " arenas, %" PRId64 " joined, %" PRId64 " results, %" PRId64 " exceptions\n", count, steps, arenas, memory.join_count, results, throws);
}

// ------------------------------------------------------------------------------------------------------------------------------ the times

static __attribute__((noinline)) void run_empty_block(bool has_value) {
    start_arena_block(table, 0);
    if (has_value) make_object(table, NODE, sizeof(Node));
    end_block(table, NULL, END_PLAIN);
}

// The time of the end of a block after the run wrote 1 GB: of the block with this 1 GB, or of one with a value inside it.
static __attribute__((noinline)) double time_large_block(bool has_inner) {
    start_arena_block(table, INT64_MAX);
    for (int64_t size = 0; size < (int64_t)1 << 30; size += 1 << 14) make_object(table, NODE, (1 << 14) - 8);
    if (has_inner) start_arena_block(table, 0), make_object(table, NODE, sizeof(Node));
    const int64_t start = read_steady_time();
    end_block(table, NULL, END_PLAIN);
    const double time = (read_steady_time() - start) / 1e3;
    if (has_inner) end_block(table, NULL, END_PLAIN);
    return time;
}

static void show_times(int64_t count) {
    for (int turn = 0; turn < 5; turn++) {
        double times[5];
        for (int kind = 0; kind < 2; kind++) {
            const int64_t start = read_steady_time();
            for (int64_t index = 0; index < count; index++) run_empty_block(kind);
            times[kind] = (double)(read_steady_time() - start) / count;
        }
        char *volatile owner = make_object(table, NODE, sizeof(Node)), *volatile value = make_object(table, NODE, sizeof(Node));
        start_arena_block(table, 0);
        int64_t start = read_steady_time();
        for (int64_t index = 0; index < count; index++) ((Node *)owner)->left = keep_reference(table, owner, value);
        times[2] = (double)(read_steady_time() - start) / count;
        end_block(table, NULL, END_PLAIN);
        times[3] = time_large_block(false);
        times[4] = time_large_block(true);
        printf("an empty block %.1f ns, a block with a value %.1f ns, the check of a write in C %.1f ns, the end of 1 GB %.2f us, of a value after 1 GB %.2f us\n",
               times[0], times[1], times[2], times[3], times[4]);
    }
}

__attribute__((noinline)) static void run_command(char **arguments) {
    if (!strcmp(arguments[1], "hold")) run_random(strtoull(arguments[2], NULL, 10), atoll(arguments[3]));
    else if (!strcmp(arguments[1], "times")) show_times(atoll(arguments[2]));
    else fail("say `hold` or `times`");
}

int main(int count, char **arguments) {
    if (count < 3 || (!strcmp(arguments[1], "hold") && count != 4)) fail("say `hold <seed> <count>` or `times <blocks>`");
    prepare_pages((size_t)4 << 30, leave);
    Described *const types[] = {[NODE] = &node_type, [NODES] = &nodes_type, [TEXT] = &text_type, [PAIR] = &pair_type, [WEAK] = &weak_type};
    for (int type = NODE; type <= WEAK; type++) table[type] = (char *)types[type];
    CallStack stack = {.end = (const char *)__builtin_frame_address(0)};
    start_run(&tried_program, &stack);
    run_command(arguments);
    return 0;
}
