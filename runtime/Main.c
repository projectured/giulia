#include "Runtime.h"
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

void read_numbers(int64_t *numbers, size_t count) {
    if (fread(numbers, sizeof *numbers, count, stdin) != count) fail("the request is not complete");
}

void write_numbers(const int64_t *numbers, size_t count) {
    if (fwrite(numbers, sizeof *numbers, count, stdout) != count || fflush(stdout) != 0) fail("cannot write an answer");
}

void *allocate(size_t count, size_t size) {
    void *memory = calloc(count ? count : 1, size);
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

// The process that starts this one can ignore or block a signal, and this one gets the same setting.
// A test could then run over its time limit.
static void reset_signals(void) {
    sigset_t none;
    sigemptyset(&none);
    sigprocmask(SIG_SETMASK, &none, NULL);
    for (int number = 1; number < 32; number++) signal(number, SIG_DFL);
}

int main(int argument_count, char **arguments) {
    if (argument_count == 3 && strcmp(arguments[1], "run-tests") == 0) {
        reset_signals();
        run_tests(arguments[2]);
        return 0;
    }
    return run_client(argument_count - 1, arguments + 1);
}
