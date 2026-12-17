// How long does one search for free memory take, and how much memory stays after it? The program puts the live values of the projectured
// editor, which `write-live-values.jl` wrote, between dead values, as many as 54 key presses make. Then it searches.
//
// Run: cc -O2 -o /tmp/search-memory probe/search-memory.c
//   /tmp/search-memory editor <file of values> [<key>=<number> ...]    one line for each way to search, the median of the rounds
//   /tmp/search-memory shared <file of values> [<key>=<number> ...]    the memory that a search adds to a copy of the process
//   /tmp/search-memory example [<key>=<number> ...]                    80 million small values, of which one of 100 stays alive
//   /tmp/search-memory pages [<key>=<number> ...]                      what it costs to use the pages again that a search made free
// Keys: rounds, order (0 as the addresses in Julia, 1 as the walk found them, 2 by chance), gaps (percent of dead bytes between the old
// values), new (megabytes of dead values), below (a page with less live percent is nearly empty), stack (words that point to new values),
// build (1: the program just built the old values, so no search saw them), huge (1: pages of 2 MB), group (values in a row that stay alive, in the example), and start (megabytes between two searches).
//
// Two ways to search:
//   three passes: mark each live value; copy the live values out of the nearly empty pages; correct the pointers of all live values.
//   one pass:     decide first which pages are emptied, from what is known before the search: each page that is new, and each page that was nearly
//                 empty after the last search. Then copy a value when the mark reaches it, and correct each pointer when the mark follows it.
// A page that a word of the stack points into is not emptied. After each search, a check walks through the values and compares them with the file.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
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
static void mark_values(void) {
    Word ring[RING] = {0}, value; int at = 0, left;
    for (;;) {
        TAKE(ring, at, left, value, BEFORE)
        const Type *type = &types[read_type(value)];
        add_live(value);
        if (type->kind == WEAK) pages[find_page(value)].has_weak = 1;
        else FOR_EACH_PLACE(value, type, { if (*place && mark(*place)) work[work_count++] = *place; });
    }
}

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

static int rounds = 15, chosen_order, gaps = 25, new_megabytes = 254, below = 50, stack_words = 1000, huge, build, group = 1, start_megabytes = 256;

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
    if (count < 2) fail("search-memory editor <file> | shared <file> | example | pages, and <key>=<number>");
    int is_editor = !strcmp(arguments[1], "editor"), is_copy = !strcmp(arguments[1], "shared"), has_file = is_editor || is_copy;
    if (has_file && count < 3) fail("the file of values is missing");
    struct { const char *key; int *number; } keys[] = {{"rounds", &rounds}, {"order", &chosen_order}, {"gaps", &gaps}, {"new", &new_megabytes}, {"below", &below}, {"stack", &stack_words},
                                                       {"huge", &huge}, {"build", &build}, {"group", &group}, {"start", &start_megabytes}};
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
    if (is_editor) measure_editor(arguments[2]); else if (is_copy) measure_shared(arguments[2]); else if (!strcmp(arguments[1], "pages")) measure_pages(); else measure_example();
    return 0;
}
