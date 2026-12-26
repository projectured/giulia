// `call_system(:mkdir, path, mode)`: the functions of Linux for files and folders that a program can call. The library makes `open`, `read`, `readdir` and the
// other functions of Julia from them.
//
// Each function gives a number that is not negative, or the number of its error below 0, as the kernel does. A function that gives bytes writes them into an
// array of the program and sets the count of its elements. When the array is too small, it changes nothing and gives the number of bytes that it needs.
// So nothing here takes memory of the program, and no value moves.

#include "File.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/random.h>
#include <unistd.h>

// The result for a name with a byte 0, which the kernel can not take. The numbers of the errors of Linux are below 4,096.
enum { NAME_WITH_ZERO = -4096 };

static int64_t give_result(int64_t result) { return result < 0 ? -errno : result; }

int64_t give_bytes(Array *array, const char *bytes, int64_t count) {
    if (count <= array->count) {
        memcpy(array->elements, bytes, count);
        array->count = count;
    }
    return count;
}

// ------------------------------------------------------------------------------------------------------------------------------ open files

// The bytes from a place of the file on, or from the place where the file stands when `place` is negative, as for a pipe and a terminal. 0 is the end.
int64_t read_file(int file, Array *array, int64_t place) {
    int64_t count = place < 0 ? read(file, array->elements, array->count) : pread(file, array->elements, array->count, place);
    if (count < 0) return -errno;
    array->count = count;
    return count;
}

// All bytes, also when the kernel takes them in parts. A signal before the first byte ends the call, so that the program can look for a stop.
int64_t write_file(int file, const char *bytes, int64_t count, int64_t place) {
    int64_t written = 0;
    while (written < count) {
        int64_t part = place < 0 ? write(file, bytes + written, count - written) : pwrite(file, bytes + written, count - written, place + written);
        if (part < 0 && (errno != EINTR || written == 0)) return -errno;
        if (part > 0) written += part;
    }
    return written;
}

// ------------------------------------------------------------------------------------------------------------------------------- questions

int64_t describe_status(const struct stat *status, Array *numbers) {
    if (numbers->count < STAT_COUNT) return STAT_COUNT;
    const int64_t values[STAT_COUNT] = {status->st_dev, status->st_ino, status->st_mode, status->st_nlink, status->st_uid, status->st_gid, status->st_rdev,
                                        status->st_size, status->st_blksize, status->st_blocks, status->st_mtim.tv_sec, status->st_mtim.tv_nsec,
                                        status->st_ctim.tv_sec, status->st_ctim.tv_nsec};
    memcpy(numbers->elements, values, sizeof values);
    return 0;
}

static int compare_names(const void *name, const void *other) { return strcmp(*(char *const *)name, *(char *const *)other); }

FileNames read_file_names(int file) {
    FileNames names = {0};
    DIR *folder = file < 0 ? NULL : fdopendir(file);
    if (!folder) {
        names.error = errno;
        return names;
    }
    struct dirent *entry;
    while (errno = 0, (entry = readdir(folder))) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        if (names.count == names.room) {
            names.room = 2 * names.room + 16;
            names.texts = reallocate(names.texts, names.room * sizeof *names.texts);
        }
        size_t size = strlen(entry->d_name) + 1;
        names.texts[names.count++] = memcpy(reallocate(NULL, size), entry->d_name, size);
    }
    names.error = errno;
    closedir(folder);
    if (names.count > 0) qsort(names.texts, names.count, sizeof *names.texts, compare_names);
    return names;
}

void free_file_names(FileNames *names) {
    for (int64_t index = 0; index < names->count; index++) free(names->texts[index]);
    free(names->texts);
}

// Each name has a byte 0 after it.
int64_t list_folder(int file, Array *array) {
    FileNames names = read_file_names(file);
    int64_t size = 0;
    for (int64_t index = 0; index < names.count; index++) size += strlen(names.texts[index]) + 1;
    if (names.error == 0 && size <= array->count) {
        char *target = array->elements;
        for (int64_t index = 0; index < names.count; index++) target = stpcpy(target, names.texts[index]) + 1;
        array->count = size;
    }
    free_file_names(&names);
    return names.error ? -names.error : size;
}

static int64_t find_link_target(const char *path, Array *array) {
    char target[PATH_MAX];
    int64_t count = readlink(path, target, sizeof target);
    return count < 0 ? -errno : give_bytes(array, target, count);
}

static int64_t find_real_path(const char *path, Array *array) {
    char *found = realpath(path, NULL);
    if (!found) return -errno;
    int64_t count = give_bytes(array, found, strlen(found));
    free(found);
    return count;
}

// Makes a folder. `pattern` ends with `XXXXXX`, and the name of the folder has other letters there.
static int64_t make_temporary_folder(const Text *pattern, Array *array) {
    if (array->count < pattern->count) return pattern->count;
    char *path = memcpy(reallocate(NULL, pattern->count + 1), pattern->bytes, pattern->count + 1);
    int64_t count = mkdtemp(path) ? give_bytes(array, path, pattern->count) : -errno;
    free(path);
    return count;
}

static int64_t find_folder(Array *array) {
    char path[PATH_MAX];
    return getcwd(path, sizeof path) ? give_bytes(array, path, strlen(path)) : -errno;
}

// Julia takes the first of these variables that has a value.
const char *find_temporary_place(int *count) {
    static const char *const NAMES[] = {"TMPDIR", "TMP", "TEMP", "TEMPDIR"};
    const char *path = NULL;
    for (size_t index = 0; index < sizeof NAMES / sizeof *NAMES && !path; index++) path = getenv(NAMES[index]);
    if (!path) path = "/tmp";
    *count = (int)strlen(path);
    if (*count > 1 && path[*count - 1] == '/') --*count;
    return path;
}

// --------------------------------------------------------------------------------------------------------------------------------- the call

int64_t (*call_test_files)(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other);

// The names in the order of `enum SystemCall`, which starts with 1.
static const char *const CALL_NAMES[] = {"open", "close", "pread", "pwrite", "pwrite", "ftruncate", "futimens", "stat", "lstat", "fstat", "scandir", "readlink", "realpath",
                                         "getcwd", "mkdir", "rmdir", "unlink", "rename", "symlink", "chmod", "mkdtemp", "getrandom", "tempdir", "getmode", "getlinkmode",
                                         "getsize", "openread", "poll", "write", "write", "print_error", "getenv", "setenv", "unsetenv", "environ", "getpid", "peekinput", "skipinput", "fflush",
                                         "pipe", "spawn", "waitid", "kill", "lseek"};

const char *get_call_name(int64_t call) { return CALL_NAMES[call - 1]; }

int64_t find_call(const char *name, size_t size) {
    for (size_t index = 0; index < sizeof CALL_NAMES / sizeof *CALL_NAMES; index++)
        if (strlen(CALL_NAMES[index]) == size && memcmp(CALL_NAMES[index], name, size) == 0) return (int64_t)index + 1;
    return 0;
}

bool is_question_call(int64_t call) {
    switch (call) {
        case CALL_OPENREAD: case CALL_STAT: case CALL_LSTAT: case CALL_GETMODE: case CALL_GETLINKMODE: case CALL_GETSIZE: case CALL_SCANDIR: case CALL_READLINK:
        case CALL_REALPATH: case CALL_GETCWD: return true;
        default: return false;
    }
}

// Whether a call changes no file and no folder. `READING_CALLS` in `compiler/File.gl` has the same functions.
static bool is_reading_call(int64_t call) {
    switch (call) {
        case CALL_CLOSE: case CALL_PREAD: case CALL_FSTAT: case CALL_GETRANDOM: case CALL_TEMPDIR: case CALL_LSEEK: return true;
        default: return is_question_call(call);
    }
}

int64_t answer_question(int64_t call, const char *path, Array *array) {
    struct stat status;
    switch (call) {
        case CALL_SCANDIR: return list_folder(open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC), array);
        case CALL_READLINK: return find_link_target(path, array);
        case CALL_REALPATH: return find_real_path(path, array);
        case CALL_GETCWD: return find_folder(array);
    }
    bool is_of_link = call == CALL_LSTAT || call == CALL_GETLINKMODE;
    if ((is_of_link ? lstat(path, &status) : stat(path, &status)) < 0) return -errno;
    if (call == CALL_GETSIZE) return status.st_size;
    return call == CALL_GETMODE || call == CALL_GETLINKMODE ? status.st_mode : describe_status(&status, array);
}

static bool is_outside_call(int64_t call) { return call >= CALL_POLL && call != CALL_PRINT_ERROR && call != CALL_FFLUSH && call != CALL_LSEEK; }

static bool has_zero(const char *text) { return memchr(((const Text *)text)->bytes, 0, ((const Text *)text)->count); }

int count_names(int64_t call) {
    switch (call) {
        case CALL_RENAME: case CALL_SYMLINK: case CALL_SETENV: return 2;
        case CALL_CLOSE: case CALL_PREAD: case CALL_PWRITE_TEXT: case CALL_PWRITE_BYTES: case CALL_FTRUNCATE: case CALL_FUTIMENS: case CALL_FSTAT: case CALL_GETCWD:
        case CALL_GETRANDOM: case CALL_TEMPDIR: case CALL_POLL: case CALL_WRITE_TEXT: case CALL_WRITE_BYTES: case CALL_PRINT_ERROR: case CALL_ENVIRON: case CALL_GETPID:
        case CALL_PEEKINPUT: case CALL_SKIPINPUT: case CALL_FFLUSH: case CALL_PIPE: case CALL_SPAWN:
        case CALL_WAITID: case CALL_KILL: case CALL_LSEEK: return 0;
        default: return 1;
    }
}

// Writes what an open file takes now, from a place of the bytes on. A pipe without room gives the error 11, and then a wait for the file helps.
static int64_t write_part(int file, const char *bytes, int64_t count, int64_t place) {
    if (place < 0 || place > count) return -EINVAL;
    return give_result(write(file, bytes + place, count - place));
}

// The text goes to the process, as that of a print.
static int64_t print_error(const Machine *machine, const Text *text) {
    if (machine->take_error_output && text->count > 0) machine->take_error_output(text->bytes, text->count);
    return 0;
}

static int64_t find_variable(const char *name, Array *array) {
    const char *value = getenv(name);
    return value ? give_bytes(array, value, strlen(value)) : -ENOENT;
}

// Each variable has a byte 0 after it.
static int64_t list_variables(Array *array) {
    int64_t size = 0;
    for (char **variable = environ; variable && *variable; variable++) size += strlen(*variable) + 1;
    if (size > array->count) return size;
    char *target = array->elements;
    for (char **variable = environ; variable && *variable; variable++) target = stpcpy(target, *variable) + 1;
    array->count = size;
    return size;
}

// What a read took from the standard input and no program used yet. A process has one standard input, so a program that names it by a constant needs no
// value that holds these bytes.
static struct {
    char *bytes;                        // from the first read on, so a program that reads no input has no memory for them
    int64_t next, count;
} input;
enum { INPUT_PART = 32 << 10 };

// Gives as many of the next bytes as the array takes, 0 at the end of the input, or the error 11 when a read would wait.
static int64_t peek_input(Array *array) {
    if (input.next == input.count) {
        int ready = poll(&(struct pollfd){.fd = STDIN_FILENO, .events = POLLIN}, 1, 0);
        if (ready <= 0) return ready == 0 ? -EAGAIN : -errno;
        if (!input.bytes) input.bytes = reallocate(NULL, INPUT_PART);
        int64_t count = read(STDIN_FILENO, input.bytes, INPUT_PART);
        if (count < 0) return -errno;
        input.next = 0;
        input.count = count;
    }
    int64_t rest = input.count - input.next;
    if (array->count > rest) array->count = rest;
    memcpy(array->elements, input.bytes + input.next, array->count);
    return array->count;
}

static int64_t skip_input(int64_t count) {
    if (count < 0 || count > input.count - input.next) return -EINVAL;
    input.next += count;
    return count;
}

// `first` and `second` are the texts and the arrays of the call in their order, and `number` and `other` are its numbers. A wait gets the numbers of the types
// of the tasks as `first`.
int64_t call_system(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other) {
    const Machine *machine = (const Machine *)table[0];
    // A read is no effect outside of the program, but a use of the run, as a read of the clock. The word of a test is below 0. A test can change files, because the run
    // process holds what it does with them.
    if (is_reading_call(call) || call == CALL_POLL) check_task_use(table, "call_system", true);
    if (is_outside_call(call) || (!is_reading_call(call) && machine->active_declaration > 0)) check_outside_effect(table, "call_system");
    int name_count = count_names(call);
    if ((name_count > 0 && has_zero(first)) || (name_count > 1 && has_zero(second))) return NAME_WITH_ZERO;
    if (call == CALL_PRINT_ERROR) return print_error(machine, (const Text *)first);
    if (call == CALL_FFLUSH) {
        finish_output(false);
        return 0;
    }
    if (machine->tasks->test_time && call_test_files && !is_outside_call(call)) return call_test_files(table, call, first, second, number, other);
    const char *path = name_count > 0 ? ((const Text *)first)->bytes : NULL, *target = name_count > 1 ? ((const Text *)second)->bytes : NULL;
    if (is_question_call(call) && call != CALL_OPENREAD) return answer_question(call, path, (Array *)(path ? second : first));
    struct stat status;
    switch (call) {
        case CALL_OPEN: return give_result(open(path, (int)number | O_CLOEXEC, (mode_t)other));
        case CALL_CLOSE:
            wake_file_tasks(machine->tasks, number, -EBADF);
            return give_result(close((int)number));
        case CALL_PREAD: return read_file((int)number, (Array *)first, other);
        case CALL_PWRITE_TEXT: return write_file((int)number, ((const Text *)first)->bytes, ((const Text *)first)->count, other);
        case CALL_PWRITE_BYTES: return write_file((int)number, ((const Array *)first)->elements, ((const Array *)first)->count, other);
        case CALL_FTRUNCATE: return give_result(ftruncate((int)number, other));
        case CALL_FUTIMENS: return give_result(futimens((int)number, NULL));
        case CALL_FSTAT: return fstat((int)number, &status) < 0 ? -errno : describe_status(&status, (Array *)first);
        case CALL_OPENREAD: return give_result(open(path, O_RDONLY | O_CLOEXEC));
        case CALL_MKDIR: return give_result(mkdir(path, (mode_t)number));
        case CALL_RMDIR: return give_result(rmdir(path));
        case CALL_UNLINK: return give_result(unlink(path));
        case CALL_RENAME: return give_result(rename(path, target));
        case CALL_SYMLINK: return give_result(symlink(path, target));
        case CALL_CHMOD: return give_result(chmod(path, (mode_t)number));
        case CALL_MKDTEMP: return make_temporary_folder((const Text *)first, (Array *)second);
        case CALL_GETRANDOM: return give_result(getrandom(((Array *)first)->elements, ((Array *)first)->count, 0));
        case CALL_TEMPDIR: {
            int count;
            const char *place = find_temporary_place(&count);
            return give_bytes((Array *)first, place, count);
        }
        case CALL_POLL: return wait_for_file(table, number, other, (const int64_t *)first);
        case CALL_WRITE_TEXT: return write_part((int)number, ((const Text *)first)->bytes, ((const Text *)first)->count, other);
        case CALL_WRITE_BYTES: return write_part((int)number, ((const Array *)first)->elements, ((const Array *)first)->count, other);
        case CALL_GETENV: return find_variable(path, (Array *)second);
        case CALL_SETENV: return give_result(setenv(path, target, 1));
        case CALL_UNSETENV: return give_result(unsetenv(path));
        case CALL_ENVIRON: return list_variables((Array *)first);
        case CALL_GETPID: return getpid();
        case CALL_PEEKINPUT: return peek_input((Array *)first);
        case CALL_SKIPINPUT: return skip_input(number);
        case CALL_PIPE: return make_pipe((Array *)first, number);
        case CALL_SPAWN: return start_program(machine, (const Text *)first, (Array *)second);
        case CALL_WAITID: return find_program_end(machine, number);
        case CALL_KILL: return send_program_signal(number, other);
        case CALL_LSEEK: return give_result(lseek((int)number, other < 0 ? 0 : other, other < 0 ? SEEK_CUR : SEEK_SET));
    }
    fail("a call of the system without a number");
}
