// What `File.c` and `TestFolder.c` have in common: the calls of the system for files, and their parts that are equal in a test and in each other run.

#include "Runtime.h"
#include <sys/stat.h>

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
    CALL_GETRANDOM,
    CALL_TEMPDIR,
};

// How many names a call takes. They are its first values.
int count_names(int64_t call);

// Each one gives the number of an error below 0. A function that gives bytes writes them into the array when they fit, and it gives their count in each case.
int64_t give_bytes(Array *array, const char *bytes, int64_t count);
int64_t read_file(int file, Array *array, int64_t place);
int64_t write_file(int file, const char *bytes, int64_t count, int64_t place);
int64_t describe_status(const struct stat *status, Array *numbers);
int64_t list_folder(int file, Array *array);        // it closes the file

// The names in an open folder without `.` and `..`, in the order of their bytes. It closes the file. `free_file_names` frees them.
typedef struct {
    char **texts;
    int64_t count, room;
    int64_t error;                      // of the system, or 0
} FileNames;
FileNames read_file_names(int file);
void free_file_names(FileNames *names);

// The folder for files that nobody needs later, and the count of its bytes without a `/` at its end.
const char *find_temporary_place(int *count);
