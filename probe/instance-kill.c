// Shows that a request to an instance takes effect completely or not at all, also when a process dies in the middle of it.
// The design is section 5 of `the-tools-of-an-agent-are-functions.md`.
//
// The agent, which is the process of this probe, starts a server. The server has a branch, which is a file, and an instance, which is a
// process with variables. The code of a request adds 1 to each variable and to each definition, one after the other. So a
// half-done state has numbers that differ. The way of a request:
//   1. The server sends the request, together with a connection for the backup.
//   2. The instance makes a copy of itself. The copy is the backup. It says that it is there, and waits.
//   3. The code runs in the instance. The server holds each definition that it sends.
//   4. The instance says that the code ended, and waits.
//   5. The server stores the definitions as one edit. From here on, the request took effect.
//   6. The server closes the connection of the backup, and the backup ends.
// When something goes wrong before point 5, the server waits until the backup is there. Then it ends the instance, and the backup takes
// its place.
//
// Each process names the points that it reaches. The first part of the probe kills each process at each point, for each way in which the
// code can end. The second part kills one or two processes at random times. After each request, the agent looks at the branch, the
// variables and the processes.
//
// Run: cc -O2 probe/instance-kill.c -o /tmp/instance-kill && /tmp/instance-kill <random requests> [<fault>]
// A fault from 1 to 8 changes the design, and the probe must then find a difference.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { DEFINITIONS = 40, VARIABLES = 400, PAGE = 4096, TIME_LIMIT = 10000, PROCESS_LIMIT = 64 };
enum Role { NOBODY, SERVER, INSTANCE, BACKUP, ROLES };
enum End { GOOD, ERROR, CRASH, FULL_STACK, NO_END, ENDED_BY_AGENT, OTHER_EDIT, ENDS };
enum Fault { NO_FAULT, KEEP_AFTER_ERROR, EARLY_END_OF_BACKUP, BACKUP_AFTER_STORE, STORE_IN_PLACE, EDIT_AT_ONCE, TWO_INSTANCES, LATE_COPY, NO_WAIT_FOR_BACKUP };
enum Kind { REQUEST, END_REQUEST, LOOK, START, SET, DONE, FAILED, TAKE_OVER, READY, GONE };
enum Point {
    NO_POINT, SERVER_HAS_REQUEST, SERVER_SENT_REQUEST, SERVER_HAS_HALF, SERVER_HAS_END, SERVER_WROTE_HALF, SERVER_WROTE_ALL, SERVER_STORED,
    SERVER_ENDED_BACKUP, SERVER_SAW_FAILURE, SERVER_ENDED_INSTANCE, SERVER_SENT_TAKE_OVER, SERVER_HAS_NEW_INSTANCE,
    INSTANCE_HAS_REQUEST, INSTANCE_MADE_BACKUP, INSTANCE_RAN_HALF, INSTANCE_RAN_ALL, INSTANCE_SAID_END,
    BACKUP_STARTED, BACKUP_WAITS, BACKUP_TAKES_OVER, BACKUP_IS_INSTANCE, POINTS
};
static const char *end_names[] = {"good", "error", "crash", "full stack", "no end", "ended by the agent", "edit of another agent"};
static const char *role_names[] = {"nobody", "server", "instance", "backup"};

typedef struct { enum Kind kind; enum End end; int stop_at; bool edits; long first, second; pid_t process; } Message;
typedef struct { long number, other, definitions[DEFINITIONS]; } Branch;

// What all processes of the probe share. It belongs to the probe and not to the design.
typedef struct {
    pid_t processes[ROLES], started[PROCESS_LIMIT];
    int started_count;
    volatile enum Point point;          // kill the victim here
    enum Role victim;
    bool killed[ROLES], killed_without_backup;      // the second: the instance died when it had no backup
    long reached[POINTS];
} Shared;

static Shared *shared;
static enum Fault fault;
static char branch_path[100], new_path[110];

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e6 * t.tv_sec + 1e-3 * t.tv_nsec; }
_Noreturn static void fail(const char *message) { perror(message); exit(2); }

static bool is_alive(pid_t process) {
    char path[40], line[200] = "";
    sprintf(path, "/proc/%d/stat", process);
    int file = open(path, O_RDONLY);
    if (process <= 0 || file < 0) return false;
    if (read(file, line, sizeof line - 1) < 0) line[0] = 0;
    close(file);
    char *state = strrchr(line, ')');
    return strstr(line, "(instance-kill") && state && state[2] != 'Z' && state[2] != 'X';
}

// Kills a process of the probe and waits for its end.
static void kill_role(enum Role role) {
    pid_t process = shared->processes[role];
    if (!is_alive(process)) return;
    if (role == INSTANCE && !is_alive(shared->processes[BACKUP])) shared->killed_without_backup = true;
    shared->killed[role] = true;
    kill(process, SIGKILL);
    while (is_alive(process)) ;
}

static void reach(enum Point point) {
    __sync_fetch_and_add(&shared->reached[point], 1);
    if (shared->point != point) return;
    shared->point = NO_POINT;
    kill_role(shared->victim);
}

static void enter_role(enum Role role, pid_t process) {
    shared->processes[role] = process;
    shared->started[__sync_fetch_and_add(&shared->started_count, 1) % PROCESS_LIMIT] = process;
}

// ---- messages

static void make_connection(int *ends) { if (socketpair(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0, ends) < 0) fail("socketpair"); }

static bool send_message(int connection, Message message, int passed) {
    char control[CMSG_SPACE(sizeof(int))] = {0};
    struct iovec part = {&message, sizeof message};
    struct msghdr header = {.msg_iov = &part, .msg_iovlen = 1};
    if (passed >= 0) {
        header.msg_control = control, header.msg_controllen = sizeof control;
        struct cmsghdr *c = CMSG_FIRSTHDR(&header);
        c->cmsg_level = SOL_SOCKET, c->cmsg_type = SCM_RIGHTS, c->cmsg_len = CMSG_LEN(sizeof(int));
        memcpy(CMSG_DATA(c), &passed, sizeof passed);
    }
    return sendmsg(connection, &header, MSG_NOSIGNAL) == sizeof message;
}

static bool receive_message(int connection, Message *message, int *passed) {
    char control[CMSG_SPACE(sizeof(int))];
    struct iovec part = {message, sizeof *message};
    struct msghdr header = {.msg_iov = &part, .msg_iovlen = 1, .msg_control = control, .msg_controllen = sizeof control};
    ssize_t size;
    while ((size = recvmsg(connection, &header, MSG_CMSG_CLOEXEC)) < 0 && errno == EINTR) ;
    if (passed) *passed = -1;
    if (size != sizeof *message) return false;
    struct cmsghdr *c = CMSG_FIRSTHDR(&header);
    if (passed && c) memcpy(passed, CMSG_DATA(c), sizeof *passed);
    return true;
}

static bool is_closed(int connection) {
    struct pollfd p = {connection, POLLIN, 0};
    return poll(&p, 1, 0) > 0 && p.revents & POLLHUP;
}

// ---- the instance and its backup

static char *variables;

static int fill_stack(int depth) { volatile char frame[4096]; frame[0] = depth; return fill_stack(depth + 1) + frame[0]; }

// The code ends in another way than the good one. After an error, the process waits until the server ends it.
static void stop_code(enum End end, int connection) {
    if (end == ERROR) { send_message(connection, (Message){FAILED}, -1); while (fault != KEEP_AFTER_ERROR) pause(); }
    if (end == CRASH) abort();
    if (end == FULL_STACK) fill_stack(0);
    if (end == NO_END || end == ENDED_BY_AGENT) for (;;) ;
}

// Gives false when the process goes on after an error, which only a fault of the design does.
static bool run_code(Message request, int connection) {
    struct itimerval limit = {.it_value = {0, request.end == ENDED_BY_AGENT ? 900000 : TIME_LIMIT}}, none = {0};
    setitimer(ITIMER_PROF, &limit, NULL);               // without a handler, the signal ends the process
    for (int step = 0; step < DEFINITIONS; step++) {
        if (step == DEFINITIONS / 2) reach(INSTANCE_RAN_HALF);
        for (int index = step; index < VARIABLES; index += DEFINITIONS) ++*(long *)(variables + index * PAGE);
        if (request.edits) send_message(connection, (Message){SET, .first = step}, -1);
        if (step == request.stop_at) stop_code(request.end, connection);
        if (step == request.stop_at && request.end == ERROR) return false;
    }
    setitimer(ITIMER_PROF, &none, NULL);
    return true;
}

// Waits until the server needs this process, or ends with the connection.
static void wait_as_backup(int connection) {
    Message message;
    enter_role(BACKUP, getpid());
    reach(BACKUP_STARTED);
    send_message(connection, (Message){READY}, -1);
    reach(BACKUP_WAITS);
    if (!receive_message(connection, &message, NULL) || message.kind != TAKE_OVER) _exit(0);
    reach(BACKUP_TAKES_OVER);
    prctl(PR_SET_PDEATHSIG, SIGKILL);                   // the old instance is dead, so the server is now the parent
    if (is_closed(connection)) _exit(0);
    shared->processes[BACKUP] = 0;
    enter_role(INSTANCE, getpid());
    reach(BACKUP_IS_INSTANCE);
    send_message(connection, (Message){READY, .process = getpid()}, -1);
}

_Noreturn static void serve_instance(int connection) {
    Message request;
    pid_t backup = 0;
    int backup_connection;
    while (receive_message(connection, &request, &backup_connection)) {
        if (request.kind == LOOK) {
            Message answer = {READY, .first = *(long *)variables, .second = *(long *)variables, .process = getpid()};
            for (int index = 0; index < VARIABLES; index++) {
                long value = *(long *)(variables + index * PAGE);
                if (value < answer.first) answer.first = value;
                if (value > answer.second) answer.second = value;
            }
            send_message(connection, answer, -1);
            continue;
        }
        reach(INSTANCE_HAS_REQUEST);
        if (backup) waitpid(backup, NULL, 0);           // the one of the last request; it ended
        if (fault == LATE_COPY) for (int index = 0; index < VARIABLES / 2; index++) ++*(long *)(variables + index * PAGE);
        backup = fork();
        if (backup < 0) fail("fork");
        if (backup == 0) {
            close(connection);
            connection = backup_connection;
            wait_as_backup(connection);
            continue;
        }
        enter_role(BACKUP, backup);                     // the backup can start late, after the end of the request
        close(backup_connection);
        if (fault == LATE_COPY) for (int index = 0; index < VARIABLES / 2; index++) --*(long *)(variables + index * PAGE);
        reach(INSTANCE_MADE_BACKUP);
        if (!run_code(request, connection)) continue;
        reach(INSTANCE_RAN_ALL);
        send_message(connection, (Message){DONE}, -1);
        reach(INSTANCE_SAID_END);
    }
    _exit(0);
}

// ---- the server

static int connection = -1;             // to the instance
static pid_t instance;

static Branch read_branch(void) {
    Branch branch;
    int file = open(branch_path, O_RDONLY);
    if (file < 0 || read(file, &branch, sizeof branch) != sizeof branch) fail("cannot read the branch");
    close(file);
    return branch;
}

// The real store is a database, which gives the same promise: a reader sees the old branch or the new one.
static void store_branch(const Branch *branch, bool is_probed) {
    const char *path = fault == STORE_IN_PLACE ? branch_path : new_path;
    int file = open(path, O_WRONLY | O_CREAT, 0600);
    if (file < 0 || write(file, branch, sizeof *branch / 2) < 0) fail("cannot write the branch");
    if (is_probed) reach(SERVER_WROTE_HALF);
    if (write(file, (char *)branch + sizeof *branch / 2, sizeof *branch - sizeof *branch / 2) < 0) fail("cannot write the branch");
    close(file);
    if (is_probed) reach(SERVER_WROTE_ALL);
    if (path == new_path && rename(new_path, branch_path) < 0) fail("cannot store the branch");
}

static void start_instance(int agent) {
    int ends[2];
    make_connection(ends);
    instance = fork();
    if (instance < 0) fail("fork");
    if (instance == 0) {
        prctl(PR_SET_PDEATHSIG, SIGKILL);
        close(agent), close(ends[0]);
        enter_role(INSTANCE, getpid());
        variables = mmap(NULL, VARIABLES * PAGE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        memset(variables, 0, VARIABLES * PAGE);
        send_message(ends[1], (Message){READY, .process = getpid()}, -1);
        serve_instance(ends[1]);
    }
    close(ends[1]);
    connection = ends[0];
    Message message;
    receive_message(connection, &message, NULL);
}

static void forget_instance(void) {
    if (connection >= 0) close(connection);
    if (instance > 0) { kill(instance, SIGKILL); waitpid(instance, NULL, 0); }
    connection = -1, instance = 0;
}

// Runs the code until its end. `branch` gets its definitions. Gives false when the code failed or when the agent ended the request.
static bool wait_for_code(int agent, Branch *branch) {
    Message message;
    for (int count = 0;;) {
        struct pollfd sources[] = {{agent, POLLIN, 0}, {connection, POLLIN, 0}};
        if (poll(sources, 2, -1) < 0) continue;
        if (sources[0].revents) { receive_message(agent, &message, NULL); return false; }
        if (!receive_message(connection, &message, NULL) || message.kind == FAILED) return false;
        if (message.kind == DONE) return true;
        branch->definitions[message.first]++;
        if (fault == EDIT_AT_ONCE) store_branch(branch, false);
        if (++count == DEFINITIONS / 2) reach(SERVER_HAS_HALF);
    }
}

static Message answer_request(int agent, Message request) {
    if (connection < 0) return (Message){GONE};
    Message message;
    int ends[2];
    reach(SERVER_HAS_REQUEST);
    make_connection(ends);
    send_message(connection, request, ends[1]);
    close(ends[1]);
    int backup = ends[0];
    reach(SERVER_SENT_REQUEST);
    Branch old = read_branch(), branch = old;
    bool is_good = wait_for_code(agent, &branch);
    if (is_good) {
        reach(SERVER_HAS_END);
        if (request.end == OTHER_EDIT) { Branch other = old; other.number++, other.other++; store_branch(&other, false); }
        if (fault == EARLY_END_OF_BACKUP) close(backup), backup = -1;
        if (request.edits) {
            is_good = read_branch().number == old.number;       // another agent did not change the branch in this time
            branch.number++;
            if (is_good) store_branch(&branch, true);
        }
    } else if (fault == KEEP_AFTER_ERROR && !is_closed(connection) && request.end == ERROR) {
        close(backup);
        return (Message){FAILED, .process = instance};
    }
    if (is_good) {
        reach(SERVER_STORED);
        if (fault == BACKUP_AFTER_STORE && is_closed(connection)) goto take_over;
        if (backup >= 0) close(backup);
        reach(SERVER_ENDED_BACKUP);
        if (is_closed(connection)) forget_instance();
        return (Message){DONE, .process = instance};
    }
    reach(SERVER_SAW_FAILURE);
take_over:
    // The agent can end a request before the instance made its copy. When the instance died before this, nothing comes.
    if (backup >= 0 && fault != NO_WAIT_FOR_BACKUP) receive_message(backup, &message, NULL);
    if (fault == TWO_INSTANCES) close(connection); else forget_instance();
    reach(SERVER_ENDED_INSTANCE);
    connection = backup;
    if (backup < 0) return (Message){FAILED};
    send_message(connection, (Message){TAKE_OVER}, -1);
    reach(SERVER_SENT_TAKE_OVER);
    instance = message.process = 0;
    while (receive_message(connection, &message, NULL) && !message.process) ;
    if (message.process) instance = message.process; else forget_instance();
    reach(SERVER_HAS_NEW_INSTANCE);
    return (Message){is_good ? DONE : FAILED, .process = instance};
}

_Noreturn static void serve_agent(int agent) {
    Message request, answer;
    prctl(PR_SET_PDEATHSIG, SIGKILL);
    prctl(PR_SET_CHILD_SUBREAPER, 1);                   // a backup whose instance died becomes a child of the server
    shared->processes[SERVER] = getpid();
    while (receive_message(agent, &request, NULL)) {
        answer = (Message){GONE};
        if (request.kind == START) { forget_instance(); start_instance(agent); answer = (Message){READY, .process = instance}; }
        if (request.kind == REQUEST) answer = answer_request(agent, request);
        if (request.kind == LOOK && connection >= 0)
            if (!send_message(connection, request, -1) || !receive_message(connection, &answer, NULL)) { forget_instance(); answer = (Message){GONE}; }
        if (request.kind == END_REQUEST) continue;      // it came after the end of the request
        for (pid_t ended; (ended = waitpid(-1, NULL, WNOHANG)) > 0;) if (ended == instance) instance = 0;
        send_message(agent, answer, -1);
    }
    _exit(0);
}

// ---- the agent

static int agent = -1;
static pid_t server, known_instance;
static long expected_variables;
static double longest_wait;

static void start_server(void) {
    int ends[2];
    if (agent >= 0) close(agent);
    make_connection(ends);
    fflush(stdout);
    shared->started_count = 0;
    server = fork();
    if (server < 0) fail("fork");
    if (server == 0) { close(ends[0]); serve_agent(ends[1]); }
    close(ends[1]);
    agent = ends[0];
}

static void ask_for_instance(void) {
    Message answer;
    send_message(agent, (Message){START}, -1);
    if (!receive_message(agent, &answer, NULL)) fail("the server did not start an instance");
    known_instance = answer.process, expected_variables = 0;
}

static const char *problem;
static void check(bool is_true, const char *text) { if (!is_true && !problem) problem = text; }

// Waits until only one process of the request is left, and the server.
static void wait_for_others(pid_t instance) {
    double start = get_time();
    for (int index = 0; index < PROCESS_LIMIT && index < shared->started_count; index++)
        while (shared->started[index] != instance && is_alive(shared->started[index]))
            if (get_time() - start > 2e5) { check(false, "a process is left"); kill(shared->started[index], SIGKILL); break; }
    if (get_time() - start > longest_wait) longest_wait = get_time() - start;
}

// Sends a request, and gives the problem that it found or NULL. With `delay`, it kills the victims after this time.
static const char *try_request(enum End end, bool edits, int stop_at, enum Point point, const enum Role *victims, double delay, long counts[5]) {
    Branch before = read_branch(), after;
    Message answer = {GONE}, look = {GONE};
    problem = NULL;
    memset(shared->killed, 0, sizeof shared->killed);
    shared->killed_without_backup = false;
    shared->processes[SERVER] = server, shared->processes[BACKUP] = 0;
    shared->victim = victims[0], shared->point = point;
    double start = get_time();
    send_message(agent, (Message){REQUEST, .end = end, .stop_at = stop_at, .edits = edits}, -1);
    if (end == ENDED_BY_AGENT) {
        while (get_time() - start < 30 * stop_at) ;
        send_message(agent, (Message){END_REQUEST}, -1);
    }
    if (delay >= 0) {
        while (get_time() - start < delay) ;
        kill_role(victims[0]);
        if (victims[1]) kill_role(victims[1]);
    }
    bool has_answer = receive_message(agent, &answer, NULL);
    shared->point = NO_POINT;
    wait_for_others(has_answer ? answer.process : 0);    // a backup that starts late can still be at the point where it kills
    bool has_server = send_message(agent, (Message){LOOK}, -1) && receive_message(agent, &look, NULL);
    after = read_branch();
    bool is_gone = !has_server || look.kind == GONE;
    bool is_good = has_answer && answer.kind == DONE;

    check(has_server == !shared->killed[SERVER], "the server is gone, and nobody killed it");
    for (int index = 1; index < DEFINITIONS; index++) check(after.definitions[index] == after.definitions[0], "the branch has a half of an edit");
    long edit_count = after.definitions[0] - before.definitions[0], other_count = after.other - before.other;
    if (has_answer) check(edit_count == (is_good && edits), "the answer and the branch do not agree");
    else check(edit_count == 0 || (edit_count == 1 && edits), "the branch has an edit that nobody made");
    check(other_count == 0 || (other_count == 1 && end == OTHER_EDIT), "the edit of the other agent is not correct");
    check(after.number - before.number == edit_count + other_count, "an edit is lost");
    if (has_answer && end != GOOD && !(end == OTHER_EDIT && !edits)) check(!is_good, "a request that failed has a good answer");
    if (has_answer && !is_good && (end == GOOD || (end == OTHER_EDIT && !edits)))
        check(shared->killed[INSTANCE], "a good request failed");
    if (!is_gone) {
        check(look.first == look.second, "the variables have a half of the changes");
        check(!has_answer || look.first == expected_variables + is_good, "the answer and the variables do not agree");
        if (is_good) check(look.process == known_instance, "a good request gave another process");
        expected_variables = look.first, known_instance = look.process;
    } else if (has_server) {
        check(is_good ? shared->killed[INSTANCE] : shared->killed_without_backup || shared->killed[BACKUP], "the instance is gone without a reason");
    }
    if (!has_server) waitpid(server, NULL, 0);
    if (is_gone) wait_for_others(0);
    shared->started_count = 0;
    if (!is_gone) shared->started[shared->started_count++] = known_instance;
    counts[!has_answer ? 3 : is_good ? (is_gone ? 1 : 0) : 2]++;
    if (has_answer && !is_good && is_gone) counts[4]++;
    if (problem) printf("PROBLEM: %s\n  end: %s, edits: %d, stop at %d, point %d, victims: %s %s, delay %.0f us, answer %s, instance %s\n  branch %+ld, variables %ld to %ld, expected %ld\n",
                        problem, end_names[end], edits, stop_at, point, role_names[victims[0]], role_names[victims[1]], delay,
                        !has_answer ? "none" : is_good ? "good" : "failed", is_gone ? "gone" : "there", edit_count, look.first, look.second, expected_variables);
    if (!has_server) { while (waitpid(-1, NULL, WNOHANG) > 0) ; start_server(); }
    if (is_gone) ask_for_instance();
    return problem;
}

static int compare_times(const void *a, const void *b) { double d = *(const double *)a - *(const double *)b; return (d > 0) - (d < 0); }

// The time of a good request that changes the branch, from its send to its answer.
static void measure_requests(void) {
    double times[500];
    Message answer;
    for (int index = 0; index < 500; index++) {
        double start = get_time();
        send_message(agent, (Message){REQUEST, .end = GOOD, .edits = true, .stop_at = DEFINITIONS}, -1);
        if (!receive_message(agent, &answer, NULL) || answer.kind != DONE) fail("a good request failed");
        times[index] = get_time() - start, expected_variables++;
    }
    qsort(times, 500, sizeof *times, compare_times);
    printf("a good request: %.2f ms in the median of 500, %.2f ms at 90 %%\n", times[250] / 1000, times[450] / 1000);
}

static void print_counts(const char *name, long count, const long counts[5], long problems) {
    printf("%s: %ld requests\n  took effect: %ld, and then the instance was gone: %ld\n  failed, and nothing took effect: %ld, and the instance was gone: %ld\n"
           "  no answer, because the server died: %ld\n  problems: %ld\n", name, count, counts[0] + counts[1], counts[1], counts[2], counts[4], counts[3], problems);
}

int main(int count, char **arguments) {
    long random_count = count > 1 ? atol(arguments[1]) : 1000, problems = 0, all_problems = 0;
    fault = count > 2 ? atoi(arguments[2]) : NO_FAULT;
    srand48(count > 3 ? atol(arguments[3]) : 1);
    shared = mmap(NULL, sizeof *shared, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    char folder[] = "/tmp/instance-kill-XXXXXX";
    if (!mkdtemp(folder)) fail("cannot make a folder");
    sprintf(branch_path, "%s/branch", folder), sprintf(new_path, "%s/new", folder);
    Branch empty = {0};
    int file = open(branch_path, O_WRONLY | O_CREAT, 0600);
    if (write(file, &empty, sizeof empty) < 0) fail("cannot write the branch");
    close(file);
    prctl(PR_SET_CHILD_SUBREAPER, 1);
    prctl(PR_SET_DUMPABLE, 0);                          // a crash makes no report
    start_server();
    ask_for_instance();

    measure_requests();
    long counts[5] = {0}, cases = 0;
    const enum Role nobody[2] = {NOBODY, NOBODY};
    for (enum End end = GOOD; end < ENDS; end++) for (int edits = 0; edits < 2; edits++, cases++)
        problems += try_request(end, edits, 20, NO_POINT, nobody, -1, counts) != NULL;
    print_counts("nobody dies", cases, counts, problems);
    all_problems += problems;

    memset(counts, 0, sizeof counts), cases = problems = 0;
    long kills = 0;
    for (enum Point point = 1; point < POINTS; point++) for (enum Role victim = SERVER; victim < ROLES; victim++)
        for (enum End end = GOOD; end < ENDS; end++) for (int edits = 0; edits < 2; edits++) for (int stop_at = 5; stop_at < DEFINITIONS; stop_at += 25) {
            problems += try_request(end, edits, stop_at, point, (enum Role[]){victim, NOBODY}, -1, counts) != NULL;
            kills += shared->killed[victim], cases++;
        }
    print_counts("a process dies at a point", cases, counts, problems);
    printf("  requests in which the process was there and died: %ld\n", kills);
    for (enum Point point = 1; point < POINTS; point++) if (!shared->reached[point]) printf("  nobody reached point %d\n", point);
    all_problems += problems;

    memset(counts, 0, sizeof counts), kills = problems = 0;
    for (long index = 0; index < random_count; index++) {
        enum Role victims[2] = {SERVER + lrand48() % 3, lrand48() % 2 ? NOBODY : SERVER + lrand48() % 3};
        problems += try_request(lrand48() % 2 ? GOOD : lrand48() % ENDS, lrand48() % 4 > 0, lrand48() % DEFINITIONS, NO_POINT, victims, drand48() * 1500, counts) != NULL;
        kills += shared->killed[SERVER] + shared->killed[INSTANCE] + shared->killed[BACKUP];
    }
    print_counts("processes die at random times", random_count, counts, problems);
    printf("  processes that died: %ld\n", kills);
    all_problems += problems;

    printf("longest time until a process that is not necessary was gone: %.1f ms\n", longest_wait / 1000);
    close(agent);
    while (waitpid(-1, NULL, 0) > 0) ;
    unlink(branch_path), unlink(new_path), rmdir(folder);
    return all_problems > 0;
}
