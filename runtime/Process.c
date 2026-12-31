// The helpers of each run process: the reads and the writes of a file, the memory of C, and the end of the process with an error. Both
// `giulia` and the small run process of an executable have them (`compile.sh`).

#include "Runtime.h"
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

// Reads exactly `size` bytes. Gives false when the file ends before.
bool read_bytes(int file, void *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = read(file, bytes, size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0 && errno != ECONNRESET) fail("cannot read");
        if (count <= 0) {
            errno = 0;                  // the end of the other process is no error of the system
            return false;
        }
        bytes = (char *)bytes + count;
        size -= count;
    }
    return true;
}

// Reads a part of the request, which must be complete.
void read_request(void *bytes, size_t size) {
    if (!read_bytes(STDIN_FILENO, bytes, size)) fail("the request is not complete");
}

int64_t read_number(void) {
    int64_t number;
    read_request(&number, sizeof number);
    return number;
}

Text *read_text(void) {
    int64_t count = read_number();
    Text *text = allocate(1, sizeof *text + count + 1);
    text->count = count;
    read_request(text->bytes, count);
    return text;
}

void write_bytes(int file, const void *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = write(file, bytes, size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0) fail("cannot write");
        bytes = (const char *)bytes + count;
        size -= count;
    }
}

void empty_file(int file) {
    int nothing = open("/dev/null", O_RDWR | O_CLOEXEC);
    if (nothing < 0 || dup3(nothing, file, 0) < 0) fail("cannot open /dev/null");
    close(nothing);
}

int take_answer_file(void) {
    int file = open("/dev/null", O_RDWR | O_CLOEXEC);       // the first free number, which then gets the standard output
    if (file < 0 || dup3(STDOUT_FILENO, file, O_CLOEXEC) < 0) fail("cannot open /dev/null");
    empty_file(STDOUT_FILENO);
    return file;
}

void *allocate(size_t count, size_t size) {
    void *memory = calloc(count ? count : 1, size ? size : 1);
    if (!memory) fail("cannot get memory");
    return memory;
}

void *allocate_object(int64_t type, size_t size) {
    char *memory = allocate(1, HEADER_SIZE + size);
    *(int64_t *)memory = type;
    return memory + HEADER_SIZE;
}

void free_object(void *object) { free((char *)object - HEADER_SIZE); }

void *reallocate(void *memory, size_t size) {
    memory = realloc(memory, size);
    if (!memory) fail("cannot get memory");
    return memory;
}

void *map_memory(size_t size, int protection, int flags) {
    void *memory = mmap(NULL, size, protection, flags | MAP_ANONYMOUS, -1, 0);
    if (memory == MAP_FAILED) fail("cannot get memory");
    return memory;
}

int make_copy(void) {
    int copy = fork();
    if (copy < 0) fail("cannot make a copy of the process");
    return copy;
}

bool has_log;

// After `poll`, a pipe takes PIPE_BUF bytes without a wait. The output of a server can be a pipe that nobody reads, or that its reader closed.
void write_log(const char *text, int64_t size) {
    struct pollfd output = {STDERR_FILENO, POLLOUT, 0};
    while (size > 0 && poll(&output, 1, 0) > 0) {
        ssize_t count = write(STDERR_FILENO, text, size < PIPE_BUF ? size : PIPE_BUF);
        if (count < 0 && errno != EINTR) return;
        if (count > 0) text += count, size -= count;
    }
}

static struct { bool *mark; pid_t process; } failure;

void mark_failure(bool *mark) {
    failure.mark = mark;
    failure.process = getpid();
}

_Noreturn void fail(const char *message) {
    if (failure.mark && failure.process == getpid()) *failure.mark = true;
    const char *format = errno ? "%s: %s\n" : "%s\n", *reason = strerror(errno);
    if (has_log) {
        char text[PATH_MAX + 200];
        int size = snprintf(text, sizeof text, format, message, reason);
        write_log(text, size < (int)sizeof text ? size : (int)sizeof text - 1);
    } else {
        fprintf(stderr, format, message, reason);
    }
    _Exit(100);
}
