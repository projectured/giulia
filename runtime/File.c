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
                                         "getsize", "openread"};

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
        case CALL_CLOSE: case CALL_PREAD: case CALL_FSTAT: case CALL_GETRANDOM: case CALL_TEMPDIR: return true;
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

static bool has_zero(const char *text) { return memchr(((const Text *)text)->bytes, 0, ((const Text *)text)->count); }

int count_names(int64_t call) {
    switch (call) {
        case CALL_RENAME: case CALL_SYMLINK: return 2;
        case CALL_CLOSE: case CALL_PREAD: case CALL_PWRITE_TEXT: case CALL_PWRITE_BYTES: case CALL_FTRUNCATE: case CALL_FUTIMENS: case CALL_FSTAT: case CALL_GETCWD:
        case CALL_GETRANDOM: case CALL_TEMPDIR: return 0;
        default: return 1;
    }
}

// `first` and `second` are the texts and the arrays of the call in their order, and `number` and `other` are its numbers.
int64_t call_system(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other) {
    const Machine *machine = (const Machine *)table[0];
    // The word of a test is below 0. A test can use files, because the run process holds what it does with them. A method that declares `no_outside_effect` can read files.
    int64_t declaration = machine->active_declaration;
    if (declaration > 0 && (!is_reading_call(call) || declaration / CONDITION_PLACE_UNIT == FACT_SAME_RESULT)) check_outside_effect(table, "call_system");
    int name_count = count_names(call);
    if ((name_count > 0 && has_zero(first)) || (name_count > 1 && has_zero(second))) return NAME_WITH_ZERO;
    if (machine->tasks->test_time && call_test_files) return call_test_files(table, call, first, second, number, other);
    const char *path = name_count > 0 ? ((const Text *)first)->bytes : NULL, *target = name_count > 1 ? ((const Text *)second)->bytes : NULL;
    if (is_question_call(call) && call != CALL_OPENREAD) return answer_question(call, path, (Array *)(path ? second : first));
    struct stat status;
    switch (call) {
        case CALL_OPEN: return give_result(open(path, (int)number | O_CLOEXEC, (mode_t)other));
        case CALL_CLOSE: return give_result(close((int)number));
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
    }
    fail("a call of the system without a number");
}
