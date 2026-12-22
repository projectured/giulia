// How a copy of a process gives up what it shares with the process outside of its own memory. `copy-outside.c` and `window-copy.c` use it. The copy
// calls `give_up_outside` before it does anything else, while only one thread runs. Each file keeps its number:
//
//   an ordinary file or a folder       the same file, opened again at the same position. `/proc/self/fd` also opens a file that was deleted or renamed.
//   a pipe with both ends here         a new pipe
//   another pipe, or a socket          an end that the other side closed
//   a terminal, /dev/null and such     stays
//   another device                     /dev/null
//   a counter, a timer                 a new one with the same count, or with the same rest of time
//   a list of waits (epoll)            a new list with the same entries
//   a list of watched files (inotify)  a new list, which is empty: the kernel does not say which files the old one had
//   each other kind                    a file that gives an error at each use
//   memory of a device that both see   empty memory of the copy
//   other memory that both see         memory of the copy with the same contents. Memory that nobody can write here stays.
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/eventfd.h>
#include <sys/inotify.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/timerfd.h>
#include <unistd.h>

typedef struct { int files, ends, pipes, devices, counters, lists, others, failed, memories; double copied, emptied; } Outside;      // counts, and megabytes

static void replace_file(int file, int new, int on_exec) { dup2(new, file); fcntl(file, F_SETFD, on_exec); if (new != file) close(new); }
static uint64_t read_information(int file, const char *key, int base) {
    char path[64], line[256]; uint64_t value = 0; snprintf(path, sizeof path, "/proc/self/fdinfo/%d", file); FILE *information = fopen(path, "r");
    while (information && fgets(line, sizeof line, information)) if (!strncmp(line, key, strlen(key))) value = strtoull(line + strlen(key), 0, base);
    if (information) fclose(information);
    return value;
}

static void give_up_files(int (*is_kept)(int file), Outside *outside) {
    enum { FILES = 4096, ENTRIES = 1024 };
    static struct { int list, file; struct epoll_event event; } entries[ENTRIES]; static int list[FILES], is_done[FILES]; int count = 0, entry_count = 0;
    DIR *folder = opendir("/proc/self/fd"); struct dirent *entry;
    while ((entry = readdir(folder)) && count < FILES) if (entry->d_name[0] != '.' && atoi(entry->d_name) != dirfd(folder) && !is_kept(atoi(entry->d_name))) list[count++] = atoi(entry->d_name);
    closedir(folder); memset(is_done, 0, sizeof is_done);
    for (int i = 0; i < count; i++) {
        int file = list[i], new = -1, flags = fcntl(file, F_GETFL), on_exec = fcntl(file, F_GETFD); struct stat state; char path[64], target[300] = "", line[256];
        if (is_done[i] || fstat(file, &state)) continue;
        snprintf(path, sizeof path, "/proc/self/fd/%d", file); ssize_t size = readlink(path, target, sizeof target - 1); target[size > 0 ? size : 0] = 0;
        if (S_ISREG(state.st_mode) || S_ISDIR(state.st_mode)) {
            new = open(path, flags & ~(O_CREAT | O_EXCL | O_TRUNC | O_NOFOLLOW)); outside->files++;
            if (new >= 0) lseek(new, lseek(file, 0, SEEK_CUR), SEEK_SET); else outside->failed++;
        } else if (S_ISFIFO(state.st_mode) || S_ISSOCK(state.st_mode)) {
            int other = -1; struct stat found;
            for (int j = i + 1; S_ISFIFO(state.st_mode) && j < count && other < 0; j++)
                if (!fstat(list[j], &found) && found.st_ino == state.st_ino && found.st_dev == state.st_dev && (fcntl(list[j], F_GETFL) & O_ACCMODE) != (flags & O_ACCMODE)) other = j;
            int pair[2];
            if (other >= 0) {
                int is_reader = (flags & O_ACCMODE) == O_RDONLY, other_flags = fcntl(list[other], F_GETFL), other_on_exec = fcntl(list[other], F_GETFD);
                if (pipe(pair)) { outside->failed++; continue; }
                fcntl(pair[!is_reader], F_SETFL, flags & O_NONBLOCK); fcntl(pair[is_reader], F_SETFL, other_flags & O_NONBLOCK);
                replace_file(list[other], pair[is_reader], other_on_exec); new = pair[!is_reader]; is_done[other] = 1; outside->pipes++;
            } else {
                if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair)) { outside->failed++; continue; }
                close(pair[1]); new = pair[0]; fcntl(new, F_SETFL, flags & O_NONBLOCK); outside->ends++;
            }
        } else if (S_ISCHR(state.st_mode)) {
            if (isatty(file) || major(state.st_rdev) == 1) continue;                       // 1: /dev/null, /dev/zero and the like
            new = open("/dev/null", O_RDWR); outside->devices++;
        } else if (strstr(target, "[eventfd]")) {
            new = eventfd(read_information(file, "eventfd-count:", 16), flags & O_NONBLOCK ? EFD_NONBLOCK : 0); outside->counters++;
        } else if (strstr(target, "[timerfd]")) {
            struct itimerspec rest = {0}; timerfd_gettime(file, &rest); new = timerfd_create(read_information(file, "clockid:", 10), flags & O_NONBLOCK ? TFD_NONBLOCK : 0); outside->counters++;
            if (!rest.it_value.tv_sec && !rest.it_value.tv_nsec && read_information(file, "ticks:", 10)) rest.it_value.tv_nsec = 1;      // it is over, and nobody read it
            timerfd_settime(new, 0, &rest, 0);
        } else if (strstr(target, "[eventpoll]")) {
            snprintf(path, sizeof path, "/proc/self/fdinfo/%d", file); FILE *information = fopen(path, "r"); unsigned events; unsigned long data; int waited;
            while (information && fgets(line, sizeof line, information) && entry_count < ENTRIES)
                if (sscanf(line, "tfd: %d events: %x data: %lx", &waited, &events, &data) == 3) { entries[entry_count].list = file; entries[entry_count].file = waited; entries[entry_count].event.events = events; entries[entry_count++].event.data.u64 = data; }
            if (information) fclose(information);
            new = epoll_create1(0); outside->lists++;
        } else if (strstr(target, "inotify")) { new = inotify_init1(flags & O_NONBLOCK ? IN_NONBLOCK : 0); outside->lists++;
        } else outside->others++;
        if (new < 0) new = open("/", O_PATH);                                             // each read and write gives an error
        replace_file(file, new, on_exec);
    }
    for (int i = 0; i < entry_count; i++) epoll_ctl(entries[i].list, EPOLL_CTL_ADD, entries[i].file, &entries[i].event);      // when each file has its new meaning
}

static void give_up_memory(int (*is_kept_memory)(uintptr_t start), Outside *outside) {
    typedef struct { uintptr_t start, end; int protection, is_device; } Memory;
    static Memory memories[8192]; int count = 0; char line[600]; FILE *maps = fopen("/proc/self/maps", "r");
    while (maps && fgets(line, sizeof line, maps) && count < 8192) {
        char rights[8]; int at = 0; Memory *memory = &memories[count];
        if (sscanf(line, "%lx-%lx %7s %*s %*s %*s %n", &memory->start, &memory->end, rights, &at) != 3 || rights[3] != 's' || rights[1] != 'w' || is_kept_memory(memory->start)) continue;
        memory->protection = (rights[0] == 'r' ? PROT_READ : 0) | PROT_WRITE | (rights[2] == 'x' ? PROT_EXEC : 0);
        memory->is_device = (!strncmp(line + at, "/dev/", 5) && strncmp(line + at, "/dev/shm/", 9) && strncmp(line + at, "/dev/zero", 9)) || !strncmp(line + at, "anon_inode:", 11);
        count++;
    }
    if (maps) fclose(maps);
    int own = open("/proc/self/mem", O_RDONLY);                                            // a read of a page that is not there gives an error here, and no signal
    for (int i = 0; i < count; i++) {
        size_t size = memories[i].end - memories[i].start; char *copy = mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
        if (copy == MAP_FAILED) { outside->failed++; continue; }
        if (memories[i].is_device) outside->emptied += size / 1048576.0;
        else { for (size_t at = 0; at < size; at += 4096) if (pread(own, copy + at, 4096, memories[i].start + at) != 4096) break; outside->copied += size / 1048576.0; }
        if (mprotect(copy, size, memories[i].protection) || mremap(copy, size, size, MREMAP_MAYMOVE | MREMAP_FIXED, (void *)memories[i].start) == MAP_FAILED) outside->failed++;
        outside->memories++;
    }
    close(own);
}

static inline Outside give_up_outside(int (*is_kept)(int file), int (*is_kept_memory)(uintptr_t start)) {
    Outside outside = {0};
    give_up_memory(is_kept_memory, &outside);
    give_up_files(is_kept, &outside);
    return outside;
}
static inline const char *describe_outside(const Outside *outside) {
    static char text[400];
    snprintf(text, sizeof text, "%d files, %d ends, %d own pipes, %d devices, %d counters, %d lists, %d others, %d failed; %d pieces of memory: %.1f MB copied, %.1f MB emptied", outside->files, outside->ends,
             outside->pipes, outside->devices, outside->counters, outside->lists, outside->others, outside->failed, outside->memories, outside->copied, outside->emptied);
    return text;
}
