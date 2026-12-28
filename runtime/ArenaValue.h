// How a value leaves an arena. `Machine.c` contains this file, and documentation/design/memory-with-threads.md has the rules.
//
// A write into an older value must not make this value refer to an arena that ends before it. `keep_reference` makes each such write right: it copies a small value that can not change, or
// the arena joins the memory of the older value. The end of a block copies its result, and an exception that leaves the block, into the memory around it.

// --------------------------------------------------------------------------------------------------------------------------- the join

// A test wants each kind of event soon, so a block there gets a new arena at its next check.
static bool is_memory_tested(void) { return memory.values_between_searches || memory.checks_between_searches || memory.writes_between_joins; }

// The arena `from` of the task that runs joins the memory `to`, and so does each arena between the two. No value moves: the pages keep their number until `find_memory` or the next search
// writes the new one. The blocks take the memory of their new values from `to`, until they took there as many bytes as their arena had. Then `open_arena_again` gives the innermost one a new arena.
static RARE void join_arenas(Machine *run, uint16_t from, uint16_t to) {
    static const int64_t LEAST_SIZE = (int64_t)1 << 20;
    const int64_t last_depth = get_depth(from), first_depth = get_depth(to);
    MemoryRecord *target = &memory_records[to];
    note_room(run);
    for (Block *block = run->blocks; block; block = block->before) {
        if (block->arena == COMMON_MEMORY || get_depth(block->arena) > last_depth || get_depth(block->arena) <= first_depth) continue;
        MemoryRecord *record = &memory_records[block->arena];
        const int64_t size = record->since + record->live;
        if (to != COMMON_MEMORY) set_arena_counts(target, target->since + record->since, target->live + record->live);
        else if (!memory.values_between_searches) memory.since += size;
        if (to != COMMON_MEMORY && record->first_page != NO_PAGE) {
            if (target->last_page == NO_PAGE) target->first_page = record->first_page;
            else memory.pages[target->last_page].next_page = record->first_page;
            target->last_page = record->last_page;
        }
        set_arena_counts(record, 0, 0);
        record->next = NULL;
        record->state = MEMORY_JOINED;
        record->joined = to;
        block->arena = COMMON_MEMORY;
        block->opens_at = memory.taken + (is_memory_tested() ? 0 : size > LEAST_SIZE ? size : LEAST_SIZE);
        memory.joined_size += size;
        memory.join_count++;
    }
    for (Block *block = run->blocks; block; block = block->before) block->memory = find_joined_memory(block->memory);
    if (memory_records[memory.current].state == MEMORY_JOINED) {
        run->next = NULL;               // the page of the room keeps the number of the arena
        enter_memory(run, to);
    }
}

// Gives the innermost block a new arena when it needs one. It runs at a check of the code, where no value is half made.
static void open_arena_again(Machine *run) {
    if (is_arena_due(run)) open_arena(run);
}

// ---------------------------------------------------------------------------------------------------------------------- the check of a write

// The common copies of the last texts that a write copied out of an arena, so that a loop that writes the same text again makes one copy. A search and the end of a block empty the list,
// because then the address of a text can become that of another one.
enum { COPIED_TEXT_COUNT = 64 };
static struct { const char *text; char *copy; } copied_texts[COPIED_TEXT_COUNT];
static bool has_copied_texts;

static void forget_copied_texts(void) {
    if (has_copied_texts) memset(copied_texts, 0, sizeof copied_texts);
    has_copied_texts = false;
}

static bool can_never_change(const TypeDescription *description) {
    return description->kind == DESCRIPTION_TEXT || description->kind == DESCRIPTION_TUPLE || (description->kind == DESCRIPTION_STRUCT && find_identity(description)[0] == IDENTITY_CONTENTS);
}

// Whether a write can copy a value into the memory `to`: the value and each value of a younger memory that it reaches can not change, C has the address of none of them, and `room`, the
// number of the bytes that the copies can still have, is enough. A long text needs no room when it goes to the common memory, because its pages change their memory.
static RARE bool can_copy(char **table, char *value, uint16_t to, int64_t *room) {
    if (get_depth(find_memory(value)) <= get_depth(to)) return true;
    const int32_t type = get_type(value);
    if (type < 0 || *get_flags(value) & C_ADDRESS_BIT) return false;
    const TypeDescription *description = find_description(table, type, value);
    if (!can_never_change(description)) return false;
    if (description->kind == DESCRIPTION_TEXT && to == COMMON_MEMORY) return true;
    *room -= compute_value_size(table, value, description) - HEADER_SIZE;
    if (*room < 0) return false;
    if (description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)value};
        for (char **place; (place = find_next_pointer(table, &part));)
            if (*place && !can_copy(table, *place, to, room)) return false;
        return true;
    }
    for (int64_t index = 0; description->kind == DESCRIPTION_STRUCT && index < description->place_count; index++) {
        char *part = *(char *const *)(value + description->places[index]);
        if (part && !can_copy(table, part, to, room)) return false;
    }
    return true;
}

// The pages of a text with pages of its own go to the common memory, and nothing is copied. The chain has only the way from its start to its end, so the walk looks for the page before the text.
static RARE void give_text_pages(char *text) {
    const int64_t first = find_page(text - HEADER_SIZE), last = first + (memory.pages[first].used + PAGE_SIZE - 1) / PAGE_SIZE - 1, size = (last - first + 1) * PAGE_SIZE;
    MemoryRecord *record = &memory_records[find_memory(text)];
    int64_t before = NO_PAGE;
    for (int64_t page = record->first_page; page != first; page = memory.pages[page].next_page) before = page;
    if (before == NO_PAGE) record->first_page = memory.pages[last].next_page;
    else memory.pages[before].next_page = memory.pages[last].next_page;
    if (record->last_page == last) record->last_page = (int32_t)before;
    for (int64_t page = first; page <= last; page++) memory.page_memories[page] = COMMON_MEMORY;
    if (memory.values_between_searches) return;
    if (record->since >= size) set_arena_counts(record, record->since - size, record->live);
    else set_arena_counts(record, 0, record->live + record->since > size ? record->live + record->since - size : 0);
    memory.since += size;
}

static char *copy_unchanging(char **table, char *value, uint16_t to);

// Gives the common copy of a text, or the text itself after its pages went to the common memory.
static char *copy_text_out(char **table, char *text, int64_t size) {
    *get_flags(text) |= COPIED_BIT;
    if (memory.pages[find_page(text - HEADER_SIZE)].state == PAGE_LARGE_FIRST) {
        give_text_pages(text);
        return text;
    }
    const int64_t index = mix_word(0, (uintptr_t)text) % COPIED_TEXT_COUNT;
    if (copied_texts[index].text == text) return copied_texts[index].copy;
    char *copy = (char *)allocate_memory(table, size) + HEADER_SIZE;            // a search here empties the list
    memcpy(copy - HEADER_SIZE, text - HEADER_SIZE, size);
    copied_texts[index].text = text;
    copied_texts[index].copy = copy;
    has_copied_texts = true;
    return copy;
}

// Copies a value for which `can_copy` said yes. The run takes its memory from `to` now. The addresses of the values that wait for their copy lie on the stack, so a search does not move them.
static RARE char *copy_unchanging(char **table, char *value, uint16_t to) {
    if (get_depth(find_memory(value)) <= get_depth(to)) return value;
    const TypeDescription *description = find_description(table, get_type(value), value);
    const int64_t size = compute_value_size(table, value, description);
    if (description->kind == DESCRIPTION_TEXT && to == COMMON_MEMORY) return copy_text_out(table, value, size);
    char *copy = (char *)allocate_memory(table, size) + HEADER_SIZE;
    memcpy(copy - HEADER_SIZE, value - HEADER_SIZE, size);
    if (description->kind == DESCRIPTION_TEXT) {
        *get_flags(value) |= COPIED_BIT;
        *get_flags(copy) |= COPIED_BIT;
    } else if (description->kind == DESCRIPTION_TUPLE) {
        // No reference of the copy leads into the arena while a search can start.
        TuplePart part = {.tuple = (const Tuple *)copy}, other = {.tuple = (const Tuple *)value};
        for (char **place; (place = find_next_pointer(table, &part));) *place = NULL;
        for (char **place; (place = find_next_pointer(table, &other));)
            if (*place) *(char **)(copy + ((char *)place - value)) = copy_unchanging(table, *place, to);
    } else {
        for (int64_t index = 0; index < description->place_count; index++) *(char **)(copy + description->places[index]) = NULL;
        for (int64_t index = 0; index < description->place_count; index++) {
            char *part = *(char *const *)(value + description->places[index]);
            if (part) *(char **)(copy + description->places[index]) = copy_unchanging(table, part, to);
        }
    }
    return copy;
}

// Gives what a value of the memory `to` can have in the place of `value`: the value itself or its copy. `room` is the most bytes of the copies.
static RARE char *keep_in_memory(char **table, uint16_t to, char *value, int64_t room) {
    Machine *run = get_machine(table);
    const uint16_t from = find_memory(value);
    if (get_depth(from) <= get_depth(to)) return value;
    const bool must_join = memory.writes_between_joins && ++memory.writes_since_join >= memory.writes_between_joins;
    if (must_join || !can_copy(table, value, to, &room)) {
        memory.writes_since_join = 0;
        join_arenas(run, from, to);
        return value;
    }
    const uint16_t before = memory.current;
    enter_memory(run, to);
    char *copy = copy_unchanging(table, value, to);
    enter_memory(run, find_joined_memory(before));
    return copy;
}

// The check of a write of `value` into `owner`: gives what the write puts there.
static char *keep_reference(char **table, const char *owner, char *value) {
    enum { MOST_COPIED = 64 };
    return keep_in_memory(table, find_memory(owner), value, MOST_COPIED);
}

// ---------------------------------------------------------------------------------------------------------------------------- the end of a block
//
// The copy of a result starts no search. A value that has a copy gets the type number 0, which no value has, and the address of the copy in its first 8 bytes. The list of the work of a search
// has two words for each such value: its address and these 8 bytes.

static struct { int64_t count, size, most, depth; } result_copy;

// Gives memory in the room of the machine without a search, or NULL without a free page.
static char *allocate_without_search(char **table, int64_t size) {
    Machine *run = get_machine(table);
    if (!run->next || size > memory.room_end - run->next) {
        const int64_t count = size > LARGE_SIZE ? (size + PAGE_SIZE - 1) / PAGE_SIZE : 1;
        int64_t page;
        if (count == 1 && memory.ended_page != NO_PAGE) {
            page = take_ended_page();
        } else {
            free_ended_pages();
            bool has_memory;
            page = find_new_pages(count, &has_memory);
            if (page < 0 || !has_memory) return NULL;
        }
        if (size > LARGE_SIZE) {
            claim_pages(page, count, PAGE_LARGE_FIRST);
            memory.pages[page].used = size;
            memory.taken += size;
            return get_page_start(page);
        }
        close_room(run);
        claim_pages(page, 1, PAGE_SMALL);
        memory.room_page = page;
        run->next = get_page_start(page);
        memory.room_end = run->next + PAGE_SIZE;
    }
    char *value = run->next;
    run->next += size;
    run->end = memory.values_between_searches ? run->next : memory.room_end;
    return value;
}

// Puts the address of the copy of a value into a place that refers to it, and makes the copy at the first time. A value of an older memory stays. It gives false when the arena must join:
// C has the address of the value, the copies have too many bytes, or no page is free.
static bool copy_out(char **table, char **place) {
    char *value = *place;
    if (get_depth(find_memory(value)) < result_copy.depth) return true;
    const int32_t type = get_type(value);
    if (type == 0) {
        *place = *(char **)value;
        return true;
    }
    if (type > 0 && *get_flags(value) & C_ADDRESS_BIT) return false;
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, value);
    const int64_t size = compute_value_size(table, value, description);
    result_copy.size += size;
    if (size < HEADER_SIZE + 8 || result_copy.size > result_copy.most) return false;
    char *copy = allocate_without_search(table, size);
    if (!copy) return false;
    copy += HEADER_SIZE;
    if (type > 0 && description->kind == DESCRIPTION_TEXT) *get_flags(value) |= COPIED_BIT;
    memcpy(copy - HEADER_SIZE, value - HEADER_SIZE, size);
    search_threads[0].work[result_copy.count++] = value;
    search_threads[0].work[result_copy.count++] = *(char **)value;
    *(int64_t *)(value - HEADER_SIZE) = 0;
    *(char **)value = copy;
    *place = copy;
    return true;
}

static bool copy_out_places(char **table, char *data, const TypeDescription *description) {
    for (int64_t index = 0; index < description->place_count; index++)
        if (!copy_out(table, (char **)(data + description->places[index]))) return false;
    return true;
}

// Copies what the copy of a value refers to.
static bool copy_out_parts(char **table, char *copy) {
    const int32_t type = get_type(copy);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, copy);
    if (type < 0) {
        const int64_t count = description->place_count > 0 ? *(const int64_t *)copy : 0;
        for (int64_t element = 0; element < count; element++)
            if (!copy_out_places(table, copy + 8 + element * description->size, description)) return false;
        return true;
    }
    if (has_fields(description)) return copy_out_places(table, copy, description);
    if (description->kind == DESCRIPTION_ARRAY) {
        Array *array = (Array *)copy;
        char *block = find_block(array, description), *moved = block;
        if (!block) return true;
        if (!copy_out(table, &moved)) return false;
        array->elements = moved + (array->elements - block);
    } else if (description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)copy};
        for (char **place; (place = find_next_pointer(table, &part));)
            if (!copy_out(table, place)) return false;
    }
    return true;
}

// Copies the values that the places of `data` reach out of an arena into the memory of the machine. When they can not be copied, it changes nothing and gives false.
static __attribute__((noinline)) bool copy_result(char **table, char *data, const int64_t *places, int64_t place_count, const MemoryRecord *arena) {
    // A copy that needs more than a half of the arena would have the memory of a large result two times for some time.
    static const int64_t SMALL_RESULT = 64 << 10;
    const int64_t half = (arena->since + arena->live) / 2;
    char **work = search_threads[0].work;
    result_copy.count = result_copy.size = 0;
    result_copy.most = half > SMALL_RESULT ? half : SMALL_RESULT;
    result_copy.depth = arena->depth;
    bool is_copied = true;
    for (int64_t index = 0; is_copied && index < place_count; index++) {
        char *value = *(char **)(data + places[index]);
        is_copied = copy_out(table, &value);
    }
    for (int64_t index = 0; is_copied && index < result_copy.count; index += 2) is_copied = copy_out_parts(table, *(char **)work[index]);
    if (is_copied) {
        for (int64_t index = 0; index < place_count; index++) copy_out(table, (char **)(data + places[index]));
        return true;
    }
    for (int64_t index = 0; index < result_copy.count; index += 2) {
        char *value = work[index], *copy = *(char **)value;
        *(int64_t *)(value - HEADER_SIZE) = *(int64_t *)(copy - HEADER_SIZE);
        *(char **)value = work[index + 1];
    }
    return false;
}

// Whether a value of the arena of the innermost block waits for the check of its condition. Only the entries since the start of the block can name one.
static bool has_touched_value(const Machine *run, const Block *block) {
    const int64_t depth = get_depth(block->arena);
    for (const TouchedValue *entry = run->touched_values->list.newest; entry->number > block->first_touch; entry = entry->before) {
        if (!entry->condition) continue;
        if (!entry->size && get_depth(find_memory(entry->value)) >= depth) return true;
        for (int64_t place = 0; place + 8 <= entry->size; place += 8)
            if (get_depth(find_memory(*(char *const *)(entry->value + place))) >= depth) return true;
    }
    return false;
}

static bool has_fixed_value(int64_t depth) {
    for (int64_t index = 0; index < fixed_count; index++)
        if (get_depth(find_memory(fixed_values[index].value)) >= depth) return true;
    return false;
}

// The end of the innermost block. `data` is its result, with the references at `places`, or the address of an exception that leaves the block. The values that it reaches go into the memory around
// the block, and the others are free.
static __attribute__((noinline)) void end_block(char **table, char *data, const int64_t *places, int64_t place_count) {
    Machine *run = get_machine(table);
    Block *block = run->blocks;
    if (block->arena == COMMON_MEMORY) {
        drop_block(run);
        return;
    }
    const uint16_t arena = block->arena, around = find_innermost_arena(block->before);
    const int64_t depth = get_depth(arena);
    forget_copied_texts();
    bool must_join = has_touched_value(run, block) || has_fixed_value(depth), has_reference = false;
    for (int64_t index = 0; index < place_count; index++) has_reference |= get_depth(find_memory(*(char **)(data + places[index]))) >= depth;
    if (has_reference && !must_join) {
        enter_memory(run, around);
        must_join = !copy_result(table, data, places, place_count, &memory_records[arena]);
    }
    if (must_join) {
        join_arenas(run, arena, around);
        drop_block(run);
        return;
    }
    if (get_depth(find_memory(run->exception)) >= depth) run->exception = NULL;
    free_arena(run);
}

// Whether the exception of the last fault names a value of a memory with this depth or a younger one. The `catch` makes this exception from the words of the fault, and a word that is the
// address of a value by accident does no harm.
static RARE bool has_thrown_value(int64_t depth) {
    if (get_depth(find_memory((const char *)thrown.first)) >= depth || get_depth(find_memory((const char *)thrown.second)) >= depth) return true;
    for (int64_t index = 0; thrown.kind == FAULT_METHOD && index < refused_call.count; index++)
        if (get_depth(find_memory(refused_call.values[index])) >= depth) return true;
    return false;
}

// Ends each block that an exception leaves. The machine has the exception, or NULL for that of a fault.
static RARE void leave_blocks(char **table, const Handler *handler) {
    static const int64_t place = 0;
    Machine *run = get_machine(table);
    while (run->blocks && is_left(run->blocks, handler)) {
        const uint16_t arena = run->blocks->arena;
        if (arena != COMMON_MEMORY && !run->exception && has_thrown_value(get_depth(arena))) join_arenas(run, arena, find_innermost_arena(run->blocks->before));
        end_block(table, (char *)&run->exception, &place, run->exception != NULL);
    }
    // The exception can come from a function that let another memory take the new values.
    if (has_pages(run)) enter_memory(run, run->blocks ? run->blocks->memory : COMMON_MEMORY);
}

// The task that runs next takes its new values into the memory of its innermost block.
void switch_blocks(Machine *run, Block *blocks) {
    if (!run->blocks && !blocks) return;
    forget_copied_texts();
    run->blocks = blocks;
    if (has_pages(run)) enter_memory(run, blocks ? blocks->memory : COMMON_MEMORY);
}

// The arenas of a task that nothing can wake join the common memory during a search of it. So the search frees their pages, but for those with a value whose address is fixed.
void leave_lost_blocks(const Block *blocks) {
    for (const Block *block = blocks; block; block = block->before) {
        if (block->arena == COMMON_MEMORY) continue;
        MemoryRecord *record = &memory_records[block->arena];
        set_arena_counts(record, 0, 0);
        record->state = MEMORY_JOINED;
        record->joined = COMMON_MEMORY;
    }
}

// Each open arena joins the common memory, because its run ended: nothing knows any more which blocks were open. The next search frees the values.
static RARE void close_arenas(Machine *run) {
    run->blocks = NULL;
    if (memory.record_count == 0) return;
    close_room(run);
    for (int64_t number = 1; number <= memory.record_count; number++) {
        MemoryRecord *record = &memory_records[number];
        if (record->state != MEMORY_OPEN) continue;
        memory.since += record->since + record->live;
        set_arena_counts(record, 0, 0);
        record->next = NULL;
        record->state = MEMORY_JOINED;
        record->joined = COMMON_MEMORY;
    }
    if (memory.current != COMMON_MEMORY) enter_memory(run, COMMON_MEMORY);
}
