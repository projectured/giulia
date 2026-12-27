// The files of a test: `call_system` in a run with the clock of a test. The test has a folder of its own, `/tmp/giulia-test`, and what it sees there is the same
// in each run.
//
// The real folder has another name in each run. It is the root of all paths of the test, and `tmp/giulia-test` stands in it. So the kernel finds the path
// `/tmp/giulia-test/jl_1` below this root, with `openat2`, and no path, no `..` and no link leaves it.
//
// `find_place` follows the links of a path and says which place it names. A question about another place than `/tmp/giulia-test` goes to the machine, and it
// is an input of the test (`Input.c`). Each other call there ends the run. For the paths of the test, `open_in_root` is the only place where the kernel
// follows a whole path. A call that needs a name in a folder opens the folder there and gives the kernel the last name alone, and such a call follows no link.
// So a fault in `find_place` can give a wrong reason, but it lets no change out.

#include "File.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <linux/openat2.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/random.h>
#include <sys/syscall.h>
#include <unistd.h>

static const char TEST_PLACE[] = "/tmp/giulia-test";

enum { FIRST_FILE = 3, FILE_LIMIT = 1000 };     // the numbers that a test sees for its open files
enum { FOLDER_SIZE = 4096, BLOCK_SIZE = 4096, SMALL_BLOCK = 512 };
enum { LINK_LIMIT = 40 };                       // the kernel follows no more links in one path
static const int64_t WRITE_LIMIT = 1 << 30;     // `/tmp` can lie in the memory of the machine

struct TestFolder {
    int root;                           // the real folder, or -1 before the first call for a path of the test
    int cleaner;                        // the pipe to the process that deletes it
    int files[FILE_LIMIT];              // the real number of each open file, or -1
    char *inputs[FILE_LIMIT];           // the path of an open file of the machine, or NULL. The test reads a copy of it.
    int64_t input_size;                 // the bytes of all files of the machine that the test opened
    int64_t made_count;                 // of the folders of `mktempdir`
    int64_t written;                    // the bytes that the test wrote
    int64_t change_count, compared_count;       // of the changes, and at the last look that found no difference to another run
    RandomState random;                 // of `:getrandom`
    struct { dev_t device; ino_t number; } *known;      // the files that `stat` described. The place of a file is its number for the test, from 1 on.
    int64_t known_count, known_room;
};

static int64_t give_result(int64_t result) { return result < 0 ? -errno : result; }

// ------------------------------------------------------------------------------------------------------------------------------ the times

// Gives a file the time of the clock of the test. `name` is a name in the open folder `file`, or NULL for the open file itself.
static void set_time(int file, const char *name, struct timespec time) {
    const struct timespec times[2] = {time, time};
    if (name) utimensat(file, name, times, AT_SYMLINK_NOFOLLOW);
    else futimens(file, times);
}

static struct timespec read_test_time(TaskLine *tasks) {
    int64_t time = read_run_clock(tasks);
    return (struct timespec){time / 1000000000, time % 1000000000};
}

// ------------------------------------------------------------------------------------------------------------------------ the real folder

// Takes all names out of a folder in the open folder `root`. A folder in it that is not empty moves into `root`, where it gets a number as its name, and waits
// for its own turn there. The result says whether a name went.
static bool empty_folder(int root, const char *name, int64_t *moved_count) {
    int folder = openat(root, name, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    DIR *list = folder < 0 ? NULL : fdopendir(folder);
    bool is_changed = false;
    if (!list) return false;
    for (struct dirent *entry; (entry = readdir(list));) {
        const char *inner = entry->d_name;
        if (strcmp(inner, ".") == 0 || strcmp(inner, "..") == 0) continue;
        bool is_gone = unlinkat(folder, inner, 0) == 0 || unlinkat(folder, inner, AT_REMOVEDIR) == 0;
        if (!is_gone && errno == ENOTEMPTY) {   // a folder and no link. A test can take its rights, and the move needs them.
            char number[24];
            snprintf(number, sizeof number, "%lld", (long long)++*moved_count);
            is_gone = fchmodat(folder, inner, 0700, 0) == 0 && renameat(folder, inner, root, number) == 0;
        }
        is_changed = is_changed || is_gone;
    }
    closedir(list);
    return is_changed;
}

// Deletes the real folder, which holds only folders. Two folders are open at a time, for any depth, because a process can have few open files. A folder that
// changes while a process reads it can leave out names, so it is read again as long as something goes. This has an end: each thing goes one time, and each
// folder moves at most one time.
static void delete_folder(const char *path) {
    int root = open(path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    DIR *list = root < 0 ? NULL : fdopendir(root);
    if (!list) return;
    int64_t moved_count = 0;
    for (bool is_changed = true; is_changed && rmdir(path) < 0;) {
        is_changed = false;
        rewinddir(list);
        for (struct dirent *entry; (entry = readdir(list));) {
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) continue;
            bool is_emptied = empty_folder(root, entry->d_name, &moved_count), is_gone = unlinkat(root, entry->d_name, AT_REMOVEDIR) == 0;
            is_changed = is_changed || is_emptied || is_gone;
        }
    }
    closedir(list);
}

// Starts a process that deletes the folder when the pipe closes, also when this process ends in any way. The result is the end of the pipe. The other
// process keeps no other file of this one, so nobody waits for it.
static int start_cleaner(const char *path) {
    int ends[2];
    if (pipe2(ends, O_CLOEXEC) < 0) fail("cannot make a pipe");
    pid_t process = fork();
    if (process < 0) fail("cannot make a copy of the process");
    if (process == 0) {
        setsid();
        prctl(PR_SET_NAME, CLEANER_NAME);
        // The stop of a service asks each of its processes to end, and this one ends when the folder is gone.
        signal(SIGTERM, SIG_IGN);
        signal(SIGINT, SIG_IGN);
        signal(SIGHUP, SIG_IGN);
        if (dup2(ends[0], STDIN_FILENO) < 0 || syscall(SYS_close_range, STDIN_FILENO + 1, ~0U, 0) < 0) _exit(1);
        char byte;
        while (read(STDIN_FILENO, &byte, 1) < 0 && errno == EINTR) continue;
        delete_folder(path);
        _exit(0);
    }
    close(ends[0]);
    return ends[1];
}

static struct TestFolder *make_folder(void) {
    struct TestFolder *folder = allocate(1, sizeof *folder);
    folder->root = folder->cleaner = -1;
    memset(folder->files, -1, sizeof folder->files);
    seed_random_state(&folder->random, 1);
    return folder;
}

static void make_root(struct TestFolder *folder, struct timespec time) {
    uint64_t number;
    char path[PATH_MAX];
    int count;
    const char *place = find_temporary_place(&count);
    if (getrandom(&number, sizeof number, 0) != sizeof number) fail("the system gives no random numbers");
    snprintf(path, sizeof path, "%.*s/giulia-%016llx", count, place, (unsigned long long)number);
    umask(022);                         // the rights of a new file do not depend on the agent
    if (mkdir(path, 0700) < 0) fail("cannot make the temporary folder of a test");
    folder->cleaner = start_cleaner(path);
    folder->root = open(path, O_PATH | O_DIRECTORY | O_CLOEXEC);
    if (folder->root < 0 || mkdirat(folder->root, "tmp", 0755) < 0 || mkdirat(folder->root, TEST_PLACE + 1, 0755) < 0)
        fail("cannot make the temporary folder of a test");
    set_time(folder->root, TEST_PLACE + 1, time);
    set_time(folder->root, "tmp", time);
    set_time(folder->root, ".", time);
}

void close_test_folder(TaskLine *tasks) {
    struct TestFolder *folder = tasks->folder;
    if (!folder) return;
    for (int64_t place = 0; place < FILE_LIMIT; place++) {
        if (folder->files[place] >= 0) close(folder->files[place]);
        free(folder->inputs[place]);
    }
    if (folder->root >= 0) close(folder->root);
    if (folder->cleaner >= 0) close(folder->cleaner);
    free(folder->known);
    free(folder);
    tasks->folder = NULL;
}

// ------------------------------------------------------------------------------------------------------------------------------ the paths

static bool is_in_test_place(const char *place) {
    size_t size = strlen(TEST_PLACE);
    return strncmp(place, TEST_PLACE, size) == 0 && (place[size] == '/' || place[size] == 0);
}

// Whether a place is a folder above that of the test.
static bool is_above_test_place(const char *place) { return strcmp(place, "/") == 0 || strcmp(place, "/tmp") == 0; }

// The count of the bytes of a link in the folder of the test, or the number of an error below 0. Before the first call for a path of the test, the folder is empty.
static int64_t read_own_link(const struct TestFolder *folder, const char *place, char target[PATH_MAX]) {
    if (folder->root >= 0) return give_result(readlinkat(folder->root, place + 1, target, PATH_MAX));
    return is_above_test_place(place) || strcmp(place, TEST_PLACE) == 0 ? -EINVAL : -ENOENT;
}

// The place that a path names, without `.`, `..`, a link and a `/` at its end. Behind a name that does not exist, the rest stays as the path has it. A path with
// too many links or too many bytes gives a part of its place, and the kernel then gives the error. The result says whether the path goes through the folder of
// the test, where each link stands.
static bool find_place(const struct TestFolder *folder, const char *path, bool follows_last, char place[PATH_MAX]) {
    char rest[PATH_MAX], target[PATH_MAX];
    int64_t size = 0;                   // of the place until now, which has a `/` before each name
    int link_count = 0;
    bool goes_through_test = false;
    snprintf(rest, sizeof rest, "%s", path);
    for (char *next = rest; *(next += strspn(next, "/"));) {
        char *end = strchrnul(next, '/');
        int64_t count = end - next;
        if (count == 1 && *next == '.') count = 0;
        else if (count == 2 && strncmp(next, "..", 2) == 0) {
            while (size > 0 && place[--size] != '/') continue;
            count = 0;
        }
        if (count == 0) {
            next = end;
            continue;
        }
        if (size + 1 + count >= PATH_MAX) break;
        place[size] = '/';
        memcpy(place + size + 1, next, count);
        place[size + 1 + count] = 0;
        goes_through_test = goes_through_test || is_in_test_place(place);
        int64_t target_count = follows_last || *end ? read_own_link(folder, place, target) : -EINVAL;
        if (target_count == -EINVAL) {  // no link
            size += 1 + count;
            next = end;
        } else if (target_count < 0) {
            snprintf(place + size + 1 + count, PATH_MAX - size - 1 - count, "%s", end);
            return goes_through_test;
        } else {
            size_t rest_size = strlen(end) + 1;
            if (++link_count > LINK_LIMIT || target_count + rest_size > sizeof rest) break;
            memmove(rest + target_count, end, rest_size);
            memcpy(rest, target, target_count);
            next = rest;
            if (*target == '/') size = 0;
        }
    }
    if (size == 0) place[size++] = '/';
    place[size] = 0;
    return goes_through_test;
}

enum { OPEN_TRY_LIMIT = 1000 };

// Opens a path of the test. The result is the number of the open file, or that of the error below 0.
//
// The kernel gives `EAGAIN` for a path with `..` when any process of the machine renames a file at that moment, because it can not prove that the path stays
// below the root. The next try finds the place, so a test does not see the renames of other processes.
static int64_t open_in_root(const struct TestFolder *folder, const char *path, int64_t flags, int64_t mode) {
    bool makes_file = flags & O_CREAT || (flags & O_TMPFILE) == O_TMPFILE;
    struct open_how how = {.flags = (uint64_t)flags | O_CLOEXEC, .mode = makes_file ? (uint64_t)mode & 07777 : 0, .resolve = RESOLVE_IN_ROOT};
    int64_t result = -EAGAIN;
    for (int try_count = 0; result == -EAGAIN && try_count < OPEN_TRY_LIMIT; try_count++)
        result = give_result(syscall(SYS_openat2, folder->root, path, &how, sizeof how));
    return result;
}

// The folder of a path, open, and the last name of the path in it. The name keeps a `/` at its end.
typedef struct {
    int64_t folder;                     // or the number of the error below 0
    const char *name;
} Place;

static Place open_place(const struct TestFolder *folder, const char *path) {
    size_t size = strlen(path), end = size;
    while (end > 0 && path[end - 1] == '/') end--;
    while (end > 0 && path[end - 1] != '/') end--;
    char parent[PATH_MAX];
    if (end >= sizeof parent) return (Place){-ENAMETOOLONG, path};
    memcpy(parent, path, end);
    parent[end] = 0;
    return (Place){open_in_root(folder, parent, O_PATH | O_DIRECTORY, 0), path + end};
}

// Notes that the bytes of an open file changed.
static void note_change(TaskLine *tasks, int file) {
    set_time(file, NULL, read_test_time(tasks));
    tasks->folder->change_count++;
}

// Closes the folder of a place after a change in it, which gives the folder a new time.
static int64_t end_change(TaskLine *tasks, Place place, int64_t result) {
    if (result >= 0) {
        set_time((int)place.folder, ".", read_test_time(tasks));
        tasks->folder->change_count++;
    }
    close((int)place.folder);
    return result;
}

// ------------------------------------------------------------------------------------------------------------------------------ `stat`

static int64_t find_number(struct TestFolder *folder, const struct stat *status) {
    for (int64_t index = 0; index < folder->known_count; index++)
        if (folder->known[index].number == status->st_ino && folder->known[index].device == status->st_dev) return index + 1;
    if (folder->known_count == folder->known_room) {
        folder->known_room = 2 * folder->known_room + 16;
        folder->known = reallocate(folder->known, folder->known_room * sizeof *folder->known);
    }
    folder->known[folder->known_count].device = status->st_dev;
    folder->known[folder->known_count].number = status->st_ino;
    return ++folder->known_count;
}

// The number of the system for the file with a name, or 0 when there is none.
static struct stat find_status(Place place) {
    struct stat status;
    return fstatat((int)place.folder, place.name, &status, AT_SYMLINK_NOFOLLOW) < 0 ? (struct stat){0} : status;
}

// The system can give the number of a deleted file to a new one, which has another number for the test. A file that is open keeps its number until the last
// `close` of it.
static void forget_number(struct TestFolder *folder, const struct stat *status) {
    for (int64_t place = 0; place < FILE_LIMIT; place++) {
        struct stat open_status;
        if (folder->files[place] >= 0 && fstat(folder->files[place], &open_status) == 0 && open_status.st_ino == status->st_ino && open_status.st_dev == status->st_dev) return;
    }
    for (int64_t index = 0; status->st_ino && index < folder->known_count; index++)
        if (folder->known[index].number == status->st_ino && folder->known[index].device == status->st_dev) folder->known[index].number = 0;
}

// Only the test decides what it sees: nothing here depends on the disk, on the user or on the clock of the system.
static int64_t describe_open_file(struct TestFolder *folder, int file, Array *numbers) {
    struct stat status;
    if (fstat(file, &status) < 0) return -errno;
    bool is_folder = S_ISDIR(status.st_mode);
    int64_t number = find_number(folder, &status), size = is_folder ? FOLDER_SIZE : status.st_size;
    status = (struct stat){.st_dev = 1, .st_ino = (ino_t)number, .st_mode = status.st_mode, .st_nlink = is_folder ? 1 : status.st_nlink, .st_size = size,
                           .st_blksize = BLOCK_SIZE, .st_blocks = (size + BLOCK_SIZE - 1) / BLOCK_SIZE * (BLOCK_SIZE / SMALL_BLOCK),
                           .st_mtim = status.st_mtim, .st_ctim = status.st_mtim};
    return describe_status(&status, numbers);
}

static int64_t describe_path(struct TestFolder *folder, const char *path, int flags, Array *numbers) {
    int64_t file = open_in_root(folder, path, O_PATH | flags, 0);
    if (file < 0) return file;
    int64_t result = describe_open_file(folder, (int)file, numbers);
    close((int)file);
    return result;
}

// The mode or the size of what a path names.
static int64_t find_part(struct TestFolder *folder, const char *path, int flags, bool is_size) {
    int64_t numbers[STAT_COUNT];
    Array array = {.elements = (char *)numbers, .count = STAT_COUNT};
    int64_t result = describe_path(folder, path, flags, &array);
    return result < 0 ? result : numbers[is_size ? 7 : 2];
}

// ------------------------------------------------------------------------------------------------------------------------------ open files

// The name of an open file in `/proc`. A link there leads to the file itself, also when the file is open only as a place.
static void name_open_file(char name[40], int64_t file) { snprintf(name, 40, "/proc/self/fd/%lld", (long long)file); }

// The real number of an open file of the test, or -1.
static int find_file(const struct TestFolder *folder, int64_t number) {
    return number >= FIRST_FILE && number < FIRST_FILE + FILE_LIMIT ? folder->files[number - FIRST_FILE] : -1;
}

static int64_t find_free_file(const struct TestFolder *folder) {
    int64_t index = 0;
    while (index < FILE_LIMIT && folder->files[index] >= 0) index++;
    return index;
}

// `place` is that of the path. The path can be a link to a new file in another folder.
static int64_t open_file(TaskLine *tasks, struct TestFolder *folder, const char *path, const char *place, int64_t flags, int64_t mode) {
    int64_t index = find_free_file(folder);
    if (index == FILE_LIMIT) return -EMFILE;
    int64_t old_file = flags & O_CREAT ? open_in_root(folder, path, O_PATH, 0) : -EEXIST;
    if (old_file >= 0) close((int)old_file);
    bool is_new = old_file == -ENOENT;
    int64_t file = open_in_root(folder, path, flags, mode);
    if (file < 0) return file;
    if (is_new || flags & O_TRUNC) note_change(tasks, (int)file);
    Place parent = is_new ? open_place(folder, place) : (Place){-EEXIST, place};
    if (parent.folder >= 0) end_change(tasks, parent, 0);
    folder->files[index] = (int)file;
    return FIRST_FILE + index;
}

static int64_t close_file(struct TestFolder *folder, int64_t number) {
    int *file = &folder->files[number - FIRST_FILE], old_file = *file;
    struct stat status;
    bool is_deleted = fstat(old_file, &status) == 0 && status.st_nlink == 0;
    *file = -1;
    free(folder->inputs[number - FIRST_FILE]);
    folder->inputs[number - FIRST_FILE] = NULL;
    if (is_deleted) forget_number(folder, &status);
    return give_result(close(old_file));
}

static int64_t write_open_file(char **table, struct TestFolder *folder, int file, const char *bytes, int64_t count, int64_t place) {
    TaskLine *tasks = ((Machine *)table[0])->tasks;
    folder->written += count;
    if (folder->written > WRITE_LIMIT) stop_at_file(table, "a test can write 1 GB into its files, and this run wrote more");
    int64_t written = write_file(file, bytes, count, place);
    if (written > 0) note_change(tasks, file);
    return written;
}

// ------------------------------------------------------------------------------------------------------------------------------ the changes

static int64_t make_named_folder(TaskLine *tasks, const struct TestFolder *folder, const char *path, int64_t mode) {
    Place place = open_place(folder, path);
    if (place.folder < 0) return place.folder;
    int64_t result = give_result(mkdirat((int)place.folder, place.name, (mode_t)mode));
    if (result >= 0) set_time((int)place.folder, place.name, read_test_time(tasks));
    return end_change(tasks, place, result);
}

static int64_t delete_name(TaskLine *tasks, struct TestFolder *folder, const char *path, int flags) {
    Place place = open_place(folder, path);
    if (place.folder < 0) return place.folder;
    struct stat status = find_status(place);
    int64_t result = give_result(unlinkat((int)place.folder, place.name, flags));
    if (result >= 0) forget_number(folder, &status);
    return end_change(tasks, place, result);
}

static int64_t move_name(TaskLine *tasks, struct TestFolder *folder, const char *path, const char *target) {
    Place from = open_place(folder, path);
    if (from.folder < 0) return from.folder;
    Place to = open_place(folder, target);
    if (to.folder < 0) {
        close((int)from.folder);
        return to.folder;
    }
    struct stat status = find_status(from), old_status = find_status(to);
    int64_t result = give_result(renameat((int)from.folder, from.name, (int)to.folder, to.name));
    if (result >= 0 && status.st_ino != old_status.st_ino) forget_number(folder, &old_status);
    end_change(tasks, from, result);
    return end_change(tasks, to, result);
}

static int64_t make_link(TaskLine *tasks, const struct TestFolder *folder, const char *target, const char *path) {
    Place place = open_place(folder, path);
    if (place.folder < 0) return place.folder;
    int64_t result = give_result(symlinkat(target, (int)place.folder, place.name));
    if (result >= 0) set_time((int)place.folder, place.name, read_test_time(tasks));
    return end_change(tasks, place, result);
}

static int64_t change_mode(struct TestFolder *folder, const char *path, int64_t mode) {
    int64_t file = open_in_root(folder, path, O_PATH, 0);
    if (file < 0) return file;
    char name[40];
    name_open_file(name, file);
    int64_t result = give_result(chmod(name, (mode_t)mode));
    folder->change_count++;
    close((int)file);
    return result;
}

// `jl_XXXXXX` becomes `jl_1`, then `jl_2`. The number has at most as many digits as the pattern has letters `X`.
static int64_t make_counted_folder(TaskLine *tasks, struct TestFolder *folder, const Text *pattern, Array *array) {
    int64_t result, size = pattern->count - 6;      // without the `XXXXXX`
    if (size < 0) return -EINVAL;
    if (array->count < pattern->count) return pattern->count;
    char *path = allocate(size + 32, 1);
    memcpy(path, pattern->bytes, size);
    do {
        sprintf(path + size, "%lld", (long long)++folder->made_count);
        result = make_named_folder(tasks, folder, path, 0700);
    } while (result == -EEXIST && folder->made_count < 999999);
    if (result >= 0) result = give_bytes(array, path, strlen(path));
    free(path);
    return result;
}

// ------------------------------------------------------------------------------------------------------------------------------ the questions

static int64_t list_names(const struct TestFolder *folder, const char *path, Array *array) {
    int64_t file = open_in_root(folder, path, O_RDONLY | O_DIRECTORY, 0);
    return file < 0 ? file : list_folder((int)file, array);
}

static int64_t read_link(const struct TestFolder *folder, const char *path, Array *array) {
    Place place = open_place(folder, path);
    if (place.folder < 0) return place.folder;
    char target[PATH_MAX];
    int64_t count = give_result(readlinkat((int)place.folder, place.name, target, sizeof target));
    close((int)place.folder);
    return count < 0 ? count : give_bytes(array, target, count);
}

static int64_t find_whole_path(const struct TestFolder *folder, const char *path, const char *place, Array *array) {
    int64_t file = open_in_root(folder, path, O_PATH, 0);
    if (file < 0) return file;
    close((int)file);
    return give_bytes(array, place, strlen(place));
}

static int64_t draw_bytes(struct TestFolder *folder, Array *array) {
    for (int64_t index = 0; index < array->count; index++) ((unsigned char *)array->elements)[index] = (unsigned char)draw_below(&folder->random, 256);
    return array->count;
}

// -------------------------------------------------------------------------------------------------------------------------- the comparison
//
// The files are a part of what a call did, so a report compares those of its two runs. Two files are equal when they have the same kind, rights and bytes. The times
// depend on how often the run read its clock, which no report compares either.

static char compared_path[PATH_MAX];    // of the place that the comparison looks at, or that differs

// Opens the place in the files of one run, and follows no link there. The result is -1 when the run has nothing there, or when nobody can open it.
static int open_compared(const struct TestFolder *folder, int flags) {
    int64_t file = folder && folder->root >= 0 ? open_in_root(folder, compared_path, flags | O_NOFOLLOW, 0) : -ENOENT;
    if (file < 0 && file != -ENOENT && file != -EACCES) fail("cannot read a file of a test");
    return file < 0 ? -1 : (int)file;
}

static const char *find_kind(const struct TestFolder *folder, struct stat *status) {
    int file = open_compared(folder, O_PATH);
    if (file < 0) return "nothing";
    if (fstat(file, status) < 0) fail("cannot read a file of a test");
    close(file);
    return S_ISDIR(status->st_mode) ? "a folder" : S_ISLNK(status->st_mode) ? "a link" : "a file";
}

static bool set_states(FileDifference *difference, const char *state, const char *other_state) {
    *difference = (FileDifference){.path = compared_path, .state = state, .other_state = other_state};
    return true;
}

// The bytes of a file or of a link. They stay until the process ends, and a file that nobody can read has none.
static const char *map_content(const struct TestFolder *folder, const struct stat *status, int64_t *count) {
    bool is_link = S_ISLNK(status->st_mode);
    int file = open_compared(folder, is_link ? O_PATH : O_RDONLY);
    *count = 0;
    if (file < 0) return "";
    char *bytes;
    if (is_link) {
        bytes = allocate(PATH_MAX, 1);
        *count = readlinkat(file, "", bytes, PATH_MAX);
    } else {
        bytes = status->st_size > 0 ? mmap(NULL, status->st_size, PROT_READ, MAP_PRIVATE, file, 0) : MAP_FAILED;
        if (bytes != MAP_FAILED) *count = status->st_size;
    }
    close(file);
    return bytes == MAP_FAILED ? "" : bytes;
}

static void free_content(const char *bytes, const struct stat *status, int64_t count) {
    if (S_ISLNK(status->st_mode)) free((char *)bytes);
    else if (count > 0) munmap((char *)bytes, count);
}

// Compares what two runs have at the place. `is_folder` says whether both have a folder there, whose names are not compared yet.
static bool compare_place(const struct TestFolder *const folders[2], bool *is_folder, FileDifference *difference) {
    static char rights[16], other_rights[16];
    struct stat status = {0}, other_status = {0};
    const char *kind = find_kind(folders[0], &status), *other_kind = find_kind(folders[1], &other_status);
    *is_folder = S_ISDIR(status.st_mode);
    if (strcmp(kind, other_kind) != 0) return set_states(difference, kind, other_kind);
    if (status.st_mode != other_status.st_mode) {
        snprintf(rights, sizeof rights, "mode 0o%o", status.st_mode & 07777);
        snprintf(other_rights, sizeof other_rights, "mode 0o%o", other_status.st_mode & 07777);
        return set_states(difference, rights, other_rights);
    }
    if (*is_folder || status.st_mode == 0) return false;        // the kind of a place that nobody can open has no mode
    int64_t count, other_count;
    const char *bytes = map_content(folders[0], &status, &count), *other_bytes = map_content(folders[1], &other_status, &other_count);
    if (count != other_count || memcmp(bytes, other_bytes, count) != 0) {
        *difference = (FileDifference){.path = compared_path, .bytes = bytes, .other_bytes = other_bytes, .count = count, .other_count = other_count};
        return true;
    }
    free_content(bytes, &status, count);
    free_content(other_bytes, &other_status, other_count);
    return false;
}

// Whether the folders of two runs at the place differ. A folder that nobody can read has no names. No file stays open for the look into a folder, because
// a process can have few of them. A path that is too long for a call of the test is no place.
static bool compare_folders(const struct TestFolder *const folders[2], FileDifference *difference) {
    size_t size = strlen(compared_path);
    FileNames names = read_file_names(open_compared(folders[0], O_RDONLY | O_DIRECTORY)), other_names = read_file_names(open_compared(folders[1], O_RDONLY | O_DIRECTORY));
    int64_t index = 0, other_index = 0;
    bool is_different = false;
    while (!is_different && (index < names.count || other_index < other_names.count)) {
        int order = index == names.count ? 1 : other_index == other_names.count ? -1 : strcmp(names.texts[index], other_names.texts[other_index]);
        const char *name = order <= 0 ? names.texts[index] : other_names.texts[other_index];
        if (order <= 0) index++;
        if (order >= 0) other_index++;
        if (size + 1 + strlen(name) >= sizeof compared_path) continue;
        sprintf(compared_path + size, "/%s", name);
        bool is_folder;
        is_different = compare_place(folders, &is_folder, difference) || (is_folder && compare_folders(folders, difference));
    }
    if (!is_different) compared_path[size] = 0;
    free_file_names(&names);
    free_file_names(&other_names);
    return is_different;
}

// Two runs that changed no file since the last look have no difference. A run without a folder has an empty one.
bool find_file_difference(const TaskLine *tasks, const TaskLine *other, FileDifference *difference) {
    struct TestFolder *folders[2] = {tasks->folder, other->folder};
    bool is_changed = false;
    for (int index = 0; index < 2; index++) is_changed = is_changed || (folders[index] && folders[index]->change_count != folders[index]->compared_count);
    if (!is_changed) return false;
    strcpy(compared_path, TEST_PLACE);
    if (compare_folders((const struct TestFolder *const *)folders, difference)) return true;
    for (int index = 0; index < 2; index++)
        if (folders[index]) folders[index]->compared_count = folders[index]->change_count;
    return false;
}

// --------------------------------------------------------------------------------------------------------------------------------- the call

// Ends the run at a call that a test without the effect can not do.
_Noreturn static void stop_at_call(char **table, int64_t call, const char *path, const char *reason) {
    char text[400];
    snprintf(text, sizeof text, "a test has no effect outside of the program unless it declares `outside_effect`, and its run called `%s` with the path %s%s",
             get_call_name(call), path, reason);
    stop_at_file(table, text);
}

// Gives a test an open copy of a file of the machine, so what it reads is what its record has. A folder has no bytes, and the test gets the folder itself.
static int64_t open_input(struct TestFolder *folder, const char *path, const Reply *reply) {
    int64_t index = find_free_file(folder);
    if (reply->result < 0) return reply->result;
    if (index == FILE_LIMIT) return -EMFILE;
    int file = reply->result == REPLY_FOLDER ? open(path, O_RDONLY | O_CLOEXEC) : memfd_create("input", MFD_CLOEXEC);
    if (file < 0) return -errno;
    if (reply->bytes && write_file(file, reply->bytes, reply->count, 0) < 0) fail("cannot make a copy of a file for a test");
    folder->files[index] = file;
    folder->inputs[index] = strcpy(reallocate(NULL, strlen(path) + 1), path);
    return FIRST_FILE + index;
}

// Asks the machine, writes the question and its answer down as an input of the test, and gives the answer to the test.
static int64_t ask_outside(char **table, struct TestFolder *folder, int64_t call, const char *path, Array *array) {
    Reply reply = ask_system(call, path);
    if (reply.fault) stop_at_call(table, call, path, reply.fault);
    if (!record_input(call, path, &reply)) stop_at_file(table, "a test can ask for 16 MB of names of files, and this run asked for more");
    int64_t result = reply.result;
    if (call == CALL_OPENREAD) {
        folder->input_size += reply.count;
        if (folder->input_size > INPUT_LIMIT) stop_at_file(table, "a test can read 1 GB from files of the machine, and this run read more");
        result = open_input(folder, path, &reply);
    } else if (reply.result >= 0 && (call == CALL_STAT || call == CALL_LSTAT)) {
        if (array->count < STAT_COUNT) result = STAT_COUNT;
        else memcpy(array->elements, reply.bytes, reply.count);
    } else if (reply.result >= 0 && reply.bytes) {
        result = give_bytes(array, reply.bytes, reply.count);
    }
    free(reply.bytes);
    return result;
}

// A path from the folder of the agent on. The path itself, when it is whole already.
static const char *make_whole_path(const char *path, char whole[PATH_MAX]) {
    if (*path == '/') return path;
    if (!getcwd(whole, PATH_MAX)) fail("cannot find the folder of the agent");
    size_t size = strlen(whole);
    snprintf(whole + size, PATH_MAX - size, "/%s", path);
    return whole;
}

// Finds the place of a whole path, and says whether it is one of the test. The folders above are always the same, so a question about one of them alone is no input.
static bool find_own_place(const struct TestFolder *folder, int64_t call, const char *path, char place[PATH_MAX], bool *goes_through_test) {
    bool is_about_name = call == CALL_LSTAT || call == CALL_GETLINKMODE || call == CALL_REALPATH || call == CALL_STAT || call == CALL_GETMODE || call == CALL_GETSIZE;
    bool follows_last = is_about_name ? call != CALL_LSTAT && call != CALL_GETLINKMODE
                                      : call == CALL_OPEN || call == CALL_OPENREAD || call == CALL_SCANDIR || call == CALL_CHMOD;
    *goes_through_test = find_place(folder, path, follows_last, place);
    return is_in_test_place(place) || (is_about_name && is_above_test_place(place));
}

int64_t call_system_in_test(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other) {
    TaskLine *tasks = ((Machine *)table[0])->tasks;
    int name_count = count_names(call);
    const char *path = name_count > 0 ? ((const Text *)first)->bytes : NULL, *target = name_count > 1 ? ((const Text *)second)->bytes : NULL;
    if (call == CALL_TEMPDIR) return give_bytes((Array *)first, TEST_PLACE, strlen(TEST_PLACE));
    if (!tasks->folder) tasks->folder = make_folder();
    struct TestFolder *folder = tasks->folder;
    if (call == CALL_GETCWD) return ask_outside(table, folder, call, "", (Array *)first);
    if (call == CALL_OPEN && (number & ~O_CLOEXEC) == O_RDONLY) call = CALL_OPENREAD;
    if ((path && !*path) || (target && !*target)) return -ENOENT;
    if ((path && strlen(path) >= PATH_MAX) || (target && strlen(target) >= PATH_MAX)) return -ENAMETOOLONG;
    char whole[PATH_MAX], place[PATH_MAX], target_whole[PATH_MAX], target_place[PATH_MAX];
    bool goes_through_test;
    if (path && call != CALL_SYMLINK) {                                                 // the first value of `symlink` is the text of the link
        const char *whole_path = make_whole_path(path, whole);
        bool is_own = find_own_place(folder, call, whole_path, place, &goes_through_test);
        // The record has the path of the program, so that two agents with equal files share a result. The machine has no folder
        // of this test, so a path through it gives its place.
        if (!is_own && is_question_call(call)) return ask_outside(table, folder, call, goes_through_test ? place : path, (Array *)second);
        if (!is_own) stop_at_call(table, call, place, "");
        path = whole_path;
    }
    if (target) {
        target = make_whole_path(target, target_whole);
        if (!find_own_place(folder, call, target, target_place, &goes_through_test)) stop_at_call(table, call, target_place, "");
    }
    if (folder->root < 0 && name_count > 0) make_root(folder, read_test_time(tasks));
    int file = -1;
    switch (call) {
        case CALL_CLOSE: case CALL_PREAD: case CALL_PWRITE_TEXT: case CALL_PWRITE_BYTES: case CALL_FTRUNCATE: case CALL_FUTIMENS: case CALL_FSTAT:
        case CALL_LSEEK:
            file = find_file(folder, number);
            if (file < 0) return -EBADF;
    }
    const char *input = file < 0 ? NULL : folder->inputs[number - FIRST_FILE];
    if (input && call == CALL_FSTAT) return ask_outside(table, folder, CALL_STAT, input, (Array *)first);
    if (input && call != CALL_CLOSE && call != CALL_PREAD && call != CALL_LSEEK) return call == CALL_FUTIMENS ? -EPERM : call == CALL_FTRUNCATE ? -EINVAL : -EBADF;      // it is open for reads
    switch (call) {
        case CALL_OPEN: return open_file(tasks, folder, path, place, number, other);
        case CALL_OPENREAD: return open_file(tasks, folder, path, place, O_RDONLY, 0);
        case CALL_GETMODE: return find_part(folder, path, 0, false);
        case CALL_GETLINKMODE: return find_part(folder, path, O_NOFOLLOW, false);
        case CALL_GETSIZE: return find_part(folder, path, 0, true);
        case CALL_CLOSE: return close_file(folder, number);
        case CALL_PREAD: return read_file(file, (Array *)first, other);
        case CALL_PWRITE_TEXT: return write_open_file(table, folder, file, ((const Text *)first)->bytes, ((const Text *)first)->count, other);
        case CALL_PWRITE_BYTES: return write_open_file(table, folder, file, ((const Array *)first)->elements, ((const Array *)first)->count, other);
        case CALL_FTRUNCATE: {
            int64_t result = give_result(ftruncate(file, other));
            if (result >= 0) note_change(tasks, file);
            return result;
        }
        case CALL_FUTIMENS: set_time(file, NULL, read_test_time(tasks)); return 0;
        case CALL_LSEEK: return move_file_place(file, other);
        case CALL_STAT: return describe_path(folder, path, 0, (Array *)second);
        case CALL_LSTAT: return describe_path(folder, path, O_NOFOLLOW, (Array *)second);
        case CALL_FSTAT: return describe_open_file(folder, file, (Array *)first);
        case CALL_SCANDIR: return list_names(folder, path, (Array *)second);
        case CALL_READLINK: return read_link(folder, path, (Array *)second);
        case CALL_REALPATH: return find_whole_path(folder, path, place, (Array *)second);
        case CALL_MKDIR: return make_named_folder(tasks, folder, path, number);
        case CALL_RMDIR: return delete_name(tasks, folder, path, AT_REMOVEDIR);
        case CALL_UNLINK: return delete_name(tasks, folder, path, 0);
        case CALL_RENAME: return move_name(tasks, folder, path, target);
        case CALL_SYMLINK: return make_link(tasks, folder, path, target);
        case CALL_CHMOD: return change_mode(folder, path, number);
        case CALL_MKDTEMP: return make_counted_folder(tasks, folder, (const Text *)first, (Array *)second);
        case CALL_GETRANDOM: return draw_bytes(folder, (Array *)first);
    }
    fail("a call of the system without a number");
}
