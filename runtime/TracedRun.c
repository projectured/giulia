// Finds the first call that gives another result than in a program where the test passed. It runs the test in both programs side by side.
//
// Only a changed function can make a difference. So each run stops at the start and at the end of the calls of these functions, and
// `Comparison.c` compares the memory there. A call that waits gives way to another task, which sees what the call did until then. So each run
// also stops there. The code of `compiler/LlvmText.gl` for traced runs tells the machine about each call and each
// place that it writes. The first pass uses this code only in the calls of changed functions, and the normal code around them. The second
// pass uses it for each function that has it. It stops at the call that the first pass found, and describes the calls that are open there.
// A function that can not matter for the report has only normal code.
//
// The request and the answer are 64-bit numbers and texts. A text is the number of its bytes and then the bytes. The request:
//   the header
//   for each program: the number of slots, with the slot, the offsets of the normal code and of the traced code (-1 for code that is not
//     needed), and whether it changed; a slot of a type has only normal code, its description;
//     the number of types, with the number, the name, the kind, the type of the elements, and the fields;
//     the number of functions with traced code, with the slot, the type of the result, and the arguments as the fields of a struct;
//     the number of the names of the types and of the fields, with the place and the text of each one, as `set_name` takes them
// Fields are their number, and then a name and a type for each. With one program, the report has no difference.
//
// The answer:
//   1 when a call differs, 2 when the runs differ and no changed function did it, 3 when the process of the test ended before the report, or 0
//   why the last run of the new program ended before its result: the kind of the fault, its two numbers, and its text, or 0, 0, 0 and ""
//   three texts: the place that differs, and the old and the new value there. A value is "" when its run ended there at a broken
//     condition, whose reason the server writes.
//   three lists of calls: the call that differs and those that wait for it; the calls that were open when the run ended; the last calls
//     of the test itself, when no call in the test differs. A list is the number of all its calls, the number of those that follow, and
//     for each the slot, the number of the expression that it computes, its arguments, and its result
//   what the last run of the new program printed: the bytes of the whole text, its start, and its end

#undef _FORTIFY_SOURCE                 // its check of `longjmp` does not know that a process can have more than one stack
#include "TracedRun.h"
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/time.h>
#include <ucontext.h>
#include <unistd.h>

typedef struct {
    int64_t slot_count, program_count;
    int64_t caller_offset;              // the code that calls a function without arguments that gives a Bool
    int64_t test;                       // its slot
    // In microseconds of processor time. The new program also gets `SLOWNESS` times as much as the old one used, because it can have more to do.
    int64_t old_time_limit, new_time_limit;
    int64_t has_no_result;              // whether the new program gave no result in a normal run
    int64_t can_print;                  // whether the test can print, so that the new program runs to its end for the text
    int64_t has_outside_effect[2];      // whether the test declares an effect outside of the program in each program, and so has the clocks of the system
} RequestHeader;

enum Difference { NO_DIFFERENCE, CALL_DIFFERS, RUN_DIFFERS, PROCESS_ENDED };

enum { CALL_LIMIT = 10, FIRST_CALL_ROOM = 400, CALL_ROOM = 100, TICK = 10000, SLOWNESS = 20, LAST_TICKS = 10 };      // a tick is in microseconds

// Some calls for the report. `total_count` also counts those that have no place here.
typedef struct {
    int64_t total_count, count;
    struct { int64_t slot, node; Description arguments, result; } calls[CALL_LIMIT];
} CallList;

// A call that is open in both runs, after the same arguments and the same memory.
typedef struct {
    Call *old_call, *new_call;
} CallPair;

// The memory of one run is as large as in a normal run. The code for traced runs uses more of the stack.
static const size_t MEMORY_SIZE = MEMORY_LIMIT, STACK_SIZE = 64 << 20, STACK_LIMIT_SIZE = 4096, SIGNAL_STACK_SIZE = 64 << 10;
static const size_t WRITES_SIZE = (size_t)16 << 30;         // only the pages that a run writes use memory
// How much more memory than the old run the new one can use, when it gave no result in a normal run.
static const size_t MORE_MEMORY = 256 << 20;
static const unsigned END_LIMIT = 120;  // in seconds; a C function that waits uses no processor time

static RequestHeader header;
static SideInput inputs[2];
static Program program;
static int answer_file;                 // the number of the file of the answer
static LARGE_TABLE(sides) Side sides[2];   // the run of the old program and that of the new one
static jmp_buf main_place;              // where the process goes on when a run stops
static Side *volatile current;          // the run that has the processor, or NULL
static volatile bool is_new_run_over_time;      // the run of the new program did not end in its time
static bool is_call_endless;            // it was in the call that the pass found

static CallPair *open_calls;
static int64_t open_call_count, open_call_room;

// A changed call that gave something else to another changed call, which then gave way with the same memory. Only the end of the other one, `receiver`, says
// whether the difference has an effect. `number` is 0 when there is no such call.
static struct {
    int64_t number;
    const Call *receiver;
} open_difference;

static LARGE_TABLE(new_value) Description place, old_value, new_value;
static LARGE_TABLE(difference_calls) CallList difference_calls, fault_calls;

// The calls of the test itself, when its run is alone. The call number `n` from 0 on has the place `n % CALL_LIMIT`.
static LARGE_TABLE(last_calls) CallList last_calls;
static Call no_call;                    // a run that awaits this call stops only at its own end
static bool is_alone;
static LARGE_TABLE(output) KeptOutput output, error_output; // what the run of the new program printed, and its text for `stderr`

// ------------------------------------------------------------------------------------------------------------------------ the runs

static void leave_side(Side *side, enum Event event, Call *call) {
    side->event = event;
    side->call = call;
    side->entry_stack = entry_stack;
    if (!_setjmp(side->place)) _longjmp(main_place, 1);
}

static Side *get_side(char **table) { return ((SideMachine *)table[0])->side; }

static void add_last_call(const Side *side, const Call *call) {
    int64_t index = last_calls.total_count++ % CALL_LIMIT;
    if (last_calls.count < CALL_LIMIT) last_calls.count++;
    last_calls.calls[index].slot = call->slot;
    last_calls.calls[index].node = call->caller->node;
    last_calls.calls[index].result.count = 0;
    describe_arguments(&last_calls.calls[index].arguments, side->input, call, CALL_ROOM);
}

static bool is_last_call(const Side *side, const Call *call) {
    return is_alone && side->tasks.current == &side->tasks.first_record && call->caller && !call->caller->caller;
}

static char **start_call(char **table, Call *call, int64_t slot, const char *arguments, const char *result) {
    Side *side = get_side(table);
    TaskRecord *record = side->tasks.current;
    *call = (Call){record->call, slot, 0, arguments, result, 0};
    record->call = call;
    if (is_last_call(side, call)) add_last_call(side, call);
    if (!side->input->is_changed[slot]) return table;
    call->number = ++side->call_count;
    if (!side->awaited) leave_side(side, EVENT_START, call);
    if (table == side->inner.table) return table;
    // The inner machine has words of its own. A throw finds only the handlers of the changed call.
    TaskWords words;
    save_task_words(&side->outer_machine.machine, &words);
    words.handler = NULL;
    load_task_words(&side->inner_machine.machine, &words);
    return side->inner.table;
}

static void end_call(char **table, Call *call) {
    Side *side = get_side(table);
    if (side->awaited ? side->awaited == call : call->number > 0) leave_side(side, EVENT_END, call);
    if (is_last_call(side, call)) describe_value(&last_calls.calls[(last_calls.total_count - 1) % CALL_LIMIT].result, side->input,
                                                 side->input->signatures[call->slot].result, call->result);
    side->tasks.current->call = call->caller;
}

static Call *find_changed_call(Call *call) {
    while (call && call->number == 0) call = call->caller;
    return call;
}

// Continues another task. Each task in a changed call has words in both machines, and those of the outer one wait here.
static void switch_side_task(char **table, TaskRecord *next) {
    Side *side = get_side(table);
    if (table == side->inner.table && side->awaited != &no_call) {
        side->next_task = next->task;
        leave_side(side, EVENT_WAIT, side->awaited ? side->awaited : find_changed_call(side->tasks.current->call));
        side->next_task = NULL;
    }
    TaskWords words;
    save_task_words(&side->outer_machine.machine, &words);
    switch_task(table, next);
    if (table == side->inner.table) load_task_words(&side->outer_machine.machine, &words);
}

static void ignore_write(char **table, char *object, int64_t index, int64_t type) { (void)table, (void)object, (void)index, (void)type; }

static void note_write(char **table, char *object, int64_t index, int64_t type) {
    SideMachine *machine = (SideMachine *)table[0];
    Side *side = machine->side;
    if (object >= side->young && object < machine->machine.end) return;
    Write write = {object, index, type};
    int64_t *recent = &side->recent[((uintptr_t)object / 8 + index) % RECENT_COUNT];
    if (*recent < side->write_count && memcmp(&side->writes[*recent], &write, sizeof write) == 0) return;
    if (side->write_count == (int64_t)(WRITES_SIZE / sizeof write)) fail("the run changed too many places");
    *recent = side->write_count;
    side->writes[side->write_count++] = write;
}

static void set_fault_text(Side *side, const char *text, int64_t size) {
    if (size > FAULT_LIMIT - 1) size = FAULT_LIMIT - 1;
    memcpy(side->fault, text, size);
    side->fault[size] = 0;
}

// Ends a run that gives no result. It does not go on.
static void leave_run(void) {
    Side *side = current;
    const Fault *fault = get_fault();
    side->fault_numbers[0] = fault->kind;
    side->fault_numbers[1] = fault->first;
    side->fault_numbers[2] = fault->second;
    set_fault_text(side, fault->text, fault->size);
    leave_side(side, EVENT_FAULT, NULL);
}

// Whether the fault of a side names a method: a broken condition, a broken declaration, or that of a computed constant. The server writes the reason of such a fault.
static bool has_fault_method(const Side *side) {
    int64_t kind = side->fault_numbers[0];
    return kind == FAULT_REQUIRES || kind == FAULT_PROVIDES || kind == FAULT_MAINTAINS || kind == FAULT_DECLARES || kind == FAULT_CONSTANT;
}

static bool is_in_time(const Side *side) {
    if (side->tick_limit) return side->tick_count < side->tick_limit;
    if (side == &sides[0]) return side->tick_count * TICK < header.old_time_limit;
    return side->tick_count * TICK < header.new_time_limit + SLOWNESS * TICK * sides[0].tick_count;
}

static void stop_side(int number, siginfo_t *information, void *context) {
    (void)context;
    Side *side = current;
    if (number == SIGPROF) {
        if (!side) return;
        side->tick_count++;
        if (is_in_time(side)) return;
        is_new_run_over_time = side == &sides[1];
    } else if (!side) {
        signal(number, SIG_DFL);        // a fault of this program; it happens again and ends the process
        return;
    }
    const char *address = information->si_addr, *page = side->tasks.current->stack.page;
    bool is_stack = number == SIGSEGV && address >= page && address < page + STACK_LIMIT_SIZE;
    const char *text = number == SIGPROF ? "the run did not end in its time" : is_stack ? "the stack is full" : strsignal(number);
    if (is_stack) side->fault_numbers[0] = FAULT_STACK;
    int64_t constant = number == SIGSEGV && !is_stack ? find_constant_slot(&side->constant_values, address) : 0;
    if (constant) {
        side->fault_numbers[0] = FAULT_CONSTANT;
        side->fault_numbers[1] = constant + CONSTANT_IS_WRITTEN * CONDITION_PLACE_UNIT;
        text = "";
    }
    set_fault_text(side, text, strlen(text));
    leave_side(side, EVENT_FAULT, NULL);
}

static void enter_test(void) {
    Side *side = current;
    ((SignatureCode *)get_code(&program, header.caller_offset))(side->outer.table, side->outer.table[header.test], &side->result, NULL);
    leave_side(side, EVENT_COMPLETE, NULL);
}

static void keep_run_output(const char *bytes, int64_t size) { keep_output(&output, bytes, size); }
static void keep_run_error_output(const char *bytes, int64_t size) { keep_output(&error_output, bytes, size); }

static size_t get_used_size(const Machine *machine) { return machine->next - machine->region; }

// A program with a fault can take memory without end. The old run, which did the same until now, shows how much is normal.
static void limit_memory(const Side *old_side, Side *new_side) {
    size_t limit = MORE_MEMORY + SLOWNESS * (get_used_size(&old_side->outer_machine.machine) + get_used_size(&old_side->inner_machine.machine));
    Machine *machines[] = {&new_side->outer_machine.machine, &new_side->inner_machine.machine};
    for (int index = 0; index < 2; index++) {
        size_t size = limit > get_used_size(machines[index]) ? limit : get_used_size(machines[index]);
        machines[index]->end = machines[index]->region + (size < MEMORY_SIZE ? size : MEMORY_SIZE);
    }
}

// Lets a run go on until the next event, or until one call ends or gives way.
static void continue_run(Side *side, Call *awaited) {
    if (side->event == EVENT_FAULT || side->event == EVENT_COMPLETE) return;
    if (side == &sides[1] && header.has_no_result && !is_alone) limit_memory(&sides[0], side);
    side->awaited = awaited;
    current = side;
    set_stack(&side->tasks.current->stack, side->entry_stack);
    if (!_setjmp(main_place)) {
        if (side->has_started) _longjmp(side->place, 1);
        side->has_started = true;
        ucontext_t start;
        getcontext(&start);
        start.uc_stack = (stack_t){.ss_sp = side->stack + STACK_LIMIT_SIZE, .ss_size = STACK_SIZE};
        start.uc_link = NULL;
        makecontext(&start, enter_test, 0);
        setcontext(&start);
    }
    current = NULL;
}

// A function without the first kind of code gets the second one.
static void fill_table(Program *table, const int64_t *offsets, const int64_t *other_offsets) {
    table->missing_entry = (char *)stop_unknown_function;
    for (int64_t slot = 1; slot <= header.slot_count; slot++) {
        int64_t offset = offsets[slot] >= 0 ? offsets[slot] : other_offsets[slot];
        table->table[slot] = offset >= 0 ? (char *)get_code(&program, offset) : (char *)stop_unknown_function;
    }
}

// A value of a traced run lies in one of the two regions of its side. A constant text lies in neither, and its block of code does not change.
static void note_side_c_address(char **table, char *value) {
    const Side *side = get_side(table);
    const Machine *machines[] = {&side->outer_machine.machine, &side->inner_machine.machine};
    for (int index = 0; index < 2; index++)
        if (value >= machines[index]->region && value < machines[index]->next) set_c_address_bit(value);
}

// The values of a traced run lie in both regions of its side.
static int64_t count_side_memory(char **table) {
    const Side *side = get_side(table);
    return get_used_size(&side->outer_machine.machine) + get_used_size(&side->inner_machine.machine) - side->touched_values.uncounted;
}

static void make_side_machine(SideMachine *side_machine, Side *side, Program *table, void (*note)(char **, char *, int64_t, int64_t)) {
    Machine machine = make_machine(REGION_SIZE, leave_run);
    machine.end = machine.region + MEMORY_SIZE;
    machine.note_c_address = note_side_c_address;
    machine.count_memory = count_side_memory;
    machine.grow = move_array;          // an array in two regions must ask for the same memory in both runs
    machine.start_call = start_call;
    machine.end_call = end_call;
    machine.note_write = note;
    machine.names = table->names;
    machine.name_count = table->slot_count;
    machine.missing_entry = table->missing_entry;
    machine.field_names = table->field_names;
    machine.scoped_values = &side->scoped_values;
    machine.touched_values = &side->touched_values;
    machine.constant_values = &side->constant_values;
    map_constants(&machine, table->table, table == &side->inner);
    if (side == &sides[1]) {
        machine.take_output = keep_run_output;
        machine.take_error_output = keep_run_error_output;
    }
    machine.tasks = &side->tasks;
    machine.switch_task = switch_side_task;
    *side_machine = (SideMachine){machine, side};
    table->table[0] = (char *)side_machine;
}

// The run has the whole stack, so no function of the machine asks for the reserve. The function of a task is no changed call until one starts, so each
// task starts with the outer table.
static void start_side_tasks(Side *side) {
    Machine machine = {.scoped_values = &side->scoped_values, .touched_values = &side->touched_values, .tasks = &side->tasks};
    side->tasks.table = side->outer.table;
    close_test_folder(&side->tasks);
    use_test_clock(!header.has_outside_effect[side - sides]);
    start_tasks(&machine, &(CallStack){.page = side->stack, .end = side->stack + STACK_LIMIT_SIZE + STACK_SIZE});
}

// Gives a run new memory. Its calls of functions that did not change use the normal code, or the traced code too.
static void prepare_side(Side *side, const SideInput *input, bool is_all_traced) {
    bool is_first = !side->stack;
    if (is_first) {
        side->outer = copy_program(&input->program);
        side->inner = copy_program(&input->program);
        side->stack = map_memory(STACK_LIMIT_SIZE + STACK_SIZE, PROT_NONE, MAP_PRIVATE | MAP_NORESERVE);
        if (mprotect(side->stack + STACK_LIMIT_SIZE, STACK_SIZE, PROT_READ | PROT_WRITE) < 0) fail("cannot make a stack");
        side->partners = map_memory(REGION_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
        side->writes = map_memory(WRITES_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
        side->constant_values.places = map_memory(MEMORY_LIMIT, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    }
    leave_scopes(&side->scoped_values, NULL);
    clear_constants(&side->constant_values);
    start_side_tasks(side);             // it writes into the tasks of the run before
    if (!is_first) {
        madvise(side->partners, REGION_SIZE, MADV_DONTNEED);
        munmap(side->outer_machine.machine.region, REGION_SIZE);
        munmap(side->inner_machine.machine.region, REGION_SIZE);
    }
    if (side == &sides[1]) {
        SERVER_PROGRAMS.take_outputs(&side->outer_machine.machine);        // the end of the run before
        output.size = error_output.size = 0;
    }
    side->input = input;
    fill_table(&side->inner, input->traced_offsets, input->normal_offsets);
    if (is_all_traced) fill_table(&side->outer, input->traced_offsets, input->normal_offsets);
    else fill_table(&side->outer, input->normal_offsets, input->traced_offsets);
    make_side_machine(&side->outer_machine, side, &side->outer, ignore_write);
    make_side_machine(&side->inner_machine, side, &side->inner, note_write);
    // An object of a constant has a partner, as one of a changed call has, because one run can compute the constant before the other one.
    side->constant_values.memory = side->constant_values.end = side->constant_values.next = side->inner_machine.machine.region + MEMORY_SIZE;
    side->constant_values.size = CONSTANT_SIZE;
    side->constant_values.place_size = MEMORY_LIMIT;    // two regions, and 4 bytes for each 8
    side->constant_values.regions[0] = &side->outer_machine.machine;
    side->constant_values.regions[1] = &side->inner_machine.machine;
    side->young = side->inner_machine.machine.region;
    side->write_count = side->call_count = side->tick_count = side->tick_limit = 0;
    side->call = side->awaited = NULL;
    side->next_task = NULL;
    side->entry_stack = NULL;
    side->event = EVENT_END;
    side->has_started = false;
    side->fault[0] = 0;
    side->fault_numbers[0] = side->fault_numbers[1] = side->fault_numbers[2] = 0;
}

static void prepare_signals(void) {
    stack_t signal_stack = {.ss_sp = map_memory(SIGNAL_STACK_SIZE, PROT_READ | PROT_WRITE, MAP_PRIVATE), .ss_size = SIGNAL_STACK_SIZE};
    // The handler does not return, so the process must not block the signal.
    struct sigaction action = {.sa_sigaction = stop_side, .sa_flags = SA_SIGINFO | SA_ONSTACK | SA_NODEFER | SA_RESTART};
    static const int SIGNALS[] = {SIGSEGV, SIGBUS, SIGILL, SIGFPE, SIGABRT, SIGPROF};
    sigset_t signals;
    sigemptyset(&signals);
    if (sigaltstack(&signal_stack, NULL) < 0) fail("cannot handle the signals");
    for (size_t index = 0; index < sizeof SIGNALS / sizeof *SIGNALS; index++) {
        if (sigaction(SIGNALS[index], &action, NULL) < 0) fail("cannot handle the signals");
        sigaddset(&signals, SIGNALS[index]);
    }
    sigprocmask(SIG_UNBLOCK, &signals, NULL);
    struct itimerval ticks = {{0, TICK}, {0, TICK}};
    if (setitimer(ITIMER_PROF, &ticks, NULL) < 0) fail("cannot set the time limit");
    alarm(END_LIMIT);
}

// ---------------------------------------------------------------------------------------------------------------------- the report

// Lists a call and those that wait for it, the innermost one first. A call of `select f(T)` that waits for the method that it selected is the
// same call of the program, so the list has only the call of the method.
static void list_calls(const Side *side, const Call *call, CallList *list) {
    *list = (CallList){0};
    for (const Call *inner = NULL; call; inner = call, call = call->caller) {
        if (inner && call->node == SELECTION_NODE) continue;
        list->total_count++;
        if (list->count == CALL_LIMIT) continue;
        list->calls[list->count].slot = call->slot;
        list->calls[list->count].node = call->node;
        describe_arguments(&list->calls[list->count].arguments, side->input, call, list->count == 0 ? FIRST_CALL_ROOM : CALL_ROOM);
        list->count++;
    }
}

// The task whose calls the report lists at the end of a run without a result. When each task waits, the run ended in the last one that began to wait, but
// the wait of the first task is the one that holds the test. A task has no call before its function starts and after it ended, and then the list has the calls
// of the test too.
static const TaskRecord *get_fault_task(const Side *side) {
    return side->fault_numbers[0] == FAULT_WAIT || !side->tasks.current->call ? &side->tasks.first_record : side->tasks.current;
}

static void describe_end(const Side *side, const Call *call, Description *description) {
    static const char WAIT_TEXT[] = "the call gives way to another task", THROW_TEXT[] = "the call ended with an exception";
    *description = (Description){0};
    if (side->event == EVENT_FAULT) {
        // The text of a thrown tuple starts with the name of its type.
        const char *text = side->fault + (side->fault_numbers[0] == FAULT_THROWN ? side->fault_numbers[1] / CONDITION_PLACE_UNIT : 0);
        if (!has_fault_method(side)) add_bytes(description, text, strlen(text));
    } else if (side->event == EVENT_WAIT) add_bytes(description, WAIT_TEXT, strlen(WAIT_TEXT));
    else if (side->event == EVENT_COMPLETE) add_bytes(description, THROW_TEXT, strlen(THROW_TEXT));
    else describe_value(description, side->input, side->input->signatures[call->slot].result, call->result);
}

// Whether both runs stand at the end of a call, or at a place where it gives way.
static bool is_same_stop(const Side *old_side, const Side *new_side) {
    return old_side->event == new_side->event && (old_side->event == EVENT_END || old_side->event == EVENT_WAIT);
}

static bool compare_stop(Side *old_side, Side *new_side) {
    return old_side->event == EVENT_END ? compare_results(old_side, new_side) : compare_waits(old_side, new_side);
}

// Describes what the innermost common call gave in both runs, which stand at its end or where it gives way.
static void describe_call(const Side *old_side, const Side *new_side, CallPair pair) {
    if (is_same_stop(old_side, new_side)) {
        describe_difference(old_side, &place, &old_value, &new_value);
        return;
    }
    place = (Description){0};
    describe_end(old_side, pair.old_call, &old_value);
    describe_end(new_side, pair.new_call, &new_value);
}

// The place of the pair with a call of the old run in the list, or -1. The calls of one task end in the order of the list, but those of another task can end
// between them.
static int64_t find_open_call(const Call *old_call) {
    int64_t index = open_call_count - 1;
    while (index >= 0 && open_calls[index].old_call != old_call) index--;
    return index;
}

// Both runs stand at the end of the call and gave the same, or the report does not compare the calls in it any more.
static void remove_open_call(int64_t index) {
    if (open_difference.receiver == open_calls[index].new_call) open_difference.number = 0;
    memmove(&open_calls[index], &open_calls[index + 1], (size_t)(--open_call_count - index) * sizeof *open_calls);
}

static bool is_open_in(const Call *call, const TaskRecord *record) {
    const Call *open = record->call;
    while (open && open != call) open = open->caller;
    return open;
}

// The innermost call that is open in both runs in the task that runs, or -1. `ended` is a call of the old run that is no longer in the list, or NULL.
static int64_t find_common_call(const Side *old_side, const Side *new_side, const Call *ended) {
    for (Call *call = find_changed_call(old_side->tasks.current->call); call; call = find_changed_call(call->caller)) {
        int64_t index = call == ended ? -1 : find_open_call(call);
        if (index >= 0 && is_open_in(open_calls[index].new_call, new_side->tasks.current)) return index;
    }
    return -1;
}

// Lets a run go on until a call ends or gives way, when it does not stand there.
static void continue_to_stop(Side *side, Call *call) {
    if ((side->event != EVENT_END && side->event != EVENT_WAIT) || side->call != call) continue_run(side, call);
}

// The calls in `call` that did not end have no partner in the other run, so the run does not stop for them any more.
static void forget_inner_calls(const Side *side, const Call *call) {
    for (Call *inner = side->tasks.current->call; inner != call; inner = inner->caller) inner->number = 0;
}

// The runs do not do the same any more in the innermost common call. Both go on until it ends or gives way. When it gives the same there, the
// difference had no effect. When not, the calls around it are compared in the same way. But when it gave way, another task sees the difference.
// Gives the number of the first call that gave something else, or 0, or -1 when no common call is open. `number` is the call that the report
// describes, or 0.
static int64_t find_first_difference(Side *old_side, Side *new_side, int64_t number) {
    int64_t found = 0, index = find_common_call(old_side, new_side, NULL);
    if (index < 0) return -1;
    while (index >= 0) {
        CallPair pair = open_calls[index];
        continue_to_stop(old_side, pair.old_call);
        continue_to_stop(new_side, pair.new_call);
        bool is_wait = old_side->event == EVENT_WAIT || new_side->event == EVENT_WAIT;
        if (is_same_stop(old_side, new_side) && compare_stop(old_side, new_side)) {
            forget_inner_calls(old_side, pair.old_call);
            forget_inner_calls(new_side, pair.new_call);
            if (!is_wait) remove_open_call(index);
            else if (found && !open_difference.number) {
                open_difference.number = found;
                open_difference.receiver = pair.new_call;
            }
            return 0;
        }
        if (!found) {
            found = pair.new_call->number;
            is_call_endless = new_side->event == EVENT_FAULT && is_new_run_over_time;
            if (found == number) describe_call(old_side, new_side, pair);
        }
        if (is_wait) return found;
        remove_open_call(index);
        index = find_common_call(old_side, new_side, pair.old_call);
    }
    return found;
}

// Runs the test in both programs until a call of a changed function gives something else, and this changes the result of each call around it.
static enum Difference compare_sides(Side *old_side, Side *new_side, int64_t *number) {
    open_call_count = open_difference.number = 0;
    is_new_run_over_time = false;
    for (;;) {
        continue_run(old_side, NULL);
        continue_run(new_side, NULL);
        enum Event event = old_side->event;
        bool is_same_event = event == new_side->event;
        if (is_same_event && event == EVENT_START && old_side->call->slot == new_side->call->slot && compare_arguments(old_side, new_side)) {
            if (open_call_count == open_call_room) open_calls = reallocate(open_calls, (open_call_room = 2 * open_call_room + 100) * sizeof *open_calls);
            open_calls[open_call_count++] = (CallPair){old_side->call, new_side->call};
            if (new_side->call->number == *number) {
                list_calls(new_side, new_side->call, &difference_calls);
                if (is_call_endless) new_side->tick_limit = new_side->tick_count + LAST_TICKS;
            }
            continue;
        }
        if (is_same_stop(old_side, new_side)) {
            int64_t index = find_open_call(old_side->call);
            if (index >= 0 && open_calls[index].new_call == new_side->call && compare_stop(old_side, new_side)) {
                if (event == EVENT_END) remove_open_call(index);
                continue;
            }
        }
        if (is_same_event && event == EVENT_COMPLETE && old_side->result == new_side->result) return NO_DIFFERENCE;
        int64_t first = open_difference.number, found = find_first_difference(old_side, new_side, *number);
        if (found == 0) continue;
        if (first == 0 && found < 0) return RUN_DIFFERS;
        *number = first ? first : found;
        return CALL_DIFFERS;
    }
}

static void read_fields(Type *type) {
    type->field_count = read_number();
    type->fields = allocate(type->field_count, sizeof *type->fields);
    for (int64_t index = 0; index < type->field_count; index++) {
        type->fields[index].name = read_text();
        type->fields[index].type = read_number();
        // The value in the box of a shared variable is the only field, and it has no name.
        if (type->fields[index].name->count > 0 || type->field_count == 1) type->shown_count = index + 1;
    }
}

static int64_t read_slot(void) {
    int64_t slot = read_number();
    if (slot < 1 || slot > header.slot_count) fail("a slot is outside the table");
    return slot;
}

static void read_input(SideInput *input) {
    int64_t count = header.slot_count + 1;
    *input = (SideInput){copy_program(&program), allocate(count, sizeof(int64_t)), allocate(count, sizeof(int64_t)), allocate(count, sizeof(bool)),
                         allocate(count, sizeof(Type)), allocate(count, sizeof(Signature))};
    for (int64_t slot = 0; slot < count; slot++) input->normal_offsets[slot] = input->traced_offsets[slot] = -1;
    for (int64_t rest = read_number(); rest > 0; rest--) {
        int64_t slot = read_slot();
        input->normal_offsets[slot] = read_number();
        input->traced_offsets[slot] = read_number();
        input->is_changed[slot] = read_number();
    }
    for (int64_t rest = read_number(); rest > 0; rest--) {
        Type *type = &input->types[read_slot()];
        type->name = read_text();
        type->kind = read_number();
        type->element = read_number();
        read_fields(type);
        type->order = allocate(type->field_count, sizeof *type->order);
        for (int64_t place = 0; place < type->field_count; place++) {
            type->order[place] = read_number();
            if (type->order[place] < 1 || type->order[place] > type->field_count) fail("the order of the fields names no field");
        }
    }
    for (int64_t rest = read_number(); rest > 0; rest--) {
        Signature *signature = &input->signatures[read_slot()];
        signature->result = read_number();
        read_fields(&signature->arguments);
    }
    // A field can have another name in each program, so each one has names of its own, which the tables of its side copy.
    read_names(&input->program, STDIN_FILENO);
    prepare_types(input, header.slot_count);
}

static void write_number(int64_t number) { write_bytes(answer_file, &number, sizeof number); }

static void write_text(const char *text, int64_t size) {
    write_number(size);
    write_bytes(answer_file, text, size);
}

static void write_kept_output(const KeptOutput *kept) {
    char end[OUTPUT_END];
    write_number(kept->size);
    write_text(kept->start, kept->size < OUTPUT_START ? kept->size : OUTPUT_START);
    write_text(end, copy_output_end(kept, end));
}

static void write_description(const Description *description) { write_text(description->bytes, description->count); }

// Writes a list from the call with the place `first` on.
static void write_calls(const CallList *list, int64_t first) {
    write_number(list->total_count);
    write_number(list->count);
    for (int64_t index = 0; index < list->count; index++) {
        int64_t place = (first + index) % CALL_LIMIT;
        write_number(list->calls[place].slot);
        write_number(list->calls[place].node);
        write_description(&list->calls[place].arguments);
        write_description(&list->calls[place].result);
    }
}

// Writes the report about the last run of the new program, without what the program printed.
static void write_report(enum Difference outcome) {
    const Side *side = &sides[1];
    write_number(outcome);
    for (int index = 0; index < 3; index++) write_number(side->fault_numbers[index]);
    write_text(side->fault, strlen(side->fault));
    write_description(&place);
    write_description(&old_value);
    write_description(&new_value);
    write_calls(&difference_calls, 0);
    write_calls(&fault_calls, 0);
    write_calls(&last_calls, last_calls.count < CALL_LIMIT ? 0 : last_calls.total_count);
}

// What the copy that runs a test with an effect outside of the program tells the process that waits for it.
static struct { bool has_report, has_failed; } *copy_state;

// A C function such as `exit`, or a signal that no handler takes, can end the copy in the middle of the test. Then the report has no call, and the server
// says how the test ended.
static void finish_copy(void) {
    if (copy_state->has_report || copy_state->has_failed) return;
    answer_file = take_answer_file();
    write_report(PROCESS_ENDED);
    write_kept_output(&output);
    write_kept_output(&error_output);
    _exit(0);
}

void compare_test_runs(const char *code_path, const char *agent_folder) {
    prctl(PR_SET_PDEATHSIG, SIGKILL);
    prctl(PR_SET_DUMPABLE, 0);          // a crash is an answer, so the system writes no report of it
    read_request(&header, sizeof header);
    if (header.has_outside_effect[0] || header.has_outside_effect[1]) {
        copy_state = map_memory(sizeof *copy_state, PROT_READ | PROT_WRITE, MAP_SHARED);
        continue_in_copy(finish_copy);  // the server can end this process at each time, and the next one must see it
        end_programs_with_process();
        mark_failure(&copy_state->has_failed);
    }
    program = open_program(code_path, header.slot_count);
    enter_agent_folder(agent_folder);
    for (int64_t index = 2 - header.program_count; index < 2; index++) read_input(&inputs[index]);
    empty_file(STDIN_FILENO);
    answer_file = take_answer_file();
    prepare_signals();
    // The two programs have one table of made types, and a type can have another layout in each program. `server/Explanation.gl` knows the start of this text.
    refuse_made_types("a type that no code of this run names, in a run for an explanation,");

    Side *old_side = &sides[0], *new_side = &sides[1];
    enum Difference outcome = NO_DIFFERENCE;
    if (header.program_count == 2) {
        connect_types(&inputs[0], &inputs[1], header.slot_count);
        connect_types(&inputs[1], &inputs[0], header.slot_count);
        int64_t number = 0;
        for (int pass = 1; pass <= 2 && (pass == 1 || outcome == CALL_DIFFERS); pass++) {
            prepare_side(old_side, &inputs[0], pass == 2);
            prepare_side(new_side, &inputs[1], pass == 2);
            int64_t expected = number;
            outcome = compare_sides(old_side, new_side, &number);
            if (pass == 2 && number != expected) fail("the second pass found another call");
        }
    }
    // The test itself can be the first call that differs, and then it says little. Its calls in the new program say more.
    if (outcome != CALL_DIFFERS || difference_calls.total_count == 1) {
        prepare_side(new_side, &inputs[1], true);
        is_alone = true;
    }
    if (is_alone || header.has_no_result) continue_run(new_side, &no_call);
    if (new_side->event == EVENT_FAULT) list_calls(new_side, get_fault_task(new_side)->call, &fault_calls);

    if (copy_state) copy_state->has_report = true;
    write_report(outcome);
    // The report is complete. The run still has the rest of its text.
    if (header.can_print) continue_run(new_side, &no_call);
    SERVER_PROGRAMS.take_outputs(&sides[1].outer_machine.machine);     // a program can end while nothing waits for it
    write_kept_output(&output);
    write_kept_output(&error_output);
}
