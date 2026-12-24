// Is a folder a closed root for `openat2` with RESOLVE_IN_ROOT, also through links and `..`? It needs an empty folder with `tmp/giulia-test` in it, and a
// file outside of it:
//
//   cc -O2 -Wall -o closed-folder probe/closed-folder.c && mkdir -p root/tmp/giulia-test && touch file && ./closed-folder root "$PWD/file"
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <linux/openat2.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>
static int root;
static int open_in(const char *path, int flags, int mode) {
    struct open_how how = {.flags = flags | O_CLOEXEC, .mode = flags & O_CREAT ? mode : 0, .resolve = RESOLVE_IN_ROOT};
    int file = syscall(SYS_openat2, root, path, &how, sizeof how);
    return file < 0 ? -errno : file;
}
static void show(const char *what, int result) { printf("%-46s %d %s\n", what, result, result < 0 ? strerror(-result) : ""); }
static int at(const char *parent) { return open_in(parent, O_PATH | O_DIRECTORY, 0); }
#define TRY(call) ((call) < 0 ? -errno : 0)
int main(int count, char **arguments) {
    root = open(arguments[1], O_PATH | O_DIRECTORY);
    int folder = at("/tmp/giulia-test");
    show("open the folder", folder);
    show("make a file", open_in("/tmp/giulia-test/a", O_WRONLY | O_CREAT, 0644));
    show("a link inside, absolute", TRY(symlinkat("/tmp/giulia-test/a", folder, "in")));
    show("a link outside, absolute", TRY(symlinkat(arguments[2], folder, "out")));
    show("a link outside, with ..", TRY(symlinkat("../../../outside/file", folder, "up")));
    show("read through the link inside", open_in("/tmp/giulia-test/in", O_RDONLY, 0));
    show("read through the absolute link outside", open_in("/tmp/giulia-test/out", O_RDONLY, 0));
    show("read through the link with ..", open_in("/tmp/giulia-test/up", O_RDONLY, 0));
    show("write through the absolute link outside", open_in("/tmp/giulia-test/out", O_WRONLY | O_CREAT, 0644));
    show("read ../../../outside/file", open_in("/tmp/giulia-test/../../../outside/file", O_RDONLY, 0));
    show("mkdirat of a link outside with a slash", TRY(mkdirat(folder, "out/", 0755)));
    char made[4200]; snprintf(made, sizeof made, "%s-made", arguments[2]);
    show("a link to a missing name outside", TRY(symlinkat(made, folder, "missing")));
    show("mkdirat of it", TRY(mkdirat(folder, "missing", 0755)));
    show("mkdirat of it with a slash", TRY(mkdirat(folder, "missing/", 0755)));
    show("does the name outside exist now", TRY(access(made, F_OK)));
    show("unlinkat .. as a folder", TRY(unlinkat(folder, "..", AT_REMOVEDIR)));
    struct timespec start, end; clock_gettime(CLOCK_MONOTONIC, &start);
    for (int index = 0; index < 100000; index++) close(open_in("/tmp/giulia-test/a", O_RDONLY, 0));
    clock_gettime(CLOCK_MONOTONIC, &end);
    printf("open and close: %.0f ns\n", ((end.tv_sec - start.tv_sec) * 1e9 + (end.tv_nsec - start.tv_nsec)) / 1e5);
}
