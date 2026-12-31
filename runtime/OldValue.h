// The check before an update: which values of an instance can not stay in a newer program, and the ways to the first of them. `Machine.c` includes this file
// after its search for free memory, because the check reads the marks of a search.
//
// The copies of `ConstantValue.h` have no marks. So a walk that finds the first pointer to one of them puts it into a list, and goes into it like into a marked value.
//
// The server gives each type one of three kinds (`enum OldKind`). A value of an old type, and a value that holds one in its own memory, must be gone before the
// update. `count_old_values` looks at each marked value once, in the order of the pages. Only when it finds one, `find_ways` walks from the variables to the
// values, the nearest ones first.
//
// Both walk through the parts of a value by the part for Julia of its description. A part is a place with a pointer, or a value that lies in the other one.

// A part on the way from a value into its own memory. The steps of one walk lie in the frames of its calls, the last one first.
typedef struct PartStep {
    const struct PartStep *outer;       // the step before it, or NULL for a part of the value itself
    int64_t type, index;                // the type of what has the part, and the number of the part from 1 on
    const Text *names;                  // the names of the parts of a tuple with names in the place of an open type, or NULL
    uint64_t pattern;                   // the hash of the way to the part, without the indexes of arrays
} PartStep;

// A value on the way of `find_ways`: where the walk came from, and the place of the pointer to the value.
typedef struct {
    const char *value;
    int64_t before;                     // the number of the value that has the place, or below 0 a start: `-1 - before` is its number
    const char *place;                  // NULL for a start that has no parts, as a word of a stack
    uint64_t pattern;
} WayNode;

typedef struct {
    enum WayStart start;
    int64_t number;
} WayRoot;

// What a walk calls for each value that lies in another one, for each pointer, and for each value of `DataType`. The last one can be NULL. Each set is a constant of
// its own, because the linker must drop the check from an executable, which has no update. When the code sets two of these fields side by side, the C compiler
// makes one constant of them in the data that all functions of the file share, and then each executable has the check in it.
typedef struct OldSearch OldSearch;
typedef struct {
    void (*see_value)(OldSearch *search, const PartStep *step, int64_t type);
    void (*see_pointer)(OldSearch *search, const PartStep *step, int64_t place_type, const char *place);
    void (*see_type)(char **table, char *place);
} WalkActions;

struct OldSearch {
    const WalkActions *actions;
    char **table;
    const OldTypes *old;
    OldReport *report;
    bool looks_at_pointers;             // in the count: an old value can be a constant, or a place can have a value that it can not hold any more
    bool ends_early, is_found;          // a walk through an array ends after the first element with `is_found`
    bool sees_texts;                    // the walk also sees the pointers to texts, which hold no value
    uint64_t pattern;                   // of the way to the value whose parts the walk sees
    int64_t node;                       // this value: its number, or below 0 a start
    WayNode *nodes;
    int64_t node_count, node_room, next_node;       // the walk went into the values before `next_node`
    WayRoot *roots;
    int64_t root_count, root_room;
    uint64_t *seen;                     // a bit for each 8 bytes of the pages, as in the marks: the values that the walk reached
    uint64_t *used_blocks;              // the same for each block that a marked array has
    const ConstantValues *constants;    // of the instance
    uint64_t *seen_constants;           // a bit for each 8 bytes of the memory of the constants: the copies that the walk reached
    const char **constant_work;         // those of them that the count did not go into yet
    int64_t constant_count, constant_room;
    const char *sought;                 // in `find_part_steps`: the place whose steps the walk seeks
    Way *way;                           // and the way that gets them
};

static const JuliaPart *find_type_part(char **table, int64_t type) { return find_julia_part((const TypeDescription *)table[type]); }

static PartStep make_step(const OldSearch *search, const PartStep *outer, int64_t type, int64_t index, bool is_element) {
    uint64_t pattern = mix_word(mix_word(outer ? outer->pattern : search->pattern, (uint64_t)type), is_element ? 0 : (uint64_t)index);
    return (PartStep){.outer = outer, .type = type, .index = index, .pattern = pattern};
}

static void walk_place(OldSearch *search, const PartStep *step, int64_t type, const char *place);

// Walks through the fields of a struct, of a function or of a tuple. A struct of the language can have fields that its part for Julia does not name, such as the
// function of a `Task`. They are the last ones, and those with a pointer come first among them. Only the field `sticky` of a task has no pointer and stands before some of them.
static void walk_fields(OldSearch *search, const PartStep *outer, int64_t type, const char *data) {
    const TypeDescription *description = (const TypeDescription *)search->table[type];
    const JuliaPart *part = find_julia_part(description);
    int64_t end = 0, hidden = part->count;
    for (int64_t index = 0; index < part->count; index++) {
        int64_t offset = part->fields[2 * index], field_type = part->fields[2 * index + 1];
        PartStep step = make_step(search, outer, type, index + 1, false);
        walk_place(search, &step, field_type, data + offset);
        // The last field of the text can stand before others in memory.
        int64_t field_end = offset + (holds_address(find_type_part(search->table, field_type)) ? (int64_t)sizeof(char *) : ((const TypeDescription *)search->table[field_type])->size);
        if (field_end > end) end = field_end;
    }
    for (int64_t index = 0; index < description->place_count; index++) {
        if (description->places[index] < end) continue;
        bool is_behind_sticky = description->kind == DESCRIPTION_TASK && description->places[index] > (int64_t)offsetof(Task, is_sticky);
        PartStep step = make_step(search, outer, type, ++hidden + is_behind_sticky, false);
        search->actions->see_pointer(search, &step, 0, data + description->places[index]);
    }
}

// Whether a value of a kind lies in the place that holds it, and has parts.
static bool has_inner_parts(int64_t kind) { return is_fixed_struct_kind(kind) || kind == VALUE_FUNCTION || kind == VALUE_TUPLE || kind == VALUE_NAMED_TUPLE; }

// Walks through what lies in a place of a type.
static void walk_place(OldSearch *search, const PartStep *step, int64_t type, const char *place) {
    const JuliaPart *part = find_type_part(search->table, type);
    if (holds_address(part)) {
        if (part->kind != VALUE_TEXT || search->sees_texts) search->actions->see_pointer(search, step, type, place);
    } else if (has_inner_parts(part->kind)) {
        if (search->old->kinds[type] == OLD_TYPE) search->actions->see_value(search, step, type);
        walk_fields(search, step, type, place);
    } else if (part->kind == VALUE_DATA_TYPE && search->actions->see_type) search->actions->see_type(search->table, (char *)place);
}

// Whether a value of a type has a value of `DataType` in its own memory.
static bool has_type_value(char **table, int64_t type) {
    const JuliaPart *part = find_type_part(table, type);
    if (part->kind == VALUE_DATA_TYPE) return true;
    for (int64_t index = 0; has_inner_parts(part->kind) && index < part->count; index++)
        if (has_type_value(table, part->fields[2 * index + 1])) return true;
    return false;
}

static void walk_elements(OldSearch *search, int64_t type, const TypeDescription *description, const Array *array) {
    int64_t element_type = find_julia_part(description)->count;
    if (!description->place_count && !search->old->kinds[element_type] && !(search->actions->see_type && has_type_value(search->table, element_type))) return;
    for (int64_t index = 0; index < array->count && !(search->ends_early && search->is_found); index++) {
        PartStep step = make_step(search, NULL, type, index + 1, true);
        walk_place(search, &step, element_type, array->elements + index * description->size);
    }
}

static void walk_tuple(OldSearch *search, int64_t type, const char *tuple) {
    TuplePart part = {.tuple = (const Tuple *)tuple};
    const Text *names = NULL;
    if (is_named_tuple(search->table, tuple) && find_next_part(search->table, &part)) memcpy(&names, part.value, sizeof names);
    while (find_next_part(search->table, &part)) {
        PartStep step = make_step(search, NULL, type, part.index - (names != NULL), false);
        step.names = names;
        walk_place(search, &step, part.type, part.value);
    }
}

// Walks through the pointers in the block of an array. The array itself can be gone, and then only its room says how many elements the block can have.
static void walk_block(OldSearch *search, int64_t type, const char *block) {
    const TypeDescription *description = find_description(search->table, (int32_t)type, block);
    for (int64_t index = 0; index < *(const int64_t *)block; index++) {
        PartStep step = make_step(search, NULL, type, index + 1, true);
        for (int64_t place = 0; place < description->place_count; place++)
            search->actions->see_pointer(search, &step, 0, block + 8 + index * description->size + description->places[place]);
    }
}

// Walks through the parts of a value that has the number of its type before it. The value of a `WeakRef` is no part of it.
static void walk_value(OldSearch *search, const char *value) {
    int32_t type = get_type(value);
    if (type < 0) {
        walk_block(search, -type, value);
        return;
    }
    const TypeDescription *description = find_description(search->table, type, value);
    if (description->kind == DESCRIPTION_ARRAY) walk_elements(search, type, description, (const Array *)value);
    else if (description->kind == DESCRIPTION_TUPLE) walk_tuple(search, type, value);
    else if (find_julia_part(description)->kind == VALUE_DATA_TYPE) walk_place(search, NULL, type, value);
    else if (description->kind != DESCRIPTION_TEXT && description->kind != DESCRIPTION_WEAK) walk_fields(search, NULL, type, value);
}

static const char *read_pointer(const char *place) {
    const char *value;
    memcpy(&value, place, sizeof value);
    return value;
}

static bool is_constant_copy(const OldSearch *search, const char *value) {
    return search->constants->memory && value > search->constants->memory && value < search->constants->next;
}

// Sets a bit in a list with the form of the marks, and gives whether it was not set.
static bool add_bit(uint64_t *bits, int64_t bit) {
    uint64_t mask = (uint64_t)1 << (bit % 64), old = bits[bit / 64];
    bits[bit / 64] = old | mask;
    return !(old & mask);
}

// Whether the walk did not reach a value before, which lies in the pages or in the memory of the constants.
static bool add_seen_value(OldSearch *search, const char *value) {
    if (is_value_in_pages(value)) return add_bit(search->seen, get_mark_bit(value));
    return add_bit(search->seen_constants, (value - search->constants->memory) / 8);
}

static void add_constant_work(OldSearch *search, const char *value) {
    if (!add_seen_value(search, value)) return;
    if (search->constant_count == search->constant_room) {
        search->constant_room = 2 * search->constant_room + 64;
        search->constant_work = reallocate(search->constant_work, search->constant_room * sizeof *search->constant_work);
    }
    search->constant_work[search->constant_count++] = value;
}

// ------------------------------------------------------------------------------------------------------------ the places that can not hold their value any more

static bool has_pair(const OldTypes *old, int64_t place_type, int64_t type) {
    for (int64_t index = 0; index < old->pair_count; index++)
        if (old->pairs[2 * index] == place_type && old->pairs[2 * index + 1] == type) return true;
    return false;
}

static int64_t find_misfit(const OldSearch *search, int64_t place_type, const char *value);

static int64_t find_part_misfit(const OldSearch *search, int64_t place_type, const TuplePart *part) {
    if (part->is_address) return find_misfit(search, place_type, read_pointer(part->value));
    return has_pair(search->old, place_type, part->type) ? part->type : 0;
}

// The type of the value, or of a part of a tuple, that a place of an open type can not hold in the newer program, or 0. The place holds the value now, so only the
// pairs decide. A tuple fits a place when each part fits.
static int64_t find_misfit(const OldSearch *search, int64_t place_type, const char *value) {
    if (search->old->pair_count == 0 || !place_type || !value) return 0;
    char **table = search->table;
    if (!is_tuple(table, value)) return has_pair(search->old, place_type, get_type(value)) ? get_type(value) : 0;
    const TypeDescription *description = (const TypeDescription *)table[place_type];
    const JuliaPart *place_part = find_julia_part(description);
    TuplePart part = {.tuple = (const Tuple *)value};
    int64_t misfit = 0;
    if (description->kind == DESCRIPTION_UNION) {
        const int64_t *members = description->places + description->place_count + 1;
        for (int64_t index = 0; index < members[-1]; index++) {
            if (members[index] == 0) return 0;
            if (!can_hold_value(table, members[index], value)) continue;
            misfit = find_misfit(search, members[index], value);
            if (!misfit) return 0;
        }
    } else if (description->kind == DESCRIPTION_REPEATED) {
        while (!misfit && find_next_part(table, &part)) misfit = find_part_misfit(search, get_repeated_type(description, part.index), &part);
    } else if (place_part->kind == VALUE_TUPLE && place_part->count == part.tuple->count) {
        while (!misfit && find_next_part(table, &part)) misfit = find_part_misfit(search, place_part->fields[2 * part.index - 1], &part);
    }
    return misfit;
}

// ----------------------------------------------------------------------------------------------------------------------------- the count

static OldValues *find_old_values_of(const OldReport *report, int64_t type) {
    for (int64_t index = 0; index < report->count; index++)
        if (report->types[index].type == type) return &report->types[index];
    return NULL;
}

static void count_old_value(OldSearch *search, int64_t type) {
    OldReport *report = search->report;
    OldValues *values = find_old_values_of(report, type);
    if (!values) {
        report->types = reallocate(report->types, (report->count + 1) * sizeof *report->types);
        values = &report->types[report->count++];
        *values = (OldValues){.type = type};
    }
    values->count++;
    search->is_found = true;
}

static void count_part(OldSearch *search, const PartStep *step, int64_t type) {
    (void)step;
    count_old_value(search, type);
}

// A value in the pages has a mark, and the count sees it there. The copy of a constant goes into the list at its first place. A constant of the code has neither, so each place with it counts.
static void count_pointer(OldSearch *search, const PartStep *step, int64_t place_type, const char *place) {
    (void)step;
    const char *value = read_pointer(place);
    if (!value) return;
    bool is_copy = is_constant_copy(search, value);
    if (is_copy) add_constant_work(search, value);
    if (search->old->kinds[get_type(value)] == OLD_TYPE) {
        if (is_copy || is_value_in_pages(value)) search->is_found = true;
        else count_old_value(search, get_type(value));
    }
    int64_t misfit = find_misfit(search, place_type, value);
    if (misfit) count_old_value(search, misfit);
}

static void note_part(OldSearch *search, const PartStep *step, int64_t type) {
    (void)step, (void)type;
    search->is_found = true;
}

static void note_old_pointer(OldSearch *search, const PartStep *step, int64_t place_type, const char *place) {
    (void)step, (void)place_type;
    const char *value = read_pointer(place);
    if (value && search->old->kinds[get_type(value)] == OLD_TYPE) search->is_found = true;
}

static const WalkActions NOTE_ACTIONS = {.see_value = note_part, .see_pointer = note_old_pointer};

// Whether a value has an old value in its own memory, or an address of one. An array without an element has none.
static bool has_old_part(const OldSearch *search, const char *value) {
    OldSearch walk = {.actions = &NOTE_ACTIONS, .table = search->table, .old = search->old, .ends_early = true};
    walk_value(&walk, value);
    return walk.is_found;
}

// Whether a variable has the memory of the old program and nothing old in it, such as a value of `Box{Gone}` with only a number.
static bool is_empty_holder(const OldSearch *search, const HeldVariable *variable, bool is_found) {
    return search->old->kinds[variable->type] == OLD_HOLDER && !is_found && !holds_address(find_type_part(search->table, variable->type));
}

static void count_variable(OldSearch *search, const HeldVariable *variable) {
    search->is_found = false;
    walk_place(search, NULL, variable->type, variable->bytes);
    if (is_empty_holder(search, variable, search->is_found)) count_old_value(search, variable->type);
}

static void count_marked_value(OldSearch *search, const char *value) {
    int32_t type = get_type(value);
    if (type < 0) return;               // the block of an array: the array gives its elements
    enum OldKind kind = search->old->kinds[type];
    search->is_found = false;
    if (kind == OLD_TYPE) count_old_value(search, type);
    if (kind != KEPT_TYPE || search->looks_at_pointers || is_tuple(search->table, value)) walk_value(search, value);
    if (kind == OLD_HOLDER && !search->is_found) count_old_value(search, type);
    const TypeDescription *description = (const TypeDescription *)search->table[type];
    if (description->kind != DESCRIPTION_ARRAY) return;
    const char *block = find_block((const Array *)value, description);
    if (block) add_bit(search->used_blocks, get_mark_bit(block));
}

// A block without its array lives by a word of a stack.
static bool is_lost_old_block(const OldSearch *search, const char *value) {
    return get_type(value) < 0 && search->old->kinds[-get_type(value)] == OLD_HOLDER && !has_bit(search->used_blocks, get_mark_bit(value));
}

static void count_lost_block(OldSearch *search, const char *value) {
    if (is_lost_old_block(search, value)) count_old_value(search, -get_type(value));
}

static void see_marked_values(OldSearch *search, void (*see)(OldSearch *search, const char *value)) {
    for (int64_t page = 0; page < memory.page_count; page++)
        for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last))
            see(search, memory.region + bit * 8 + HEADER_SIZE);
}

static void see_scoped_values(OldSearch *search, const ScopedChange *changes, int64_t count, void (*see)(OldSearch *search, const ScopedChange *change)) {
    for (int64_t index = 0; index < count; index++) see(search, &changes[index]);
}

// The values that the `with`s give: those of the task that runs, and those of each other task.
static void see_all_scoped_values(OldSearch *search, void (*see)(OldSearch *search, const ScopedChange *change)) {
    const Machine *machine = get_machine(search->table);
    see_scoped_values(search, machine->scoped_values->changes, machine->scoped_values->change_count, see);
    if (machine->tasks->current != &machine->tasks->first_record) see_scoped_values(search, machine->tasks->first_record.changes, machine->tasks->first_record.change_count, see);
    for (const TaskRecord *record = machine->tasks->records; record; record = record->next)
        if (record != machine->tasks->current) see_scoped_values(search, record->changes, record->change_count, see);
}

static void count_scoped_value(OldSearch *search, const ScopedChange *change) { count_pointer(search, NULL, 0, (const char *)&change->value); }

static const WalkActions COUNT_ACTIONS = {.see_value = count_part, .see_pointer = count_pointer};

// Counts the values among the marked ones that can not stay. The marks are those of a search right before it.
static void count_old_values(OldSearch *search) {
    const OldTypes *old = search->old;
    search->actions = &COUNT_ACTIONS;
    search->looks_at_pointers = old->pair_count > 0 || search->constants->end > search->constants->memory;
    for (int64_t type = 1; type <= old->slot_count && !search->looks_at_pointers; type++)
        search->looks_at_pointers = old->kinds[type] == OLD_TYPE && search->table[type] && has_one_value(search->table, type);
    see_marked_values(search, count_marked_value);
    see_marked_values(search, count_lost_block);
    for (int64_t index = 0; index < old->variable_count; index++)
        if (old->variables[index].type) count_variable(search, &old->variables[index]);
    see_all_scoped_values(search, count_scoped_value);
    while (search->constant_count > 0) count_marked_value(search, search->constant_work[--search->constant_count]);
}

// ------------------------------------------------------------------------------------------------------------------------------ the ways

static void add_way_part(Way *way, const PartStep *step) {
    if (way->part_count == way->room) {
        way->room = 2 * way->room + 8;
        way->parts = reallocate(way->parts, way->room * sizeof *way->parts);
    }
    way->parts[way->part_count++] = (WayPart){.type = step->type, .index = step->index, .names = step->names};
}

static void skip_part(OldSearch *search, const PartStep *step, int64_t type) { (void)search, (void)step, (void)type; }

static void add_sought_steps(OldSearch *search, const PartStep *step, int64_t place_type, const char *place) {
    (void)place_type;
    if (search->is_found || place != search->sought) return;
    search->is_found = true;
    for (; step; step = step->outer) add_way_part(search->way, step);
}

static const WalkActions SEEK_ACTIONS = {.see_value = skip_part, .see_pointer = add_sought_steps};

// Adds the steps from a value, or from a variable, to a place in it. The last step comes first.
static void find_part_steps(const OldSearch *search, int64_t node, const char *place, Way *way) {
    OldSearch walk = {.actions = &SEEK_ACTIONS, .table = search->table, .old = search->old, .ends_early = true, .sought = place, .way = way};
    if (node >= 0) walk_value(&walk, search->nodes[node].value);
    else if (search->roots[-1 - node].start == START_VARIABLE) {
        const HeldVariable *variable = &search->old->variables[search->roots[-1 - node].number];
        walk_place(&walk, NULL, variable->type, variable->bytes);
    }
}

// Notes the way to an old value of a type, when its struct has fewer than `TYPE_WAY_LIMIT` ways and none that differs only in the index of an array. The steps lead from the
// value whose parts the walk sees to the old one.
static void add_way(OldSearch *search, const PartStep *step, int64_t type) {
    OldValues *values = find_old_values_of(search->report, type);
    if (!values || values->way_count == TYPE_WAY_LIMIT) return;
    uint64_t pattern = step ? step->pattern : search->pattern;
    for (int64_t index = 0; index < values->way_count; index++)
        if (values->patterns[index] == pattern) return;
    values->patterns[values->way_count] = pattern;
    Way *way = &values->ways[values->way_count++];
    *way = (Way){0};
    for (; step; step = step->outer) add_way_part(way, step);
    int64_t node = search->node;
    for (; node >= 0; node = search->nodes[node].before) {
        way->first_type = get_type(search->nodes[node].value);
        find_part_steps(search, search->nodes[node].before, search->nodes[node].place, way);
    }
    way->start = search->roots[-1 - node].start;
    way->number = search->roots[-1 - node].number;
}

static void add_node(OldSearch *search, const char *value, const char *place, uint64_t pattern) {
    if (!add_seen_value(search, value)) return;
    if (search->node_count == search->node_room) {
        size_t size = search->node_room * sizeof *search->nodes;
        search->nodes = mremap(search->nodes, size, 2 * size, MREMAP_MAYMOVE);
        if (search->nodes == MAP_FAILED) fail("cannot get memory");
        search->node_room *= 2;
    }
    search->nodes[search->node_count++] = (WayNode){.value = value, .before = search->node, .place = place, .pattern = pattern};
}

// Notes the way to a value that can not stay, and lets the walk go into the value later. `place` holds its address, or is NULL.
static void follow_value(OldSearch *search, const PartStep *step, int64_t place_type, const char *value, const char *place) {
    int64_t type = get_type(value), misfit = find_misfit(search, place_type, value);
    if (type < 0) {
        if (is_lost_old_block(search, value)) add_way(search, step, -type);
    } else {
        enum OldKind kind = search->old->kinds[type];
        if (kind == OLD_TYPE || (kind == OLD_HOLDER && find_old_values_of(search->report, type) && !has_old_part(search, value))) add_way(search, step, type);
    }
    if (misfit) add_way(search, step, misfit);
    if (is_value_in_pages(value) || is_constant_copy(search, value)) add_node(search, value, place, step ? step->pattern : search->pattern);
}

static void follow_pointer(OldSearch *search, const PartStep *step, int64_t place_type, const char *place) {
    const char *value = read_pointer(place);
    if (value) follow_value(search, step, place_type, value, place);
}

// Goes into each value that the walk did not go into yet, the nearest ones first.
static void follow_nodes(OldSearch *search) {
    for (; search->next_node < search->node_count; search->next_node++) {
        search->node = search->next_node;
        search->pattern = search->nodes[search->node].pattern;
        walk_value(search, search->nodes[search->node].value);
    }
}

// Makes a new start for ways.
static void add_root(OldSearch *search, enum WayStart start, int64_t number) {
    if (search->root_count == search->root_room) {
        search->root_room = 2 * search->root_room + 16;
        search->roots = reallocate(search->roots, search->root_room * sizeof *search->roots);
    }
    search->roots[search->root_count++] = (WayRoot){start, number};
    search->node = -search->root_count;
    search->pattern = mix_word(mix_word(0, (uint64_t)start), (uint64_t)number);
}

static void follow_variable(OldSearch *search, int64_t index) {
    const HeldVariable *variable = &search->old->variables[index];
    if (!variable->type) return;
    add_root(search, START_VARIABLE, index);
    walk_place(search, NULL, variable->type, variable->bytes);
    OldSearch walk = {.actions = &NOTE_ACTIONS, .table = search->table, .old = search->old};
    walk_place(&walk, NULL, variable->type, variable->bytes);
    if (is_empty_holder(search, variable, walk.is_found)) add_way(search, NULL, variable->type);
}

// The value that a search finds by the word at a place of a variable, or NULL. The word can be an address in the value or, with a `shift` of 1, the end of the value.
static const char *find_variable_value(const OldSearch *search, const HeldVariable *variable, int64_t place, int64_t shift) {
    return find_value(search->table, (const char *)((uintptr_t)read_pointer(variable->bytes + place) - shift));
}

// A variable without a description, and a number in a variable that a search takes for an address.
static void follow_variable_words(OldSearch *search, int64_t index) {
    const HeldVariable *variable = &search->old->variables[index];
    add_root(search, START_WORD, index);
    for (int64_t place = 0; place + 8 <= variable->size; place += 8)
        for (int64_t shift = 0; shift < 2; shift++) {
            const char *value = find_variable_value(search, variable, place, shift);
            if (value && !has_bit(search->seen, get_mark_bit(value))) follow_value(search, NULL, 0, value, NULL);
        }
}

static void follow_scoped_value(OldSearch *search, const ScopedChange *change) {
    add_root(search, START_SCOPED_VALUE, change->slot);
    if (change->value) follow_value(search, NULL, 0, change->value, NULL);
}

// The type of the function of a task, or 0 when it is gone.
static int64_t get_task_function(const Task *task) { return task && task->code ? get_type(task->code) : 0; }

static void follow_waiting_task(OldSearch *search, const Task *task) {
    add_root(search, START_TASK, get_task_function(task));
    follow_value(search, NULL, 0, (const char *)task, NULL);
}

static bool is_in_variable(const OldSearch *search, const char *value) {
    for (int64_t index = 0; index < search->old->variable_count; index++)
        for (int64_t place = 0; place + 8 <= search->old->variables[index].size; place += 8)
            for (int64_t shift = 0; shift < 2; shift++)
                if (find_variable_value(search, &search->old->variables[index], place, shift) == value) return true;
    return false;
}

// Follows the values that the words of a stack hold. The search listed them, and among those of the run also the words of the variables.
static void follow_held_values(OldSearch *search, int64_t function, int64_t first, int64_t count) {
    add_root(search, START_STACK, function);
    for (int64_t index = first; index < first + count; index++)
        if (function || !is_in_variable(search, memory.held[index])) follow_value(search, NULL, 0, memory.held[index], NULL);
}

static const WalkActions WAY_ACTIONS = {.see_value = add_way, .see_pointer = follow_pointer};

// Finds the ways to the first old values of each type in the report. A start with a name comes before the others: a value that a variable reaches gets its way from there.
static void find_ways(OldSearch *search) {
    const TaskLine *tasks = get_machine(search->table)->tasks;
    search->actions = &WAY_ACTIONS;
    search->node_room = 1 << 16;
    search->nodes = map_memory(search->node_room * sizeof *search->nodes, PROT_READ | PROT_WRITE, MAP_PRIVATE);
    for (int64_t index = 0; index < search->old->variable_count; index++) follow_variable(search, index);
    follow_nodes(search);
    see_all_scoped_values(search, follow_scoped_value);
    follow_nodes(search);
    add_root(search, START_C, 0);
    for (int64_t index = 0; index < fixed_count; index++) follow_value(search, NULL, 0, fixed_values[index].value, NULL);
    follow_nodes(search);
    for (int64_t index = 0; index < search->old->variable_count; index++) follow_variable_words(search, index);
    follow_nodes(search);
    for (const TaskRecord *record = tasks->records; record; record = record->next) follow_waiting_task(search, record->task);
    for (const Task *task = tasks->first; task; task = task->next) follow_waiting_task(search, task);
    follow_nodes(search);
    for (const TaskRecord *record = tasks->records; record; record = record->next)
        if (record->held_count > 0) follow_held_values(search, get_task_function(record->task), record->first_held, record->held_count);
    follow_held_values(search, 0, 0, memory.root_count);
    follow_nodes(search);
    munmap(search->nodes, search->node_room * sizeof *search->nodes);
    free(search->roots);
}

// ------------------------------------------------------------------------------------------------------------------- what an update calls

static uint64_t *make_bits(void) { return map_memory(memory.page_count * (PAGE_SIZE / 64) + 1, PROT_READ | PROT_WRITE, MAP_PRIVATE); }
static void free_bits(uint64_t *bits) { munmap(bits, memory.page_count * (PAGE_SIZE / 64) + 1); }

// Lets the next walk reach the copies of the constants again.
static void clear_constant_bits(OldSearch *search) {
    free(search->seen_constants);
    search->seen_constants = search->constants->memory ? allocate((search->constants->next - search->constants->memory) / 64 + 1, sizeof *search->seen_constants) : NULL;
}

static void free_constant_bits(OldSearch *search) {
    free(search->seen_constants);
    free(search->constant_work);
}

// Searches for free memory, and reports the values that can not stay. The report is empty when an update can take the program. The function also works in a run, where
// the stacks of the tasks hold values.
void find_old_values(char **table, const OldTypes *old, OldReport *report) {
    *report = (OldReport){0};
    search_memory(table, INT64_MAX);
    OldSearch search = {.table = table, .old = old, .report = report, .seen = make_bits(), .used_blocks = make_bits(), .constants = get_machine(table)->constant_values};
    clear_constant_bits(&search);
    count_old_values(&search);
    clear_constant_bits(&search);
    if (report->count > 0) find_ways(&search);
    free_bits(search.seen);
    free_bits(search.used_blocks);
    free_constant_bits(&search);
}

void free_old_report(OldReport *report) {
    for (int64_t index = 0; index < report->count; index++)
        for (int64_t way = 0; way < report->types[index].way_count; way++) free(report->types[index].ways[way].parts);
    free(report->types);
    *report = (OldReport){0};
}

// A value of `DataType` is the address of the description of a type. After an update, the type can have a new one in the table.
static void correct_type_value(char **table, char *place) {
    const char *description = read_pointer(place);
    if (!description) return;
    const char *entry = table[find_julia_part((const TypeDescription *)description)->type];
    if (entry && entry != description) memcpy(place, &entry, sizeof entry);
}

static void note_constant_pointer(OldSearch *search, const PartStep *step, int64_t place_type, const char *place) {
    (void)step, (void)place_type;
    const char *value = read_pointer(place);
    if (value && is_constant_copy(search, value)) add_constant_work(search, value);
}

static void walk_marked_value(OldSearch *search, const char *value) {
    if (get_type(value) > 0) walk_value(search, value);
}

static const WalkActions CORRECT_ACTIONS = {.see_value = skip_part, .see_pointer = note_constant_pointer, .see_type = correct_type_value};

// Gives each value of `DataType` in the marked values and in the variables, and in the copies of constants that these reach, the description that its type has now. The marks
// are those of `find_old_values`.
void correct_type_values(char **table, const OldTypes *types) {
    OldSearch search = {.actions = &CORRECT_ACTIONS, .table = table, .old = types, .constants = get_machine(table)->constant_values};
    clear_constant_bits(&search);
    see_marked_values(&search, walk_marked_value);
    for (int64_t index = 0; index < types->variable_count; index++)
        if (types->variables[index].type) walk_place(&search, NULL, types->variables[index].type, types->variables[index].bytes);
    protect_constants(search.constants->memory, search.constants->next, PROT_READ | PROT_WRITE);
    while (search.constant_count > 0) walk_value(&search, search.constant_work[--search.constant_count]);
    protect_constants(search.constants->memory, search.constants->next, PROT_READ);
    free_constant_bits(&search);
}

// No value of the last run of an instance lives by the words of the machine: the variables hold what the next run can reach.
void forget_last_run(Program *program) {
    program->table[0] = (char *)&machine;
    machine.exception = NULL;
    leave_scopes(machine.scoped_values, NULL);
    start_tasks(&machine, &(CallStack){.end = NULL});
}
