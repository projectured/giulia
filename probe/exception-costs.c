// What do `try`, `throw` and the read of a scoped value cost in the form of the plan?
//
// Run: cc -O2 -fno-omit-frame-pointer -mno-omit-leaf-frame-pointer -o /tmp/exception-costs probe/exception-costs.c && /tmp/exception-costs
// `exception-and-dictionary-costs.jl` measures the same calls in Julia.
//
// `try` saves the frame, the stack and the place to go on. `throw` makes the exception, follows the chain of the frames, writes the address of each call
// that waits into a list, and goes back to the last `try`. The list ends at the function with the `catch`, or at the start of the run.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef uint64_t Word;
typedef struct Handler { void *registers[5]; struct Handler *before; Word *frame; } Handler;
typedef struct { Word type, reason, count; Word *calls; } Exception;
typedef struct { Handler *handler; Word *first_frame; char *next; int is_whole; Exception *exception; Word scoped[16]; } Task;   // a scoped value has a fixed place in it

static Task task_memory;
static char marks[64];
static double get_time(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return 1e9 * t.tv_sec + t.tv_nsec; }
#define KEEP(value) __asm__ volatile("" : "+r"(value) : : "memory")

__attribute__((noinline, noreturn)) static void throw_exception(Task *task, Word type, Word reason) {
    Exception *exception = (Exception *)(task->next + 8); task->next += 8 + sizeof(Exception);
    Word *calls = (Word *)(task->next + 8), count = 0, *last = task->is_whole ? task->first_frame : task->handler->frame;
    for (Word *frame = __builtin_frame_address(0); frame < last; frame = (Word *)frame[0]) calls[count++] = frame[1];
    task->next += 8 + 8 * count;
    *exception = (Exception){type, reason, count, calls};
    task->exception = exception;
    __builtin_longjmp(task->handler->registers, 1);
}

__attribute__((noinline)) static int64_t call_deep(Task *task, int64_t depth, int is_thrown) {
    if (depth == 0) { if (is_thrown) throw_exception(task, 7, 42); return 1; }
    int64_t result = call_deep(task, depth - 1, is_thrown);
    KEEP(result);
    return result + 1;
}

__attribute__((noinline)) static int64_t call_in_try(Task *task, int64_t depth, int is_thrown) {
    Handler handler; handler.before = task->handler; handler.frame = __builtin_frame_address(0);
    if (__builtin_setjmp(handler.registers) == 0) {
        task->handler = &handler;
        int64_t result = call_deep(task, depth, is_thrown);
        task->handler = handler.before;
        return result;
    }
    Task *same = &task_memory;                                     // no register has its value here
    same->handler = same->handler->before;
    Exception *exception = same->exception;
    if (exception->type != 7) throw_exception(same, exception->type, exception->reason);
    return -(int64_t)exception->count;
}

__attribute__((noinline)) static int64_t call_below(Task *task, int64_t frames, int64_t depth) {       // `frames` calls wait below the `try`
    int64_t result = frames == 0 ? call_in_try(task, depth, 1) : call_below(task, frames - 1, depth);
    KEEP(result);
    return result;
}

__attribute__((noinline)) static Word read_scoped(Task *task, int place) { marks[place] = 1; return task->scoped[place]; }      // with the mark of its slot
__attribute__((noinline)) static Word set_scoped(Task *task, int place, Word value) {                                           // `with`, and a read in it
    Handler handler; handler.before = task->handler; handler.frame = __builtin_frame_address(0);
    Word before = task->scoped[place];
    if (__builtin_setjmp(handler.registers)) abort();
    task->handler = &handler; task->scoped[place] = value;
    Word result = read_scoped(task, place);
    task->scoped[place] = before; task->handler = handler.before;
    return result;
}

#define MEASURE(count, work) ({ \
    double least = 1e18; \
    for (int round = 0; round < 25; round++) { \
        double start = get_time(); \
        for (int step = 0; step < (count); step++) { task->next = region; int64_t result = (work); KEEP(result); } \
        double time = (get_time() - start) / (count); if (time < least) least = time; \
    } least; })

int main(void) {
    Task *task = &task_memory; task->first_frame = __builtin_frame_address(0);
    char *region = malloc(1 << 20); memset(region, 0, 1 << 20);
    for (int depth = 1; depth <= 1000; depth *= 10) {
        double without = MEASURE(20000, call_deep(task, depth, 0)), with = MEASURE(20000, call_in_try(task, depth, 0)), thrown = MEASURE(5000, call_in_try(task, depth, 1));
        printf("%d calls deep: without `try` %.1f ns, with `try` %.1f ns, throw and catch %.1f ns, %ld calls in the list\n", depth, without, with, thrown, -(long)call_in_try(task, depth, 1));
    }
    printf("10 calls deep, and 200 calls wait below the `try`: the list ends at the `catch` %.1f ns", MEASURE(5000, call_below(task, 200, 10)) - MEASURE(5000, call_below(task, 200, 0)));
    task->is_whole = 1;
    double whole = MEASURE(5000, call_in_try(task, 10, 1)), deep = MEASURE(5000, call_below(task, 200, 10)); task->is_whole = 0;
    printf(", the calls and the throw; with the list to the start of the run, %.1f ns more\n", deep - whole - (MEASURE(5000, call_below(task, 200, 10)) - MEASURE(5000, call_in_try(task, 10, 1))));
    task->scoped[3] = 5;
    double empty = MEASURE(1000000, step), read = MEASURE(1000000, read_scoped(task, 3)), set = MEASURE(1000000, set_scoped(task, 3, step));
    printf("a scoped value: read %.2f ns, set it for one call that reads it %.2f ns (an empty loop: %.2f ns)\n", read - empty, set - empty, empty);
    return 0;
}
