// What does a copy of the editor cost, when it stands still for an hour while the editor works on? The program holds the live values of the editor,
// which `write-live-values.jl` wrote, and presses keys. A key makes 4.7 MB of new values in the pages of `search-memory.c`. Of these, it puts
// 28,800 in the place of old values of one document, as a key of the editor does, and the others are dead. The search follows the rules of
// the run process (decisions 91, 92, 95 and 97):
//   - It starts after as many bytes of new values as are alive, and at least 256 MB.
//   - It moves no value out of a page that a copy shares, and no value that a value in a shared page points to.
//   - It gives free pages back to the system, beyond as many as the program can take until the next search.
//
// Run: cc -O2 -pthread -o /tmp/long-copy probe/long-copy.c
//   /tmp/long-copy <file of values> [<key>=<number> ...]
// Keys: keys (how many the program presses), documents (1: all keys edit one document, 79: each key edits the next of 79 documents), copy (0: none,
// 1: a copy that only stands still, 2: a copy that first searches its own memory and gives each free page back, 3: the program searches and gives each
// free page back before the copy), forks (how often to measure the time of `fork` first), at (the bytes of new values, in
// megabytes, at the moment of the copy; 255 is just before a search), new (kilobytes of values that a key makes), and threads (that wait during the
// copy).
//
// The memory is the sum over the pages with the values, the marks and the table of the pages. A page that two processes share counts one time.
#define main search_memory_main
#include "search-memory.c"
#undef main
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <sys/prctl.h>

static int key_count = 3600, document_count = 1, copy_kind = 0, copy_at = 128, new_kilobytes = 4813, thread_count = 8, fork_count = 0;

// ── the memory of a process ────────────────────────────────────────────────────────────────────────────────────────────────────────────
typedef struct { Word start, end; } Range;
static Range ranges[8]; static int range_count;
static void *reserve_alone(size_t size) {               // with a page behind it that no other memory can join
    char *memory = reserve(size + 4096);
    if (mprotect(memory + size, 4096, PROT_NONE)) fail("mprotect");
    ranges[range_count++] = (Range){(Word)memory, (Word)memory + size};
    return memory;
}
typedef struct { double share, own, resident, tables; } Memory;                           // in megabytes
static Memory read_memory(pid_t process) {
    char path[64], line[400]; Memory memory = {0}; int is_counted = 0; Word start, end; double kilobytes;
    snprintf(path, sizeof path, "/proc/%d/smaps", process); FILE *file = fopen(path, "r");
    if (!file) fail("cannot read the memory of the process");
    while (fgets(line, sizeof line, file)) {
        if (sscanf(line, "%lx-%lx ", &start, &end) == 2) { is_counted = 0; for (int i = 0; i < range_count; i++) is_counted |= start >= ranges[i].start && start < ranges[i].end; }
        else if (!is_counted) continue;
        else if (sscanf(line, "Pss: %lf", &kilobytes) == 1) memory.share += kilobytes / 1024;
        else if (sscanf(line, "Rss: %lf", &kilobytes) == 1) memory.resident += kilobytes / 1024;
        else if (sscanf(line, "Private_Dirty: %lf", &kilobytes) == 1 || sscanf(line, "Private_Clean: %lf", &kilobytes) == 1) memory.own += kilobytes / 1024;
    }
    fclose(file);
    snprintf(path, sizeof path, "/proc/%d/status", process); file = fopen(path, "r");
    while (fgets(line, sizeof line, file)) if (sscanf(line, "VmPTE: %lf", &kilobytes) == 1) memory.tables = kilobytes / 1024;
    fclose(file);
    return memory;
}

// ── the search beside a copy ───────────────────────────────────────────────────────────────────────────────────────────────────────────
static uint8_t *shared_pages, *dirty_pages;
static Word find_shared(void) {                         // asks the kernel which pages another process has too
    static uint64_t entries[PAGE / 4096 * 256]; Word count = 0;
    int file = open("/proc/self/pagemap", O_RDONLY);
    if (file < 0) fail("cannot read /proc/self/pagemap");
    for (Word first = 0; first < page_count; first += 256) {
        if (pread(file, entries, sizeof entries, ((Word)region + first * PAGE) / 4096 * 8) != sizeof entries) fail("cannot read the pages");
        for (Word page = first; page < first + 256 && page < page_count; page++) {
            int is_found = 0;
            for (Word part = 0; part < PAGE / 4096; part++) { uint64_t entry = entries[(page - first) * (PAGE / 4096) + part]; is_found |= (entry >> 63 & 1) && !(entry >> 56 & 1); }
            shared_pages[page] = is_found && pages[page].state != UNUSED; count += shared_pages[page];
            if (is_found) pages[page].is_fixed = 1;
        }
    }
    close(file);
    return count;
}
static void mark_beside_copy(void) {                    // `mark_values`, and a value that a shared page points to does not move
    Word ring[RING] = {0}, value; int at = 0, left;
    for (;;) {
        TAKE(ring, at, left, value, BEFORE)
        const Type *type = &types[read_type(value)];
        add_live(value);
        int is_shared_page = shared_pages[find_page(value)];
        if (type->kind == WEAK) { pages[find_page(value)].has_weak = 1; if (is_shared_page && *(Word *)value) pages[find_page(*(Word *)value)].is_fixed = 1; }
        else FOR_EACH_PLACE(value, type, { if (*place) { if (is_shared_page) pages[find_page(*place)].is_fixed = 1; if (mark(*place)) work[work_count++] = *place; } });
    }
}
static void correct_changed_pointers(void) {            // a write of a pointer that did not change would copy a shared page
    for (Word page = 0; page < page_count; page++) {
        if (pages[page].is_emptied || pages[page].live == 0 || pages[page].state == LARGE_REST) continue;
        FOR_EACH_MARKED(page, { FOR_EACH_PLACE(value, &types[read_type(value)], { if (*place && pages[find_page(*place)].is_emptied) *place = *(Word *)(*place - 8); }); });
    }
}
typedef struct { double all; Word live, moved, shared, used, given; } Beside;
static Beside search_beside_copy(Word *variables, int keeps_room) {
    Report report = {0}; Beside beside = {0}; double start = get_time();
    for (Word page = 0; page < page_count; page++) dirty_pages[page] |= pages[page].state != UNUSED;
    beside.shared = find_shared();
    read_stack(0, 0); clear_marks(); work_count = 0;
    for (Word page = 0; page < page_count; page++) pages[page].live = 0;
    for (Word i = 0; i < root_count; i++) if (mark(variables[i])) work[work_count++] = variables[i];
    mark_beside_copy(); clear_weak(0);
    report.moved = empty_pages(page_count); close_room(&moved_room);
    if (report.moved) { correct_changed_pointers(); for (Word i = 0; i < root_count; i++) variables[i] = get_moved(variables[i]); }
    double before = get_time();                         // the probe itself must know where each value is now
    if (report.moved) for (uint32_t i = 1; i <= value_count; i++) addresses[i] = get_moved(addresses[i]);
    start += get_time() - before;
    for (Word page = 0; page < page_count; page++) dirty_pages[page] |= pages[page].state != UNUSED;
    free_pages(&report);
    Word room = keeps_room ? (report.live > (Word)start_megabytes << 20 ? report.live : (Word)start_megabytes << 20) / PAGE : 0;
    for (Word page = 0; page < page_count; page++) {
        if (pages[page].state != UNUSED || !dirty_pages[page]) continue;
        if (room) { room--; continue; }
        if (madvise(region + page * PAGE, PAGE, MADV_DONTNEED)) fail("madvise");
        dirty_pages[page] = 0; beside.given++;
    }
    beside.all = get_time() - start; beside.live = report.live; beside.moved = report.moved; beside.used = report.used;
    return beside;
}

static void give_marks_back(void) {                     // a part of 4 KB of the marks belongs to 4 pages
    for (Word first = 0; first < page_count; first += 4) {
        int is_used = 0; for (Word page = first; page < first + 4; page++) is_used |= pages[page].state != UNUSED;
        if (!is_used && madvise((char *)marks + first * (PAGE / 64), 4096, MADV_DONTNEED)) fail("madvise");
    }
}

// ── the keys ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static uint32_t *parent_starts, *parents, *parent_words;                                  // for each value, the values that point to it, and in which word
static void find_parents(void) {
    parent_starts = calloc((size_t)value_count + 2, 4); parents = malloc(4 * (size_t)pointer_count + 4); parent_words = malloc(4 * (size_t)pointer_count + 4);
    for (uint32_t i = 0; i < pointer_count; i++) if (pointers[i]) parent_starts[pointers[i] + 1]++;
    for (uint32_t i = 1; i <= value_count + 1; i++) parent_starts[i] += parent_starts[i - 1];
    uint32_t *next = malloc(4 * ((size_t)value_count + 2)); memcpy(next, parent_starts, 4 * ((size_t)value_count + 2)); Word at = 0;
    for (uint32_t i = 1; i <= value_count; i++) FOR_EACH_PLACE(addresses[i], &types[value_table[3 * (size_t)(i - 1)]], {
        uint32_t target = pointers[at++];
        if (target) { parents[next[target]] = i; parent_words[next[target]++] = (uint32_t)(place - (Word *)addresses[i]); }
    });
    free(next);
}
// The values that a key replaces in each document. For the first document, the file says which values the last key of the editor made. In another
// document it is as many of the values that only this document reaches.
enum { REPLACED = 28800, SHARED = -1 };
static uint32_t **document_values, *document_counts, shared_count;
static void find_documents(void) {
    int32_t *owner = calloc((size_t)value_count + 1, 4); uint32_t *line = malloc(8 * ((size_t)value_count + 1)), first = 0, last = 0;
    Word *starts = malloc(8 * ((size_t)value_count + 1)), at = 0;
    for (uint32_t i = 1; i <= value_count; i++) { starts[i] = at; FOR_EACH_PLACE(addresses[i], &types[value_table[3 * (size_t)(i - 1)]], { (void)place; at++; }); }
    for (uint32_t i = 1; i <= root_count; i++) { owner[i] = i; line[last++] = i; }
    while (first < last) {                              // a value comes at most two times: with its first document, and when a second one reaches it
        uint32_t i = line[first++], end = i < value_count ? starts[i + 1] : pointer_count;
        for (Word j = starts[i]; j < end; j++) {
            uint32_t target = pointers[j]; if (!target || owner[target] == owner[i] || owner[target] == SHARED) continue;
            owner[target] = owner[target] ? SHARED : owner[i]; line[last++] = target;
        }
    }
    document_values = calloc(root_count, sizeof *document_values); document_counts = calloc(root_count, 4);
    for (uint32_t i = 0; i < root_count; i++) document_values[i] = malloc(4 * REPLACED + 400);
    for (uint32_t i = root_count + 1; i <= value_count; i++) {
        shared_count += owner[i] == SHARED;
        if (owner[i] <= 0 || (owner[i] == 1 && !(value_table[3 * (size_t)(i - 1) + 2] & 4))) continue;
        uint32_t document = owner[i] - 1; if (document_counts[document] < REPLACED) document_values[document][document_counts[document]++] = i;
    }
    free(owner); free(line); free(starts);
}
static Room key_room; static Word since;                                                  // the bytes of new values after the last search
static void press_key(int key) {
    uint32_t document = key % document_count, count = document_counts[document], *values = document_values[document];
    Word bytes = 0, all = (Word)new_kilobytes << 10, step = all / (count + 1), next = step;
    for (uint32_t i = 0; i < count; i++) {
        Word old = addresses[values[i]], size = get_size(old), value = allocate(&key_room, size);
        memcpy((char *)value - 8, (char *)old - 8, size); addresses[values[i]] = value; bytes += size;
        while (bytes < next) bytes += get_size(make_dead_value(&key_room));
        next += step;
    }
    while (bytes < all) bytes += get_size(make_dead_value(&key_room));
    for (uint32_t i = 0; i < count; i++)
        for (uint32_t at = parent_starts[values[i]]; at < parent_starts[values[i] + 1]; at++) ((Word *)addresses[parents[at]])[parent_words[at]] = addresses[values[i]];
    since += bytes;
}

// ── the copy ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static pthread_barrier_t barrier;
static void *wait_thread(void *data) { (void)data; pthread_barrier_wait(&barrier); pthread_barrier_wait(&barrier); return 0; }
static pid_t copy_process; static int copy_pipe[2], end_pipe[2];
static void make_copy(Word *variables) {
    pthread_t threads[64]; pthread_barrier_init(&barrier, 0, thread_count + 1);
    for (int i = 0; i < thread_count; i++) pthread_create(&threads[i], 0, wait_thread, 0);
    pthread_barrier_wait(&barrier); usleep(1000);
    if (pipe(copy_pipe) || pipe(end_pipe)) fail("pipe");
    double *times = malloc(8 * ((size_t)fork_count + 1));
    for (int i = 0; i < fork_count; i++) {
        double at = get_time(); pid_t process = fork(); if (process == 0) { pause(); _exit(0); }
        times[i] = get_time() - at; kill(process, SIGKILL); waitpid(process, 0, 0);
    }
    if (fork_count) { double median = find_median(times, fork_count); printf("  `fork` with %.0f MB in memory: median %.2f ms, least %.2f, most %.2f, of %d\n", read_memory(getpid()).resident, median, times[0], times[fork_count - 1], fork_count); }
    double before = get_time();
    if (copy_kind == 3) { search_beside_copy(variables, 0); since = 0; give_marks_back(); before = get_time() - before; printf("  the search before the copy: %.1f ms\n", before); }
    double start = get_time(); copy_process = fork(); double time = get_time() - start;
    if (copy_process == 0) {
        prctl(PR_SET_PDEATHSIG, SIGKILL); double at = get_time();
        if (copy_kind == 2) {
            search_beside_copy(variables, 0);
            give_marks_back();
            madvise(work, (size_t)1 << 32, MADV_DONTNEED);
        }
        at = get_time() - at;
        if (write(copy_pipe[1], &at, sizeof at) != sizeof at) _exit(1);
        char byte; if (read(end_pipe[0], &byte, 1) != 1) _exit(1);
        search_beside_copy(variables, 0); check_values(variables);                         // the copy still has the values of its start
        _exit(0);
    }
    if (copy_process < 0) fail("fork");
    double search; if (read(copy_pipe[0], &search, sizeof search) != sizeof search) fail("the copy failed");
    pthread_barrier_wait(&barrier); for (int i = 0; i < thread_count; i++) pthread_join(threads[i], 0);
    Memory program = read_memory(getpid()), copy = read_memory(copy_process);
    printf("  the copy: the program stands still for %.2f ms, with %.0f MB in memory; %s%.1f ms; own memory of the copy %.1f MB, and %.1f MB of tables; it has %.0f MB in memory\n", time, program.resident,
           copy_kind == 2 ? "the copy searches its memory in " : "the copy is ready after ", search, copy.own, copy.tables, copy.resident);
}

int main(int count, char **arguments) {
    if (count < 2) fail("long-copy <file of values> and <key>=<number>");
    struct { const char *key; int *number; } keys[] = {{"keys", &key_count}, {"documents", &document_count}, {"copy", &copy_kind}, {"at", &copy_at}, {"new", &new_kilobytes}, {"threads", &thread_count}, {"forks", &fork_count}};
    for (int i = 2; i < count; i++) {
        char *value = strchr(arguments[i], '='); int is_known = 0;
        if (!value) fail("an argument has the form <key>=<number>");
        *value = 0;
        for (size_t k = 0; k < sizeof keys / sizeof *keys; k++) if (!strcmp(keys[k].key, arguments[i])) { *keys[k].number = atoi(value + 1); is_known = 1; }
        if (!is_known) fail("an unknown key");
    }
    setvbuf(stdout, 0, _IOLBF, 0);
    region = reserve_alone(REGION); marks = reserve_alone(REGION / 64); pages = reserve_alone(PAGES * sizeof(Page)); work = reserve_alone((size_t)1 << 32);
    held = reserve((size_t)1 << 24); shared_pages = calloc(PAGES, 1); dirty_pages = calloc(PAGES, 1);
    madvise(region, REGION, MADV_NOHUGEPAGE);
    read_values(arguments[1]); fill_region(0, 25, 0, 0); find_parents(); find_documents();
    Word *variables = malloc(8 * (size_t)root_count);
    for (uint32_t i = 0; i < root_count; i++) variables[i] = addresses[i + 1];
    search_beside_copy(variables, 1);

    if (document_count < 1 || (uint32_t)document_count > root_count) fail("no such count of documents");
    printf("%d keys, %d of %u documents change, copy=%d at %d MB of new values; a key replaces %u values; %u values belong to more than one document\n", key_count, document_count, root_count, copy_kind, copy_at,
           document_counts[document_count - 1], shared_count);
    double *times = malloc(sizeof(double) * (key_count / 10 + 10)), key_time = 0, late_time = 0; int searches_count = 0, key = 0; Beside beside = {0};
    int shown[] = {0, 54, 108, 540, key_count}, next_shown = 0;
    // Two searches come before the copy, so that the pages have the state of a program that worked for some time.
    for (int before = 0; before < 2 || since < (Word)copy_at << 20; key++) {
        press_key(key);
        if (before < 2 && since >= (Word)start_megabytes << 20) { close_room(&key_room); search_beside_copy(variables, 1); since = 0; before++; }
    }
    if (copy_kind) { close_room(&key_room); make_copy(variables); }
    for (int pressed = 0; ; pressed++, key++) {
        if (next_shown < 5 && pressed == shown[next_shown]) {
            Memory program = read_memory(getpid()), copy = {0}; if (copy_kind) copy = read_memory(copy_process);
            printf("  after %5d keys: %6.1f MB for all processes; own memory of the program %6.1f, of the copy %5.1f; %3lu searches; pages %.1f MB, moved %.2f MB, shared %.1f MB\n",
                   pressed, program.share + copy.share, program.own, copy.own, (Word)searches_count, to_megabytes(beside.used * PAGE), to_megabytes(beside.moved), to_megabytes(beside.shared * PAGE));
            while (next_shown < 5 && shown[next_shown] == pressed) next_shown++;
        }
        if (pressed == key_count) break;
        double start = get_time(); press_key(key); double time = get_time() - start;
        if (pressed < 54) key_time += time / 54; else late_time += time / (key_count - 54);
        if (since >= (Word)start_megabytes << 20) { close_room(&key_room); beside = search_beside_copy(variables, 1); times[searches_count++] = beside.all; since = 0; }
    }
    close_room(&key_room); search_beside_copy(variables, 1); check_values(variables);
    if (copy_kind) {
        int status; if (write(end_pipe[1], "x", 1) != 1) fail("pipe");
        waitpid(copy_process, &status, 0); if (status) fail("the copy lost a value");
        beside = search_beside_copy(variables, 1); Memory program = read_memory(getpid());
        printf("  after the end of the copy and one search: %.1f MB, %.1f MB live in %.1f MB of pages, moved %.1f MB\n", program.share, to_megabytes(beside.live), to_megabytes(beside.used * PAGE), to_megabytes(beside.moved));
    }
    double median = find_median(times, searches_count);
    printf("  a search: median %.1f ms, least %.1f, most %.1f, of %d; a key: %.2f ms for the first 54 after the copy, then %.2f ms\n", median, times[0], times[searches_count - 1], searches_count, key_time, late_time);
    return 0;
}
