// own-memory-times.c: what a memory of its own for each task saves, with 1 to 16 threads in one process.
//
//   cc -O2 -pthread -o /var/tmp/own-memory-times probe/own-memory-times.c
//   /var/tmp/own-memory-times <rounds> <largest count of threads> [<questions>] [<reads for each 8 values>]
//
// The work has the shape of the checks of the compiler. All threads read one large tree of values, "the program". The work is a fixed
// number of questions, which the threads divide. A question makes 1 MB of values, of which 256 KB live at a time, and puts a result of
// 256 bytes into a common table, under a lock. The memory has the shape of that of Giulia: pages of 64 KB, one mark bit for 8 bytes, a
// search that marks, frees the empty pages and moves the values out of the nearly empty ones.
//
// The forms:
//   common    all values lie in one memory. Its search stops all threads and runs on one of them.
//   own       each thread has one arena for all its questions, and searches it alone. The results lie in the common memory.
//   common+   as `common`, and each thread keeps 16 MB of its own that live to the end, such as a cache.
//   own+      as `own`, with these 16 MB in the arena of the thread. This pair decides about the plan.
//   blocks    each question has an arena, whose pages become free at the end of the question.
//   alone     as `common`, but processes with one thread each, and nothing is shared. Each one has a program of its own.
//   alone+    as `blocks`, but processes with one thread each.
//
// A search starts after as many new bytes as live, and after at least 256 MB. In `own`, all arenas together get these 256 MB, and each
// one at least as much as lives in it.
//
// Each run also writes a line to the error output, with the frequency of its processors and with the processors that other programs used
// at the same time. So a disturbed round can be seen.

#define _GNU_SOURCE
#include <linux/perf_event.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { PAGE = 65536, PAGE_WORDS = PAGE / 8, MARK_WORDS = PAGE_WORDS / 64, LIVE_TREES = 64, TREES = 256, TABLE = 4096, MAXIMUM = 16 };
#define REGION_PAGES ((uint32_t)1 << 19) // 32 GB of addresses
#define LEAST_LIMIT ((uint64_t)256 << 20)

typedef struct Value { uint64_t header; struct Value *fields[2]; uint64_t number; } Value; // the header: the new address after a move, or 0

typedef struct Memory {
    struct Memory *parent;
    _Atomic(struct Memory *) joined;
    uint32_t first, last;          // the chain of the pages of an arena
    _Atomic uint64_t taken;        // the bytes since its last search
    uint64_t limit;
} Memory;

typedef struct { _Atomic(Memory *) memory; uint32_t next, live; } Page;
typedef struct { char *next, *end; } Room;

typedef struct Thread {
    int number;
    Room common_room, own_room;
    Memory arena;
    uint32_t free_pages;           // a chain
    Value *trees[LIVE_TREES];
    Value *cache;                  // 16 MB that live to the end, or nothing
    Value *place;                  // where it reads the program
    uint64_t random, sum;
    int owed_reads;                // in eighths
    double longest_own_search, own_search_time;
    long own_searches;
    char padding[128];
} Thread;

static char *region;
static Page *pages;
static uint64_t *marks;
static _Atomic uint32_t used_pages;
static uint32_t common_free;
static pthread_mutex_t free_lock = PTHREAD_MUTEX_INITIALIZER, table_lock = PTHREAD_MUTEX_INITIALIZER;
static Memory common;
static Value *program_root, *table[TABLE];
static Thread threads[MAXIMUM];
static int thread_count, has_arena, has_blocks, has_cache, reads;
static _Atomic long next_question;
static long question_count;

static double read_time(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return time.tv_sec + time.tv_nsec * 1e-9;
}

static void fail(const char *text) { fprintf(stderr, "%s\n", text); exit(1); }

static inline uint32_t find_page(const void *address) { return (uint32_t)(((const char *)address - region) / PAGE); }

static inline Memory *find_memory(Memory *memory) {
    Memory *joined;
    while ((joined = atomic_load_explicit(&memory->joined, memory_order_acquire))) memory = joined;
    return memory;
}

static inline Memory *get_memory(const void *address) {
    return find_memory(atomic_load_explicit(&pages[find_page(address)].memory, memory_order_relaxed));
}

// ------------------------------------------------------------------------------------------------------------------- the pages

static uint32_t take_page(Thread *thread, Memory *memory) {
    uint32_t page = thread->free_pages;
    if (!page) {
        pthread_mutex_lock(&free_lock);
        for (int count = 0; common_free && count < 16; count++) {
            page = common_free;
            common_free = pages[page].next;
            pages[page].next = thread->free_pages;
            thread->free_pages = page;
        }
        pthread_mutex_unlock(&free_lock);
    }
    if (page) {
        thread->free_pages = pages[page].next;
        memset(region + (size_t)page * PAGE, 0, PAGE);
    } else {
        page = atomic_fetch_add(&used_pages, 1);
        if (page >= REGION_PAGES) fail("no free page");
    }
    pages[page].next = 0;
    atomic_store_explicit(&pages[page].memory, memory, memory_order_relaxed);
    if (memory != &common) { // the chain of an arena belongs to one thread
        if (memory->last) pages[memory->last].next = page; else memory->first = page;
        memory->last = page;
    }
    atomic_fetch_add_explicit(&memory->taken, PAGE, memory_order_relaxed);
    return page;
}

static inline Value *allocate(Thread *thread, Memory *memory, Room *room) {
    if (room->next == room->end) {
        room->next = region + (size_t)take_page(thread, memory) * PAGE;
        room->end = room->next + PAGE;
    }
    Value *value = (Value *)room->next;
    room->next += sizeof(Value);
    return value;
}

// ------------------------------------------------------------------------------------------------------------------ the search

typedef struct { Value **items; size_t count, room; } List;

static inline void push(List *list, Value *value) {
    if (list->count == list->room) {
        list->room = list->room ? 2 * list->room : 4096;
        list->items = realloc(list->items, list->room * sizeof(Value *));
    }
    list->items[list->count++] = value;
}

static inline int mark(const Value *value) {
    size_t word = ((const char *)value - region) / 8;
    uint64_t bit = (uint64_t)1 << (word % 64);
    if (marks[word / 64] & bit) return 0;
    marks[word / 64] |= bit;
    return 1;
}

typedef struct { Memory *memory; List list; Room room; Thread *thread; uint64_t live; } Search;

static inline void reach(Search *search, Value *value) {
    if (!value) return;
    if (search->memory != &common && get_memory(value) != search->memory) return; // a value outside of the arena
    if (!mark(value)) return;
    uint32_t page = find_page(value);
    pages[page].live += sizeof(Value);
    search->live += sizeof(Value);
    push(&search->list, value);
}

static inline Value *correct(Value *value) { return value && value->header ? (Value *)value->header : value; }

static void correct_page(uint32_t page) {
    uint64_t *bits = marks + (size_t)page * MARK_WORDS;
    char *start = region + (size_t)page * PAGE;
    for (int word = 0; word < MARK_WORDS; word++)
        for (uint64_t rest = bits[word]; rest; rest &= rest - 1) {
            Value *value = (Value *)(start + (word * 64 + __builtin_ctzll(rest)) * 8);
            for (int field = 0; field < 2; field++) {
                Value *place = correct(value->fields[field]);
                if (place != value->fields[field]) value->fields[field] = place;
            }
        }
}

// Searches an arena, or the common memory together with the live values of all arenas. Only the common memory moves values, and an arena
// moves its own ones. The rooms of the threads end, so no page is half full after it.
static void search_memory(Thread *thread, Memory *memory) {
    Search search = {.memory = memory, .thread = thread};
    int is_common = memory == &common;
    uint32_t last = atomic_load(&used_pages);
    List place = {0}; // the pages of this search, as numbers
#define EACH_PAGE(page) for (uint32_t page = is_common ? 1 : memory->first; is_common ? page < last : page != 0; page = is_common ? page + 1 : pages[page].next)
    EACH_PAGE(page) {
        if (!atomic_load_explicit(&pages[page].memory, memory_order_relaxed)) continue;
        memset(marks + (size_t)page * MARK_WORDS, 0, MARK_WORDS * 8);
        pages[page].live = 0;
        push(&place, (Value *)(uintptr_t)page);
    }
    int first = is_common ? 0 : thread->number, end = is_common ? thread_count : thread->number + 1;
    for (int number = first; number < end; number++) {
        for (int tree = 0; tree < LIVE_TREES; tree++) reach(&search, threads[number].trees[tree]);
        reach(&search, threads[number].cache);
    }
    if (is_common) {
        reach(&search, program_root);
        for (int index = 0; index < TABLE; index++) reach(&search, table[index]);
    }
    while (search.list.count) {
        Value *value = search.list.items[--search.list.count];
        reach(&search, value->fields[0]);
        reach(&search, value->fields[1]);
    }
    // The nearly empty pages: their values go into new pages.
    size_t moved = 0;
    for (size_t index = 0; index < place.count; index++) {
        uint32_t page = (uint32_t)(uintptr_t)place.items[index];
        if (!pages[page].live || pages[page].live >= PAGE / 2) continue;
        if (is_common && get_memory(region + (size_t)page * PAGE) != &common) continue;
        uint64_t *bits = marks + (size_t)page * MARK_WORDS;
        char *start = region + (size_t)page * PAGE;
        for (int word = 0; word < MARK_WORDS; word++)
            for (uint64_t rest = bits[word]; rest; rest &= rest - 1) {
                Value *value = (Value *)(start + (word * 64 + __builtin_ctzll(rest)) * 8);
                Value *copy = allocate(thread, memory, &search.room);
                *copy = *value;
                mark(copy);
                pages[find_page(copy)].live += sizeof(Value);
                value->header = (uint64_t)copy;
            }
        pages[page].live = UINT32_MAX;
        moved++;
    }
    if (moved) {
        last = atomic_load(&used_pages);
        EACH_PAGE(page)
            if (atomic_load_explicit(&pages[page].memory, memory_order_relaxed) && pages[page].live && pages[page].live != UINT32_MAX) correct_page(page);
        for (int number = first; number < end; number++) {
            for (int tree = 0; tree < LIVE_TREES; tree++) threads[number].trees[tree] = correct(threads[number].trees[tree]);
            threads[number].cache = correct(threads[number].cache);
        }
        if (is_common) {
            program_root = correct(program_root);
            for (int number = 0; number < thread_count; number++) threads[number].place = correct(threads[number].place);
            for (int index = 0; index < TABLE; index++) table[index] = correct(table[index]);
        }
    }
    // The pages without a live value become free. The pages of an arena form its chain again.
    if (is_common) {
        for (size_t index = 0; index < place.count; index++) {
            uint32_t page = (uint32_t)(uintptr_t)place.items[index];
            if (pages[page].live && pages[page].live != UINT32_MAX) continue;
            if (get_memory(region + (size_t)page * PAGE) != &common) continue;
            atomic_store_explicit(&pages[page].memory, NULL, memory_order_relaxed);
            pages[page].next = common_free;
            common_free = page;
        }
        for (int number = 0; number < thread_count; number++) threads[number].common_room = (Room){0};
        uint64_t limit = search.live > LEAST_LIMIT ? search.live : LEAST_LIMIT;
        common.limit = limit;
    } else {
        uint32_t page = memory->first;
        memory->first = memory->last = 0;
        while (page) {
            uint32_t next = pages[page].next;
            pages[page].next = 0;
            if (pages[page].live && pages[page].live != UINT32_MAX) {
                if (memory->last) pages[memory->last].next = page; else memory->first = page;
                memory->last = page;
            } else {
                atomic_store_explicit(&pages[page].memory, NULL, memory_order_relaxed);
                pages[page].next = thread->free_pages;
                thread->free_pages = page;
            }
            page = next;
        }
        thread->own_room = (Room){0};
        uint64_t least = LEAST_LIMIT / (uint64_t)thread_count;
        memory->limit = search.live > least ? search.live : least;
    }
    atomic_store(&memory->taken, 0);
    free(search.list.items);
    free(place.items);
}

// ------------------------------------------------------------------------------------------------------- the stop of all threads

static pthread_mutex_t stop_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t stop_change = PTHREAD_COND_INITIALIZER;
static _Atomic int stop_wanted;
static int running;
static double longest_stop, stop_time;
static long stops;

static void wait_for_search(void) { // with the lock
    running--;
    pthread_cond_broadcast(&stop_change);
    while (stop_wanted) pthread_cond_wait(&stop_change, &stop_lock);
    running++;
}

static void pass_check(Thread *thread) {
    if (atomic_load_explicit(&stop_wanted, memory_order_relaxed)) {
        pthread_mutex_lock(&stop_lock);
        if (stop_wanted) wait_for_search();
        pthread_mutex_unlock(&stop_lock);
    }
    if (atomic_load_explicit(&common.taken, memory_order_relaxed) > common.limit) {
        pthread_mutex_lock(&stop_lock);
        if (stop_wanted) wait_for_search();
        else if (common.taken > common.limit) {
            double start = read_time();
            stop_wanted = 1;
            while (running > 1) pthread_cond_wait(&stop_change, &stop_lock);
            search_memory(thread, &common);
            stop_wanted = 0;
            pthread_cond_broadcast(&stop_change);
            double time = read_time() - start;
            if (time > longest_stop) longest_stop = time;
            stop_time += time;
            stops++;
        }
        pthread_mutex_unlock(&stop_lock);
    }
    if (has_arena && atomic_load_explicit(&thread->arena.taken, memory_order_relaxed) > thread->arena.limit) {
        double start = read_time();
        search_memory(thread, &thread->arena);
        double time = read_time() - start;
        if (time > thread->longest_own_search) thread->longest_own_search = time;
        thread->own_search_time += time;
        thread->own_searches++;
    }
}

// --------------------------------------------------------------------------------------------------------------------- the work

static inline uint64_t next_random(uint64_t *state) {
    uint64_t value = *state;
    value ^= value << 13, value ^= value >> 7, value ^= value << 17;
    return *state = value;
}

// The check at each write of a reference. The slow part, the join, does not occur in this work.
static __attribute__((noinline)) void join(Memory *memory, Memory *holder) { atomic_store_explicit(&memory->joined, holder, memory_order_release); }

static inline void write_checked(Value *holder, int field, Value *value) {
    Memory *outer = atomic_load_explicit(&pages[find_page(value)].memory, memory_order_relaxed);
    Memory *inner = atomic_load_explicit(&pages[find_page(holder)].memory, memory_order_relaxed);
    if (__builtin_expect(outer != inner, 0) && find_memory(outer) != &common) join(outer, inner);
    holder->fields[field] = value;
}

static Value *make_tree(Thread *thread, Memory *memory, Room *room, int depth) {
    Value *left = depth ? make_tree(thread, memory, room, depth - 1) : NULL;
    Value *right = depth ? make_tree(thread, memory, room, depth - 1) : NULL;
    Value *value = allocate(thread, memory, room);
    Value *place = thread->place;
    for (thread->owed_reads += reads; thread->owed_reads >= 8; thread->owed_reads -= 8) {
        uint64_t random = next_random(&thread->random);
        thread->sum += place->number;
        place = place->fields[random >> 63];
        if (!place) place = program_root;
    }
    thread->place = place;
    value->number = thread->sum;
    value->fields[0] = left;
    value->fields[1] = right;
    if (left) { // two writes into a value that exists
        if (has_arena) {
            write_checked(value, 0, right);
            write_checked(value, 1, left);
        } else {
            *(Value *volatile *)&value->fields[0] = right;
            *(Value *volatile *)&value->fields[1] = left;
        }
    }
    return value;
}

static void end_block(Thread *thread) {
    Memory *arena = &thread->arena;
    if (arena->first) {
        pages[arena->last].next = thread->free_pages;
        thread->free_pages = arena->first;
    }
    arena->first = arena->last = 0;
    atomic_store_explicit(&arena->taken, 0, memory_order_relaxed);
    thread->own_room = (Room){0};
    memset(thread->trees, 0, sizeof thread->trees);
}

static void answer_question(Thread *thread, long number) {
    Memory *memory = has_arena ? &thread->arena : &common;
    Room *room = has_arena ? &thread->own_room : &thread->common_room;
    for (int tree = 0; tree < TREES; tree++) {
        thread->trees[tree % LIVE_TREES] = make_tree(thread, memory, room, 6);
        pass_check(thread);
    }
    Value *result = make_tree(thread, &common, &thread->common_room, 2);
    pthread_mutex_lock(&table_lock);
    table[number % TABLE] = result;
    pthread_mutex_unlock(&table_lock);
    if (has_blocks) end_block(thread);
    pass_check(thread);
}

static pthread_barrier_t *start_barrier;

static void *run_thread(void *argument) {
    Thread *thread = argument;
    pthread_barrier_wait(start_barrier);
    while (1) {
        long number = atomic_fetch_add(&next_question, 1);
        if (number >= question_count) break;
        answer_question(thread, number);
    }
    pthread_mutex_lock(&stop_lock);
    running--;
    pthread_cond_broadcast(&stop_change);
    pthread_mutex_unlock(&stop_lock);
    return NULL;
}

typedef struct { double time, processor_time, longest_stop, stop_time, longest_own, own_time, memory, cycles; long stops, own_searches; } Result;

// Counts the cycles of this process and of its threads that start later. The answer is -1 when the system does not allow it.
static int count_cycles(void) {
    struct perf_event_attr event = {.type = PERF_TYPE_HARDWARE, .size = sizeof event, .config = PERF_COUNT_HW_CPU_CYCLES, .inherit = 1, .exclude_kernel = 1, .exclude_hv = 1};
    return (int)syscall(SYS_perf_event_open, &event, 0, -1, -1, 0);
}

// The seconds that all processors of the machine worked since its start.
static double read_busy_time(void) {
    FILE *file = fopen("/proc/stat", "r");
    long long user = 0, nice = 0, system = 0;
    if (!file || fscanf(file, "cpu %lld %lld %lld", &user, &nice, &system) != 3) fail("no /proc/stat");
    fclose(file);
    return (double)(user + nice + system) / (double)sysconf(_SC_CLK_TCK);
}

static void prepare(int count) {
    region = mmap(NULL, (size_t)REGION_PAGES * PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    pages = mmap(NULL, REGION_PAGES * sizeof(Page), PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    marks = mmap(NULL, (size_t)REGION_PAGES * MARK_WORDS * 8, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    if (region == MAP_FAILED || pages == MAP_FAILED || marks == MAP_FAILED) fail("no memory");
    used_pages = 1; // page 0 stands for no page
    common.limit = LEAST_LIMIT;
    thread_count = count;
    for (int number = 0; number < count; number++) {
        threads[number].number = number;
        threads[number].random = 88172645463325252u + 1000003u * (uint64_t)number;
        threads[number].arena.parent = &common;
        uint64_t limit = LEAST_LIMIT / (uint64_t)count;
        threads[number].arena.limit = limit;
    }
}

static double get_processor_time(void) {
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    return usage.ru_utime.tv_sec + usage.ru_utime.tv_usec * 1e-6 + usage.ru_stime.tv_sec + usage.ru_stime.tv_usec * 1e-6;
}

// One process with `count` threads, which answers `questions` questions.
static Result run_process(int count, long questions, pthread_barrier_t *barrier) {
    prepare(count);
    question_count = questions;
    int read_count = reads;
    reads = 0;
    program_root = make_tree(&threads[0], &common, &threads[0].common_room, 22); // 8.4 million values, 268 MB
    reads = read_count;
    uint64_t live = (uint64_t)8388607 * sizeof(Value);
    for (int number = 0; number < count; number++) {
        Thread *thread = &threads[number];
        thread->place = program_root;
        if (!has_cache) continue;
        thread->cache = make_tree(thread, has_arena ? &thread->arena : &common, has_arena ? &thread->own_room : &thread->common_room, 18);
        live += has_arena ? 0 : (uint64_t)524287 * sizeof(Value);
        atomic_store(&thread->arena.taken, 0);
    }
    common.limit = live;
    atomic_store(&common.taken, 0);
    running = count;
    pthread_barrier_t own_barrier;
    if (!barrier) pthread_barrier_init(&own_barrier, NULL, count + 1);
    start_barrier = barrier ? barrier : &own_barrier;
    pthread_t handles[MAXIMUM];
    double processor = get_processor_time();
    int counter = count_cycles();
    for (int number = 0; number < count; number++) pthread_create(&handles[number], NULL, run_thread, &threads[number]);
    if (!barrier) pthread_barrier_wait(start_barrier);
    double start = read_time();
    for (int number = 0; number < count; number++) pthread_join(handles[number], NULL);
    Result result = {.time = read_time() - start, .processor_time = get_processor_time() - processor};
    long long cycles = 0;
    result.cycles = counter >= 0 && read(counter, &cycles, sizeof cycles) == sizeof cycles ? (double)cycles : 0;
    result.longest_stop = longest_stop, result.stop_time = stop_time, result.stops = stops;
    for (int number = 0; number < count; number++) {
        if (threads[number].longest_own_search > result.longest_own) result.longest_own = threads[number].longest_own_search;
        result.own_time += threads[number].own_search_time;
        result.own_searches += threads[number].own_searches;
    }
    struct rusage usage;
    getrusage(RUSAGE_SELF, &usage);
    result.memory = usage.ru_maxrss / 1048576.0;
    return result;
}

typedef struct { const char *name; int has_arena, has_blocks, has_cache, is_alone; } Form;
static const Form forms[] = {{"common", 0, 0, 0, 0}, {"own", 1, 0, 0, 0}, {"blocks", 1, 1, 0, 0}, {"common+", 0, 0, 1, 0}, {"own+", 1, 0, 1, 0}, {"alone", 0, 0, 0, 1}, {"alone+", 1, 1, 0, 1}};
enum { FORMS = 7 };

// Each run has processes of its own, so no run sees the memory of another one.
static Result run_form(const Form *form, int count, long questions) {
    Result *results = mmap(NULL, 65536, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    pthread_barrier_t *barrier = (pthread_barrier_t *)(results + MAXIMUM);
    int processes = form->is_alone ? count : 1;
    pthread_barrierattr_t shared;
    pthread_barrierattr_init(&shared);
    pthread_barrierattr_setpshared(&shared, PTHREAD_PROCESS_SHARED);
    pthread_barrier_init(barrier, &shared, processes + 1);
    fflush(stdout);
    for (int number = 0; number < processes; number++)
        if (!fork()) {
            has_arena = form->has_arena, has_blocks = form->has_blocks, has_cache = form->has_cache;
            results[number] = run_process(form->is_alone ? 1 : count, questions / processes, form->is_alone ? barrier : NULL);
            _exit(0);
        }
    double start = 0;
    if (form->is_alone) pthread_barrier_wait(barrier), start = read_time();
    for (int number = 0, status; number < processes; number++)
        if (wait(&status) < 0 || status) fail("a run failed");
    Result result = results[0];
    for (int number = 1; number < processes; number++) {
        result.processor_time += results[number].processor_time;
        result.memory += results[number].memory;
        result.cycles += results[number].cycles;
        result.stop_time += results[number].stop_time;
        result.stops += results[number].stops;
        if (results[number].longest_stop > result.longest_stop) result.longest_stop = results[number].longest_stop;
    }
    if (form->is_alone) result.time = read_time() - start; // the last process, with its end
    munmap(results, 65536);
    return result;
}

static int compare_numbers(const void *left, const void *right) {
    double difference = *(const double *)left - *(const double *)right;
    return (difference > 0) - (difference < 0);
}

static double find_median(double *numbers, int count) {
    qsort(numbers, count, sizeof(double), compare_numbers);
    return count % 2 ? numbers[count / 2] : (numbers[count / 2 - 1] + numbers[count / 2]) / 2;
}

// ------------------------------------------------------------------------------------------------- the single steps, on one thread

static void fill_arena(Thread *thread, size_t bytes) {
    for (size_t count = 0; count < bytes; count += sizeof(Value)) allocate(thread, &thread->arena, &thread->own_room);
}

static void measure_steps(void) {
    prepare(1);
    has_arena = 1;
    Thread *thread = &threads[0];
    enum { VALUES = 1024, PASSES = 20000 };
    static Value *values[VALUES];
    for (int index = 0; index < VALUES; index++) values[index] = allocate(thread, &thread->arena, &thread->own_room);
    double best[2] = {1e9, 1e9};
    for (int round = 0; round < 10; round++) {
        double start = read_time();
        for (int pass = 0; pass < PASSES / 10; pass++)
            for (int index = 0; index < VALUES; index++) *(Value *volatile *)&values[index]->fields[0] = values[(index + pass) % VALUES];
        double middle = read_time();
        for (int pass = 0; pass < PASSES / 10; pass++)
            for (int index = 0; index < VALUES; index++) {
                write_checked(values[index], 0, values[(index + pass) % VALUES]);
                __asm__ volatile("" : : : "memory");
            }
        double end = read_time();
        double count = (double)VALUES * (PASSES / 10);
        if ((middle - start) / count < best[0]) best[0] = (middle - start) / count;
        if ((end - middle) / count < best[1]) best[1] = (end - middle) / count;
    }
    printf("a write without the check %.2f ns, with the check %.2f ns (best of 10)\n", best[0] * 1e9, best[1] * 1e9);
    end_block(thread);
    double blocks[2][21], joins[2][21];
    size_t sizes[2] = {(size_t)PAGE, (size_t)1 << 30};
    for (int size = 0; size < 2; size++)
        for (int round = 0; round < 21; round++) {
            fill_arena(thread, sizes[size]);
            double start = read_time();
            end_block(thread);
            blocks[size][round] = read_time() - start;
            if (round >= 5 && size == 1) { blocks[size][round] = blocks[size][round % 5]; joins[size][round] = joins[size][round % 5]; continue; }
            fill_arena(thread, sizes[size]);
            start = read_time();
            join(&thread->arena, &common);
            joins[size][round] = read_time() - start;
            atomic_store(&thread->arena.joined, NULL);
            end_block(thread);
        }
    for (int size = 0; size < 2; size++)
        printf("%s: the end of a block %.0f ns, a join %.0f ns (median)\n", size ? "1 GB" : "64 KB", find_median(blocks[size], 21) * 1e9, find_median(joins[size], 21) * 1e9);
    Thread *other = thread;
    double start = read_time();
    long count = 1000000;
    for (long index = 0; index < count; index++) {
        allocate(other, &other->arena, &other->own_room);
        end_block(other);
    }
    printf("a block with one value: %.0f ns, with the clear of its page (mean of %ld)\n", (read_time() - start) / count * 1e9, count);
}

int main(int count, char **arguments) {
    if (count < 3) fail("say the rounds and the largest count of threads");
    int rounds = atoi(arguments[1]), largest = atoi(arguments[2]);
    long questions = count > 3 ? atol(arguments[3]) : 6000;
    reads = count > 4 ? atoi(arguments[4]) : 3;
    if (rounds > 15 || largest > MAXIMUM) fail("at most 15 rounds and 16 threads");
    if (!fork()) { measure_steps(); fflush(stdout); _exit(0); }
    wait(NULL);
    printf("%ld questions of 1 MB, %d reads for each 8 values, the median of %d rounds\n", questions, reads, rounds);
    printf("| form | threads | time | range | processor time | against 1 thread of `common` | searches that stop all | their time | the longest | searches of arenas | their time | memory |\n");
    printf("|---|---|---|---|---|---|---|---|---|---|---|---|\n");
    static Result results[FORMS][5][15];
    for (int round = 0; round < rounds; round++)
        for (int form = 0; form < FORMS; form++)
            for (int step = 0; 1 << step <= largest; step++) {
                double start = read_time(), busy = read_busy_time(), load[1];
                struct rusage before, after;
                getrusage(RUSAGE_CHILDREN, &before);
                getloadavg(load, 1);
                Result result = results[form][step][round] = run_form(&forms[form], 1 << step, questions);
                getrusage(RUSAGE_CHILDREN, &after);
                double own = (after.ru_utime.tv_sec - before.ru_utime.tv_sec) + (after.ru_stime.tv_sec - before.ru_stime.tv_sec)
                    + (after.ru_utime.tv_usec - before.ru_utime.tv_usec + after.ru_stime.tv_usec - before.ru_stime.tv_usec) * 1e-6;
                fprintf(stderr, "round %d %s %d: %.2f s, %.2f GHz, others used %.1f processors, load before %.1f\n", round + 1, forms[form].name, 1 << step,
                        result.time, result.cycles / result.processor_time * 1e-9, (read_busy_time() - busy - own) / (read_time() - start), load[0]);
            }
    double base = 0;
    for (int form = 0; form < FORMS; form++)
        for (int step = 0; 1 << step <= largest; step++) {
            double numbers[8][15];
            for (int round = 0; round < rounds; round++) {
                Result *result = &results[form][step][round];
                double fields[8] = {result->time, result->processor_time, result->stops, result->stop_time, result->longest_stop, result->own_searches, result->own_time, result->memory};
                for (int field = 0; field < 8; field++) numbers[field][round] = fields[field];
            }
            double time = find_median(numbers[0], rounds);
            if (!base) base = time;
            printf("| %s | %d | %.2f s | %.2f to %.2f | %.1f s | %.2f | %.0f | %.2f s | %.0f ms | %.0f | %.2f s | %.2f GB |\n", forms[form].name, 1 << step, time,
                   numbers[0][0], numbers[0][rounds - 1], find_median(numbers[1], rounds), base / time, find_median(numbers[2], rounds), find_median(numbers[3], rounds),
                   find_median(numbers[4], rounds) * 1e3, find_median(numbers[5], rounds), find_median(numbers[6], rounds), find_median(numbers[7], rounds));
        }
    // The value for the decision: the same count of threads, in the same round.
    static const int pairs[][2] = {{4, 3}, {1, 0}, {2, 0}, {2, 6}, {0, 5}};
    for (int step = 0; 1 << step <= largest; step++)
        for (size_t pair = 0; pair < sizeof pairs / sizeof *pairs; pair++) {
            double numbers[15];
            for (int round = 0; round < rounds; round++) numbers[round] = results[pairs[pair][1]][step][round].time / results[pairs[pair][0]][step][round].time;
            double median = find_median(numbers, rounds);
            printf("%2d threads: `%s` is %.2f times as fast as `%s` (%.2f to %.2f)\n", 1 << step, forms[pairs[pair][0]].name, median, forms[pairs[pair][1]].name, numbers[0], numbers[rounds - 1]);
        }
    return 0;
}
