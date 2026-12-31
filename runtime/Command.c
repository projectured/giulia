// The programs that a program starts. The library makes `run`, `open`, `pipeline` and `kill` from functions of the C library. This file has the two things that a
// run of the server adds: where the output of such a program goes, and the end of the programs that a test leaves behind. An executable has no code of this file.
//
// In an executable, a program can use the output of the process itself. In a run of the server, the files 1 and 2 of the process are no output of the program, so
// a pipe stands in the place of each. The run takes the text from it while it waits, as the text of a `print`.

#include "File.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

// ----------------------------------------------------------------------------------------------------------------------- the output of the programs

enum { OUTPUT_PART = 64 << 10 };        // as many bytes as a pipe holds

static struct { int source, target; } outputs[2];           // the two ends of the pipe for each output, or 0

static TakeOutput *get_output(const Machine *machine, int index) { return index == 0 ? machine->take_output : machine->take_error_output; }

static int open_output(int index) {
    if (outputs[index].target > 0) return outputs[index].target;
    int ends[2];
    if (pipe2(ends, O_CLOEXEC) < 0) return -errno;
    fcntl(ends[0], F_SETFL, O_NONBLOCK);
    outputs[index].source = ends[0];
    outputs[index].target = ends[1];
    return outputs[index].target;
}

// A text that no answer takes, as in a test, goes nowhere.
static int find_output(const Machine *machine, int file) {
    static int nowhere;
    int index = file == STDERR_FILENO;
    if (!get_output(machine, index)) {
        if (nowhere <= 0) nowhere = open("/dev/null", O_RDWR | O_CLOEXEC);
        return nowhere < 0 ? -errno : nowhere;
    }
    return open_output(index);
}

// An instance makes the pipes before the copy that waits for the end of a request. When the request fails, the copy is the instance, and it still gets the text of
// the programs of the request.
void open_outputs(void) {
    open_output(0);
    open_output(1);
}

static int list_outputs(int files[2]) {
    int count = 0;
    for (int index = 0; index < 2; index++)
        if (outputs[index].source > 0) files[count++] = outputs[index].source;
    return count;
}

// Takes what the programs wrote until now. A pipe holds no more than one part, so a program that never stops does not hold the run here. The library waits for
// the end of each program with `:poll`, which comes here, so what a program wrote comes before the next text of this process.
static void take_outputs(const Machine *machine) {
    static char *bytes;                 // from the first output on, so a process that starts no program has no memory for it
    for (int index = 0; index < 2; index++) {
        if (outputs[index].source == 0) continue;
        if (!bytes) bytes = reallocate(NULL, OUTPUT_PART);
        ssize_t count = read(outputs[index].source, bytes, OUTPUT_PART);
        if (count > 0 && get_output(machine, index)) get_output(machine, index)(bytes, count);
    }
}

// A copy of an instance has a name of its own, and the programs of the instance write only to the instance.
void forget_outputs(void) {
    for (int index = 0; index < 2; index++) {
        if (outputs[index].source == 0) continue;
        close(outputs[index].source);
        close(outputs[index].target);
        outputs[index].source = outputs[index].target = 0;
    }
}

const ServerPrograms SERVER_PROGRAMS = {find_output, list_outputs, take_outputs};

// -------------------------------------------------------------------------------------------------------------- the programs that a test leaves behind

const char CLEANER_NAME[] = "giulia-cleaner";

static bool is_cleaner(int process) {
    char path[40], name[32];
    snprintf(path, sizeof path, "/proc/%d/comm", process);
    FILE *file = fopen(path, "re");
    if (!file) return false;
    if (!fgets(name, sizeof name, file)) name[0] = 0;
    fclose(file);
    name[strcspn(name, "\n")] = 0;
    return strcmp(name, CLEANER_NAME) == 0;
}

// The next number in a list with a space after each number, or 0 at its end. It is not `fscanf`: with `_GNU_SOURCE`, the headers of the C library 2.38 make it
// `__isoc23_fscanf`, and `giulia` then does not start with an older C library.
static int read_process(FILE *list) {
    int number = 0;
    for (int byte; (byte = getc(list)) >= '0' && byte <= '9';) number = 10 * number + (byte - '0');
    return number;
}

enum { PASS_LIMIT = 1000 };             // for a program that the system can not end, such as one that waits for a broken disk
static const struct timespec PASS_WAIT = {.tv_nsec = 10000000};

// Ends each child of this process, and each one that comes to it from a child that ended. The process that deletes the folder of a test stays. A child keeps its
// number until this process waits for it, so no signal can reach another process.
static void end_children(const sigset_t *signals) {
    bool is_done = false;
    for (int pass = 0; pass < PASS_LIMIT && !is_done; pass++) {
        is_done = true;
        pid_t ended;
        while ((ended = waitpid(-1, NULL, WNOHANG)) > 0) is_done = false;
        if (ended < 0) return;                              // no child is left
        FILE *children = fopen("/proc/thread-self/children", "re");
        if (!children) fail("cannot find the programs that a test left behind");
        for (int process; (process = read_process(children)) > 0;) {
            if (is_cleaner(process)) continue;
            kill(process, SIGKILL);
            is_done = false;
        }
        fclose(children);
        if (!is_done) sigtimedwait(signals, NULL, &PASS_WAIT);
    }
}

// Ends this process as another one ended.
_Noreturn static void end_like(int status) {
    if (WIFSIGNALED(status)) {
        sigset_t none;
        sigemptyset(&none);
        signal(WTERMSIG(status), SIG_DFL);
        sigprocmask(SIG_SETMASK, &none, NULL);
        raise(WTERMSIG(status));
    }
    _exit(WEXITSTATUS(status));
}

// Gives 0 in a copy of this process, which ends when this process does, and the number of the copy in this process.
static pid_t make_bound_copy(void) {
    signal(SIGCHLD, SIG_DFL);           // without this, nobody learns how the copy ended when the parent process ignores the signal
    pid_t copy = make_copy();
    if (copy == 0) prctl(PR_SET_PDEATHSIG, SIGKILL);
    return copy;
}

// The function returns in a copy of this process. This one only waits. Then it calls `finish`, and ends as the copy did.
void continue_in_copy(void (*finish)(void)) {
    pid_t copy = make_bound_copy();
    if (copy == 0) return;
    int status;
    while (waitpid(copy, &status, 0) < 0) continue;         // only a signal can end this wait
    finish();
    end_like(status);
}

// The same, and no program that the copy starts lives longer than the copy, also when the copy or the parent of this process ends by a signal. The system
// gives this process each program whose parent ended, also one with a session of its own.
void end_programs_with_process(void) {
    sigset_t signals, before;
    sigemptyset(&signals);
    sigaddset(&signals, SIGCHLD);
    sigaddset(&signals, SIGTERM);
    sigprocmask(SIG_BLOCK, &signals, &before);
    prctl(PR_SET_CHILD_SUBREAPER, 1);
    prctl(PR_SET_PDEATHSIG, SIGTERM);
    pid_t copy = make_bound_copy();
    if (copy == 0) {
        sigprocmask(SIG_SETMASK, &before, NULL);
        return;
    }
    int status;
    while (waitpid(copy, &status, WNOHANG) == 0)
        if (sigwaitinfo(&signals, NULL) == SIGTERM) kill(copy, SIGKILL);        // the parent of this process ended
    end_children(&signals);
    end_like(status);
}
