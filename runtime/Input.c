// The inputs of a test: its questions about files of the machine, and the answers.
//
// The result of a test holds as long as the code that ran and each answer are the same. So a test can read each file, and the run process writes down each question
// with a key. The name of a question is that of the function of the system and the path, such as `getsize person.json`, and its key is the hash of the answer. A server
// asks each question again before it uses the kept result of the test. `ask_system` gives the answer for both.

#include "File.h"
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

const int64_t INPUT_LIMIT = 1 << 30;

static char *input_record;              // shared memory, or NULL when nobody asks for the inputs. It starts with the count of its bytes.
static int64_t input_record_size;
static int64_t *input_places;           // where each input starts in the record, at a place that comes from its bytes, or 0
static int64_t input_room;              // of `input_places`, a power of two
static int64_t input_count;

void record_inputs(char *record, int64_t size) {
    input_record = record;
    input_record_size = size;
    input_room = 256;
    input_count = 0;
    free(input_places);
    input_places = allocate(input_room, sizeof *input_places);
}

// The place in `input_places` of an input of the record, which is its question and its key, or the empty place for it. Behind each input that has a place, the record has
// room for `size` bytes.
static int64_t *find_input_place(const char *input, int64_t size) {
    uint64_t hash = 14695981039346656037u;
    for (int64_t index = 0; index < size; index++) hash = (hash ^ (unsigned char)input[index]) * 1099511628211u;
    int64_t place = hash & (input_room - 1);
    while (input_places[place] && memcmp(input_record + input_places[place], input, size) != 0) place = (place + 1) & (input_room - 1);
    return &input_places[place];
}

static void double_input_places(void) {
    int64_t end = sizeof(int64_t) + *(int64_t *)input_record;
    free(input_places);
    input_places = allocate(input_room *= 2, sizeof *input_places);
    for (int64_t start = sizeof(int64_t); start < end;) {
        const char *input = input_record + start;
        int64_t size = strlen(input) + 1;
        size += strlen(input + size) + 1;
        *find_input_place(input, size) = start;
        start += size;
    }
}

static bool is_in_kernel_folder(const char *path) {
    static const char *const FOLDERS[] = {"/proc", "/sys", "/dev"};
    for (size_t index = 0; index < sizeof FOLDERS / sizeof *FOLDERS; index++) {
        size_t size = strlen(FOLDERS[index]);
        if (strncmp(path, FOLDERS[index], size) == 0 && (path[size] == '/' || path[size] == 0)) return true;
    }
    return false;
}

// Whether a path names something that the kernel makes when a process reads it, such as `/proc/uptime`. The link `/proc/self/root` leads to another folder.
static bool is_made_by_kernel(const char *path) {
    char place[PATH_MAX];
    return is_in_kernel_folder(path) || (realpath(path, place) && is_in_kernel_folder(place));
}

// All bytes of a file, or the fault. An open of a pipe does not wait here.
static void read_whole_file(const char *path, Reply *reply) {
    int file = open(path, O_RDONLY | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    struct stat status;
    if (file < 0 || fstat(file, &status) < 0) {
        reply->result = -errno;
    } else if (S_ISDIR(status.st_mode)) {
        reply->result = REPLY_FOLDER;
    } else if (!S_ISREG(status.st_mode)) {
        reply->fault = ", which is no file and no folder";
    } else {
        int64_t room = status.st_size + 1, part = 1;
        reply->bytes = room <= INPUT_LIMIT ? reallocate(NULL, room) : NULL;
        while (reply->bytes && part > 0) {
            if (reply->count == room) reply->bytes = reallocate(reply->bytes, room *= 2);
            part = read(file, reply->bytes + reply->count, room - reply->count);
            if (part < 0) reply->result = -errno;
            else reply->count += part;
            if (reply->count > INPUT_LIMIT) break;
        }
        if (!reply->bytes || reply->count > INPUT_LIMIT) reply->fault = ", which has more than 1 GB";
    }
    if (file >= 0) close(file);
}

// The function of the system for a question whose answer has bytes. It says how many bytes it needs.
static void ask_for_bytes(int64_t call, const char *path, Reply *reply) {
    Array array = {.count = 4096};
    for (;;) {
        array.elements = reply->bytes = reallocate(reply->bytes, array.count);
        int64_t room = array.count;
        reply->result = answer_question(call, path, &array);
        if (reply->result <= room) break;
        array.count = reply->result;
    }
    if (reply->result >= 0) reply->count = reply->result;
}

Reply ask_system(int64_t call, const char *path) {
    Reply reply = {0};
    if (is_made_by_kernel(path)) {
        reply.fault = ", which the kernel makes at each read";
    } else if (call == CALL_OPENREAD) {
        read_whole_file(path, &reply);
    } else if (call == CALL_STAT || call == CALL_LSTAT) {
        Array numbers = {.elements = reallocate(NULL, STAT_COUNT * sizeof(int64_t)), .count = STAT_COUNT};
        reply.result = answer_question(call, path, &numbers);
        reply.bytes = numbers.elements;
        if (reply.result >= 0) reply.count = STAT_COUNT * sizeof(int64_t);
    } else if (call == CALL_GETMODE || call == CALL_GETLINKMODE || call == CALL_GETSIZE) {
        reply.result = answer_question(call, path, NULL);
    } else {
        ask_for_bytes(call, path, &reply);
    }
    return reply;
}

// The hash of the bytes of the answer. Without bytes, the key is the number that the system gives.
static void write_key(const Reply *reply, char key[HASH_DIGITS + 1]) {
    if (reply->fault) strcpy(key, "fault");
    else if (reply->result < 0 || !reply->bytes) snprintf(key, HASH_DIGITS + 1, "%lld", (long long)reply->result);
    else write_hash(reply->bytes, reply->count, key);
}

// Writes down a question of a test with its key, once. A file that changed during the test stands there with two keys, and the result then holds for no later request.
// The result is false when the record is full.
bool record_input(int64_t call, const char *path, const Reply *reply) {
    if (!input_record) return true;
    char key[HASH_DIGITS + 1];
    write_key(reply, key);
    int64_t *size = (int64_t *)input_record, start = sizeof *size + *size;
    int64_t question_size = strlen(get_call_name(call)) + 1 + strlen(path) + 1, count = question_size + strlen(key) + 1;
    if (start + count > input_record_size - (int64_t)sizeof *size) return false;         // the reader takes whole numbers of 8 bytes
    char *input = input_record + start;
    sprintf(input, "%s %s", get_call_name(call), path);
    strcpy(input + question_size, key);
    int64_t *place = find_input_place(input, count);
    if (*place) return true;
    *place = start;
    *size += count;
    if (2 * ++input_count > input_room) double_input_places();
    return true;
}

// An agent can delete its folder before its request ends. A relative path then starts at `/`, for each question in the same way.
void enter_agent_folder(const char *path) {
    if (chdir(path) < 0 && chdir("/") < 0) fail("cannot use the folder of the agent");
}

// The key that a question has now for an agent in a folder. `name` is one that `record_input` wrote. The text stays until the next call. A server calls this, and it
// works in the folder of its store.
const char *find_input_key(const char *agent_folder, const char *name) {
    static char key[HASH_DIGITS + 1];
    int folder = open(".", O_PATH | O_DIRECTORY | O_CLOEXEC);
    if (folder < 0) fail("cannot open the working folder");
    enter_agent_folder(agent_folder);
    const char *space = strchr(name, ' ');
    int64_t call = space ? find_call(name, space - name) : 0;
    if (!is_question_call(call)) fail("a question about a file has an unknown function");
    Reply reply = ask_system(call, space + 1);
    write_key(&reply, key);
    free(reply.bytes);
    if (fchdir(folder) < 0) fail("cannot go back to the working folder");
    close(folder);
    return key;
}

// The command `giulia find-input-keys <folder of the agent>`: reads names, each one with a zero byte after it, and writes their keys in the same way.
void find_input_keys(const char *agent_folder) {
    char *names = NULL;
    int64_t count = 0, room = 0, part;
    do {
        if (count == room) names = reallocate(names, room = 2 * room + 65536);
        part = read(STDIN_FILENO, names + count, room - count);
        if (part < 0) fail("cannot read");
        count += part;
    } while (part > 0);
    if (count > 0 && names[count - 1] != 0) fail("a name has no end");
    for (const char *name = names; name < names + count; name += strlen(name) + 1) {
        const char *key = find_input_key(agent_folder, name);
        write_bytes(STDOUT_FILENO, key, strlen(key) + 1);
    }
}
