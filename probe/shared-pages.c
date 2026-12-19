// Shows whether a process can ask the kernel which of its pages it still shares with a copy of itself. `/proc/self/pagemap` has 8 bytes for each
// page of 4 KB: bit 63 says that the page is in memory, and bit 56 that only this process maps it. A process and its copy each read their own
// pages, before and after the copy writes one page and gives another one back, and after the copy ends.
// With `huge`, the pages lie in a huge page of 2 MB. The last line gives the time of one read of the bits of 256 MB of pages in use.
// Run: cc -O2 probe/shared-pages.c -o /tmp/shared-pages && /tmp/shared-pages && /tmp/shared-pages huge
#define _GNU_SOURCE
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { SMALL_PAGE = 4096, HUGE_PAGE = 2 << 20, MEASURED = 256 << 20 };

static int pagemap;

static uint64_t read_entry(const char *address) {
    uint64_t entry = 0;
    if (pread(pagemap, &entry, 8, (uintptr_t)address / SMALL_PAGE * 8) != 8) exit(1);
    return entry;
}

static const char *get_state(const char *address) {
    uint64_t entry = read_entry(address);
    if (!(entry >> 63 & 1)) return "absent";
    return entry >> 56 & 1 ? "only here" : "shared";
}

static void show(const char *moment, const char *region) {
    printf("%-30s page 0: %-9s  page 1: %-9s  page 2: %s\n", moment, get_state(region), get_state(region + SMALL_PAGE),
           get_state(region + 2 * SMALL_PAGE));
    fflush(stdout);
}

static void wait_for(int file) {
    char byte;
    if (read(file, &byte, 1) != 1) exit(1);
}

static void tell(int file) {
    if (write(file, "x", 1) != 1) exit(1);
}

static double get_seconds(void) {
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    return now.tv_sec + now.tv_nsec * 1e-9;
}

int main(int argument_count, char **arguments) {
    int is_huge = argument_count > 1 && strcmp(arguments[1], "huge") == 0;
    pagemap = open("/proc/self/pagemap", O_RDONLY);
    char *area = mmap(NULL, 2 * HUGE_PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    char *region = (char *)(((uintptr_t)area + HUGE_PAGE - 1) & ~(uintptr_t)(HUGE_PAGE - 1));
    madvise(region, HUGE_PAGE, is_huge ? MADV_HUGEPAGE : MADV_NOHUGEPAGE);
    memset(region, 1, is_huge ? HUGE_PAGE : 3 * SMALL_PAGE);
    char line[256];
    FILE *rollup = fopen("/proc/self/smaps_rollup", "r");
    while (fgets(line, sizeof line, rollup))
        if (strncmp(line, "AnonHugePages", 13) == 0) printf("%s", line);
    fclose(rollup);
    show("parent, before the copy", region);
    int to_copy[2], to_parent[2];
    if (pipe(to_copy) < 0 || pipe(to_parent) < 0) return 1;
    pid_t copy = fork();
    if (copy == 0) {
        close(pagemap);
        pagemap = open("/proc/self/pagemap", O_RDONLY);
        show("copy, after the copy", region);
        region[0] = 2;
        madvise(region + 2 * SMALL_PAGE, SMALL_PAGE, MADV_DONTNEED);
        show("copy, after its write", region);
        tell(to_parent[1]);
        wait_for(to_copy[0]);
        _exit(0);
    }
    show("parent, after the copy", region);
    wait_for(to_parent[0]);
    show("parent, after the write", region);
    tell(to_copy[1]);
    waitpid(copy, NULL, 0);
    show("parent, after the copy ended", region);

    char *pages = mmap(NULL, MEASURED, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    memset(pages, 1, MEASURED);
    uint64_t *entries = malloc(MEASURED / SMALL_PAGE * 8);
    double start = get_seconds();
    if (pread(pagemap, entries, MEASURED / SMALL_PAGE * 8, (uintptr_t)pages / SMALL_PAGE * 8) != MEASURED / SMALL_PAGE * 8) return 1;
    double seconds = get_seconds() - start;
    int64_t only_here = 0;
    for (int64_t index = 0; index < MEASURED / SMALL_PAGE; index++) only_here += entries[index] >> 56 & 1;
    printf("one read of the bits of 256 MB of pages: %.2f ms, %lld of %d pages only here\n", seconds * 1e3, (long long)only_here,
           MEASURED / SMALL_PAGE);
    return 0;
}
