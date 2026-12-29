// Runs a server and kills one of its processes before its n-th system call. What a process gives to other processes goes through a system call, so the kills
// before each call show each state that a kill can leave to them. `HolderKills.jl` uses it: `KillAtCall <file> <command> <arguments>...`.
//
// The file has 11 numbers of 8 bytes, which the tests and this program map. The tests write the kind of the target and the number of the call, and then the
// number of the order. This program answers with the process that it killed and the call, or says that the target did its work without this call.
//
// An order can end a second process at the same time: the partner of the target. This is the process that made the target, and for a holder the copy that it
// made for the request. The server stops at each of its system calls until this program lets it go on, so it finds both ends in the order of the signals.
//
// The calls of a new process count from its start. Those of a holder that was there count from the end of the `recvmsg` that gives it the request to the next
// `recvmsg`. Before that, the holder can still end the request before the order, or search for free memory, and the number of these calls is not always the same.
//
// The server makes a copy of itself only for a request, and a holder too. So after a holder made its copy for a request, each more copy of the two is a second
// process that does this request. This program sees each new process before it runs, so the count is there before the process can answer.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/ptrace.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <linux/ptrace.h>
#include <unistd.h>

// The holder that was there before the order; the copy of a holder for a request; the holder that such a copy makes; a copy of the server.
enum Target { HOLDER = 1, REQUEST, NEXT_HOLDER, SERVER_COPY };

struct Orders {
    volatile int64_t order, target, call;       // from the tests; `order` is the last one that they write
    volatile int64_t done, process, killed_call; // to the tests: the order whose kill was done, the process, and the number of the call in the system
    volatile int64_t count;                      // the calls of the target until now
    volatile int64_t found;                      // the target of the order, or 0
    volatile int64_t finished;                   // the order whose target did its work and did not get the signal
    volatile int64_t partner;                    // from the tests: 0 for no second signal, 1 for one after the signal of the target, 2 for one before it
    volatile int64_t second;                     // to the tests: the processes that got the request of the order after a holder made its copy for it
};

#define PROCESS_ROOM 4194304
// Who made a process. `FROM_REQUEST` is a copy of a request whose parent is the server.
enum Origin { UNKNOWN, FROM_ROOT, FROM_HOLDER, FROM_REQUEST, OTHER };
static struct Process {
    bool is_known, is_waiting;               // it had its first stop; it waits after its first stop until the event of the process that made it
    enum Origin origin;
    int64_t order;                           // the last order before this process started
    int64_t call;                            // its last system call
    pid_t maker;
} processes[PROCESS_ROOM];

// Ends the target of the order, and its partner when the order asks for it and the partner lives.
static void end_processes(pid_t target, pid_t partner, int64_t place) {
    bool has_partner = place != 0 && partner > 0 && processes[partner].is_known;
    if (has_partner && place == 2) kill(partner, SIGKILL);
    kill(target, SIGKILL);
    if (has_partner && place == 1) kill(partner, SIGKILL);
}

static void read_name(pid_t process, char *name, size_t size) {
    char path[64];
    snprintf(path, sizeof path, "/proc/%d/comm", process);
    int file = open(path, O_RDONLY | O_CLOEXEC);
    ssize_t count = file < 0 ? 0 : read(file, name, size - 1);
    if (file >= 0) close(file);
    name[count > 0 ? count - 1 : 0] = 0;
}

static pid_t read_parent(pid_t process) {
    char path[64], text[512];
    snprintf(path, sizeof path, "/proc/%d/stat", process);
    int file = open(path, O_RDONLY | O_CLOEXEC);
    ssize_t count = file < 0 ? 0 : read(file, text, sizeof text - 1);
    if (file >= 0) close(file);
    text[count > 0 ? count : 0] = 0;
    char *end = strrchr(text, ')');
    int parent = 0;
    if (end) sscanf(end + 2, "%*c %d", &parent);
    return parent;
}

int main(int count, char **arguments) {
    if (count < 3) return 2;
    int file = open(arguments[1], O_RDWR | O_CLOEXEC);
    struct Orders *orders = mmap(NULL, sizeof *orders, PROT_READ | PROT_WRITE, MAP_SHARED, file, 0);
    if (orders == MAP_FAILED) return 2;
    pid_t root = fork();
    if (root == 0) {
        ptrace(PTRACE_TRACEME, 0, 0, 0);
        raise(SIGSTOP);
        execvp(arguments[2], arguments + 2);
        _exit(127);
    }
    int status;
    waitpid(root, &status, 0);
    ptrace(PTRACE_SETOPTIONS, root, 0, PTRACE_O_TRACESYSGOOD | PTRACE_O_TRACEFORK | PTRACE_O_TRACEVFORK | PTRACE_O_TRACECLONE | PTRACE_O_TRACEEXEC | PTRACE_O_EXITKILL);
    processes[root] = (struct Process){.is_known = true, .origin = OTHER};
    ptrace(PTRACE_SYSCALL, root, 0, 0);
    int64_t order = 0;
    pid_t last_request = 0;                  // the newest copy that a holder made for a request
    int64_t copied_order = -1;               // the order in which a holder made this copy
    while (true) {
        pid_t process = waitpid(-1, &status, __WALL);
        if (process < 0) {
            if (errno == EINTR) continue;
            return 0;
        }
        order = orders->order;
        if (WIFEXITED(status) || WIFSIGNALED(status)) {
            processes[process] = (struct Process){0};
            if (orders->found == process && orders->done != order) orders->finished = order;
            if (process == root) return 0;
            continue;
        }
        if (!WIFSTOPPED(status)) continue;
        int stop_signal = WSTOPSIG(status), event = status >> 16, passed = 0;
        if (event == PTRACE_EVENT_FORK || event == PTRACE_EVENT_VFORK || event == PTRACE_EVENT_CLONE) {
            unsigned long made = 0;
            ptrace(PTRACE_GETEVENTMSG, process, 0, &made);
            char name[32];
            read_name(process, name, sizeof name);
            bool is_beside = read_parent(made) == root;
            enum Origin origin = process == root ? FROM_ROOT : !is_beside ? OTHER : !strcmp(name, "holder") ? FROM_HOLDER :
                                 !strcmp(name, "request") ? FROM_REQUEST : OTHER;
            bool is_waiting = processes[made].is_waiting;
            processes[made] = (struct Process){is_waiting, false, origin, order, 0, process};
            if ((origin == FROM_HOLDER || origin == FROM_ROOT) && copied_order == order) orders->second++;
            if (origin == FROM_HOLDER) {
                last_request = made;
                copied_order = order;
            }
            if (is_waiting) ptrace(PTRACE_SYSCALL, made, 0, 0);
        } else if (stop_signal == (SIGTRAP | 0x80)) {
            struct ptrace_syscall_info info;
            ptrace(PTRACE_GET_SYSCALL_INFO, process, sizeof info, &info);
            if (info.op == PTRACE_SYSCALL_INFO_ENTRY && orders->done != order && order != 0) {
                if (orders->found == 0) {
                    bool is_target = false, is_new = processes[process].order == order;
                    enum Origin origin = processes[process].origin;
                    if (orders->target == REQUEST) is_target = is_new && origin == FROM_HOLDER;
                    else if (orders->target == NEXT_HOLDER) is_target = is_new && origin == FROM_REQUEST;
                    else if (orders->target == SERVER_COPY) is_target = is_new && origin == FROM_ROOT;
                    if (is_target) orders->found = process;
                }
                if (orders->found == process && orders->target == HOLDER && info.entry.nr == SYS_recvmsg) {
                    orders->finished = order;
                } else if (orders->found == process && orders->finished != order && ++orders->count == orders->call) {
                    orders->process = process;
                    orders->killed_call = info.entry.nr;
                    pid_t partner = 0;       // a copy of the server has none, because the server made it
                    if (orders->target == REQUEST || orders->target == NEXT_HOLDER) partner = processes[process].maker;
                    if (orders->target == HOLDER && processes[last_request].order == order) partner = last_request;
                    end_processes(process, partner, orders->partner);
                    __sync_synchronize();
                    orders->done = order;
                    continue;
                }
            } else if (info.op == PTRACE_SYSCALL_INFO_EXIT && processes[process].call == SYS_recvmsg && info.exit.rval > 0 && order != 0 &&
                       orders->target == HOLDER && orders->found == 0 && orders->done != order && processes[process].order != order) {
                char name[32];
                read_name(process, name, sizeof name);
                if (!strcmp(name, "holder")) orders->found = process;
            }
            if (info.op == PTRACE_SYSCALL_INFO_ENTRY) processes[process].call = info.entry.nr;
        } else if (stop_signal == SIGSTOP && !processes[process].is_known) {
            processes[process].is_known = true;
            if (processes[process].origin == UNKNOWN) {
                processes[process].is_waiting = true;
                continue;
            }
        } else if (stop_signal != SIGTRAP) {
            passed = stop_signal;
        }
        ptrace(PTRACE_SYSCALL, process, 0, passed);
    }
}
