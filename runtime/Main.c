#include "Runtime.h"
#include <errno.h>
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

void *allocate(size_t count, size_t size) {
    void *memory = calloc(count ? count : 1, size ? size : 1);
    if (!memory) fail("cannot get memory");
    return memory;
}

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

_Noreturn void fail(const char *message) {
    fprintf(stderr, errno ? "%s: %s\n" : "%s\n", message, strerror(errno));
    _Exit(100);
}

int main(int argument_count, char **arguments) {
    run_executable(argument_count, arguments);
    if (argument_count == 3 && strcmp(arguments[1], "run-tests") == 0) {
        run_tests(arguments[2]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "run-functions") == 0) {
        run_functions(arguments[2]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "run-instance") == 0) {
        run_instance(arguments[2]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "compare-test-runs") == 0) {
        compare_test_runs(arguments[2]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "start") == 0) start_server(arguments[2]);
    if (argument_count == 2 && strcmp(arguments[1], "runtime-version") == 0) return puts(RUNTIME_VERSION) == EOF;
    return run_client(argument_count - 1, arguments + 1);
}
