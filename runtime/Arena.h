// The memories of a run: the common memory and the open arenas. `Machine.c` contains this file, and documentation/design/memory-with-threads.md has the rules.
//
// `run_in_arena` gives its block a memory of its own, an arena. The new values of the block lie in the pages of the arena, and the end of the block frees all of
// them without a look at them. An older value never refers to a value of a younger arena, so a search can cover one arena and those inside it alone.
//
// Each page names its memory in `memory.page_memories`. The pages of an arena also form a chain, so the end of a block hangs all of them into the chain of the ended pages
// with one write. The next page that the run needs comes from there. `free_ended_pages` makes the rest free before something looks at all pages. The common memory
// has no chain, because its search covers all pages.
//
// The arenas of a task lie in the order of its blocks: a later block has the younger arena, and the search of an arena covers the younger ones too. `depth` is this
// order. No value of another task leads into the arena of a task, so the depths of two tasks are never compared.

// How many bytes an arena takes at least before a search of it starts, and before a block whose arena joined gets a new one.
static const int64_t LEAST_ARENA_SIZE = (int64_t)1 << 20;
enum { BLOCK_ROOM = 1 << 20 };

// The memory where the pages of a memory belong now: itself, or the one that it joined.
static uint16_t find_joined_memory(uint16_t number) {
    while (memory_records[number].state == MEMORY_JOINED) number = memory_records[number].joined;
    return number;
}

// The number of the memory of a value, which is that of the common memory for a value outside of the pages. After a join, it writes the new number of the page.
static uint16_t find_memory(const char *value) {
    if (!is_value_in_pages(value)) return COMMON_MEMORY;
    uint16_t *number = &memory.page_memories[find_page(value - HEADER_SIZE)];
    if (*number != COMMON_MEMORY && memory_records[*number].state == MEMORY_JOINED) *number = find_joined_memory(*number);
    return *number;
}

static int64_t get_depth(uint16_t number) { return memory_records[number].depth; }

// Writes the counts of an arena. Only the arenas without a limit of their own share one limit, so only these count in the sums.
static __attribute__((noinline)) void set_arena_counts(MemoryRecord *record, int64_t since, int64_t live) {
    if (record->limit == 0) {
        memory.arena_since += since - record->since;
        memory.arena_live += live - record->live;
    }
    record->since = since;
    record->live = live;
}

// ---------------------------------------------------------------------------------------------------------------------------- the room
//
// The machine has the room of the memory that takes the new values. Each other memory keeps its room in its record.

// Writes into the page of the room how many bytes of it hold values.
static void note_room(const Machine *run) {
    if (!run->next) return;
    Page *entry = &memory.pages[memory.room_page];
    const int64_t used = run->next - get_page_start(memory.room_page);
    memory.taken += used - entry->used;
    entry->used = used;
}

static void close_room(Machine *run) {
    note_room(run);
    run->next = run->end = memory.room_end = NULL;
}

// The end of the room for the code after C code changed the room. A setting of the tests counts each value, and a profile of the memory takes its samples in the machine, so then the code calls the
// machine for the next value.
static char *get_end_for_code(const Machine *run) { return memory.values_between_searches || follow_taken_bytes ? run->next : memory.room_end; }

// Lets another memory take the new values from now on.
static __attribute__((noinline)) void enter_memory(Machine *run, uint16_t number) {
    if (number == memory.current) return;
    note_room(run);
    memory_records[memory.current].next = run->next;
    memory_records[memory.current].room_page = memory.room_page;
    MemoryRecord *record = &memory_records[number];
    memory.current = number;
    memory.room_page = record->room_page;
    memory.room_end = record->next ? get_page_start(memory.room_page) + PAGE_SIZE : NULL;
    run->next = record->next;
    run->end = get_end_for_code(run);
    record->next = NULL;
}

// The memory that takes the new values of a block, and without a block the common memory.
static uint16_t get_block_memory(const Block *block) { return block ? block->memory : COMMON_MEMORY; }

// Lets the memory of a value take the new values, and gives the number of the memory before for `leave_memory`.
static RARE uint16_t enter_memory_of(Machine *run, const void *value) {
    const uint16_t before = memory.current;
    if (has_pages(run)) enter_memory(run, find_memory(value));
    return before;
}

// A search since `enter_memory_of` can have joined the arena before and released its record. Then the memory of the innermost block takes the new values.
static RARE void leave_memory(Machine *run, uint16_t before) {
    if (!has_pages(run)) return;
    const bool is_released = before != COMMON_MEMORY && memory_records[before].state == MEMORY_FREE;
    enter_memory(run, is_released ? get_block_memory(run->blocks) : find_joined_memory(before));
}

// --------------------------------------------------------------------------------------------------------------------------- the pages

// Adds `count` pages in a row to the end of the chain of an arena.
static __attribute__((noinline)) void add_to_chain(MemoryRecord *record, int64_t first, int64_t count) {
    for (int64_t page = first; page < first + count - 1; page++) memory.pages[page].next_page = (int32_t)page + 1;
    memory.pages[first + count - 1].next_page = NO_PAGE;
    if (record->last_page == NO_PAGE) record->first_page = (int32_t)first;
    else memory.pages[record->last_page].next_page = (int32_t)first;
    record->last_page = (int32_t)(first + count - 1);
}

// Frees a page: its marks are clear, and the next use clears its bytes.
static void free_page(int64_t page) {
    if (memory.is_checked) memset(get_page_start(page), FREE_PATTERN, PAGE_SIZE);
    memset(&memory.marks[page * (PAGE_SIZE / 512)], 0, PAGE_SIZE / 64);
    memory.pages[page] = (Page){.is_dirty = true, .is_searched = memory.searched_pages != NULL};
}

// Makes the pages free that the ended blocks left behind. Each walk over all pages needs it before.
static void free_ended_pages(void) {
    for (int64_t page = memory.ended_page, next; page != NO_PAGE; page = next) {
        next = memory.pages[page].next_page;
        free_page(page);
        if (page < memory.free_page) memory.free_page = page;
    }
    memory.ended_page = NO_PAGE;
}

// Takes the first of the ended pages, with all its bytes 0. The end of a short block left most of the page without values, so only the bytes of its values need the work.
static int64_t take_ended_page(void) {
    const int64_t page = memory.ended_page;
    const Page *entry = &memory.pages[page];
    memory.ended_page = entry->next_page;
    memset(get_page_start(page), 0, entry->state == PAGE_SMALL && !memory.is_checked ? entry->used : PAGE_SIZE);
    if (!entry->is_new) memset(&memory.marks[page * (PAGE_SIZE / 512)], 0, PAGE_SIZE / 64);
    memory.pages[page] = (Page){0};
    return page;
}

// The memory that takes the new values gets `count` pages from `first` on, which are clear from now on.
static void claim_pages(int64_t first, int64_t count, enum PageState state) {
    for (int64_t page = first; page < first + count; page++) {
        if (memory.pages[page].is_dirty) memset(get_page_start(page), 0, PAGE_SIZE);
        memory.pages[page] = page == first ? (Page){.state = state, .is_new = true, .is_dirty = true} : (Page){.used = first, .state = PAGE_LARGE_REST, .is_new = true, .is_dirty = true};
    }
    if (first + count > memory.page_count) memory.page_count = first + count;
    if (memory.page_count > memory.dirty_count) memory.dirty_count = memory.page_count;
    // Without an arena until now, each page has the number of the common memory.
    if (memory.record_count > 0)
        for (int64_t page = first; page < first + count; page++) memory.page_memories[page] = memory.current;
    if (memory.current != COMMON_MEMORY) {
        MemoryRecord *record = &memory_records[memory.current];
        add_to_chain(record, first, count);
        if (!memory.values_between_searches) set_arena_counts(record, record->since + count * PAGE_SIZE, record->live);
    } else {
        if (memory.has_common_chain) add_to_chain(&memory_records[COMMON_MEMORY], first, count);
        if (!memory.values_between_searches) memory.since += count * PAGE_SIZE;
    }
}

// -------------------------------------------------------------------------------------------------------------------------- the search

// Lists the pages of an arena of the task that runs and of the arenas inside it. A search of the list covers no other page.
static RARE void list_arena_pages(const Machine *run, int64_t arena) {
    memory.searched_pages = memory.page_list;
    memory.searched_count = 0;
    for (const Block *block = run->blocks;; block = block->before) {
        if (block->arena == COMMON_MEMORY) continue;
        for (int64_t page = memory_records[block->arena].first_page; page != NO_PAGE; page = memory.pages[page].next_page) {
            memory.pages[page].is_searched = true;
            memory.searched_pages[memory.searched_count++] = (int32_t)page;
        }
        if (block->arena == arena) return;
    }
}

static void start_searched_memory(MemoryRecord *record) {
    record->next = NULL;
    set_arena_counts(record, 0, record->live);
}

// Closes the room of each memory that a search covers, and starts its count again. A search covers all memories, or those from an arena of the task that runs on.
static __attribute__((noinline)) void start_searched_memories(Machine *run, int64_t arena) {
    if (get_depth(memory.current) >= get_depth(arena)) close_room(run);
    if (arena == COMMON_MEMORY) {
        memory_records[COMMON_MEMORY].next = NULL;
        for (int64_t number = 1; number <= memory.record_count; number++) start_searched_memory(&memory_records[number]);
        return;
    }
    for (const Block *block = run->blocks;; block = block->before) {
        if (block->arena != COMMON_MEMORY) start_searched_memory(&memory_records[block->arena]);
        if (block->arena == arena) return;
    }
}

static void release_record(uint16_t number) {
    memory_records[number] = (MemoryRecord){.state = MEMORY_FREE, .joined = memory.free_record};
    memory.free_record = number;
}

// An arena joins a memory. Its pages keep its number, so its record stays until a walk over all pages wrote the other one.
static RARE void note_joined(MemoryRecord *record, uint16_t to) {
    set_arena_counts(record, 0, 0);
    record->next = NULL;
    record->state = MEMORY_JOINED;
    record->joined = to;
    memory.joined_count++;
    memory.open_count--;
}

// The caller knows that no page has the number of an arena that joined.
static RARE void release_joined_records(void) {
    for (int64_t number = memory.record_count; number > 0; number--)
        if (memory_records[number].state == MEMORY_JOINED) release_record((uint16_t)number);
    memory.joined_count = 0;
}

static void empty_chain(MemoryRecord *record) {
    record->first_page = record->last_page = NO_PAGE;
    set_arena_counts(record, record->since, 0);
}

// Makes the chains again from the pages of the last search, and gives the bytes that live in the arenas. A page of an arena that joined gets the number of its memory now. After a
// walk over all pages, no page has the number of such an arena any more, so its record is free.
static __attribute__((noinline)) int64_t link_pages(const Machine *run, int64_t arena) {
    if (memory.record_count == 0) return 0;
    int64_t live = 0;
    if (arena == COMMON_MEMORY) {
        for (int64_t number = 1; number <= memory.record_count; number++)
            if (memory_records[number].state == MEMORY_OPEN) empty_chain(&memory_records[number]);
    } else {
        for (const Block *block = run->blocks;; block = block->before) {
            if (block->arena != COMMON_MEMORY) empty_chain(&memory_records[block->arena]);
            if (block->arena == arena) break;
        }
    }
    for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
        const int64_t page = get_searched_page(index);
        if (memory.pages[page].state == PAGE_UNUSED) continue;
        const uint16_t number = find_joined_memory(memory.page_memories[page]);
        memory.page_memories[page] = number;
        if (number == COMMON_MEMORY) continue;
        MemoryRecord *record = &memory_records[number];
        add_to_chain(record, page, 1);
        if (memory.pages[page].state == PAGE_LARGE_REST) continue;
        set_arena_counts(record, record->since, record->live + memory.pages[page].live);
        live += memory.pages[page].live;
    }
    if (arena == COMMON_MEMORY) release_joined_records();
    return live;
}

// The innermost open arena from a block outwards, or the common memory.
static uint16_t get_innermost_arena(const Block *block) { return block ? block->innermost_arena : COMMON_MEMORY; }

// The innermost `make_beside` from a block outwards, or NULL. Most programs have few of them, so a walk over them needs less time than one over all blocks.
static const Block *get_beside_block(const Block *block) { return block ? block->beside : NULL; }

// The new values of a `make_beside` lie in the memory of its owner, and the code can give them references to values of the younger arenas around the block. The end of the block looks at all of
// them and makes each reference right, as the check of a write does. Until then, the values are loose: a search of such an arena would not see these references. So this search does not start,
// and before a search of all memories, the arenas join the memory of the owner.
static bool has_loose_values(const Block *block) { return block->is_beside && get_depth(get_innermost_arena(block->before)) > get_depth(block->memory); }

static const Block *find_loose_block(const Machine *run) {
    const Block *block = get_beside_block(run->blocks);
    while (block && !has_loose_values(block)) block = get_beside_block(block->before);
    return block;
}

// The arena that needs a search now, or the common memory for none. An arena with a limit of its own needs one when it took so many bytes, and as many as live in it. The others
// need one when all of them together took as many bytes as the common memory with their live bytes takes between two searches. Then the search covers the one of the task that runs
// that took the most, when this one took at least 1 MB and as many bytes as live in it. When none did, the next look comes after 1 MB more, because a deep program can have many
// small arenas.
static RARE uint16_t find_due_arena(const Machine *run) {
    const MemoryRecord *current = &memory_records[memory.current];
    const bool has_limit = current->limit > 0;
    if (has_limit ? current->since < current->limit || current->since < current->live
                  : memory.taken < memory.next_look || memory.arena_since < compute_search_size(memory.arena_live)) return COMMON_MEMORY;
    uint16_t arena = COMMON_MEMORY;
    for (const Block *block = run->blocks; block && !has_loose_values(block); block = block->before) {
        const MemoryRecord *record = &memory_records[block->arena];
        if (block->arena == COMMON_MEMORY) continue;
        if (has_limit && record == current) return block->arena;
        if (!has_limit && record->limit == 0 && (arena == COMMON_MEMORY || record->since > memory_records[arena].since)) arena = block->arena;
    }
    const int64_t since = memory_records[arena].since;
    if (arena != COMMON_MEMORY && since >= LEAST_ARENA_SIZE && since >= memory_records[arena].live) return arena;
    if (!has_limit) memory.next_look = memory.taken + LEAST_ARENA_SIZE;
    return COMMON_MEMORY;
}

// With a setting of the tests, each search takes its turn: first that of the common memory, then those of the arenas of the task that runs, from the innermost one on.
static RARE uint16_t choose_tried_arena(const Machine *run) {
    int64_t turn = memory.search_turn++;
    for (const Block *block = run->blocks; block && !has_loose_values(block); block = block->before)
        if (block->arena != COMMON_MEMORY && turn-- == 0) return block->arena;
    memory.search_turn = 0;
    return COMMON_MEMORY;
}

// -------------------------------------------------------------------------------------------------------------------------- the blocks

// The number of a free record, or that of the common memory when 65,535 records are in use.
static uint16_t take_record(Machine *run) {
    enum { LAST_RECORD = MEMORY_COUNT - 1 };
    if (memory.free_record == COMMON_MEMORY && memory.record_count == LAST_RECORD && memory.joined_count > 0) {
        join_loose_blocks(run);         // they know pages of the chains as they are
        free_ended_pages();
        link_pages(run, COMMON_MEMORY);
    }
    const uint16_t number = memory.free_record;
    if (number != COMMON_MEMORY) memory.free_record = memory_records[number].joined;
    else if (memory.record_count < LAST_RECORD) return (uint16_t)++memory.record_count;
    return number;
}

// Gives the innermost block of the task an arena, from which it takes the memory of its new values from now on. Without a free record, the block goes on without one. Each open arena can hold
// a page with only one small value. So the arenas of a deep recursion get at most one eighth of the pages, and the other blocks go on without one.
static __attribute__((noinline)) void open_arena(Machine *run) {
    if (memory.open_count >= memory.page_room / 8) return;
    Block *block = run->blocks;
    const uint16_t number = take_record(run);
    if (number == COMMON_MEMORY) return;
    const int64_t depth = get_depth(get_innermost_arena(block->before)) + 1;
    memory_records[number] = (MemoryRecord){.state = MEMORY_OPEN, .depth = (int32_t)depth, .first_page = NO_PAGE, .last_page = NO_PAGE, .limit = block->limit};
    block->arena = block->memory = block->innermost_arena = number;
    memory.open_count++;
    enter_memory(run, number);
}

// Whether the innermost block had an arena that joined, and took enough memory since then for a new one.
static bool is_arena_due(const Machine *run) {
    const Block *block = run->blocks;
    return block && block->wants_arena && block->arena == COMMON_MEMORY && memory.current == block->memory && memory.taken >= block->opens_at;
}

// The settings of the tests. The first block of a process reads them, so a program without a block does not pay for it.
static RARE void prepare_arenas(void) {
    const char *setting = getenv("GIULIA_ARENAS");
    if (setting && strcmp(setting, "0") == 0) memory.has_no_arenas = true;
    memory.writes_between_joins = read_count(getenv("GIULIA_JOIN_EACH"));
    memory.page_list = map_memory(memory.page_room * sizeof *memory.page_list, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    memory.blocks = map_memory(BLOCK_ROOM * sizeof *memory.blocks, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
}

// Makes a block the innermost one of the task that runs. A block lies in no frame of the code, because an exception can leave the frame before the run process looks at the block.
static Block *add_block(char **table, const char *frame) {
    Machine *run = get_machine(table);
    if (!memory.page_list) prepare_arenas();
    Block *block = memory.free_block;
    if (block) memory.free_block = block->before;
    else if (memory.block_room < BLOCK_ROOM) block = &memory.blocks[memory.block_room++];
    else stop(table, FAULT_STACK, 0, 0);
    *block = (Block){.before = run->blocks, .frame = frame, .taken = memory.taken, .first_touch = run->touched_values->list.newest->number, .memory = memory.current, .innermost_arena = get_innermost_arena(run->blocks), .beside = (Block *)get_beside_block(run->blocks)};
    run->blocks = block;
    run->page_memories = memory.page_memories;
    return block;
}

// The start of a block of `run_in_arena`. `limit` is the number of `search_after`, or 0. A run without pages has no blocks.
static void start_arena_block(char **table, int64_t limit) {
    Machine *run = get_machine(table);
    if (!has_pages(run)) return;
    Block *block = add_block(table, __builtin_frame_address(0));
    block->limit = limit > 0 ? limit : 0;
    block->wants_arena = !memory.has_no_arenas;
    memory.block_count++;
    if (block->wants_arena) open_arena(run);
}

// The start of a block of `make_beside`, or of the value of a `place_beside`: its new values lie in the memory of `owner`.
static void start_beside_block(char **table, const char *owner) {
    Machine *run = get_machine(table);
    if (!has_pages(run)) return;
    Block *block = add_block(table, __builtin_frame_address(0));
    block->is_beside = true;
    block->beside = block;
    block->memory = find_memory(owner);
    enter_memory(run, block->memory);
    MemoryRecord *record = &memory_records[block->memory];
    if (block->memory == COMMON_MEMORY && !memory.has_common_chain) {
        record->first_page = record->last_page = NO_PAGE;
        memory.has_common_chain = block->starts_chain = true;
    }
    block->first_page = run->next ? (int32_t)memory.room_page : NO_PAGE;
    block->first_used = run->next ? run->next - get_page_start(memory.room_page) : 0;
    block->last_page = record->last_page;
}

// Whether the new values of an open `make_beside` start at the next free byte. Then no array grows to there in its place, because the end of the block walks from value to value.
static RARE bool starts_block(const Machine *run) {
    const Block *block = get_beside_block(run->blocks);
    while (block && !(block->first_page == memory.room_page && get_page_start(memory.room_page) + block->first_used == run->next)) block = get_beside_block(block->before);
    return block != NULL;
}

// Takes the innermost block out of the list. The block around it takes the new values into its memory again.
static __attribute__((noinline)) void drop_block(Machine *run) {
    Block *block = run->blocks;
    if (block->starts_chain) memory.has_common_chain = false;
    run->blocks = block->before;
    block->before = memory.free_block;
    memory.free_block = block;
    if (!run->blocks) run->page_memories = NULL;
    enter_memory(run, get_block_memory(run->blocks));
}

// Frees the arena of the innermost block with all its values. The caller knows that no other value refers to them.
static void free_arena(Machine *run) {
    Block *block = run->blocks;
    MemoryRecord *record = &memory_records[block->arena];
    if (memory.current == block->arena) note_room(run);
    if (record->first_page != NO_PAGE) {
        for (int64_t page = record->first_page; memory.is_checked && page != NO_PAGE; page = memory.pages[page].next_page) memset(get_page_start(page), FREE_PATTERN, PAGE_SIZE);
        memory.pages[record->last_page].next_page = (int32_t)memory.ended_page;
        memory.ended_page = record->first_page;
    }
    set_arena_counts(record, 0, 0);
    const uint16_t number = block->arena;
    drop_block(run);
    release_record(number);
    memory.open_count--;
}
