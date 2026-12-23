// Runs functions as `giulia run-functions` does, and stops after each instruction of a run, in the code, in the machine and in the C library. At each stop it
// lists the calls that wait, as a sample of a profile does, and compares the list with the calls and the returns that ran. So the test sees each place where a
// sample can come: `StepSamples run-functions <code file>`. `ProfileTest.jl` compiles it with the files of `runtime/`.
//
// Each run adds a line to the file that `STEP_REPORT` names: the number of the stops, of the correct lists, of the stops without a list, of the stops before
// the code of a task started, after it ended or in a switch to another task, and of the wrong lists. The first wrong lists go to the standard error.

#include "../runtime/WaitingCalls.c"
#include "../runtime/Samples.c"
#include <stdio.h>
#include <stdlib.h>

enum { WAITING_LIMIT = 1 << 16, TASK_LIMIT = 100, SHOWN_LIMIT = 5 };
enum { SWITCH_DISTANCE = 1 << 20 };     // in bytes; only a switch to another task moves the stack pointer so far

static struct { int64_t stop_count, right, unknown, outside, wrong; } report;
// The return addresses on the stack of a task, which the calls put there and which nobody took away, and the stack pointer at the last stop of the task.
typedef struct {
    const char *const *last_stack;
    int64_t count;
    struct { const char *const *stack; const char *place; } calls[WAITING_LIMIT];
} TaskCalls;
static TaskCalls tasks[TASK_LIMIT], *waiting = tasks;
static int64_t task_count = 1;
static const char *last_instruction;
static SampledCalls expected;

// A task goes on with the stack pointer that it had. Any other place far away is the start of a new task. It can lie in the memory of a task that ended, so the
// last task comes first.
static void follow_switch(const char *const *stack) {
    if (!waiting->last_stack || labs((const char *)stack - (const char *)waiting->last_stack) < SWITCH_DISTANCE) return;
    int64_t index = task_count - 1;
    while (index >= 0 && tasks[index].last_stack != stack) index--;
    if (index < 0) index = task_count++;
    if (index == TASK_LIMIT) fail("the program has too many tasks");
    waiting = &tasks[index];
    waiting->last_stack = stack;
}

// Adds what the calls and the returns since the last stop did to the stack.
static void follow_calls(const char *instruction, const char *const *stack) {
    follow_switch(stack);
    while (waiting->count > 0 && stack > waiting->calls[waiting->count - 1].stack) waiting->count--;
    // A call puts the address behind itself on the stack.
    bool is_call = waiting->last_stack && stack == waiting->last_stack - 1 && *stack > last_instruction && *stack <= last_instruction + 15;
    if (is_call && waiting->count < WAITING_LIMIT) {
        waiting->calls[waiting->count].stack = stack;
        waiting->calls[waiting->count++].place = *stack;
    }
    last_instruction = instruction;
    waiting->last_stack = stack;
}

static void add_chain(const char *place) {
    Frame frame = read_frame(place - 1);
    if (!frame.chain) return;
    const unsigned char *chain = frame.chain;
    for (int64_t copy_count = read_packed_number(&chain); copy_count > 0; copy_count--) {
        int64_t slot = read_packed_number(&chain);
        add_sampled_call(&expected, slot, read_packed_number(&chain));
    }
    int64_t call = read_packed_number(&chain);
    if (call != 0) add_sampled_call(&expected, frame.slot, call);
}

static void show_list(const char *name, const SampledCalls *list) {
    fprintf(stderr, " %s has %ld calls:", name, (long)list->count);
    for (int64_t index = 0; index < list->count && index < 8; index++) fprintf(stderr, " %d/%d", list->calls[index].slot, list->calls[index].call);
}

static void check_sample(int number, siginfo_t *information, void *context) {
    (void)number, (void)information;
    const greg_t *registers = ((ucontext_t *)context)->uc_mcontext.gregs;
    const char *instruction = (const char *)registers[REG_RIP];
    const char *const *stack = (const char *const *)registers[REG_RSP];
    follow_calls(instruction, stack);
    report.stop_count++;
    if (is_switching) {
        report.outside++;
        return;
    }
    const char *place = instruction;
    enum SampledPart part;
    bool is_known = find_code_place(&place, &stack, &part) && list_sampled_calls(&calls, place, part != PART_CODE, stack);
    expected.count = 0;
    bool is_in_code = is_program_code(program, instruction);
    if (is_in_code) add_sampled_call(&expected, find_running_frame(instruction).slot, 0);
    int64_t code_count = is_in_code;
    for (int64_t index = waiting->count - 1; index >= 0; index--) {
        if (!is_program_code(program, waiting->calls[index].place)) continue;
        add_chain(waiting->calls[index].place);
        code_count++;
    }
    // After the end of the first task, the run is at its end, and the few instructions until the last sample still find the last call of the machine.
    if (code_count == 0 && (!is_known || waiting == tasks)) report.outside++;
    else if (!is_known) report.unknown++;
    else if (calls.count == expected.count && (calls.count > SAMPLED_CALL_LIMIT - LAST_SAMPLED_CALLS || !memcmp(calls.calls, expected.calls, calls.count * sizeof *calls.calls))) report.right++;
    else if (report.wrong++ < SHOWN_LIMIT) {
        fprintf(stderr, "wrong at the place %ld of the code, %s the code:", (long)(instruction - program->code), is_in_code ? "in" : "outside of");
        show_list("the sample", &calls);
        show_list("the run", &expected);
        fputc('\n', stderr);
    }
}

// The trap flag of the processor gives a signal after each instruction. The red zone below the stack pointer keeps its values.
static void start_steps(const Program *run_program) {
    program = run_program;
    entry_stack = NULL;
    make_c_entries();
    struct sigaction action = {.sa_sigaction = check_sample, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_RESTART};
    sigfillset(&action.sa_mask);
    if (sigaction(SIGTRAP, &action, NULL) < 0) fail("cannot handle the signal of a step");
    __asm__ volatile("subq $128, %%rsp\n\tpushfq\n\torq $0x100, (%%rsp)\n\tpopfq\n\taddq $128, %%rsp" ::: "cc", "memory");
}

static void end_steps(void) {
    __asm__ volatile("subq $128, %%rsp\n\tpushfq\n\tandq $~0x100, (%%rsp)\n\tpopfq\n\taddq $128, %%rsp" ::: "cc", "memory");
    FILE *file = fopen(getenv("STEP_REPORT"), "a");
    if (!file || fprintf(file, "%ld %ld %ld %ld %ld\n", (long)report.stop_count, (long)report.right, (long)report.unknown, (long)report.outside, (long)report.wrong) < 0 || fclose(file) != 0)
        fail("cannot write the report of the steps");
}

static void follow_steps(const Program *run_program, bool is_start) {
    if (is_start) start_steps(run_program);
    else if (program) end_steps();
}

int main(int argument_count, char **arguments) {
    if (argument_count != 3 || strcmp(arguments[1], "run-functions") != 0) fail("the arguments are run-functions and a code file");
    follow_runs(follow_steps);
    run_functions(arguments[2]);
    return 0;
}
