// What `File.c`, `TestFolder.c` and `Input.c` have in common: the calls of the system for files, and their parts that are equal in a test and in each other run.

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
    CALL_GETMODE,                       // of `stat`, only the mode. The answer of a test then holds when the time of the file changes.
    CALL_GETLINKMODE,
    CALL_GETSIZE,
    CALL_OPENREAD,                      // an open that changes nothing
    // The outside. No test without the effect can call them, but for `print_error` and `fflush`, which are effects as a print.
    CALL_POLL,                          // waits until an open file is ready
    CALL_WRITE_TEXT,                    // what the file takes now, from a place of the text or of the array on
    CALL_WRITE_BYTES,
    CALL_PRINT_ERROR,
    CALL_GETENV,
    CALL_SETENV,
    CALL_UNSETENV,
    CALL_ENVIRON,                       // each variable as `name=value`
    CALL_GETPID,
    CALL_PEEKINPUT,                     // the next bytes of the standard input, which stay the next ones
    CALL_SKIPINPUT,                     // and the count of them that the program used
    CALL_FFLUSH,                        // writes the text of the prints that the process still holds
    CALL_PIPE,                          // the programs of `Command.c`
    CALL_SPAWN,
    CALL_WAITID,
    CALL_KILL,
    CALL_LSEEK,                         // where a file stands that another program uses too, or a move to another place
};
const char *get_call_name(int64_t call);
int64_t find_call(const char *name, size_t size);   // 0 for a name that no function has

// How many names a call takes. They are its first values.
int count_names(int64_t call);

// How many numbers `stat` writes.
enum { STAT_COUNT = 14 };

// Whether a call only asks for something that stands on the disk. `answer_question` makes such a call, but not `openread`. The path of `getcwd` is "".
bool is_question_call(int64_t call);
int64_t answer_question(int64_t call, const char *path, Array *array);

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

// The hash of some bytes, in `Hash.c`.
enum { HASH_DIGITS = 64 };
void write_hash(const char *bytes, int64_t count, char digits[HASH_DIGITS + 1]);

// The answer of a question about a file of the machine, in `Input.c`. `openread` gives the bytes of the file.
typedef struct {
    int64_t result;                     // of the function, or the number of the error below 0
    char *bytes;                        // the bytes or the numbers that the function writes, in memory of `reallocate`, or NULL
    int64_t count;
    const char *fault;                  // why a test can not ask this, as the end of a sentence with the path, or NULL
} Reply;
enum { REPLY_FOLDER = 1 };              // the result of `openread` for a folder
extern const int64_t INPUT_LIMIT;       // the bytes of the files that one test can read
Reply ask_system(int64_t call, const char *path);
bool record_input(int64_t call, const char *path, const Reply *reply);

// The programs that a program starts, in `Command.c`. Each one gives the number of an error below 0.
int64_t make_pipe(Array *numbers, int64_t flags);
int64_t start_program(const Machine *machine, const Text *text, Array *numbers);
int64_t find_program_end(const Machine *machine, int64_t file);
int64_t send_program_signal(int64_t file, int64_t signal);

// The folder for files that nobody needs later, and the count of its bytes without a `/` at its end.
const char *find_temporary_place(int *count);
