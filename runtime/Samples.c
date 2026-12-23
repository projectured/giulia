// Takes samples of a run: after each millisecond of processor time of its thread, the list of the calls that wait at this moment. A timer of the system
// gives a signal, and its handler walks over the calls as the list of a fault does. The code of the program does nothing for this.
//
// A sample stands for the processor time since the last one. So a sample that comes late, as a system with fewer ticks gives it, counts for more.
//
// The machine and a C function have no table. The walk then starts where the program left its code: each entry of the machine keeps the stack pointer of this
// place. A C function gets such an entry too, but only in a process with samples: `find_c_function` gives the code the address of the entry.

#include "Samples.h"
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>

#ifndef sigev_notify_thread_id
#define sigev_notify_thread_id _sigev_un._tid
#endif

enum { SAMPLE_STEP = 1000000 };         // in ns
enum { SAMPLE_COST = 20 };              // after a sample, the program runs at least this many times as long as the sample needed

static Samples *samples;
static const Program *program;
static timer_t timer;
static volatile bool is_sampled;
static int64_t start_time;              // the processor time after the last sample, or at the start of the run
static int64_t next_time;               // no sample comes before this processor time
static int64_t run_start_time, run_start_clock;
static SampledCalls calls;

static int64_t read_time(clockid_t clock) {
    struct timespec now;
    clock_gettime(clock, &now);
    return (int64_t)now.tv_sec * 1000000000 + now.tv_nsec;
}

// ---------------------------------------------------------------------------------------------------------------- the entries of the C functions

// Each entry keeps the stack pointer and the place of the call, and goes on with its function. It changes only `r11`, which each call can change.
#define C_ENTRY_COUNT 2048
#define C_ENTRY_SIZE 32
#define WRITE_NUMBER(number) #number
#define WRITE_VALUE(number) WRITE_NUMBER(number)
__attribute__((used, visibility("hidden"))) void *c_targets[C_ENTRY_COUNT];
__attribute__((used, visibility("hidden"))) const char *last_c_call;
__attribute__((visibility("hidden"))) extern const char c_entries[];
__attribute__((visibility("hidden"))) extern __typeof__(memcmp) enter_memcmp;
static int64_t c_entry_count;
__asm__(".pushsection giulia_entries,\"ax\",@progbits\n"
        ".type enter_memcmp, @function\n"
        "enter_memcmp:\n"
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tjmp memcmp@PLT\n"
        ".balign " WRITE_VALUE(C_ENTRY_SIZE) "\n"
        "c_entries:\n"
        ".set entry, 0\n"
        ".rept " WRITE_VALUE(C_ENTRY_COUNT) "\n"
        "\tmovq (%rsp), %r11\n"
        "\tmovq %r11, last_c_call(%rip)\n"
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tjmp *c_targets+8*entry(%rip)\n"
        "\t.balign " WRITE_VALUE(C_ENTRY_SIZE) "\n"
        ".set entry, entry + 1\n"
        ".endr\n"
        ".popsection\n");

static void *make_c_entry(void *address) {
    if (c_entry_count == C_ENTRY_COUNT) fail("the program calls too many C functions for a profile");
    c_targets[c_entry_count] = address;
    return (void *)(c_entries + C_ENTRY_SIZE * c_entry_count++);
}

// ------------------------------------------------------------------------------------------------------------------------------ a sample

// Finds the place in the code where a run is, or where it left the code last, and the stack pointer there. `part` says where the run is. A run in an entry
// has not kept the stack pointer yet.
static bool find_code_place(const char **instruction, const char *const **stack, enum SampledPart *part) {
    extern const char __start_giulia_entries[], __stop_giulia_entries[];
    *part = PART_CODE;
    if (is_program_code(program, *instruction)) return true;
    const char *const *entry = *instruction >= __start_giulia_entries && *instruction < __stop_giulia_entries ? *stack : entry_stack;
    *part = is_searching() ? PART_SEARCH : entry && *entry == last_c_call ? PART_C_FUNCTION : PART_MACHINE;
    // A throw takes the stack pointer to its handler and then goes there.
    if (!entry || *stack > entry) return false;
    *instruction = *entry - 1;
    *stack = entry + 1;
    return is_program_code(program, *instruction);
}

// Adds a time to the list with these calls. Gives false when the memory for the lists is full.
static bool add_time(int64_t time) {
    int64_t call_count = calls.count < SAMPLED_CALL_LIMIT ? calls.count : SAMPLED_CALL_LIMIT;
    uint64_t hash = 14695981039346656037u;
    for (int64_t index = 0; index < call_count; index++) {
        hash = (hash ^ (uint32_t)calls.calls[index].slot) * 1099511628211u;
        hash = (hash ^ (uint32_t)calls.calls[index].call) * 1099511628211u;
    }
    hash ^= hash >> 32;
    enum { PLACE_COUNT = 2 * SAMPLED_LIST_ROOM };
    uint64_t place = hash % PLACE_COUNT;
    for (; samples->places[place]; place = (place + 1) % PLACE_COUNT) {
        SampledList *list = &samples->lists[samples->places[place] - 1];
        if (list->hash != hash || list->call_count != call_count || memcmp(&samples->calls[list->first_call], calls.calls, call_count * sizeof *calls.calls)) continue;
        list->time += time;
        return true;
    }
    if (samples->list_count == SAMPLED_LIST_ROOM || samples->call_count + call_count > SAMPLED_CALL_ROOM) return false;
    samples->lists[samples->list_count++] = (SampledList){hash, time, samples->call_count, call_count};
    samples->places[place] = (int32_t)samples->list_count;
    memcpy(&samples->calls[samples->call_count], calls.calls, call_count * sizeof *calls.calls);
    samples->call_count += call_count;
    return true;
}

static void take_sample(int number, siginfo_t *information, void *context) {
    (void)number, (void)information;
    int64_t now = read_time(CLOCK_THREAD_CPUTIME_ID);
    if (!is_sampled || now < next_time) return;
    int error = errno;
    const greg_t *registers = ((ucontext_t *)context)->uc_mcontext.gregs;
    const char *instruction = (const char *)registers[REG_RIP];
    const char *const *stack = (const char *const *)registers[REG_RSP];
    enum SampledPart part;
    int64_t time = samples->pending_time + now - start_time;
    bool is_known = find_code_place(&instruction, &stack, &part) && list_sampled_calls(&calls, instruction, part != PART_CODE, stack) && add_time(time);
    if (is_known) samples->part_times[part] += time;
    else samples->unknown_time += time;
    samples->sample_count++;
    samples->processor_time += now - start_time;
    samples->pending_time = 0;
    start_time = read_time(CLOCK_THREAD_CPUTIME_ID);
    next_time = start_time + SAMPLE_COST * (start_time - now);
    errno = error;
}

// ------------------------------------------------------------------------------------------------------------------------------ a run

// A copy of a process has no timer of the process, so each run makes its own. The first sample of a run comes when the step since the last sample of the run
// before is full. So a function that is shorter than a step has samples too, when it runs often.
static void start_samples(const Program *run_program) {
    program = run_program;
    entry_stack = NULL;                 // the last run left the code at another place
    struct sigevent event = {.sigev_notify = SIGEV_THREAD_ID, .sigev_signo = SAMPLE_SIGNAL};
    event.sigev_notify_thread_id = (int)syscall(SYS_gettid);
    int64_t first = samples->pending_time < SAMPLE_STEP - 1 ? SAMPLE_STEP - samples->pending_time : 1;
    struct itimerspec times = {.it_interval = {0, SAMPLE_STEP}, .it_value = {0, first}};
    if (timer_create(CLOCK_THREAD_CPUTIME_ID, &event, &timer) < 0) fail("cannot make the timer of the samples");
    run_start_clock = read_time(CLOCK_MONOTONIC);
    run_start_time = start_time = read_time(CLOCK_THREAD_CPUTIME_ID);
    next_time = 0;
    is_sampled = true;
    if (timer_settime(timer, 0, &times, NULL) < 0) fail("cannot start the timer of the samples");
}

static void end_samples(void) {
    if (!is_sampled) return;
    is_sampled = false;                 // a signal can still come
    timer_delete(timer);
    int64_t now = read_time(CLOCK_THREAD_CPUTIME_ID);
    samples->processor_time += now - start_time;
    samples->pending_time += now - start_time;
    int64_t waiting_time = read_time(CLOCK_MONOTONIC) - run_start_clock - (now - run_start_time);
    if (waiting_time > 0) samples->waiting_time += waiting_time;
}

void prepare_samples(Samples *shared_samples) {
    samples = shared_samples;
    struct sigaction action = {.sa_sigaction = take_sample, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART};
    sigfillset(&action.sa_mask);
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SAMPLE_SIGNAL);
    if (sigaction(SAMPLE_SIGNAL, &action, NULL) < 0 || sigprocmask(SIG_UNBLOCK, &signals, NULL) < 0) fail("cannot handle the signal of the samples");
    follow_runs(start_samples, end_samples);
    follow_c_functions(make_c_entry, enter_memcmp);
}
