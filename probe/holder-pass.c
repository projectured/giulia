// The probe of a holder, item 2 of step 1 of plan/pending/a-holder-keeps-the-program-of-a-branch.md. It measures the time from the connection of an agent to
// the first byte of the answer, in three ways:
//
//   server   the server makes a copy of itself for the request, as now. The server has little memory.
//   large    the same, but the server has as much memory as a holder.
//   holder   the server reads the first bytes with MSG_PEEK, and gives the connection to a holder through a socket pair with SCM_RIGHTS. The holder has much
//            memory. It makes the copy with clone3 and CLONE_PARENT | CLONE_PIDFD, and gives the pidfd back to the server, which waits for its end.
//
//   cc -O2 -o /tmp/holder-pass probe/holder-pass.c && /tmp/holder-pass [<MB of the holder>] [<requests>]

#define _GNU_SOURCE
#include <linux/sched.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define REQUEST_SIZE 64

static void fail(const char *what) {
    perror(what);
    exit(1);
}

static double now(void) {
    struct timespec time;
    clock_gettime(CLOCK_MONOTONIC, &time);
    return time.tv_sec + time.tv_nsec * 1e-9;
}

static void send_file(int socket, int file) {
    char byte = 0;
    struct iovec part = {.iov_base = &byte, .iov_len = 1};
    union {
        struct cmsghdr header;
        char space[CMSG_SPACE(sizeof(int))];
    } control;
    memset(&control, 0, sizeof(control));
    struct msghdr message = {.msg_iov = &part, .msg_iovlen = 1, .msg_control = control.space, .msg_controllen = sizeof(control.space)};
    struct cmsghdr *header = CMSG_FIRSTHDR(&message);
    header->cmsg_level = SOL_SOCKET;
    header->cmsg_type = SCM_RIGHTS;
    header->cmsg_len = CMSG_LEN(sizeof(int));
    memcpy(CMSG_DATA(header), &file, sizeof(int));
    if (sendmsg(socket, &message, 0) < 0) fail("sendmsg");
}

static int receive_file(int socket) {
    char byte;
    struct iovec part = {.iov_base = &byte, .iov_len = 1};
    union {
        struct cmsghdr header;
        char space[CMSG_SPACE(sizeof(int))];
    } control;
    struct msghdr message = {.msg_iov = &part, .msg_iovlen = 1, .msg_control = control.space, .msg_controllen = sizeof(control.space)};
    if (recvmsg(socket, &message, MSG_CMSG_CLOEXEC) <= 0) fail("recvmsg");
    int file;
    memcpy(&file, CMSG_DATA(CMSG_FIRSTHDR(&message)), sizeof(int));
    return file;
}

// Memory that the process wrote, as a holder has it, in pages of 4 kB. The global variable keeps the compiler from removing it.
static char *volatile kept_memory;

static void take_memory(size_t megabytes) {
    size_t size = megabytes << 20;
    kept_memory = malloc(size);
    for (size_t place = 0; place < size; place += 4096) kept_memory[place] = 1;
}

// The answer of a request: read it, and write the first byte.
static void answer(int connection) {
    char request[REQUEST_SIZE];
    size_t size = 0;
    while (size < REQUEST_SIZE) {
        ssize_t count = read(connection, request + size, REQUEST_SIZE - size);
        if (count <= 0) _exit(1);
        size += count;
    }
    if (write(connection, "0", 1) != 1) _exit(1);
    _exit(0);
}

static int open_listener(const char *path) {
    int listener = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    strncpy(address.sun_path, path, sizeof(address.sun_path) - 1);
    unlink(path);
    if (bind(listener, (struct sockaddr *)&address, sizeof(address)) < 0 || listen(listener, 1024) < 0) fail("listen");
    return listener;
}

// The holder: take a connection from the server, make a copy for it, and give the pidfd of the copy back.
static void run_holder(int link) {
    for (;;) {
        int connection = receive_file(link);
        int pidfd = -1;
        // With CLONE_PARENT, the copy takes the exit signal of the holder, and clone3 refuses another one.
        struct clone_args arguments = {.flags = CLONE_PARENT | CLONE_PIDFD, .pidfd = (uint64_t)(uintptr_t)&pidfd, .exit_signal = 0};
        long process = syscall(SYS_clone3, &arguments, sizeof(arguments));
        if (process < 0) fail("clone3");
        if (process == 0) answer(connection);
        close(connection);
        send_file(link, pidfd);
        close(pidfd);
    }
}

// The server: take each connection, and answer it with a copy of itself, or with a copy of the holder.
static void run_server(int listener, int link, int request_count) {
    for (int index = 0; index < request_count; index++) {
        int connection = accept4(listener, NULL, NULL, SOCK_CLOEXEC);
        if (connection < 0) fail("accept");
        if (link < 0) {
            pid_t process = fork();
            if (process == 0) answer(connection);
            close(connection);
            waitpid(process, NULL, 0);
            continue;
        }
        // The command and the branch are in the first bytes.
        struct pollfd wait = {.fd = connection, .events = POLLIN};
        poll(&wait, 1, -1);
        char head[REQUEST_SIZE];
        if (recv(connection, head, sizeof(head), MSG_PEEK) <= 0) fail("recv");
        send_file(link, connection);
        int pidfd = receive_file(link);
        close(connection);
        siginfo_t information;
        if (waitid(P_PIDFD, pidfd, &information, WEXITED) < 0) fail("waitid");
        close(pidfd);
    }
}

static double measure(const char *path, int request_count, double *times) {
    for (int index = 0; index < request_count; index++) {
        double start = now();
        int connection = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
        struct sockaddr_un address = {.sun_family = AF_UNIX};
        strncpy(address.sun_path, path, sizeof(address.sun_path) - 1);
        if (connect(connection, (struct sockaddr *)&address, sizeof(address)) < 0) fail("connect");
        char request[REQUEST_SIZE] = "set main --from 12";
        if (write(connection, request, sizeof(request)) != sizeof(request)) fail("write");
        char byte;
        if (read(connection, &byte, 1) != 1) fail("read");
        times[index] = now() - start;
        close(connection);
    }
    return 0;
}

static int compare(const void *one, const void *other) {
    double a = *(const double *)one, b = *(const double *)other;
    return a < b ? -1 : a > b;
}

int main(int count, char **arguments) {
    size_t megabytes = count > 1 ? atoi(arguments[1]) : 200;
    int request_count = count > 2 ? atoi(arguments[2]) : 2000;
    signal(SIGCHLD, SIG_DFL);
    const char *kinds[] = {"server", "large", "holder"};
    for (int round = 0; round < 3; round++) {
        for (int kind = 0; kind < 3; kind++) {
            char path[64];
            snprintf(path, sizeof(path), "/tmp/holder-pass-%d", getpid());
            int listener = open_listener(path);
            // The holder is a child of the server, so that CLONE_PARENT makes each copy a child of the server too.
            pid_t server = fork();
            if (server == 0) {
                int links[2] = {-1, -1};
                pid_t holder = -1;
                if (kind == 2) {
                    if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, links) < 0) fail("socketpair");
                    holder = fork();
                    if (holder == 0) {
                        close(links[0]);
                        close(listener);
                        take_memory(megabytes);
                        run_holder(links[1]);
                    }
                    close(links[1]);
                }
                if (kind == 1) take_memory(megabytes);
                run_server(listener, links[0], request_count);
                if (holder > 0) {
                    kill(holder, SIGKILL);
                    waitpid(holder, NULL, 0);
                }
                _exit(0);
            }
            close(listener);
            usleep(kind == 0 ? 10000 : 300000);
            double *times = malloc(request_count * sizeof(double));
            measure(path, request_count, times);
            waitpid(server, NULL, 0);
            unlink(path);
            qsort(times, request_count, sizeof(double), compare);
            printf("round %d, %-7s %zu MB: median %.3f ms, 10 %% %.3f ms, 90 %% %.3f ms\n", round + 1, kinds[kind], kind == 0 ? 0 : megabytes,
                   1000 * times[request_count / 2], 1000 * times[request_count / 10], 1000 * times[request_count * 9 / 10]);
            fflush(stdout);
            free(times);
        }
    }
    return 0;
}
