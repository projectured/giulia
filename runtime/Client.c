// Sends one command of an agent to the server of the store, and prints the answer. The executable
// lies in the folder of the store, and so does the socket of the server.

#include "Runtime.h"
#include <errno.h>
#include <stdbool.h>
#include <stdio.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

typedef struct {
    char *bytes;
    size_t size, capacity;
} Buffer;

// Reads until the end of a file, or until the other side closes.
static void read_all(Buffer *buffer, int file) {
    for (;;) {
        if (buffer->size == buffer->capacity) {
            buffer->capacity = 2 * buffer->capacity + 65536;
            buffer->bytes = reallocate(buffer->bytes, buffer->capacity);
        }
        ssize_t count = read(file, buffer->bytes + buffer->size, buffer->capacity - buffer->size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0) fail("cannot read");
        if (count == 0) return;
        buffer->size += count;
    }
}

static void write_all(int file, const char *bytes, size_t size) {
    while (size > 0) {
        ssize_t count = write(file, bytes, size);
        if (count < 0 && errno == EINTR) continue;
        if (count < 0) fail("cannot write");
        bytes += count;
        size -= count;
    }
}

static int connect_to_server(void) {
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    ssize_t size = readlink("/proc/self/exe", address.sun_path, sizeof address.sun_path);
    char *end = size > 0 ? memrchr(address.sun_path, '/', size) : NULL;
    if (!end || end + sizeof "/socket" > address.sun_path + sizeof address.sun_path) fail("the path of the store is too long");
    strcpy(end, "/socket");
    int connection = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (connection < 0) fail("cannot make a socket");
    if (connect(connection, (struct sockaddr *)&address, sizeof address) < 0) fail("no server has this store open");
    return connection;
}

int run_client(int argument_count, char **arguments) {
    // The input is read only when the command says that there is one. An agent can have an input that never ends.
    bool has_input = argument_count > 0 && (strcmp(arguments[0], "set") == 0 || strcmp(arguments[argument_count - 1], "-") == 0);
    Buffer request = {0};
    for (int index = 0; index < argument_count; index++) {
        size_t size = strlen(arguments[index]) + 1;
        request.bytes = reallocate(request.bytes, request.size + size);
        memcpy(request.bytes + request.size, arguments[index], size);
        request.size = request.capacity = request.size + size;
    }
    if (has_input) read_all(&request, STDIN_FILENO);
    int connection = connect_to_server();
    int64_t header[2] = {request.size, argument_count};
    write_all(connection, (char *)header, sizeof header);
    write_all(connection, request.bytes, request.size);
    Buffer answer = {0};
    read_all(&answer, connection);
    if (answer.size == 0) fail("the server gave no answer");
    write_all(STDOUT_FILENO, answer.bytes + 1, answer.size - 1);
    return answer.bytes[0] == '0' ? 0 : 1;
}
