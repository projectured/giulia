// Can two processes exchange their names, so that a kill at any moment leaves two processes and two names, and the tasks of at most one of them run? The
// design is section 3.5 and 3.6 of `an-agent-works-on-a-copy-of-a-live-program.md`.
//
// The program has the name `mailer`, and its copy the name `before`. Each name is a socket file. A client, as `giulia exchange-instances`, does:
//   1. It connects to both. Each of the two serves only this client now.
//   2. The program runs the code of `--before`, holds its tasks, and gives up its outside.
//   3. The client exchanges the two files with one operation of Linux. This is the one moment.
//   4. The copy runs the code of `--then`, and its tasks continue. When the code fails, the client exchanges the files back, and the program continues.
// A process that loses the client looks which name leads to it, and acts by this name. An automatic copy also sees when the program ends without a word.
//
// When `--then` fails in an automatic copy after the program ended, nobody can run: the names go back, and the copy stays held with its data. The checks
// leave this case out.
//
// Run: cc -O2 -Wall probe/change-places.c -o /tmp/change-places && /tmp/change-places <random rounds> [<seed> [<fault>]]
// A fault changes the design, and the probe must then find a difference: 1, the client exchanges the names before the program holds its tasks; 2, a process
// that loses the client does not look at its name; 3, an automatic copy
// takes the place at the end of the program without a look at its name.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <pty.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

enum Who { PROGRAM, COPY, CLIENT, PROCESSES };
enum { POINTS = 14 };
static const char *const who_names[] = {"the program", "the copy", "the client"};
typedef struct {
    volatile pid_t ids[PROCESSES]; volatile int kill_who, kill_at, then_fails, runs[2], overlaps, interrupts[2], outcome, lines; volatile unsigned long inodes[2];
} Shared;
static Shared *shared; static char folder[64]; static int fault, me, listener, automatic = -1, attached = -1, is_automatic;

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static void fail(const char *text) { printf("the probe failed: %s: %s\n", text, strerror(errno)); fflush(stdout); _exit(3); }
static void reach(int point) { if (shared->kill_who == me && shared->kill_at == point) kill(getpid(), SIGKILL); }

// ── the names ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static struct sockaddr_un get_address(const char *name) { struct sockaddr_un address = {.sun_family = AF_UNIX}; snprintf(address.sun_path, sizeof address.sun_path, "%s/%s", folder, name); return address; }
static unsigned long get_inode(const char *name) { struct stat state; struct sockaddr_un address = get_address(name); return stat(address.sun_path, &state) ? 0 : state.st_ino; }
static int has_name(const char *name) { return get_inode(name) == shared->inodes[me]; }
static void exchange_names(void) {
    struct sockaddr_un first = get_address("mailer"), second = get_address("before");
    if (renameat2(AT_FDCWD, first.sun_path, AT_FDCWD, second.sun_path, RENAME_EXCHANGE)) fail("renameat2");
}
static int connect_to(const char *name) {
    struct sockaddr_un address = get_address(name); int connection = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (connect(connection, (void *)&address, sizeof address)) { close(connection); return -1; }
    return connection;
}
static int listen_as(const char *name) {
    struct sockaddr_un address = get_address(name); int file = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0); unlink(address.sun_path);
    if (bind(file, (void *)&address, sizeof address) || listen(file, 8)) fail("listen");
    return file;
}
static int read_byte(int file) { char byte; ssize_t size; while ((size = read(file, &byte, 1)) < 0 && errno == EINTR) {} return size == 1 ? byte : -1; }
static void say(int file, char byte) { (void)!write(file, &byte, 1); }

static int is_alive(int who) { char path[64], state[300] = ""; if (!shared->ids[who]) return 0; snprintf(path, sizeof path, "/proc/%d/stat", shared->ids[who]); FILE *file = fopen(path, "r"); if (!file) return 0; (void)!fgets(state, sizeof state, file); fclose(file); return state[0] && !strstr(state, ") Z"); }

// ── an instance ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static void hold_tasks(void) { shared->runs[me] = 0; }
static void continue_tasks(void) {                      // counts when the tasks of the other process run too. A process that a kill ends now runs no task.
    if (shared->runs[me]) return;
    shared->runs[me] = 1; __sync_synchronize();
    if (!shared->runs[!me]) return;
    double start = get_time(); while (is_alive(!me) && shared->runs[!me] && get_time() - start < 100) usleep(20);
    if (is_alive(!me)) __sync_fetch_and_add(&shared->overlaps, 1);
}
static int run_then(void) { return !shared->then_fails; }                                  // 0 when the code of `--then` fails
static void act_by_name(void) {
    if (!has_name("mailer")) { hold_tasks(); if (attached >= 0) { say(attached, 'm'); close(attached); attached = -1; } return; }
    if (shared->runs[me]) return;
    if (me == COPY && !run_then()) {                    // nobody else can bring the program back
        exchange_names(); int other = connect_to("mailer"); if (other >= 0) { say(other, 'n'); read_byte(other); close(other); }
        return;
    }
    continue_tasks();
}
static void serve_exchange(int connection) {
    say(connection, 'o'); int order;
    while ((order = read_byte(connection)) > 0 && order != 'z') {
        if (order == 'b') { reach(1); reach(2); hold_tasks(); reach(3); say(connection, 'o'); reach(4); }                  // the code of `--before`, and the hold
        if (order == 't') { reach(1); int is_right = run_then(); reach(2); if (is_right) continue_tasks(); reach(3); say(connection, is_right ? 'o' : 'f'); reach(4); }
        if (order == 'n') { reach(5); act_by_name(); reach(6); say(connection, 'o'); reach(7); }
    }
    reach(8); close(connection); if (fault != 2) act_by_name(); reach(9);
}
static void end_with(int code, int is_well) {
    hold_tasks(); if (attached >= 0 && is_well) { say(attached, 'e'); say(attached, (char)(code + 1)); }
    if (automatic >= 0 && me == PROGRAM && is_well) say(automatic, 'd');
    _exit(code);
}
static void count_interrupt(int number) { (void)number; __sync_fetch_and_add(&shared->interrupts[me], 1); }
static void serve(void) {
    signal(SIGPIPE, SIG_IGN); signal(SIGINT, count_interrupt); if (has_name("mailer")) continue_tasks();
    for (;;) {
        struct pollfd files[] = {{.fd = listener, .events = POLLIN}, {.fd = me == COPY ? automatic : -1, .events = POLLIN}};
        if (poll(files, 2, -1) < 0) { if (errno == EINTR) continue; fail("poll"); }
        if (files[1].revents) {                         // a letter means a good end of the program; the end of the pipe alone means a fault
            int letter = read_byte(automatic); close(automatic); automatic = -1;
            if (letter < 0 && (fault == 3 || !has_name("mailer"))) { reach(10); exchange_names(); reach(11); act_by_name(); reach(12); }
            continue;
        }
        int connection = accept4(listener, 0, 0, SOCK_CLOEXEC); if (connection < 0) continue;
        int order = read_byte(connection);
        if (order == 'x') { serve_exchange(connection); continue; }
        if (order == 'a') { if (attached >= 0) close(attached); attached = connection; pid_t group = getpgrp(); (void)!write(connection, &group, sizeof group); act_by_name(); continue; }
        if (order == 's') end_with(5, 1);
        if (order == 'c') { signal(SIGSEGV, SIG_DFL); raise(SIGSEGV); }
        if (order == 'n') act_by_name();
        say(connection, order == 'q' ? '0' + me : 'o'); close(connection);
    }
}

// Starts the program, which makes its copy. Both have a group of their own, so that a signal of the terminal reaches only the one that the command names.
static void start_program(void) {
    memset(shared, 0, sizeof *shared); shared->kill_who = -1;
    pid_t program = fork(); if (program < 0) fail("fork");
    if (program == 0) {
        prctl(PR_SET_PDEATHSIG, SIGKILL); me = PROGRAM; shared->ids[me] = getpid(); setpgid(0, 0);
        int first = listen_as("mailer"); shared->inodes[PROGRAM] = get_inode("mailer"); int ends[2] = {-1, -1}; if (is_automatic && pipe2(ends, O_CLOEXEC)) fail("pipe");
        pid_t copy = fork(); if (copy < 0) fail("fork");
        if (copy == 0) {
            setpgid(0, 0); me = COPY; shared->ids[me] = getpid(); close(first); close(ends[1]); automatic = ends[0]; listener = listen_as("before"); shared->inodes[COPY] = get_inode("before"); serve();
        }
        close(ends[0]); automatic = ends[1]; listener = first; signal(SIGCHLD, SIG_IGN); serve();
    }
    double start = get_time(); while (!(shared->runs[PROGRAM] && shared->inodes[COPY])) { if (get_time() - start > 3000) fail("no start"); usleep(20); }
}

// ── the client ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static int ask(int connection, char order) { say(connection, order); return read_byte(connection); }
static int run_client(void) {                           // 0: exchanged, 1: the code failed and the names are as before, 2: a process ended
    signal(SIGPIPE, SIG_IGN); int program = connect_to("mailer"), copy = connect_to("before"); if (program < 0 || copy < 0) return 2;
    if (ask(program, 'x') < 0) return 2;
    reach(1); if (ask(copy, 'x') < 0) return 2;
    if (fault == 1) exchange_names();
    reach(2); if (ask(program, 'b') < 0) return 2;
    reach(3); if (fault != 1) exchange_names(); reach(4);
    int answer = ask(copy, 't'); reach(5);
    if (answer != 'o') {                                // the code failed, or the copy ended
        exchange_names(); reach(6); ask(program, 'n'); reach(7); if (answer == 'f') ask(copy, 'n');
        say(program, 'z'); say(copy, 'z'); return answer == 'f' ? 1 : 2;
    }
    ask(program, 'n'); reach(8); say(program, 'z'); say(copy, 'z'); reach(9);
    return 0;
}

// ── the checks ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
// Waits until the processes stand as the design says, and gives what is wrong.
static const char *check(void) {
    const char *wrong = 0; double start = get_time();
    do {
        unsigned long mailer = get_inode("mailer"), before = get_inode("before"); wrong = 0;
        int named = mailer == shared->inodes[PROGRAM] ? PROGRAM : COPY;
        if (!mailer || !before || mailer == before) wrong = "a name is lost";
        else if (mailer + before != shared->inodes[0] + shared->inodes[1]) wrong = "a name leads to another file";
        else if (is_alive(named) && !shared->runs[named]) wrong = "the process with the name does not run its tasks";
        else if (is_alive(!named) && shared->runs[!named]) wrong = "the other process runs its tasks";
        else if (is_automatic && !is_alive(PROGRAM) && is_alive(COPY) && named != COPY) wrong = "the automatic copy did not take the place";
        if (!wrong) for (int i = 0; i < 2; i++) if (is_alive(i == 0 ? named : !named)) {
            int connection = connect_to(i == 0 ? "mailer" : "before"); if (connection < 0) { wrong = "a name leads to no process"; break; }
            struct pollfd wait = {.fd = connection, .events = POLLIN}; say(connection, 'q'); if (poll(&wait, 1, 300) != 1 || read_byte(connection) != '0' + (i == 0 ? named : !named)) wrong = "a name leads to the wrong process"; close(connection);
        }
        if (!wrong) break; else usleep(200);
    } while (get_time() - start < 400);
    return shared->overlaps ? "the tasks of both processes ran" : wrong;
}
static void end_all(void) { for (int i = 0; i < 2; i++) if (shared->ids[i]) kill(shared->ids[i], SIGKILL); while (waitpid(-1, 0, 0) > 0) {} }
static void exchange_once(int who, int point, int random_who, int microseconds) {
    shared->kill_who = who; shared->kill_at = point; pid_t client = fork();
    if (client == 0) { me = CLIENT; shared->ids[CLIENT] = getpid(); shared->outcome = 100; shared->outcome = run_client(); _exit(0); }
    if (random_who >= 0) { double start = get_time(); while (get_time() - start < microseconds * 1e-3) {} pid_t process = random_who == CLIENT ? client : shared->ids[random_who]; kill(process, SIGKILL); }
    waitpid(client, 0, 0);
}
static int count_kills(void) {                          // a kill of each process at each point
    int wrong = 0, reached = 0;
    for (is_automatic = 0; is_automatic < 2; is_automatic++) for (int fails = 0; fails < 2; fails++) for (int who = 0; who < PROCESSES; who++) for (int point = 1; point < POINTS; point++) {
        start_program(); shared->then_fails = fails; exchange_once(who, point, -1, 0); usleep(500);
        int is_reached = who == CLIENT ? shared->outcome == 100 : !is_alive(who); const char *what = check(); reached += is_reached;
        if (what && !(fails && is_automatic && !is_alive(PROGRAM))) { wrong++; printf("  WRONG after a kill of %s at point %d%s%s: %s\n", who_names[who], point, is_automatic ? ", automatic" : "", fails ? ", --then fails" : "", what); }
        end_all();
    }
    printf("a kill of each process at each point: %d kills, %d wrong\n", reached, wrong); return wrong;
}
static int count_random(int rounds) {
    int wrong = 0, outcomes[4] = {0}, exchanged = 0; double start = get_time();
    for (int i = 0; i < rounds; i++) {
        is_automatic = random() % 2; start_program(); shared->then_fails = random() % 4 == 0; exchange_once(-1, 0, random() % PROCESSES, random() % 250); int outcome = shared->outcome; outcomes[outcome > 3 ? 3 : outcome]++;
        exchanged += get_inode("mailer") == shared->inodes[COPY];
        const char *what = check(); if (what && !(shared->then_fails && is_automatic && !is_alive(PROGRAM))) { wrong++; printf("  WRONG in round %d: %s\n", i, what); }
        end_all();
    }
    printf("%d random kills: %d wrong; the client: %d times exchanged, %d times back, %d times saw an end, %d times killed; %d times the copy has the name; %.1f s\n", rounds, wrong, outcomes[0], outcomes[1], outcomes[2], outcomes[3], exchanged,
           (get_time() - start) / 1000);
    return wrong;
}
static int compare(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }
static int measure_exchange(void) {
    is_automatic = 0; start_program(); double times[200]; int wrong = 0;
    for (int i = 0; i < 200; i++) { double start = get_time(); wrong += run_client() != 0; times[i] = get_time() - start; }
    wrong += check() != 0; end_all(); qsort(times, 200, sizeof *times, compare); printf("200 exchanges to and fro: median %.3f ms, most %.3f ms, %d wrong\n", times[100], times[199], wrong); return wrong;
}

// ── the command in the terminal ────────────────────────────────────────────────────────────────────────────────────────────────────────
// The command stays in front of the program. It gives the terminal to the group of the process with the name, and ends with its exit code.
static void run_command(void) {
    signal(SIGTTOU, SIG_IGN); setpgid(0, 0); tcsetpgrp(0, getpgrp()); double lost = 0;
    for (;;) {
        int connection = connect_to("mailer"); pid_t group = 0;
        if (connection < 0) { if (!lost) lost = get_time(); if (get_time() - lost > 500) _exit(1); usleep(500); continue; }      // an automatic copy needs a moment
        say(connection, 'a'); if (read(connection, &group, sizeof group) != sizeof group) { close(connection); continue; }
        lost = 0; tcsetpgrp(0, group); __sync_fetch_and_add(&shared->lines, 1);
        int word = read_byte(connection); if (word == 'e') _exit(read_byte(connection) - 1);
        close(connection);
    }
}
static int wait_for_line(int count) { double start = get_time(); while (shared->lines < count && get_time() - start < 1000) usleep(200); usleep(3000); return shared->lines == count; }
static int test_terminal(const char *name, int automatic_copy, char last_order, int wanted_code) {
    is_automatic = automatic_copy; memset(shared, 0, sizeof *shared); int master, wrong = 0; pid_t command = forkpty(&master, 0, 0, 0);
    if (command == 0) { start_program(); run_command(); }                                  // the command starts the program, so both belong to one terminal
    #define EXPECT(what, is_right) do { if (!(is_right)) { wrong++; printf("  WRONG, %s: %s\n", name, what); } } while (0)
    EXPECT("the command reaches the program", wait_for_line(1));
    if (last_order != 'c') {
        say(master, 3); usleep(5000); EXPECT("Ctrl-C reaches only the program", shared->interrupts[PROGRAM] == 1 && shared->interrupts[COPY] == 0);
        EXPECT("the exchange", run_client() == 0); EXPECT("the command follows the name", wait_for_line(2)); EXPECT("the command still runs", waitpid(command, 0, WNOHANG) == 0);
        say(master, 3); usleep(5000); EXPECT("Ctrl-C reaches only the new program", shared->interrupts[PROGRAM] == 1 && shared->interrupts[COPY] == 1);
    } else {
        int program = connect_to("mailer"); say(program, 'c'); if (automatic_copy) { EXPECT("the command follows the automatic copy", wait_for_line(2)); say(master, 3); usleep(5000); EXPECT("Ctrl-C reaches the automatic copy", shared->interrupts[COPY] == 1); close(program); }
        last_order = automatic_copy ? 's' : 0;
    }
    if (last_order) { int program = connect_to("mailer"); say(program, last_order); close(program); }
    int status = 0; double start = get_time(); while (waitpid(command, &status, WNOHANG) == 0) { if (get_time() - start > 2000) { kill(command, SIGKILL); EXPECT("the command ends", 0); break; } usleep(500); }
    EXPECT("the exit code", WIFEXITED(status) && WEXITSTATUS(status) == wanted_code); close(master); end_all(); printf("the terminal: %s: %s\n", name, wrong ? "WRONG" : "right"); return wrong;
}
static int test_automatic(void) {                       // how the program ends, and whether the copy must take the place
    int wrong = 0; struct { const char *name; char order; int number, takes; } ends[] = {{"a good end", 's', 0, 0}, {"a crash", 'c', 0, 1}, {"a kill", 0, SIGKILL, 1}};
    is_automatic = 1;
    for (int i = 0; i < 3; i++) {
        start_program(); double start = get_time();
        if (ends[i].order) { int program = connect_to("mailer"); say(program, ends[i].order); close(program); } else kill(shared->ids[PROGRAM], ends[i].number);
        while (is_alive(PROGRAM)) usleep(50);
        while (!shared->runs[COPY] && get_time() - start < 100) usleep(20);
        int took = shared->runs[COPY] && get_inode("mailer") == shared->inodes[COPY]; wrong += took != ends[i].takes; printf("the automatic copy after %s: %s, %s after %.1f ms\n", ends[i].name, took == ends[i].takes ? "right" : "WRONG", took ? "takes the place" : "stays a copy", get_time() - start); end_all();
    }
    return wrong;
}

int main(int count, char **arguments) {
    setvbuf(stdout, 0, _IOLBF, 0); signal(SIGPIPE, SIG_IGN); prctl(PR_SET_CHILD_SUBREAPER, 1); srandom(count > 2 ? atoi(arguments[2]) : 1); fault = count > 3 ? atoi(arguments[3]) : 0;
    snprintf(folder, sizeof folder, "/tmp/change-places-XXXXXX"); if (!mkdtemp(folder)) fail("mkdtemp");
    shared = mmap(0, sizeof *shared, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    int wrong = measure_exchange() + count_kills() + test_automatic() + test_terminal("a change of places", 0, 's', 5) + test_terminal("a crash with an automatic copy", 1, 'c', 5) + test_terminal("a crash without one", 0, 'c', 1);
    if (count > 1) wrong += count_random(atoi(arguments[1]));
    unlink(get_address("mailer").sun_path); unlink(get_address("before").sun_path); rmdir(folder); printf("%s\n", wrong ? "NOT GOOD" : "ALL GOOD");
    return wrong != 0;
}
