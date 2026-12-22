// Can the command of a person be the parent of an instance, so that a backup takes the place of the instance and the command does not end? What do Ctrl-C and a closed
// terminal do then? Part 3 of step 1 of plan/pending/a-live-program-takes-a-changed-struct.md.
//
// Run: cc -O2 -Wall -Wextra -o /tmp/command-parent probe/command-parent.c -lutil && /tmp/command-parent test [<software|opengl> <x11|offscreen> [<crashes>]]
// Each test starts the command in a new terminal (`forkpty`), types into it, and sends requests to the instance. With a renderer and a driver, one more test opens a
// window with SDL2: the functions for it are those of `window-copy.c`, which must be in the same folder or in a folder of `-I`. The instance closes its
// window before it makes the copy, and the process that continues opens it again. A copy has the memory of the library but not its threads, so it can not close an open window:
// it waits without end. To load the library one more time in each copy works only 6 times in a row, because of the namespaces of glibc.
// A test that can not reach the graphics card: bwrap --dev-bind / / --tmpfs /dev/dri --proc /proc env -u DISPLAY -u WAYLAND_DISPLAY /tmp/command-parent test opengl offscreen 50
//
// The three processes:
//   the command    starts the instance and waits. It is the subreaper of its children, so the system gives it a backup whose parent ended.
//   the instance   runs the first task, a loop that takes the requests of a socket. Before each request it makes the backup.
//   the backup     waits on a pipe. When the pipe closes without the byte `d`, it is the instance now, and runs the code of `--restore`.
// The three rules that the tests show:
//   1. Only the instance and its backup hold the write end of a pipe of the command. So the command ends when both are gone, and not when a process ended.
//   2. The backup blocks the signals of the terminal. A Ctrl-C during a request that fails then waits for the backup, and is not lost.
//   3. The command ignores these signals, notes the settings of the terminal at its start, and gives them back at its end.
#define _GNU_SOURCE
#if __has_include("window-copy.c")
#define main window_copy_main
#define get_time get_window_time
#include "window-copy.c"
#undef main
#undef get_time
#define HAS_WINDOW 1
#else
#define HAS_WINDOW 0
#endif
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pty.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

typedef struct { pid_t command, instance; int is_over, code, restores, threads; double restore_time, open_time; char window[200]; } Common;    // the harness and all processes see it
static Common *shared;
static char socket_path[100];
static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static void sleep_for(int milliseconds) { usleep(1000 * milliseconds); }
static void fail(const char *text) { perror(text); _exit(3); }

// ── the window ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static const char *window_driver;                       // or 0
static void close_window(void) {                        // the code of `--close`: the library ends its threads, so a copy lacks nothing
#if HAS_WINDOW
    CALL(void, SDL_Quit, (void)); window = renderer = 0;
    int threads = 2;                                    // the kernel lists a thread for a moment after its end, so count again for up to 20 ms
    for (double end = get_time() + 20; threads > 1 && get_time() < end;) {
        DIR *folder = opendir("/proc/self/task"); struct dirent *entry; threads = 0; while ((entry = readdir(folder))) threads += entry->d_name[0] != '.';
        closedir(folder);
    }
    if (threads > shared->threads) shared->threads = threads;
#endif
}
static void use_window(int is_first, int opens) {       // draws 50 frames and compares the last one; the answers of `window-copy.c` come through a pipe
#if HAS_WINDOW
    int ends[2]; if (pipe(ends)) fail("pipe");
    answers[me][1] = ends[1];
    if (is_first) load_library(0, 0);
    if (opens) open_window();
    draw();
    char text[4000]; ssize_t size = read(ends[0], text, sizeof text); int at = 0; shared->window[0] = 0;
    for (; at < size; at += strlen(text + at) + 1) snprintf(shared->window, sizeof shared->window, "%s", text + at);      // the last answer
    close(ends[0]); close(ends[1]);
#else
    (void)is_first; (void)opens;
#endif
}

// ── the instance ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static volatile sig_atomic_t interrupt;                 // the signal of the terminal that the first task did not take yet
static void note_signal(int number) { interrupt = number; }
static void set_terminal_signals(int how) { sigset_t set; sigemptyset(&set); sigaddset(&set, SIGINT); sigaddset(&set, SIGHUP); sigprocmask(how, &set, 0); }
static int count;                                       // the state of the program
static void answer_request(int connection, const char *what) {
    char text[100]; int size = snprintf(text, sizeof text, "%s %d", what, count);
    if (write(connection, text, size) != size) {}
    close(connection);
}
_Noreturn static void run_instance(int listener) {
    struct sigaction action = {.sa_handler = note_signal}; sigaction(SIGINT, &action, 0);
    struct sigaction before; sigaction(SIGHUP, 0, &before); if (before.sa_handler != SIG_IGN) sigaction(SIGHUP, &action, 0);      // `nohup` holds
    shared->instance = getpid();
    if (window_driver) use_window(1, 1);
    for (;;) {                                          // the first task
        if (interrupt) {                                // the exception of the task: its `finally` runs, and the program ends
            if (write(2, "finally\n", 8) != 8) {}
            _exit(128 + interrupt);
        }
        struct pollfd wait[] = {{.fd = listener, .events = POLLIN}, {.fd = 0, .events = POLLIN}};
        if (poll(wait, 2, 20) <= 0) continue;           // a signal ends the wait
        if (wait[1].revents & (POLLHUP | POLLERR)) wait[1].revents = 0;
        if (wait[1].revents & POLLIN) {                 // a line of the terminal
            char line[100]; ssize_t size = read(0, line, sizeof line);
            if (size > 0 && write(1, "read ", 5) == 5 && write(1, line, size) == size) count += 100;
        }
        if (!(wait[0].revents & POLLIN)) continue;
        int connection = accept4(listener, 0, 0, SOCK_CLOEXEC), done[2]; char request = 0;
        if (connection < 0 || read(connection, &request, 1) != 1 || pipe2(done, O_CLOEXEC)) { close(connection); continue; }
        if (request == 'e') { close(connection); _exit(7); }                      // the first call ends
        if (request == 'x') {                           // a request without a copy ends with an exception: its change stays, and the window too
            count++; if (window_driver) use_window(0, 0);
            answer_request(connection, "failed without a copy"); close(done[0]); close(done[1]); continue;
        }
        if (window_driver) close_window();
        set_terminal_signals(SIG_BLOCK);
        pid_t backup = fork();
        if (backup == 0) {
            char byte; close(done[1]);
            if (read(done[0], &byte, 1) == 1) _exit(0);
            shared->instance = getpid(); close(done[0]);                          // it is the instance now
            double start = get_time(); if (window_driver) use_window(0, 1); shared->restore_time = get_time() - start; shared->restores++;
            set_terminal_signals(SIG_UNBLOCK);
            answer_request(connection, "failed");
            continue;
        }
        set_terminal_signals(SIG_UNBLOCK); close(done[0]);
        if (window_driver) { double start = get_time(); use_window(0, 1); shared->open_time = get_time() - start; }
        count++;               // the code of the request
        if (request == 'w' || request == 'W') { double end = get_time() + 300; while (get_time() < end) sleep_for(5); }      // a signal does not end it
        if (request == 'p') { if (fork() == 0) execlp("sleep", "sleep", "0.3", (char *)0); sleep_for(20); }                 // the program starts another program
        if (request == 'r') { struct termios raw; tcgetattr(0, &raw); cfmakeraw(&raw); tcsetattr(0, TCSANOW, &raw); }
        if (request == 'd' && window_driver) use_window(0, 0);
        if (request == 'c' || request == 'W' || request == 'p') { signal(SIGSEGV, SIG_DFL); raise(SIGSEGV); }
        if (write(done[1], "d", 1) != 1) fail("write");
        close(done[1]); waitpid(backup, 0, 0);
        answer_request(connection, "good");
    }
}

// ── the command ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static int run_command(void) {
    struct termios settings; int has_terminal = tcgetattr(0, &settings) == 0, living[2];
    shared->command = getpid(); prctl(PR_SET_CHILD_SUBREAPER, 1);
    if (pipe2(living, O_CLOEXEC)) fail("pipe");
    struct sockaddr_un address = {.sun_family = AF_UNIX}; strcpy(address.sun_path, socket_path); unlink(socket_path);
    int listener = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (bind(listener, (struct sockaddr *)&address, sizeof address) || listen(listener, 8)) fail("socket");
    set_terminal_signals(SIG_BLOCK);
    if (fork() == 0) { set_terminal_signals(SIG_UNBLOCK); close(living[0]); run_instance(listener); }
    signal(SIGINT, SIG_IGN); signal(SIGHUP, SIG_IGN); set_terminal_signals(SIG_UNBLOCK); close(living[1]); close(listener);
    int code = 0; char byte; struct pollfd wait = {.fd = living[0]};
    for (int is_over = 0; !is_over;) {
        is_over = poll(&wait, 1, 50) > 0 && read(living[0], &byte, 1) == 0;       // no process holds the pipe
        int status; pid_t ended;
        while ((ended = waitpid(-1, &status, is_over && shared->instance ? 0 : WNOHANG)) > 0) {
            if (ended != shared->instance) continue;    // a program that the instance started, or an instance whose backup took its place
            code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
            if (is_over) break;
        }
    }
    if (has_terminal) tcsetattr(0, TCSANOW, &settings);
    unlink(socket_path);
    return code;
}

// ── the harness ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
// The shell is the first process of the terminal, and starts the command in the foreground. As `bash`, it sends a hangup on to the command, and it lives on when the command ended.
static int terminal, is_failed; static pid_t shell, job;
static void pass_hangup(int number) { kill(-job, number); }
static void start_command(int ignores_hangup) {
    memset(shared, 0, sizeof *shared);
    shell = forkpty(&terminal, 0, 0, 0);
    if (shell == 0) {
        job = fork();
        if (job == 0) {                                 // a process group of its own, in the foreground
            setpgid(0, 0); signal(SIGTTOU, SIG_IGN); tcsetpgrp(0, getpid()); signal(SIGTTOU, SIG_DFL);
            if (ignores_hangup) signal(SIGHUP, SIG_IGN);
            _exit(run_command());
        }
        signal(SIGHUP, pass_hangup);
        int status; while (waitpid(job, &status, 0) < 0 && errno == EINTR) {}
        shared->code = WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status); shared->is_over = 1;
        for (;;) pause();
    }
    for (int i = 0; i < 1000 && (!shared->instance || access(socket_path, F_OK)); i++) sleep_for(5);
}
static char reply[100];
static const char *ask(char request) {                  // the answer of the instance, or "no answer"
    struct sockaddr_un address = {.sun_family = AF_UNIX}; strcpy(address.sun_path, socket_path); int connection = socket(AF_UNIX, SOCK_STREAM, 0); strcpy(reply, "no answer");
    if (connect(connection, (struct sockaddr *)&address, sizeof address) == 0 && write(connection, &request, 1) == 1) {
        struct pollfd wait = {.fd = connection, .events = POLLIN};
        if (poll(&wait, 1, 9000) > 0) { ssize_t size = read(connection, reply, sizeof reply - 1); if (size > 0) reply[size] = 0; else strcpy(reply, "closed"); }
    }
    close(connection);
    return reply;
}
static void send_request(char request) {                // without a wait for its answer
    if (fork() == 0) { ask(request); _exit(0); }
    sleep_for(100);
}
static int find_exit_code(int limit) {                  // of the command, or -1 when it runs on
    for (double end = get_time() + limit; get_time() < end; sleep_for(2)) if (shared->is_over) return shared->code;
    return -1;
}
static int count_left(void) {                           // the processes of the command that still live, a dead one without a wait included
    char line[300]; int left = 0; FILE *output = popen("ps -eo pid=,args=", "r"); int pid;
    while (fgets(line, sizeof line, output)) if (sscanf(line, "%d", &pid) == 1 && (pid == shared->command || pid == shared->instance)) left++;
    pclose(output);
    return left;
}
static char output[4000];
static const char *read_terminal(void) {
    struct pollfd wait = {.fd = terminal, .events = POLLIN}; size_t at = 0;
    while (at < sizeof output - 1 && poll(&wait, 1, 100) > 0) { ssize_t size = read(terminal, output + at, sizeof output - 1 - at); if (size <= 0) break; at += size; }
    output[at] = 0;
    return output;
}
static void check(const char *what, int is_right, const char *seen) { printf("  %-9s %s%s%s\n", is_right ? "right" : "WRONG", what, *seen ? ": " : "", seen); is_failed |= !is_right; }
static void check_text(const char *what, const char *wanted, const char *seen) { check(what, !strcmp(wanted, seen), seen); }
static void close_terminal(void) { kill(shell, SIGKILL); waitpid(shell, 0, 0); if (terminal >= 0) close(terminal); }
static void check_end(int wanted) {
    char seen[100]; int code = find_exit_code(3000); sleep_for(20); int left = count_left();
    snprintf(seen, sizeof seen, "exit code %d, %d processes left", code, left); check("the command ends", code == wanted && !left, seen);
    close_terminal();
}
static void type(const char *text) { if (write(terminal, text, strlen(text)) < 0) fail("write"); }

static void test_requests(void) {
    printf("the program ends by itself\n"); start_command(0);
    check_text("a request", "good 1", ask('g')); ask('e'); check_end(7);

    printf("30 requests that crash, one after the other\n"); start_command(0); ask('g'); int right = 0; pid_t first = shared->instance;
    for (int i = 0; i < 30; i++) right += !strcmp(ask('c'), "failed 1");
    char seen[100]; snprintf(seen, sizeof seen, "%d of 30 answers, the instance is process %+d", right, shared->instance - first); check("the state is that from before", right == 30, seen);
    check_text("the next request", "good 2", ask('g'));
    type("hello\n"); sleep_for(100); check("the new instance reads the terminal", strstr(read_terminal(), "read hello") != 0, "");
    check("the command still runs", find_exit_code(50) == -1, ""); ask('e'); check_end(7);

    printf("the program started another program, and the request crashed\n"); start_command(0);
    check_text("the request", "failed 0", ask('p')); sleep_for(500);
    check("the command still runs after the other program ended", find_exit_code(50) == -1, ""); check_text("the next request", "good 1", ask('g')); ask('e'); check_end(7);
}
static void test_terminal(void) {
    printf("Ctrl-C without a request\n"); start_command(0); type("\003"); check("the `finally` of the first task runs", strstr(read_terminal(), "finally") != 0, ""); check_end(130);
    printf("Ctrl-C during a request that ends well\n"); start_command(0); send_request('w'); type("\003"); check_end(130); check("the backup did not take the place", shared->restores == 0, "");
    printf("Ctrl-C during a request that crashes after it\n"); start_command(0); send_request('W'); type("\003"); check_end(130); check("the backup took the place, and then ended", shared->restores == 1, "");
    printf("Ctrl-Z, and then the program continues\n"); start_command(0); type("\032"); sleep_for(100); kill(-shared->command, SIGCONT); check_text("a request", "good 1", ask('g')); ask('e'); check_end(7);
    printf("the terminal closes\n"); start_command(0); close(terminal); terminal = -1; check_end(128 + SIGHUP);
    printf("the terminal closes during a request that crashes after it\n"); start_command(0); send_request('W'); close(terminal); terminal = -1; check_end(128 + SIGHUP);
    printf("the terminal closes, and the program was started with `nohup`\n"); start_command(1); close(terminal); terminal = -1; sleep_for(100);
    check_text("a request", "good 1", ask('g')); check_text("a request that crashes", "failed 1", ask('c')); check_text("the next request", "good 2", ask('g')); ask('e'); check_end(7);
    printf("the program changes the settings of the terminal, and dies with its backup\n"); start_command(0); struct termios at_start, at_end; tcgetattr(terminal, &at_start);
    ask('r'); tcgetattr(terminal, &at_end); check("the settings differ now", at_start.c_lflag != at_end.c_lflag, "");
    kill(shared->instance, SIGKILL); int code = find_exit_code(3000); tcgetattr(terminal, &at_end); check("the command gives the settings back", code == 137 && at_start.c_lflag == at_end.c_lflag && at_start.c_iflag == at_end.c_iflag, ""); close_terminal();
    printf("the command gets SIGKILL\n"); start_command(0); kill(shared->command, SIGKILL); find_exit_code(1000);
    check_text("the instance runs on", "good 1", ask('g')); check_text("a request that crashes", "failed 1", ask('c')); check_text("the next request", "good 2", ask('g')); ask('e'); sleep_for(100);
    check("no process stays", count_left() == 0, ""); close_terminal();
}
static void test_window(int crash_count) {
    printf("a window, and %d requests that crash\n", crash_count); start_command(0); int right = 0; double sum = 0;
    check_text("a good request", "good 1", ask('d')); check("the window draws", strstr(shared->window, "are right") != 0, shared->window);
    for (int i = 0; i < crash_count; i++) { right += !strcmp(ask('c'), "failed 1") && strstr(shared->window, "are right"); sum += shared->restore_time; }
    char seen[300]; snprintf(seen, sizeof seen, "%d of %d; the window opened and drew 50 frames in %.0f ms", right, crash_count, sum / crash_count); check("the backup opens the window again and draws", right == crash_count, seen);
    snprintf(seen, sizeof seen, "%d thread", shared->threads); check("no thread of the library stays after the close", shared->threads == 1, seen);
    check_text("a request without a copy fails, and its change stays", "failed without a copy 2", ask('x')); check("its window draws on", strstr(shared->window, "are right") != 0, shared->window);
    check_text("the next request with a copy", "good 3", ask('d')); check("the window draws", strstr(shared->window, "are right") != 0, shared->window);
    check("the command still runs", find_exit_code(50) == -1, ""); type("\003"); check_end(130);
}
int main(int argument_count, char **arguments) {
    if (argument_count < 2 || strcmp(arguments[1], "test") || argument_count == 3) { fprintf(stderr, "command-parent test [<software|opengl> <x11|offscreen> [<crashes>]]\n"); return 1; }
    setvbuf(stdout, 0, _IONBF, 0); shared = mmap(0, sizeof *shared, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0); signal(SIGPIPE, SIG_IGN);
    snprintf(socket_path, sizeof socket_path, "/tmp/command-parent-%d", getpid());
    if (argument_count == 2) { test_requests(); test_terminal(); }
    else {
        if (!HAS_WINDOW) { fprintf(stderr, "window-copy.c is missing\n"); return 1; }
#if HAS_WINDOW
        renderer_name = arguments[2]; setenv("SDL_VIDEODRIVER", arguments[3], 1);
#endif
        window_driver = arguments[3]; test_window(argument_count > 4 ? atoi(arguments[4]) : 3);
    }
    unlink(socket_path); printf("%s\n", is_failed ? "NOT GOOD" : "ALL GOOD");
    return is_failed;
}
