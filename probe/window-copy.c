// Can a copy of a process open a window, when the process had one with SDL2? And what does the library do in the old process when its connection closes?
//
// The process of this probe starts a program, which opens a window. The program and its copies take commands, one after the other, and each command
// has 8 s. A scenario is a list of commands, such as
//   0:first 0:open 0:draw 0:copy=1 1:cut 1:second 1:open 1:draw 0:draw
// where 0 is the program and 1 its copy. The commands:
//   first     load SDL2 with `dlopen`, as the run process of Giulia does
//   second    load SDL2 again with `dlmopen`, so that the library and all that it needs has data of its own. glibc ends the process when a library
//             in such a namespace calls `dlopen` with RTLD_GLOBAL, as SDL2 does for libGL. So each `dlopen` there is one that drops this flag.
//   plain     the same, but the `dlopen` there is that of glibc
//   renew     the same as `second`, but the program still uses the addresses of its old window, as code does that does not know of the change
//   drop      close the library that `second` loaded
//   reload    close the library with `dlclose` until it is gone, and load it again
//   open      start the library, and make a hidden window with a renderer
//   draw      draw 50 frames, read events, and compare each pixel of the last frame
//   poll      read the events
//   quit      end the library; `forget` does not end it, and only drops the window
//   guard     tell Xlib that a lost connection does not end the process
//   copy=<n>  make a copy of the process. The copy is process n.
//   cut       give up what the copy shares with the program, as `give-up-outside.h` says
//   cut-files the same, but shared memory stays
//   shared    list the memory and the files that a copy would share
//   exit      end with `exit`, so that the libraries end too
//   end, kill, crash   end with `_exit`, with SIGKILL or with SIGSEGV, so that no library ends
//
// Run: cc -O2 -Wall probe/window-copy.c -o /tmp/window-copy && /tmp/window-copy <software|opengl> <x11|offscreen|dummy> '<scenario>'
// Do not run it with the graphics card of a desktop that is in use: a process that gives the card a wrong state can end the desktop. This form has
// no card, and Mesa draws with the processor:
//   bwrap --dev-bind / / --tmpfs /dev/dri --proc /proc env -u DISPLAY -u WAYLAND_DISPLAY /tmp/window-copy opengl offscreen '<scenario>'
#define _GNU_SOURCE
#include "give-up-outside.h"
#include <dlfcn.h>
#include <elf.h>
#include <link.h>
#include <poll.h>
#include <signal.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

enum { PROCESSES = 12, WIDTH = 320, HEIGHT = 240, FRAMES = 50, TIME_LIMIT = 8000, HIDDEN = 8, OPENGL_WINDOW = 2 };

static int commands[PROCESSES][2], answers[PROCESSES][2];
static pid_t *process_ids;                              // shared by all processes of the probe
static int me;
static const char *renderer_name;

static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e3 * t.tv_sec + 1e-6 * t.tv_nsec; }

// ── what a process says ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static void answer(const char *format, ...) {
    char text[4000]; va_list list; va_start(list, format); int size = vsnprintf(text, sizeof text - 1, format, list); va_end(list);
    if (size > (int)sizeof text - 2) size = sizeof text - 2;
    text[size++] = 0;
    if (write(answers[me][1], text, size) != size) _exit(9);
}
static void tell_exit(int code, void *data) { (void)data; answer("!the process called exit(%d)", code); }
static void tell_signal(int number) { answer("!the process got the signal %s", sigabbrev_np(number)); _exit(8); }

// ── the library ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static const char SDL[] = "libSDL2-2.0.so.0";
static void *library, *window, *renderer;
static int frame;
#define CALL(type, name, parameters, ...) ((type (*) parameters)find_function(#name))(__VA_ARGS__)
static void *find_function(const char *name) {
    void *function = library ? dlsym(library, name) : 0;
    if (!function) { answer("!no function %s: %s", name, library ? dlerror() : "the library is not loaded"); _exit(7); }
    return function;
}
static const char *get_error(void) { return CALL(const char *, SDL_GetError, (void)); }

// Replaces `dlopen` in each library of a namespace. A library that is loaded later gets the same.
static Lmid_t name_space;
static void *open_in_name_space(const char *name, int mode);
static int replace_dlopen(void *handle) {
    struct link_map *map; int count = 0;
    if (dlinfo(handle, RTLD_DI_LINKMAP, &map)) return -1;
    while (map->l_prev) map = map->l_prev;
    for (; map; map = map->l_next) {
        const ElfW(Rela) *tables[2] = {0}; size_t sizes[2] = {0}; const ElfW(Sym) *symbols = 0; const char *names = 0;
        for (const ElfW(Dyn) *entry = map->l_ld; entry && entry->d_tag != DT_NULL; entry++) {
            if (entry->d_tag == DT_JMPREL) tables[0] = (void *)entry->d_un.d_ptr;
            if (entry->d_tag == DT_PLTRELSZ) sizes[0] = entry->d_un.d_val;
            if (entry->d_tag == DT_RELA) tables[1] = (void *)entry->d_un.d_ptr;
            if (entry->d_tag == DT_RELASZ) sizes[1] = entry->d_un.d_val;
            if (entry->d_tag == DT_SYMTAB) symbols = (void *)entry->d_un.d_ptr;
            if (entry->d_tag == DT_STRTAB) names = (void *)entry->d_un.d_ptr;
        }
        if (!symbols || !names || (uintptr_t)symbols < map->l_addr) continue;
        for (int table = 0; table < 2; table++) for (size_t i = 0; tables[table] && i < sizes[table] / sizeof(ElfW(Rela)); i++) {
            const ElfW(Rela) *place = &tables[table][i]; int kind = ELF64_R_TYPE(place->r_info);
            if ((kind != R_X86_64_JUMP_SLOT && kind != R_X86_64_GLOB_DAT) || strcmp(names + symbols[ELF64_R_SYM(place->r_info)].st_name, "dlopen")) continue;
            void **address = (void **)(map->l_addr + place->r_offset); void *page = (void *)((uintptr_t)address & -4096L);
            if (*address == (void *)open_in_name_space) continue;
            if (mprotect(page, 4096, PROT_READ | PROT_WRITE)) return -1;                 // the page can be read-only since the library was loaded
            *address = (void *)open_in_name_space; count++;
        }
    }
    return count;
}
static void *open_in_name_space(const char *name, int mode) {
    // The `dlmopen` of the namespace gives the error to its own `dlerror`. LLVM asks with no name for the program itself, and gets the first library.
    void *(*open)(Lmid_t, const char *, int) = (void *(*)(Lmid_t, const char *, int))dlsym(library, "dlmopen");
    if (!name) { name = SDL; mode |= RTLD_NOLOAD; }
    void *handle = open(name_space, name, mode & ~RTLD_GLOBAL);
    if (handle) replace_dlopen(handle);
    return handle;
}
static void load_library(int is_second, int is_plain) {
    double start = get_time(); int count = 0; void *old_window = window, *old_renderer = renderer;
    library = is_second ? dlmopen(LM_ID_NEWLM, SDL, RTLD_NOW | RTLD_LOCAL) : dlopen(SDL, RTLD_NOW | RTLD_LOCAL);
    window = renderer = 0;
    if (!library) { answer("NOT LOADED: %s", dlerror()); return; }
    if (is_second) dlinfo(library, RTLD_DI_LMID, &name_space);
    if (is_second && !is_plain) count = replace_dlopen(library);
    if (is_plain == 2) { window = old_window; renderer = old_renderer; count = replace_dlopen(library); }
    if (is_second) answer("loaded into the namespace %ld in %.0f ms, with %d places of `dlopen` replaced", (long)name_space, get_time() - start, count);
    else answer("loaded in %.0f ms", get_time() - start);
}
static void reload_library(void) {
    int count = 0; void *found;
    while (count < 100 && (found = dlopen(SDL, RTLD_NOW | RTLD_NOLOAD))) { dlclose(found); if (dlclose(library)) break; count++; }
    int stays = found != 0; char left[600] = "";
    FILE *maps = fopen("/proc/self/maps", "r"); char line[600];
    while (fgets(line, sizeof line, maps)) {
        char *name = strrchr(line, '/');
        if (!name || strstr(line, " 00000000 ") == 0 || !strstr(name, ".so")) continue;
        name[strcspn(name, "\n")] = 0;
        if ((strstr(name, "X11") || strstr(name, "gallium") || strstr(name, "SDL") || strstr(name, "GLX") || strstr(name, "EGL")) && strlen(left) + strlen(name) + 2 < sizeof left) strcat(strcat(left, " "), name + 1);
    }
    fclose(maps);
    library = dlopen(SDL, RTLD_NOW | RTLD_LOCAL); window = renderer = 0;
    answer("%s after %d closes; still loaded:%s", stays ? "the library STAYS" : "the library went away", count, *left ? left : " nothing");
}
static void open_window(void) {
    double start = get_time();
    CALL(int, SDL_SetHint, (const char *, const char *), "SDL_NO_SIGNAL_HANDLERS", "1");
    if (CALL(int, SDL_Init, (uint32_t), 0x20) != 0) { answer("NO START: %s", get_error()); return; }
    int is_opengl = !strcmp(renderer_name, "opengl");
    CALL(int, SDL_SetHint, (const char *, const char *), "SDL_RENDER_DRIVER", renderer_name);
    window = CALL(void *, SDL_CreateWindow, (const char *, int, int, int, int, uint32_t), "window-copy", 0, 0, WIDTH, HEIGHT, HIDDEN | (is_opengl ? OPENGL_WINDOW : 0));
    if (!window) { answer("NO WINDOW: %s", get_error()); return; }
    renderer = CALL(void *, SDL_CreateRenderer, (void *, int, uint32_t), window, -1, is_opengl ? 2 : 1);
    if (!renderer) { answer("NO RENDERER: %s", get_error()); return; }
    answer("a window with the driver %s in %.0f ms", CALL(const char *, SDL_GetCurrentVideoDriver, (void)), get_time() - start);
}
static int poll_events(void) { char event[56 + 72]; int count = 0; while (CALL(int, SDL_PollEvent, (void *), event)) count++; return count; }

// Each process and each frame has a color of its own, so a frame that another process drew is a difference.
static void draw(void) {
    if (!renderer) { answer("NO RENDERER"); return; }
    static uint32_t pixels[WIDTH * HEIGHT];
    double start = get_time(); int wrong = 0, failed = 0;
    for (int i = 0; i < FRAMES; i++) {
        frame++;
        uint8_t red = 20 * me + 10, green = frame & 255, blue = frame >> 8 & 255;
        failed += CALL(int, SDL_SetRenderDrawColor, (void *, uint8_t, uint8_t, uint8_t, uint8_t), renderer, red, green, blue, 255) != 0;
        failed += CALL(int, SDL_RenderClear, (void *), renderer) != 0;
        int rectangle[] = {10, 10, 100, 50};
        failed += CALL(int, SDL_SetRenderDrawColor, (void *, uint8_t, uint8_t, uint8_t, uint8_t), renderer, 255, 255, 255, 255) != 0;
        failed += CALL(int, SDL_RenderFillRect, (void *, int *), renderer, rectangle) != 0;
        if (i == FRAMES - 1) {
            failed += CALL(int, SDL_RenderReadPixels, (void *, void *, uint32_t, void *, int), renderer, 0, 0x16362004, pixels, 4 * WIDTH) != 0;      // ARGB8888
            for (int y = 0; y < HEIGHT; y++) for (int x = 0; x < WIDTH; x++) {
                uint32_t wanted = x >= 10 && x < 110 && y >= 10 && y < 60 ? 0xffffff : (uint32_t)red << 16 | green << 8 | blue;
                wrong += (pixels[y * WIDTH + x] & 0xffffff) != wanted;
            }
        }
        CALL(void, SDL_RenderPresent, (void *), renderer);
        poll_events();
    }
    if (wrong || failed) answer("WRONG: %d pixels differ, %d calls failed (%s)", wrong, failed, get_error());
    else answer("%d frames are right, in %.1f ms", FRAMES, get_time() - start);
}
static void ignore_lost_connection(void *display, void *data) { (void)display; (void)data; }
static int ignore_error(void *display) { (void)display; return 0; }
static void guard(void) {
    struct { uint8_t version[4]; int system; void *display; unsigned long window; char rest[64]; } information = {.version = {2, 32, 10}};
    if (!CALL(int, SDL_GetWindowWMInfo, (void *, void *), window, &information)) { answer("no information about the window: %s", get_error()); return; }
    if (information.system != 2) { answer("no window of X11"); return; }                 // SDL_SYSWM_X11
    void *x11 = dlopen("libX11.so.6", RTLD_NOW | RTLD_NOLOAD);
    if (!x11) { answer("no libX11"); return; }
    ((void (*)(void *, void (*)(void *, void *), void *))dlsym(x11, "XSetIOErrorExitHandler"))(information.display, ignore_lost_connection, 0);
    ((void *(*)(int (*)(void *)))dlsym(x11, "XSetIOErrorHandler"))(ignore_error);
    answer("a lost connection does not end the process");
}

// ── what a copy shares ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static int is_own(int file) {
    if (file <= 2) return 1;
    for (int i = 0; i < PROCESSES; i++) if (file == commands[i][0] || file == commands[i][1] || file == answers[i][0] || file == answers[i][1]) return 1;
    return 0;
}
typedef struct { uintptr_t start, end; int protection; char name[200]; } Shared;
static int find_shared_memory(Shared *found, int limit) {
    FILE *maps = fopen("/proc/self/maps", "r"); char line[600]; int count = 0;
    while (fgets(line, sizeof line, maps) && count < limit) {
        char rights[8]; int at = 0; Shared *entry = &found[count];
        if (sscanf(line, "%lx-%lx %7s %*s %*s %*s %n", &entry->start, &entry->end, rights, &at) != 3 || rights[3] != 's') continue;
        if ((void *)entry->start == (void *)process_ids) continue;
        entry->protection = (rights[0] == 'r' ? PROT_READ : 0) | (rights[1] == 'w' ? PROT_WRITE : 0) | (rights[2] == 'x' ? PROT_EXEC : 0);
        snprintf(entry->name, sizeof entry->name, "%s", line + at); entry->name[strcspn(entry->name, "\n")] = 0;
        count++;
    }
    fclose(maps);
    return count;
}
static int is_own_memory(uintptr_t start) { return start == (uintptr_t)process_ids; }
static void cut(int is_all) {
    double start = get_time(); Outside outside = {0};
    if (is_all) give_up_memory(is_own_memory, &outside);
    give_up_files(is_own, &outside);
    answer("%s; in %.1f ms", describe_outside(&outside), get_time() - start);
}
static void list_shared(void) {
    static Shared shared[4000]; int count = find_shared_memory(shared, 4000); char text[3500]; int at = 0;
    const char *names[40]; int counts[40] = {0}, kinds = 0; double sizes[40] = {0};
    for (int i = 0; i < count; i++) {
        int kind = 0; while (kind < kinds && strcmp(names[kind], shared[i].name)) kind++;
        if (kind == 40) continue;
        if (kind == kinds) names[kinds++] = shared[i].name;
        counts[kind]++; sizes[kind] += (shared[i].end - shared[i].start) / 1048576.0;
    }
    for (int kind = 0; kind < kinds && at < 3000; kind++) at += snprintf(text + at, sizeof text - at, "%s%d of %s with %.2f MB", kind ? ", " : "", counts[kind], *names[kind] ? names[kind] : "no name", sizes[kind]);
    if (!count) at = snprintf(text, sizeof text, "no shared memory");
    DIR *folder = opendir("/proc/self/fd"); struct dirent *entry;
    at += snprintf(text + at, sizeof text - at, "; files:");
    while ((entry = readdir(folder)) && at < 3300) {
        int file = atoi(entry->d_name); char target[200]; if (entry->d_name[0] == '.' || is_own(file) || file == dirfd(folder)) continue;
        ssize_t size = readlinkat(dirfd(folder), entry->d_name, target, sizeof target - 1); target[size > 0 ? size : 0] = 0;
        at += snprintf(text + at, sizeof text - at, " %s", target);
    }
    closedir(folder);
    answer("%s", text);
}

// ── a process ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static void run_process(void) {
    char command[32];
    for (;;) {
        if (read(commands[me][0], command, sizeof command) != sizeof command) _exit(0);
        if (!strcmp(command, "first")) load_library(0, 0);
        else if (!strcmp(command, "second")) load_library(1, 0);
        else if (!strcmp(command, "plain")) load_library(1, 1);
        else if (!strcmp(command, "renew")) load_library(1, 2);
        else if (!strcmp(command, "drop")) { int is_wrong = dlclose(library); library = window = renderer = 0; answer(is_wrong ? "NOT CLOSED: %s" : "closed", dlerror()); }
        else if (!strcmp(command, "reload")) reload_library();
        else if (!strcmp(command, "open")) open_window();
        else if (!strcmp(command, "draw")) draw();
        else if (!strcmp(command, "poll")) answer("%d events", poll_events());
        else if (!strcmp(command, "forget")) { window = renderer = 0; answer("done"); }
        else if (!strcmp(command, "quit")) { CALL(void, SDL_Quit, (void)); window = renderer = 0; answer("the library ended"); }
        else if (!strcmp(command, "guard")) guard();
        else if (!strcmp(command, "cut")) cut(1);
        else if (!strcmp(command, "cut-files")) cut(0);
        else if (!strcmp(command, "shared")) list_shared();
        else if (!strcmp(command, "exit")) exit(0);
        else if (!strcmp(command, "end")) _exit(0);
        else if (!strcmp(command, "kill")) kill(getpid(), SIGKILL);
        else if (!strcmp(command, "crash")) { signal(SIGSEGV, SIG_DFL); *(volatile int *)8 = 1; }
        else if (!strncmp(command, "copy=", 5)) {
            double start = get_time(); int number = atoi(command + 5), from = me; pid_t copy = fork();
            if (copy == 0) { me = number; process_ids[me] = getpid(); prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY); answer("a copy of process %d, in %.1f ms", from, get_time() - start); }
        } else answer("NO SUCH COMMAND");
    }
}

// ── the probe ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
static int read_answer(int from, char *text, int size) {                                  // 0 when no answer came in time
    struct pollfd wait = {.fd = answers[from][0], .events = POLLIN}; int at = 0;
    while (at < size) {
        if (poll(&wait, 1, TIME_LIMIT) <= 0) return 0;
        if (read(answers[from][0], text + at, 1) != 1) return 0;
        if (!text[at++]) return 1;
    }
    return 0;
}
static int is_alive(pid_t process) {                                                      // a process that ended and that nobody waited for is not alive
    char path[64], state[400] = ""; snprintf(path, sizeof path, "/proc/%d/stat", process); FILE *file = fopen(path, "r");
    if (!file) return 0;
    int is_read = fgets(state, sizeof state, file) != 0; fclose(file);
    return is_read && !strstr(state, ") Z") && !strstr(state, ") X");
}
static void show_place(pid_t process) {                                                   // where a process waits
    char line[200], command[300]; snprintf(command, sizeof command, "gdb -p %d -batch -ex 'bt 7' 2>/dev/null | grep '^#' | cut -c1-150", process);
    FILE *output = popen(command, "r"); while (output && fgets(line, sizeof line, output)) printf("        %s", line);
    if (output) pclose(output);
}
int main(int argument_count, char **arguments) {
    if (argument_count < 4) { fprintf(stderr, "window-copy <software|opengl> <x11|offscreen> '<scenario>' [<seconds between two commands>]\n"); return 1; }
    renderer_name = arguments[1]; setenv("SDL_VIDEODRIVER", arguments[2], 1); setvbuf(stdout, 0, _IOLBF, 0); signal(SIGPIPE, SIG_IGN);
    prctl(PR_SET_CHILD_SUBREAPER, 1);
    process_ids = mmap(0, 4096, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
    for (int i = 0; i < PROCESSES; i++) if (pipe(commands[i]) || pipe(answers[i])) return 1;
    if (fork() == 0) {
        prctl(PR_SET_PTRACER, PR_SET_PTRACER_ANY); process_ids[0] = getpid(); on_exit(tell_exit, 0);
        const int signals[] = {SIGSEGV, SIGABRT, SIGBUS, SIGILL, SIGFPE}; for (int i = 0; i < 5; i++) signal(signals[i], tell_signal);
        run_process();
    }
    int is_good = 1, is_gone[PROCESSES] = {0}; char *word = strtok(arguments[3], " ");
    for (; word; word = strtok(0, " ")) {
        char command[32] = "", text[4000]; int to = atoi(word); char *colon = strchr(word, ':');
        if (!colon || to < 0 || to >= PROCESSES) { fprintf(stderr, "not a command: %s\n", word); return 1; }
        snprintf(command, sizeof command, "%s", colon + 1); int from = strncmp(command, "copy=", 5) ? to : atoi(command + 5);
        if (is_gone[to]) { printf("  %d %-9s not possible, because the process is gone\n", to, command); is_good = 0; continue; }
        if (write(commands[to][1], command, sizeof command) != sizeof command) return 1;
        if (!strcmp(command, "end") || !strcmp(command, "kill") || !strcmp(command, "crash")) {
            double start = get_time(); while (is_alive(process_ids[to]) && get_time() - start < TIME_LIMIT) usleep(1000);
            is_gone[to] = 1; if (is_alive(process_ids[to])) is_good = 0;
            printf("  %d %-9s %s\n", to, command, is_alive(process_ids[to]) ? "THE PROCESS STAYS" : "the process ended"); continue;
        }
        if (!read_answer(from, text, sizeof text)) {
            printf("  %d %-9s NO END in %d s. The process waits here:\n", to, command, TIME_LIMIT / 1000); show_place(process_ids[from]);
            kill(process_ids[from], SIGKILL); is_gone[from] = 1; is_good = 0; continue;
        }
        if (text[0] == '!') {
            is_good &= !strcmp(command, "exit"); struct pollfd rest = {0}; poll(&rest, 0, 300);
            int stays = is_alive(process_ids[from]);
            printf("  %d %-9s %s%s\n", to, command, text + 1, stays ? ", but it does not go away" : "");
            if (stays) { show_place(process_ids[from]); kill(process_ids[from], SIGKILL); }
            is_gone[from] = 1; continue;
        }
        if (text[0] >= 'A' && text[0] <= 'Z') is_good = 0;
        printf("  %d %-9s %s\n", to, command, text);
    }
    for (int i = 0; i < PROCESSES; i++) if (process_ids[i]) kill(process_ids[i], SIGKILL);
    while (wait(0) > 0) {}
    printf("  %s\n", is_good ? "ALL GOOD" : "NOT GOOD");
    return !is_good;
}
