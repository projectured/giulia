// How long does one search for free memory take, and how much memory stays after it? The program puts the live values of the projectured
// editor, which `write-live-values.jl` wrote, between dead values, as many as 54 key presses make. Then it searches.
//
// Run: cc -O2 -o /tmp/search-memory probe/search-memory.c
//   /tmp/search-memory editor <file of values> [<key>=<number> ...]    one line for each way to search, the median of the rounds
//   /tmp/search-memory shared <file of values> [<key>=<number> ...]    the memory that a search adds to a copy of the process
//   /tmp/search-memory example [<key>=<number> ...]                    80 million small values, of which one of 100 stays alive
//   /tmp/search-memory pages [<key>=<number> ...]                      what it costs to use the pages again that a search made free
//   /tmp/search-memory update <file of values> [<key>=<number> ...]    the pass of an update that changes three structs, while a backup lives
//   /tmp/search-memory million [<key>=<number> ...]                    the same pass over one million values of one struct
// Keys: rounds, order (0 as the addresses in Julia, 1 as the walk found them, 2 by chance), gaps (percent of dead bytes between the old
// values), new (megabytes of dead values), below (a page with less live percent is nearly empty), stack (words that point to new values),
// most (1: an update changes the struct with the most values), makes (1: in `million`, the expression makes a value),
// build (1: the program just built the old values, so no search saw them), huge (1: pages of 2 MB), group (values in a row that stay alive, in the example), and start (megabytes between two searches).
//
// Two ways to search:
//   three passes: mark each live value; copy the live values out of the nearly empty pages; correct the pointers of all live values.
//   one pass:     decide first which pages are emptied, from what is known before the search: each page that is new, and each page that was nearly
//                 empty after the last search. Then copy a value when the mark reaches it, and correct each pointer when the mark follows it.
// A page that a word of the stack points into is not emptied. After each search, a check walks through the values and compares them with the file.
//
// The pass of an update (section 3.5 of plan/pending/a-live-program-takes-a-changed-struct.md): mark each live value; give each old value a new one, with the bytes of the
// fields that stayed; compute the new field from the old value; correct each pointer to an old value; free the pages. A copy of the process, the backup, waits
// during the pass, so the first write into each page costs a copy of 4 KB. The check afterwards compares each word of each value with the file.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

typedef uint64_t Word;
enum { PAGE = 1 << 16, PAGE_WORDS = PAGE / 8, LARGE = PAGE / 4, RING = 16, KEYS = 54 };
enum Kind { STRUCT, ELEMENTS, TEXT, WEAK };
enum State { UNUSED, SMALL, LARGE_FIRST, LARGE_REST };
static const Word REGION = (Word)4 << 30;
static const Word PAGES = ((Word)4 << 30) / PAGE;

typedef struct { uint32_t kind, size, place_count, *places; } Type;
typedef struct { uint32_t used, live; uint8_t state, is_new, is_fixed, is_emptied, is_target, has_weak; } Page;      // in bytes; what a search knows about a page

static char *region;
static Word *marks;                                     // one bit for each 8 bytes, at the start of a value
static Page *pages;
static Word page_count;                                 // the pages behind this one were never used
static Word free_page;                                  // no page before this one is free
static Type *types;

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static void fail(const char *text) { fprintf(stderr, "%s\n", text); exit(1); }
static void *reserve(size_t size) {
    void *memory = mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    if (memory == MAP_FAILED) fail("no memory");
    return memory;
}

// ── values ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
// A value has 8 bytes before it: the number of its type, and 4 bytes for its `objectid`. Elements and texts start with their count.
static uint32_t read_type(Word value) { return *(uint32_t *)(value - 8); }
static Word get_size(Word value) {                      // with the 8 bytes before the value
    const Type *type = &types[read_type(value)];
    Word size = type->kind == ELEMENTS || type->kind == TEXT ? 8 + *(Word *)value * type->size : type->size;
    return 8 + ((size + 7) & -(Word)8);
}
static Word find_page(Word value) { return (value - (Word)region) / PAGE; }
static int is_marked(Word value) { Word bit = (value - 8 - (Word)region) / 8; return marks[bit / 64] >> (bit % 64) & 1; }
static int mark(Word value) {                           // 1 when the value had no mark
    Word bit = (value - 8 - (Word)region) / 8, mask = (Word)1 << (bit % 64), *word = &marks[bit / 64], old = *word;
    *word = old | mask;
    return !(old & mask);
}

// Does `work` for each place in the value that holds a pointer. `place` is its address.
#define FOR_EACH_PLACE(value, type, work) do { \
    const Type *type_ = (type); \
    if (type_->place_count) { \
        char *start_ = (char *)(value); Word count_ = 1; \
        if (type_->kind == ELEMENTS) { count_ = *(Word *)start_; start_ += 8; } \
        for (Word element_ = 0; element_ < count_; element_++, start_ += type_->size) \
            for (uint32_t index_ = 0; index_ < type_->place_count; index_++) { Word *place = (Word *)start_ + type_->places[index_]; work } \
    } } while (0)

// ── pages ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { Word next, end, page; } Room;          // the free part of the page that gets the next values
static Word find_free_pages(Word count) {
    Word first = free_page;
    for (Word page = free_page; ; page++) {
        if (page >= PAGES) fail("the region is full");
        if (pages[page].state != UNUSED) first = page + 1;
        else if (page - first + 1 == count) break;
    }
    if (count == 1) free_page = first + 1;
    if (first + count > page_count) page_count = first + count;
    return first;
}
static Room moved_room;                                 // the place of the values that a search moves
static Word allocate(Room *room, Word size) {           // `size` is with the 8 bytes before the value
    if (size > LARGE) {
        Word count = (size + PAGE - 1) / PAGE, first = find_free_pages(count);
        for (Word page = first; page < first + count; page++) pages[page] = (Page){PAGE, 0, page == first ? LARGE_FIRST : LARGE_REST, 1, 0, 0, 0, 0};
        return (Word)region + first * PAGE + 8;
    }
    if (room->next + size > room->end) {
        if (room->end) pages[room->page].used = room->next - (room->end - PAGE);
        room->page = find_free_pages(1);
        pages[room->page] = (Page){PAGE, 0, SMALL, 1, 0, 0, room == &moved_room, 0};
        room->next = (Word)region + room->page * PAGE; room->end = room->next + PAGE;
    }
    Word value = room->next + 8;
    room->next += size;
    return value;
}
static void close_room(Room *room) {
    if (room->end) pages[room->page].used = room->next - (room->end - PAGE);
    *room = (Room){0, 0, 0};
}

// The value that holds the byte at `word`, or 0. In a new page, the values lie one after the other. In another one, only those with a mark of the last
// search count.
static Word find_value(Word word) {
    if (word - (Word)region >= page_count * PAGE) return 0;
    Word page = find_page(word);
    while (pages[page].state == LARGE_REST) page--;
    if (pages[page].state == UNUSED) return 0;
    Word start = (Word)region + page * PAGE + 8;
    if (pages[page].state == LARGE_FIRST) return (pages[page].is_new || is_marked(start)) && word < start - 8 + get_size(start) ? start : 0;
    if (pages[page].is_new) {
        Word end = start - 8 + pages[page].used;
        for (Word value = start; value < end; value += get_size(value)) if (word < value - 8 + get_size(value)) return value;
        return 0;
    }
    for (Word bit = (word - (Word)region) / 8; ; bit--) {
        if (marks[bit / 64] >> (bit % 64) & 1) { Word value = (Word)region + bit * 8 + 8; return word < value - 8 + get_size(value) ? value : 0; }
        if (bit % PAGE_WORDS == 0) return 0;
    }
}

// ── the search ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { double roots, mark, move, correct, free; Word live, moved, freed, fixed, used; } Report;
static Word *work, work_count;                          // values, or places of pointers, that the mark must follow
static Word *held, held_count;                          // the values that the stack holds
static Word below_bytes = PAGE / 2;                     // a page with fewer live bytes is nearly empty
static int is_shared;                                   // the process shares its pages with its parent, so none is emptied

static void add_live(Word value) { pages[find_page(value)].live += get_size(value); }
static void clear_marks(void) {                         // a free page has no marks
    for (Word page = 0; page < page_count; page++) if (pages[page].state != UNUSED) { memset(&marks[page * (PAGE_WORDS / 64)], 0, PAGE / 64); pages[page].has_weak = 0; }
}
static void reset_pages(void) {
    clear_marks();
    for (Word page = 0; page < page_count; page++) pages[page] = (Page){0};
    page_count = free_page = 0;
}
static void read_stack(const Word *stack, Word count) { // the marks are still those of the last search
    held_count = 0;
    for (Word page = 0; is_shared && page < page_count; page++) pages[page].is_fixed = 1;
    for (Word i = 0; i < count; i++) {
        Word value = find_value(stack[i]);
        if (value) { held[held_count++] = value; pages[find_page(value)].is_fixed = 1; }
    }
}

// Takes the next address out of `work`. It waits in a ring first, while the processor loads what it points to.
#define TAKE(ring, at, left, item, address) \
    if (work_count) { \
        Word next_ = work[--work_count]; __builtin_prefetch((void *)(address(next_))); \
        item = ring[at]; ring[at] = next_; at = (at + 1) % RING; if (!item) continue; \
    } else { \
        for (left = 0; left < RING && !ring[at]; left++) at = (at + 1) % RING; \
        if (left == RING) break; \
        item = ring[at]; ring[at] = 0; at = (at + 1) % RING; \
    }

#define BEFORE(value) ((value) - 8)
static uint8_t *is_old_type;                            // for each type, whether an update changes it
static Word *old_values, old_count;                     // the live values of the old types
static inline __attribute__((always_inline)) void mark_all(int collects) {
    Word ring[RING] = {0}, value; int at = 0, left;
    for (;;) {
        TAKE(ring, at, left, value, BEFORE)
        const Type *type = &types[read_type(value)];
        add_live(value);
        if (collects && is_old_type[type - types]) old_values[old_count++] = value;
        if (type->kind == WEAK) pages[find_page(value)].has_weak = 1;
        else FOR_EACH_PLACE(value, type, { if (*place && mark(*place)) work[work_count++] = *place; });
    }
}
static void mark_values(void) { mark_all(0); }

static Word move_value(Word value) {                    // leaves the new address before the old value
    Word size = get_size(value), moved = allocate(&moved_room, size);
    memcpy((void *)(moved - 8), (void *)(value - 8), size);
    *(Word *)(value - 8) = moved;
    mark(moved); pages[find_page(moved)].live += size;
    return moved;
}
static Word get_moved(Word value) { return pages[find_page(value)].is_emptied ? *(Word *)(value - 8) : value; }

// Does `work` for each marked value of a page.
#define FOR_EACH_MARKED(page, work) \
    for (Word word_ = (page) * (PAGE_WORDS / 64), last_ = word_ + (pages[page].used + 511) / 512; word_ < last_; word_++) \
        for (Word bits_ = marks[word_]; bits_; bits_ &= bits_ - 1) { Word value = (Word)region + (word_ * 64 + __builtin_ctzll(bits_)) * 8 + 8; work }

static Word empty_pages(Word last) {                    // the pages that are nearly empty
    Word moved = 0;
    for (Word page = 0; page < last; page++) {
        if (pages[page].state != SMALL || pages[page].is_fixed || pages[page].is_target || pages[page].live >= below_bytes || pages[page].live == 0) continue;
        moved += pages[page].live;
        FOR_EACH_MARKED(page, { move_value(value); });
        pages[page].is_emptied = 1;
    }
    return moved;
}
static void correct_pointers(void) {
    for (Word page = 0; page < page_count; page++) {
        if (pages[page].is_emptied || pages[page].live == 0 || pages[page].state == LARGE_REST) continue;
        FOR_EACH_MARKED(page, { FOR_EACH_PLACE(value, &types[read_type(value)], { if (*place) *place = get_moved(*place); }); });
    }
}
static void clear_weak(int has_moved) {                 // a reference to a dead value becomes empty
    for (Word page = 0; page < page_count; page++) {
        if (!pages[page].has_weak) continue;
        FOR_EACH_MARKED(page, {
            Word *place = (Word *)value;
            if (types[read_type(value)].kind != WEAK || !*place) continue;
            Word target = has_moved && pages[find_page(*place)].is_emptied ? (*(Word *)(*place - 8) >> 32 ? *(Word *)(*place - 8) : 0) : is_marked(*place) ? *place : 0;
            if (target != *place) *place = target;                     // a write would copy a shared page
        });
    }
}
static Word free_pages(Report *report) {                // a page without a live value is free
    Word freed = 0;
    report->live = report->used = report->fixed = 0; free_page = 0;
    for (Word page = 0, first = 0; page < page_count; page++) {
        Page *entry = &pages[page];
        if (entry->state != LARGE_REST) first = page;
        if (entry->state == UNUSED) continue;
        if (entry->state == LARGE_REST ? pages[first].state == UNUSED : entry->is_emptied || entry->live == 0) {
            if (entry->is_emptied) memset(&marks[page * (PAGE_WORDS / 64)], 0, PAGE / 64);
            *entry = (Page){0}; freed++;
            continue;
        }
        report->live += entry->live; report->used++; report->fixed += entry->is_fixed;
        entry->is_new = entry->is_fixed = entry->is_target = 0;
    }
    return freed;
}

// The first way. `variables` holds addresses that the program can change, such as those of the variables of an instance.
static Report search_in_passes(Word *variables, Word variable_count, const Word *stack, Word stack_count) {
    Report report = {0}; double start = get_time();
    read_stack(stack, stack_count); clear_marks(); work_count = 0;
    for (Word page = 0; page < page_count; page++) pages[page].live = 0;
    for (Word i = 0; i < held_count; i++) if (mark(held[i])) work[work_count++] = held[i];
    for (Word i = 0; i < variable_count; i++) if (mark(variables[i])) work[work_count++] = variables[i];
    double at = get_time(); report.roots = at - start; start = at;
    mark_values(); clear_weak(0);
    at = get_time(); report.mark = at - start; start = at;
    report.moved = empty_pages(page_count); close_room(&moved_room);
    at = get_time(); report.move = at - start; start = at;
    if (report.moved) { correct_pointers(); for (Word i = 0; i < variable_count; i++) variables[i] = get_moved(variables[i]); }
    at = get_time(); report.correct = at - start; start = at;
    report.freed = free_pages(&report);
    report.free = get_time() - start;
    return report;
}

// The second way. `work` holds places of pointers.
#define TARGET(place) (*(Word *)(place) - 8)
static Report search_in_one_pass(Word *variables, Word variable_count, const Word *stack, Word stack_count) {
    Report report = {0}; double start = get_time();
    read_stack(stack, stack_count); clear_marks(); work_count = 0;
    for (Word page = 0; page < page_count; page++) {
        Page *entry = &pages[page];
        entry->is_emptied = entry->state == SMALL && !entry->is_fixed && (entry->is_new || entry->live < below_bytes);
        entry->live = 0;
    }
    for (Word i = 0; i < held_count; i++) work[work_count++] = (Word)&held[i];
    for (Word i = 0; i < variable_count; i++) work[work_count++] = (Word)&variables[i];
    double at = get_time(); report.roots = at - start; start = at;
    Word ring[RING] = {0}, item; int ring_at = 0, left;
    for (;;) {
        TAKE(ring, ring_at, left, item, TARGET)
        Word value = *(Word *)item;
        if (pages[find_page(value)].is_emptied) {
            Word before = *(Word *)(value - 8);
            if (before >> 32) { *(Word *)item = before; continue; }    // it moved. A type number is below 2^32, because no value has an `objectid` here
            value = *(Word *)item = move_value(value);
            report.moved += get_size(value);
        } else {
            if (!mark(value)) continue;
            add_live(value);
        }
        const Type *type = &types[read_type(value)];
        if (type->kind == WEAK) pages[find_page(value)].has_weak = 1;
        else FOR_EACH_PLACE(value, type, {
            if (*place && (pages[find_page(*place)].is_emptied || !is_marked(*place))) work[work_count++] = (Word)place;
        });
    }
    close_room(&moved_room); clear_weak(1);
    at = get_time(); report.mark = at - start; start = at;
    report.freed = free_pages(&report);
    report.free = get_time() - start;
    return report;
}

typedef Report Search(Word *, Word, const Word *, Word);
static Search *const searches[] = {search_in_passes, search_in_one_pass};
static const char *const names[] = {"three passes", "one pass"};

// ── the editor ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static uint32_t type_count, value_count, pointer_count, root_count;
static uint32_t *value_table, *pointers, *order;        // three numbers for each value: its type, its count of elements, its age (1: new, 4: made by the last key)
static Word *addresses;

static void read_values(const char *path) {
    FILE *file = fopen(path, "rb");
    uint32_t head[4];
    if (!file || fread(head, 4, 4, file) != 4) fail("cannot read the file of values");
    type_count = head[0], value_count = head[1], pointer_count = head[2], root_count = head[3];
    types = calloc(type_count + 1, sizeof(Type));       // the last type is that of a dead value: a text
    for (uint32_t i = 0; i < type_count; i++) {
        if (fread(&types[i], 4, 3, file) != 3) fail("the file is too short");
        types[i].places = malloc(4 * types[i].place_count + 4);
        if (fread(types[i].places, 4, types[i].place_count, file) != types[i].place_count) fail("the file is too short");
    }
    types[type_count] = (Type){TEXT, 1, 0, 0};
    value_table = malloc(12 * (size_t)value_count); pointers = malloc(4 * (size_t)pointer_count + 4); order = malloc(4 * (size_t)value_count);
    if (fread(value_table, 12, value_count, file) != value_count || fread(pointers, 4, pointer_count, file) != pointer_count || fread(order, 4, value_count, file) != value_count)
        fail("the file is too short");
    fclose(file);
    addresses = malloc(8 * ((size_t)value_count + 1)); addresses[0] = 0;
}

static uint32_t state = 1;
static uint32_t choose(uint32_t count) { state ^= state << 13; state ^= state >> 17; state ^= state << 5; return (Word)state * count >> 32; }

static Word make_value(Room *room, uint32_t type, Word count) {
    Word size = types[type].kind == ELEMENTS || types[type].kind == TEXT ? 8 + count * types[type].size : types[type].size;
    Word value = allocate(room, 8 + ((size + 7) & -(Word)8));
    *(Word *)(value - 8) = type;
    if (types[type].kind == ELEMENTS || types[type].kind == TEXT) *(Word *)value = count;
    return value;
}
static Word make_dead_value(Room *room) { Word size = 8 * choose(16); Word value = make_value(room, type_count, size); memset((char *)value + 8, 0xdd, size); return value; }   // 78 bytes in the mean

// Puts the old values into pages with gaps, and then the new ones between the dead values of the last keys.
static void fill_region(int chosen_order, int gaps, Word new_bytes, int is_built) {
    reset_pages();
    Room room = {0, 0, 0};
    uint32_t *chosen = malloc(4 * (size_t)value_count);
    for (uint32_t i = 0; i < value_count; i++) chosen[i] = chosen_order == 0 ? order[i] : i + 1;
    if (chosen_order == 2) for (uint32_t i = value_count - 1; i > 0; i--) { uint32_t j = choose(i + 1), x = chosen[i]; chosen[i] = chosen[j]; chosen[j] = x; }
    Word new_values = 0, last_values = 0, old_bytes = 0, dead_bytes = 0;
    for (uint32_t i = 0; i < value_count; i++) {
        const uint32_t *entry = &value_table[3 * (size_t)(chosen[i] - 1)];
        if (entry[2] & 1) { new_values++; last_values += entry[2] >> 2 & 1; continue; }
        addresses[chosen[i]] = make_value(&room, entry[0], entry[1]);
        old_bytes += get_size(addresses[chosen[i]]);
        while (dead_bytes * (100 - gaps) < old_bytes * gaps) dead_bytes += get_size(make_dead_value(&room));
    }
    close_room(&room);
    clear_marks();
    for (uint32_t i = 1; i <= value_count; i++) if (!(value_table[3 * (size_t)(i - 1) + 2] & 1)) { mark(addresses[i]); add_live(addresses[i]); }
    for (Word page = 0; page < page_count && !is_built; page++) pages[page].is_new = 0;              // these values saw a search
    for (uint32_t is_last = 0; is_last < 2; is_last++) {                                             // the last key made 1 of 54 parts of the dead values
        Word all = is_last ? new_bytes / KEYS : new_bytes - new_bytes / KEYS, step = all / ((is_last ? last_values : new_values - last_values) + 1), bytes = 0, next = step;
        for (uint32_t i = 0; i < value_count; i++) {
            const uint32_t *entry = &value_table[3 * (size_t)(chosen[i] - 1)];
            if (!(entry[2] & 1) || (entry[2] >> 2 & 1) != is_last) continue;
            while (bytes < next) bytes += get_size(make_dead_value(&room));
            addresses[chosen[i]] = make_value(&room, entry[0], entry[1]); next += step;
        }
        while (bytes < all) bytes += get_size(make_dead_value(&room));
    }
    close_room(&room); free(chosen);
    Word at = 0;
    for (uint32_t i = 1; i <= value_count; i++) FOR_EACH_PLACE(addresses[i], &types[value_table[3 * (size_t)(i - 1)]], { *place = addresses[pointers[at++]]; });
    if (at != pointer_count) fail("the file has another number of pointers");
}

// Walks through the values from the roots, beside the file. Each value must have its type, its count and its pointers.
static void check_values(const Word *variables) {
    static Word *starts, *seen; static uint32_t *line;
    if (!starts) {
        starts = malloc(8 * (size_t)value_count); seen = malloc(8 * ((size_t)value_count + 1)); line = malloc(4 * (size_t)value_count);
        Word at = 0;
        for (uint32_t i = 0; i < value_count; i++) {
            const Type *type = &types[value_table[3 * (size_t)i]]; starts[i] = at;
            at += type->place_count * (type->kind == ELEMENTS ? (Word)value_table[3 * (size_t)i + 1] : 1);
        }
    }
    memset(seen, 0, 8 * ((size_t)value_count + 1));
    uint32_t first = 0, last = 0;
    for (uint32_t i = 0; i < root_count; i++) if (!seen[i + 1]) { seen[i + 1] = variables[i]; line[last++] = i + 1; }
    while (first < last) {
        uint32_t number = line[first++]; const uint32_t *entry = &value_table[3 * (size_t)(number - 1)]; Word value = seen[number], at = starts[number - 1];
        if (read_type(value) != entry[0] || pages[find_page(value)].state == UNUSED || !is_marked(value)) fail("a live value is lost");
        if (types[entry[0]].kind == ELEMENTS && *(Word *)value != entry[1]) fail("a live value has another count");
        FOR_EACH_PLACE(value, &types[entry[0]], {
            uint32_t target = pointers[at++];
            if (!target != !*place) fail("a pointer is lost");
            if (target && !seen[target]) { seen[target] = *place; line[last++] = target; }
            else if (target && seen[target] != *place) fail("two pointers to one value differ");
        });
    }
    if (last != value_count) fail("the walk does not reach each value");
}

static int compare(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
static double find_median(double *numbers, int count) { qsort(numbers, count, sizeof(double), compare); return numbers[count / 2]; }
static double to_megabytes(Word bytes) { return bytes / 1048576.0; }

static int rounds = 15, chosen_order, gaps = 25, new_megabytes = 254, below = 50, stack_words = 1000, huge, build, group = 1, start_megabytes = 256, is_most, makes_values;

static void measure_editor(const char *path) {
    read_values(path);
    Word *variables = malloc(8 * (size_t)root_count), *stack = malloc(8 * (size_t)(stack_words + 1));
    double (*times)[7] = malloc(sizeof(double) * 7 * rounds), *column = malloc(sizeof(double) * rounds);
    printf("%u values, %u pointers; order %d, %d %% gaps, %d MB new, nearly empty below %d %%, %d words of the stack%s%s\n", value_count, pointer_count, chosen_order, gaps,
           new_megabytes, below, stack_words, huge ? ", pages of 2 MB" : "", build ? ", all values are new" : "");
    printf("%-14s%9s%9s%9s%9s%9s%9s%9s%9s | %9s%9s%9s%9s%9s\n", "ms, median", "all", "least", "most", "roots", "mark", "move", "correct", "free", "live MB", "moved", "before", "after", "fixed");
    for (int way = 0; way < 2; way++) {
        Report report = {0}; Word before = 0, least_after = 0;
        for (int second = 0; second < 2; second++) {                                                // the second search has no new values
            for (int round = 0; round < rounds; round++) {
                fill_region(chosen_order, gaps, (Word)new_megabytes << 20, build); before = 0;
                for (Word page = 0; page < page_count; page++) before += pages[page].state != UNUSED;
                for (uint32_t i = 0; i < root_count; i++) variables[i] = addresses[i + 1];
                for (int i = 0; i < stack_words; i++) stack[i] = (Word)region + (page_count - 1 - choose(72)) * PAGE + choose(PAGE);      // the values of the last key
                for (int i = 0; i < stack_words / 5; i++) stack[choose(stack_words)] = addresses[1 + choose(value_count)] + choose(8);      // and some of the live values
                report = searches[way](variables, root_count, stack, stack_words);
                check_values(variables);
                if (second) { report = searches[way](variables, root_count, stack, 0); check_values(variables); }
                double all = report.roots + report.mark + report.move + report.correct + report.free;
                memcpy(times[round], (double[]){all, report.roots, report.mark, report.move, report.correct, report.free}, 6 * sizeof(double));
                least_after = report.used;
            }
            double medians[6], least = 1e9, most = 0;
            for (int i = 0; i < 6; i++) { for (int r = 0; r < rounds; r++) column[r] = times[r][i]; medians[i] = find_median(column, rounds); if (i == 0) least = column[0], most = column[rounds - 1]; }
            printf("%-14s%9.1f%9.1f%9.1f%9.2f%9.1f%9.1f%9.1f%9.2f | %9.1f%9.1f%9.1f%9.1f%9lu\n", second ? "  once more" : names[way], medians[0], least, most, medians[1], medians[2], medians[3],
                   medians[4], medians[5], to_megabytes(report.live), to_megabytes(report.moved), second ? 0.0 : to_megabytes(before * PAGE), to_megabytes(least_after * PAGE), report.fixed);
        }
    }
}

// ── a copy of the process ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
static double read_private(void) {                      // megabytes that only this process has
    char line[256]; Word kilobytes, sum = 0; FILE *file = fopen("/proc/self/smaps_rollup", "r");
    if (!file) fail("cannot read /proc/self/smaps_rollup");
    while (fgets(line, sizeof line, file)) if (sscanf(line, "Private_Dirty: %lu", &kilobytes) == 1 || sscanf(line, "Private_Clean: %lu", &kilobytes) == 1) sum += kilobytes;
    fclose(file);
    return sum / 1024.0;
}
static void measure_shared(const char *path) {
    read_values(path);
    Word *variables = malloc(8 * (size_t)root_count);
    for (int way = 0; way < 2; way++) {
        fill_region(chosen_order, gaps, (Word)new_megabytes << 20, 0);
        for (uint32_t i = 0; i < root_count; i++) variables[i] = addresses[i + 1];
        searches[way](variables, root_count, 0, 0); Report report = searches[way](variables, root_count, 0, 0); fflush(stdout);
        pid_t child = fork();
        if (child == 0) {
            is_shared = 1;
            double before = read_private(); report = searches[way](variables, root_count, 0, 0); double after = read_private();
            printf("%-14slive %.1f MB in pages of %.1f MB; a search in the copy adds %.2f MB, of which the marks are %.2f MB; it takes %.1f ms\n", names[way], to_megabytes(report.live),
                   to_megabytes(report.used * PAGE), after - before, to_megabytes(report.used * (PAGE / 64)), report.roots + report.mark + report.move + report.correct + report.free);
            check_values(variables); fflush(stdout); _exit(0);
        }
        int status; waitpid(child, &status, 0);
        if (status) fail("the copy failed");
    }
}

// ── the pass of an update ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
// A change gives a struct one new field at the word `at`: a word more, or another value in the place of the old one. The struct is a value of its own, or the element
// of an array. A struct that lies inside of another struct changes this one in the same way.
typedef struct { uint32_t type, at, is_more, is_made, read; } Change;  // is_made: the expression makes a value, and stores a pointer of the old value in it; read: the word with a number that it reads
enum { MOST_CHANGES = 3 };
static Change changes[MOST_CHANGES]; static int change_count;
static Type *old_types, *new_types;                     // the two tables of the program
static Word *old_bits;                                  // as the marks: which address is that of an old value
static uint32_t made_type;                              // the struct that an expression makes: a number and a pointer
static Room new_room;

static Word compute_number(Word word) { return word * 0x9e3779b97f4a7c15u + 1; }
// The machine code of an expression: it reads the struct at `old`, and gives the word of the new field.
static __attribute__((noinline)) Word express_number(const Word *old, uint32_t read) { return compute_number(old[read]); }
static __attribute__((noinline)) Word express_value(const Word *old, uint32_t read) {
    Word made = allocate(&new_room, 24);
    *(Word *)(made - 8) = made_type; ((Word *)made)[0] = compute_number(old[read]); ((Word *)made)[1] = old[0];
    mark(made); pages[find_page(made)].live += 24;
    return made;
}
typedef Word Expression(const Word *, uint32_t);
static Expression *volatile const expressions[] = {express_number, express_value};

static void make_new_types(void) {
    old_types = types; made_type = type_count + 1;
    new_types = malloc((type_count + 2) * sizeof(Type)); memcpy(new_types, types, (type_count + 1) * sizeof(Type));
    static uint32_t second_word[] = {1}; new_types[made_type] = (Type){STRUCT, 16, 1, second_word};
    is_old_type = calloc(type_count + 2, 1);
    for (int i = 0; i < change_count; i++) {
        Change *change = &changes[i]; const Type *old = &types[change->type]; Type *new = &new_types[change->type]; uint32_t count = 0;
        for (uint32_t k = 0; k < old->place_count; k++) if (old->places[k] == change->read) { change->read++; k = -1; }
        if (change->read >= old->size / 8) fail("the struct has no word with a number");
        is_old_type[change->type] = 1; new->size = old->size + 8 * change->is_more; new->places = malloc(4 * (old->place_count + 1));
        for (uint32_t k = 0; k < old->place_count; k++) new->places[count++] = old->places[k] + (change->is_more && old->places[k] >= change->at);
        if (change->is_made) new->places[count++] = change->at;       // the last place
        new->place_count = count;
    }
}
static const Change *find_change(uint32_t type) { for (int i = 0; i < change_count; i++) if (changes[i].type == type) return &changes[i]; return 0; }

typedef struct { double copy, mark, place, compute, correct, free; Word values, elements, corrected; } Pass;
static Pass run_pass(Word *variables, Word variable_count) {
    Pass pass = {0}; Report report = {0};
    for (Word page = 0; page < page_count; page++) pages[page].live = 0;
    double start = get_time(), at;
    clear_marks(); work_count = old_count = 0;
    for (Word i = 0; i < variable_count; i++) if (mark(variables[i])) work[work_count++] = variables[i];
    mark_all(1);
    at = get_time(); pass.mark = at - start; start = at;
    for (Word i = 0; i < old_count; i++) {              // the new value has the number of the type and the number of `objectid`; the old one has only its new address
        Word old = old_values[i], old_size = get_size(old), header = *(Word *)(old - 8); uint32_t number = (uint32_t)header;
        const Type *type = &old_types[number], *after = &new_types[number]; const Change *change = find_change(number);
        int has_count = type->kind == ELEMENTS; Word count = has_count ? *(Word *)old : 1, words = type->size / 8, more = after->size / 8 - words;
        Word size = 8 + 8 * has_count + count * after->size, new = allocate(&new_room, size);
        *(Word *)(new - 8) = header; if (has_count) *(Word *)new = count;
        const Word *from = (Word *)old + has_count; Word *to = (Word *)new + has_count;
        for (Word element = 0; element < count; element++, from += words, to += words + more) {
            memcpy(to, from, 8 * change->at);
            if (more) to[change->at] = 0;
            memcpy(to + change->at + more, from + change->at, 8 * (words - change->at));
        }
        mark(new); pages[find_page(new)].live += size; pages[find_page(old)].live -= old_size;
        Word bit = (old - 8 - (Word)region) / 8; marks[bit / 64] &= ~((Word)1 << (bit % 64)); old_bits[bit / 64] |= (Word)1 << (bit % 64);
        *(Word *)(old - 8) = new;
        pass.elements += count;
    }
    pass.values = old_count;
    at = get_time(); pass.place = at - start; start = at;
    for (Word i = 0; i < old_count; i++) {
        Word old = old_values[i], new = *(Word *)(old - 8); uint32_t number = read_type(new); const Change *change = find_change(number); Expression *expression = expressions[change->is_made];
        int has_count = old_types[number].kind == ELEMENTS; Word count = has_count ? *(Word *)old : 1, words = old_types[number].size / 8, new_words = new_types[number].size / 8;
        const Word *from = (Word *)old + has_count; Word *to = (Word *)new + has_count;
        for (Word element = 0; element < count; element++, from += words, to += new_words) to[change->at] = expression(from, change->read);
    }
    close_room(&new_room);
    at = get_time(); pass.compute = at - start; start = at;
    types = new_types;                                  // no value with a mark is old now
#define CORRECT(place) do { Word target_ = *(place), bit_ = (target_ - 8 - (Word)region) / 8; if (target_ && old_bits[bit_ / 64] >> (bit_ % 64) & 1) { *(place) = *(Word *)(target_ - 8); pass.corrected++; } } while (0)
    for (Word page = 0; page < page_count; page++) {
        if (pages[page].live == 0 || pages[page].state == LARGE_REST) continue;
        FOR_EACH_MARKED(page, { FOR_EACH_PLACE(value, &types[read_type(value)], { CORRECT(place); }); });
    }
    for (Word i = 0; i < variable_count; i++) CORRECT(&variables[i]);
    at = get_time(); pass.correct = at - start; start = at;
    clear_weak(0); free_pages(&report);
    for (Word i = 0; i < old_count; i++) { Word bit = (old_values[i] - 8 - (Word)region) / 8; old_bits[bit / 64] = 0; }
    pass.free = get_time() - start;
    return pass;
}

// Gives each word of a value that is no pointer a number that names the value and the word, and each value of an old type a number of `objectid`.
static Word make_word(Word number, Word word) { return (number << 32 ^ word) * 0xff51afd7ed558ccdu; }
#define FOR_EACH_OTHER_WORD(value, type, work) do { \
    int has_count_ = (type)->kind == ELEMENTS || (type)->kind == TEXT; Word words_ = (get_size(value) - 8) / 8, element_words_ = has_count_ ? (type)->size / 8 : words_; \
    for (Word word = has_count_; word < words_; word++) { int is_place_ = 0; \
        if ((type)->kind == WEAK) is_place_ = 1; \
        for (uint32_t k_ = 0; k_ < (type)->place_count; k_++) is_place_ |= (element_words_ ? (word - has_count_) % element_words_ : word) == (type)->places[k_]; \
        if (!is_place_) { work } } } while (0)
static void fill_words(void) {
    for (Word i = 1; i <= value_count; i++) {
        const Type *type = &types[value_table[3 * (i - 1)]]; Word value = addresses[i];
        FOR_EACH_OTHER_WORD(value, type, { ((Word *)value)[word] = make_word(i, word); });
        *(Word *)(value - 8) = (Word)read_type(value) | i << 32;
    }
}

// Walks through the values from the roots, beside the file, with the new types. Each word must be that of the file, or the one that the expression gives.
static void check_update(const Word *variables) {
    static Word *starts, *seen; static uint32_t *line;
    if (!starts) {
        starts = malloc(8 * (size_t)value_count); seen = malloc(8 * ((size_t)value_count + 1)); line = malloc(4 * (size_t)value_count); Word at = 0;
        for (Word i = 0; i < value_count; i++) { const Type *type = &old_types[value_table[3 * i]]; starts[i] = at; at += type->place_count * (type->kind == ELEMENTS ? (Word)value_table[3 * i + 1] : 1); }
    }
    memset(seen, 0, 8 * ((size_t)value_count + 1));
    uint32_t first = 0, last = 0;
#define FOLLOW(target, address) do { uint32_t target_ = (target); Word address_ = (address); \
        if (!target_ != !address_) fail("a pointer is lost"); \
        if (target_ && !seen[target_]) { seen[target_] = address_; line[last++] = target_; } else if (target_ && seen[target_] != address_) fail("two pointers to one value differ"); } while (0)
    for (uint32_t i = 0; i < root_count; i++) FOLLOW(i + 1, variables[i]);
    while (first < last) {
        Word number = line[first++], value = seen[number], at = starts[number - 1]; const uint32_t *entry = &value_table[3 * (number - 1)];
        const Type *old = &old_types[entry[0]], *new = &new_types[entry[0]]; const Change *change = find_change(entry[0]); int has_count = old->kind == ELEMENTS || old->kind == TEXT;
        if (*(Word *)(value - 8) != (entry[0] | number << 32) || pages[find_page(value)].state == UNUSED || !is_marked(value)) fail("a live value is lost, or its number of `objectid`");
        if (has_count && *(Word *)value != entry[1]) fail("a live value has another count");
        if (!change) {
            FOR_EACH_PLACE(value, old, { FOLLOW(pointers[at++], *place); });
            FOR_EACH_OTHER_WORD(value, old, { if (((Word *)value)[word] != make_word(number, word)) fail("a word of a value changed"); });
            continue;
        }
        Word count = has_count ? entry[1] : 1, words = old->size / 8, new_words = new->size / 8, more = new_words - words;
        for (Word element = 0; element < count; element++) {
            const Word *to = (Word *)value + has_count + element * new_words; int first_is_place = 0; uint32_t first_target = 0; Word given = to[change->at], right = compute_number(make_word(number, has_count + element * words + change->read));
            for (Word word = 0; word < words; word++) {
                int is_place = 0; for (uint32_t k = 0; k < old->place_count; k++) is_place |= old->places[k] == word;
                if (word == 0) first_is_place = is_place;
                if (is_place) { FOLLOW(pointers[at], to[word + (more && word >= change->at)]); if (word == 0) first_target = pointers[at]; at++; }
                else if ((more || word != change->at) && to[word + (more && word >= change->at)] != make_word(number, has_count + element * words + word)) fail("a field that stayed changed");
            }
            if (!change->is_made) { if (given != right) fail("the expression gave another number"); }
            else {
                if (read_type(given) != made_type || !is_marked(given) || *(Word *)given != right) fail("the value that the expression made is lost");
                if (first_is_place) FOLLOW(first_target, ((Word *)given)[1]);         // the expression stored an old pointer
            }
        }
    }
    if (last != value_count) fail("the walk does not reach each value");
}

// Three structs of the editor with together about 10,000 values: one with many values, one inside of an array, and one large struct, as one that holds a struct.
static void choose_changes(void) {
    Word *counts = calloc(type_count, 8), *elements = calloc(type_count, 8); uint32_t chosen[MOST_CHANGES] = {0}, most = 0;
    for (Word i = 0; i < value_count; i++) { counts[value_table[3 * i]]++; elements[value_table[3 * i]] += value_table[3 * i + 1]; }
#define IS_NEARER(numbers, wanted, t, best) (!(best) || labs((long)(numbers)[t] - (wanted)) < labs((long)(numbers)[best] - (wanted)))
    for (uint32_t t = 1; t < type_count; t++) {
        const Type *type = &types[t]; int starts_with_place = 0; if (type->place_count >= type->size / 8) continue;      // no word with a number
        for (uint32_t k = 0; k < type->place_count; k++) starts_with_place |= type->places[k] == 0;
        if (type->kind == STRUCT && counts[t] > counts[most]) most = t;
        if (type->kind == STRUCT && type->size >= 40 && type->size <= 80 && starts_with_place && IS_NEARER(counts, 8000, t, chosen[0])) chosen[0] = t;
        if (type->kind == ELEMENTS && type->size >= 24 && type->size % 8 == 0 && type->place_count && IS_NEARER(elements, 10000, t, chosen[1])) chosen[1] = t;
        if (type->kind == STRUCT && type->size >= 96 && IS_NEARER(counts, 2300, t, chosen[2])) chosen[2] = t;
    }
    changes[0] = (Change){chosen[0], types[chosen[0]].size / 16, 1, 1, 0}; changes[1] = (Change){chosen[1], types[chosen[1]].size / 16, 1, 0, 0}; changes[2] = (Change){chosen[2], types[chosen[2]].size / 16, 1, 0, 0};
    change_count = 3;
    if (is_most) { changes[0] = (Change){most, types[most].size / 16, 1, 0, 0}; change_count = 1; }
    for (int i = 0; i < change_count; i++) {
        uint32_t t = changes[i].type;
        printf("    type %u, %s of %u bytes: %lu values%s", t, types[t].kind == ELEMENTS ? "array with elements" : "struct", types[t].size, counts[t], types[t].kind == ELEMENTS ? "" : "\n");
        if (types[t].kind == ELEMENTS) printf(" with %lu elements\n", elements[t]);
    }
}
// An array with one million structs of three fields: a text, and two numbers. The update keeps two fields, and an expression gives the third. A second variable holds
// the first struct.
static void make_million(void) {
    enum { COUNT = 1000000, TEXTS = 1000 }; static uint32_t first_word[] = {0};
    type_count = 4; types = calloc(5, sizeof(Type));
    types[0] = (Type){STRUCT, 24, 1, first_word}; types[1] = (Type){ELEMENTS, 8, 1, first_word}; types[2] = (Type){STRUCT, 24, 1, first_word}; types[3] = types[4] = (Type){TEXT, 1, 0, 0};
    root_count = 2; value_count = 2 + COUNT + TEXTS; pointer_count = 1 + 2 * COUNT;
    value_table = calloc(value_count, 12); pointers = malloc(4 * (size_t)pointer_count); order = malloc(4 * (size_t)value_count); addresses = calloc(value_count + 1, 8);
    for (uint32_t i = 0; i < value_count; i++) { order[i] = i + 1; value_table[3 * i] = i == 0 ? 0 : i <= COUNT ? 2 : i == COUNT + 1 ? 1 : 3; value_table[3 * i + 1] = i <= COUNT ? 1 : i == COUNT + 1 ? COUNT : 24; }
    pointers[0] = COUNT + 2; for (uint32_t i = 0; i < COUNT; i++) { pointers[1 + i] = 3 + COUNT + i % TEXTS; pointers[1 + COUNT + i] = 2 + i; }
    changes[0] = (Change){2, 2, 0, makes_values, 0}; change_count = 1;
}

static double read_shares(pid_t process) {              // megabytes: a page that n processes share counts 1/n for each one
    char line[256]; snprintf(line, sizeof line, "/proc/%d/smaps_rollup", process); FILE *file = fopen(line, "r"); Word kilobytes = 0;
    if (!file) fail("cannot read smaps_rollup");
    while (fgets(line, sizeof line, file)) if (sscanf(line, "Pss: %lu", &kilobytes) == 1) break;
    fclose(file);
    return kilobytes / 1024.0;
}
static void measure_update(const char *path) {
    if (path) read_values(path); else make_million();
    if (path) choose_changes();
    make_new_types(); old_bits = reserve(REGION / 64); old_values = reserve((size_t)value_count * 8);
    Word *variables = malloc(8 * (size_t)root_count); enum { COLUMNS = 11 }; double (*numbers)[COLUMNS] = malloc(sizeof(double) * COLUMNS * rounds), *column = malloc(sizeof(double) * rounds); Pass pass = {0}; Report report = {0};
    static const char *const heads[COLUMNS] = {"all", "copy", "mark", "place", "compute", "correct", "free", "end", "added MB", "page MB", "live MB"};
    for (int round = 0; round < rounds; round++) {
        types = old_types; fill_region(chosen_order, gaps, (Word)new_megabytes << 20, build); fill_words();
        for (uint32_t i = 0; i < root_count; i++) variables[i] = addresses[i + 1];
        int pipes[2]; if (pipe(pipes)) fail("pipe");
        double before = read_shares(getpid()), start = get_time();
        pid_t backup = fork();
        if (backup == 0) { char byte; close(pipes[1]); if (read(pipes[0], &byte, 1) != 1) _exit(1); _exit(0); }
        double copy = get_time() - start;
        pass = run_pass(variables, root_count);
        double all = get_time() - start, after = read_shares(getpid()) + read_shares(backup);
        start = get_time(); if (write(pipes[1], "d", 1) != 1) fail("write"); int status; waitpid(backup, &status, 0); double end = get_time() - start;
        close(pipes[0]); close(pipes[1]);
        check_update(variables);
        report = search_in_passes(variables, root_count, 0, 0); check_update(variables);
        memcpy(numbers[round], (double[]){all, copy, pass.mark, pass.place, pass.compute, pass.correct, pass.free, end, after - before, to_megabytes(report.used * PAGE), to_megabytes(report.live)}, sizeof *numbers);
    }
    printf("%u values, %d MB new, order %d, %d %% gaps; %lu old values with %lu structs, %lu pointers corrected; %d rounds, each result right\n", value_count, new_megabytes, chosen_order, gaps, pass.values, pass.elements, pass.corrected, rounds);
    printf("%-10s", "ms"); for (int i = 0; i < COLUMNS; i++) printf("%10s", heads[i]);
    for (int line = 0; line < 3; line++) {
        printf("\n%-10s", (const char *[]){"least", "median", "most"}[line]);
        for (int i = 0; i < COLUMNS; i++) { for (int r = 0; r < rounds; r++) column[r] = numbers[r][i]; find_median(column, rounds); printf("%10.2f", column[line == 0 ? 0 : line == 1 ? rounds / 2 : rounds - 1]); }
    }
    printf("\n");
}

// ── the pages that a search made free ──────────────────────────────────────────────────────────────────────────────────────────────────
// Fills `new` megabytes of pages with values of 32 to 160 bytes, after one of three things: nothing, a clear of each page just before its use, or a return of
// the pages to the system, which gives clear ones at the first write.
static void measure_pages(void) {
    static const char *const what[] = {"use again", "clear, then use", "give back, then use"};
    static Type text = {TEXT, 1, 0, 0}; types = &text; type_count = 0;
    Word count = ((Word)new_megabytes << 20) / PAGE; double *column = malloc(sizeof(double) * rounds);
    memset(region, 1, count * PAGE);
    for (int kind = 0; kind < 3; kind++) {
        for (int round = 0; round < rounds; round++) {
            reset_pages(); state = 1;
            double start = get_time();
            if (kind == 2 && madvise(region, count * PAGE, MADV_DONTNEED)) fail("madvise");
            for (Word page = 0; page < count; page++) {
                char *at = region + page * PAGE, *end = at + PAGE;
                if (kind == 1) memset(at, 0, PAGE);
                for (Word size; at + 160 <= end; at += size) { size = 32 + 8 * choose(16); for (Word word = 0; word < size / 8; word++) ((Word *)at)[word] = size; }
            }
            column[round] = get_time() - start;
        }
        printf("%-20s%d MB: %.1f ms\n", what[kind], new_megabytes, find_median(column, rounds));
    }
}

// ── the example ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static void measure_example(void) {
    static uint32_t places[] = {0};
    static Type example_types[] = {{STRUCT, 24, 0, 0}, {ELEMENTS, 8, 1, places}, {STRUCT, 24, 1, places}};       // three numbers, the elements, the array
    types = example_types;
    for (int way = 0; way < 2; way++) {
        reset_pages();
        Room room = {0, 0, 0}; Report report = {0}; Word since = 0, limit = (Word)start_megabytes << 20, count = 0, searches_count = 0, capacity = 8; double pauses = 0, most = 0, start = get_time();
        Word array = allocate(&room, 32); *(Word *)(array - 8) = 2;
        Word elements = allocate(&room, 16 + 8 * capacity); *(Word *)(elements - 8) = 1; *(Word *)elements = capacity; memset((char *)elements + 8, 0, 8 * capacity); *(Word *)array = elements;
        for (Word i = 1; i <= 80000000; i++) {
            if (since >= limit) {
                close_room(&room); double before = get_time();
                report = searches[way](&array, 1, 0, 0);
                double pause = get_time() - before; pauses += pause; if (pause > most) most = pause;
                searches_count++; since = 0; limit = report.live > limit ? report.live : limit;
            }
            Word value = allocate(&room, 32); since += 32;
            *(Word *)(value - 8) = 0; ((Word *)value)[0] = i; ((Word *)value)[1] = i + 1; ((Word *)value)[2] = i + 2;
            if (i % (100 * (Word)group) < (Word)group) {
                if (count == capacity) {
                    Word size = 16 + 16 * capacity, larger = allocate(&room, size); since += size;
                    *(Word *)(larger - 8) = 1; *(Word *)larger = 2 * capacity;
                    memcpy((char *)larger + 8, (char *)*(Word *)array + 8, 8 * capacity); memset((char *)larger + 8 + 8 * capacity, 0, 8 * capacity);
                    *(Word *)array = larger; capacity *= 2;
                }
                ((Word *)*(Word *)array)[1 + count++] = value;
            }
        }
        double all = get_time() - start;
        close_room(&room); report = searches[way](&array, 1, 0, 0);
        Word sum = 0, right = 0;
        for (Word i = 1; i <= 80000000; i++) if (i % (100 * (Word)group) < (Word)group) right += i;
        for (Word i = 0; i < count; i++) sum += *(Word *)((Word *)*(Word *)array)[1 + i];
        printf("%-14s%lu values alive, %s; live %.1f MB, pages in use %.1f MB, marks and table %.1f MB; all %.0f ms, %lu searches with %.1f ms, the longest %.1f ms\n", names[way], count, sum == right ? "each one right" : "WRONG",
               to_megabytes(report.live), to_megabytes(report.used * PAGE), to_megabytes(page_count * (PAGE / 64 + sizeof(Page))), all, searches_count, pauses, most);
    }
}

int main(int count, char **arguments) {
    if (count < 2) fail("search-memory editor <file> | shared <file> | update <file> | million | example | pages, and <key>=<number>");
    int is_editor = !strcmp(arguments[1], "editor"), is_copy = !strcmp(arguments[1], "shared"), is_update = !strcmp(arguments[1], "update"), has_file = is_editor || is_copy || is_update;
    if (has_file && count < 3) fail("the file of values is missing");
    struct { const char *key; int *number; } keys[] = {{"rounds", &rounds}, {"order", &chosen_order}, {"gaps", &gaps}, {"new", &new_megabytes}, {"below", &below}, {"stack", &stack_words},
                                                       {"huge", &huge}, {"build", &build}, {"group", &group}, {"start", &start_megabytes}, {"most", &is_most}, {"makes", &makes_values}};
    for (int i = 2 + has_file; i < count; i++) {
        char *value = strchr(arguments[i], '='); int is_known = 0;
        if (!value) fail("an argument has the form <key>=<number>");
        *value = 0;
        for (size_t k = 0; k < sizeof keys / sizeof *keys; k++) if (!strcmp(keys[k].key, arguments[i])) { *keys[k].number = atoi(value + 1); is_known = 1; }
        if (!is_known) fail("an unknown key");
    }
    region = reserve(REGION); marks = reserve(REGION / 64); pages = reserve(PAGES * sizeof(Page));
    work = reserve((size_t)1 << 32); held = reserve((size_t)1 << 24);
    if (huge && madvise(region, REGION, MADV_HUGEPAGE)) fail("no pages of 2 MB");
    if (!huge) madvise(region, REGION, MADV_NOHUGEPAGE);
    below_bytes = (Word)PAGE * below / 100;
    if (is_editor) measure_editor(arguments[2]); else if (is_copy) measure_shared(arguments[2]); else if (is_update || !strcmp(arguments[1], "million")) measure_update(is_update ? arguments[2] : 0);
    else if (!strcmp(arguments[1], "pages")) measure_pages(); else measure_example();
    return 0;
}
