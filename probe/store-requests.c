// Measures what a request costs when it has a process of its own and reads from the store only what it needs. The server of this probe has
// no program in its memory. For each request it makes a copy of itself. The copy opens the store, reads some questions with their records
// and their readers, writes an edit, and ends.
//
// The store has the size of a program with 10,000 functions, as `count-answers.jl` counted it: 120,000 questions, 60,000 records, 200,000
// readers and 100,000 texts. 1,000 edits came after the first one. The probe measures two ways:
//   with a keeper      another process holds the store open all the time
//   without a keeper   each request is the only process that has the store open
//
// Run: cc -O2 probe/store-requests.c -o /tmp/store-requests -l:libsqlite3.so.0 && /tmp/store-requests <empty folder>
#define _GNU_SOURCE
#include <fcntl.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

typedef struct sqlite3 sqlite3;
typedef struct sqlite3_stmt sqlite3_stmt;
int sqlite3_open(const char *, sqlite3 **);
int sqlite3_exec(sqlite3 *, const char *, void *, void *, char **);
int sqlite3_prepare_v2(sqlite3 *, const char *, int, sqlite3_stmt **, const char **);
int sqlite3_step(sqlite3_stmt *);
int sqlite3_reset(sqlite3_stmt *);
int sqlite3_bind_int64(sqlite3_stmt *, int, int64_t);
int sqlite3_bind_text(sqlite3_stmt *, int, const char *, int, void *);
int sqlite3_bind_blob(sqlite3_stmt *, int, const void *, int, void *);
int64_t sqlite3_column_int64(sqlite3_stmt *, int);
const void *sqlite3_column_blob(sqlite3_stmt *, int);
int sqlite3_column_bytes(sqlite3_stmt *, int);
const char *sqlite3_errmsg(sqlite3 *);
int sqlite3_initialize(void);

enum { QUESTIONS = 120000, TEXTS = 100000, EDITS = 1000, REQUESTS = 300, ROW = 100, DONE = 101, TIMES = 6 };
static const char *path;
static double *times;                    // shared with the copies

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1e3 + t.tv_nsec / 1e6; }
static void check(sqlite3 *database, int good) { if (!good) { fprintf(stderr, "%s\n", sqlite3_errmsg(database)); _exit(1); } }
static void run(sqlite3 *database, const char *text) { check(database, sqlite3_exec(database, text, NULL, NULL, NULL) == 0); }
static sqlite3_stmt *prepare(sqlite3 *database, const char *text) {
    sqlite3_stmt *statement;
    check(database, sqlite3_prepare_v2(database, text, -1, &statement, NULL) == 0);
    return statement;
}
static sqlite3 *open_store(void) {
    sqlite3 *database;
    if (sqlite3_open(path, &database) != 0) exit(1);
    run(database, "PRAGMA journal_mode = WAL; PRAGMA synchronous = NORMAL; PRAGMA mmap_size = 1073741824; PRAGMA busy_timeout = 5000;");
    return database;
}
static void write_row(sqlite3 *database, sqlite3_stmt *statement, int count, int64_t a, int64_t b, int64_t c, const void *bytes, int size) {
    sqlite3_bind_int64(statement, 1, a);
    if (count > 1) sqlite3_bind_int64(statement, 2, b);
    if (count > 2) sqlite3_bind_int64(statement, 3, c);
    if (size) sqlite3_bind_blob(statement, count + 1, bytes, size, NULL);
    check(database, sqlite3_step(statement) == DONE);
    sqlite3_reset(statement);
}

static void make_store(void) {
    sqlite3 *database = open_store();
    run(database,
        "CREATE TABLE texts (number INTEGER PRIMARY KEY, hash INTEGER NOT NULL, text BLOB NOT NULL);"
        "CREATE INDEX texts_of_hashes ON texts (hash);"
        "CREATE TABLE programs (number INTEGER PRIMARY KEY, parent INTEGER, line INTEGER);"
        "CREATE TABLE branches (name TEXT PRIMARY KEY, program INTEGER) WITHOUT ROWID;"
        "CREATE TABLE states (question INTEGER, program INTEGER, record INTEGER, PRIMARY KEY (question, program)) WITHOUT ROWID;"
        "CREATE INDEX states_of_programs ON states (program);"
        "CREATE TABLE records (number INTEGER PRIMARY KEY, question INTEGER, answer INTEGER, reads BLOB);"
        "CREATE INDEX records_of_questions ON records (question);"
        "CREATE TABLE readers (question INTEGER, reader INTEGER, PRIMARY KEY (question, reader)) WITHOUT ROWID;"
        "CREATE TABLE code (key INTEGER PRIMARY KEY, offset INTEGER, size INTEGER);");
    run(database, "BEGIN");
    sqlite3_stmt *text = prepare(database, "INSERT INTO texts VALUES (?, ?, ?)"), *state = prepare(database, "INSERT INTO states VALUES (?, ?, ?)"),
                 *record = prepare(database, "INSERT INTO records VALUES (?, ?, ?, ?)"), *reader = prepare(database, "INSERT OR IGNORE INTO readers VALUES (?, ?)");
    char bytes[1000];
    for (int index = 0; index < 1000; index++) bytes[index] = 'a' + index % 26;
    double start = now();
    for (int64_t number = 1; number <= TEXTS; number++) write_row(database, text, 2, number, number * 0x9E3779B97F4A7C15, 0, bytes, number % 2 ? 20 : 340);
    for (int64_t question = 1; question <= QUESTIONS; question++) {
        write_row(database, state, 3, question, 1, question, NULL, 0);
        if (question % 2) continue;
        write_row(database, record, 3, question, question, question % TEXTS + 1, bytes, 24);
        for (int64_t read = 1; read <= 3; read++) write_row(database, reader, 2, question / (read + 1) + 1, question, 0, NULL, 0);
    }
    run(database, "COMMIT");
    printf("the first edit writes %.0f ms\n", now() - start);
    for (int64_t edit = 1; edit <= EDITS; edit++) {
        run(database, "BEGIN IMMEDIATE");
        for (int64_t index = 0; index < 20; index++) write_row(database, state, 3, (edit * 7919 + index * 104729) % QUESTIONS + 1, edit + 1, index + 1, NULL, 0);
        run(database, "COMMIT");
    }
    run(database, "INSERT INTO branches VALUES ('main', 1001); PRAGMA wal_checkpoint(TRUNCATE);");
}

static void answer_request(int request, int loads, double start) {
    times[0] = now() - start;
    double last = now();
    sqlite3 *database = open_store();
    sqlite3_stmt *branch = prepare(database, "SELECT program FROM branches WHERE name = 'main'");
    check(database, sqlite3_step(branch) == ROW);
    sqlite3_reset(branch);
    times[1] = now() - last;
    last = now();
    run(database, "BEGIN");
    sqlite3_stmt *state = prepare(database, "SELECT program, record FROM states WHERE question = ? ORDER BY program DESC"),
                 *record = prepare(database, "SELECT answer, reads FROM records WHERE number = ?"), *reader = prepare(database, "SELECT reader FROM readers WHERE question = ?");
    int64_t sum = 0;
    for (int index = 0; index < loads; index++) {
        int64_t question = ((int64_t)request * 15485863 + index * 32452843ll) % QUESTIONS / 2 * 2 + 2;
        sqlite3_bind_int64(state, 1, question);
        check(database, sqlite3_step(state) == ROW);
        int64_t number = sqlite3_column_int64(state, 1);
        sqlite3_reset(state);
        sqlite3_bind_int64(record, 1, number);
        if (sqlite3_step(record) == ROW) sum += sqlite3_column_int64(record, 0) + ((const char *)sqlite3_column_blob(record, 1))[0];
        sqlite3_reset(record);
        sqlite3_bind_int64(reader, 1, question);
        while (sqlite3_step(reader) == ROW) sum += sqlite3_column_int64(reader, 0);
        sqlite3_reset(reader);
    }
    run(database, "COMMIT");
    times[2] = now() - last + (sum == 1);
    last = now();
    run(database, "BEGIN IMMEDIATE");
    sqlite3_stmt *texts = prepare(database, "INSERT INTO texts VALUES (NULL, ?, ?)"), *states = prepare(database, "INSERT OR REPLACE INTO states VALUES (?, ?, ?)"),
                 *records = prepare(database, "INSERT INTO records VALUES (NULL, ?, ?, ?)"), *readers = prepare(database, "INSERT OR IGNORE INTO readers VALUES (?, ?)");
    char bytes[400];
    memset(bytes, request, sizeof bytes);
    for (int64_t index = 0; index < 8; index++) {
        write_row(database, texts, 1, request * 1000003ll + index, 0, 0, bytes, 300);
        write_row(database, states, 3, (request * 7919ll + index * 104729) % QUESTIONS + 1, 2000 + request, index + 1, NULL, 0);
        write_row(database, records, 2, index + 1, index + 1, 0, bytes, 24);
        for (int64_t read = 0; read < 3; read++) write_row(database, readers, 2, index + read * 1000, request, 0, NULL, 0);
    }
    run(database, "COMMIT");
    times[3] = now() - last;
    times[5] = now();
    _exit(0);
}

static int compare(const void *a, const void *b) { double x = *(const double *)a, y = *(const double *)b; return (x > y) - (x < y); }

static void measure(const char *title, int loads) {
    static double all[TIMES][REQUESTS];
    for (int request = 0; request < REQUESTS; request++) {
        double start = now();
        pid_t process = fork();
        if (process == 0) answer_request(request, loads, start);
        int status;
        waitpid(process, &status, 0);
        if (status) { printf("a request failed\n"); exit(1); }
        times[4] = now() - times[5];
        for (int index = 0; index < 5; index++) all[index][request] = times[index];
        all[5][request] = now() - start;
    }
    const char *names[] = {"copy of the server", "open the store", "read", "write", "end", "all"};
    printf("%s, %d questions:", title, loads);
    for (int index = 0; index < TIMES; index++) {
        qsort(all[index], REQUESTS, sizeof(double), compare);
        printf(" %s %.2f (90 %%: %.2f),", names[index], all[index][REQUESTS / 2], all[index][REQUESTS * 9 / 10]);
    }
    printf(" ms\n");
}

int main(int count, char **arguments) {
    if (count != 2 || chdir(arguments[1]) != 0) return 1;
    path = "store.sqlite";
    times = mmap(NULL, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    pid_t maker = fork();                // this process never opens the store itself
    if (maker == 0) { make_store(); fflush(stdout); _exit(0); }
    waitpid(maker, NULL, 0);
    sqlite3_initialize();
    measure("without a keeper", 50);
    pid_t keeper = fork();
    if (keeper == 0) {
        prctl(PR_SET_PDEATHSIG, SIGKILL);
        sqlite3 *database = open_store();
        run(database, "SELECT COUNT(*) FROM branches");
        pause();
    }
    usleep(100000);
    for (int loads = 50; loads <= 5000; loads *= 10) measure("with a keeper", loads);
    kill(keeper, SIGKILL);
}
