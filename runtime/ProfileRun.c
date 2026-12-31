// Runs one function again and again for its profile, each time in a new copy of this process, until there are enough samples or the time is over. So each run
// starts as the first one does, and a function of a few milliseconds has enough samples too.
//
// For a profile of the memory, the function runs one time with a sample for each `FIRST_MEMORY_STEP` bytes. When this gives too few samples, it runs a second time with a smaller step, or with a
// sample for each value, and only the second run counts. So no clock changes the answer, unless the time is over.
//
// For the values that stay alive, the function runs two times too, and there are no samples: the first run finds the moment with the most living bytes, and the second one ends there (`LiveValue.h`).
//
// The request and the answer are 64-bit numbers:
//   request: the header, then a slot and an offset for each entry, then the names of the types among them, as `runtime/TestRun.c` describes
//   answer: the header, then the calls that waited at the end of a run that did not come to its end (the count of them, and the slot and the place of each
//   one that `WaitingCalls` holds), then the text of the fault, as bytes that fill whole numbers, and then each list: its time, the count of its calls,
//   and the slot and the place of each call, the innermost call first. In a profile of the memory, bytes stand in place of its time. For the values that stay alive, no list follows but the most
//   living bytes, the bytes that the run took until then, the count of the words of the list, the calls that waited then, and the words

#include "Samples.h"
#include <errno.h>
#include <signal.h>
#include <stdio.h>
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
    int64_t kind;                       // an `enum ProfileKind`
} RequestHeader;

enum ProfileKind { TIME_PROFILE, MEMORY_PROFILE, LIVE_PROFILE };

typedef struct {
    int64_t outcome, signal;            // of the first run that did not come to its end, or `COMPLETE`; the time can be over only in the first run
    int64_t kind, first, second, text_size;     // its fault
    int64_t run_count, sample_count;
    int64_t processor_time, waiting_time;       // in ns, as the times after them
    int64_t part_times[PART_COUNT];
    int64_t unknown_amount;             // in ns, or in bytes as the next number
    int64_t taken_bytes;
    int64_t list_count;
} AnswerHeader;

enum { FAULT_TEXT_LIMIT = 1024 };       // a longer text of a fault loses its end
enum { FIRST_MEMORY_STEP = 1 << 16 };   // in bytes
enum { EXACT_BYTES = 4 << 20 };         // when a run takes at most so many bytes, each value is a sample
enum { RESULT_ROOM = 8 << 20 };         // a result lies on the stack of its caller first, and no stack is larger

// The copies share the samples and the fault with this process.
typedef struct { bool has_end, has_failed; int64_t kind, first, second, size; WaitingCalls calls; char bytes[FAULT_TEXT_LIMIT]; } SharedFault;

static RequestHeader header;
static Program program;

_Noreturn static void run_copy(SharedFault *shared, void *result, int64_t time_limit) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);   // the copy ends with the run process
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    mark_failure(&shared->has_failed);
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
    call_end_functions(true);
    shared->has_end = true;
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
    answer->unknown_amount = samples->unknown_amount;
    answer->taken_bytes = samples->taken_bytes;
    answer->list_count = samples->list_count;
    write_bytes(file, answer, sizeof *answer);
    int64_t numbers[WAITING_CALL_NUMBERS];
    write_bytes(file, numbers, get_call_numbers(&fault->calls, numbers) * sizeof *numbers);
    write_bytes(file, fault->bytes, (fault->size + 7) / 8 * 8);
    int64_t *words = allocate(2 * samples->list_count + 2 * samples->call_count, sizeof *words), count = 0;
    for (int64_t index = 0; index < samples->list_count; index++) {
        const SampledList *list = &samples->lists[index];
        words[count++] = list->amount;
        words[count++] = list->call_count;
        for (int64_t place = list->first_call; place < list->first_call + list->call_count; place++) {
            words[count++] = samples->calls[place].slot;
            words[count++] = samples->calls[place].call;
        }
    }
    write_bytes(file, words, count * sizeof *words);
}

// Runs the function in a new copy, and gives how the copy ended. A copy that a signal ended gives `CRASHED`, and `signal` gets its number.
static enum Outcome run_in_copy(int answer_file, SharedFault *fault, void *result, int64_t time_limit, int64_t *signal) {
    fault->has_end = false;
    pid_t process = make_copy();
    if (process == 0) {
        close(answer_file);
        run_copy(fault, result, time_limit);
    }
    int status;
    while (waitpid(process, &status, 0) < 0)
        if (errno != EINTR) fail("cannot wait for a run");
    if (WIFSIGNALED(status)) {
        *signal = WTERMSIG(status);
        return CRASHED;
    }
    if (fault->has_failed) fail("a copy could not run the function");
    if (fault->has_end) return WEXITSTATUS(status);
    // The status is that of a C function such as `exit`.
    if (!fault->kind) {
        fault->kind = FAULT_FILE;
        fault->size = snprintf(fault->bytes, FAULT_TEXT_LIMIT, "a C function ended the process of the run with the status %d", WEXITSTATUS(status));
    }
    return STOPPED;
}

static Samples *map_samples(void) { return map_memory(sizeof(Samples), PROT_READ | PROT_WRITE, MAP_SHARED | MAP_NORESERVE); }

// Runs the function for its memory, and gives the samples that count. The second run does the same as the first one, so the answer has the end of the first one.
static const Samples *run_for_memory(int answer_file, AnswerHeader *answer, SharedFault *fault, void *result) {
    Samples *samples = map_samples();
    prepare_memory_samples(samples, FIRST_MEMORY_STEP);
    const int64_t start = read_steady_time();
    answer->outcome = run_in_copy(answer_file, fault, result, header.time_limit, &answer->signal);
    answer->run_count = 1;
    const int64_t rest = header.time_limit - (read_steady_time() - start) / 1000;
    if (samples->sample_count >= header.sample_count || answer->outcome == TIME_OVER || answer->outcome == CRASHED || rest <= 0) return samples;
    Samples *more_samples = map_samples();
    prepare_memory_samples(more_samples, samples->taken_bytes <= EXACT_BYTES ? 1 : samples->taken_bytes / header.sample_count);
    const SharedFault first_fault = *fault;
    int64_t signal;
    const enum Outcome outcome = run_in_copy(answer_file, fault, result, rest, &signal);
    *fault = first_fault;
    return outcome == answer->outcome ? more_samples : samples;
}

static LiveReport *live_report;
static Samples *live_samples;           // for the taken bytes of the first run
static bool makes_live_list;

static void follow_live_run(const Program *run_program, bool is_start) {
    static bool is_watched;
    if (is_start) start_live_watch(run_program->table, live_report, makes_live_list);
    else if (is_watched) live_samples->taken_bytes = end_live_watch(run_program->table);
    is_watched = is_start;
}

// Runs the function for the values that stay alive, and writes the answer. The second run needs a longer time than the first one, because it also makes the list, and because no run needs the same time
// again. When a run takes other values each time, the second one can end before the moment, and then there is no list.
static void run_for_live_values(int answer_file, AnswerHeader *answer, SharedFault *fault, void *result) {
    live_report = map_memory(sizeof *live_report, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_NORESERVE);
    live_samples = map_samples();
    follow_runs(follow_live_run);
    answer->outcome = run_in_copy(answer_file, fault, result, header.time_limit, &answer->signal);
    answer->run_count = 1;
    const SharedFault first_fault = *fault;
    const int64_t taken_bytes = live_samples->taken_bytes;
    if (live_report->living_bytes > 0) {
        int64_t signal;
        makes_live_list = true;
        run_in_copy(answer_file, fault, result, 2 * header.time_limit, &signal);
    }
    live_samples->taken_bytes = taken_bytes;
    write_answer(answer_file, answer, &first_fault, live_samples);
    write_bytes(answer_file, (int64_t[]){live_report->living_bytes, live_report->moment_bytes, live_report->word_count}, 3 * sizeof(int64_t));
    int64_t numbers[WAITING_CALL_NUMBERS];
    write_bytes(answer_file, numbers, get_call_numbers(&live_report->calls, numbers) * sizeof *numbers);
    write_bytes(answer_file, live_report->words, live_report->word_count * sizeof *live_report->words);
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
    SharedFault *fault = map_memory(sizeof *fault, PROT_READ | PROT_WRITE, MAP_SHARED);
    void *result = map_memory(RESULT_ROOM, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    AnswerHeader answer = {.outcome = COMPLETE};
    if (header.kind == LIVE_PROFILE) {
        run_for_live_values(answer_file, &answer, fault, result);
        return;
    }
    if (header.kind == MEMORY_PROFILE) {
        const Samples *samples = run_for_memory(answer_file, &answer, fault, result);
        write_answer(answer_file, &answer, fault, samples);
        return;
    }
    Samples *samples = map_samples();
    prepare_samples(samples);
    int64_t start = read_steady_time(), rest = header.time_limit;
    while (rest > 0 && answer.outcome != CRASHED && (answer.run_count == 0 || samples->sample_count < header.sample_count)) {
        SharedFault first_fault = *fault;
        const enum Outcome outcome = run_in_copy(answer_file, fault, result, rest, &answer.signal);
        answer.run_count++;
        // A later run that stops has the fault of the first one, or none when the time was over.
        if (answer.outcome != COMPLETE) *fault = first_fault;
        else if (outcome != TIME_OVER || answer.run_count == 1) answer.outcome = outcome;
        // The function came to its end before, so here only the rest of the time was too short, and this is no end of the function.
        int64_t used = samples->processor_time / 1000, passed = (read_steady_time() - start) / 1000;
        rest = header.time_limit - (used > passed ? used : passed);
    }
    write_answer(answer_file, &answer, fault, samples);
}
