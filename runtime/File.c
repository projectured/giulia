// `call_system(:mkdir, path, mode)`: the functions of Linux for files and folders that a program can call. The library makes `open`, `read`, `readdir` and the
// other functions of Julia from them.
//
// Each function gives a number that is not negative, or the number of its error below 0, as the kernel does. A function that gives bytes writes them into an
// array of the program and sets the count of its elements. When the array is too small, it changes nothing and gives the number of bytes that it needs.
// So nothing here takes memory of the program, and no value moves.

#include "Runtime.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

// The numbers of the functions. `compiler/File.gl` has the names in the same order.
enum SystemCall {
    CALL_OPEN = 1,
    CALL_CLOSE,
    CALL_PREAD,
    CALL_PWRITE_TEXT,
    CALL_PWRITE_BYTES,
    CALL_FTRUNCATE,
    CALL_FUTIMENS,
    CALL_STAT,
    CALL_LSTAT,
    CALL_FSTAT,
    CALL_SCANDIR,
    CALL_READLINK,
    CALL_REALPATH,
    CALL_GETCWD,
    CALL_MKDIR,
    CALL_RMDIR,
    CALL_UNLINK,
    CALL_RENAME,
    CALL_SYMLINK,
    CALL_CHMOD,
    CALL_MKDTEMP,
};

// The result for a name with a byte 0, which the kernel can not take. The numbers of the errors of Linux are below 4,096.
enum { NAME_WITH_ZERO = -4096 };

// How many numbers `stat` writes.
enum { STAT_COUNT = 14 };

static int64_t give_result(int64_t result) { return result < 0 ? -errno : result; }

static int64_t give_bytes(Array *array, const char *bytes, int64_t count) {
    if (count <= array->count) {
        memcpy(array->elements, bytes, count);
        array->count = count;
    }
    return count;
}

// ------------------------------------------------------------------------------------------------------------------------------ open files

// The bytes from a place of the file on, or from the place where the file stands when `place` is negative, as for a pipe and a terminal. 0 is the end.
static int64_t read_file(int file, Array *array, int64_t place) {
    int64_t count = place < 0 ? read(file, array->elements, array->count) : pread(file, array->elements, array->count, place);
    if (count < 0) return -errno;
    array->count = count;
    return count;
}

// All bytes, also when the kernel takes them in parts. A signal before the first byte ends the call, so that the program can look for a stop.
static int64_t write_file(int file, const char *bytes, int64_t count, int64_t place) {
    int64_t written = 0;
    while (written < count) {
        int64_t part = place < 0 ? write(file, bytes + written, count - written) : pwrite(file, bytes + written, count - written, place + written);
        if (part < 0 && (errno != EINTR || written == 0)) return -errno;
        if (part > 0) written += part;
    }
    return written;
}

// ------------------------------------------------------------------------------------------------------------------------------- questions

static int64_t describe_file(int result, const struct stat *status, Array *numbers) {
    if (result < 0) return -errno;
    if (numbers->count < STAT_COUNT) return STAT_COUNT;
    const int64_t values[STAT_COUNT] = {status->st_dev, status->st_ino, status->st_mode, status->st_nlink, status->st_uid, status->st_gid, status->st_rdev,
                                        status->st_size, status->st_blksize, status->st_blocks, status->st_mtim.tv_sec, status->st_mtim.tv_nsec,
                                        status->st_ctim.tv_sec, status->st_ctim.tv_nsec};
    memcpy(numbers->elements, values, sizeof values);
    return 0;
}

static int compare_names(const void *name, const void *other) { return strcmp(*(char *const *)name, *(char *const *)other); }

// The names in a folder without `.` and `..`, in the order of their bytes, each one with a byte 0 after it.
static int64_t list_folder(const char *path, Array *array) {
    DIR *folder = opendir(path);
    if (!folder) return -errno;
    char **names = NULL;
    int64_t count = 0, room = 0, size = 0;
    struct dirent *entry;
    while (errno = 0, (entry = readdir(folder))) {
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
        if (count == room) {
            room = 2 * room + 16;
            names = reallocate(names, room * sizeof *names);
        }
        size_t length = strlen(entry->d_name) + 1;
        names[count] = memcpy(reallocate(NULL, length), entry->d_name, length);
        count++;
        size += length;
    }
    int64_t error = errno;
    closedir(folder);
    if (count > 0) qsort(names, count, sizeof *names, compare_names);
    char *target = error == 0 && size <= array->count ? array->elements : NULL;
    if (target) array->count = size;
    for (int64_t index = 0; index < count; index++) {
        if (target) target = stpcpy(target, names[index]) + 1;
        free(names[index]);
    }
    free(names);
    return error ? -error : size;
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

// --------------------------------------------------------------------------------------------------------------------------------- the call

static bool has_zero(const char *text) { return memchr(((const Text *)text)->bytes, 0, ((const Text *)text)->count); }

// How many names the call takes. They are its first values.
static int count_names(int64_t call) {
    switch (call) {
        case CALL_RENAME: case CALL_SYMLINK: return 2;
        case CALL_CLOSE: case CALL_PREAD: case CALL_PWRITE_TEXT: case CALL_PWRITE_BYTES: case CALL_FTRUNCATE: case CALL_FUTIMENS: case CALL_FSTAT: case CALL_GETCWD: return 0;
        default: return 1;
    }
}

// `first` and `second` are the texts and the arrays of the call in their order, and `number` and `other` are its numbers.
int64_t call_system(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other) {
    check_outside_effect(table, "call_system");
    int name_count = count_names(call);
    if ((name_count > 0 && has_zero(first)) || (name_count > 1 && has_zero(second))) return NAME_WITH_ZERO;
    const char *path = name_count > 0 ? ((const Text *)first)->bytes : NULL, *target = name_count > 1 ? ((const Text *)second)->bytes : NULL;
    struct stat status;
    switch (call) {
        case CALL_OPEN: return give_result(open(path, (int)number | O_CLOEXEC, (mode_t)other));
        case CALL_CLOSE: return give_result(close((int)number));
        case CALL_PREAD: return read_file((int)number, (Array *)first, other);
        case CALL_PWRITE_TEXT: return write_file((int)number, ((const Text *)first)->bytes, ((const Text *)first)->count, other);
        case CALL_PWRITE_BYTES: return write_file((int)number, ((const Array *)first)->elements, ((const Array *)first)->count, other);
        case CALL_FTRUNCATE: return give_result(ftruncate((int)number, other));
        case CALL_FUTIMENS: return give_result(futimens((int)number, NULL));
        case CALL_STAT: return describe_file(stat(path, &status), &status, (Array *)second);
        case CALL_LSTAT: return describe_file(lstat(path, &status), &status, (Array *)second);
        case CALL_FSTAT: return describe_file(fstat((int)number, &status), &status, (Array *)first);
        case CALL_SCANDIR: return list_folder(path, (Array *)second);
        case CALL_READLINK: return find_link_target(path, (Array *)second);
        case CALL_REALPATH: return find_real_path(path, (Array *)second);
        case CALL_GETCWD: return find_folder((Array *)first);
        case CALL_MKDIR: return give_result(mkdir(path, (mode_t)number));
        case CALL_RMDIR: return give_result(rmdir(path));
        case CALL_UNLINK: return give_result(unlink(path));
        case CALL_RENAME: return give_result(rename(path, target));
        case CALL_SYMLINK: return give_result(symlink(path, target));
        case CALL_CHMOD: return give_result(chmod(path, (mode_t)number));
        case CALL_MKDTEMP: return make_temporary_folder((const Text *)first, (Array *)second);
    }
    fail("a call of the system without a number");
}
