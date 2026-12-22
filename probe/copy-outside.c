// What occurs outside of a program when a copy of its process lives beside it? Each test runs two times: `shared` when the copy keeps all that it got,
// and `own` when it first gives up what it shares, with `give_up_outside`. A test makes something, makes the copy, lets the copy use it, and looks
// then if the program still sees what it must see. Some tests also look at the copy.
//
// Run: cc -O2 -Wall probe/copy-outside.c -o /tmp/copy-outside && /tmp/copy-outside
#define _GNU_SOURCE
#include "give-up-outside.h"
#include <arpa/inet.h>
#include <netinet/in.h>
#include <poll.h>
#include <signal.h>
#include <sys/file.h>
#include <sys/ipc.h>
#include <sys/prctl.h>
#include <sys/shm.h>
#include <sys/wait.h>
#include <time.h>

static int to_copy[2], to_program[2], is_own;           // the two pipes of the probe itself
static char folder[64]; static pid_t copy;
static int is_probe_file(int file) { return file <= 2 || file == to_copy[0] || file == to_copy[1] || file == to_program[0] || file == to_program[1]; }
static int is_probe_memory(uintptr_t start) { (void)start; return 0; }
static void must(int is_right, const char *what) { if (!is_right) { printf("the probe failed: %s: %s\n", what, strerror(errno)); fflush(stdout); _exit(3); } }
static const char *in_folder(const char *name) { static char path[2][128]; static int at; at = !at; snprintf(path[at], sizeof path[at], "%s/%s", folder, name); return path[at]; }
static int has_input(int file, int milliseconds) { struct pollfd wait = {.fd = file, .events = POLLIN}; return poll(&wait, 1, milliseconds) == 1 && (wait.revents & (POLLIN | POLLHUP)); }

// A test has three parts. The copy gives 1 when it saw what it must see, and then waits until the program looked.
#define IN_COPY(...) do { \
    fflush(stdout); copy = fork(); must(copy >= 0, "fork"); \
    if (copy == 0) { prctl(PR_SET_PDEATHSIG, SIGKILL); if (is_own) give_up_outside(is_probe_file, is_probe_memory); char is_right = ({ __VA_ARGS__; }); if (write(to_program[1], &is_right, 1) != 1) _exit(1); char byte; (void)!read(to_copy[0], &byte, 1); _exit(0); } \
    char byte; must(has_input(to_program[0], 3000) && read(to_program[0], &byte, 1) == 1, "the copy gave no answer"); copy_is_right = byte; } while (0)
static int copy_is_right;
enum { PROGRAM_WRONG = 0, RIGHT = 1 };

static int make_file(const char *name, const char *text, int flags) {
    int file = open(in_folder(name), O_CREAT | O_TRUNC | O_WRONLY, 0600); must(file >= 0 && write(file, text, strlen(text)) == (ssize_t)strlen(text), "a file"); close(file);
    file = open(in_folder(name), flags); must(file >= 0, "open"); return file;
}
static int reads(int file, const char *wanted) { char text[32] = ""; ssize_t size = read(file, text, strlen(wanted)); return size == (ssize_t)strlen(wanted) && !memcmp(text, wanted, size); }

static int test_position(void) {
    int file = make_file("numbers", "0123456789", O_RDONLY); must(reads(file, "01"), "read");
    IN_COPY(reads(file, "234"));
    return reads(file, "23");
}
static int test_deleted_file(void) {
    int file = make_file("deleted", "0123456789", O_RDONLY); must(reads(file, "01") && !unlink(in_folder("deleted")), "unlink");
    IN_COPY(reads(file, "234"));
    return reads(file, "23");
}
static int test_closed_rights(void) {                   // the copy can not open the file again, so its use must be an error and no other data
    int file = make_file("rights", "0123456789", O_RDONLY); must(reads(file, "01") && !chmod(in_folder("rights"), 0), "chmod");
    IN_COPY(char byte; int is_error = read(file, &byte, 1) < 0; is_own ? is_error : 1);
    int is_right = reads(file, "23"); return is_right | (is_own ? 0 : is_right);
}
static int test_append(void) {
    int file = make_file("lines", "", O_WRONLY | O_APPEND);
    IN_COPY(int is_right = 1; for (int i = 0; i < 500; i++) is_right &= write(file, "copy\n", 5) == 5; is_right);
    for (int i = 0; i < 500; i++) must(write(file, "main\n", 5) == 5, "write");
    char line[16]; int count = 0; FILE *all = fopen(in_folder("lines"), "r"); while (fgets(line, sizeof line, all)) count += !strcmp(line, "copy\n") || !strcmp(line, "main\n"); fclose(all);
    return count == 1000;
}
static int test_lock(void) {
    int file = make_file("lock", "", O_RDWR); must(!flock(file, LOCK_EX), "flock");
    IN_COPY(flock(file, LOCK_UN); 1);
    int other = open(in_folder("lock"), O_RDWR); int is_held = flock(other, LOCK_EX | LOCK_NB) != 0;
    flock(file, LOCK_UN); return is_held && flock(other, LOCK_EX | LOCK_NB) == 0;
}
static int listen_somewhere(struct sockaddr_in *address) {
    int listener = socket(AF_INET, SOCK_STREAM, 0); socklen_t size = sizeof *address; if (!address->sin_port) *address = (struct sockaddr_in){.sin_family = AF_INET, .sin_addr.s_addr = htonl(INADDR_LOOPBACK)};
    if (bind(listener, (void *)address, sizeof *address) || listen(listener, 5) || getsockname(listener, (void *)address, &size)) { close(listener); return -1; }
    return listener;
}
static int test_connection_end(void) {                  // the other side must see the end when the program closes its connection
    struct sockaddr_in address = {0}; int listener = listen_somewhere(&address), connection = socket(AF_INET, SOCK_STREAM, 0); must(listener >= 0 && !connect(connection, (void *)&address, sizeof address), "connect");
    int other = accept(listener, 0, 0); fcntl(other, F_SETFD, 0);
    // The other side is a process of its own in the real case, so the copy closes that file here.
    IN_COPY(close(other); close(listener); char byte; signal(SIGPIPE, SIG_IGN); is_own ? read(connection, &byte, 1) == 0 && write(connection, "x", 1) < 0 && errno == EPIPE : 1);
    close(connection); char byte; return has_input(other, 200) && read(other, &byte, 1) == 0;
}
static int test_connection_data(void) {                 // the copy must not take the data of the program
    int pair[2]; must(!socketpair(AF_UNIX, SOCK_STREAM, 0, pair) && write(pair[1], "answer", 6) == 6, "socketpair");
    IN_COPY(char text[8]; fcntl(pair[0], F_SETFL, O_NONBLOCK); (void)!read(pair[0], text, 6); 1);
    fcntl(pair[0], F_SETFL, O_NONBLOCK); return reads(pair[0], "answer");
}
static int test_listener(void) {                        // when the program closes its port, another program can take it
    struct sockaddr_in address = {0}; int listener = listen_somewhere(&address); must(listener >= 0, "listen");
    IN_COPY(1);
    close(listener); return listen_somewhere(&address) >= 0;
}
static int test_own_pipe(void) {                        // a task wakes another task with a pipe that has both ends in the program
    int ends[2]; must(!pipe(ends), "pipe");
    IN_COPY(write(ends[1], "copy", 4) == 4 && has_input(ends[0], 200) && reads(ends[0], "copy"));
    must(write(ends[1], "main", 4) == 4, "write"); return has_input(ends[0], 200) && reads(ends[0], "main");
}
static int test_counter(void) {
    int counter = eventfd(5, EFD_NONBLOCK);
    IN_COPY(eventfd_t value = 0; !eventfd_read(counter, &value) && value == 5);
    eventfd_t value = 0; return !eventfd_read(counter, &value) && value == 5;
}
static int test_timer(void) {
    int timer = timerfd_create(CLOCK_MONOTONIC, TFD_NONBLOCK); struct itimerspec rest = {.it_value.tv_nsec = 100000000}; timerfd_settime(timer, 0, &rest, 0);
    IN_COPY(uint64_t count = 0; struct timespec from, to; clock_gettime(CLOCK_MONOTONIC, &from); int is_over = has_input(timer, 1000) && read(timer, &count, 8) == 8; clock_gettime(CLOCK_MONOTONIC, &to);
            is_over && count == 1 && (to.tv_sec - from.tv_sec) * 1000 + (to.tv_nsec - from.tv_nsec) / 1000000 < 150);
    uint64_t count = 0; return has_input(timer, 1000) && read(timer, &count, 8) == 8 && count == 1;
}
static int test_waits(void) {                           // a list of waits, with a pipe that has both ends in the program
    int ends[2], list = epoll_create1(0); must(!pipe(ends), "pipe"); struct epoll_event entry = {.events = EPOLLIN, .data.u64 = 77}, found; must(!epoll_ctl(list, EPOLL_CTL_ADD, ends[0], &entry), "epoll");
    IN_COPY(int is_right = write(ends[1], "x", 1) == 1 && epoll_wait(list, &found, 1, 200) == 1 && found.data.u64 == 77; char byte; (void)!read(ends[0], &byte, 1); epoll_ctl(list, EPOLL_CTL_DEL, ends[0], 0); is_right);
    must(write(ends[1], "y", 1) == 1, "write"); return epoll_wait(list, &found, 1, 200) == 1 && found.data.u64 == 77;
}
static int test_watch(void) {
    int list = inotify_init1(IN_NONBLOCK); must(inotify_add_watch(list, folder, IN_CREATE) >= 0, "inotify");
    IN_COPY(if (is_own) inotify_add_watch(list, folder, IN_CREATE); close(open(in_folder("new"), O_CREAT | O_WRONLY, 0600)); char event[500]; has_input(list, 200) && read(list, event, sizeof event) > 0);
    char event[500]; return has_input(list, 200) && read(list, event, sizeof event) > 0;
}
static int test_memory(void) {
    volatile int *memory = mmap(0, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0); *memory = 1;
    IN_COPY(int is_right = *memory == 1; *memory = 2; is_right);
    return *memory == 1;
}
static int test_window_memory(void) {                   // the memory that the software renderer of SDL shares with the window system has this form
    int number = shmget(IPC_PRIVATE, 65536, IPC_CREAT | 0600); volatile int *memory = shmat(number, 0, 0); shmctl(number, IPC_RMID, 0); *memory = 1;
    IN_COPY(int is_right = *memory == 1; *memory = 2; is_right);
    return *memory == 1;
}
static int test_file_memory(void) {
    int file = make_file("memory", "0123456789", O_RDWR); char *memory = mmap(0, 10, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0); must(memory != MAP_FAILED, "mmap");
    IN_COPY(int is_right = memory[0] == '0'; memory[0] = 'x'; is_right);
    return memory[0] == '0';
}
static int test_terminal(void) {
    int master = posix_openpt(O_RDWR | O_NOCTTY); must(master >= 0 && !grantpt(master) && !unlockpt(master), "a terminal"); int terminal = open(ptsname(master), O_RDWR | O_NOCTTY);
    IN_COPY(isatty(terminal) && write(terminal, "copy", 4) == 4);
    return has_input(master, 200) && reads(master, "copy") && write(terminal, "main", 4) == 4 && reads(master, "main");
}
static int test_started_program(void) {
    pid_t started = fork(); if (started == 0) { usleep(50000); _exit(7); }
    IN_COPY(waitpid(started, 0, 0) < 0 && errno == ECHILD);
    int status = 0; return waitpid(started, &status, 0) == started && WEXITSTATUS(status) == 7;
}

int main(void) {
    struct { const char *name; int (*test)(void); } tests[] = {
        {"the position in a file", test_position}, {"a deleted file", test_deleted_file}, {"a file that nobody can open again", test_closed_rights}, {"500 lines of each process at the end of one file", test_append},
        {"the lock of a file", test_lock}, {"the other side sees the end of a connection", test_connection_end}, {"the data of a connection", test_connection_data}, {"a port is free again", test_listener},
        {"a pipe with both ends in the program", test_own_pipe}, {"a counter", test_counter}, {"a timer", test_timer}, {"a list of waits", test_waits}, {"a watched folder", test_watch},
        {"shared memory", test_memory}, {"shared memory of a window", test_window_memory}, {"the memory of a file", test_file_memory}, {"the terminal", test_terminal}, {"a program that the program started", test_started_program}};
    int wrong = 0; printf("%-50s %-24s %s\n", "", "shared: program, copy", "own: program, copy");
    for (size_t i = 0; i < sizeof tests / sizeof *tests; i++) {
        printf("%-50s ", tests[i].name);
        for (is_own = 0; is_own < 2; is_own++) {
            snprintf(folder, sizeof folder, "/tmp/copy-outside-XXXXXX"); must(mkdtemp(folder) != 0, "mkdtemp"); fflush(stdout); pid_t process = fork();
            if (process == 0) { must(!pipe(to_copy) && !pipe(to_program), "pipe"); int is_right = tests[i].test(); kill(copy, SIGKILL); waitpid(copy, 0, 0); _exit(16 | is_right << 1 | copy_is_right); }
            int status; waitpid(process, &status, 0); int code = WIFEXITED(status) ? WEXITSTATUS(status) : 0; char text[40];
            snprintf(text, sizeof text, "%s, %s", code & 16 ? code & 2 ? "right" : "WRONG" : "FAILED", code & 1 ? "right" : "WRONG"); printf("%-24s ", text);
            wrong += is_own && code != 19;
            DIR *list = opendir(folder); struct dirent *entry; while ((entry = readdir(list))) if (entry->d_name[0] != '.') unlink(in_folder(entry->d_name)); closedir(list); rmdir(folder);
        }
        printf("\n");
    }
    printf("%d of the tests are wrong when the copy gives up the outside\n", wrong);
    return wrong != 0;
}
