// Sends one command of an agent to the server of the store, and prints the answer. The executable
// lies in the folder of the store, and so does the socket of the server. The first byte of an answer is
// `0` for a good request, `1` for another one, and `r` when this process must run a program. An answer ends with
// a line end. The fault of a process that sent a part of its answer comes after this part, and takes its place.

#include "Runtime.h"
#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

typedef struct {
    char *bytes;
    size_t size, capacity;
} Buffer;

// Reads until the end of a file, or until the other side closes. A server that did not read the whole request
// gives an error in place of the end.
static void read_all(Buffer *buffer, int file) {
    for (;;) {
        if (buffer->size == buffer->capacity) {
            buffer->capacity = 2 * buffer->capacity + 65536;
            buffer->bytes = reallocate(buffer->bytes, buffer->capacity);
        }
        ssize_t count = read(file, buffer->bytes + buffer->size, buffer->capacity - buffer->size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0 && errno != ECONNRESET) fail("cannot read");
        if (count <= 0) return;
        buffer->size += count;
    }
}

// The path of a file in the folder of the store, which is the folder of this executable.
static char *make_store_path(const char *name) {
    char path[4096];
    ssize_t size = readlink("/proc/self/exe", path, sizeof path);
    char *end = size > 0 ? memrchr(path, '/', size) : NULL;
    if (!end) fail("cannot find the folder of the store");
    size_t folder_size = end + 1 - path, name_size = strlen(name) + 1;
    char *result = memcpy(allocate(folder_size + name_size, 1), path, folder_size);
    memcpy(result + folder_size, name, name_size);
    return result;
}

static const char SOCKET_FILE[] = "socket";                 // `server/Server.gl` makes it

static void check_socket_path(const char *path) {
    const size_t size = strlen(path), limit = sizeof ((struct sockaddr_un *)NULL)->sun_path - 1;
    if (size <= limit) return;
    char text[PATH_MAX + 200];
    snprintf(text, sizeof text, "the path of the store is too long: %s has %zu bytes, and the path of a socket can have %zu", path, size, limit);
    errno = 0;
    fail(text);
}

// Ends the start of a server in the working folder when no command could reach it.
void check_store_path(void) {
    char path[PATH_MAX + sizeof SOCKET_FILE];
    if (!getcwd(path, PATH_MAX)) fail("cannot find the folder of the store");
    strcat(strcat(path, "/"), SOCKET_FILE);
    check_socket_path(path);
}

static int connect_to_server(void) {
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    const char *path = make_store_path(SOCKET_FILE);
    check_socket_path(path);
    strcpy(address.sun_path, path);
    int connection = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (connection < 0) fail("cannot make a socket");
    if (connect(connection, (struct sockaddr *)&address, sizeof address) < 0) fail("no server has this store open");
    return connection;
}

// The server has another working folder than the agent, so it gets the whole path.
static char *make_whole_path(char *path) {
    char folder[4096];
    if (path[0] == '/') return path;
    if (!getcwd(folder, sizeof folder)) fail("cannot find the working folder");
    size_t folder_size = strlen(folder), size = strlen(path) + 1;
    char *result = memcpy(allocate(folder_size + 1 + size, 1), folder, folder_size);
    result[folder_size] = '/';
    memcpy(result + folder_size + 1, path, size);
    return result;
}

// The file of `build` is its third word that is not a part of an option. The options `--safety <level>`, `--processor <name>`,
// `--search-threads <number>` and `--small` can stand at each place after the command.
static void make_build_path_whole(int argument_count, char **arguments) {
    int count = 0;
    for (int index = 1; index < argument_count; index++) {
        if (strcmp(arguments[index], "--safety") == 0 || strcmp(arguments[index], "--processor") == 0 || strcmp(arguments[index], "--search-threads") == 0) {
            index++;
        } else if (strcmp(arguments[index], "--small") != 0 && ++count == 3) {
            arguments[index] = make_whole_path(arguments[index]);
            return;
        }
    }
}

// A server has another working folder, so the repository of a setting such as `git=shop.git:main:program` gets its whole path. `git=` alone takes the setting away.
static void make_setting_path_whole(char **argument) {
    if (strncmp(*argument, "git=", 4) != 0 || (*argument)[4] == 0) return;
    char *path = make_whole_path(*argument + 4);
    char *whole = allocate(strlen(path) + 5, 1);
    memcpy(whole, "git=", 4);
    *argument = strcpy(whole + 4, path) - 4;
}

// Whether the command says that there is an input: `set` and `explain-fault` always have one, `evaluate` when its code is `-`, and `merge` when an option after the two branches is
// `-`. In each other command, `-` is a name or a text. An agent can have an input that never ends, so a command without an input does not read it.
// The option `--message <text>` can stand at each place after the command, and its two words do not count.
static bool has_input(int argument_count, char **arguments) {
    if (argument_count == 0) return false;
    if (strcmp(arguments[0], "set") == 0 || strcmp(arguments[0], "explain-fault") == 0) return true;
    bool is_merge = strcmp(arguments[0], "merge") == 0;
    if (!is_merge && strcmp(arguments[0], "evaluate") != 0) return false;
    int count = 0;
    for (int index = 1; index < argument_count; index++) {
        if (strcmp(arguments[index], "--message") == 0) {
            index++;
        } else if (++count == 2 && !is_merge) {
            return strcmp(arguments[index], "-") == 0;
        } else if (count > 2 && strcmp(arguments[index], "-") == 0) {
            return true;
        }
    }
    return false;
}

// Sends a part of the request. When the server closed the connection, its answer tells the reason.
static void send_bytes(int connection, const void *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = send(connection, bytes, size, MSG_NOSIGNAL);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0 && errno != EPIPE && errno != ECONNRESET) fail("cannot write");
        if (count < 0) return;
        bytes = (const char *)bytes + count;
        size -= count;
    }
}

int run_client(int argument_count, char **arguments) {
    if (argument_count == 3 && strcmp(arguments[0], "save") == 0) arguments[2] = make_whole_path(arguments[2]);
    if (argument_count >= 3 && strcmp(arguments[0], "write-seed") == 0) arguments[2] = make_whole_path(arguments[2]);
    // `giulia profile <samples>`, where no name of a function stands behind the folder.
    if (argument_count == 2 || (argument_count == 3 && strcmp(arguments[2], "--all") == 0)) {
        if (strcmp(arguments[0], "profile") == 0) arguments[1] = make_whole_path(arguments[1]);
    }
    if (argument_count >= 4 && strcmp(arguments[0], "build") == 0) make_build_path_whole(argument_count, arguments);
    if (argument_count > 1 && (strcmp(arguments[0], "load") == 0 || strcmp(arguments[0], "explain-fault") == 0)) arguments[1] = make_whole_path(arguments[1]);
    if (argument_count == 3 && strcmp(arguments[0], "branch-settings") == 0) make_setting_path_whole(&arguments[2]);
    Buffer request = {0};
    for (int index = 0; index < argument_count; index++) {
        size_t size = strlen(arguments[index]) + 1;
        request.bytes = reallocate(request.bytes, request.size + size);
        memcpy(request.bytes + request.size, arguments[index], size);
        request.size = request.capacity = request.size + size;
    }
    // The folder of the agent is the last text. A test reads the files of the agent, and the server has another working folder.
    char folder[PATH_MAX];
    if (!getcwd(folder, sizeof folder)) strcpy(folder, "/");
    size_t folder_size = strlen(folder) + 1;
    request.bytes = reallocate(request.bytes, request.size + folder_size);
    memcpy(request.bytes + request.size, folder, folder_size);
    request.size = request.capacity = request.size + folder_size;
    if (has_input(argument_count, arguments)) read_all(&request, STDIN_FILENO);
    int connection = connect_to_server();
    // The number of texts is negative. A positive number is the sign of a client that sends no folder.
    int64_t header[2] = {request.size, -(argument_count + 1)};
    send_bytes(connection, header, sizeof header);
    send_bytes(connection, request.bytes, request.size);
    Buffer answer = {allocate(1, 1), 1, 1};
    if (!read_bytes(connection, answer.bytes, 1)) fail("the server gave no answer");
    if (answer.bytes[0] == 'r') run_program(connection, make_store_path(""));
    read_all(&answer, connection);
    char *start = answer.bytes, *end = start + answer.size, *zero = memrchr(start, 0, answer.size);
    if (zero && end - zero >= (ptrdiff_t)sizeof FAULT_START && !memcmp(zero, FAULT_START, sizeof FAULT_START - 1)) start = zero + 1;
    if (end[-1] != '\n') {
        errno = 0;
        fail("the server gave only a part of the answer");
    }
    write_bytes(STDOUT_FILENO, start + 1, end - start - 1);
    return start[0] == '0' ? 0 : 1;
}
