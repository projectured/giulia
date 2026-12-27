// Starts the server, which is a program of the language. Its machine code is in the folder `server` of the store, or else in the folder
// `seed` beside this executable: the file `code` with the blocks, and the file `table` with 64-bit numbers: the header, and then a slot
// and an offset for each function.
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
static char code_folder[4200];          // with a `/` at its end

// The address of the marks of the functions of the compiler. The function `n` has the slot `part_count + 1 - n`, so its mark is the
// byte `n` at this address.
char *get_marks(void) {
    return (char *)program.table - header.part_count;
}

// The version of the run process, which is this program too. The results of tests hold only for it.
const char *get_runtime_version(void) { return RUNTIME_VERSION; }

// The small run process inside this program (`ExecutableBytes.S`).
extern const char executable_run_process[], executable_run_process_end[];

// The bytes of the small run process, which `giulia build` copies to the start of each executable, and their size.
const char *get_executable_run_process(int64_t *size) {
    *size = executable_run_process_end - executable_run_process;
    return executable_run_process;
}

static void describe_fault(void) {
    int64_t size;
    const char *text = get_fault_reason(&size);
    fwrite(text, 1, size, stderr);
    fflush(stderr);
}

// The folder of the machine code of the server.
const char *get_code_folder(void) { return code_folder; }

// The working folder is the store. A store that has its own server has it in its folder `server`.
static void find_code_folder(void) {
    if (access("server/table", F_OK) == 0) {
        if (!getcwd(code_folder, 4096)) fail("cannot find the folder of the store");
        strcat(code_folder, "/server/");
        return;
    }
    ssize_t size = readlink("/proc/self/exe", code_folder, 4096);
    char *end = size > 0 ? memrchr(code_folder, '/', size) : NULL;
    if (!end) fail("cannot find the folder of this program");
    strcpy(end, "/seed/");
}

static void open_code(void) {
    char path[4300];
    find_code_folder();
    snprintf(path, sizeof path, "%stable", code_folder);
    int table = open(path, O_RDONLY | O_CLOEXEC);
    if (table < 0 || !read_bytes(table, &header, sizeof header)) fail(path);
    snprintf(path, sizeof path, "%scode", code_folder);
    program = open_program(path, header.slot_count);
    program.add_waiting_calls = NULL;   // the code of a seed is that of an executable
    read_entries(&program, table, header.entry_count);
    read_names(&program, table);
    close(table);
}

_Noreturn void start_server(const char *folder) {
    if (mkdir(folder, 0755) < 0 && errno != EEXIST) fail(folder);
    if (chdir(folder) < 0) fail(folder);
    open_code();
    errno = 0;
    signal(SIGPIPE, SIG_IGN);           // a connection that an agent closed is no fault
    signal(SIGCHLD, SIG_DFL);
    prepare_calls(SERVER_MEMORY_LIMIT);
    watch_free_memory(MEMORY_LIMIT, SYSTEM_RESERVE);
    pid_t server = getpid();
    char *state = allocate(header.state_size, 1), *next_state = allocate(header.state_size, 1);
    enum Outcome outcome = call_function(&program, header.make_caller, header.make_slot, state, NULL, 0);
    if (outcome != COMPLETE) {
        if (getpid() == server) fprintf(stderr, "the server can not run: ");
        describe_fault();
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
        describe_fault();
        if (getpid() != server) _exit(100);
        fputc('\n', stderr);
        usleep(100000);                 // the same event can come again
    }
}
