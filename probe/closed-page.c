// closed-page.c: a loop reads a page. A timer closes the page each millisecond. The handler of the fault runs on a stack of its own. It opens the page and sends a
// second signal, which waits until the first handler ends. The kernel then saves all registers on the stack of the loop, and the second handler runs there.
// Build it with: gcc -O2 -march=native closed-page.c
#define _GNU_SOURCE
#include <setjmp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static char *page;
static volatile sig_atomic_t arrival_count, close_count, other_stack_count, throw_at = -1;
static uintptr_t stack_low, stack_high;
static jmp_buf place;

static void close_page(int number) { (void)number; close_count++; mprotect(page, 4096, PROT_NONE); }

static void handle_fault(int number, siginfo_t *info, void *context) {
    (void)number; (void)context;
    if (info->si_addr != page) _exit(3);
    mprotect(page, 4096, PROT_READ);
    raise(SIGUSR1);
}

static void arrive(int number) {
    (void)number;
    uintptr_t here = (uintptr_t)__builtin_frame_address(0);
    if (here < stack_low || here > stack_high) other_stack_count++;
    // The work of an arrival changes each register that a call can change.
    volatile double noise[64];
    for (int index = 0; index < 64; index++) noise[index] = index * 1.5;
    (void)noise[0];
    if (arrival_count++ == throw_at) _longjmp(place, 1);
}

static double add(const double *restrict values, int64_t count, int64_t rounds) {
    double sum = 0;
    int64_t index = 0, left = count * rounds;
    while (left > 0) {
        __asm__ volatile("testl %%eax, (%0)" : : "r"(page), "m"(*(const char (*)[4096])page) : "cc");
        sum += values[index] * 0.5;
        index = index + 1 == count ? 0 : index + 1;
        left--;
    }
    return sum;
}

int main(void) {
    page = mmap(NULL, 4096, PROT_READ, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    uintptr_t here = (uintptr_t)__builtin_frame_address(0);
    stack_low = here - 65536, stack_high = here + 4096;
    stack_t other = {.ss_sp = malloc(65536), .ss_size = 65536};
    sigaltstack(&other, NULL);
    struct sigaction fault = {.sa_sigaction = handle_fault, .sa_flags = SA_SIGINFO | SA_ONSTACK};
    sigaddset(&fault.sa_mask, SIGUSR1);
    sigaddset(&fault.sa_mask, SIGALRM);
    sigaction(SIGSEGV, &fault, NULL);
    struct sigaction arrival = {.sa_handler = arrive, .sa_flags = SA_NODEFER};
    sigaction(SIGUSR1, &arrival, NULL);
    struct sigaction timer = {.sa_handler = close_page, .sa_flags = SA_ONSTACK | SA_RESTART};
    sigaction(SIGALRM, &timer, NULL);
    double values[1000];
    for (int index = 0; index < 1000; index++) values[index] = index * 0.25;
    double expected = add(values, 1000, 1000000);
    struct itimerval each = {{0, 1000}, {0, 1000}}, none = {{0, 0}, {0, 0}};
    setitimer(ITIMER_REAL, &each, NULL);
    double found = add(values, 1000, 1000000);
    int first = arrival_count;
    printf("sums equal: %d, closed %d times, %d arrivals, %d on the wrong stack\n", memcmp(&expected, &found, sizeof found) == 0, close_count, first, other_stack_count);
    // An exception leaves the second handler, many times, and the next arrival still comes.
    int throw_count = 0;
    for (int turn = 0; turn < 200; turn++) {
        throw_at = arrival_count;
        if (_setjmp(place) == 0) add(values, 1000, 1000000);
        else throw_count++;
    }
    setitimer(ITIMER_REAL, &none, NULL);
    sigset_t blocked;
    sigprocmask(SIG_SETMASK, NULL, &blocked);
    printf("%d of 200 throws left the handler, blocked signals after them: %d %d %d\n", throw_count, sigismember(&blocked, SIGUSR1), sigismember(&blocked, SIGSEGV), sigismember(&blocked, SIGALRM));
}
