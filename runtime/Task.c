// The tasks of a run, which share one thread.
//
// One task runs until it waits or ends. Then the first task of the line runs, as in Julia with one thread: `schedule` and `yield` put a task at the end of
// the line. A task is an object in the memory of the run. From its first run on it also has a record outside of this memory, which holds its stack and the
// words of the machine that belong to it. The record of a task lies at the top of its stack:
//
//   | changes of scoped values | page without access | reserve | stack, which grows down ← | record |
//
// The first task is the one that the run starts with. Its record is in the line itself, and its stack is the one of `Call.c`. When it ends, the run ends.

#include "Runtime.h"
#include <errno.h>
#include <poll.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/time.h>

// The parts of the memory of a task. The reserve is that of `Call.c`.
static const size_t CHANGES_SIZE = 4 << 20, CLOSED_SIZE = 4096, RESERVE_SIZE = 128 << 10, STACK_SIZE = 4 << 20;

TaskLine main_tasks;
const CallStack *call_stack;
volatile bool is_switching, is_stop_asked;

static Machine *get_machine(char **table) { return (Machine *)table[0]; }

// ----------------------------------------------------------------------------------------------------------------------- the clock of a run

// A test has a clock of its own, so nothing that it reads there depends on the machine. The clock starts at 2026-01-01 00:00:00 UTC, each read moves it by
// 1 µs, and it jumps to the time of the next task that sleeps when no task can run. Each other run has the clocks of the system.
static const int64_t TEST_START = 1767225600 * INT64_C(1000000000), TEST_STEP = 1000;
static bool has_test_clock;
static bool has_used_outside;           // whether a run of the process read a clock, the random numbers or a file of the system, or used another program

// Says which clock the next runs have.
void use_test_clock(bool is_test) { has_test_clock = is_test; }

// The same program can give another result after such a use. So the server says that the kept result of a test with one can be old.
void note_outside_use(void) { has_used_outside = true; }
bool was_outside_used(void) { return has_used_outside; }

// The nanoseconds of the clock that the waits use: since 1970 in a test, and of a clock that nobody sets in each other run.
int64_t read_run_clock(TaskLine *tasks) {
    if (!tasks->test_time) {
        note_outside_use();
        return read_steady_time();
    }
    int64_t now = tasks->test_time;
    if (now < INT64_MAX - TEST_STEP) tasks->test_time = now + TEST_STEP;
    return now;
}

// The state of the random numbers of the task that runs. The first task of a run gets it from the system at its first use.
static RandomState *find_random_state(TaskLine *tasks) {
    if (tasks->current != &tasks->first_record) return &tasks->current->task->random;
    const uint64_t *words = tasks->random.words;
    if (!(words[0] | words[1] | words[2] | words[3])) start_random_state(&tasks->random);
    return &tasks->random;
}

// The same for a run that takes a number. Each new task gets a state from its maker, also when it never takes one.
static RandomState *use_random_state(TaskLine *tasks) {
    if (!tasks->test_time) note_outside_use();
    return find_random_state(tasks);
}

// Lets the run wait until a time of this clock. The last time never comes, so a test waits for it until its limit.
static void wait_for_time(TaskLine *tasks, int64_t time) {
    if (!tasks->test_time || time == INT64_MAX) sleep_in_run(time, NULL, 0);
    else if (time > tasks->test_time) tasks->test_time = time;
}

// ---------------------------------------------------------------------------------------------------------------------------- the switch

// Saves the registers that a function keeps for its caller on the stack, writes the stack pointer to `place`, and continues at the stack pointer `next`,
// where another call of this function or `prepare_start` wrote the same registers.
__attribute__((visibility("hidden"))) void switch_stack(char **place, char *next);
// The first code of a task and the code after an exception that its function did not catch. The stack pointer is right below the record.
__attribute__((visibility("hidden"))) extern const char begin_task[], begin_failure[];
__asm__(".pushsection .text\n"
        ".type switch_stack, @function\n"
        "switch_stack:\n"
        "\tpushq %rbp\n\tpushq %rbx\n\tpushq %r12\n\tpushq %r13\n\tpushq %r14\n\tpushq %r15\n"
        "\tmovq %rsp, (%rdi)\n"
        "\tmovq %rsi, %rsp\n"
        "\tpopq %r15\n\tpopq %r14\n\tpopq %r13\n\tpopq %r12\n\tpopq %rbx\n\tpopq %rbp\n"
        "\tret\n"
        "begin_task:\n"
        "\tleaq 8(%rsp), %rdi\n"
        "\tjmp start_task\n"
        "begin_failure:\n"
        "\tleaq 8(%rsp), %rdi\n"
        "\tjmp fail_task\n"
        ".popsection\n");

// Takes the scoped values of the task that runs out of the list of the machine, and puts in those of another task.
static void take_scopes_out(ScopedValues *scoped, TaskRecord *record) {
    record->changes = scoped->changes;
    record->change_count = scoped->change_count;
    record->change_room = scoped->change_room;
    for (int64_t index = scoped->change_count; index-- > 0;) scoped->values[scoped->changes[index].slot] = scoped->changes[index].before;
}

static void put_scopes_in(ScopedValues *scoped, const TaskRecord *record) {
    scoped->changes = record->changes;
    scoped->change_count = record->change_count;
    scoped->change_room = record->change_room;
    for (int64_t index = 0; index < scoped->change_count; index++) {
        ScopedChange *change = &scoped->changes[index];
        change->before = scoped->values[change->slot];
        scoped->values[change->slot] = change->value;
    }
}


void save_task_words(const Machine *machine, TaskWords *words) {
    words->handler = machine->handler;
    words->active_declaration = machine->active_declaration;
    words->active_writes_declaration = machine->active_writes_declaration;
    words->active_throws = machine->active_throws;
    words->active_constants = machine->active_constants;
    words->stop_delays = machine->stop_delays;
    words->blocks = machine->blocks;
    memcpy(words->active_measures, machine->active_measures, sizeof words->active_measures);
}

void load_task_words(Machine *machine, const TaskWords *words) {
    machine->handler = words->handler;
    machine->active_declaration = words->active_declaration;
    machine->active_writes_declaration = words->active_writes_declaration;
    machine->active_throws = words->active_throws;
    machine->active_constants = words->active_constants;
    machine->stop_delays = words->stop_delays;
    switch_blocks(machine, words->blocks);
    memcpy(machine->active_measures, words->active_measures, sizeof words->active_measures);
}

// The first work of a task after each switch to it. The stack of a task that ended is free only now, because the task ran on it until the switch.
static void finish_switch(TaskLine *tasks) {
    is_switching = false;
    if (!tasks->ended) return;
    tasks->ended->next = tasks->free;
    tasks->free = tasks->ended;
    tasks->ended = NULL;
}

// Continues another task. The task that runs goes on from here when a switch comes back to it.
void switch_task(char **table, TaskRecord *next) {
    const Machine *machine = get_machine(table);
    TaskLine *tasks = machine->tasks;
    TaskRecord *record = tasks->current;
    is_switching = true;
    take_scopes_out(machine->scoped_values, record);
    record->touched = machine->touched_values->list;
    save_task_words(machine, &record->words);
    record->table = table;
    record->entry_stack = entry_stack;
    put_scopes_in(machine->scoped_values, next);
    machine->touched_values->list = next->touched;
    load_task_words(get_machine(next->table), &next->words);
    set_stack(&next->stack, next->entry_stack);
    tasks->current = next;
    switch_stack(&record->place, next->place);
    finish_switch(tasks);
}

// ---------------------------------------------------------------------------------------------------------------------------- the stacks

static size_t get_record_size(void) { return (sizeof(TaskRecord) + 15) & -16; }
static size_t get_memory_size(void) { return CHANGES_SIZE + CLOSED_SIZE + RESERVE_SIZE + STACK_SIZE; }
static char *get_memory_start(const TaskRecord *record) { return (char *)record->stack.end - get_memory_size(); }

// Makes the memory of a task, or gives NULL when the system has none. A page of 2 MB would cost more memory than most tasks need. The closed page needs
// no range of its own from Linux 6.13 on, so a process can then have more tasks than ranges.
static TaskRecord *make_record(void) {
    char *memory = mmap(NULL, get_memory_size(), PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE | MAP_STACK, -1, 0);
    if (memory == MAP_FAILED) return NULL;
    char *page = memory + CHANGES_SIZE;
    madvise(memory, get_memory_size(), MADV_NOHUGEPAGE);
#ifndef MADV_GUARD_INSTALL
#define MADV_GUARD_INSTALL 102
#endif
    if (madvise(page, CLOSED_SIZE, MADV_GUARD_INSTALL) < 0 && mprotect(page, CLOSED_SIZE, PROT_NONE) < 0) {
        munmap(memory, get_memory_size());
        return NULL;
    }
    TaskRecord *record = (TaskRecord *)(memory + get_memory_size() - get_record_size());
    record->stack = (CallStack){.page = page, .limit = page + CLOSED_SIZE + RESERVE_SIZE, .end = memory + get_memory_size()};
    return record;
}

// The place of the return address of the first code of a task. It is `NULL`, so a walk over the calls finds no code of the program there.
static const char **get_base(TaskRecord *record) { return (const char **)record - 1; }

// Writes the first frame of a task, as `switch_stack` reads it: six registers, the place of the code, and the return address of nobody.
static void prepare_start(TaskRecord *record) {
    const char **frame = get_base(record);
    *frame = NULL;
    record->base = (Handler){.registers = {NULL, (void *)begin_failure, frame}, .before = 1};
    record->words.handler = &record->base;
    record->entry_stack = frame;
    *--frame = begin_task;
    for (int number = 0; number < 6; number++) *--frame = NULL;
    record->place = (char *)frame;
}

// Gives a task its record, with the scoped values of the task that runs. Each value counts as one of a `with` around the function of the task.
static TaskRecord *add_record(char **table, Task *task) {
    TaskLine *tasks = get_machine(table)->tasks;
    TaskRecord *record = tasks->free;
    if (record) tasks->free = record->next;
    else record = make_record();
    if (!record) stop_in_run(table, FAULT_MEMORY, 0, 0);
    CallStack stack = record->stack;
    *record = (TaskRecord){.stack = stack, .task = task, .table = tasks->table ? tasks->table : table, .changes = (ScopedChange *)get_memory_start(record),
                           .change_room = CHANGES_SIZE / sizeof(ScopedChange), .touched = make_touched_list(record->touched), .next = tasks->records,
                           .words = {.active_declaration = task->active_declaration, .active_writes_declaration = task->active_writes_declaration}};
    if (tasks->records) tasks->records->before = record;
    tasks->records = record;
    task->record = record;
    prepare_start(record);
    return record;
}

// What another task can get from now on: the value itself after its arena joined the common memory, or a copy.
static char *share_value(char **table, char *value) { return keep_reference(table, NULL, value); }

// The value that a `with` gives now is the one in the list of the machine. Each slot is empty there until all of them are in the record.
static void copy_scopes(char **table, TaskRecord *record) {
    ScopedValues *scoped = get_machine(table)->scoped_values;
    for (int64_t index = scoped->change_count; index-- > 0 && record->change_count < record->change_room;) {
        const ScopedChange *change = &scoped->changes[index];
        if (!scoped->values[change->slot]) continue;
        record->changes[record->change_count++] = (ScopedChange){.value = share_value(table, change->value), .slot = change->slot, .frame = record->stack.end};
        scoped->values[change->slot] = NULL;
    }
    for (int64_t index = 0; index < record->change_count; index++) scoped->values[record->changes[index].slot] = record->changes[index].value;
}

static void unlink_record(TaskLine *tasks, TaskRecord *record) {
    if (record->before) record->before->next = record->next;
    else tasks->records = record->next;
    if (record->next) record->next->before = record->before;
}

// Gives the system the memory of each record without a task.
static void give_back_records(TaskLine *tasks) {
    while (tasks->free) {
        TaskRecord *record = tasks->free;
        tasks->free = record->next;
        free_touched_list(&record->touched);
        munmap(get_memory_start(record), get_memory_size());
    }
}

// The run of a machine starts with one task, whose stack is `stack`. The tasks of the run before go away. An instance can still have their objects.
void start_tasks(Machine *machine, const CallStack *stack) {
    TaskLine *tasks = machine->tasks;
    if (tasks->current && tasks->current != &tasks->first_record) {
        tasks->current->touched = machine->touched_values->list;
        machine->touched_values->list = tasks->first_record.touched;
    }
    clear_touched_values(machine->touched_values);
    if (tasks->first_record.task) tasks->first_record.task->record = NULL;
    while (tasks->records) {
        TaskRecord *record = tasks->records;
        record->task->record = NULL;
        tasks->records = record->next;
        record->next = tasks->free;
        tasks->free = record;
    }
    finish_switch(tasks);
    give_back_records(tasks);
    tasks->first = tasks->last = NULL;
    tasks->sleeping = tasks->polling = (TaskList){0};
    if (!has_run_before()) tasks->ending = (TaskList){0};
    tasks->look_time = 0;
    tasks->test_time = has_test_clock ? TEST_START : 0;
    tasks->folder = NULL;
    if (has_test_clock) seed_random_state(&tasks->random, 0);
    else if (!has_run_before()) tasks->random = (RandomState){0};
    tasks->first_record = (TaskRecord){.stack = *stack};
    tasks->current = &tasks->first_record;
    machine->scoped_values->changes = machine->scoped_values->first_changes;
    machine->scoped_values->change_room = SCOPED_CHANGE_ROOM;
    set_stack(&tasks->first_record.stack, NULL);
}

// ------------------------------------------------------------------------------------------------------------------------------ the search

void find_task_values(char **table) {
    TaskLine *tasks = get_machine(table)->tasks;
    const TaskRecord *first = &tasks->first_record;
    const Task *held[] = {tasks->first, tasks->last, tasks->sleeping.first, tasks->sleeping.last, tasks->polling.first, tasks->polling.last, tasks->ending.first,
                          tasks->ending.last, tasks->current->task, first->task};
    hold_task_words(table, (const char *const *)held, sizeof held / sizeof *held, NULL, 0);
    if (tasks->current == first) return;
    hold_task_words(table, (const char *const *)first->place, ((const char *)first->stack.end - first->place) / 8, first->changes, first->change_count);
    hold_touched_values(table, &first->touched);
}

// The words of the stack of a task keep values alive only when the search reaches the task. So `hold_task_words` lists the values of each stack before
// the marks of the last search go, and `follow_task` marks them.
void list_task_values(char **table) {
    const TaskLine *tasks = get_machine(table)->tasks;
    for (TaskRecord *record = tasks->records; record; record = record->next) {
        record->first_held = get_held_count();
        if (record != tasks->current) {
            hold_task_words(table, (const char *const *)record->place, ((const char *)record->stack.end - record->place) / 8, record->changes, record->change_count);
            hold_touched_values(table, &record->touched);
        }
        record->held_count = get_held_count() - record->first_held;
    }
}

// The search marked each value that the run can reach. A task without a mark waits for something that nobody can give it.
void free_lost_tasks(char **table) {
    TaskLine *tasks = get_machine(table)->tasks;
    for (TaskRecord *record = tasks->records, *next; record; record = next) {
        next = record->next;
        if (record == tasks->current || is_marked((const char *)record->task)) continue;
        leave_lost_blocks(record->words.blocks);
        unlink_record(tasks, record);
        record->next = tasks->free;
        tasks->free = record;
    }
    give_back_records(tasks);
}

// ---------------------------------------------------------------------------------------------------------------------- the lists of tasks

static void add_to_list(TaskList *list, Task *task) {
    task->next = NULL;
    if (list->last) list->last->next = task;
    else list->first = task;
    list->last = task;
}

static Task *take_first(TaskList *list) {
    Task *task = list->first;
    list->first = task->next;
    if (!list->first) list->last = NULL;
    task->next = NULL;
    task->holder = NULL;
    task->wait = WAIT_NONE;
    return task;
}

static TaskList *get_list(TaskLine *tasks, const Task *task) {
    if (task->wait == WAIT_LINE) return (TaskList *)&tasks->first;
    if (task->wait == WAIT_TIME) return &tasks->sleeping;
    if (task->wait == WAIT_FILE) return &tasks->polling;
    if (task->wait == WAIT_END) return &tasks->ending;
    return task->wait == WAIT_TASK ? &((Task *)task->holder)->waiting : (TaskList *)task->holder;
}

// A run that a signal ended in the middle of a change can leave a task in no list.
static void take_from_list(TaskLine *tasks, Task *task) {
    TaskList *list = get_list(tasks, task);
    Task **place = &list->first, *before = NULL;
    while (*place && *place != task) {
        before = *place;
        place = &before->next;
    }
    if (*place) *place = task->next;
    if (list->last == task) list->last = before;
    task->next = NULL;
    task->holder = NULL;
    task->wait = WAIT_NONE;
}

static void add_to_line(TaskLine *tasks, Task *task) {
    task->wait = WAIT_LINE;
    add_to_list((TaskList *)&tasks->first, task);
}

// Two tasks with one time stand in the order of their calls.
static void add_sleeper(TaskLine *tasks, Task *task) {
    TaskList *list = &tasks->sleeping;
    int64_t time = task->record->wake_time;
    if (!list->last || list->last->record->wake_time <= time) {
        add_to_list(list, task);
        return;
    }
    Task **place = &list->first;
    while ((*place)->record->wake_time <= time) place = &(*place)->next;
    task->next = *place;
    *place = task;
}

// Each task whose time came goes to the end of the line.
static void wake_sleepers(TaskLine *tasks) {
    if (!tasks->sleeping.first) return;
    int64_t now = read_run_clock(tasks);
    while (tasks->sleeping.first && tasks->sleeping.first->record->wake_time <= now) add_to_line(tasks, take_first(&tasks->sleeping));
}

// Each task that waits for this file goes to the end of the line.
void wake_file_tasks(TaskLine *tasks, int64_t file, int64_t result) {
    for (Task *task = tasks->polling.first, *next; task; task = next) {
        next = task->next;
        if (task->record->file != file) continue;
        take_from_list(tasks, task);
        task->record->events = result;
        add_to_line(tasks, task);
    }
}

// Waits until a time of the clock, or until a file is ready that a task waits for. Each task whose file is ready goes to the end of the line. The kernel gets
// all files at each wait, so nothing outside of the list says what a task waits for, also in a copy of the process. At least one task waits for a file.
static void wait_for_files(char **table, int64_t time) {
    static struct pollfd *files;
    static int64_t room;
    TaskLine *tasks = get_machine(table)->tasks;
    int64_t count = 0;
    for (const Task *task = tasks->polling.first; task; task = task->next) {
        if (count + 2 >= room) files = reallocate(files, (room = 2 * room + 16) * sizeof *files);    // with two places for the outputs below
        files[count++] = (struct pollfd){.fd = task->record->file, .events = (short)task->record->events};
    }
    // The text that the programs of this run print comes without a task that waits for it.
    int outputs[2], output_count = server_programs ? server_programs->list_outputs(outputs) : 0;
    for (int index = 0; index < output_count; index++) files[count + index] = (struct pollfd){.fd = outputs[index], .events = POLLIN};
    if (time == 0) poll(files, count + output_count, 0);
    else sleep_in_run(time, files, count + output_count);
    if (output_count > 0) server_programs->take_outputs(get_machine(table));
    tasks->look_time = read_steady_time();
    Task *task = tasks->polling.first;
    for (int64_t index = 0; index < count; index++) {
        Task *next = task->next;
        if (files[index].revents) {
            take_from_list(tasks, task);
            task->record->events = files[index].revents & POLLNVAL ? -EBADF : files[index].revents;
            add_to_line(tasks, task);
        }
        task = next;
    }
}

// Lets the tasks go on whose file is ready, while other tasks can run. The run looks at the files only after a pause, because a look is a call of the system.
static const int64_t LOOK_PAUSE = 1000000;

static void look_at_files(char **table) {
    const TaskLine *tasks = get_machine(table)->tasks;
    if (tasks->polling.first && read_steady_time() - tasks->look_time >= LOOK_PAUSE) wait_for_files(table, 0);
}

static bool take_stop(char **table);

// Continues the first task of the line, or sleeps until one can run. The task that runs is in a list, or it ended.
static void continue_line(char **table) {
    TaskLine *tasks = get_machine(table)->tasks;
    wake_sleepers(tasks);
    if (tasks->first) look_at_files(table);
    while (!tasks->first) {
        if (!tasks->sleeping.first && !tasks->polling.first) stop_in_run(table, FAULT_WAIT, 0, 0);
        int64_t time = tasks->sleeping.first ? tasks->sleeping.first->record->wake_time : INT64_MAX;
        if (tasks->polling.first) wait_for_files(table, time);
        else wait_for_time(tasks, time);
        if (is_stop_asked) take_stop(table);
        wake_sleepers(tasks);
    }
    Task *task = take_first((TaskList *)&tasks->first);
    TaskRecord *record = task->record ? task->record : add_record(table, task);
    if (record != tasks->current) get_machine(table)->switch_task(table, record);
}

// The task that runs. The first task gets its object when something asks for it.
static Task *find_current_task(char **table) {
    TaskLine *tasks = get_machine(table)->tasks;
    if (!tasks->current->task) {
        Task *task = make_task_object(table, tasks->types);
        task->record = tasks->current;
        tasks->current->task = task;
    }
    return tasks->current->task;
}

// A person asked for a stop, as with Ctrl-C. The first task gets the exception: at once when it runs, or as the end of its wait. Then it is the next one that
// runs. When it stands in the line, its wait ended already with a value that another task gave to nobody else, so it gets the exception at its next check.
// It also gets it later while it is in a `finally` or in a `disable_sigint`. This gives whether the first task is now the next one.
static bool take_stop(char **table) {
    Machine *machine = get_machine(table);
    TaskLine *tasks = machine->tasks;
    TaskRecord *record = &tasks->first_record;
    Task *task = record->task;
    bool is_current = tasks->current == record;
    machine->checks_left = 0;           // the next check comes here again when the exception must wait
    if ((is_current ? machine->stop_delays : record->words.stop_delays) > 0) return false;
    if (is_current && (!task || task->wait == WAIT_NONE)) {
        is_stop_asked = false;
        throw_in_run(table, make_interrupt(table));
    }
    bool is_ready = task->wait == WAIT_LINE;
    take_from_list(tasks, task);
    if (!is_ready) {
        is_stop_asked = false;
        task->given = make_interrupt(table);
        task->is_exception = true;
    }
    task->wait = WAIT_LINE;
    task->next = tasks->first;
    tasks->first = task;
    if (!tasks->last) tasks->last = task;
    return true;
}

// Lets the task that runs wait in a list, and gives the value that ends its wait. An exception can end it too.
static char *wait_in_list(char **table, TaskList *list, char *holder, enum TaskWait wait) {
    TaskLine *tasks = get_machine(table)->tasks;
    if (is_stop_asked) take_stop(table);
    if (!tasks->first && !tasks->sleeping.first && !tasks->polling.first && wait != WAIT_TIME && wait != WAIT_FILE) stop_in_run(table, FAULT_WAIT, 0, 0);
    Task *task = find_current_task(table);
    if (task->wait != WAIT_NONE) throw_error(table, "the task waits already");
    task->holder = share_value(table, holder);
    task->wait = wait;
    if (wait == WAIT_TIME) add_sleeper(tasks, task);
    else add_to_list(list, task);
    continue_line(table);
    char *value = task->given;
    bool is_exception = task->is_exception;
    task->given = NULL;
    task->is_exception = false;
    if (is_exception) throw_in_run(table, value);
    return value;
}

// A check of the code found the stop. This is the one place where a task gives way without a wait.
void stop_at_check(char **table) {
    if (take_stop(table)) wait_in_list(table, (TaskList *)&get_machine(table)->tasks->first, NULL, WAIT_LINE);
}

// ------------------------------------------------------------------------------------------------------------------- the tasks of an instance

// How many tasks of the last run can still run or wait. A task that the run did not start counts only when it has scoped values, which its record holds.
int64_t count_open_tasks(void) {
    int64_t count = 0;
    for (const TaskRecord *record = main_tasks.records; record; record = record->next) count++;
    for (const Task *task = main_tasks.first; task; task = task->next) count += !task->record;
    return count;
}

static void stop_open_task(char **table, Task *task) {
    if (task->wait != WAIT_NONE) take_from_list(&main_tasks, task);
    task->state = get_named_symbol(table, "failed");
    task->result = task->exception = make_interrupt(table);
    task->has_failed = task->is_ended = true;
    task->code = task->given = NULL;
}

// The run ended, and an instance keeps its values. The first task ended with the run. No other task goes on in the next run, so each one that did not end
// fails as if a person stopped it.
void end_tasks(char **table, bool is_complete) {
    Task *first = main_tasks.first_record.task;
    if (first && is_complete) {
        first->state = get_named_symbol(table, "done");
        first->is_ended = true;
    } else if (first) stop_open_task(table, first);
    while (main_tasks.first) stop_open_task(table, take_first((TaskList *)&main_tasks.first));
    for (TaskRecord *record = main_tasks.records; record; record = record->next) stop_open_task(table, record->task);
}

// The run ended, and a function for its end goes on in its first task. A fault can have ended the run in each task and at each place. The task that ran then fails as
// if a person stopped it, and each other task that did not end goes on when this function waits.
void return_to_first_task(char **table) {
    Machine *machine = get_machine(table);
    TaskLine *tasks = machine->tasks;
    TaskRecord *record = tasks->current, *first = &tasks->first_record;
    Task *task = first->task;
    leave_ended_blocks(machine, machine->blocks);
    if (record != first) leave_ended_blocks(machine, first->words.blocks);
    if (task && task->wait != WAIT_NONE) take_from_list(tasks, task);
    if (task) task->is_exception = false;
    if (record != first) {
        record->touched = machine->touched_values->list;
        machine->touched_values->list = first->touched;
        Task *stopped = record->task;
        stop_open_task(table, stopped);
        while (stopped->waiting.first) add_to_line(tasks, take_first(&stopped->waiting));
        stopped->record = NULL;
        unlink_record(tasks, record);
        record->next = tasks->free;
        tasks->free = record;
    }
    clear_touched_values(machine->touched_values);
    finish_switch(tasks);
    *first = (TaskRecord){.stack = first->stack, .task = task};
    tasks->current = first;
    machine->scoped_values->changes = machine->scoped_values->first_changes;
    machine->scoped_values->change_count = 0;
    machine->scoped_values->change_room = SCOPED_CHANGE_ROOM;
    set_stack(&first->stack, NULL);
}

// Whether a function of `atexit` did not run yet, and the one of the last call among them.
bool has_end_function(char **table) { return get_machine(table)->tasks->ending.first; }
char *take_end_function(char **table) { return take_first(&get_machine(table)->tasks->ending)->code; }

// ---------------------------------------------------------------------------------------------------------------- the functions of the language

// `Task(f)`. The task gets the declarations and the scoped values of the task that makes it.
Task *make_task(char **table, char *function, const int64_t *types) {
    Machine *machine = get_machine(table);
    machine->tasks->types = types;
    Task *task = make_task_object(table, types);
    task->code = share_value(table, function);
    task->active_declaration = machine->active_declaration;
    task->active_writes_declaration = machine->active_writes_declaration;
    split_random_state(&task->random, find_random_state(machine->tasks));
    if (machine->scoped_values->change_count > 0) copy_scopes(table, add_record(table, task));
    return task;
}

Task *get_current_task(char **table, const int64_t *types) {
    get_machine(table)->tasks->types = types;
    return find_current_task(table);
}

// `schedule(task)`, and `schedule(task, value; error)`, which ends the wait of a task with an exception.
void schedule_task(char **table, Task *task, char *value, bool is_exception, const int64_t *types) {
    check_task_use(table, "schedule", false);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    if (task->is_ended || (task->wait != WAIT_NONE && !is_exception)) throw_error(table, "schedule: Task not runnable");
    if (task->wait != WAIT_NONE) take_from_list(tasks, task);
    task->given = share_value(table, value);
    task->is_exception = is_exception;
    add_to_line(tasks, task);
}

void yield_task(char **table) {
    check_task_use(table, "yield", true);
    TaskLine *tasks = get_machine(table)->tasks;
    if (is_stop_asked) take_stop(table);
    wake_sleepers(tasks);
    look_at_files(table);
    if (tasks->first) wait_in_list(table, (TaskList *)&tasks->first, NULL, WAIT_LINE);
}

// `wait(task)`: returns when the function of the task gave its value.
void wait_for_task(char **table, Task *task, const int64_t *types) {
    check_task_use(table, "wait", true);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    if (task == tasks->current->task) throw_error(table, "deadlock detected: cannot wait on current task");
    while (!task->is_ended) wait_in_list(table, &task->waiting, (char *)task, WAIT_TASK);
    if (task->has_failed) throw_task_failure(table, task);
}

char *wait_for_notice(char **table, TaskList *condition) {
    check_task_use(table, "wait", true);
    return wait_in_list(table, condition, (char *)condition, WAIT_CONDITION);
}

// `notify(condition, value; all, error)`, which gives the number of the tasks that go on.
int64_t notify_tasks(char **table, TaskList *condition, char *value, bool wakes_all, bool is_exception) {
    check_task_use(table, "notify", false);
    TaskLine *tasks = get_machine(table)->tasks;
    int64_t count = 0;
    while (condition->first && (wakes_all || count == 0)) {
        Task *task = take_first(condition);
        task->given = share_value(table, value);
        task->is_exception = is_exception;
        add_to_line(tasks, task);
        count++;
    }
    return count;
}

// The waiter of a `Base._wait2` stands in no list and does not run.
static void check_waiter(char **table, const Task *waiter) {
    if (waiter->is_ended || waiter->wait != WAIT_NONE || waiter == get_machine(table)->tasks->current->task) throw_error(table, "schedule: Task not runnable");
}

// `Base._wait2(nothing, waiter)`: the process calls the function of the task at the end of the run, the one of the last call first. The function runs in the first task
// of the run then, without the scoped values of this place, so the task needs no record.
static void add_end_task(TaskLine *tasks, Task *waiter) {
    TaskRecord *record = waiter->record;
    if (record) {
        waiter->record = NULL;
        unlink_record(tasks, record);
        record->next = tasks->free;
        tasks->free = record;
    }
    waiter->wait = WAIT_END;
    waiter->next = tasks->ending.first;
    tasks->ending.first = waiter;
    if (!tasks->ending.last) tasks->ending.last = waiter;
}

// `Base._wait2(task, waiter)`: the second task goes on at the end of the first one, as if it waited for it. Without a first task, it is one for the end of the run.
void add_waiter(char **table, Task *task, Task *waiter, const int64_t *types) {
    check_task_use(table, "Base._wait2", false);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    check_waiter(table, waiter);
    if (!task) {
        add_end_task(tasks, waiter);
        return;
    }
    if (task->is_ended) {
        add_to_line(tasks, waiter);
        return;
    }
    waiter->holder = (char *)task;
    waiter->wait = WAIT_TASK;
    add_to_list(&task->waiting, waiter);
}

// `errormonitor(task)`.
void monitor_task(char **table, Task *task) {
    check_task_use(table, "errormonitor", false);
    check_outside_effect(table, "errormonitor");
    if (task->has_failed && !task->is_monitored) write_task_failure(table, task);
    task->is_monitored = true;
}

// `call_system(:poll, file, events)`: waits until an open file is ready, and gives the events that came. The other tasks run during the wait. A file that is
// ready already ends the wait at once when no other task can run. A `close` of the file ends it with an error.
int64_t wait_for_file(char **table, int64_t file, int64_t events, const int64_t *types) {
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    if (file < 0 || file > INT32_MAX) return -EBADF;
    TaskRecord *record = tasks->current;
    if (!tasks->first) {
        struct pollfd one = {.fd = (int)file, .events = (short)events};
        if (poll(&one, 1, 0) > 0) {
            // The file can be the end of a program, and all that the program wrote comes before the next text of this run.
            if (server_programs) server_programs->take_outputs(get_machine(table));
            return one.revents & POLLNVAL ? -EBADF : one.revents;
        }
    }
    record->file = (int)file;
    record->events = events;
    wait_in_list(table, &tasks->polling, NULL, WAIT_FILE);
    return record->events;
}

// -------------------------------------------------------------------------------------------------------------------- the functions of the clock

// `sleep(seconds)`, and with a waiter `Base._wait2(seconds, waiter)`: the waiter goes on after this time, as if it slept. A time after the last one of the clock
// never comes.
void sleep_task(char **table, Task *waiter, double seconds, char *value, const int64_t *types) {
    const char *name = waiter ? "Base._wait2" : "sleep";
    check_task_use(table, name, !waiter);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    if (!(seconds >= 0) || seconds * 1000 >= 0x1p64) throw_sleep_error(table, seconds, value);
    int64_t now = read_run_clock(tasks);
    double pause = seconds * 1e9;
    int64_t wake_time = pause >= (double)(INT64_MAX - now) ? INT64_MAX : now + (int64_t)pause + 1;       // 1 for the part of a nanosecond
    if (waiter) {
        check_waiter(table, waiter);
        (waiter->record ? waiter->record : add_record(table, waiter))->wake_time = wake_time;
        waiter->wait = WAIT_TIME;
        add_sleeper(tasks, waiter);
        return;
    }
    tasks->current->wake_time = wake_time;
    wait_in_list(table, &tasks->sleeping, NULL, WAIT_TIME);
}

// `time()`, with the microseconds that Julia gives.
double read_time(char **table) {
    check_task_use(table, "time", true);
    TaskLine *tasks = get_machine(table)->tasks;
    struct timeval now;
    if (tasks->test_time) {
        int64_t time = read_run_clock(tasks) / 1000;
        now = (struct timeval){time / 1000000, time % 1000000};
    } else {
        note_outside_use();
        gettimeofday(&now, NULL);
    }
    return (double)now.tv_sec + (double)now.tv_usec * 1e-6;
}

// `time_ns()`.
int64_t read_clock(char **table) {
    check_task_use(table, "time_ns", true);
    return read_run_clock(get_machine(table)->tasks);
}

// -------------------------------------------------------------------------------------------------------------------- the random numbers

// `rand(first:last)`, and the 64 bits of `rand()`.
int64_t draw_number(char **table, int64_t first, int64_t last, const int64_t *types) {
    check_task_use(table, "rand", true);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    if (last < first) throw_argument_error(table, "collection must be non-empty");
    return (int64_t)((uint64_t)first + draw_below(use_random_state(tasks), (uint64_t)last - (uint64_t)first + 1));
}

// `rand(count)`, `rand(first:last, count)` and `rand(values, count)`. The array is new, and its elements are 0.
void fill_array(char **table, Array *array, const Array *values, int64_t first, int64_t last, const int64_t *types) {
    check_task_use(table, "rand", true);
    TaskLine *tasks = get_machine(table)->tasks;
    tasks->types = types;
    RandomState *state = use_random_state(tasks);
    if (!values && has_floats(table, array)) {
        draw_floats(state, (double *)array->elements, array->count);
        return;
    }
    uint64_t count = values ? (uint64_t)values->count : (uint64_t)last - (uint64_t)first + 1;
    if (values ? count == 0 : last < first) throw_argument_error(table, "collection must be non-empty");
    int64_t size = find_element_size(table, array);
    for (int64_t index = 0; index < array->count; index++) {
        uint64_t number = draw_below(state, count);
        if (!values) {
            ((int64_t *)array->elements)[index] = (int64_t)((uint64_t)first + number);
            continue;
        }
        const char *element = values->elements + number * size;
        check_element(table, values, element);
        memcpy(array->elements + index * size, element, size);
    }
}

// `Random.seed!(seed)`.
void seed_numbers(char **table, int64_t seed) {
    check_task_use(table, "Random.seed!", false);
    seed_random_state(find_random_state(get_machine(table)->tasks), seed);
}

// ------------------------------------------------------------------------------------------------------------------- the start and the end

// The task has its value or its exception. Each task that waits for it goes to the end of the line.
_Noreturn static void end_task(char **table, Task *task) {
    TaskLine *tasks = get_machine(table)->tasks;
    task->is_ended = true;
    task->code = NULL;
    while (task->waiting.first) add_to_line(tasks, take_first(&task->waiting));
    TaskRecord *record = task->record;
    task->record = NULL;
    unlink_record(tasks, record);
    finish_switch(tasks);
    tasks->ended = record;
    if (is_stop_asked) take_stop(table);
    continue_line(table);
    fail("a task went on after its end");
}

__attribute__((used, visibility("hidden"))) _Noreturn void start_task(TaskRecord *record) {
    char **table = record->table;
    finish_switch(get_machine(table)->tasks);
    Task *task = record->task;
    if (task->is_exception) {
        char *exception = task->given;
        task->given = NULL;
        task->is_exception = false;
        throw_in_run(table, exception);
    }
    task->given = NULL;
    task->result = call_function_value(table, task->code);
    entry_stack = get_base(record);     // the function left its part of the stack
    task->state = get_named_symbol(table, "done");
    end_task(table, task);
}

// Checks the values that the calls of a failed task touched, as a `catch` does, because another task can still use them. A broken one gives the task another
// exception, and `fail_task` starts again.
static void check_task_values(char **table, TaskRecord *record) {
    if (record->is_checked) return;
    record->is_checked = true;
    get_machine(table)->handler = &record->base;
    int64_t fault;
    const char *value = find_broken_value(table, &fault);
    entry_stack = get_base(record);
    if (value) stop_in_run(table, FAULT_MAINTAINS, fault, (int64_t)value);
    get_machine(table)->handler = NULL;
}

// Runs at the base of the stack after an exception that the function of the task did not catch.
__attribute__((used, visibility("hidden"))) _Noreturn void fail_task(TaskRecord *record) {
    char **table = record->table;
    Task *task = record->task;
    entry_stack = get_base(record);     // the exception left the calls of the task
    note_task_failure(table, task);
    check_task_values(table, record);
    task->state = get_named_symbol(table, "failed");
    task->has_failed = true;
    if (task->is_monitored) write_task_failure(table, task);
    end_task(table, task);
}
