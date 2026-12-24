// Runs one function again and again for its profile, each time in a new copy of this process, until there are enough samples or the time is over. So each run
// starts as the first one does, and a function of a few milliseconds has enough samples too.
//
// The request and the answer are 64-bit numbers:
//   request: the header, then a slot and an offset for each entry, then the names of the types among them, as `runtime/TestRun.c` describes
//   answer: the header, then the calls that waited at the end of a run that did not come to its end (the count of them, and the slot and the place of each
//   one that `WaitingCalls` holds), then the text of the fault, as bytes that fill whole numbers, and then each list: its time, the count of its calls,
//   and the slot and the place of each call, the innermost call first

#include "Samples.h"
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/wait.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, entry_count;
    int64_t slot, caller_offset;        // the function, and the code that calls a function without arguments with its type of result
    int64_t time_limit;                 // in microseconds, of processor time for the runs, and of time until the last run starts
    int64_t sample_count;               // no more run starts after so many samples
    int64_t has_test_clock;             // whether the function is a test that declares no effect outside of the program
} RequestHeader;

typedef struct {
    int64_t outcome, signal;            // of the first run that did not come to its end, or `COMPLETE`; the time can be over only in the first run
    int64_t kind, first, second, text_size;     // its fault
    int64_t run_count, sample_count;
    int64_t processor_time, waiting_time;       // in ns, as the times after them
    int64_t part_times[PART_COUNT], unknown_time;
    int64_t list_count;
} AnswerHeader;

enum { FAULT_TEXT_LIMIT = 1024 };       // a longer text of a fault loses its end
enum { RESULT_ROOM = 8 << 20 };         // a result lies on the stack of its caller first, and no stack is larger

// The copies share the samples and the fault with this process.
typedef struct { int64_t kind, first, second, size; WaitingCalls calls; char bytes[FAULT_TEXT_LIMIT]; } SharedFault;

static RequestHeader header;
static Program program;

_Noreturn static void run_copy(SharedFault *shared, void *result, int64_t time_limit) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    use_test_clock(header.has_test_clock);
    enum Outcome outcome = call_function(&program, header.caller_offset, header.slot, result, NULL, time_limit);
    const Fault *fault = get_fault();
    if (outcome == STOPPED || outcome == STACK_FULL) shared->calls = fault->calls;
    if (outcome == STOPPED) {
        shared->kind = fault->kind;
        shared->first = fault->first;
        shared->second = fault->second;
        shared->size = fault->size < FAULT_TEXT_LIMIT ? fault->size : FAULT_TEXT_LIMIT;
        memcpy(shared->bytes, fault->text, shared->size);
    }
    _exit(outcome);
}

static void write_answer(int file, AnswerHeader *answer, const SharedFault *fault, const Samples *samples) {
    answer->kind = fault->kind;
    answer->first = fault->first;
    answer->second = fault->second;
    answer->text_size = fault->size;
    answer->sample_count = samples->sample_count;
    answer->processor_time = samples->processor_time;
    answer->waiting_time = samples->waiting_time;
    memcpy(answer->part_times, samples->part_times, sizeof answer->part_times);
    answer->unknown_time = samples->unknown_time;
    answer->list_count = samples->list_count;
    write_bytes(file, answer, sizeof *answer);
    int64_t numbers[WAITING_CALL_NUMBERS];
    write_bytes(file, numbers, get_call_numbers(&fault->calls, numbers) * sizeof *numbers);
    write_bytes(file, fault->bytes, (fault->size + 7) / 8 * 8);
    int64_t *words = allocate(2 * samples->list_count + 2 * samples->call_count, sizeof *words), count = 0;
    for (int64_t index = 0; index < samples->list_count; index++) {
        const SampledList *list = &samples->lists[index];
        words[count++] = list->time;
        words[count++] = list->call_count;
        for (int64_t place = list->first_call; place < list->first_call + list->call_count; place++) {
            words[count++] = samples->calls[place].slot;
            words[count++] = samples->calls[place].call;
        }
    }
    write_bytes(file, words, count * sizeof *words);
}

void run_profile(const char *code_path, const char *agent_folder) {
    signal(SIGCHLD, SIG_DFL);           // without this, `waitpid` finds no copy when the parent process ignores the signal
    read_request(&header, sizeof header);
    if (header.time_limit < 1) fail("the request has no limit");
    program = open_program(code_path, header.slot_count);
    enter_agent_folder(agent_folder);
    read_entries(&program, STDIN_FILENO, header.entry_count);
    read_names(&program, STDIN_FILENO);
    empty_file(STDIN_FILENO);
    int answer_file = take_answer_file();
    if (header.slot < 1 || header.slot > program.slot_count || !program.table[header.slot]) fail("the function has no code");
    prepare_calls(MEMORY_LIMIT);
    allow_made_types();
    Samples *samples = map_memory(sizeof *samples, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_NORESERVE);
    SharedFault *fault = map_memory(sizeof *fault, PROT_READ | PROT_WRITE, MAP_SHARED);
    void *result = map_memory(RESULT_ROOM, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    prepare_samples(samples);
    AnswerHeader answer = {.outcome = COMPLETE};
    int64_t start = read_steady_time(), rest = header.time_limit;
    while (rest > 0 && answer.outcome != CRASHED && (answer.run_count == 0 || samples->sample_count < header.sample_count)) {
        SharedFault first_fault = *fault;
        pid_t process = fork();
        if (process < 0) fail("cannot make a copy of the process");
        if (process == 0) {
            close(answer_file);
            run_copy(fault, result, rest);
        }
        int status;
        while (waitpid(process, &status, 0) < 0)
            if (errno != EINTR) fail("cannot wait for a run");
        if (!WIFSIGNALED(status) && WEXITSTATUS(status) >= CRASHED) fail("a copy could not run the function");
        answer.run_count++;
        // A later run that stops has the fault of the first one, or none when the time was over.
        if (answer.outcome != COMPLETE) *fault = first_fault;
        else if (WIFSIGNALED(status)) {
            answer.outcome = CRASHED;
            answer.signal = WTERMSIG(status);
        } else if (WEXITSTATUS(status) != TIME_OVER || answer.run_count == 1) answer.outcome = WEXITSTATUS(status);
        // The function came to its end before, so here only the rest of the time was too short, and this is no end of the function.
        int64_t used = samples->processor_time / 1000, passed = (read_steady_time() - start) / 1000;
        rest = header.time_limit - (used > passed ? used : passed);
    }
    write_answer(answer_file, &answer, fault, samples);
}
