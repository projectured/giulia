// Takes samples of a run: the list of the calls that wait at this moment. A profile of the time takes one after each millisecond of processor time of its thread. A timer of the system
// gives a signal, and its handler walks over the calls as the list of a fault does. A profile of the memory takes one when a new value goes over a sample place (`sample_values` of
// `Machine.c`). The code of the program does nothing for this.
//
// A sample of the time stands for the processor time since the last one. So a sample that comes late, as a system with fewer ticks gives it, counts for more.
//
// The machine and a C function have no table. The walk then starts where the program left its code: each entry of the machine keeps the stack pointer of this
// place. A C function gets such an entry too, but only in a process with samples: the code asks the machine for the address of each C function, and gets the
// address of its entry.

#include "Samples.h"
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/syscall.h>
#include <time.h>
#include <ucontext.h>
#include <unistd.h>


#define SAMPLE_SIGNAL SIGRTMIN
enum { SAMPLE_STEP = 1000000 };         // in ns
enum { SAMPLE_COST = 20 };              // after a sample, the program runs at least this many times as long as the sample needed

static Samples *samples;
static const Program *program;
static timer_t timer;
static volatile bool is_sampled;
static int64_t start_time;              // the processor time after the last sample, or at the start of the run
static int64_t next_time;               // no sample comes before this processor time
static int64_t run_start_time, run_start_clock;
static LARGE_TABLE(calls) SampledCalls calls;

static int64_t read_clock_time(clockid_t clock) {
    struct timespec now;
    clock_gettime(clock, &now);
    return (int64_t)now.tv_sec * 1000000000 + now.tv_nsec;
}

// --------------------------------------------------------------------------------------------------------------------------------- the entries

// Writes code that goes to `first`, which is one of the two parts below, and from there to a function:
//
//     movabs $<the function>, %r11
//     movabs $<first>, %r10
//     jmp *%r10
//
// Each call can change `r10` and `r11`, so nobody sees it.
enum { ENTRY_SIZE = 32 };
static void write_entry(unsigned char *entry, const void *function, const char *first) {
    memcpy(entry, (unsigned char[]){0x49, 0xbb}, 2);
    memcpy(entry + 2, &function, sizeof function);
    memcpy(entry + 10, (unsigned char[]){0x49, 0xba}, 2);
    memcpy(entry + 12, &first, sizeof first);
    memcpy(entry + 20, (unsigned char[]){0x41, 0xff, 0xe2}, 3);
}

// Before an entry of the machine, in a process that lists its living values: the C code of the machine uses the registers of the code too, so `note_registers` notes them first.
__attribute__((used)) NotedRegisters noted_registers;
__attribute__((visibility("hidden"))) extern const char note_registers[];
__asm__(".pushsection .text\n"
        "note_registers:\n"
        "\tmovq %rbx, noted_registers(%rip)\n"
        "\tmovq %rbp, noted_registers+8(%rip)\n"
        "\tmovq %r12, noted_registers+16(%rip)\n"
        "\tmovq %r13, noted_registers+24(%rip)\n"
        "\tmovq %r14, noted_registers+32(%rip)\n"
        "\tmovq %r15, noted_registers+40(%rip)\n"
        "\tmovq %rsp, noted_registers+48(%rip)\n"
        "\tjmp *%r11\n"
        ".popsection\n");

// Whether an address lies in an entry of the machine.
static bool is_machine_entry(const char *address) {
    extern const char __start_giulia_entries[], __stop_giulia_entries[];
    return address >= __start_giulia_entries && address < __stop_giulia_entries;
}

// Lets each call of the machine from now on note the registers.
void start_register_notes(Machine *run) {
    const char **words = (const char **)run;
    const int64_t count = sizeof *run / sizeof *words;
    unsigned char *entries = map_memory(count * ENTRY_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE);
    for (int64_t index = 0; index < count; index++) {
        if (!is_machine_entry(words[index])) continue;
        write_entry(entries + index * ENTRY_SIZE, words[index], note_registers);
        words[index] = (const char *)entries + index * ENTRY_SIZE;
    }
    if (mprotect(entries, count * ENTRY_SIZE, PROT_READ | PROT_EXEC) < 0) fail("this system lets no process write the code that notes the registers of a call");
}

// Before a C function, in a process with a profile: `enter_c_function` keeps the stack pointer and the place of the call. The code asks `find_c_entry` for the address of a C function before each call.
// It gets the address of an entry, which this process writes at the first call of the function.
enum { C_ENTRY_ROOM = 1 << 24, C_ENTRY_PAGE = 4096 };
static unsigned char *c_entries;
static int64_t c_entry_size;            // the bytes of all entries
static unsigned char **slot_entries;    // the entry of the C function of each slot, or NULL
__attribute__((used, visibility("hidden"))) const char *last_c_call;
__attribute__((visibility("hidden"))) extern const char enter_c_function[];
__attribute__((visibility("hidden"))) extern FindCFunction enter_find_c_entry;
__attribute__((visibility("hidden"))) extern __typeof__(memcmp) enter_memcmp;
__attribute__((visibility("hidden"))) extern __typeof__(memmove) enter_memmove;
static FindCFunction find_c_entry __attribute__((used));
__asm__(".pushsection giulia_entries,\"ax\",@progbits\n"
        "enter_c_function:\n"
        "\tmovq (%rsp), %r10\n"
        "\tmovq %r10, last_c_call(%rip)\n"
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tjmp *%r11\n"
        ".type enter_find_c_entry, @function\n"
        "enter_find_c_entry:\n"        // as each entry of `Machine.c`
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tcmpq stack_limit(%rip), %rsp\n"
        "\tjae find_c_entry\n"
        "\tjmp read_limit_page\n"
        ".type enter_memcmp, @function\n"
        "enter_memcmp:\n"
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tjmp memcmp@PLT\n"
        ".type enter_memmove, @function\n"
        "enter_memmove:\n"
        "\tmovq %rsp, entry_stack(%rip)\n"
        "\tjmp memmove@PLT\n"
        ".popsection\n");

// With files for the processes: the functions of C that can make a copy of the process, and the ones that a program gets in their place.
static struct { void *address, *replacement; } copy_functions[2];

static void *find_c_entry(char **table, int64_t slot, const char *library, const char *name) {
    void *address = find_c_function(table, slot, library, name);
    for (int index = 0; index < 2; index++)
        if (address == copy_functions[index].address) address = copy_functions[index].replacement;
    unsigned char *entry = slot_entries[slot];
    if (entry && !memcmp(entry + 2, &address, sizeof address)) return entry;
    if (c_entry_size == C_ENTRY_ROOM) fail("the program calls too many C functions for a profile");
    entry = c_entries + c_entry_size;
    unsigned char *page = c_entries + c_entry_size / C_ENTRY_PAGE * C_ENTRY_PAGE;
    // No page is open for a write and for code at the same time.
    if (mprotect(page, C_ENTRY_PAGE, PROT_READ | PROT_WRITE) < 0) fail("cannot write the entry of a C function");
    write_entry(entry, address, enter_c_function);
    if (mprotect(page, C_ENTRY_PAGE, PROT_READ | PROT_EXEC) < 0) fail("this system lets no process write the entry of a C function, which a profile needs");
    c_entry_size += ENTRY_SIZE;
    return slot_entries[slot] = entry;
}

static void make_c_entries(void) {
    c_entries = map_memory(C_ENTRY_ROOM, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
    slot_entries = map_memory((SLOT_LIMIT + 1) * sizeof *slot_entries, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    replace_c_functions(enter_find_c_entry, enter_memcmp, enter_memmove);
}

// Whether an instruction lies in an entry of the machine or of a C function.
static bool is_in_entry(const char *instruction) {
    return is_machine_entry(instruction) ||
           (instruction >= (const char *)c_entries && instruction < (const char *)c_entries + c_entry_size);
}

// ------------------------------------------------------------------------------------------------------------------------------ a sample

// Finds the place in the code where a run is, or where it left the code last, and the stack pointer there. `part` says where the run is. A run in an entry
// has not kept the stack pointer yet.
static bool find_code_place(const char **instruction, const char *const **stack, enum SampledPart *part) {
    *part = PART_CODE;
    if (is_program_code(program, *instruction)) return true;
    const char *const *entry = is_in_entry(*instruction) ? *stack : entry_stack;
    *part = is_searching() ? PART_SEARCH : entry && *entry == last_c_call ? PART_C_FUNCTION : PART_MACHINE;
    // A throw takes the stack pointer to its handler and then goes there.
    if (!entry || *stack > entry) return false;
    *instruction = *entry - 1;
    *stack = entry + 1;
    return is_program_code(program, *instruction);
}

// Adds a time or bytes to the list with these calls. Gives false when the memory for the lists is full.
static bool add_amount(int64_t amount) {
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
        list->amount += amount;
        return true;
    }
    if (samples->list_count == SAMPLED_LIST_ROOM || samples->call_count + call_count > SAMPLED_CALL_ROOM) return false;
    samples->lists[samples->list_count++] = (SampledList){hash, amount, samples->call_count, call_count};
    samples->places[place] = (int32_t)samples->list_count;
    memcpy(&samples->calls[samples->call_count], calls.calls, call_count * sizeof *calls.calls);
    samples->call_count += call_count;
    return true;
}

// During a switch to another task, the stack belongs to no task. So no sample comes then, and the next one counts for this time.
static void take_sample(int number, siginfo_t *information, void *context) {
    (void)number, (void)information;
    int64_t now = read_clock_time(CLOCK_THREAD_CPUTIME_ID);
    if (!is_sampled || is_switching || now < next_time) return;
    int error = errno;
    const greg_t *registers = ((ucontext_t *)context)->uc_mcontext.gregs;
    const char *instruction = (const char *)registers[REG_RIP];
    const char *const *stack = (const char *const *)registers[REG_RSP];
    enum SampledPart part;
    int64_t time = samples->pending_time + now - start_time;
    bool is_known = find_code_place(&instruction, &stack, &part) && list_sampled_calls(&calls, instruction, part != PART_CODE, stack) && add_amount(time);
    if (is_known) samples->part_times[part] += time;
    else samples->unknown_amount += time;
    samples->sample_count++;
    samples->processor_time += now - start_time;
    samples->pending_time = 0;
    start_time = read_clock_time(CLOCK_THREAD_CPUTIME_ID);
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
    run_start_clock = read_clock_time(CLOCK_MONOTONIC);
    run_start_time = start_time = read_clock_time(CLOCK_THREAD_CPUTIME_ID);
    next_time = 0;
    is_sampled = true;
    if (timer_settime(timer, 0, &times, NULL) < 0) fail("cannot start the timer of the samples");
}

static void end_samples(void) {
    if (!is_sampled) return;
    is_sampled = false;                 // a signal can still come
    timer_delete(timer);
    int64_t now = read_clock_time(CLOCK_THREAD_CPUTIME_ID);
    samples->processor_time += now - start_time;
    samples->pending_time += now - start_time;
    int64_t waiting_time = read_clock_time(CLOCK_MONOTONIC) - run_start_clock - (now - run_start_time);
    if (waiting_time > 0) samples->waiting_time += waiting_time;
}

static void follow_samples(const Program *run_program, bool is_start) {
    if (is_start) start_samples(run_program);
    else end_samples();
}

// Lets a sample wait while the handler of a signal works, because this handler can change the place of the run.
static void hold_samples(int number) {
    struct sigaction action;
    if (sigaction(number, NULL, &action) < 0) fail("cannot read the handler of a signal");
    sigaddset(&action.sa_mask, SAMPLE_SIGNAL);
    if (sigaction(number, &action, NULL) < 0) fail("cannot change the handler of a signal");
}

void prepare_samples(Samples *shared_samples) {
    samples = shared_samples;
    struct sigaction action = {.sa_sigaction = take_sample, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART};
    sigfillset(&action.sa_mask);
    sigset_t signals;
    sigemptyset(&signals);
    sigaddset(&signals, SAMPLE_SIGNAL);
    if (sigaction(SAMPLE_SIGNAL, &action, NULL) < 0 || sigprocmask(SIG_UNBLOCK, &signals, NULL) < 0) fail("cannot handle the signal of the samples");
    hold_samples(SIGSEGV);
    hold_samples(SIGPROF);
    make_c_entries();
    follow_runs(follow_samples);
}

// ------------------------------------------------------------------------------------------------------------------------------ the memory

// The machine calls this when it gives a value, so the run left its code at an entry of the machine. The time limit only sets a mark, so it does not end the run
// while the lists change.
static void take_value_sample(int64_t bytes) {
    const char *instruction = NULL;
    const char *const *stack = __builtin_frame_address(0);
    enum SampledPart part;
    const bool is_known = !is_switching && find_code_place(&instruction, &stack, &part) && list_sampled_calls(&calls, instruction, true, stack) && add_amount(bytes);
    if (!is_known) samples->unknown_amount += bytes;
    samples->sample_count++;
}

static void follow_memory(const Program *run_program, bool is_start) {
    static int64_t bytes_before;
    char **table = run_program->table;
    const int64_t bytes = ((const Machine *)table[0])->count_memory(table);
    if (is_start) {
        program = run_program;
        entry_stack = NULL;
        bytes_before = bytes;
        is_sampled = true;
        start_value_samples(table);
    } else if (is_sampled) {
        is_sampled = false;
        end_value_samples(table);
        samples->taken_bytes += bytes - bytes_before;
    }
}

void prepare_memory_samples(Samples *shared_samples, int64_t step) {
    samples = shared_samples;
    samples->is_memory = true;
    prepare_value_samples(step, 1, take_value_sample);
    follow_runs(follow_memory);
}

// ---------------------------------------------------------------------------------------------------------------------- the processes of a program

// A server makes copies of its process, and each one can end at any moment, also by a signal. So each process has its samples in a file of its own, which its memory maps, and nobody must write them at
// an end. A copy that this process makes in the middle of a run goes on with this run, in a new file.
enum { PROCESS_MEMORY_STEP = 1 << 20 };         // in bytes
static const char *sample_folder;

static void open_samples(void) {
    char path[PATH_MAX];
    int file = -1;
    // The system can give the number of a process that ended to a new one.
    for (int number = 1; file < 0; number++) {
        snprintf(path, sizeof path, "%s/%d-%d", sample_folder, (int)getpid(), number);
        file = open(path, O_RDWR | O_CREAT | O_EXCL | O_CLOEXEC, 0644);
        if (file < 0 && errno != EEXIST) fail(path);
    }
    if (ftruncate(file, sizeof *samples) < 0) fail(path);
    samples = mmap(NULL, sizeof *samples, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_NORESERVE, file, 0);
    if (samples == MAP_FAILED) fail(path);
    close(file);
    samples->list_place = offsetof(Samples, lists);
    samples->call_place = offsetof(Samples, calls);
}

// In a new copy of the process, inside of a run. It has no timer, and its first sample place must not be the one of the first process.
static void follow_copy(void) {
    const bool is_memory = samples->is_memory;
    const int error = errno;
    munmap(samples, sizeof *samples);
    open_samples();
    samples->is_memory = is_memory;
    if (is_sampled && is_memory) {
        end_value_samples(program->table);
        prepare_value_samples(PROCESS_MEMORY_STEP, (uint64_t)getpid(), take_value_sample);
        start_value_samples(program->table);
    } else if (is_sampled) {
        start_samples(program);
    }
    errno = error;
}

static int fork_with_samples(void) {
    int copy = fork();
    if (copy == 0) follow_copy();
    return copy;
}

static long call_system_with_samples(long number, long first, long second, long third, long fourth, long fifth, long sixth) {
    long result = syscall(number, first, second, third, fourth, fifth, sixth);
    if (number == SYS_clone3 && result == 0) follow_copy();
    return result;
}

void sample_processes(const char *folder, bool is_memory) {
    sample_folder = folder;
    open_samples();
    if (is_memory) {
        prepare_memory_samples(samples, PROCESS_MEMORY_STEP);
        make_c_entries();
    } else {
        prepare_samples(samples);
    }
    void *library = dlopen("libc.so.6", RTLD_LAZY);
    if (!library) fail("cannot open the C library");
    copy_functions[0].address = dlsym(library, "fork");
    copy_functions[0].replacement = (void *)fork_with_samples;
    copy_functions[1].address = dlsym(library, "syscall");
    copy_functions[1].replacement = (void *)call_system_with_samples;
}
