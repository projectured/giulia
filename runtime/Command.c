// The programs that a program starts: `call_system(:pipe, …)`, `:spawn`, `:waitid` and `:kill`. The library makes `run`, `open`, `pipeline` and `kill` from them,
// and it knows the pipes and the end of each program. This file knows only what must outlive a step of the program: which programs run, and where their
// output goes.
//
// A new program gets three open files and nothing else of this process: no other file, no signal that is held back, and no handler.
//
// In an executable, a program can use the output of the process itself. In a run of the server, the files 1 and 2 of the process are no output of the program, so
// a pipe stands in the place of each. The run takes the text from it while it waits, as the text of a `print`. A test also ends the programs that it started.

#include "File.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

// The numbers that `:spawn` gets, and the two that it gives back in the first places.
enum { PROGRAM_INPUT, PROGRAM_OUTPUT, PROGRAM_ERROR_OUTPUT, PROGRAM_FLAGS, WORD_COUNT, VARIABLE_COUNT, PROGRAM_NUMBER_COUNT };
enum { NEW_PROCESS, NEW_PROCESS_FILE };
enum { IS_DETACHED = 8 };               // the flag of a `Cmd` in Julia for a program with a session of its own
enum { OUTPUT_PART = 64 << 10 };        // as many bytes as a pipe holds
enum { SIGNAL_UNIT = 256 };             // `:waitid` gives the exit code, or this many times the signal that ended the program

static bool ends_programs;              // whether no program lives longer than this process

void end_programs_with_process(void) { ends_programs = true; }

// ---------------------------------------------------------------------------------------------------------------------------------- the pipes

static bool ignores_closed_pipes;       // whether this file changed what the signal `SIGPIPE` does

// `flags` has 1 when the end for the reads never waits, and 2 for the end for the writes. A write into a pipe that nobody reads gives an error from now on, and
// no signal ends the process.
int64_t make_pipe(Array *numbers, int64_t flags) {
    int ends[2];
    if (numbers->count < 2) return -EINVAL;
    if (pipe2(ends, O_CLOEXEC) < 0) return -errno;
    for (int index = 0; index < 2; index++)
        if (flags & (index + 1)) fcntl(ends[index], F_SETFL, fcntl(ends[index], F_GETFL) | O_NONBLOCK);
    struct sigaction before;
    if (!ignores_closed_pipes && sigaction(SIGPIPE, NULL, &before) == 0 && before.sa_handler == SIG_DFL) {
        signal(SIGPIPE, SIG_IGN);
        ignores_closed_pipes = true;
    }
    ((int64_t *)numbers->elements)[0] = ends[0];
    ((int64_t *)numbers->elements)[1] = ends[1];
    return 0;
}

// The output of the process itself keeps its end: when nobody reads it any more, the signal ends the process.
void end_at_closed_pipe(void) {
    if (!ignores_closed_pipes) return;
    signal(SIGPIPE, SIG_DFL);
    raise(SIGPIPE);
}

// -------------------------------------------------------------------------------------------------------------- the programs of a run of the server

// The functions of this part come only through `server_programs`, so the linker leaves them out of the small run process.
const ServerPrograms *server_programs;

static struct { int source, target; } outputs[2];           // the two ends of the pipe for each output, or 0

static TakeOutput *get_output(const Machine *machine, int index) { return index == 0 ? machine->take_output : machine->take_error_output; }

// A text that no answer takes, as in a test, goes nowhere.
static int find_output(const Machine *machine, int file) {
    static int nowhere;
    int index = file == STDERR_FILENO;
    if (!get_output(machine, index)) {
        if (nowhere <= 0) nowhere = open("/dev/null", O_RDWR | O_CLOEXEC);
        return nowhere < 0 ? -errno : nowhere;
    }
    if (outputs[index].target == 0) {
        int ends[2];
        if (pipe2(ends, O_CLOEXEC) < 0) return -errno;
        fcntl(ends[0], F_SETFL, O_NONBLOCK);
        outputs[index].source = ends[0];
        outputs[index].target = ends[1];
    }
    return outputs[index].target;
}

static int list_outputs(int files[2]) {
    int count = 0;
    for (int index = 0; index < 2; index++)
        if (outputs[index].source > 0) files[count++] = outputs[index].source;
    return count;
}

// Takes what the programs wrote until now. A pipe holds no more than one part, so a program that never stops does not hold the run here.
static void take_outputs(const Machine *machine) {
    static char *bytes;                 // from the first output on, so a process that starts no program has no memory for it
    for (int index = 0; index < 2; index++) {
        if (outputs[index].source == 0) continue;
        if (!bytes) bytes = reallocate(NULL, OUTPUT_PART);
        ssize_t count = read(outputs[index].source, bytes, OUTPUT_PART);
        if (count > 0 && get_output(machine, index)) get_output(machine, index)(bytes, count);
    }
}

// The programs of this process that did not end yet, or whose end nobody asked for.
typedef struct { pid_t process; bool is_detached; } StartedProgram;
static StartedProgram *started;
static int64_t started_count, started_room;

static void add_program(int64_t process, bool is_detached) {
    if (started_count == started_room) started = reallocate(started, (started_room = 2 * started_room + 16) * sizeof *started);
    started[started_count++] = (StartedProgram){(pid_t)process, is_detached};
}

static void remove_program(int64_t process) {
    for (int64_t index = 0; index < started_count; index++)
        if (started[index].process == process) started[index] = started[--started_count];
}

// Ends each program that still runs, and all programs in the session of one with a session of its own. The system did not forget them, so each number of a process still
// belongs to its program.
void end_programs(void) {
    for (int64_t index = 0; index < started_count; index++) {
        if (started[index].is_detached) kill(-started[index].process, SIGKILL);
        kill(started[index].process, SIGKILL);
    }
}

const ServerPrograms SERVER_PROGRAMS = {find_output, list_outputs, take_outputs, add_program, remove_program};

// ----------------------------------------------------------------------------------------------------------------------------- a new program

// The file for a program, or an error below 0.
static int find_file(const Machine *machine, int64_t file) {
    if (file > INT32_MAX) return -EBADF;
    if (server_programs && (file == STDOUT_FILENO || file == STDERR_FILENO)) return server_programs->find_output(machine, (int)file);
    return (int)file;
}

typedef struct {
    char **words, **variables;          // each list ends with NULL; `variables` is NULL for the environment of this process
    const char *folder;                 // or "" for that of this process
    int files[3];
    bool is_detached;
    volatile int error;                 // of the system, or 0
} NewProgram;

// Runs in a new process that uses the memory of this one, which stands still until the new program starts or the new process ends. The search for the program comes
// after the change of the folder and uses the `PATH` of the new environment, as in Julia.
_Noreturn static void become_program(NewProgram *program) {
    for (int number = 1; number < 32; number++)
        if (number != SIGKILL && number != SIGSTOP) signal(number, SIG_DFL);
    if (program->is_detached) setsid();
    if (ends_programs) prctl(PR_SET_PDEATHSIG, SIGKILL);
    int files[3];
    bool is_ready = true;
    // The three files can be files 0 to 2 in another order, so each one gets a number above them first.
    for (int index = 0; index < 3 && is_ready; index++) is_ready = (files[index] = fcntl(program->files[index], F_DUPFD_CLOEXEC, 3)) >= 0;
    for (int index = 0; index < 3 && is_ready; index++) is_ready = dup2(files[index], index) >= 0;
    if (is_ready && program->folder[0]) is_ready = chdir(program->folder) == 0;
    if (is_ready) {
        close_range(3, ~0U, CLOSE_RANGE_CLOEXEC);           // also the files that a C library opened
        if (program->variables) environ = program->variables;
        sigset_t none;
        sigemptyset(&none);
        sigprocmask(SIG_SETMASK, &none, NULL);
        execvp(program->words[0], program->words);
    }
    program->error = errno;
    _exit(127);
}

static void wait_for_process(pid_t process) {
    siginfo_t end;
    while (waitid(P_PID, process, &end, WEXITED) < 0 && errno == EINTR) {}
}

// Gives the number of the process, or an error below 0.
static int64_t start_process(NewProgram *program) {
    sigset_t all, before;
    sigfillset(&all);
    sigprocmask(SIG_BLOCK, &all, &before);                  // no handler of this process runs in the new one
    char **own_variables = environ;
    pid_t process = vfork();
    if (process == 0) become_program(program);
    int error = process < 0 ? errno : program->error;
    environ = own_variables;
    sigprocmask(SIG_SETMASK, &before, NULL);
    if (error == 0) return process;
    if (process > 0) wait_for_process(process);
    return -error;
}

// Makes a list from the next texts, which have a byte 0 after each one. Gives NULL when they are not all there.
static char **take_texts(const char **next, const char *end, int64_t count) {
    char **texts = reallocate(NULL, (count + 1) * sizeof *texts);
    for (int64_t index = 0; index < count; index++) {
        const char *last = *next < end ? memchr(*next, 0, end - *next) : NULL;
        if (!last) {
            free(texts);
            return NULL;
        }
        texts[index] = (char *)*next;
        *next = last + 1;
    }
    texts[count] = NULL;
    return texts;
}

// `text` has the words, the folder and the variables, each one with a byte 0 after it. `numbers` has the three files, the flags, the count of the words, and that of the
// variables, or -1 for the environment of this process. The number of the process and its open file come back in it.
int64_t start_program(const Machine *machine, const Text *text, Array *numbers) {
    int64_t *values = (int64_t *)numbers->elements;
    if (numbers->count < PROGRAM_NUMBER_COUNT || values[WORD_COUNT] < 1 || values[WORD_COUNT] > text->count || values[VARIABLE_COUNT] > text->count) return -EINVAL;
    NewProgram program = {.is_detached = values[PROGRAM_FLAGS] & IS_DETACHED};
    for (int index = 0; index < 3; index++) {
        program.files[index] = find_file(machine, values[index]);
        if (program.files[index] < 0) return values[index] < 0 ? -EBADF : program.files[index];
    }
    const char *next = text->bytes, *end = text->bytes + text->count;
    program.words = take_texts(&next, end, values[WORD_COUNT]);
    char **folder = take_texts(&next, end, 1);
    if (values[VARIABLE_COUNT] >= 0) program.variables = take_texts(&next, end, values[VARIABLE_COUNT]);
    int64_t result = -EINVAL;
    if (program.words && folder && next == end) {
        program.folder = folder[0];
        finish_output(false);           // the text of this process comes before that of the program
        signal(SIGCHLD, SIG_DFL);       // the parent of this process can ignore the signal, and then nobody learns how a program ended
        result = start_process(&program);
    }
    free(program.words);
    free(folder);
    free(program.variables);
    if (result < 0) return result;
    pid_t process = (pid_t)result;
    int file = (int)syscall(SYS_pidfd_open, process, 0);         // glibc has this function only since 2.36
    if (file < 0) {
        result = -errno;
        kill(process, SIGKILL);
        wait_for_process(process);
        return result;
    }
    if (server_programs) server_programs->add_program(process, program.is_detached);
    values[NEW_PROCESS] = process;
    values[NEW_PROCESS_FILE] = file;
    return 0;
}

// ------------------------------------------------------------------------------------------------------------------------ the end of a program

// How a program ended, or the error 11 while it runs. After its end, the system forgets the program, so only one call gets the answer.
int64_t find_program_end(const Machine *machine, int64_t file) {
    siginfo_t end = {0};
    if (file < 0 || file > INT32_MAX) return -EBADF;
    if (waitid(P_PIDFD, (id_t)file, &end, WEXITED | WNOHANG) < 0) return -errno;
    if (end.si_pid == 0) return -EAGAIN;
    if (server_programs) {
        server_programs->remove_program(end.si_pid);
        server_programs->take_outputs(machine);             // what it wrote comes before the next text of this process
    }
    return end.si_code == CLD_EXITED ? end.si_status : (int64_t)end.si_status * SIGNAL_UNIT;
}

int64_t send_program_signal(int64_t file, int64_t signal) {
    if (file < 0 || file > INT32_MAX) return -EBADF;
    if (signal < 0 || signal > INT32_MAX) return -EINVAL;
    return syscall(SYS_pidfd_send_signal, (int)file, (int)signal, NULL, 0) < 0 ? -errno : 0;
}
