// What an early release costs: the probe of step 1 of the plan plan/pending/a-part-of-a-program-runs-without-a-search.md, part 3.
//
//   cc -O2 -o /tmp/early-release-costs probe/early-release-costs.c && /tmp/early-release-costs
//
// A call makes some values of 48 bytes, writes and reads each one, and returns. The program compares three ways to give memory:
//
//   none    the values lie one after the other in pages of 64 KB, through 256 MB, and then from the start again, as between two searches. A page is
//           cleared before its next use. The time of the search itself is not in it.
//   A       the call keeps the place of the room at its start, clears what it used at its end, and gives the place back. When it took more pages,
//           it goes back to the first one.
//   C       the same with a second room for the values that end with the call. The place of this room lies in the machine beside that of the first.
//
// Each number is the median of 21 rounds, in ns for one call. `noinline` keeps the call, and the machine lies behind a pointer, as in a program.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>

enum { PAGE = 1 << 16, VALUE = 48, ROUNDS = 21 };
static const size_t REGION = (size_t)256 << 20;

typedef struct {
    char *next, *end;                   // the ordinary room
    char *local_next, *local_end;       // the room of the values that end with their call
    char *region;
    size_t page;                        // the page of the ordinary room
    int64_t searches;
} Machine;

static int64_t read_clock(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return (int64_t)time.tv_sec * 1000000000 + time.tv_nsec;
}

static __attribute__((noinline)) char *take_page(Machine *machine, int is_cleared) {
    machine->page = (machine->page + 1) % (REGION / PAGE);
    char *page = machine->region + machine->page * PAGE;
    if (is_cleared) memset(page, 0, PAGE);
    return page;
}

static inline char *allocate(Machine *machine, int is_cleared) {
    if (machine->next + VALUE > machine->end) {
        machine->next = take_page(machine, is_cleared);
        machine->end = machine->next + PAGE;
    }
    char *value = machine->next;
    machine->next += VALUE;
    return value;
}

static inline char *allocate_local(Machine *machine) {
    if (machine->local_next + VALUE > machine->local_end) {
        machine->local_next = take_page(machine, 1);
        machine->local_end = machine->local_next + PAGE;
    }
    char *value = machine->local_next;
    machine->local_next += VALUE;
    return value;
}

#define USE(value, index, before) \
    do { ((int64_t *)(value))[0] = (index); ((int64_t *)(value))[1] = (int64_t)(before); sum += ((int64_t *)(value))[2] + (index); } while (0)

static __attribute__((noinline)) int64_t call_none(Machine *machine, int64_t count) {
    int64_t sum = 0;
    char *before = NULL;
    for (int64_t index = 0; index < count; index++) {
        char *value = allocate(machine, 1);
        USE(value, index, before);
        before = value;
    }
    return sum + (before != NULL);
}

static __attribute__((noinline)) int64_t call_a(Machine *machine, int64_t count) {
    char *next = machine->next, *end = machine->end;
    size_t page = machine->page;
    int64_t searches = machine->searches, sum = 0;
    char *before = NULL;
    for (int64_t index = 0; index < count; index++) {
        char *value = allocate(machine, 1);
        USE(value, index, before);
        before = value;
    }
    if (machine->searches == searches) {
        char *last = machine->page == page ? machine->next : end;
        memset(next, 0, last - next);
        machine->next = next;
        machine->end = end;
        machine->page = page;
    }
    return sum + (before != NULL);
}

static __attribute__((noinline)) int64_t call_c(Machine *machine, int64_t count) {
    char *next = machine->local_next, *end = machine->local_end;
    size_t page = machine->page;
    int64_t searches = machine->searches, sum = 0;
    char *before = NULL;
    for (int64_t index = 0; index < count; index++) {
        char *value = allocate_local(machine);
        USE(value, index, before);
        before = value;
    }
    if (machine->searches == searches) {
        char *last = machine->page == page ? machine->local_next : end;
        memset(next, 0, last - next);
        machine->local_next = next;
        machine->local_end = end;
        machine->page = page;
    }
    return sum + (before != NULL);
}

static int compare(const void *a, const void *b) { return (*(const double *)a > *(const double *)b) - (*(const double *)a < *(const double *)b); }

int main(void) {
    char *region = mmap(NULL, REGION, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (region == MAP_FAILED) return 1;
    memset(region, 1, REGION);          // the system gave each page before the first round
    memset(region, 0, REGION);
    int64_t (*calls[])(Machine *, int64_t) = {call_none, call_a, call_c};
    static volatile int64_t total;
    printf("values in a call   none      A      C   (ns for one call, median of %d rounds)\n", ROUNDS);
    for (int64_t count = 0; count <= 10000; count = count ? 10 * count : 1) {
        double medians[3];
        for (int form = 0; form < 3; form++) {
            double times[ROUNDS];
            int64_t passes = 4000000 / (count + 20);
            for (int round = 0; round < ROUNDS; round++) {
                Machine machine = {region, region + PAGE, region + PAGE, region + 2 * PAGE, region, 1, 0};
                memset(region, 0, 2 * PAGE);
                Machine *volatile address = &machine;
                int64_t start = read_clock();
                for (int64_t pass = 0; pass < passes; pass++) total += calls[form](address, count);
                times[round] = (double)(read_clock() - start) / passes;
            }
            qsort(times, ROUNDS, sizeof *times, compare);
            medians[form] = times[ROUNDS / 2];
        }
        printf("%16ld %6.1f %6.1f %6.1f\n", (long)count, medians[0], medians[1], medians[2]);
    }
    return 0;
}
