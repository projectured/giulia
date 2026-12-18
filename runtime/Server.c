// Starts the server, which is a program of the language. The folder `seed` beside this executable has its machine code: the file `code`
// with the blocks, and the file `table` with 64-bit numbers: the header, and then a slot and an offset for each function.
//
// The server makes copies of this process for its requests. A copy ends inside of `advance`. When it stops at a fault instead, it
// writes why, and ends with another exit code than 0. The server takes a fault of its own as an event that it could not handle, and goes on.

#include "Runtime.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count;
    int64_t part_count;                 // the first slots are the functions of the compiler
    int64_t make_slot, make_caller;     // `make_state`, and the offset of the code for its signature
    int64_t advance_slot, advance_caller;
    int64_t state_size;
} ServerHeader;

static ServerHeader header;
static Program program;

// The address of the marks of the functions of the compiler. The function `n` has the slot `part_count + 1 - n`, so its mark is the
// byte `n` at this address.
char *get_marks(void) {
    return (char *)program.table - header.part_count;
}

// The version of the run process, which is this program too. The results of tests hold only for it.
const char *get_runtime_version(void) { return RUNTIME_VERSION; }

static void describe_fault(enum Outcome outcome) {
    int64_t size;
    const char *text = get_fault(&size);
    if (outcome == STACK_FULL) fprintf(stderr, "the stack is full");
    else fwrite(text, 1, size, stderr);
    fflush(stderr);
}

static void open_seed(void) {
    static char path[4200];
    ssize_t size = readlink("/proc/self/exe", path, 4096);
    char *end = size > 0 ? memrchr(path, '/', size) : NULL;
    if (!end) fail("cannot find the folder of this program");
    strcpy(end, "/seed/table");
    int table = open(path, O_RDONLY | O_CLOEXEC);
    if (table < 0 || !read_bytes(table, &header, sizeof header)) fail(path);
    strcpy(end, "/seed/code");
    program = open_program(path, header.slot_count);
    read_entries(&program, table, header.entry_count);
    close(table);
}

_Noreturn void start_server(const char *folder) {
    open_seed();
    if (mkdir(folder, 0755) < 0 && errno != EEXIST) fail(folder);
    if (chdir(folder) < 0) fail(folder);
    errno = 0;
    signal(SIGPIPE, SIG_IGN);           // a connection that an agent closed is no fault
    signal(SIGCHLD, SIG_DFL);
    prepare_calls(MEMORY_LIMIT);
    pid_t server = getpid();
    char *state = allocate(header.state_size, 1), *next_state = allocate(header.state_size, 1);
    enum Outcome outcome = call_function(&program, header.make_caller, header.make_slot, state, NULL, 0);
    if (outcome != COMPLETE) {
        if (getpid() == server) fprintf(stderr, "the server can not run: ");
        describe_fault(outcome);
        if (getpid() == server) fputc('\n', stderr);
        _exit(getpid() == server ? 1 : 100);
    }
    for (;;) {
        outcome = call_function(&program, header.advance_caller, header.advance_slot, next_state, state, 0);
        if (outcome == COMPLETE) {
            char *old_state = state;
            state = next_state;
            next_state = old_state;
            continue;
        }
        describe_fault(outcome);
        if (getpid() != server) _exit(100);
        fputc('\n', stderr);
        usleep(100000);                 // the same event can come again
    }
}
