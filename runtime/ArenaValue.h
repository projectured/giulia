// How a value leaves an arena. `Machine.c` contains this file, and documentation/design/memory-with-threads.md has the rules.
//
// A write into an older value must not make this value refer to an arena that ends before it. `keep_reference` makes each such write right: it copies a small value that can not change, or
// the arena joins the memory of the older value. The end of a block copies its result, and an exception that leaves the block, into the memory around it.

// --------------------------------------------------------------------------------------------------------------------------- the join

// A test wants each kind of event soon, so a block there gets a new arena at its next check.
static bool is_memory_tested(void) { return memory.values_between_searches || memory.checks_between_searches || memory.writes_between_joins; }

// The arena `from` of the task that runs joins the memory `to`, and so does each arena between the two. No value moves: the pages keep their number until `find_memory` or the next search
// writes the new one. The blocks take the memory of their new values from `to`, until they took there as many bytes as their arena had. Then `open_arena_again` gives the innermost one a new arena.
// The loose values of a memory that joins can refer to younger arenas, so these join too.
static RARE void join_arenas(Machine *run, uint16_t from, uint16_t to) {
    const int64_t first_depth = get_depth(to);
    int64_t last_depth = get_depth(from);
    // From the first block on that has no arena inside of `to` around it, nothing changes.
    for (const Block *block = run->blocks; block && get_depth(block->innermost_arena) > first_depth;) {
        const int64_t depth = get_depth(block->memory), around = get_depth(get_innermost_arena(block->before));
        const bool joins_more = block->is_beside && depth > first_depth && depth <= last_depth && around > last_depth;
        if (joins_more) last_depth = around;
        block = joins_more ? run->blocks : block->before;
    }
    MemoryRecord *target = &memory_records[to];
    note_room(run);
    for (Block *block = run->blocks; block && get_depth(block->innermost_arena) > first_depth; block = block->before) {
        if (block->arena == COMMON_MEMORY || get_depth(block->arena) > last_depth) continue;
        MemoryRecord *record = &memory_records[block->arena];
        const int64_t size = record->since + record->live;
        if (to != COMMON_MEMORY) set_arena_counts(target, target->since + record->since, target->live + record->live);
        else if (!memory.values_between_searches) memory.since += size;
        if (to != COMMON_MEMORY && record->first_page != NO_PAGE) {
            if (target->last_page == NO_PAGE) target->first_page = record->first_page;
            else memory.pages[target->last_page].next_page = record->first_page;
            target->last_page = record->last_page;
        }
        note_joined(record, to);
        block->arena = COMMON_MEMORY;
        block->opens_at = memory.taken + (is_memory_tested() ? 0 : size > LEAST_ARENA_SIZE ? size : LEAST_ARENA_SIZE);
        memory.joined_size += size;
        memory.join_count++;
    }
    for (Block *block = run->blocks; block && block->innermost_arena != to && block->innermost_arena != COMMON_MEMORY; block = block->before) {
        block->memory = find_joined_memory(block->memory);
        block->innermost_arena = find_joined_memory(block->innermost_arena);
    }
    if (memory_records[memory.current].state == MEMORY_JOINED) {
        run->next = NULL;               // the page of the room keeps the number of the arena
        enter_memory(run, to);
    }
}

// Joins each arena that loose values can refer to with the memory of these values. After it, no value is loose.
static RARE void join_loose_blocks(Machine *run) {
    for (const Block *block; (block = find_loose_block(run));) join_arenas(run, get_innermost_arena(block->before), block->memory);
    memory.has_common_chain = false;
}

// Gives the innermost block a new arena when it needs one. It runs at a check of the code, where no value is half made.
static void open_arena_again(Machine *run) {
    if (is_arena_due(run)) open_arena(run);
}

// ------------------------------------------------------------------------------------------------------------------------- the memory of a copy
//
// No copy starts a search. So no value moves between the check of a write and the write, and while the run process looks at the values of a block.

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
            run->end = get_end_for_code(run);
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
    run->end = get_end_for_code(run);
    return value;
}

// Calls `change` for each reference of a value, also for that of an array to the block of its elements. It ends at the first false and gives it.
static bool change_places(char **table, char *value, bool (*change)(char **table, char **place, void *context), void *context) {
    const int32_t type = get_type(value);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, value);
    if (type > 0 && description->kind == DESCRIPTION_ARRAY) {
        Array *array = (Array *)value;
        char *block = find_block(array, description), *moved = block;
        if (!block) return true;
        if (!change(table, &moved, context)) return false;
        array->elements = moved + (array->elements - block);
        return true;
    }
    if (type > 0 && description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)value};
        for (char **place; (place = find_next_pointer(table, &part));)
            if (!change(table, place, context)) return false;
        return true;
    }
    if (type > 0 && !has_fields(description)) return true;
    const int64_t count = type > 0 ? 1 : description->place_count > 0 ? *(const int64_t *)value : 0;
    char *data = type > 0 ? value : value + 8;
    for (int64_t element = 0; element < count; element++, data += description->size)
        for (int64_t index = 0; index < description->place_count; index++)
            if (!change(table, (char **)(data + description->places[index]), context)) return false;
    return true;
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

static char *copy_unchanging(char **table, char *value, uint16_t to);

static bool copy_place(char **table, char **place, void *to) {
    char *const value = *place;
    *place = value ? copy_unchanging(table, value, *(const uint16_t *)to) : NULL;
    return !value || *place;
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

// Whether a block needs the chain of a memory as it is, because it knows a page of it.
static bool is_chain_used(const Machine *run, uint16_t number) {
    const Block *block = get_beside_block(run->blocks);
    while (block && !(block->memory == number && has_loose_values(block))) block = get_beside_block(block->before);
    return block != NULL;
}

// Gives the common copy of a text, or the text itself after its pages went to the common memory, or NULL without a free page.
static char *copy_text_out(char **table, char *text, int64_t size) {
    *get_flags(text) |= COPIED_BIT;
    if (memory.pages[find_page(text - HEADER_SIZE)].state == PAGE_LARGE_FIRST && !is_chain_used(get_machine(table), find_memory(text))) {
        give_text_pages(text);
        return text;
    }
    const int64_t index = mix_word(0, (uintptr_t)text) % COPIED_TEXT_COUNT;
    if (copied_texts[index].text == text) return copied_texts[index].copy;
    char *copy = allocate_without_search(table, size);
    if (!copy) return NULL;
    memcpy(copy, text - HEADER_SIZE, size);
    copied_texts[index].text = text;
    copied_texts[index].copy = copy + HEADER_SIZE;
    has_copied_texts = true;
    return copy + HEADER_SIZE;
}

// Copies a value for which `can_copy` said yes, or gives NULL without a free page. The run takes its memory from `to` now.
static RARE char *copy_unchanging(char **table, char *value, uint16_t to) {
    if (get_depth(find_memory(value)) <= get_depth(to)) return value;
    const TypeDescription *description = find_description(table, get_type(value), value);
    const int64_t size = compute_value_size(table, value, description);
    if (description->kind == DESCRIPTION_TEXT && to == COMMON_MEMORY) return copy_text_out(table, value, size);
    char *copy = allocate_without_search(table, size);
    if (!copy) return NULL;
    copy += HEADER_SIZE;
    if (description->kind == DESCRIPTION_TEXT) *get_flags(value) |= COPIED_BIT;
    memcpy(copy - HEADER_SIZE, value - HEADER_SIZE, size);
    return change_places(table, copy, copy_place, &to) ? copy : NULL;
}

// Gives what a value of the memory `to` can have in the place of `value`: the value itself or its copy.
static RARE char *keep_in_memory(char **table, uint16_t to, char *value) {
    enum { MOST_COPIED = 64 };          // of the bytes of all copies, without those of a text that goes to the common memory
    Machine *run = get_machine(table);
    const uint16_t from = find_memory(value);
    if (get_depth(from) <= get_depth(to)) return value;
    const bool must_join = memory.writes_between_joins && ++memory.writes_since_join >= memory.writes_between_joins;
    int64_t room = MOST_COPIED;
    if (!must_join && can_copy(table, value, to, &room)) {
        const uint16_t before = memory.current;
        enter_memory(run, to);
        char *copy = copy_unchanging(table, value, to);
        enter_memory(run, before);
        if (copy) return copy;
    }
    memory.writes_since_join = 0;
    join_arenas(run, from, to);
    return value;
}

// The check of a write of `value` into `owner`: gives what the write puts there.
char *keep_reference(char **table, const char *owner, char *value) { return get_machine(table)->blocks ? keep_in_memory(table, find_memory(owner), value) : value; }

// The same for the new references of a value of the memory `to`.
static bool keep_place(char **table, char **place, void *to) {
    *place = keep_in_memory(table, *(const uint16_t *)to, *place);
    return true;
}

// Writes a value of an open type into a place of `owner`, which has a type, as `write_open_value` does it. Another task never sees a reference before it is right.
static RARE void write_kept_value(char **table, int64_t type, const char *owner, char *place, char *value) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (holds_address(find_julia_part(description))) {
        write_open_value(table, type, place, keep_reference(table, owner, value));
        return;
    }
    char few_bytes[256], *bytes = description->size <= (int64_t)sizeof few_bytes ? few_bytes : reallocate(NULL, description->size);
    memcpy(bytes, place, description->size);                // a value can leave some bytes of its place as they are
    write_open_value(table, type, bytes, value);
    for (int64_t index = 0; index < description->place_count; index++) {
        char **part = (char **)(bytes + description->places[index]);
        *part = keep_reference(table, owner, *part);
    }
    memcpy(place, bytes, description->size);
    if (bytes != few_bytes) free(bytes);
}

// ---------------------------------------------------------------------------------------------------------------------------- the end of a block
//
// The copy of a result starts no search. A value that has a copy gets the type number 0, which no value has, and the address of the copy in its first 8 bytes. The list of the work of a search
// has two words for each such value: its address and these 8 bytes.

static struct { int64_t count, size, most, depth; } result_copy;

// Puts the address of the copy of a value into a place that refers to it, and makes the copy at the first time. A value of an older memory stays. It gives false when the arena must join:
// C has the address of the value, the copies have too many bytes, or no page is free.
static bool copy_out(char **table, char **place, void *unused) {
    (void)unused;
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
        is_copied = copy_out(table, &value, NULL);
    }
    for (int64_t index = 0; is_copied && index < result_copy.count; index += 2) is_copied = change_places(table, *(char **)work[index], copy_out, NULL);
    if (is_copied) {
        for (int64_t index = 0; index < place_count; index++) copy_out(table, (char **)(data + places[index]), NULL);
        return true;
    }
    for (int64_t index = 0; index < result_copy.count; index += 2) {
        char *value = work[index], *copy = *(char **)value;
        *(int64_t *)(value - HEADER_SIZE) = *(int64_t *)(copy - HEADER_SIZE);
        *(char **)value = work[index + 1];
    }
    return false;
}

// Whether a touched value lies in a memory with this depth or a younger one, or refers to one. The list has the bytes of a struct that can not change, and a word that is the address of a
// value by accident does no harm.
static bool names_younger_value(const TouchedValue *entry, int64_t depth) {
    if (!entry->size) return get_depth(find_memory(entry->value)) >= depth;
    for (int64_t place = 0; place + 8 <= entry->size; place += 8)
        if (get_depth(find_memory(*(char *const *)(entry->value + place))) >= depth) return true;
    return false;
}

// Whether a value of the arena of the innermost block waits for the check of its condition. Only the entries since the start of the block can name one.
static bool has_touched_value(const Machine *run, const Block *block) {
    for (const TouchedValue *entry = run->touched_values->list.newest; entry->number > block->first_touch; entry = entry->before)
        if (entry->condition && names_younger_value(entry, get_depth(block->arena))) return true;
    return false;
}

static bool has_fixed_value(int64_t depth) {
    for (int64_t index = 0; index < fixed_count; index++)
        if (get_depth(find_memory(fixed_values[index].value)) >= depth) return true;
    return false;
}

// The end of a `make_beside`: makes each reference of its new values right. A value that a copy adds to the memory meanwhile has only right ones, and it stands behind the others. A page
// that a search left has no loose value, but dead ones with old references.
static void check_loose_values(char **table) {
    Machine *run = get_machine(table);
    const Block *block = run->blocks;
    uint16_t to = block->memory;
    enter_memory(run, to);
    int64_t used = block->first_used, page = block->first_page;
    if (page == NO_PAGE) used = 0, page = block->last_page == NO_PAGE ? memory_records[to].first_page : memory.pages[block->last_page].next_page;
    while (page != NO_PAGE && has_loose_values(block)) {
        const Page *entry = &memory.pages[page];
        char *const start = get_page_start(page);
        if (entry->is_new && entry->state == PAGE_LARGE_FIRST) {
            change_places(table, start + HEADER_SIZE, keep_place, &to);
        } else if (entry->is_new && entry->state == PAGE_SMALL) {
            for (char *place = start + used; place < (page == memory.room_page && run->next ? run->next : start + entry->used) && has_loose_values(block);) {
                change_places(table, place + HEADER_SIZE, keep_place, &to);
                place += get_value_size(table, place + HEADER_SIZE);
            }
        }
        page = page == block->first_page ? block->last_page == NO_PAGE ? memory_records[to].first_page : memory.pages[block->last_page].next_page : memory.pages[page].next_page;
        used = 0;
    }
}

// The end of the innermost block. `data` is its result, with the references at `places`, or the address of an exception that leaves the block. The values that it reaches go into the memory around
// the block, and the others are free.
static void end_innermost_block(char **table, char *data, const int64_t *places, int64_t place_count) {
    Machine *run = get_machine(table);
    Block *block = run->blocks;
    if (has_loose_values(block)) check_loose_values(table);
    if (block->arena == COMMON_MEMORY) {
        drop_block(run);
        return;
    }
    const uint16_t arena = block->arena;
    const int64_t depth = get_depth(arena);
    forget_copied_texts();
    bool must_join = has_touched_value(run, block) || has_fixed_value(depth), has_reference = false;
    for (int64_t index = 0; index < place_count; index++) has_reference |= get_depth(find_memory(*(char **)(data + places[index]))) >= depth;
    if (has_reference && !must_join) {
        enter_memory(run, get_block_memory(block->before));
        must_join = !copy_result(table, data, places, place_count, &memory_records[arena]);
    }
    if (must_join) {
        join_arenas(run, arena, get_innermost_arena(block->before));
        drop_block(run);
        return;
    }
    if (get_depth(find_memory(run->exception)) >= depth) run->exception = NULL;
    free_arena(run);
}

// The same for the code. `type` is the number of the type of the result, `END_ADDRESS` or `END_PLAIN`.
static void end_block(char **table, char *data, int64_t type) {
    static const int64_t place = 0;
    if (!get_machine(table)->blocks) return;                // a run without pages
    const TypeDescription *description = type > 0 ? (const TypeDescription *)table[type] : NULL;
    end_innermost_block(table, data, description ? description->places : &place, description ? description->place_count : type == END_ADDRESS);
}

// Whether the exception of the last fault names a value of a memory with this depth or a younger one. The `catch` makes this exception from the words of the fault, and a word that is the
// address of a value by accident does no harm.
static RARE bool has_thrown_value(const Machine *run, int64_t depth) {
    if (get_depth(find_memory((const char *)thrown.first)) >= depth || get_depth(find_memory((const char *)thrown.second)) >= depth) return true;
    if (thrown.kind == FAULT_MAINTAINS && is_listed_value(&run->touched_values->list, (const char *)thrown.second)) return names_younger_value((const TouchedValue *)thrown.second - 1, depth);
    for (int64_t index = 0; thrown.kind == FAULT_METHOD && index < refused_call.count; index++)
        if (get_depth(find_memory(refused_call.values[index])) >= depth) return true;
    return false;
}

// Ends each block that an exception leaves. The machine has the exception, or NULL for that of a fault.
static RARE void leave_blocks(char **table, const Handler *handler) {
    static const int64_t place = 0;
    Machine *run = get_machine(table);
    while (run->blocks && is_left(run->blocks->frame, handler)) {
        const uint16_t arena = run->blocks->arena;
        if (arena != COMMON_MEMORY && !run->exception && has_thrown_value(run, get_depth(arena))) join_arenas(run, arena, get_innermost_arena(run->blocks->before));
        end_innermost_block(table, (char *)&run->exception, &place, run->exception != NULL);
    }
    // The exception can come from a function that let another memory take the new values.
    enter_memory(run, get_block_memory(run->blocks));
}

// The task that runs next takes its new values into the memory of its innermost block. A task that waits has no loose values, because the next search can start in another task.
void switch_blocks(Machine *run, Block *blocks) {
    if (!run->blocks && !blocks) return;
    forget_copied_texts();
    join_loose_blocks(run);
    run->blocks = blocks;
    run->page_memories = blocks ? memory.page_memories : NULL;
    enter_memory(run, get_block_memory(blocks));
}

// The arenas of a task that nothing can wake join the common memory during a search of it. So the search frees their pages, but for those with a value whose address is fixed.
void leave_lost_blocks(Block *blocks) {
    for (Block *block = blocks, *before; block; block = before) {
        before = block->before;
        if (block->arena != COMMON_MEMORY) {
            MemoryRecord *record = &memory_records[block->arena];
            note_joined(record, COMMON_MEMORY);
        }
        block->before = memory.free_block;
        memory.free_block = block;
    }
}

// The run ended in a task, and its function never goes on. The arenas of this task join the common memory, so the next search frees their values. The blocks of the other tasks stay open.
// An open block of a frame that is gone would take the values of the functions of `atexit`, and the first `catch` there would free them with the block.
void leave_ended_blocks(Machine *run, Block *blocks) {
    if (!blocks) return;
    if (run->blocks == blocks) switch_blocks(run, NULL);
    for (const Block *block = blocks; block; block = block->before)
        if (block->arena != COMMON_MEMORY) memory.since += memory_records[block->arena].since + memory_records[block->arena].live;
    leave_lost_blocks(blocks);
}

// Each open arena joins the common memory, because its run ended: nothing knows any more which blocks were open. The next search frees the values.
static RARE void close_arenas(Machine *run) {
    run->blocks = memory.free_block = NULL;
    run->page_memories = NULL;
    memory.block_room = memory.next_look = 0;
    memory.has_common_chain = false;
    if (memory.record_count == 0) return;
    close_room(run);
    for (int64_t number = 1; number <= memory.record_count; number++) {
        MemoryRecord *record = &memory_records[number];
        if (record->state != MEMORY_OPEN) continue;
        memory.since += record->since + record->live;
        note_joined(record, COMMON_MEMORY);
    }
    if (memory.current != COMMON_MEMORY) enter_memory(run, COMMON_MEMORY);
}

// `search_arena()`: a search of the innermost arena, unless a value outside of it can refer to its values.
static void search_innermost_arena(char **table) {
    const Block *block = get_machine(table)->blocks;
    while (block && block->arena == COMMON_MEMORY && !has_loose_values(block)) block = block->before;
    if (block && block->arena != COMMON_MEMORY) search_from(table, block->arena, INT64_MAX);
}

// `set_search_limit!(size)`: a search of the common memory starts when the run took so many bytes since the last one, or with 0 when the run process decides.
static void set_search_limit(char **table, int64_t size) {
    if (size < 0) stop(table, FAULT_ARGUMENT, ARGUMENT_COUNT, 0);
    if (!has_pages(get_machine(table)) || memory.values_between_searches) return;
    memory.given_limit = size;
    memory.limit = size > 0 ? size : compute_search_size(memory.live_size);
}

// A task, and what one task gives to another one, lies in the common memory.
uint16_t enter_common_memory(char **table) {
    Machine *run = get_machine(table);
    return run->blocks ? enter_memory_of(run, NULL) : COMMON_MEMORY;
}

void leave_common_memory(char **table, uint16_t before) {
    Machine *run = get_machine(table);
    if (run->blocks) leave_memory(run, before);
}
