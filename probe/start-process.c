// Measures what a new process costs, in time and in memory of its own, for each way to start it: a new
// process, or a copy (`fork`) of a holder, which is a process that prepared something and waits.
// The program has 40,000 functions and 40 MB of machine code in one file, at the same address in each
// process. The memory is what no other process shares, after calls of 200 functions.
// Run: cc -O2 probe/start-process.c -ldl -o /tmp/start-process && /tmp/start-process <path of libLLVM.so>
#define _GNU_SOURCE
#include <dlfcn.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#define SLOTS 40000
#define CODE_SIZE (40l << 20)
#define CODE_AT ((char *)0x200000000000)
#define TABLE_AT ((char **)0x210000000000)
#define TABLE_SIZE ((SLOTS * 8 + 4095) & ~4095l)
extern char **environ;
static char folder[] = "/tmp/start-process-XXXXXX", code_path[60], table_path[60], *llvm; static int answer;
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }
static long own(void) {  // kB that only this process has
    char line[256]; long sum = 0, v; FILE *f = fopen("/proc/self/smaps_rollup", "r");
    while (fgets(line, sizeof line, f)) if (sscanf(line, "Private_Clean: %ld", &v) == 1 || sscanf(line, "Private_Dirty: %ld", &v) == 1) sum += v;
    fclose(f); return sum;
}
static void map_code(void) { int f = open(code_path, O_RDONLY); if (mmap(CODE_AT, CODE_SIZE, PROT_READ | PROT_EXEC, MAP_SHARED | MAP_FIXED, f, 0) != CODE_AT) exit(9); close(f); }
static void fill_table(void) {
    char **t = mmap(TABLE_AT, TABLE_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_FIXED, -1, 0);
    for (long i = 0; i < SLOTS; i++) t[i] = CODE_AT + i * 1024;
}
static void map_table(void) { int f = open(table_path, O_RDONLY); mmap(TABLE_AT, TABLE_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_FIXED, f, 0); close(f); }
static volatile long sink;
static void work(void) { for (long i = 0; i < 200; i++) sink += *TABLE_AT[i * 197 % SLOTS]; }  // 200 functions of the program
static void *need(const char *n) { void *h = dlopen(n, RTLD_NOW | RTLD_GLOBAL); if (!h) { fprintf(stderr, "%s\n", dlerror()); exit(8); } return h; }
static void load_llvm(void) {
    void *h = need(llvm); const char *names[] = {"TargetInfo", "Target", "TargetMC", "AsmPrinter"}; char s[80];
    for (int i = 0; i < 4; i++) { sprintf(s, "LLVMInitializeX86%s", names[i]); ((void (*)(void))dlsym(h, s))(); }
    void *target; char *message; char *triple = ((char *(*)(void))dlsym(h, "LLVMGetDefaultTargetTriple"))();
    ((int (*)(char *, void **, char **))dlsym(h, "LLVMGetTargetFromTriple"))(triple, &target, &message);
    ((void *(*)(void *, char *, char *, char *, int, int, int))dlsym(h, "LLVMCreateTargetMachine"))(target, triple, "x86-64-v3", "", 2, 2, 3);
}
static void measure_text(void) {
    void *p = need("libpango-1.0.so.0"), *c = need("libpangocairo-1.0.so.0"), *map = ((void *(*)(void))dlsym(c, "pango_cairo_font_map_get_default"))();
    void *context = ((void *(*)(void *))dlsym(p, "pango_font_map_create_context"))(map), *layout = ((void *(*)(void *))dlsym(p, "pango_layout_new"))(context);
    ((void (*)(void *, const char *, int))dlsym(p, "pango_layout_set_text"))(layout, "The quick brown fox", -1); int w, h;
    ((void (*)(void *, int *, int *))dlsym(p, "pango_layout_get_pixel_size"))(layout, &w, &h); sink += w;
}
static void report(void) { double r[2] = {now(), own()}; write(answer, r, sizeof r); _exit(0); }
static void body(const char *k) {
    if (!strcmp(k, "fill")) { map_code(); fill_table(); } else if (!strcmp(k, "file")) { map_code(); map_table(); }
    else if (!strcmp(k, "llvm")) { map_code(); map_table(); load_llvm(); } else if (!strcmp(k, "text")) { map_code(); map_table(); need("libSDL2-2.0.so.0"); measure_text(); }
    work();
}
static int up(const void *a, const void *b) { double d = *(double *)a - *(double *)b; return (d > 0) - (d < 0); }
static void run(const char *title, int n, const char *k, int changed, int forked) {
    double t[200], m[200]; int p[2]; char out[16];
    for (int i = 0; i < n; i++) {
        pipe(p); double start = now(), r[2]; pid_t child;
        if (!forked) { sprintf(out, "%d", p[1]); char *a[] = {"/proc/self/exe", (char *)k, out, llvm, folder, 0}; posix_spawn(&child, a[0], 0, 0, a, environ); }
        else if (!(child = fork())) {
            answer = p[1]; if (!strcmp(k, "map")) map_table(); else if (!strcmp(k, "text")) measure_text();
            for (int j = 0; j < changed; j++) TABLE_AT[j * 3989 % SLOTS] = CODE_AT + j;
            work(); report();
        }
        close(p[1]); if (read(p[0], r, sizeof r) != sizeof r) { puts("a child failed"); exit(1); } close(p[0]); waitpid(child, 0, 0); t[i] = r[0] - start; m[i] = r[1];
    }
    qsort(t, n, 8, up); qsort(m, n, 8, up); printf("| %-62s | %8.2f ms | %8.1f MB |\n", title, t[n / 2], m[n / 2] / 1024); fflush(stdout);
}
static void in_holder(const char *k, void (*f)(void)) { if (!fork()) { body(k); printf("  holder `%s` itself: %.1f MB\n", k, own() / 1024.0); fflush(stdout); f(); _exit(0); } wait(0); }
static void holder_version(void) { run("fork of a holder of this version", 100, "", 0, 1); run("fork of a holder of the version, 10 functions differ", 100, "", 10, 1); run("fork of a holder of another version, maps its table from a file", 100, "map", 0, 1); }
static void holder_llvm(void) { run("compile process: fork of a holder with LLVM", 100, "map", 0, 1); }
static void holder_text(void) { run("process that measures text: fork of a holder with the libraries", 100, "text", 0, 1); }
static void name_files(void) { sprintf(code_path, "%s/code", folder); sprintf(table_path, "%s/table", folder); }
int main(int n, char **a) {
    if (n == 5) { answer = atoi(a[2]); llvm = a[3]; strcpy(folder, a[4]); name_files(); body(a[1]); report(); }
    llvm = a[1]; mkdtemp(folder); name_files(); int f = open(code_path, O_RDWR | O_CREAT | O_TRUNC, 0600); char *c = malloc(1 << 20); memset(c, 0xc3, 1 << 20);
    for (int i = 0; i < 40; i++) write(f, c, 1 << 20); close(f);
    map_code(); fill_table(); f = open(table_path, O_RDWR | O_CREAT | O_TRUNC, 0600); write(f, TABLE_AT, TABLE_SIZE); close(f); munmap(TABLE_AT, TABLE_SIZE);
    for (long i = 0; i < CODE_SIZE; i += 4096) sink += CODE_AT[i];  // another process uses the code too, so its pages are not `own` memory
    pid_t user = fork(); if (!user) { map_table(); for (long i = 0; i < SLOTS; i++) sink += (long)TABLE_AT[i]; pause(); }
    run("new process, writes its table", 100, "fill", 0, 0); run("new process, maps its table from a file", 100, "file", 0, 0);
    in_holder("fill", holder_version);
    run("compile process: new process, loads LLVM", 30, "llvm", 0, 0); in_holder("llvm", holder_llvm);
    run("process that measures text: new, loads SDL, Pango and Cairo", 30, "text", 0, 0); in_holder("text", holder_text);
    kill(user, SIGTERM); wait(0); unlink(code_path); unlink(table_path); rmdir(folder);
}
