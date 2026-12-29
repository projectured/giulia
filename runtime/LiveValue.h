// The values that stay alive: which values live after a search for free memory, and what holds them. `Machine.c` includes this file after `OldValue.h`, whose walk through the parts of a value it
// uses. Only `giulia profile --live` calls it (`ProfileRun.c`, `InstanceRun.c`), so an executable does not have this code.
//
// An instance keeps its values between two requests, so a copy of it makes the list at once. At the end of a function, almost nothing lives. So a function of a branch runs two times. The first run makes more searches than a run without a profile, and notes when the most bytes live. The second run
// takes the same values, so it knows the moment by the bytes that it took. It makes a search there, writes the list, and ends.
//
// The list has a group for all values with the same way from the same start. A way is the fields from the start to the value, without the index of an element. The walk goes to the nearest values
// first, and each value counts one time, for the first way to it. The starts are, in this order: the variables of an instance, the computed constants, the values that a `with` gives, the calls that wait, from the outermost one
// to the innermost one, the values whose address C keeps, the tasks, and the rest of the words that a search reads.
//
//   function          a call waits with a value       the value holds others                 the group of the texts
//   make_table(Int)   Table ──────────────────────>   .rows ──> Row, Row, … ──> .text        make_table(Int): Table.rows[…].text
//
// A list or a tree has a way of another length to each of its values. So a value whose type is already on its way belongs to the group of the first value of this type there, and this group keeps the
// steps that lead back to it.

// When the next search of the first run comes. The noted moment has `most` living bytes, and `living` bytes live now. So `1 / LIVING_PART` more than `most` can live only after the run took the
// difference, and a search before that finds nothing new. A run with few living values and many others must not search all the time, so the other two bounds count too.
enum { SMALLEST_LOOK = 256, LIVING_PART = 8, TAKEN_PART = 256 };
enum { LIVE_GROUP_LIMIT = 1 << 18 };                    // more groups become one for each type

static struct {
    LiveReport *report;                 // NULL in a process without the list
    bool makes_list;                    // in the second run
    int64_t start, next;                // the taken bytes at the start of the run, and those at which the next search comes
} live_watch;

// The values with the same way from the same start, or a start. The steps of a group lead from a value of the group before it to one of its own.
typedef struct {
    int64_t before;                     // the number of the group whose values hold these, or -1 for a start
    int64_t type;                       // the type of its values, or the `enum WayStart` of a start
    int64_t number;                     // of a start
    int64_t count, bytes;
    int64_t first_part, part_count;
    int64_t last_group;                 // the last group on the first way back to this one, or -1
    int64_t first_back_part, back_part_count;       // and the steps from there
} LiveGroup;

typedef struct { const char *value; int64_t group; } LiveNode;
typedef struct { uint64_t key; int64_t group; } GroupPlace;

typedef struct {
    OldSearch walk;                     // the first field, because the actions get its address
    int64_t group;                      // of the value whose parts the walk sees
    const char *first_walk_start;       // in the first walk of a frame, which only notes the values of the frame that another one of them holds: the value where it started; else NULL
    LiveNode *nodes;
    int64_t node_count, node_room;
    LiveGroup *groups;
    int64_t group_count, group_room;
    GroupPlace *places;                 // of the groups, at the hash of their ways
    int64_t place_count, place_room;
    WayPart *parts;
    int64_t part_count, part_room;
    uint64_t *reached;                  // as `seen`, for the first walk
    uint64_t *starts, *held_starts;     // the values that the words of a frame name, and those of them that another value holds
    int64_t *words;
    int64_t word_count;
} LiveSearch;

// ----------------------------------------------------------------------------------------------------------------------------- the groups

static GroupPlace *find_group_place(const LiveSearch *search, uint64_t key) {
    uint64_t place = key & (search->place_room - 1);
    while (search->places[place].key && search->places[place].key != key) place = (place + 1) & (search->place_room - 1);
    return &search->places[place];
}

static void add_group_place(LiveSearch *search, uint64_t key, int64_t group) {
    if (2 * search->place_count >= search->place_room) {
        GroupPlace *places = search->places;
        const int64_t room = search->place_room;
        search->place_room *= 2;
        search->places = allocate(search->place_room, sizeof *places);
        for (int64_t index = 0; index < room; index++)
            if (places[index].key) *find_group_place(search, places[index].key) = places[index];
        free(places);
    }
    *find_group_place(search, key) = (GroupPlace){key, group};
    search->place_count++;
}

// Adds the steps, the first one of the way first. All elements of an array have one step, with the index 0.
static void add_live_parts(LiveSearch *search, const PartStep *step, int64_t *first, int64_t *count) {
    int64_t length = 0;
    for (const PartStep *part = step; part; part = part->outer) length++;
    if (search->part_count + length > search->part_room) {
        search->part_room = 2 * search->part_room + length;
        search->parts = reallocate(search->parts, search->part_room * sizeof *search->parts);
    }
    *first = search->part_count;
    *count = length;
    search->part_count += length;
    for (int64_t place = search->part_count - 1; step; step = step->outer, place--) {
        const bool is_element = ((const TypeDescription *)search->walk.table[step->type])->kind == DESCRIPTION_ARRAY;
        search->parts[place] = (WayPart){.type = step->type, .index = is_element ? 0 : step->index, .names = step->names};
    }
}

static int64_t add_group(LiveSearch *search, LiveGroup group, uint64_t key) {
    if (search->group_count == search->group_room) {
        search->group_room = 2 * search->group_room + 64;
        search->groups = reallocate(search->groups, search->group_room * sizeof *search->groups);
    }
    search->groups[search->group_count] = group;
    add_group_place(search, key, search->group_count);
    return search->group_count++;
}

static uint64_t make_group_key(int64_t before, uint64_t pattern, int64_t number) {
    return mix_word(mix_word(mix_word(0, (uint64_t)before), pattern), (uint64_t)number) | 1;
}

// Lets the next values belong to a start. The start with the number 0 has what no other start reaches.
static void use_live_start(LiveSearch *search, enum WayStart start, int64_t number) {
    const uint64_t key = make_group_key(-1, start, number);
    const GroupPlace *place = find_group_place(search, key);
    search->group = place->key ? place->group : add_group(search, (LiveGroup){.before = -1, .type = start, .number = number, .last_group = -1}, key);
}

// The group of a value of a type, to which the steps lead from a value of the group of the walk.
static int64_t find_live_group(LiveSearch *search, const PartStep *step, int64_t type) {
    const bool is_full = search->group_count >= LIVE_GROUP_LIMIT;
    if (is_full) step = NULL;
    const int64_t before = is_full ? 0 : search->group;
    const uint64_t key = make_group_key(before, step ? step->pattern : 0, type);
    const GroupPlace *place = find_group_place(search, key);
    if (place->key) return place->group;
    int64_t same = before;
    while (search->groups[same].before >= 0 && search->groups[same].type != type) same = search->groups[same].before;
    if (search->groups[same].before >= 0) {
        if (search->groups[same].last_group < 0) {
            int64_t first, count;
            add_live_parts(search, step, &first, &count);
            search->groups[same].last_group = before;
            search->groups[same].first_back_part = first;
            search->groups[same].back_part_count = count;
        }
        add_group_place(search, key, same);
        return same;
    }
    LiveGroup group = {.before = before, .type = type, .last_group = -1};
    add_live_parts(search, step, &group.first_part, &group.part_count);
    return add_group(search, group, key);
}

// ------------------------------------------------------------------------------------------------------------------------------- the walk

static void add_live_node(LiveSearch *search, const char *value, int64_t group) {
    if (search->node_count == search->node_room) {
        const size_t size = search->node_room * sizeof *search->nodes;
        search->nodes = mremap(search->nodes, size, 2 * size, MREMAP_MAYMOVE);
        if (search->nodes == MAP_FAILED) fail("cannot get memory");
        search->node_room *= 2;
    }
    search->nodes[search->node_count++] = (LiveNode){value, group};
}

// The block of the elements of an array, when it lies in the pages or beside the constants, or NULL.
static const char *find_live_block(const LiveSearch *search, const char *value, const TypeDescription *description) {
    if (get_type(value) < 0 || description->kind != DESCRIPTION_ARRAY) return NULL;
    const Array *array = (const Array *)value;
    if (is_constant_copy(&search->walk, array->elements)) return get_block(array, description->size);
    return find_block(array, description);
}

// Counts a value at its first way. The block of an array counts for the array.
static void add_live_value(LiveSearch *search, const PartStep *step, const char *value) {
    const bool is_in_memory = is_value_in_pages(value);
    if (search->first_walk_start) {
        if (!is_in_memory) return;
        const int64_t bit = get_mark_bit(value);
        if (has_bit(search->starts, bit) && value != search->first_walk_start) add_bit(search->held_starts, bit);
        if (!has_bit(search->walk.seen, bit) && add_bit(search->reached, bit)) add_live_node(search, value, 0);
        return;
    }
    if ((!is_in_memory && !is_constant_copy(&search->walk, value)) || !add_seen_value(&search->walk, value)) return;
    const int32_t type = get_type(value);
    const TypeDescription *description = find_description(search->walk.table, type < 0 ? -type : type, value);
    const int64_t group = find_live_group(search, step, type < 0 ? -type : type);
    search->groups[group].count++;
    search->groups[group].bytes += compute_value_size(search->walk.table, value, description);
    const char *block = find_live_block(search, value, description);
    if (block && add_seen_value(&search->walk, block)) search->groups[group].bytes += get_value_size(search->walk.table, block);
    if (description->kind != DESCRIPTION_TEXT) add_live_node(search, value, group);
}

static void see_live_pointer(OldSearch *walk, const PartStep *step, int64_t place_type, const char *place) {
    (void)place_type;
    const char *value = read_pointer(place);
    if (value) add_live_value((LiveSearch *)walk, step, value);
}

static const WalkActions LIVE_ACTIONS = {.see_value = skip_part, .see_pointer = see_live_pointer};

// Goes into each value that the walk did not go into yet, the nearest ones first.
static void follow_live_nodes(LiveSearch *search) {
    for (int64_t next = 0; next < search->node_count; next++) {
        const LiveNode node = search->nodes[next];
        search->group = node.group;
        if (search->first_walk_start) {
            const char *block = find_live_block(search, node.value, find_description(search->walk.table, abs(get_type(node.value)), node.value));
            if (block) add_live_value(search, NULL, block);
        }
        walk_value(&search->walk, node.value);
    }
    search->node_count = 0;
}

static void follow_live_value(LiveSearch *search, enum WayStart start, int64_t number, const char *value) {
    if (!value) return;
    use_live_start(search, start, number);
    add_live_value(search, NULL, value);
    follow_live_nodes(search);
}

// ----------------------------------------------------------------------------------------------------------------------------- the frames

typedef struct {
    char **values;
    int64_t count, room;
} ValueList;

// Adds the values that a word can name, as a search for free memory does.
static void add_word_values(LiveSearch *search, ValueList *list, const char *word) {
    for (int64_t shift = 0; shift < 2; shift++) {
        char *value = find_value(search->walk.table, (const char *)((uintptr_t)word - shift));
        if (!value || has_bit(search->walk.seen, get_mark_bit(value)) || !add_bit(search->starts, get_mark_bit(value))) continue;
        if (list->count == list->room) {
            list->room = 2 * list->room + 64;
            list->values = reallocate(list->values, list->room * sizeof *list->values);
        }
        list->values[list->count++] = value;
    }
}

// Follows the values that a call holds. A call often holds a table and also the rows of this table. So a first walk finds the values that another one of them holds, and these come last.
static void follow_call_values(LiveSearch *search, int64_t slot, ValueList *list) {
    for (int64_t index = 0; index < list->count && list->count > 1; index++) {
        search->first_walk_start = list->values[index];
        add_live_value(search, NULL, list->values[index]);
        follow_live_nodes(search);
    }
    search->first_walk_start = NULL;
    for (int turn = 0; turn < 2; turn++)
        for (int64_t index = 0; index < list->count; index++)
            if (turn || !has_bit(search->held_starts, get_mark_bit(list->values[index]))) follow_live_value(search, slot ? START_CALL : START_STACK, slot, list->values[index]);
    for (int64_t index = 0; index < list->count; index++) {
        const int64_t bit = get_mark_bit(list->values[index]);
        search->starts[bit / 64] &= ~((uint64_t)1 << (bit % 64));
        search->held_starts[bit / 64] &= ~((uint64_t)1 << (bit % 64));
    }
    list->count = 0;
}

typedef struct {
    StackFrame frame;
    const char *const *words;           // from the stack pointer on
    const char *kept[SAVED_REGISTER_COUNT];     // what the registers held when the function called the next one, for each register that this function uses
} LiveFrame;

// Follows the values of the calls of a stack, the outermost call first. `entry` is the place where the code called the machine, and the machine has the words from `low` up to there. `registers` has
// the registers of the code at this call, or is NULL.
//
// A function saves each register that it uses, and gives it back at its end. So a register that a function saved has a value of a call further out: of the next one that uses this register.
static void follow_stack(LiveSearch *search, const char *const *entry, const char *const *low, const char *const *end, const char *const *registers) {
    LiveFrame *frames = NULL;
    int64_t count = 0, room = 0;
    const char *held[SAVED_REGISTER_COUNT] = {0};
    if (registers) memcpy(held, registers, sizeof held);
    for (const char *const *place = entry; place && place < end;) {
        LiveFrame next = {.words = place + 1};
        if (!read_stack_frame(*place - 1, &next.frame)) break;
        place = next.words + next.frame.distance;
        for (int index = 0; index < SAVED_REGISTER_COUNT; index++) {
            if (!next.frame.saved_depths[index]) continue;
            next.kept[index] = held[index];
            held[index] = place[-next.frame.saved_depths[index]];
        }
        if (count == room) {
            room = 2 * room + 64;
            frames = reallocate(frames, room * sizeof *frames);
        }
        frames[count++] = next;
        if (next.frame.is_start) break;
    }
    ValueList list = {0};
    int64_t slot = 0;
    for (int64_t index = count - 1; index >= 0; index--) {
        const LiveFrame *next = &frames[index];
        if (next->frame.slot) slot = next->frame.slot;              // the code of a made slot belongs to its caller
        for (int64_t word = 0; word < next->frame.distance; word++) {
            bool is_saved = false;
            for (int number = 0; number < SAVED_REGISTER_COUNT; number++) is_saved |= next->frame.saved_depths[number] == next->frame.distance - word;
            if (!is_saved) add_word_values(search, &list, next->words[word]);
        }
        for (int number = 0; number < SAVED_REGISTER_COUNT; number++) add_word_values(search, &list, next->kept[number]);
        follow_call_values(search, slot, &list);
    }
    for (const char *const *word = low; word < entry; word++) add_word_values(search, &list, *word);
    follow_call_values(search, slot, &list);
    free(list.values);
    free(frames);
}

// ----------------------------------------------------------------------------------------------------------------------------- the starts

static void follow_live_constants(LiveSearch *search) {
    const ConstantValues *constants = search->walk.constants;
    for (const char *entry = constants->memory; entry < constants->end; entry = ((const ConstantEntry *)entry)->end) {
        const int64_t slot = ((const ConstantEntry *)entry)->slot;
        follow_live_value(search, START_CONSTANT, slot, constants->values[slot]);
    }
}

static void follow_live_change(OldSearch *walk, const ScopedChange *change) { follow_live_value((LiveSearch *)walk, START_SCOPED_VALUE, change->slot, change->value); }

// The walk goes from all variables at the same time, so a value belongs to the variable with the shortest way to it.
static void follow_live_variables(LiveSearch *search) {
    const OldTypes *held = search->walk.old;
    for (int64_t index = 0; index < held->variable_count; index++) {
        if (!held->variables[index].type) continue;
        use_live_start(search, START_VARIABLE, index);
        walk_place(&search->walk, NULL, held->variables[index].type, held->variables[index].bytes);
    }
    follow_live_nodes(search);
}

// A variable without a description, and a number in a variable that a search takes for an address.
static void follow_live_words(LiveSearch *search) {
    const OldTypes *held = search->walk.old;
    for (int64_t index = 0; index < held->variable_count; index++)
        for (int64_t place = 0; place + 8 <= held->variables[index].size; place += 8)
            for (int64_t shift = 0; shift < 2; shift++)
                follow_live_value(search, START_WORD, index, find_variable_value(&search->walk, &held->variables[index], place, shift));
}

// The calls of the run that this process is in. An instance has none between two requests.
static void follow_live_run_calls(LiveSearch *search, const char *const *low, const char *const *registers) {
    const TaskLine *tasks = get_machine(search->walk.table)->tasks;
    if (tasks->current != &tasks->first_record)
        follow_stack(search, tasks->first_record.entry_stack, (const char *const *)tasks->first_record.place, (const char *const *)tasks->first_record.stack.end, NULL);
    follow_stack(search, entry_stack, low, (const char *const *)call_stack->end, registers);
}

// `low` is NULL for an instance.
static void follow_live_starts(LiveSearch *search, const char *const *low, const char *const *registers) {
    const TaskLine *tasks = get_machine(search->walk.table)->tasks;
    use_live_start(search, START_STACK, 0);
    follow_live_variables(search);
    follow_live_constants(search);
    see_all_scoped_values(&search->walk, follow_live_change);
    if (low) follow_live_run_calls(search, low, registers);
    follow_live_words(search);
    for (const TaskRecord *record = tasks->records; record; record = record->next)
        if (record != tasks->current) follow_stack(search, record->entry_stack, (const char *const *)record->place, (const char *const *)record->stack.end, NULL);
    for (int64_t index = 0; index < fixed_count; index++) follow_live_value(search, START_C, 0, fixed_values[index].value);
    for (const TaskRecord *record = tasks->records; record; record = record->next)
        follow_live_value(search, START_TASK, get_task_function(record->task), (const char *)record->task);
    for (const Task *task = tasks->first; task; task = task->next) follow_live_value(search, START_TASK, get_task_function(task), (const char *)task);
    for (int64_t index = 0; index < memory.held_count; index++) follow_live_value(search, START_STACK, 0, memory.held[index]);
    // A search marks no other value, so this finds none. When it does, the sum is right all the same.
    for (int64_t page = 0; page < memory.page_count; page++)
        for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last))
            if (!has_bit(search->walk.seen, bit)) follow_live_value(search, START_STACK, 0, memory.region + bit * 8 + HEADER_SIZE);
}

// --------------------------------------------------------------------------------------------------------------------------- the registers

typedef struct {
    const char *values[SAVED_REGISTER_COUNT];
    const char *instruction;
} RegisterNote;

static uintptr_t (*read_frame_register)(void *context, int number);
static uintptr_t (*read_frame_place)(void *context);
static int (*see_c_frames)(int (*see)(void *context, void *argument), void *argument);

// The C compiler describes its own frames, and `libgcc_s.so.1` can go through them. The machine does not need this library, so a system without it gives the values of these registers to the innermost
// call.
static void find_frame_functions(void) {
    void *library = dlopen("libgcc_s.so.1", RTLD_LAZY);
    if (!library) return;
    *(void **)&read_frame_register = dlsym(library, "_Unwind_GetGR");
    *(void **)&read_frame_place = dlsym(library, "_Unwind_GetIP");
    *(void **)&see_c_frames = dlsym(library, "_Unwind_Backtrace");
}

// Each call writes over the last one. The last frame is that of the code, which no description names.
static int note_registers(void *context, void *argument) {
    static const int NUMBERS[SAVED_REGISTER_COUNT] = {3, 6, 12, 13, 14, 15};           // of `rbx`, `rbp` and `r12` to `r15` for a debugger
    RegisterNote *note = argument;
    note->instruction = (const char *)read_frame_place(context);
    if (note->instruction != *entry_stack) return 0;
    for (int index = 0; index < SAVED_REGISTER_COUNT; index++) note->values[index] = (const char *)read_frame_register(context, NUMBERS[index]);
    return 0;
}

// ------------------------------------------------------------------------------------------------------------------------------- the list

static void add_live_word(LiveSearch *search, int64_t word) {
    if (search->word_count == LIVE_WORD_ROOM) fail("the list of the living values is too long");
    search->words[search->word_count++] = word;
}

static void add_live_text(LiveSearch *search, const Text *text) {
    const int64_t size = text ? text->count : 0;
    add_live_word(search, size);
    for (int64_t place = 0; place < size; place += 8) {
        int64_t word = 0;
        memcpy(&word, text->bytes + place, size - place < 8 ? size - place : 8);
        add_live_word(search, word);
    }
}

// Adds the number of a type, and the name of one that the run made.
static void add_live_type(LiveSearch *search, int64_t type) {
    add_live_word(search, type);
    add_live_text(search, type > SLOT_LIMIT ? get_machine(search->walk.table)->names[type] : NULL);
}

static void add_live_steps(LiveSearch *search, int64_t first, int64_t count) {
    add_live_word(search, count);
    for (int64_t index = first; index < first + count; index++) {
        const WayPart *part = &search->parts[index];
        add_live_type(search, part->type);
        add_live_word(search, part->index);
        add_live_text(search, part->names);
    }
}

static void write_live_groups(LiveSearch *search) {
    add_live_word(search, search->group_count);
    for (int64_t index = 0; index < search->group_count; index++) {
        const LiveGroup *group = &search->groups[index];
        add_live_word(search, group->before + 1);
        if (group->before < 0) {
            add_live_word(search, group->type);
            // The function of a task is a type, and each other number is a slot.
            if (group->type == START_TASK) add_live_type(search, group->number);
            else add_live_word(search, group->number);
            continue;
        }
        add_live_type(search, group->type);
        add_live_word(search, group->count);
        add_live_word(search, group->bytes);
        add_live_steps(search, group->first_part, group->part_count);
        add_live_word(search, group->last_group + 1);
        if (group->last_group >= 0) add_live_steps(search, group->first_back_part, group->back_part_count);
    }
}

// Writes the list right after a search, whose marks say what lives. The process ends then, so nothing here gives its memory back. `held` has the variables of an instance, or is NULL in a run.
static __attribute__((noinline)) void write_live_values(char **table, LiveReport *report, const OldTypes *held) {
    OldTypes types = {.kinds = map_memory(SLOT_LIMIT + MADE_TYPE_LIMIT + 1, PROT_READ, MAP_PRIVATE | MAP_NORESERVE)};      // each type is a `KEPT_TYPE`
    if (held) {
        types.variable_count = held->variable_count;
        types.variables = held->variables;
    }
    RegisterNote note = {0};
    const char *const *low = __builtin_frame_address(0);
    LiveSearch search = {.walk = {.actions = &LIVE_ACTIONS, .table = table, .old = &types, .sees_texts = true, .seen = make_bits(), .constants = get_machine(table)->constant_values},
                         .node_room = 1 << 16, .place_room = 1 << 12, .reached = make_bits(), .starts = make_bits(), .held_starts = make_bits(), .words = report->words};
    clear_constant_bits(&search.walk);
    search.nodes = map_memory(search.node_room * sizeof *search.nodes, PROT_READ | PROT_WRITE, MAP_PRIVATE);
    search.places = allocate(search.place_room, sizeof *search.places);
    if (held) {
        follow_live_starts(&search, NULL, NULL);
    } else {
        if (see_c_frames && read_frame_register && read_frame_place) see_c_frames(note_registers, &note);
        add_waiting_calls(&report->calls, *entry_stack - 1, true, entry_stack + 1, NULL);
        follow_live_starts(&search, low, note.instruction == *entry_stack ? note.values : NULL);
    }
    write_live_groups(&search);
    report->word_count = search.word_count;
}

// ------------------------------------------------------------------------------------------------------------------------------- the runs

// The bytes of the values that live after a search, with those of the computed constants.
static int64_t count_living_bytes(char **table) {
    const ConstantValues *constants = get_machine(table)->constant_values;
    int64_t bytes = 0;
    for (const char *entry = constants->memory; entry < constants->end; entry = ((const ConstantEntry *)entry)->end) bytes += ((const ConstantEntry *)entry)->end - entry - (int64_t)sizeof(ConstantEntry);
    for (int64_t page = 0; page < memory.page_count; page++)
        if (memory.pages[page].state != PAGE_UNUSED) bytes += memory.pages[page].live;
    return bytes;
}

// Comes after each search that did not give up, also after those that start by themselves.
static void look_at_live_values(char **table) {
    LiveReport *report = live_watch.report;
    const int64_t taken = count_memory(table) - live_watch.start;
    const int64_t living = count_living_bytes(table);
    if (live_watch.makes_list) {
        if (taken < report->moment_bytes) return;
        // An old word of the stack can keep a value in one run and not in the other. So the bytes come from the search whose values the list has.
        report->living_bytes = living;
        write_live_values(table, report, NULL);
        _exit(COMPLETE);
    }
    if (living > report->living_bytes) {
        report->living_bytes = living;
        report->moment_bytes = taken;
    }
    int64_t pause = report->living_bytes + report->living_bytes / LIVING_PART - living;
    if (pause < taken / TAKEN_PART) pause = taken / TAKEN_PART;
    if (pause < SMALLEST_LOOK) pause = SMALLEST_LOOK;
    live_watch.next = live_watch.start + taken + pause;
}

// Comes after each value that the machine gives. When the next search is due, the room of the machine is closed, so the next value starts the search.
static void follow_live_bytes(char **table) {
    Machine *run = get_machine(table);
    const int64_t rest = live_watch.next - count_memory(table);
    if (rest <= 0) {
        close_room(run);
        memory.limit = 1;
    } else if (run->next && run->end - run->next > rest) {
        run->end = run->next + rest;
    }
}

// Searches for free memory between two requests of an instance, and lists what lives. The process must end soon after this.
void list_held_values(char **table, const OldTypes *held, LiveReport *report) {
    search_memory(table, INT64_MAX);
    report->living_bytes = count_living_bytes(table);
    write_live_values(table, report, held);
}

// Lets the run that starts now note its moment with the most living bytes in the report, or, when the report has this moment, make the list there.
void start_live_watch(char **table, LiveReport *report, bool makes_list) {
    if (makes_list) find_frame_functions();
    live_watch.report = report;
    live_watch.makes_list = makes_list;
    live_watch.start = count_memory(table);
    live_watch.next = live_watch.start + report->moment_bytes;
    memory.is_searched = true;          // so that the first search does not give up
    memory.has_no_arenas = true;        // an arena opens and ends at another place when a search comes, so the two runs would take other bytes
    follow_taken_bytes = follow_live_bytes;
    follow_search = look_at_live_values;
}

// At the end of the run. Gives the bytes that it took.
int64_t end_live_watch(char **table) {
    follow_taken_bytes = follow_search = NULL;
    return count_memory(table) - live_watch.start;
}
