// Starts the server, which is a program of the language. Its machine code is in the folder `server` of the store, or else in the folder
// `seed` beside this executable: the file `code` with the blocks, and the file `table` with 64-bit numbers: the header, and then a slot
// and an offset for each function.
//
// The server makes copies of this process for its requests. A copy ends inside of `advance`. When it stops at a fault instead, it
// writes why, and ends with another exit code than 0. The server takes a fault of its own as an event that it could not handle, and goes on.
//
// The server of a store needs the program `giulia` of its version, which the folder of the store has too. So each start of such a store goes on in this file.

#include "File.h"
#include "Samples.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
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
enum { PATH_SIZE = 4200 };
static LARGE_TABLE(code_folder) char code_folder[PATH_SIZE];     // with a `/` at its end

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
    write_log(text, size);
}

// The folder of the machine code of the server.
const char *get_code_folder(void) { return code_folder; }

// The path of a file in the folder of this program.
static void find_program_path(char path[PATH_SIZE], const char *name) {
    ssize_t size = readlink("/proc/self/exe", path, 4096);
    char *end = size > 0 ? memrchr(path, '/', size) : NULL;
    if (!end) fail("cannot find the folder of this program");
    strcpy(end + 1, name);
}

static void copy_file(const char *path, const char *new_path) {
    char bytes[65536];
    int file = open(path, O_RDONLY | O_CLOEXEC), new_file = open(new_path, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
    if (file < 0 || new_file < 0) fail(file < 0 ? path : new_path);
    ssize_t count;
    while ((count = read(file, bytes, sizeof bytes)) > 0) {
        if (write_file(new_file, bytes, count, -1) != count) fail(new_path);
    }
    if (count < 0) fail(path);
    close(file);
    close(new_file);
}

static void copy_tools(void) {
    char path[PATH_SIZE], new_path[PATH_SIZE];
    find_program_path(path, "tools/");
    FileNames names = read_file_names(open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC));
    if (names.count == 0) return;
    if (mkdir("tools.new", 0755) < 0 && errno != EEXIST) fail("tools.new");
    size_t size = strlen(path);
    for (int64_t index = 0; index < names.count; index++) {
        snprintf(path + size, sizeof path - size, "%s", names.texts[index]);
        snprintf(new_path, sizeof new_path, "tools.new/%s", names.texts[index]);
        copy_file(path, new_path);
    }
    free_file_names(&names);
    if (rename("tools.new", "tools") < 0) fail("tools");
}

// Copies the files that `parser/compiler-groups` names, such as `compiler/Parser.gl`, to the same places in the store. They are the files of the branches `giulia-compiler` and
// `giulia-parser`. The lists come last, so after a start that ended early, the next one copies all of them again.
static void copy_parser(void) {
    char path[PATH_SIZE], name[PATH_SIZE];
    find_program_path(path, "parser/compiler-groups");
    FILE *names = fopen(path, "re");
    if (!names) return;
    while (fgets(name, sizeof name, names)) {
        name[strcspn(name, "\n")] = 0;
        char *end = strrchr(name, '/');
        if (!end) continue;
        *end = 0;
        if (mkdir(name, 0755) < 0 && errno != EEXIST) fail(name);
        *end = '/';
        find_program_path(path, name);
        copy_file(path, name);
    }
    fclose(names);
    find_program_path(path, "parser/compiler-groups");
    copy_file(path, "parser/compiler-groups");
    find_program_path(path, "parser/groups");
    copy_file(path, "parser/groups.new");
    if (rename("parser/groups.new", "parser/groups") < 0) fail("parser/groups");
}

// The server reads the tools of an agent and the files of the branch `giulia-parser` from the folder of the program that runs. A store has its own program after its
// first start. So a start from a clone copies the files into a store that has none.
static void copy_files_of_clone(void) {
    char path[PATH_SIZE];
    find_program_path(path, "server/groups");
    if (access(path, F_OK) < 0) return;
    if (access("tools", F_OK) < 0) copy_tools();
    if (access("parser/groups", F_OK) < 0) copy_parser();
}

static bool has_same_bytes(const char *path, const char *other_path) {
    char bytes[65536], other_bytes[65536];
    int file = open(path, O_RDONLY | O_CLOEXEC), other = open(other_path, O_RDONLY | O_CLOEXEC);
    ssize_t count, other_count;
    do {
        count = read(file, bytes, sizeof bytes);
        other_count = read(other, other_bytes, sizeof other_bytes);
    } while (count > 0 && count == other_count && memcmp(bytes, other_bytes, count) == 0);
    close(file);
    close(other);
    return count == 0 && other_count == 0;
}

// Whether this program is the file `giulia` of the store, also when a person started it over a link.
static bool is_program_of_store(const char *path, const char *store_path) {
    struct stat status, store_status;
    if (strcmp(path, store_path) == 0) return true;
    return stat("/proc/self/exe", &status) == 0 && stat("giulia", &store_status) == 0 && status.st_dev == store_status.st_dev && status.st_ino == store_status.st_ino;
}

// Whether this program has the version that the server of the store needs. `server/Seed.gl` writes the file at the first start.
static bool is_needed_version(void) {
    char version[sizeof RUNTIME_VERSION] = "";
    int file = open("server/runtime-version", O_RDONLY | O_CLOEXEC);
    if (file < 0) return false;
    bool is_needed = read(file, version, sizeof version - 1) > 0 && strcmp(version, RUNTIME_VERSION) == 0;
    close(file);
    return is_needed;
}

// Puts this program into the store. When another server has the store open, nothing changes, and the start ends later with this reason.
static void write_program_of_store(void) {
    int lock = open("lock", O_RDWR | O_CREAT | O_CLOEXEC, 0644);
    if (lock < 0) fail("lock");
    if (flock(lock, LOCK_EX | LOCK_NB) == 0) {
        copy_file("/proc/self/exe", "giulia.new");
        if (chmod("giulia.new", 0755) < 0 || rename("giulia.new", "giulia") < 0) fail("giulia");
    }
    close(lock);
}

// Goes on as the file `giulia` of a store that has its own server. So the server runs with the program of its version, and it keeps its program when a person
// compiles the one of the clone again. A store without its own server runs the code beside the program that the person started.
static void run_program_of_store(void) {
    if (access("server/table", F_OK) < 0) return;
    char clone[PATH_SIZE], variable[PATH_SIZE + 16], path[PATH_SIZE] = "", store_path[PATH_SIZE];
    if (!getcwd(store_path, 4096) || readlink("/proc/self/exe", path, 4096) < 0) fail("cannot find the folder of the store");
    strcat(store_path, "/giulia");
    if (is_program_of_store(path, store_path)) return;
    if (!has_same_bytes("/proc/self/exe", "giulia")) {
        if (access("giulia", F_OK) < 0 || is_needed_version()) {
            write_program_of_store();
        } else {
            fprintf(stderr, "This start runs %s, which belongs to the server of this store.\n", store_path);
            // A store without the version can come from a first start with a `giulia` that was too old. For each other store, the copy would be wrong.
            if (access("server/runtime-version", F_OK) < 0) {
                fprintf(stderr, "If a command fails with `could not load symbol`, stop the server, run `cp %s %s`, and start the server again.\n", path, store_path);
            }
        }
    }
    // The later rounds of a first start read the source of the clone. The process keeps its number.
    find_program_path(clone, "");
    snprintf(variable, sizeof variable, "%d %s", (int)getpid(), clone);
    if (setenv("GIULIA_CLONE", variable, 1) < 0) fail("GIULIA_CLONE");
    execl("giulia", "giulia", "start", ".", NULL);
    fail("cannot run the giulia of the store");
}

// Removes the folder of a clone that this process did not write, such as the value that a person set.
static void check_clone_variable(void) {
    const char *variable = getenv("GIULIA_CLONE");
    char start[16];
    int size = snprintf(start, sizeof start, "%d ", (int)getpid());
    if (variable && strncmp(variable, start, size) != 0) unsetenv("GIULIA_CLONE");
}

// The working folder is the store. A store that has its own server has it in its folder `server`.
static void find_code_folder(void) {
    if (access("server/table", F_OK) == 0) {
        if (!getcwd(code_folder, 4096)) fail("cannot find the folder of the store");
        strcat(code_folder, "/server/");
        return;
    }
    find_program_path(code_folder, "seed/");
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

// The settings `GIULIA_PROFILE` and `GIULIA_MEMORY_PROFILE` name a new folder for the samples of the server and of its copies. The file `slots` of the code, which `write-seed --profile` writes, says how
// `giulia profile` finds the names of the functions, so the folder gets a copy of it.
static void start_profile(void) {
    const char *time_folder = getenv("GIULIA_PROFILE"), *folder = getenv("GIULIA_MEMORY_PROFILE");
    if (!time_folder && !folder) return;
    const bool is_memory = folder;
    if (!folder) folder = time_folder;
    char path[PATH_SIZE + 16], new_path[PATH_SIZE + 16];
    snprintf(path, sizeof path, "%sslots", code_folder);
    snprintf(new_path, sizeof new_path, "%s/slots", folder);
    const bool has_slots = access(path, F_OK) == 0;
    errno = 0;
    if (!has_slots) fail("a profile needs the code that `giulia write-seed --profile` writes");
    if (folder[0] != '/' || strlen(folder) > PATH_SIZE - 100) fail("the folder of a profile must be a whole path, which starts with /");
    if (mkdir(folder, 0755) < 0) fail(folder);
    copy_file(path, new_path);
    sample_processes(folder, is_memory);
}

_Noreturn void start_server(const char *folder) {
    if (mkdir(folder, 0755) < 0 && errno != EEXIST) fail(folder);
    if (chdir(folder) < 0) fail(folder);
    check_store_path();
    copy_files_of_clone();
    check_clone_variable();
    run_program_of_store();
    open_code();
    errno = 0;
    signal(SIGPIPE, SIG_IGN);           // a connection that an agent closed is no fault
    signal(SIGCHLD, SIG_DFL);
    has_log = true;
    prepare_calls(SERVER_MEMORY_LIMIT);
    watch_free_memory(MEMORY_LIMIT, SYSTEM_RESERVE);
    start_profile();
    errno = 0;
    pid_t server = getpid();
    char *state = allocate(header.state_size, 1), *next_state = allocate(header.state_size, 1);
    enum Outcome outcome = call_function(&program, header.make_caller, header.make_slot, state, NULL, 0);
    if (outcome != COMPLETE) {
        if (getpid() == server) write_log("the server can not run: ", 24);
        describe_fault();
        if (getpid() == server) write_log("\n", 1);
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
        write_log("\n", 1);
        usleep(100000);                 // the same event can come again
    }
}
