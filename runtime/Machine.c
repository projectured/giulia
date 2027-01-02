// What the code of a program needs from its process: memory, some functions, and a way to end the run. The entry of the slot 0 of
// the program table holds the address of the machine. `compiler/LlvmHelper.gl` writes the code that uses it.
//
// The texts, the arrays and the structs of a run lie in one region of memory. A run of `call_function` keeps them in pages, and a search
// gives back the memory of the values that the run can not reach. The other runs, the traced runs and the compiler in the process of
// Julia, put them one after the other, and nothing becomes free before the end of the run.

#include "DigitText.h"
#include "Runtime.h"
#include <ctype.h>
#include <dlfcn.h>
#include <errno.h>
#include <inttypes.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <linux/fs.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

// After a run, the process keeps this much memory for the next one.
static const size_t KEPT_SIZE = 16 << 20;

static Machine machine;                 // that of the normal runs
static bool is_region_kept;             // an instance keeps what its requests made
static bool has_kept_run;               // and its first run started with a free region
static LARGE_TABLE(fault_text) char fault_text[4000];
static LARGE_TABLE(fault) Fault fault;  // why the last run ended
static char *printed_value;             // the text of the value of a broken condition, which `fault` points to
static PrintValue *print_value;         // the print of a value in the reason of the end of a run, which the process gives

static void set_fault(int64_t size) {
    fault.text = fault_text;
    fault.size = size;
}

static void clear_fault(void) {
    free(printed_value);
    printed_value = NULL;
    fault = (Fault){.text = fault_text};
}

static Machine *get_machine(char **table) { return (Machine *)table[0]; }

static void record_slot_name(char **table, int64_t slot, const Text *text);

// The name of the type with a number, or "" in a process that does not have it. The name is for a text of the run, so it goes into the record of a test.
static const char *name_type(char **table, int64_t type) {
    Text *const *names = get_machine(table)->names;
    if (!names || !names[type]) return "";
    record_slot_name(table, type, names[type]);
    return names[type]->bytes;
}

// The float with the bits `bits`.
static double read_float(int64_t bits) {
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

// The bits of a `Float32` as a `Float64`.
static int64_t read_bits(float number) {
    double wide = number;
    int64_t bits;
    memcpy(&bits, &wide, sizeof bits);
    return bits;
}

_Noreturn static void stop(char **table, int64_t kind, int64_t first, int64_t second);
static size_t get_memory_size(const Machine *run);
static char *allocate_in_region(char **table, int64_t size);
static char *allocate_in_pages(char **table, int64_t size);
// In a profile of the memory, `sample_value`; else NULL. It comes after each place where `end` of the machine becomes the end of the room, and after bytes that count without a call of the machine.
static void (*follow_taken_bytes)(char **table);
// In a run for the list of the values that stay alive, `look_at_live_values`; else NULL. It comes after each search of all memories that did not give up, whose marks are still there.
static void (*follow_search)(char **table);
static int64_t count_method_memory(char **table);
static void start_arena_block(char **table, int64_t limit);
static void start_beside_block(char **table, const char *owner);
static void end_block(char **table, char *data, int64_t type);
static void search_innermost_arena(char **table);
static void set_search_limit(char **table, int64_t size);

// Whether the values of a run lie in pages, as in each run of `call_function`, and not one after the other.
static bool has_pages(const Machine *run) { return run->allocate != allocate_in_region; }

static void write_value_text(char **table, const char *value, char **text, size_t *size);

// Prints the value of a broken `provides` or of a broken condition of a struct, whose address is `value`. The code of the compiler in Julia gives each type the number 0 and has no
// descriptions, so its fault has no value.
static void print_result(char **table, int64_t value) {
    if (*(const int32_t *)((const char *)value - HEADER_SIZE) <= 0) return;
    size_t size;
    write_value_text(table, (const char *)value, &printed_value, &size);
    fault.text = printed_value;
    fault.size = (int64_t)size;
}

// The fault that a `catch` or a `finally` takes, as the numbers of `stop`. Its exception is made there, because only a function with a `try`
// knows the numbers of the types of the exceptions. The text of a call without a method and of a missing C function is in `fault_text`.
static struct {
    int64_t kind, first, second;
} thrown;

static void copy_reason(const Text *reason) { snprintf(fault_text, sizeof fault_text, "%.*s", (int)reason->count, reason->bytes); }

// Takes the fault of a missing form that a handler gets, and the address behind the call that came to it. Only an executable has this function. In each other
// process, a missing form ends the run, because a program could go another way than in Julia, and nobody would see it.
static NoteMissingForm *note_missing_form;
void throw_missing_forms(NoteMissingForm *function) { note_missing_form = function; }

// Whether the run came to something that Julia does and that Giulia does not do yet, or to a limit of Giulia that Julia does not have. Julia computes the power of a float
// with each exponent.
static bool is_missing_form(int64_t kind) {
    return kind == FAULT_NOT_YET || kind == FAULT_LANGUAGE_LIMIT || kind == FAULT_FLOAT_EXPONENT || kind == FAULT_NO_VALUE;
}

// Whether a fault is an exception. `get_exception_type` of `compiler/Condition.gl` has the types of those that are one in each process.
static bool is_exception(int64_t kind) {
    if (is_missing_form(kind)) return note_missing_form;
    switch ((enum FaultKind)kind) {
    case FAULT_DECLARES: case FAULT_MEMORY: case FAULT_UNKNOWN_FUNCTION: case FAULT_NOT_FIXED: case FAULT_WAIT: case FAULT_FILE: case FAULT_CONSTANT: return false;
    default: return true;
    }
}

static int32_t get_type(const void *object) { return *(const int32_t *)((const char *)object - HEADER_SIZE); }

// The call of the last `MethodError`: the values that `make_exception` puts into its `args`, after the type `type` when it is not 0. The text of the reason is
// in `fault_text`.
static struct {
    int64_t type, count, room;
    const char **values;
    char **table;                       // that of the code which gives the values to `throw_refused_call`
    bool has_called;                    // whether the first value that the code gives is the called one
    const int64_t *range_types;         // the types of the language when the call is `first:last`, where the values say what Julia does, or NULL
    bool has_pairs;                     // whether each two values behind the first one are a pair in Julia: a key of an `IOContext` and its value
} refused_call;

// The last type in braces outside of the limit of its type parameter, for a `TypeError` without a value in `thrown`: the symbols of the name before the braces and of the type parameter, a type with the
// print of the `TypeVar` that Julia puts into `expected`, and the type in the braces or the word of a value there.
static struct {
    const Text *func, *parameter;
    int64_t expected, got;
} refused_limit;

// The call of a function with `...` that is a value, with a count of values that has no entry of its own: the entry for each other count, and the count.
static struct {
    char *(*entry)(char **table, const char *const *values, int64_t count);
    int64_t count;
} listed_call __attribute__((used));
static void refuse_range(char **table, int64_t count, const char *const *values, const int64_t *types);

static void note_refused_call(int64_t type, int64_t count) {
    if (count > refused_call.room) {
        refused_call.room = 2 * count + 8;
        refused_call.values = reallocate(refused_call.values, refused_call.room * sizeof *refused_call.values);
    }
    refused_call.type = type;
    refused_call.count = count;
    refused_call.range_types = NULL;
    refused_call.has_pairs = false;
}

// Whether the frame of a call is below the stack pointer of a handler, so that an exception which the handler takes leaves the call. Without a
// handler, an exception leaves each call.
static bool is_left(const void *record, const Handler *handler) { return !handler || (uintptr_t)record < (uintptr_t)handler->registers[2]; }

// Takes away the records of the measures of the calls that an exception leaves. A record lies in the frame of its call, and each frame that the
// exception leaves is below the stack pointer of the handler.
static void leave_measures(Machine *machine, const Handler *handler) {
    for (int64_t group = 0; group < MEASURE_GROUP_COUNT; group++)
        while (machine->active_measures[group] && is_left(machine->active_measures[group], handler))
            machine->active_measures[group] = machine->active_measures[group]->outer;
}

// Takes the computations of constants that an exception leaves out of the list. The next use of such a constant computes it again.
static RARE void leave_constants(Machine *machine, const Handler *handler) {
    while (machine->active_constants && is_left(machine->active_constants, handler)) machine->active_constants = machine->active_constants->outer;
}

// The scoped values.
//
// A `with` writes the address of a value into the list of the run, and the address before goes into the list of the changes. The list has a place for each
// slot that a program can have. Only the pages of the few slots of scoped values use memory.
enum { SCOPED_ROOM = SLOT_LIMIT + 1 };

static ScopedValues main_scoped_values;

// The change is in its list before the address changes, so that a run which the time limit stops between the two leaves nothing behind.
static void set_scoped_value(char **table, int64_t slot, char *value) {
    ScopedValues *scoped = get_machine(table)->scoped_values;
    if (!scoped->values) {
        scoped->values = map_memory(SCOPED_ROOM * sizeof *scoped->values + SCOPED_CHANGE_ROOM * sizeof *scoped->changes, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
        scoped->first_changes = (ScopedChange *)(scoped->values + SCOPED_ROOM);
    }
    // Only the first task has no changes of its own before its first `with`.
    if (!scoped->changes) scoped->changes = scoped->first_changes;
    if (scoped->change_count == scoped->change_room) stop(table, FAULT_STACK, 0, 0);
    scoped->changes[scoped->change_count] = (ScopedChange){value, scoped->values[slot], slot, __builtin_frame_address(0)};
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    scoped->change_count++;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    scoped->values[slot] = value;
}

static __attribute__((noinline)) void take_scoped_value_back(ScopedValues *scoped) {
    const ScopedChange *change = &scoped->changes[scoped->change_count - 1];
    scoped->values[change->slot] = change->before;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    scoped->change_count--;
}

static void leave_scoped_values(char **table, int64_t count) {
    while (count-- > 0) take_scoped_value_back(get_machine(table)->scoped_values);
}

// Takes back the changes of each `with` that an exception leaves, or all changes without a handler.
void leave_scopes(ScopedValues *scoped, const Handler *handler) {
    while (scoped->change_count > 0 && is_left(scoped->changes[scoped->change_count - 1].frame, handler)) take_scoped_value_back(scoped);
}

// The computed constants. `ConstantValue.h` has the rest.

static ConstantValues main_constant_values;

static char *keep_constant(char **table, int64_t slot, char *value);
static RARE void start_constant(char **table, int64_t slot, ConstantRecord *record) {
    Machine *machine = get_machine(table);
    for (const ConstantRecord *other = machine->active_constants; other; other = other->outer)
        if (other->slot == slot) stop(table, FAULT_CONSTANT, slot, CONSTANT_NEEDS_ITSELF);
    *record = (ConstantRecord){slot, machine->active_constants, machine->next};
    machine->active_constants = record;
}

// The values whose conditions wait for a check.
//
// A method puts a value into the list before it changes a part that the condition reads. Its end checks the values that are newer than its start, and a `catch`
// checks those of the calls that the exception left. A call of a method checks the values of the caller too, when the method can get one of them. A loop can touch
// one value many times, so a touch looks at the last entries first, and the run takes the equal entries out when the list becomes long. A value of a struct that can not change lies in the list with its bytes, so the check makes no value in the memory
// of the program. Each task has a list of its own, because an entry names a frame of its stack. `switch_task` changes the list of the machine.
enum { TOUCHED_ROOM = 256 << 20, TOUCHED_LIMIT = 1 << 20, TOUCH_SEARCH_COUNT = 8 };

// The newest entry of an empty list, so that the code can read the number of the newest entry without a test.
static TouchedValue no_touched_value;

static TouchedValues main_touched_values = {.list = {.newest = &no_touched_value}};

static uint64_t mix_word(uint64_t hash, uint64_t word) {
    hash = (hash ^ word) * 0x9e3779b97f4a7c15u;
    return hash ^ hash >> 32;
}

static int64_t get_entry_size(const TouchedValue *entry) { return sizeof *entry + ((entry->size + 7) & -8); }

// The place behind an entry, or the start of the list for the entry of an empty list.
static char *get_touched_end(const TouchedList *list, TouchedValue *entry) { return entry->number ? (char *)entry + get_entry_size(entry) : list->memory; }

static bool is_value_of(const TouchedValue *entry, int64_t type, const char *value) {
    if (entry->header != type) return false;
    return entry->size ? memcmp(entry->value, value, entry->size) == 0 : entry->value == value;
}

static bool is_same_touch(const TouchedValue *entry, const char *mark, const TouchedCondition *condition, int64_t type, const char *value) {
    return entry->mark == mark && entry->condition == condition && is_value_of(entry, type, value);
}

static uint64_t hash_touch(const TouchedValue *entry) {
    uint64_t hash = mix_word((uintptr_t)entry->mark, (uintptr_t)entry->condition);
    if (!entry->size) return mix_word(hash, (uintptr_t)entry->value);
    for (int64_t place = 0; place < entry->size; place += 8) {
        uint64_t word = 0;
        memcpy(&word, entry->value + place, entry->size - place < 8 ? entry->size - place : 8);
        hash = mix_word(hash, word);
    }
    return hash;
}

// Takes out each entry that is equal to a newer one, and each one that needs no check any more. The newer one stays, because a check before a call reads only the
// entries after the last check. The other entries keep their order and their numbers. While a check runs, its entry and the ones before it stay at their places,
// because the check goes on there.
static RARE void drop_equal_touches(TouchedList *list) {
    const char *end = get_touched_end(list, list->newest);
    size_t room = 1024;
    while (room < 2 * (size_t)(end - list->memory) / sizeof(TouchedValue)) room *= 2;
    TouchedValue **found = map_memory(room * sizeof *found, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    for (; list->newest->number && (list->newest->condition || !list->newest->mark); list->newest = list->newest->before) {
        if (!list->newest->condition) continue;
        size_t index = hash_touch(list->newest) & (room - 1);
        while (found[index] && !is_same_touch(found[index], list->newest->mark, list->newest->condition, list->newest->header, list->newest->value)) index = (index + 1) & (room - 1);
        if (found[index]) list->newest->condition = NULL;
        else found[index] = list->newest;
    }
    char *target = get_touched_end(list, list->newest);
    for (char *place = target; place < end;) {
        TouchedValue *entry = (TouchedValue *)place;
        int64_t size = get_entry_size(entry);
        place += size;
        if (!entry->condition) continue;
        TouchedValue *kept = memmove(target, entry, size);
        if (kept->size) kept->value = (char *)(kept + 1);
        kept->before = list->newest;
        list->newest = kept;
        target += size;
    }
    munmap(found, room * sizeof *found);
}

static int32_t get_type(const void *object);
static const TypeDescription *find_description(char **table, int32_t type, const char *value);

// Puts a value into the list, or finds its entry there, and gives the number of the entry. The value needs a check before the next call, also when the last check
// read its entry: the second word of the mark goes back before it.
static int64_t touch_value(char **table, int64_t *mark, const TouchedCondition *condition, char *value) {
    TouchedValues *touched = get_machine(table)->touched_values;
    TouchedList *list = &touched->list;
    const int64_t type = condition->type ? condition->type : get_type(value);
    const int64_t value_size = condition->size < 0 ? find_description(table, (int32_t)type, value)->size : condition->size;
    const TouchedValue *other = list->newest;
    for (int count = 0; other->number && count < TOUCH_SEARCH_COUNT; count++, other = other->before) {
        if (!is_same_touch(other, (const char *)mark, condition, type, value)) continue;
        if (mark[1] >= other->number) mark[1] = other->number - 1;
        return other->number;
    }
    if (!list->memory) {
        list->memory = map_memory(TOUCHED_ROOM, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
        list->limit = TOUCHED_LIMIT;
    }
    int64_t size = sizeof(TouchedValue) + ((value_size + 7) & -8);
    if (get_touched_end(list, list->newest) + size > list->memory + list->limit) {
        drop_equal_touches(list);
        int64_t used = get_touched_end(list, list->newest) - list->memory;
        while (list->limit < 2 * used + size && list->limit < TOUCHED_ROOM) list->limit *= 2;
        if (used + size > list->limit) stop(table, FAULT_MEMORY, 0, 0);
    }
    TouchedValue *entry = (TouchedValue *)get_touched_end(list, list->newest);
    *entry = (TouchedValue){list->newest, (const char *)mark, condition, value, value_size, ++touched->last_number, type};
    if (value_size) entry->value = memcpy(entry + 1, value, value_size);
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    list->newest = entry;
    return entry->number;
}

// Takes note of the checks that an exception ends. The entry of such a check has no condition, and its mark lies in the frame of the check. No other entry of the
// same value needs a check then, also none of a method that still runs: the run names a broken value one time, and says nothing more about it until a method puts
// it into the list again. An entry that needs no check has neither a mark nor a condition. The bytes of the ended entry stay until the next touch of a value, and
// each `catch` and each `finally` takes the exception with its value before.
static void leave_touched_values(const TouchedList *list, const Handler *handler) {
    int64_t oldest = (int64_t)handler->registers[0] + 1;
    if (oldest < 1) oldest = 1;
    for (TouchedValue *ended = list->newest; ended->number >= oldest; ended = ended->before) {
        if (ended->condition || !ended->mark || !is_left(ended->mark, handler)) continue;
        ended->mark = NULL;
        for (TouchedValue *other = list->newest; other->number; other = other->before)
            if (other->condition && is_value_of(other, ended->header, ended->value)) {
                other->condition = NULL;
                other->mark = NULL;
            }
    }
}

// Takes the values of the task that runs out of its list, up to one whose condition is false, and gives the address of this one, or NULL. `fault` gets the
// first number of its fault. An exception left the function of the task, so no frame checks them. The caller must have a handler, because a condition can
// throw. While a condition runs, its entry stays in the list without a condition, as in a check of the code.
const char *find_broken_value(char **table, int64_t *fault) {
    TouchedList *list = &get_machine(table)->touched_values->list;
    for (; list->newest->number; list->newest = list->newest->before) {
        TouchedValue *entry = list->newest;
        const TouchedCondition *condition = entry->condition;
        if (!condition) continue;
        entry->condition = NULL;
        entry->mark = __builtin_frame_address(0);
        uint8_t (*is_good)(char **, char *) = (uint8_t (*)(char **, char *))table[condition->entry];
        if (is_good(table, entry->value) & 1) continue;
        *fault = *(const int64_t *)condition;
        return entry->value;
    }
    return NULL;
}

// An empty list with the memory of an old one. The system gets back the pages of a long one.
TouchedList make_touched_list(TouchedList old) {
    if (old.limit > TOUCHED_LIMIT) madvise(old.memory + TOUCHED_LIMIT, old.limit - TOUCHED_LIMIT, MADV_DONTNEED);
    return (TouchedList){.newest = &no_touched_value, .memory = old.memory, .limit = old.memory ? TOUCHED_LIMIT : 0};
}

void free_touched_list(TouchedList *list) {
    if (list->memory) munmap(list->memory, TOUCHED_ROOM);
    *list = (TouchedList){.newest = &no_touched_value};
}

void clear_touched_values(TouchedValues *touched) { *touched = (TouchedValues){.list = make_touched_list(touched->list)}; }

// Takes the calls of a traced run that an exception leaves out of the open calls of the task.
static void leave_calls(TaskRecord *record, const Handler *handler) {
    while (record->call && is_left(record->call, handler)) record->call = record->call->caller;
}

static void leave_blocks(char **table, const Handler *handler);

// Continues the run at the handler of the last `try` that waits, as `llvm.eh.sjlj.longjmp` does: with the stack pointer of its third word, and at
// the place of its second word. The code there reads no other register.
_Noreturn static void jump_to_handler(char **table) {
    Machine *machine = get_machine(table);
    Handler *handler = machine->handler;
    machine->handler = get_handler_before(handler);
    leave_measures(machine, handler);
    leave_constants(machine, handler);
    leave_scopes(machine->scoped_values, handler);
    leave_touched_values(&machine->touched_values->list, handler);
    leave_calls(machine->tasks->current, handler);
    if (machine->blocks) leave_blocks(table, handler);
    __asm__ volatile("movq 8(%0), %%rcx\n\tmovq 16(%0), %%rsp\n\tjmpq *%%rcx" : : "a"(handler) : "rcx", "memory");
    __builtin_unreachable();
}

// The calls that waited at the last throw: from the call that threw to the function with the handler, or to the start of the run without a handler.
static WaitingCalls thrown_calls;

// The code of the program that reads the tables of the calls, or NULL. Without tables, each list is empty.
static AddWaitingCalls *read_waiting_calls;
static bool lists_each_fault;

static void add_calls(WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end) {
    if (read_waiting_calls) read_waiting_calls(list, instruction, is_waiting, stack, end);
}

// The name of the type of the exception of a fault, as `get_exception_type` of `compiler/Condition.gl` gives it.
static const char *get_exception_name(int64_t kind) {
    switch ((enum FaultKind)kind) {
    case FAULT_ERROR: case FAULT_C_FUNCTION: return "ErrorException";
    case FAULT_INDEX: case FAULT_TEXT_BOUNDS: case FAULT_FIELD_BOUNDS: return "BoundsError";
    case FAULT_TEXT_INDEX: return "StringIndexError";
    case FAULT_DIVISION: return "DivideError";
    case FAULT_NUMBER: case FAULT_FLOAT: return "InexactError";
    case FAULT_SQRT: case FAULT_EXPONENT: return "DomainError";
    case FAULT_EMPTY_ARRAY: case FAULT_SYMBOL: case FAULT_ARGUMENT: case FAULT_NO_NUMBER: return "ArgumentError";
    case FAULT_OVERFLOW: return "OverflowError";
    case FAULT_CODE_POINT: return "Base.CodePointError{UInt32}";
    case FAULT_CHARACTER: return "Base.InvalidCharError{Char}";
    case FAULT_METHOD: return "MethodError";
    case FAULT_TYPE: return "TypeError";
    case FAULT_FIELD: return "FieldError";
    case FAULT_STACK: return "StackOverflowError";
    case FAULT_UNDEFINED: return "UndefRefError";
    case FAULT_VARIABLE: return "UndefVarError";
    case FAULT_REQUIRES: case FAULT_PROVIDES: case FAULT_MAINTAINS: return "ConditionError";
    default: return "";
    }
}

// Marks a type whose description a function of the machine read for the program, so a kept result of a test goes when the type gets another description.
static void mark_type(char **table, int64_t type) { *((char *)table - type) = 1; }

_Noreturn static void end_run(char **table, int64_t kind, int64_t first, int64_t second);
typedef struct TypeReads TypeReads;
static bool is_accepted(char **table, int64_t type, const int64_t *accepted, int64_t count, TypeReads *reads);

// Takes away the records of the calls that an exception leaves and that declare which exceptions can leave them. The run ends at the first one whose
// declaration does not name the type of the exception. `exception` is the value of a `throw`, or NULL for the exception of a fault.
static void leave_throws(char **table, int64_t kind, const char *exception) {
    Machine *machine = get_machine(table);
    while (machine->active_throws && is_left(machine->active_throws, machine->handler)) {
        const ThrowsDeclaration *declaration = machine->active_throws->declaration;
        machine->active_throws = machine->active_throws->outer;
        if (!exception && declaration->kinds >> kind & 1) continue;
        const char *name = get_exception_name(kind);
        if (exception) {
            int64_t type = *(const int32_t *)(exception - HEADER_SIZE);
            mark_type(table, type);
            if (is_accepted(table, type, declaration->types, declaration->count, NULL)) continue;
            name = name_type(table, type);
        }
        end_run(table, FAULT_DECLARES, declaration->slot + FACT_THROWS_NOTHING * CONDITION_PLACE_UNIT, (int64_t)name);
    }
}


// The name of the type of a value of an open type, as the program shows it, in a text that lives until the next call.
static const char *get_type_name(char **table, int64_t value) {
    static char *name;
    free(name);
    name = make_type_name(table, (const char *)value);
    return name ? name : "of an unknown type";
}

// Whether Julia has a method of a function of the language for a count of values that no entry has, such as `+` of three numbers. In Julia, `print` takes each count, and
// `show` takes one value and writes it to the output of the program.
static bool has_julia_count(const char *type_name, int64_t count) {
    if (strcmp(type_name, "typeof(print)") == 0) return count != 2;
    if (strcmp(type_name, "typeof(show)") == 0) return count == 1;
    static const char *const many[] = {"typeof(+)", "typeof(*)", "typeof(&)", "typeof(|)", "typeof(xor)", "typeof(push!)"};
    for (size_t index = 0; index < sizeof many / sizeof many[0]; index++)
        if (count > 2 && strcmp(type_name, many[index]) == 0) return true;
    return false;
}

// Whether a function of the language that can be a value takes keywords in Julia.
static bool has_julia_keywords(const char *type_name) {
    return strcmp(type_name, "typeof(showerror)") == 0 || strcmp(type_name, "typeof(round)") == 0;
}

// The number at the start of a text, such as a variable of the environment, or 0 without one. It is not `atoll`: with `_GNU_SOURCE`, the headers of the C library 2.38
// make it `__isoc23_strtoll`, and an executable then does not start with an older C library.
int64_t read_count(const char *text) {
    int64_t count = 0;
    for (; text != NULL && *text >= '0' && *text <= '9'; text++) count = 10 * count + (*text - '0');
    return count;
}

// The text of `showerror` for a `MethodError`, behind the name of the exception, as Julia writes it: `no method matching area(::Int64)`. In the place of each name
// stands a mark with the form of the name and with the number of its slot. `open_method_text` puts the names there when the program reads the text. So only a
// run that reads it needs the names, and the record of a test has only the names that the test reads.
enum NameForm {
    NAME_WHOLE,                         // the name of a type; a mark of `make_type_mark` has this form too
    NAME_CALLED,                        // the name of a type as that of a called value: `area` for `typeof(area)`, or `(::Adder)`
    NAME_FUNCTION, NAME_CALL, NAME_KEYWORDS     // a line of the names of a block `methods f(T)`, as `make_call_text` of the compiler gives them
};
typedef struct {
    size_t size;
    char bytes[4000];
} MethodText;
static LARGE_TABLE(method_text) MethodText method_text;     // of the last fault

static RARE void add_method_text(MethodText *text, const char *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    size_t room = sizeof text->bytes - text->size;
    size_t size = (size_t)vsnprintf(text->bytes + text->size, room, format, arguments);
    va_end(arguments);
    text->size += size < room ? size : room - 1;
}

static RARE void start_method_text(const char *start) {
    method_text.size = 0;
    add_method_text(&method_text, "%s", start);
}

static RARE void add_name_mark(int64_t slot, enum NameForm form) { add_method_text(&method_text, "\1%d%" PRId64 "\2", form, slot); }

// The bit in the type of a value of a call, when this value is a type and a method can have a type such as `Type{Label}`. The other bits are those of its address in the code of
// the call, and the numbers of its type, such as `DataType`, and of the type itself in the comparisons, as `read_type_values` gives them. The word of a value in braces, such as the
// 1 of `AbstractArray{Int,1}`, has this bit and one more of the bits 60 and 61 (`is_part_value`).
static const int64_t TYPE_VALUE_MARK = (int64_t)1 << 62;
static bool is_type_value(int64_t type) { return type >> 60 == 4; }

// The type number of `Val`, from the block of the last selection with a method that has a type such as `Type{Label}` or `Val{:dark}`.
static int64_t selected_val_type;

static RARE void add_val_text(MethodText *text, int64_t key) {
    if (get_val_kind(key) == VAL_NUMBER) {
        add_method_text(text, "Val{%" PRId64 "}", get_val_word(key));
    } else if (get_val_kind(key) == VAL_BOOL) {
        add_method_text(text, "Val{%s}", get_val_word(key) ? "true" : "false");
    } else {
        size_t size;
        char *symbol = make_symbol_text((const Text *)get_val_word(key), &size);
        add_method_text(text, "Val{%.*s}", (int)size, symbol);
        free(symbol);
    }
}

static RARE void add_argument_type(int64_t type) {
    add_method_text(&method_text, method_text.bytes[method_text.size - 1] == '(' ? "::" : ", ::");
    if (is_part_value(type)) {
        add_val_text(&method_text, type);
        return;
    }
    if (is_type_value(type)) add_method_text(&method_text, "Type{");
    add_name_mark((uint32_t)type, NAME_WHOLE);
    if (is_type_value(type)) add_method_text(&method_text, "}");
}

// The same for the type of a value. The mark of a tuple has the types of its parts.
static RARE void add_value_type(char **table, const char *value) {
    char *mark = make_type_mark(table, value);
    add_method_text(&method_text, "%s", mark);
    free(mark);
}

static RARE void add_value_argument(char **table, const char *value) {
    add_method_text(&method_text, method_text.bytes[method_text.size - 1] == '(' ? "::" : ", ::");
    add_value_type(table, value);
}

// The start of the text for a call that no method takes, and the start of the reason of a call of a type, behind which `finish_method_text` writes the call from that text.
static const char METHOD_TEXT_START[] = "no method matching ";
static const char TYPE_CALL_REASON[] = "no method fits the call ";

static const int64_t *find_call_list(char **table, const char *called);

// Starts the text for the call of a value. A text that ends with a `(` still needs the types of the values (`finish_method_text`).
static RARE void start_call_text(char **table, const char *called) {
    int64_t type = get_type(called);
    if (find_julia_part((const TypeDescription *)table[type])->kind == VALUE_DATA_TYPE) {
        start_method_text(METHOD_TEXT_START);
        add_name_mark(find_julia_part(*(const TypeDescription *const *)called)->type, NAME_WHOLE);
        add_method_text(&method_text, "(");
        return;
    }
    if (!find_call_list(table, called)) {
        start_method_text("objects of type ");
        add_value_type(table, called);
        add_method_text(&method_text, " are not callable.");
        return;
    }
    start_method_text("no method matching ");
    add_name_mark(type, NAME_CALLED);
    add_method_text(&method_text, "(");
}

// The same for a call in the code for one list of types. `called` is the slot of the block of the call, or minus the slot of the type of a called value that has no
// method.
static RARE void start_refused_text(int64_t called) {
    if (called < 0) {
        start_method_text("objects of type ");
        add_name_mark(-called, NAME_WHOLE);
        add_method_text(&method_text, " are not callable.");
        return;
    }
    start_method_text("no method matching ");
    add_name_mark(-called, NAME_FUNCTION);
    add_method_text(&method_text, "(");
}

// Writes the text for a value that Julia can not change into the type `type`.
static RARE void write_conversion_text(char **table, const char *value, int64_t type) {
    start_method_text("Cannot `convert` an object of type ");
    add_value_type(table, value);
    add_method_text(&method_text, " to an object of type ");
    add_name_mark(type, NAME_WHOLE);
}

// Adds the names and the types of the keywords of a call, which are in a tuple with names, and the end of the call.
static RARE void add_keyword_types(char **table, const Tuple *keywords);

// Whether the text needs the keywords of the call, whose names only the run knows.
static bool needs_keywords(void) { return method_text.size > 0 && method_text.bytes[method_text.size - 1] == ';'; }

// Ends such a text with the types of the values of the refused call.
static RARE void add_call_types(char **table) {
    int64_t single_count = refused_call.has_pairs ? 1 : refused_call.count;
    for (int64_t index = 0; index < single_count; index++) add_value_argument(table, refused_call.values[index]);
    for (int64_t index = single_count; index < refused_call.count; index += 2) {
        add_method_text(&method_text, ", ::Pair{");
        add_value_type(table, refused_call.values[index]);
        add_method_text(&method_text, ", ");
        add_value_type(table, refused_call.values[index + 1]);
        add_method_text(&method_text, "}");
    }
    add_method_text(&method_text, ")");
}

static RARE const MethodText *open_method_text(char **table, const char *marked);

// Ends the text of a refused call when it still needs the types of the values, and the reason when it still needs the call. Each other text stays as it is.
static RARE void finish_method_text(char **table) {
    if (method_text.size > 0 && method_text.bytes[method_text.size - 1] == '(') add_call_types(table);
    if (strcmp(fault_text, TYPE_CALL_REASON) != 0) return;
    const char *call = get_machine(table)->names ? open_method_text(table, method_text.bytes)->bytes + sizeof METHOD_TEXT_START - 1 : "of a type with the types of its values";
    snprintf(fault_text, sizeof fault_text, "%s%s", TYPE_CALL_REASON, call);
}

// Writes the reason of a call of `print` as a value with two values and no output, which Julia writes to the output of the program, and returns the kind of the fault.
static int64_t write_output_reason(void) {
    snprintf(fault_text, sizeof fault_text, "Giulia has no call of typeof(print) with a first value that is no `IO` yet, and Julia has one");
    return FAULT_LANGUAGE_LIMIT;
}

// Whether a called value is a type.
static bool is_called_type(char **table, const char *called) { return find_julia_part((const TypeDescription *)table[get_type(called)])->kind == VALUE_DATA_TYPE; }

// In a program with new code, this function of `NewCode.h` makes the machine code or the block of a slot that waits for its first use.
static char *(*fill_entry)(int64_t slot, char **table);

// The block of a slot that the code of the run does not always have, or NULL. The table can end before the slot.
static const int64_t *find_unmarked_block(char **table, int64_t slot) {
    const Machine *run = (const Machine *)table[0];
    if (slot < 1 || slot > run->name_count || !table[slot] || table[slot] == run->missing_entry) return NULL;
    if (fill_entry) fill_entry(slot, table);
    return (const int64_t *)table[slot];
}

// Such a block, for example `calls Label`, with the mark that a test read it.
static const int64_t *find_kept_block(char **table, int64_t slot) {
    const int64_t *block = find_unmarked_block(table, slot);
    if (block) ((char *)table)[-slot] = 1;
    return block;
}

static const int64_t *find_made_calls(char **table, int64_t type);

// The list of the calls of a value: their count, and for each one the count of its values, or a `CallMark`, and the slot of its entry. NULL when no call takes the value. The list of a
// type as a value is a block of its own (`compiler/TypeCall.gl`).
static const int64_t *find_call_list(char **table, const char *called) {
    const TypeDescription *description = (const TypeDescription *)table[get_type(called)];
    if (is_called_type(table, called)) {
        const TypeDescription *type = *(const TypeDescription *const *)called;
        mark_type(table, find_julia_part(type)->type);
        return find_kept_block(table, type->constructors);
    }
    return description->calls_place ? (const int64_t *)((const char *)description + description->calls_place) : find_made_calls(table, get_type(called));
}

// Ends a run at the call of a type that only the run makes, when a constructor such as `Box{T}(items...)` can take the values. The language has no such call yet.
_Noreturn static RARE void stop_at_list_constructor(char **table) {
    snprintf(fault_text, sizeof fault_text, "a call of a type that only the run knows is not in the language yet when its constructor takes any number of values");
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// The entry of a value for a count of values or for a `CallMark`, or NULL. A mark with the slot 0 is a constructor of a type that only the run makes, which the language can not call yet. Behind
// `CALL_WITH_FEWER` stands no entry: the result only says that the list has this mark.
static char *find_marked_entry(char **table, const char *called, int64_t count) {
    const int64_t *calls = find_call_list(table, called);
    for (int64_t index = 0; calls && index < calls[0]; index++) {
        if (calls[1 + 2 * index] != count) continue;
        if (calls[2 + 2 * index] || count == CALL_WITH_FEWER) return table[calls[2 + 2 * index]];
        stop_at_list_constructor(table);
    }
    return NULL;
}

// Whether a value has an entry of its own for a count of values. An executable can have left out the code of this entry.
static bool takes_count(char **table, const char *called, int64_t count) {
    const int64_t *calls = find_call_list(table, called);
    for (int64_t index = 0; calls && index < calls[0]; index++)
        if (calls[1 + 2 * index] == count) return true;
    return false;
}

// Writes the reason of the call of a value that takes no such values, or not this count of them, and returns the kind of the fault.
static int64_t write_call_reason(char **table, int64_t called, int64_t count, bool fits_count) {
    int64_t type = *(const int32_t *)((const char *)called - HEADER_SIZE);
    int64_t kind = find_julia_part((const TypeDescription *)table[type])->kind;
    const char *name = get_type_name(table, called);
    if (kind == VALUE_FUNCTION && fits_count && has_julia_count(name, count)) {
        snprintf(fault_text, sizeof fault_text, "Giulia has no call of %s with %" PRId64 " %s yet, and Julia has one", name, count, count == 1 ? "value" : "values");
        return FAULT_LANGUAGE_LIMIT;
    }
    if (kind == VALUE_FUNCTION && !fits_count && strcmp(name, "typeof(print)") == 0) return write_output_reason();
    if (kind == VALUE_DATA_TYPE && (!find_call_list(table, (const char *)called) || find_marked_entry(table, (const char *)called, CALL_WITH_FEWER))) {
        const TypeDescription *called_type = *(const TypeDescription *const *)called;
        snprintf(fault_text, sizeof fault_text, "Giulia has no call of the type %.200s that only the run knows yet, and Julia has one", name_type(table, find_julia_part(called_type)->type));
        return FAULT_LANGUAGE_LIMIT;
    }
    start_call_text(table, (const char *)called);
    if (kind == VALUE_DATA_TYPE)
        snprintf(fault_text, sizeof fault_text, "%s", TYPE_CALL_REASON);
    else if (kind != VALUE_FUNCTION)
        snprintf(fault_text, sizeof fault_text, "no method fits the call of a value of the type %s, which is no function", name);
    else if (!fits_count)
        snprintf(fault_text, sizeof fault_text, "no method fits the call of %s with the types of its values", name);
    else
        snprintf(fault_text, sizeof fault_text, "no method fits the call of %s with %" PRId64 " %s", name, count, count == 1 ? "value" : "values");
    return FAULT_METHOD;
}

// Whether an address is that of a tuple in the place of an open type. In the machine code of the compiler, each value has the type number 0.
static bool is_tuple(char **table, const char *value) {
    int32_t type = get_type(value);
    return type != 0 && ((const TypeDescription *)table[type])->kind == DESCRIPTION_TUPLE;
}

static bool is_named_tuple(char **table, const char *value) {
    return is_tuple(table, value) && has_part_names(find_julia_part((const TypeDescription *)table[*(const int32_t *)(value - HEADER_SIZE)]));
}

// How many parts a program sees in a tuple in the place of an open type.
static int64_t count_shown_parts(char **table, const Tuple *tuple) {
    int32_t type = *(const int32_t *)((const char *)tuple - HEADER_SIZE);
    bool has_names = has_part_names(find_julia_part((const TypeDescription *)table[type]));
    return has_names && tuple->count > 0 ? tuple->count - 1 : tuple->count;
}

// Each function of the machine that the code calls keeps the stack pointer of its start here, where the return address lies.
__attribute__((visibility("hidden"))) const char *const *entry_stack;

// The end of the calls that a throw leaves: the stack pointer of the function with the handler, or NULL for the start of the run.
static const char *get_throw_end(const Handler *handler) { return handler ? handler->registers[2] : NULL; }

// Whether a `catch` takes the exception that a throw in an executable gives to a handler. A program can throw often, so such a throw makes no list and keeps only the
// first words of the stack (`keep_first_words`). Each other throw ends the run or the task, after each `finally`.
static inline __attribute__((always_inline)) bool keeps_first_words(const Handler *handler) {
    if (!lists_each_fault) return false;
    while (handler && !has_catch(handler)) handler = get_handler_before(handler);
    return handler;
}

// The count of a list that has only the first words of the stack, from the return address of the call that threw on. The words lie between the places of two words, so a
// search for free memory in a frame with a copy of the list finds no address in it.
enum { ONLY_FIRST_WORDS = -1, FIRST_WORD_COUNT = 4, FIRST_WORDS_PLACE = 4 };

// The code wrote the first words just before, each one by itself. A read of two of them at once would have to wait for both writes, so the reads are volatile.
static inline __attribute__((always_inline)) void keep_first_words(WaitingCalls *list, const void *words) {
    list->count = ONLY_FIRST_WORDS;
#pragma GCC unroll 4
    for (int index = 0; index < FIRST_WORD_COUNT; index++) {
        const char *word = ((const char *const volatile *)words)[index];
        memcpy((char *)list->calls + FIRST_WORDS_PLACE + index * sizeof word, &word, sizeof word);
    }
}

// Lists the calls of a throw. The code that throws called the machine last.
static void list_thrown_calls(const Handler *handler) {
    if (keeps_first_words(handler)) {
        keep_first_words(&thrown_calls, entry_stack);
    } else {
        thrown_calls.count = 0;
        add_calls(&thrown_calls, *entry_stack - 1, true, entry_stack + 1, get_throw_end(handler));
    }
}

// The calls of a list that a `catch` or a `finally` kept, and then the calls that wait for its function, up to the function with the handler. The kept list ends
// with the call in this function, so the function itself is not in the list a second time. When the list has only the first words of the stack, it gives the calls
// whose frames lie in these words. Nobody knows the calls between them and the function, so the call in the function has a negative number.
static RARE void continue_calls(WaitingCalls *list, const WaitingCalls *kept, const Handler *handler) {
    bool has_gap = kept->count == ONLY_FIRST_WORDS;
    *list = *kept;
    if (has_gap) {
        const char *words[FIRST_WORD_COUNT];
        memcpy(words, (const char *)kept->calls + FIRST_WORDS_PLACE, sizeof words);
        list->count = 0;
        add_calls(list, words[0] - 1, true, words + 1, (const char *)(words + FIRST_WORD_COUNT));
    }
    int64_t index = list->count;
    add_calls(list, *entry_stack - 1, has_gap, entry_stack + 1, get_throw_end(handler));
    if (has_gap) list->calls[index].call *= -1;
}

// Lists the calls of each task that waits. The task that runs called the machine last, and each other one called it before the switch to the next task.
static RARE void list_waiting_tasks(const TaskLine *tasks, WaitingTasks *list) {
    if (!read_waiting_calls) return;
    const TaskRecord *oldest = tasks->records, *first = &tasks->first_record;
    while (oldest && oldest->next) oldest = oldest->next;
    for (const TaskRecord *record = first; record; record = record == first ? oldest : record->before) {
        const char *const *entry = record == tasks->current ? entry_stack : record->entry_stack;
        if (list->count < WAITING_TASK_LIMIT) add_calls(&list->calls[list->count], *entry - 1, true, entry + 1, record->stack.end);
        list->count++;
    }
}

// The exceptions that need no memory of the run: a full stack, and the stop by a person. Each one is one value for the process, outside of the region.
static const char FULL_STACK_TYPE[] = "StackOverflowError", INTERRUPT_TYPE[] = "InterruptException";
static const char MISSING_FORM_TYPE[] = "MissingFormError";
typedef struct { _Alignas(8) char header[HEADER_SIZE]; char data[8]; } EmptyException;
static EmptyException full_stack_exception, interrupt_exception;
static int64_t get_program_type(int64_t type);
static int64_t count_few_elements(char **table, char *value);
static int64_t get_type_place(char **table, int64_t type);
static void check_type_value(char **table, int64_t type);

// The bytes that the name of the type of a thrown tuple can have in the text of a fault.
enum { TUPLE_NAME_LIMIT = 200 };

// Writes the reason of a run with a type parameter outside of its limit.
static RARE void write_limit_text(char **table) {
    const int64_t got = refused_limit.got;
    char number[24];
    snprintf(number, sizeof number, "%" PRId64, is_part_value(got) ? get_val_word(got) : 0);
    const char *text = !is_part_value(got) ? name_type(table, got) : get_val_kind(got) == VAL_NUMBER ? number : get_val_word(got) ? "true" : "false";
    snprintf(fault_text, sizeof fault_text, "the braces of %.80s have %.120s, and the limit there is %.120s", refused_limit.func->bytes, text, name_type(table, refused_limit.expected));
}

// Writes the reason of a run that read a field which a `new` left without a value.
static RARE void write_undefined_text(char **table, int64_t type, const char *name, int64_t size) {
    snprintf(fault_text, sizeof fault_text, "the program reads the field `%.*s` of %s before its first write", (int)size, name, name_type(table, type));
}

// Writes the fault of a run, which keeps the numbers that its reason needs: none for `error`, whose text is the reason, and the slot of the method with the
// place of the condition for a broken condition, whose text is the value of the method or "". A broken condition of a struct has the value of the struct
// as its text. A broken declaration keeps the slot of the method with
// the number of the fact, and its text is the name of the function that the run called or of the type of the exception that left the method, or ""
// when the run changed an argument.
static RARE void write_fault(char **table, int64_t kind, int64_t first, int64_t second) {
    fault = (Fault){.kind = kind, .first = first, .second = second, .text = fault_text, .size = 0};
    // The fault of a constant has its list already, because its write can come from a signal.
    if (lists_each_fault && !is_exception(kind) && kind != FAULT_WAIT && kind != FAULT_CONSTANT) list_thrown_calls(NULL);
    if (is_exception(kind) || kind == FAULT_CONSTANT || lists_each_fault) fault.calls = thrown_calls;
    if (kind == FAULT_WAIT) list_waiting_tasks(get_machine(table)->tasks, &fault.tasks);
    switch ((enum FaultKind)kind) {
    case FAULT_ERROR:
    case FAULT_NO_NUMBER:
    case FAULT_OVERFLOW:
    case FAULT_NOT_YET: {
        const Text *text = (const Text *)first;
        if (!text) {                    // `stop_match` of `runtime/TypeMatch.h` put the reason into `fault_text`
            set_fault(strlen(fault_text));
            break;
        }
        fault.text = text->bytes;
        fault.size = text->count;
        fault.first = 0;
        break;
    }
    case FAULT_INDEX:
    case FAULT_TEXT_BOUNDS:
        fault.second = kind == FAULT_TEXT_BOUNDS ? ((const Text *)second)->count : count_few_elements(table, (char *)second);
        set_fault(sprintf(fault_text, "the index %" PRId64 " is outside, the number of elements is %" PRId64, first, fault.second));
        break;
    case FAULT_DIVISION: set_fault(sprintf(fault_text, "a division by zero, or the smallest number divided by -1")); break;
    case FAULT_NUMBER: set_fault(sprintf(fault_text, "the number %" PRId64 " does not fit into the type", first)); break;
    case FAULT_FLOAT: {
        char number[40];
        bool is_single = second % 2;
        number[write_float_text(number, read_float(first), is_single, true, is_single ? 'f' : 'e', false)] = 0;
        set_fault(sprintf(fault_text, "the number %s does not fit into the type", number));
        break;
    }
    case FAULT_SQRT: {
        char number[40];
        number[write_float_text(number, read_float(first), second, true, second ? 'f' : 'e', false)] = 0;
        set_fault(sprintf(fault_text, "`sqrt` of the negative number %s", number));
        break;
    }
    case FAULT_EXPONENT: set_fault(sprintf(fault_text, "the negative exponent %" PRId64 " of a whole number that is not 1 or -1", first)); break;
    case FAULT_FLOAT_EXPONENT:
        set_fault(sprintf(fault_text, "the exponent %" PRId64 " of a float is outside of -4096 to 24576, where Julia computes the power with "
                          "`log` and `exp`, which the language does not have", first));
        break;
    case FAULT_CODE_POINT: set_fault(sprintf(fault_text, "the code point %" PRId64 " is too large for a character", first)); break;
    case FAULT_CHARACTER: {
        char character[24];
        character[write_character_text(character, (uint32_t)first)] = 0;
        set_fault(sprintf(fault_text, "the character %s has no code point, because its bytes are no UTF-8", character));
        break;
    }
    case FAULT_TEXT_INDEX:
        fault.second = ((const Text *)second)->count;
        set_fault(sprintf(fault_text, "the byte %" PRId64 " of the text is in the middle of a character", first));
        break;
    case FAULT_SYMBOL: set_fault(sprintf(fault_text, "the text of a symbol has a byte 0")); break;
    case FAULT_EMPTY_ARRAY: set_fault(sprintf(fault_text, "`pop!` or `popfirst!` of an array without elements")); break;
    case FAULT_ARGUMENT:
        if (first == ARGUMENT_INDEX) set_fault(strlen(fault_text));
        else if (first == ARGUMENT_NO_VALUE) set_fault(sprintf(fault_text, "cannot convert a value to Union{} for assignment"));
        else set_fault(sprintf(fault_text, first == ARGUMENT_STEP ? "the step of the loop is 0" : first == ARGUMENT_FIELDS ? "the type has no definite number of fields" :
                               "the count of a new array is negative or too large"));
        break;
    case FAULT_UNDEFINED:
        if (first > 0) {
            const Text *name = get_machine(table)->names[second];
            record_slot_name(table, second, name);
            write_undefined_text(table, first, name->bytes, name->count);
        } else if (first != UNDEFINED_FIELD) sprintf(fault_text, "the program reads an element %s before its first write", first ? "or a field" : "of an array");
        set_fault(strlen(fault_text));
        fault.first = fault.second = 0;
        break;
    case FAULT_VARIABLE: {
        const Text *name = (const Text *)first;
        const char *form = second ? "the call leaves the type parameter `%.*s` without a type, and the program uses it" : "the program reads the variable `%.*s` before it has a value";
        snprintf(fault_text, sizeof fault_text, form, (int)(name->count < 200 ? name->count : 200), name->bytes);
        set_fault(strlen(fault_text));
        fault.first = fault.second = 0;
        break;
    }
    case FAULT_NULL_ADDRESS: set_fault(sprintf(fault_text, "`unsafe_string` of the null address")); break;
    case FAULT_REQUIRES: break;
    case FAULT_PROVIDES:
    case FAULT_MAINTAINS:
        print_result(table, second);
        fault.second = 0;
        break;
    case FAULT_MEMORY:
        if (first) set_fault(sprintf(fault_text, "the run used %zu bytes of memory, and the system has only %" PRId64 " more for it", get_used_memory(), second));
        else set_fault(sprintf(fault_text, "the run used %zu bytes of memory", get_memory_size(get_machine(table))));
        break;
    case FAULT_C_FUNCTION: set_fault(strlen(fault_text)); break;
    case FAULT_METHOD:
        if (first) copy_reason((const Text *)first);
        set_fault(strlen(fault_text));
        fault.first = 0;
        break;
    case FAULT_FIELD: {
        fault.first = fault.second = 0;
        int size = snprintf(fault_text, sizeof fault_text, "a value of %s has no field %s", name_type(table, first), ((const Text *)second)->bytes);
        set_fault(size < (int)sizeof fault_text ? size : (int)sizeof fault_text - 1);
        break;
    }
    case FAULT_FIELD_BOUNDS:
        fault.first = fault.second = 0;
        snprintf(fault_text, sizeof fault_text, "a value of %s has no field %" PRId64, second < 0 ? "DataType" : name_type(table, get_type((const char *)second)), first);
        set_fault(strlen(fault_text));
        break;
    case FAULT_STACK: set_fault(sprintf(fault_text, "the stack is full")); break;
    case FAULT_TYPE: {
        const char *type = second > 0 ? name_type(table, second) : "";
        if (!first)
            write_limit_text(table);
        else if (second < 0)
            snprintf(fault_text, sizeof fault_text, "non-boolean (%s) used in boolean context", get_type_name(table, first));
        else
            snprintf(fault_text, sizeof fault_text, "the value has the type %s, and its place needs a value of the type %s", get_type_name(table, first),
                     *type ? type : "of an unknown type");
        set_fault(strlen(fault_text));
        fault.first = fault.second = 0;
        break;
    }
    case FAULT_LANGUAGE_LIMIT: case FAULT_FILE: set_fault(strlen(fault_text)); break;
    case FAULT_WAIT: set_fault(sprintf(fault_text, "each task waits for another one")); break;
    case FAULT_CONSTANT:
        set_fault(0);
        fault.first = first + second * CONDITION_PLACE_UNIT;
        fault.second = 0;
        break;
    case FAULT_NO_VALUE: set_fault(sprintf(fault_text, "the called function gives no value, and the place of its call needs one")); break;
    case FAULT_UNKNOWN_FUNCTION: set_fault(sprintf(fault_text, "the run called a function that the test did not call before")); break;
    case FAULT_NOT_FIXED: set_fault(sprintf(fault_text, "`free_address!` of a value that is not fixed")); break;
    case FAULT_DECLARES:
        if (!second && first / CONDITION_PLACE_UNIT == FACT_SAME_RESULT) second = (int64_t)"getproperty(WeakRef, :value)";      // as Julia names a read
        set_fault(second ? snprintf(fault_text, sizeof fault_text, "%s", (const char *)second) : 0);
        if (fault.size >= (int64_t)sizeof fault_text) fault.size = sizeof fault_text - 1;
        fault.second = 0;
        break;
    case FAULT_THROWN: {
        if ((const char *)first == interrupt_exception.data) {      // a program without its type has no description for the print
            set_fault(sprintf(fault_text, "%s()", INTERRUPT_TYPE));
            fault.first = *(const int32_t *)interrupt_exception.header;
            break;
        }
        size_t size;
        const char *exception = (const char *)first;
        write_value_text(table, exception, &printed_value, &size);
        fault.first = get_program_type(get_type(exception));
        // All tuples have one number of the type, so the text starts with the name of the type. A longer name would fill the text of a traced run.
        char *name = is_tuple(table, exception) ? make_type_name(table, exception) : NULL;
        size_t name_size = name ? strlen(name) : 0;
        if (name_size > 0 && name_size <= TUPLE_NAME_LIMIT) {
            printed_value = reallocate(printed_value, name_size + size + 1);
            memmove(printed_value + name_size, printed_value, size);
            memcpy(printed_value, name, name_size);
            size += name_size;
            fault.first += (int64_t)name_size * CONDITION_PLACE_UNIT;
        }
        free(name);
        fault.text = printed_value;
        fault.size = (int64_t)size;
        break;
    }
    }
}

// Ends the run with a fault.
_Noreturn static void end_run(char **table, int64_t kind, int64_t first, int64_t second) {
    write_fault(table, kind, first, second);
    get_machine(table)->leave();
    fail("cannot leave a run");
}

static void forget_unfinished_types(char **table);

// Throws the exception of a fault. Without a handler, and for a fault that is no exception, the run ends.
_Noreturn static void stop(char **table, int64_t kind, int64_t first, int64_t second) {
    Machine *machine = get_machine(table);
    if (kind == FAULT_DECLARES && first < 0) first = -first;            // the word of a test
    if (is_exception(kind)) {
        // A declaration says nothing about a missing form, as it says nothing about a full stack: Julia throws no exception there.
        leave_throws(table, is_missing_form(kind) ? FAULT_STACK : kind, NULL);
        if (is_missing_form(kind) && machine->handler) {
            list_thrown_calls(NULL);
            write_fault(table, kind, first, second);
            note_missing_form(&fault, *entry_stack);
            if (kind != FAULT_NOT_YET) first = 0;           // `make_exception` takes the text of these kinds from `fault_text`
            kind = FAULT_NOT_YET;
        }
        list_thrown_calls(machine->handler);
    } else if (kind == FAULT_CONSTANT) {
        list_thrown_calls(NULL);
    }
    if (machine->handler && is_exception(kind)) {
        thrown.kind = kind;
        thrown.first = first;
        thrown.second = second;
        machine->exception = NULL;
        forget_unfinished_types(table);
        jump_to_handler(table);
    }
    end_run(table, kind, first, second);
}

// Throws the `MethodError` of a call with the values `values`, whose reason is in `fault_text`. When `type` is not 0, this type is the first value of the call.
_Noreturn static RARE void refuse_values(char **table, int64_t type, int64_t count, const char *const *values) {
    note_refused_call(type, count);
    if (count > 0) memcpy(refused_call.values, values, count * sizeof *values);
    finish_method_text(table);
    stop(table, FAULT_METHOD, 0, 0);
}

_Noreturn void stop_unknown_function(char **table) { stop(table, FAULT_UNKNOWN_FUNCTION, 0, 0); }

static bool has_text(const Text *text, const char *other) { return text->count == (int64_t)strlen(other) && memcmp(text->bytes, other, text->count) == 0; }

// Whether a value has the type with this name. A program can not define a type with the name of an exception of the language, so the name says it.
bool has_type_name(char **table, const char *value, const char *type_name) {
    const Text *name = get_machine(table)->names[*(const int32_t *)(value - HEADER_SIZE)];
    return name && has_text(name, type_name);
}

// A full stack.
//
// The exception is one value for the process, outside of the region, because the run can have no stack for a function that makes it. It has no
// fields, so the program can not tell it from another one. The handler of the signal writes the number of its type, which it finds by the name.
//
// `make_empty_exception` writes the number of the type of such an exception, or 0 when the program has no type with this name.
static char *make_empty_exception(EmptyException *exception, Text *const *names, int64_t slot_count, const char *type_name) {
    int64_t slot = slot_count;
    while (slot > 0 && !(names[slot] && has_text(names[slot], type_name))) slot--;
    memcpy(exception->header, &slot, sizeof slot);
    return exception->data;
}

// The exception of a stop by a person. It is one value for the process too, because the run can have no memory for it.
char *make_interrupt(char **table) {
    const Machine *run = get_machine(table);
    return make_empty_exception(&interrupt_exception, run->names, run->name_count, INTERRUPT_TYPE);
}

// Whether the instruction is the one of `read_limit_page` that reads the page.
__attribute__((visibility("hidden"))) extern const char full_stack_access[];

static bool is_full_stack_access(const char *instruction) { return instruction == full_stack_access; }

static bool is_new_code(const char *address);

// Throws the exception of a full stack at an instruction. `stack` is the stack pointer there. It gives the last handler and takes it from the list, and the
// caller, which handles a signal, continues the run at the handler. It gives NULL when the run ends: without a `try` that waits, and in the middle of the
// work of a C function, whose calls nobody knows. New code has no table of its calls, so their list is empty there.
RARE const Handler *throw_full_stack(const Program *program, const char *instruction, const char *const *stack) {
    bool is_code = is_program_code(program, instruction);
    const Handler *handler = is_code || is_full_stack_access(instruction) || is_new_code(instruction) ? machine.handler : NULL;
    if (is_full_stack_access(instruction)) {
        list_thrown_calls(handler);
    } else {
        thrown_calls.count = 0;
        // The stack pointer can be in the page without access, so nobody can read the first words, and they are 0.
        if (keeps_first_words(handler)) thrown_calls = (WaitingCalls){.count = ONLY_FIRST_WORDS};
        else if (is_code) add_calls(&thrown_calls, instruction, false, stack, get_throw_end(handler));
    }
    if (!handler) {
        write_fault(program->table, FAULT_STACK, 0, 0);
        return NULL;
    }
    machine.exception = make_empty_exception(&full_stack_exception, program->names, program->slot_count, FULL_STACK_TYPE);
    if (*(const int64_t *)full_stack_exception.header == 0) fail("the program has no type for the exception of a full stack");
    machine.handler = get_handler_before(handler);
    leave_measures(&machine, handler);
    leave_constants(&machine, handler);
    leave_scopes(machine.scoped_values, handler);
    leave_touched_values(&machine.touched_values->list, handler);
    if (machine.blocks) leave_blocks(program->table, handler);
    // A declaration says nothing about a full stack.
    while (machine.active_throws && is_left(machine.active_throws, handler)) machine.active_throws = machine.active_throws->outer;
    return handler;
}

// The code of a program calls a function of the machine through its entry, which uses no stack. When less than the reserve of `Call.c` is left, the
// entry reads the page without access at the end of the stack, and the handler of the signal throws the exception, before the function starts. So a
// function of the machine stops in the middle of its work only when it needs more than the reserve. The functions of the machine call each other
// without the entry. The process of a traced run sets no limit.
__attribute__((visibility("hidden"))) const char *stack_limit;

// Each function of the machine and each handler of a signal uses this stack from now on.
void set_stack(const CallStack *stack, const char *const *entry) {
    call_stack = stack;
    stack_limit = stack->limit;
    entry_stack = entry;
}

_Noreturn __attribute__((visibility("hidden"))) void read_limit_page(void);

#define MAKE_ENTRY(function, start) \
    static __typeof__(function) function __attribute__((used)); \
    MAKE_OPEN_ENTRY(function, start)

// The same for a function that another file uses too.
#define MAKE_OPEN_ENTRY(function, start) \
    __attribute__((visibility("hidden"))) extern __typeof__(function) enter_##function; \
    __asm__(".pushsection giulia_entries,\"ax\",@progbits\n.type enter_" #function ", @function\nenter_" #function ":\n" start \
            "\tmovq %rsp, entry_stack(%rip)\n\tcmpq stack_limit(%rip), %rsp\n\tjae " #function "\n\tjmp .Lend_of_stack\n.popsection\n")

// A function of the machine that calls itself for the values in a value does this check before such a call.
static void check_stack(void) {
    if ((const char *)__builtin_frame_address(0) < stack_limit) read_limit_page();
}

// The same in the work on the types that the run makes.
static void check_type_stack(char **table) {
    if ((const char *)__builtin_frame_address(0) >= stack_limit) return;
    forget_unfinished_types(table);
    read_limit_page();
}

// The texts of Julia 1.14 in its exceptions.
static const char SQRT_MESSAGE[] = "sqrt was called with a negative real argument but will only return a complex result if called with a complex "
                                   "argument. Try sqrt(Complex(x)).";
static const char EMPTY_ARRAY_MESSAGE[] = "array must be non-empty";
static const char SYMBOL_MESSAGE[] = "Symbol name may not contain \\0";
static const char STEP_MESSAGE[] = "step cannot be zero";
static const char NO_VALUE_MESSAGE[] = "cannot convert a value to Union{} for assignment";
#define INDEX_MESSAGE_START "invalid index: "       // the text goes on with the index and its type
static const char FIELDS_MESSAGE[] = "type does not have a definite number of fields";
static const char COUNT_MESSAGE[] = "invalid GenericMemory size: the number of elements is either negative or too large for system address width";
static const char NULL_MESSAGE[] = "cannot convert NULL to string";
enum { EXPONENT_MESSAGE_ROOM = 500 };

static void write_exponent_message(char *message, int64_t n) {
    snprintf(message, EXPONENT_MESSAGE_ROOM,
             "Cannot raise an integer x to a negative power %" PRId64 ".\nMake x or %" PRId64 " a float by adding a zero decimal (e.g., 2.0^%" PRId64
             " or 2^%" PRId64 ".0 instead of 2^%" PRId64 ") or write 1/x^%" PRIu64 ", float(x)^%" PRId64 ", x^float(%" PRId64 ") or (x//1)^%" PRId64 ".",
             n, n, n, n, n, -(uint64_t)n, n, n, n);
}

static const char *find_typed_part(char **table, const char *tuple, int64_t index, int64_t *type);

// The number of the type that a `TypeError` expects. This field has the open type `Type`, so the address of the description lies in a box.
static int64_t read_expected_type(const int64_t *fields) { return find_julia_part(*(const TypeDescription *const *)fields[2])->type; }

static void read_failed_calls(WaitingCalls *calls, const Task *task);
static bool is_shown_type(int64_t type);

// Whether the fields are those of a `TypeError` for a type parameter outside of its limit, and then it is the last one.
static bool take_limit_error(char **table, const int64_t *fields) {
    const int64_t expected = read_expected_type(fields);
    if (!is_shown_type(expected)) return false;
    const char *got = (const char *)fields[3];
    const bool is_number = has_type_name(table, got, "Int64"), is_bool = has_type_name(table, got, "Bool");
    refused_limit.func = (const Text *)fields[0];
    refused_limit.expected = expected;
    refused_limit.got = is_number ? make_val_word(VAL_NUMBER, *(const int64_t *)got) : is_bool ? make_val_word(VAL_BOOL, *got) : find_julia_part(*(const TypeDescription *const *)got)->type;
    return true;
}

// Ends the run at an exception that no `catch` took. The type of the exception and its fields give the fault, so an exception that a `catch` throws
// again has the reason of its first throw. An exception of a type of the program, or with a text of the program, has its print as the reason.
_Noreturn static void stop_at_exception(char **table, char *exception) {
    // Of a task that failed, the reader looks for the exception inside of the task, and for the calls that waited there.
    while (has_type_name(table, exception, "TaskFailedException")) {
        const Task *task = *(const Task *const *)exception;
        read_failed_calls(&thrown_calls, task);
        exception = task->exception;
    }
    const int64_t *fields = (const int64_t *)exception;
    if (has_type_name(table, exception, "ErrorException")) {
        end_run(table, FAULT_ERROR, fields[0], 0);
    } else if (has_type_name(table, exception, "BoundsError")) {
        // A program can make this exception with each two values.
        const char *values = (const char *)fields[0], *index = (const char *)fields[1];
        const Text *type = get_machine(table)->names[get_type(values)];
        bool is_text = has_type_name(table, values, "String"), is_array = type && strncmp(type->bytes, "Vector{", 7) == 0;
        int64_t index_type = get_type(index);
        if (is_array && is_tuple(table, index) && ((const Tuple *)index)->count == 1) index = find_typed_part(table, index, 1, &index_type);
        const Text *index_name = get_machine(table)->names[index_type];
        if (index_name && has_text(index_name, "Int64") && (is_text || is_array || is_tuple(table, values)))
            end_run(table, is_text ? FAULT_TEXT_BOUNDS : FAULT_INDEX, *(const int64_t *)index, fields[0]);
        if (index_name && has_text(index_name, "Int64")) end_run(table, FAULT_FIELD_BOUNDS, *(const int64_t *)index, fields[0]);
    } else if (has_type_name(table, exception, "StringIndexError")) {
        end_run(table, FAULT_TEXT_INDEX, fields[1], fields[0]);
    } else if (has_type_name(table, exception, "DivideError")) {
        end_run(table, FAULT_DIVISION, 0, 0);
    } else if (has_type_name(table, exception, FULL_STACK_TYPE)) {
        end_run(table, FAULT_STACK, 0, 0);
    } else if (has_type_name(table, exception, "InexactError")) {
        int64_t type;
        const char *place = find_typed_part(table, (const char *)fields[1], 2, &type);
        const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
        if (part->kind == VALUE_FLOAT32) end_run(table, FAULT_FLOAT, read_bits(*(const float *)place), 1);
        int64_t number = 0;                                         // a part of a small type has only its own bytes
        memcpy(&number, place, ((const TypeDescription *)table[type])->size);
        if (part->kind == VALUE_FLOAT64) end_run(table, FAULT_FLOAT, number, 0);
        int unused = 64 - 8 * (int)((const TypeDescription *)table[type])->size;
        bool is_signed = part->kind == VALUE_INT || part->kind == VALUE_INT8 || part->kind == VALUE_INT16 || part->kind == VALUE_INT32;
        end_run(table, FAULT_NUMBER, is_signed ? (int64_t)((uint64_t)number << unused) >> unused : number, 0);
    } else if (has_type_name(table, exception, "DomainError")) {
        const char *value = (const char *)fields[0];
        const Text *message = (const Text *)fields[1];
        if (has_text(message, SQRT_MESSAGE) && has_type_name(table, value, "Float64")) end_run(table, FAULT_SQRT, *(const int64_t *)value, 0);
        if (has_text(message, SQRT_MESSAGE) && has_type_name(table, value, "Float32")) end_run(table, FAULT_SQRT, read_bits(*(const float *)value), 1);
        if (has_type_name(table, value, "Int64")) {
            char exponent_message[EXPONENT_MESSAGE_ROOM];
            write_exponent_message(exponent_message, *(const int64_t *)value);
            if (has_text(message, exponent_message)) end_run(table, FAULT_EXPONENT, *(const int64_t *)value, 0);
        }
    } else if (has_type_name(table, exception, "ArgumentError")) {
        if (has_text((const Text *)fields[0], EMPTY_ARRAY_MESSAGE)) end_run(table, FAULT_EMPTY_ARRAY, 0, 0);
        if (has_text((const Text *)fields[0], SYMBOL_MESSAGE)) end_run(table, FAULT_SYMBOL, 0, 0);
        if (has_text((const Text *)fields[0], STEP_MESSAGE)) end_run(table, FAULT_ARGUMENT, ARGUMENT_STEP, 0);
        if (has_text((const Text *)fields[0], COUNT_MESSAGE)) end_run(table, FAULT_ARGUMENT, ARGUMENT_COUNT, 0);
        if (has_text((const Text *)fields[0], FIELDS_MESSAGE)) end_run(table, FAULT_ARGUMENT, ARGUMENT_FIELDS, 0);
        if (has_text((const Text *)fields[0], NO_VALUE_MESSAGE)) end_run(table, FAULT_ARGUMENT, ARGUMENT_NO_VALUE, 0);
        if (strncmp(((const Text *)fields[0])->bytes, INDEX_MESSAGE_START, strlen(INDEX_MESSAGE_START)) == 0) {
            snprintf(fault_text, sizeof fault_text, "%s", ((const Text *)fields[0])->bytes);
            end_run(table, FAULT_ARGUMENT, ARGUMENT_INDEX, 0);
        }
        if (has_text((const Text *)fields[0], NULL_MESSAGE)) end_run(table, FAULT_NULL_ADDRESS, 0, 0);
        if (is_number_message((const Text *)fields[0], NUMBER_MISSED)) end_run(table, FAULT_NO_NUMBER, fields[0], 0);
    } else if (has_type_name(table, exception, "OverflowError")) {
        if (is_number_message((const Text *)fields[0], NUMBER_OVERFLOW)) end_run(table, FAULT_OVERFLOW, fields[0], 0);
    } else if (has_type_name(table, exception, "UndefRefError")) {
        end_run(table, FAULT_UNDEFINED, UNDEFINED_THROWN, 0);
    } else if (has_type_name(table, exception, "UndefVarError")) {
        if (has_type_name(table, (const char *)fields[1], "Symbol")) {
            const Text *scope = *(const Text **)fields[1];
            if (has_text(scope, "local") || has_text(scope, "static_parameter")) end_run(table, FAULT_VARIABLE, fields[0], has_text(scope, "static_parameter"));
        }
    } else if (has_type_name(table, exception, "MethodError")) {
        end_run(table, FAULT_METHOD, fields[1], 0);
    } else if (has_type_name(table, exception, "TypeError")) {
        if (has_text((const Text *)fields[0], "typeassert") && has_text((const Text *)fields[1], ""))
            end_run(table, FAULT_TYPE, fields[3], read_expected_type(fields));
        if (has_text((const Text *)fields[0], "if") && has_text((const Text *)fields[1], ""))
            end_run(table, FAULT_TYPE, fields[3], -read_expected_type(fields));
        if (take_limit_error(table, fields)) end_run(table, FAULT_TYPE, 0, 0);
    } else if (has_type_name(table, exception, "FieldError")) {
        const int64_t type = find_julia_part((const TypeDescription *)fields[0])->type;
        end_run(table, FAULT_FIELD, type, fields[1]);
    } else if (has_type_name(table, exception, "ConditionError")) {
        if (has_text((const Text *)fields[0], "requires")) end_run(table, FAULT_REQUIRES, fields[2], 0);
        if (has_text((const Text *)fields[0], "maintains")) end_run(table, FAULT_MAINTAINS, fields[2], fields[1]);
        end_run(table, FAULT_PROVIDES, fields[2], fields[1]);
    } else if (has_type_name(table, exception, MISSING_FORM_TYPE)) {
        end_run(table, FAULT_NOT_YET, fields[0], 0);
    } else if (has_type_name(table, exception, "Base.CodePointError{UInt32}")) {
        end_run(table, FAULT_CODE_POINT, *(const uint32_t *)exception, 0);
    } else if (has_type_name(table, exception, "Base.InvalidCharError{Char}")) {
        end_run(table, FAULT_CHARACTER, *(const uint32_t *)exception, 0);
    }
    end_run(table, FAULT_THROWN, (int64_t)exception, 0);
}

// Continues the run at the handler of the last `try` that waits, or ends the run without one.
_Noreturn static void continue_throw(char **table, char *exception) {
    Machine *machine = get_machine(table);
    // A program without a declaration has no record, and then nothing reads the name of the type.
    if (exception == full_stack_exception.data || exception == interrupt_exception.data || (machine->active_throws && has_type_name(table, exception, MISSING_FORM_TYPE)))
        leave_throws(table, FAULT_STACK, NULL);
    else
        leave_throws(table, FAULT_THROWN, exception);
    machine->exception = exception;
    if (machine->handler) jump_to_handler(table);
    stop_at_exception(table, exception);
}

_Noreturn static void throw_exception(char **table, char *exception) {
    list_thrown_calls(get_machine(table)->handler);
    continue_throw(table, exception);
}

// Throws an exception that a `catch` or a `finally` took. `calls` is the list that it kept.
_Noreturn static void rethrow(char **table, char *exception, const WaitingCalls *calls) {
    const Handler *handler = get_machine(table)->handler;
    // When a `catch` takes the exception now, it also waited at the first throw. So the list has only the first words.
    if (keeps_first_words(handler)) keep_first_words(&thrown_calls, (const char *)calls->calls + FIRST_WORDS_PLACE);
    else continue_calls(&thrown_calls, calls, handler);
    continue_throw(table, exception);
}

// The exponents of a float that Julia computes by the squaring.
static bool is_squared_exponent(int64_t n) { return n >= -4096 && n <= 24576; }

static double raise_float(char **table, double x, int64_t n) {
    if (n != 0 && !is_squared_exponent(n)) stop(table, FAULT_FLOAT_EXPONENT, n, 0);
    return compute_float_power(x, n);
}

static float raise_single(char **table, float x, int64_t n) {
    if (n != 0 && !is_squared_exponent(n)) stop(table, FAULT_FLOAT_EXPONENT, n, 0);
    return compute_single_power(x, n);
}

static double compute_float_rest(char **table, double x, double y) {
    (void)table;
    return compute_remainder(x, y);
}

// A whole number with `bits` bits. Julia gives 1 and -1 to a negative exponent too, and ends the run for each other number.
static int64_t raise_whole(char **table, int64_t x, int64_t n, int64_t bits) {
    if (n >= 0) return compute_whole_power(x, n);
    uint64_t mask = bits == 64 ? UINT64_MAX : ((uint64_t)1 << bits) - 1;
    if (((uint64_t)x & mask) == 1) return x;
    if (((uint64_t)-x & mask) == 1) return n % 2 == 0 ? 1 : x;
    stop(table, FAULT_EXPONENT, n, 0);
}

static int64_t round_size(int64_t size) { return (size + 7) & -8; }

// Gives memory when the room of the machine has no space. It is no part of `allocate_memory`, which stays so short that the C compiler puts it into
// its callers.
__attribute__((noinline)) static char *allocate_outside_room(char **table, int64_t size) {
    return has_pages(get_machine(table)) ? allocate_in_pages(table, size) : allocate_in_region(table, size);
}

// Gives memory from the room of the machine, from `next` to `end`, or from another place when the room has no space, as the code of a program
// does.
static char *allocate_memory(char **table, int64_t size) {
    Machine *machine = get_machine(table);
    size = round_size(size);
    if (size > (intptr_t)machine->end - (intptr_t)machine->next) return allocate_outside_room(table, size);
    char *memory = machine->next;
    machine->next += size;
    return memory;
}

// The `allocate` of a run whose values lie one after the other: its room is the rest of the region, so the region is full.
static char *allocate_in_region(char **table, int64_t size) {
    (void)size;
    stop(table, FAULT_MEMORY, 0, 0);
}

// Gives memory for the data of an object, with the number of its type before it.
static char *make_object(char **table, int64_t type, int64_t size) {
    char *memory = allocate_memory(table, HEADER_SIZE + size);
    *(int64_t *)memory = type;
    return memory + HEADER_SIZE;
}

// Gives memory for the elements of an array, after the 16 bytes that `Runtime.h` describes.
static char *make_elements(char **table, int32_t array_type, int64_t room, int64_t size) {
    int64_t *block = (int64_t *)allocate_memory(table, ELEMENTS_START + room * size);
    block[0] = -(int64_t)array_type;
    block[1] = room;
    return (char *)(block + 2);
}

// The block of an array, as a value: it starts with the room of the block, and the elements follow. Almost no array drops an element, so its way
// has no multiplication.
static char *get_block(const Array *array, int64_t size) {
    int64_t dropped = get_dropped(array);
    if (__builtin_expect(dropped > 0, 0)) return array->elements - dropped * size - 8;
    return array->elements - 8;
}

static void set_room(Array *array, int64_t room) {
    array->room = room;
    ((int64_t *)array->elements)[-1] = room;
}

static int64_t get_larger_room(const Array *array) { return array->room < 4 ? 8 : 2 * array->room; }

static uint16_t enter_memory_of(Machine *run, const void *value);
static void leave_memory(Machine *run, uint16_t before);
static bool starts_block(const Machine *run);

// Moves the elements of an array to another place, which has room for `room` elements. The place lies in the memory of the array.
static void move_elements(char **table, Array *array, int64_t room, int64_t size) {
    Machine *machine = get_machine(table);
    const uint16_t before = machine->blocks ? enter_memory_of(machine, array) : 0;
    char *elements = make_elements(table, get_type(array), room, size);
    if (machine->blocks) leave_memory(machine, before);
    if (array->count > 0) memcpy(elements, array->elements, array->count * size);
    array->elements = elements;
    array->room = room;
}

// Whether a full array dropped as many elements as it has. Then the places of the dropped ones are its new room.
static bool has_dropped_room(const Array *array) {
    const int64_t dropped = get_dropped(array);
    return dropped > 0 && dropped >= array->count;
}

// The `grow` of a traced run, which moves the array each time. The array gets the same room as in another run. When this room is the places of the dropped
// elements, another run takes no memory for it, so `count_memory` leaves its bytes out.
void move_array(char **table, Array *array, int64_t size) {
    if (!has_dropped_room(array)) {
        move_elements(table, array, get_larger_room(array), size);
        return;
    }
    const int64_t room = array->room + get_dropped(array);
    move_elements(table, array, room, size);
    get_machine(table)->touched_values->uncounted += round_size(ELEMENTS_START + room * size);
}

// Gives more room to an array that dropped elements. When it dropped as many as it has, the elements move to the start of their block, and the places of
// the dropped ones are room again. This costs one move for each `popfirst!` at most. The search reads the whole block, so when an element has a
// pointer, the old places of the elements get 0. Those of the dropped ones hold no pointer.
__attribute__((noinline)) static void grow_after_drops(char **table, Array *array, int64_t size) {
    int64_t dropped = get_dropped(array);
    if (!has_dropped_room(array)) {
        move_elements(table, array, get_larger_room(array), size);
        return;
    }
    char *start = array->elements - dropped * size;
    memcpy(start, array->elements, array->count * size);
    if (((const TypeDescription *)table[get_type(array)])->place_count > 0) memset(array->elements, 0, array->count * size);
    array->elements = start;
    array->room += dropped;
}

// Gives the array room for two times as many elements at another place. An array at the end of the used memory stays in its place when the room has space.
// Whether it stays depends on its place, and the bytes that a call makes must not depend on it. So `count_memory` counts it as an array that moved, whose
// old block stays behind.
static void grow_array(char **table, Array *array, int64_t size) {
    if (__builtin_expect(get_dropped(array) > 0, 0)) {
        grow_after_drops(table, array, size);
        return;
    }
    Machine *machine = get_machine(table);
    int64_t room = get_larger_room(array), old = round_size(array->room * size), added = round_size(room * size) - old;
    if (array->room == 0 || array->elements + old != machine->next || added > machine->end - machine->next || (machine->blocks && starts_block(machine))) {
        move_elements(table, array, room, size);
        return;
    }
    allocate_memory(table, added);
    set_room(array, room);
    machine->touched_values->uncounted -= ELEMENTS_START + old;
    if (follow_taken_bytes) follow_taken_bytes(table);
}

static Array *copy_array(char **table, const Array *array, int64_t size) {
    Array *copy = (Array *)make_object(table, get_type(array), sizeof *copy);
    *copy = (Array){make_elements(table, get_type(array), array->count, size), array->count, array->count};
    if (array->count > 0) memcpy(copy->elements, array->elements, array->count * size);
    return copy;
}

// A larger array has no place in the addresses of a process, and its size does not fit into a number.
static const int64_t MOST_ELEMENT_BYTES = (int64_t)1 << 62;

static Array *make_undefined_array(char **table, int64_t type, int64_t count, int64_t size, const char *filler) {
    if (count < 0 || (size > 0 && count > MOST_ELEMENT_BYTES / size)) stop(table, FAULT_ARGUMENT, ARGUMENT_COUNT, 0);
    Array *array = (Array *)make_object(table, type, sizeof *array);
    *array = (Array){0};
    char *elements = make_elements(table, (int32_t)type, count, size);
    // A page is clear before its first use, so only a run without pages can get memory with old bytes.
    if (!has_pages(get_machine(table)) && count * size > 0) memset(elements, 0, count * size);
    if (filler)
        for (int64_t index = 0; index < count; index++) memcpy(elements + index * size, &filler, sizeof filler);
    *array = (Array){elements, count, count};
    return array;
}

// A zero byte is after the text, as C needs it.
static Text *make_text(char **table, const Array *bytes, int64_t type) {
    Text *text = (Text *)make_object(table, type, sizeof *text + bytes->count + 1);
    text->count = bytes->count;
    if (bytes->count > 0) memcpy(text->bytes, bytes->elements, bytes->count);
    text->bytes[text->count] = 0;
    return text;
}

// Adds the bytes of a text to the end of an array of bytes, which gets more room as at a `push!`.
static void append_text(char **table, Array *array, const Text *text) {
    while (array->room - array->count < text->count) grow_array(table, array, 1);
    if (text->count > 0) memcpy(array->elements + array->count, text->bytes, text->count);
    array->count += text->count;
}

// Writes the text of a value that is no text, as `string` of Julia gives it, and returns its size. The text has at most `PART_SIZE` bytes.
enum { PART_SIZE = 32, SMALL_PART_COUNT = 16, SMALL_LINE_SIZE = 512 };
static int64_t write_part(char *bytes, const TextPart *part) {
    int64_t size = 0;
    if (part->kind == PART_FLOAT64 || part->kind == PART_FLOAT32) {
        double value;
        memcpy(&value, &part->word, sizeof value);
        return write_float_text(bytes, value, part->kind == PART_FLOAT32, false, 'e', false);
    } else if (part->kind == PART_SHOWN_FLOAT32 || part->kind == PART_KNOWN_FLOAT32) {
        double value;
        memcpy(&value, &part->word, sizeof value);
        return write_float_text(bytes, value, true, part->kind == PART_SHOWN_FLOAT32, 'f', false);
    } else if (part->kind >= PART_SHORT_FLOAT64 && part->kind <= PART_SHORT_SHOWN_FLOAT32) {
        double value;
        memcpy(&value, &part->word, sizeof value);
        return write_float_text(bytes, value, part->kind != PART_SHORT_FLOAT64, false, part->kind == PART_SHORT_SHOWN_FLOAT32 ? 'f' : 'e', true);
    } else if (part->kind == PART_SHOWN_CHARACTER) {
        return write_character_text(bytes, (uint32_t)part->word);
    } else if (part->kind >= PART_HEXADECIMAL_2 && part->kind <= PART_HEXADECIMAL_16) {
        return snprintf(bytes, PART_SIZE, "0x%0*" PRIx64, 2 << (part->kind - PART_HEXADECIMAL_2), part->word);
    } else if (part->kind == PART_BOOL) {
        size = part->word ? 4 : 5;
        memcpy(bytes, part->word ? "true" : "false", size);
        return size;
    } else if (part->kind == PART_CHARACTER) {
        // The bytes of a character start at the highest byte of its 32 bits, and the bytes 0 at its end are no part of it.
        uint32_t bits = (uint32_t)part->word;
        do bytes[size++] = (char)(bits >> 24); while (bits <<= 8);
        return size;
    }
    uint64_t rest = (uint64_t)part->word;
    if (part->kind == PART_SIGNED && part->word < 0) {
        bytes[size++] = '-';
        rest = -rest;
    }
    return size + write_digits(bytes + size, rest);
}

static void open_part(char **table, TextPart *part, int64_t text_type);

// The memory for the texts of the parts that are no text, when they are more than a few: memory of C. To open a part can end the run, and then nobody frees
// this memory, so the parts are open before it is there.
static RARE char *make_part_memory(char **table, TextPart *parts, int64_t count, int64_t text_type) {
    for (TextPart *part = parts; part < parts + count; part++)
        if (part->kind >= PART_SHOWN_VALUE) open_part(table, part, text_type);
    return reallocate(NULL, count * PART_SIZE);
}

// Writes the texts of the parts that are no text, and gives the size of the texts of all parts. A part that is no text becomes the size and the address of
// its text. `text_type` is the number of the type `String`, or 0 in a print to the output, whose parts are no names of tuples and no functions.
static inline int64_t write_parts(char **table, TextPart *parts, int64_t count, int64_t text_type, char *written) {
    int64_t size = 0;
    for (TextPart *part = parts; part < parts + count; part++) {
        // Most parts of a line are a text, which needs only this comparison. An open part can become a text.
        if (part->kind != PART_TEXT) {
            if (part->kind >= PART_SHOWN_VALUE) open_part(table, part, text_type);
            if (part->kind != PART_TEXT) {
                part->kind = write_part(written, part);
                part->word = (int64_t)written;
                written += part->kind;
                size += part->kind;
                continue;
            }
        }
        size += ((const Text *)part->word)->count;
    }
    return size;
}

// Copies the texts of the parts after `write_parts`, one after the other. Gives the address after the last one.
static char *copy_parts(char *bytes, const TextPart *parts, int64_t count) {
    for (const TextPart *part = parts; part < parts + count; part++) {
        const Text *value = (const Text *)part->word;
        int64_t part_size = part->kind == PART_TEXT ? value->count : part->kind;
        memcpy(bytes, part->kind == PART_TEXT ? value->bytes : (const char *)part->word, part_size);
        bytes += part_size;
    }
    return bytes;
}

// The part of a plain value of an open type, for the text that `show` writes. The only type among these values is `Union{}`: the functions of
// `compiler/LanguagePrint.gl` ask first for the types whose print is their name.
static TextPart make_shown_part(char **table, const char *value) {
    static const Text NOTHING = {7, "nothing"}, MISSING = {7, "missing"}, EMPTY_UNION = {7, "Union{}"};
    const TypeDescription *description = (const TypeDescription *)table[get_type(value)];
    if (description->kind == DESCRIPTION_MISSING) return (TextPart){PART_TEXT, (int64_t)&MISSING};
    int64_t kind = find_julia_part(description)->kind, word = 0;
    double number;
    float single;
    switch ((enum ValueKind)kind) {
    case VALUE_INT: return (TextPart){PART_SIGNED, *(const int64_t *)value};
    case VALUE_INT32: return (TextPart){PART_SIGNED, *(const int32_t *)value};
    case VALUE_INT16: return (TextPart){PART_SIGNED, *(const int16_t *)value};
    case VALUE_INT8: return (TextPart){PART_SIGNED, *(const int8_t *)value};
    case VALUE_UINT8: return (TextPart){PART_HEXADECIMAL_2, *(const uint8_t *)value};
    case VALUE_UINT16: return (TextPart){PART_HEXADECIMAL_4, *(const uint16_t *)value};
    case VALUE_UINT32: return (TextPart){PART_HEXADECIMAL_8, *(const uint32_t *)value};
    case VALUE_UINT64: case VALUE_POINTER: return (TextPart){PART_HEXADECIMAL_16, *(const int64_t *)value};
    case VALUE_FLOAT64: return (TextPart){PART_FLOAT64, *(const int64_t *)value};
    case VALUE_FLOAT32:
        memcpy(&single, value, sizeof single);
        number = single;
        memcpy(&word, &number, sizeof word);
        return (TextPart){PART_SHOWN_FLOAT32, word};
    case VALUE_CHAR: return (TextPart){PART_SHOWN_CHARACTER, *(const uint32_t *)value};
    case VALUE_BOOL: return (TextPart){PART_BOOL, *value & 1};
    case VALUE_NOTHING: return (TextPart){PART_TEXT, (int64_t)&NOTHING};
    case VALUE_DATA_TYPE: return (TextPart){PART_TEXT, (int64_t)&EMPTY_UNION};
    default: fail("the print meets a value that is not plain");
    }
}

// Whether a value is a number, a `Bool`, a character or `nothing`, whose text needs no print of the process.
static bool is_plain_value(char **table, const char *value) {
    int64_t kind = find_julia_part((const TypeDescription *)table[get_type(value)])->kind;
    return kind < VALUE_TEXT || (kind > VALUE_POINTER && kind < VALUE_SYMBOL) || kind == VALUE_NOTHING;
}

// Writes the text of a value for the reason of the end of a run, for the `ArgumentError` of an index, or for the line of a task that failed. The print of the
// process can be a function of the program. It runs as a call of its own: a `catch` of the run does not take its exceptions, and no declaration of the run
// counts for it.
static RARE void write_value_text(char **table, const char *value, char **text, size_t *size) {
    if (is_plain_value(table, value)) {
        TextPart part = make_shown_part(table, value);
        *text = reallocate(NULL, PART_SIZE);
        *size = part.kind == PART_TEXT ? (size_t)sprintf(*text, "%s", ((const Text *)part.word)->bytes) : (size_t)write_part(*text, &part);
        return;
    }
    Machine *run = get_machine(table);
    Handler *handler = run->handler;
    const char *exception = run->exception;
    int64_t declaration = run->active_declaration, writes_declaration = run->active_writes_declaration;
    run->handler = NULL;
    run->active_declaration = run->active_writes_declaration = 0;
    print_value(table, value, text, size);
    run->handler = handler;
    run->exception = (char *)exception;
    run->active_declaration = declaration;
    run->active_writes_declaration = writes_declaration;
}

// The same for the text that `print` writes: a number has no sign of its type, and a character no quotes.
static TextPart make_printed_part(char **table, const char *value) {
    TextPart part = make_shown_part(table, value);
    if (part.kind >= PART_HEXADECIMAL_2 && part.kind <= PART_HEXADECIMAL_16) part.kind = PART_UNSIGNED;
    else if (part.kind == PART_SHOWN_FLOAT32) part.kind = PART_FLOAT32;
    else if (part.kind == PART_SHOWN_CHARACTER) part.kind = PART_CHARACTER;
    return part;
}

// Gives one text with the texts of the parts. The parts lie in the frame of the caller, so the search for free memory sees their texts there.
static Text *join_parts(char **table, TextPart *parts, int64_t count, int64_t type) {
    char small[SMALL_PART_COUNT * PART_SIZE], *written = count <= SMALL_PART_COUNT ? small : make_part_memory(table, parts, count, type);
    int64_t size = write_parts(table, parts, count, type, written);
    Text *text = (Text *)make_object(table, type, sizeof *text + size + 1);
    text->count = size;
    *copy_parts(text->bytes, parts, count) = 0;
    if (written != small) free(written);
    return text;
}

// Gives the texts of the parts to the process in one piece, so the outputs of two processes in one file have whole lines. The run process takes the text of a
// test, so a print is no effect outside of the program there: only the declaration of a method, whose word is above 0, ends the run.
static void print_parts(char **table, TextPart *parts, int64_t count, int64_t has_line_end) {
    const Machine *run = get_machine(table);
    if (run->active_declaration > 0) stop(table, FAULT_DECLARES, run->active_declaration, (int64_t)(has_line_end ? "println" : "print"));
    if (!run->take_output) return;
    char small[SMALL_PART_COUNT * PART_SIZE], *written = count <= SMALL_PART_COUNT ? small : make_part_memory(table, parts, count, 0);
    int64_t size = write_parts(table, parts, count, 0, written) + has_line_end;
    char line[SMALL_LINE_SIZE], *bytes = size <= SMALL_LINE_SIZE ? line : reallocate(NULL, size);
    char *end = copy_parts(bytes, parts, count);
    if (has_line_end) *end = '\n';
    if (size > 0) run->take_output(bytes, size);
    if (bytes != line) free(bytes);
    if (written != small) free(written);
}

// The message of the last `parse` that found no number. It lives until the next one.
static Text *number_message;

static bool parse_number(char **table, const Text *text, int64_t kind, int64_t bits, bool can_miss, int64_t *word) {
    Text *message = NULL;
    enum NumberEnd end = find_text_number(text, kind, bits, word, can_miss ? NULL : &message);
    if (end == NUMBER_FOUND || can_miss) return end == NUMBER_FOUND;
    free(number_message);
    number_message = message;
    stop(table, end == NUMBER_OVERFLOW ? FAULT_OVERFLOW : FAULT_NO_NUMBER, (int64_t)message, 0);
}

// A method that declares `same_result` gives no value of this run, and none of the memory of C. So `objectid` of a value that can change and `unsafe_string`
// end the run while such a declaration is active. The code of a method has the same check before `unsafe_load` and before a read of the value of a `WeakRef`,
// and `read_field` makes it for a use by a name.
static void check_same_result(char **table, const char *function_name) {
    int64_t declaration = get_machine(table)->active_declaration;
    if (declaration / CONDITION_PLACE_UNIT == FACT_SAME_RESULT) stop(table, FAULT_DECLARES, declaration, (int64_t)function_name);
}

// A text with bytes of the memory of C. A count that no run has room for, also a negative one, ends the run as a full memory does.
static Text *copy_c_text(char **table, const char *address, bool has_count, int64_t count, int64_t type) {
    check_same_result(table, "unsafe_string");
    if (!address) stop(table, FAULT_NULL_ADDRESS, 0, 0);
    if (has_count && (count < 0 || (size_t)count > get_memory_size(get_machine(table)))) stop(table, FAULT_MEMORY, 0, 0);
    const Array bytes = {.elements = (char *)address, .count = has_count ? count : (int64_t)strlen(address)};
    return make_text(table, &bytes, type);
}

// The address of the C function of a slot, when it is known. `library` is the text with the name of the library in the code of the
// slot. Another code of the slot, which an edit gave to a program that runs, has its text at another place.
typedef struct {
    const char *library;
    void *address;
} CFunction;

static CFunction *c_functions;
static int64_t c_function_count;

void replace_c_functions(FindCFunction *find, int (*compare)(const void *bytes, const void *other, size_t count),
                         void *(*move)(void *target, const void *source, size_t count)) {
    machine.find_c_function = find;
    machine.compare = compare;
    machine.move_bytes = move;
}

// The process keeps each library that it opened, so a program that runs takes no new version of a library.
void *find_c_function(char **table, int64_t slot, const char *library, const char *name) {
    if (slot < c_function_count && c_functions[slot].library == library) return c_functions[slot].address;
    void *handle = dlopen(library, RTLD_LAZY);
    void *address = handle ? dlsym(handle, name) : NULL;
    if (!address) {
        snprintf(fault_text, sizeof fault_text, handle ? "could not load symbol \"%s\":\n%s" : "could not load library \"%s\"\n%s", handle ? name : library, dlerror());
        stop(table, FAULT_C_FUNCTION, 0, 0);
    }
    if (slot >= c_function_count) {
        c_functions = reallocate(c_functions, (2 * slot + 1) * sizeof *c_functions);
        memset(c_functions + c_function_count, 0, (2 * slot + 1 - c_function_count) * sizeof *c_functions);
        c_function_count = 2 * slot + 1;
    }
    c_functions[slot] = (CFunction){library, address};
    return address;
}

// A symbol is the address of its record: a text that the process keeps until its end, as Julia keeps the name of a symbol. So two symbols
// with the same text have the same address, and `===` compares the addresses. A copy of the process keeps the records. 8 bytes of 0 come
// before the text, as the number of a type before a value, and 8 bytes of 0 after it, because the print of a symbol reads up to 6 bytes for
// a character, as the parser of Julia does, also when the text ends before them.
enum { SYMBOL_END_SIZE = 8 };

static const Text **symbols;            // a table of the records, with room for twice as many as it holds
static int64_t symbol_count, symbol_room;

static uint64_t hash_bytes(const char *bytes, int64_t count) {
    uint64_t hash = 0xcbf29ce484222325;
    for (int64_t index = 0; index < count; index++) hash = (hash ^ (unsigned char)bytes[index]) * 0x100000001b3;
    return hash;
}

// The place of the record of a text in the table, or the free place where it belongs.
static const Text **find_symbol_place(const char *bytes, int64_t count) {
    uint64_t place = hash_bytes(bytes, count) & (symbol_room - 1);
    while (symbols[place] && (symbols[place]->count != count || memcmp(symbols[place]->bytes, bytes, count) != 0)) {
        place = (place + 1) & (symbol_room - 1);
    }
    return &symbols[place];
}

// The symbols that the code asked for last, each one at the place that the address of its text gives. Most symbols are constants of the code, so the
// address of the text finds the symbol with no hash. A text with another content can come to the same address, so the content decides.
enum { RECENT_SYMBOL_ROOM = 1024 };
static LARGE_TABLE(recent_symbols) const Text *recent_symbols[RECENT_SYMBOL_ROOM];

static const Text *find_symbol(char **table, const Text *text) {
    const Text **recent = &recent_symbols[(uintptr_t)text / 8 % RECENT_SYMBOL_ROOM];
    if (*recent && (*recent)->count == text->count && memcmp((*recent)->bytes, text->bytes, text->count) == 0) return *recent;
    if (memchr(text->bytes, 0, text->count)) stop(table, FAULT_SYMBOL, 0, 0);
    if (2 * (symbol_count + 1) > symbol_room) {
        const Text **old_symbols = symbols;
        int64_t old_room = symbol_room;
        symbol_room = old_room ? 2 * old_room : 256;
        symbols = reallocate(NULL, symbol_room * sizeof *symbols);
        memset(symbols, 0, symbol_room * sizeof *symbols);
        for (int64_t index = 0; index < old_room; index++) {
            if (old_symbols[index]) *find_symbol_place(old_symbols[index]->bytes, old_symbols[index]->count) = old_symbols[index];
        }
        free(old_symbols);
    }
    const Text **place = find_symbol_place(text->bytes, text->count);
    if (!*place) {
        char *record = reallocate(NULL, 8 + sizeof(Text) + text->count + SYMBOL_END_SIZE);
        memset(record, 0, 8 + sizeof(Text) + text->count + SYMBOL_END_SIZE);
        Text *symbol = (Text *)(record + 8);
        symbol->count = text->count;
        memcpy(symbol->bytes, text->bytes, text->count);
        *place = symbol;
        symbol_count++;
    }
    return *recent = *place;
}

// ------------------------------------------------------------------------------------------------------- tuples in the place of an open type

// Makes the walk go to a part of the type `type` after the part where it is.
static void add_part(char **table, TuplePart *part, int64_t type) {
    part->index++;
    part->type = type;
    part->description = find_description(table, (int32_t)type, (const char *)part->tuple);
    int64_t kind = find_julia_part(part->description)->kind;
    part->is_address = is_address_kind(kind) || kind == VALUE_OPEN;
    part->pointer_count = 0;
    int64_t size = part->is_address ? (int64_t)sizeof(char *) : part->description->size;
    int64_t alignment = part->is_address || part->description->place_count ? (int64_t)sizeof(char *) : 1;
    const int64_t *identity = find_identity(part->description);
    for (int64_t index = 0; alignment < 8 && index < identity[1]; index++)
        if (llabs(identity[3 + 2 * index]) > alignment) alignment = llabs(identity[3 + 2 * index]);
    int64_t place = (part->end + alignment - 1) & -alignment;
    part->value = (const char *)part->tuple + place;
    part->end = place + size;
}

static int64_t get_values_place(int64_t count) { return (int64_t)sizeof(Tuple) + count * (int64_t)sizeof(int32_t); }

bool find_next_part(char **table, TuplePart *part) {
    if (part->index == part->tuple->count) return false;
    if (part->index == 0) part->end = get_values_place(part->tuple->count);
    add_part(table, part, part->tuple->types[part->index]);
    return true;
}

// The next place of a pointer in a tuple, or NULL after the last one.
static char **find_next_pointer(char **table, TuplePart *part) {
    while (part->index == 0 || part->pointer_count == (part->is_address ? 1 : part->description->place_count))
        if (!find_next_part(table, part)) return NULL;
    int64_t place = part->is_address ? 0 : part->description->places[part->pointer_count];
    part->pointer_count++;
    return (char **)(part->value + place);
}

// A search for free memory reads millions of values, and few are tuples. So its loops call the code for a tuple, and do not hold it.
static RARE int64_t get_tuple_size(char **table, const char *tuple) {
    TuplePart part = {.tuple = (const Tuple *)tuple, .end = sizeof(Tuple)};
    while (find_next_part(table, &part)) {
    }
    return part.end;
}

// Makes a tuple from the types and the addresses of its parts. Without `types`, each part has the type of its value. The caller has the addresses on its
// stack, so a search for free memory finds them and does not move the values.
static char *make_typed_tuple(char **table, int64_t type, int64_t count, const int64_t *types, char *const *values) {
    TuplePart part = {.end = get_values_place(count)};
    for (int64_t index = 0; index < count; index++) add_part(table, &part, types ? types[index] : get_type(values[index]));
    Tuple *tuple = (Tuple *)make_object(table, type, part.end);
    tuple->count = count;
    for (int64_t index = 0; index < count; index++) tuple->types[index] = types ? types[index] : get_type(values[index]);
    part = (TuplePart){.tuple = tuple};
    while (find_next_part(table, &part)) {
        const char *value = values[part.index - 1];
        if (part.is_address) memcpy((char *)part.value, &value, sizeof value);
        else memcpy((char *)part.value, value, part.description->size);
    }
    return (char *)tuple;
}

static char *make_tuple(char **table, int64_t type, int64_t count, char *const *values) { return make_typed_tuple(table, type, count, NULL, values); }

// The end of the last long walk, so a loop over a long tuple continues there and does not start again for each part. A search moves and frees values, so
// it forgets this walk, and so does the start of a run. A run without pages has other times when its memory gets new values, so it keeps no walk.
static TuplePart last_walk;
enum { SHORT_WALK = 4 };                // the parts of a walk that is not worth the two copies

static TuplePart walk_to_part(char **table, const Tuple *tuple, int64_t index) {
    TuplePart part = {.tuple = tuple};
    bool is_long = index > SHORT_WALK && has_pages(get_machine(table));
    if (is_long && last_walk.tuple == tuple && last_walk.index <= index) part = last_walk;
    while (part.index < index && find_next_part(table, &part)) {
    }
    if (is_long) last_walk = part;
    return part;
}

static const char *find_part(char **table, const Tuple *tuple, int64_t index) { return walk_to_part(table, tuple, index).value; }

// The same with the number of the type of the part.
static const char *find_typed_part(char **table, const char *tuple, int64_t index, int64_t *type) {
    TuplePart part = walk_to_part(table, (const Tuple *)tuple, index);
    *type = part.type;
    return part.value;
}

// This function still has the place of the part, so a search for free memory does not move the tuple.
static char *make_part_value(char **table, const TuplePart *part) {
    if (part->is_address) return *(char *const *)part->value;
    char *box = make_object(table, part->type, part->description->size);
    memcpy(box, part->value, part->description->size);
    return box;
}

static char *take_part(char **table, const Tuple *tuple, int64_t index) {
    TuplePart part = walk_to_part(table, tuple, index);
    return make_part_value(table, &part);
}

// The names of the parts of a tuple with names, which are its first part: one symbol with a `,` between two of them. The empty tuple has no part.
static const char *read_part_names(char **table, const Tuple *tuple) {
    return tuple->count ? (*(const Text *const *)walk_to_part(table, tuple, 1).value)->bytes : "";
}

// The place of the part with a name, or 0.
static int64_t find_named_part(char **table, const Tuple *tuple, const Text *name) {
    const char *start = read_part_names(table, tuple);
    for (int64_t index = 2; index <= tuple->count; index++) {
        int64_t size = (int64_t)strcspn(start, ",");
        if (size == name->count && !memcmp(start, name->bytes, size)) return index;
        start += size + 1;
    }
    return 0;
}

static int64_t find_exact_type(char **table, const char *value);
static bool is_program_fixed(void);

// Throws the `FieldError` of Julia, which has the exact type of the tuple. A run whose program can change makes no new type, so it returns.
static RARE void throw_part_error(char **table, const Tuple *tuple, const Text *name) {
    if (is_program_fixed()) stop(table, FAULT_FIELD, find_exact_type(table, (const char *)tuple), (int64_t)find_symbol(table, name));
}

static char *take_named_part(char **table, const Tuple *tuple, const Text *name) {
    int64_t index = find_named_part(table, tuple, name);
    if (index) return take_part(table, tuple, index);
    throw_part_error(table, tuple, name);
    const char *names = read_part_names(table, tuple);
    if (tuple->count) snprintf(fault_text, sizeof fault_text, "no part of the tuple has the name %s, its names are %s", name->bytes, names);
    else snprintf(fault_text, sizeof fault_text, "no part of the tuple has the name %s, because it is `NamedTuple()`", name->bytes);
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// The places of the types in the list of `take_exception`: the types that the compiler defines after `Exception`, in their order, and the types of
// the values in them. The numbers stand from `INT_TYPE` on in the order of `enum LanguageType`.
enum ExceptionType { ERROR_EXCEPTION, BOUNDS_ERROR, STRING_INDEX_ERROR, DIVIDE_ERROR, INEXACT_ERROR, DOMAIN_ERROR, ARGUMENT_ERROR, METHOD_ERROR,
                     UNDEF_KEYWORD_ERROR, CODE_POINT_ERROR, INVALID_CHAR_ERROR, STACK_OVERFLOW_ERROR, FIELD_ERROR, CONDITION_ERROR, TYPE_ERROR,
                     UNDEF_REF_ERROR, OVERFLOW_ERROR, INTERRUPT_EXCEPTION, TASK_FAILED_EXCEPTION, MISSING_FORM_ERROR, UNDEF_VAR_ERROR, TEXT_TYPE, NOTHING_TYPE, DATA_TYPE, UNION_ALL_TYPE, UNION_TYPE, BOTTOM_TYPE, TUPLE_TYPE, SYMBOL_TYPE, INT_TYPE,
                     FLOAT64_TYPE = INT_TYPE + 8, FLOAT32_TYPE, BOOL_TYPE,
                     TASK_TYPE, BACKTRACE_TYPE, NUMBERS_TYPE };       // only the functions of the tasks need these three

// Gives a value with one word or with two words. The words of the caller can be the only place that names a value, and the search for free
// memory sees them in the stack.
static char *make_word(char **table, int64_t type, int64_t word) {
    int64_t *object = (int64_t *)make_object(table, type, sizeof word);
    object[0] = word;
    return (char *)object;
}

static char *make_two_words(char **table, int64_t type, int64_t first, int64_t second) {
    int64_t *object = (int64_t *)make_object(table, type, 2 * sizeof first);
    object[0] = first;
    object[1] = second;
    return (char *)object;
}

// The same with a character or with a whole number of 32 bits.
static char *make_half_word(char **table, int64_t type, uint32_t word) {
    uint32_t *object = (uint32_t *)make_object(table, type, sizeof word);
    object[0] = word;
    return (char *)object;
}

static int64_t copy_message(char **table, const int64_t *types, const char *message) {
    Array bytes = {.elements = (char *)message, .count = strlen(message)};
    return (int64_t)make_text(table, &bytes, types[TEXT_TYPE]);
}

static int64_t find_named_symbol(char **table, const char *name) {
    _Alignas(Text) char room[sizeof(Text) + 16];
    Text *text = (Text *)room;
    text->count = strlen(name);
    memcpy(text->bytes, name, text->count);
    return (int64_t)find_symbol(table, text);
}

// The text in the parentheses of `showerror` for the `InexactError` of a whole number: the type that the number does not fit, unless it is the function, and the
// number. One without a sign has two digits for each byte, as `show` writes it. `conversion` is the number of `make_conversion_number`.
static int64_t write_inexact_text(char **table, const int64_t *types, int64_t number, int64_t conversion) {
    static const struct { const char *name; int digits; } whole_types[] = {{"Int64", 0}, {"UInt8", 2}, {"Int32", 0}, {"UInt32", 8}, {"UInt64", 16}, {"Int8", 0},
                                                                          {"Int16", 0}, {"UInt16", 4}, [12] = {"Bool", 0}};      // as from `FIRST_TYPE` on
    char text[64];
    int size = conversion % 4 == 2 ? 0 : snprintf(text, sizeof text, "%s, ", whole_types[conversion / 4 % 16].name);
    int digits = whole_types[conversion / 64].digits;
    if (digits) snprintf(text + size, sizeof text - size, "0x%0*" PRIx64, digits, number);
    else snprintf(text + size, sizeof text - size, "%" PRId64, number);
    return copy_message(table, types, text);
}

static char *make_condition_error(char **table, const int64_t *types, const char *kind, int64_t value, int64_t condition) {
    int64_t *object = (int64_t *)make_object(table, types[CONDITION_ERROR], 3 * sizeof condition);
    object[0] = find_named_symbol(table, kind);
    object[1] = value;
    object[2] = condition;
    return (char *)object;
}

// Whether the value of a broken condition is the bytes of a struct that can not change, in the list of the touched values. The entry of the value stands before them.
static bool is_listed_value(const TouchedList *list, const char *value) { return list->memory && value >= list->memory && value < list->memory + TOUCHED_ROOM; }

// The value of a broken condition of a struct for its exception.
static char *take_touched_value(char **table, char *value) {
    if (!is_listed_value(&get_machine(table)->touched_values->list, value)) return value;
    const TouchedValue *entry = (const TouchedValue *)value - 1;
    return memcpy(make_object(table, entry->header, entry->size), value, entry->size);
}

// The value of a word in braces that is no symbol.
static char *make_held_value(char **table, const int64_t *types, int64_t key) {
    const int64_t word = get_val_word(key);
    if (get_val_kind(key) == VAL_NUMBER) return make_word(table, types[INT_TYPE], word);
    char *object = make_object(table, types[BOOL_TYPE], 1);
    *object = (char)word;
    return object;
}

// The `TypeError` for a type parameter outside of its limit: `throw_limit_error` of `runtime/MadeType.h`.
static char *make_limit_error(char **table, const int64_t *types) {
    const int64_t got = refused_limit.got;
    int64_t fields[4] = {(int64_t)refused_limit.func};
    fields[1] = copy_message(table, types, refused_limit.parameter->bytes);
    fields[2] = (int64_t)make_word(table, types[DATA_TYPE + get_type_place(table, refused_limit.expected)], (int64_t)table[refused_limit.expected]);
    fields[3] = (int64_t)(is_part_value(got) ? make_held_value(table, types, got) : make_word(table, types[DATA_TYPE + get_type_place(table, got)], (int64_t)table[got]));
    return memcpy(make_object(table, types[TYPE_ERROR], sizeof fields), fields, sizeof fields);
}

static char *make_type_error(char **table, const int64_t *types, int64_t value, int64_t type) {
    if (!value) return make_limit_error(table, types);
    int64_t *object = (int64_t *)make_object(table, types[TYPE_ERROR], 4 * sizeof value);
    // Each field has a value before the next allocation, which can start a search for free memory.
    object[1] = object[2] = object[3] = value;
    // A condition gives the type `Bool` with a `-` before its number.
    object[0] = find_named_symbol(table, type < 0 ? "if" : "typeassert");
    int64_t expected = type < 0 ? -type : type;
    object[2] = (int64_t)make_word(table, types[DATA_TYPE + get_type_place(table, expected)], (int64_t)table[expected]);
    object[1] = copy_message(table, types, "");
    return (char *)object;
}

static char *make_float(char **table, const int64_t *types, int64_t bits, bool is_single) {
    if (!is_single) return make_word(table, types[FLOAT64_TYPE], bits);
    float number = (float)read_float(bits);
    uint32_t word;
    memcpy(&word, &number, sizeof word);
    return make_half_word(table, types[FLOAT32_TYPE], word);
}

// The type of numbers at a place of `enum LanguageType`, or `Bool`, which stands at the place 12 there.
static int64_t get_number_type(const int64_t *types, int64_t place) { return types[place == 12 ? BOOL_TYPE : INT_TYPE + place]; }

// The exception of a number that does not fit into the type at the place `target`. Its field `args` has this type and the number.
static char *make_number_error(char **table, const int64_t *types, const char *function, int64_t target, char *number, int64_t text) {
    char *values[] = {make_word(table, types[DATA_TYPE], (int64_t)table[get_number_type(types, target)]), number};
    int64_t arguments = (int64_t)make_tuple(table, types[TUPLE_TYPE], 2, values);
    int64_t *object = (int64_t *)make_object(table, types[INEXACT_ERROR], 3 * sizeof text);
    object[0] = find_named_symbol(table, function);
    object[1] = arguments;
    object[2] = text;
    return (char *)object;
}

// The exception of the last refused call: its values, the text of the reason, and the text of `showerror`.
static char *make_method_error(char **table, const int64_t *types) {
    int64_t skipped = refused_call.type != 0, count = refused_call.count + skipped;
    char *values[count + 1];
    memcpy(values + skipped, refused_call.values, refused_call.count * sizeof *values);
    if (skipped) values[0] = make_word(table, types[DATA_TYPE], (int64_t)table[refused_call.type]);
    int64_t arguments = (int64_t)make_tuple(table, types[TUPLE_TYPE], count, values);
    int64_t reason = copy_message(table, types, fault_text), text = copy_message(table, types, method_text.bytes);
    int64_t *object = (int64_t *)make_object(table, types[METHOD_ERROR], 3 * sizeof text);
    object[0] = arguments;
    object[1] = reason;
    object[2] = text;
    return (char *)object;
}

// The exception of the last fault, with the type, the fields and the texts of Julia 1.14. Julia has no broken condition.
static char *make_exception(char **table, const int64_t *types) {
    static const char *const types_of_floats[] = {"Int64", "UInt8", "Int32", "UInt32", "UInt64", "Int8", "Int16", "UInt16", [12] = "Bool"};   // as from `FIRST_TYPE` on
    static const char *const functions_of_numbers[] = {"trunc", "convert", "Bool"};         // as in `make_conversion_number`
    int64_t first = thrown.first, second = thrown.second;
    switch ((enum FaultKind)thrown.kind) {
    case FAULT_INDEX:
    case FAULT_TEXT_BOUNDS: {
        char *index = make_word(table, types[INT_TYPE], first);
        // Julia calls a function with a variable number of indexes for an array.
        if (thrown.kind == FAULT_INDEX && !is_tuple(table, (const char *)second)) index = make_tuple(table, types[TUPLE_TYPE], 1, &index);
        return make_two_words(table, types[BOUNDS_ERROR], second, (int64_t)index);
    }
    // Julia gives the number of a field as it is.
    case FAULT_FIELD_BOUNDS: {
        char *values[] = {second < 0 ? make_word(table, types[DATA_TYPE], -second) : (char *)second, make_word(table, types[INT_TYPE], first)};
        return make_two_words(table, types[BOUNDS_ERROR], (int64_t)values[0], (int64_t)values[1]);
    }
    case FAULT_TEXT_INDEX: return make_two_words(table, types[STRING_INDEX_ERROR], second, first);
    case FAULT_DIVISION: return make_object(table, types[DIVIDE_ERROR], 0);
    case FAULT_NUMBER:
        return make_number_error(table, types, functions_of_numbers[second % 4], second / 4 % 16, make_word(table, get_number_type(types, second / 64), first),
                                 write_inexact_text(table, types, first, second));
    case FAULT_FLOAT:
        // The definition of `showerror` writes the float.
        return make_number_error(table, types, types_of_floats[second / 2], second / 2, make_float(table, types, first, second % 2), copy_message(table, types, ""));
    case FAULT_SQRT: {
        int64_t number = (int64_t)make_float(table, types, first, second);
        return make_two_words(table, types[DOMAIN_ERROR], number, copy_message(table, types, SQRT_MESSAGE));
    }
    case FAULT_EXPONENT: {
        char message[EXPONENT_MESSAGE_ROOM];
        write_exponent_message(message, first);
        int64_t number = (int64_t)make_word(table, types[INT_TYPE], first);
        return make_two_words(table, types[DOMAIN_ERROR], number, copy_message(table, types, message));
    }
    case FAULT_EMPTY_ARRAY: return make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, EMPTY_ARRAY_MESSAGE));
    case FAULT_SYMBOL: return make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, SYMBOL_MESSAGE));
    case FAULT_ARGUMENT: return make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, first == ARGUMENT_INDEX ? fault_text : first == ARGUMENT_STEP ? STEP_MESSAGE :
                                                                                    first == ARGUMENT_FIELDS ? FIELDS_MESSAGE : first == ARGUMENT_NO_VALUE ? NO_VALUE_MESSAGE : COUNT_MESSAGE));
    case FAULT_UNDEFINED: return make_object(table, types[UNDEF_REF_ERROR], 0);
    case FAULT_VARIABLE:
        // The field `scope` has an open type, so its symbol is an object with a type.
        return make_two_words(table, types[UNDEF_VAR_ERROR], (int64_t)find_symbol(table, (const Text *)first), (int64_t)make_word(table, types[SYMBOL_TYPE], find_named_symbol(table, second ? "static_parameter" : "local")));
    case FAULT_NULL_ADDRESS: return make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, NULL_MESSAGE));
    case FAULT_NO_NUMBER: return make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, number_message->bytes));
    case FAULT_OVERFLOW: return make_word(table, types[OVERFLOW_ERROR], copy_message(table, types, number_message->bytes));
    case FAULT_CODE_POINT: return make_half_word(table, types[CODE_POINT_ERROR], (uint32_t)first);
    case FAULT_CHARACTER: return make_half_word(table, types[INVALID_CHAR_ERROR], (uint32_t)first);
    case FAULT_METHOD: return make_method_error(table, types);
    case FAULT_TYPE: return make_type_error(table, types, first, second);
    case FAULT_C_FUNCTION: return make_word(table, types[ERROR_EXCEPTION], copy_message(table, types, fault_text));
    case FAULT_NOT_YET: {
        const Text *reason = (const Text *)first;           // or 0, and then the text is in `fault_text`
        Array bytes = {.elements = reason ? (char *)reason->bytes : fault_text, .count = reason ? reason->count : (int64_t)strlen(fault_text)};
        return make_word(table, types[MISSING_FORM_ERROR], (int64_t)make_text(table, &bytes, types[TEXT_TYPE]));
    }
    case FAULT_FIELD: return make_two_words(table, types[FIELD_ERROR], (int64_t)table[first], second);
    case FAULT_REQUIRES: return make_condition_error(table, types, "requires", (int64_t)make_object(table, types[NOTHING_TYPE], 0), first);
    case FAULT_PROVIDES: return make_condition_error(table, types, "provides", second, first);
    case FAULT_MAINTAINS: return make_condition_error(table, types, "maintains", (int64_t)take_touched_value(table, (char *)second), first);
    default: fail("a fault without an exception reached a `catch`");
    }
}

static char *take_exception(char **table, const int64_t *types) {
    Machine *machine = get_machine(table);
    if (!machine->exception) machine->exception = make_exception(table, types);
    return machine->exception;
}

// Makes a struct with an array of the numbers of `get_call_numbers`. With `is_shown` the program can print them. Otherwise the array is an empty list for the program,
// and the numbers are in the room behind it, for `read_failed_calls`.
static char *make_call_list(char **table, const WaitingCalls *calls, bool is_shown, int64_t type, int64_t array_type) {
    int64_t numbers[1 + WAITING_CALL_NUMBERS] = {0}, first = is_shown ? 0 : 1, room = first + get_call_numbers(calls, numbers + first);
    Array *array = (Array *)make_object(table, array_type, sizeof *array);
    *array = (Array){make_elements(table, array_type, room, sizeof *numbers), is_shown ? room : 1, room};
    memcpy(array->elements, numbers, room * sizeof *numbers);
    return make_word(table, type, (int64_t)array);
}

// Reads the calls that waited at the exception of a failed task.
static void read_failed_calls(WaitingCalls *calls, const Task *task) {
    const Array *numbers = *(const Array *const *)task->backtrace;
    read_call_numbers(calls, (const int64_t *)numbers->elements + (numbers->room > numbers->count));
}

// Makes the value of `catch_backtrace()` from the list that its `catch` kept. It has no calls in an executable.
static char *make_backtrace(char **table, const WaitingCalls *calls, int64_t type, int64_t array_type) {
    WaitingCalls all;
    continue_calls(&all, calls, NULL);
    if (calls->count == ONLY_FIRST_WORDS) all.count = 0;
    return make_call_list(table, &all, true, type, array_type);
}

// The values whose address C keeps, from `fix_address!` until `free_address!`. A value that the program fixes two times needs two frees.
// A program fixes few values, so a list is enough. A search keeps each one alive and at its place.
typedef struct {
    char *value;
    int64_t count;
} FixedValue;

static FixedValue *fixed_values;
static int64_t fixed_count, fixed_room;

// A method that declares what it changes does not change the memory of the run. So a function of the language that changes it ends the run
// while such a declaration is active.
static void check_memory_change(char **table, const char *function_name) {
    int64_t declaration = get_machine(table)->active_writes_declaration;
    if (declaration) stop(table, FAULT_DECLARES, declaration, (int64_t)function_name);
}

// ---------------------------------------------------------------------------------------------------------------- what the tasks need
//
// `Task.c` has the tasks.

_Noreturn void stop_in_run(char **table, int64_t kind, int64_t first, int64_t second) { stop(table, kind, first, second); }

_Noreturn void throw_in_run(char **table, char *exception) { throw_exception(table, exception); }

_Noreturn void throw_error(char **table, const char *message) {
    const int64_t *types = get_machine(table)->tasks->types;
    throw_exception(table, make_word(table, types[ERROR_EXCEPTION], copy_message(table, types, message)));
}

_Noreturn void throw_task_failure(char **table, Task *task) {
    throw_exception(table, make_word(table, get_machine(table)->tasks->types[TASK_FAILED_EXCEPTION], (int64_t)task));
}

// Each function of the tasks changes the memory of the run, and what a wait gives depends on the other tasks. A read of a file has the same facts as a wait.
void check_task_use(char **table, const char *function_name, bool is_wait) {
    check_memory_change(table, function_name);
    if (is_wait) check_same_result(table, function_name);
}

// `errormonitor` can write to the standard error, which is an effect outside of the program, as a C function.
void check_outside_effect(char **table, const char *function_name) {
    int64_t declaration = get_machine(table)->active_declaration;
    if (declaration) stop(table, FAULT_DECLARES, declaration, (int64_t)function_name);
}

static int64_t exit_code = -1;           // of the `exit` that ended the last run, or -1

// `exit(code)` of the library: ends the run, and no `catch` and no `finally` runs. Only the program itself ends its process with this code. For a test and for each other
// function that a server calls, this is a fault.
_Noreturn void stop_at_exit(char **table, int64_t code) {
    exit_code = code & 255;
    snprintf(fault_text, sizeof fault_text, "`exit(%" PRId64 ")` ended the run", code);
    stop(table, FAULT_FILE, 0, 0);
}

// The code of the `exit` that ended the last run, or -1 when none did. The next question gives -1.
int64_t take_exit_code(void) {
    int64_t code = exit_code;
    exit_code = -1;
    return code;
}

// Ends the run of a test that did with a file what no test can do.
_Noreturn void stop_at_file(char **table, const char *text) {
    snprintf(fault_text, sizeof fault_text, "%s", text);
    stop(table, FAULT_FILE, 0, 0);
}

_Noreturn void throw_argument_error(char **table, const char *message) {
    const int64_t *types = get_machine(table)->tasks->types;
    throw_exception(table, make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, message)));
}

static const TypeDescription *describe_array(char **table, const Array *array) { return find_description(table, get_type(array), (const char *)array); }

int64_t find_element_size(char **table, const Array *array) { return describe_array(table, array)->size; }

// Whether the elements of an array have the type `Float64`.
bool has_floats(char **table, const Array *array) {
    return find_julia_part(describe_array(table, array))->count == get_machine(table)->tasks->types[FLOAT64_TYPE];
}

// The exception of `sleep(seconds)` for a number below 0, for `NaN`, and for one whose milliseconds do not fit into a `UInt64`, as in Julia.
enum { UINT64_PLACE = 4 };              // among the types of the language, from `FIRST_TYPE` on
_Noreturn void throw_sleep_error(char **table, double seconds, char *value) {
    const int64_t *types = get_machine(table)->tasks->types;
    if (seconds > 0) {
        int64_t bits;
        memcpy(&bits, &seconds, sizeof bits);
        stop(table, FAULT_FLOAT, bits, 2 * UINT64_PLACE);
    }
    char number[PART_SIZE], message[80];
    TextPart part = make_shown_part(table, value);
    if (part.kind == PART_SHOWN_FLOAT32) part.kind = PART_FLOAT32;
    snprintf(message, sizeof message, "cannot sleep for %.*s seconds", (int)write_part(number, &part), number);
    throw_exception(table, make_word(table, types[ARGUMENT_ERROR], copy_message(table, types, message)));
}

int64_t get_named_symbol(char **table, const char *name) { return find_named_symbol(table, name); }

int64_t get_task_type(const TaskLine *tasks) { return tasks->types ? tasks->types[TASK_TYPE] : 0; }

Task *make_task_object(char **table, const int64_t *types) {
    const uint16_t before = enter_common_memory(table);         // another task can have the task
    char *nothing = make_object(table, types[NOTHING_TYPE], 0);
    Task *task = (Task *)make_object(table, types[TASK_TYPE], sizeof *task);
    *task = (Task){.state = find_named_symbol(table, "runnable"), .result = nothing, .exception = nothing, .storage = nothing, .is_sticky = true};
    leave_common_memory(table, before);
    return task;
}

// Keeps the last exception and the calls that waited at it as those of the task. In an executable, a call has no method but only its place in the code, for the line at the end
// of the run. So the program prints none of them.
void note_task_failure(char **table, Task *task) {
    const int64_t *types = get_machine(table)->tasks->types;
    task->result = task->exception = take_exception(table, types);
    task->backtrace = make_call_list(table, &thrown_calls, !lists_each_fault, types[BACKTRACE_TYPE], types[NUMBERS_TYPE]);
}

// Writes the exception of a failed task to the standard error, in one line. Of a task that failed in a wait for another one, this is the first exception.
void write_task_failure(char **table, const Task *task) {
    const char *exception = task->exception;
    while (has_type_name(table, exception, "TaskFailedException")) exception = (*(const Task *const *)exception)->exception;
    char *text = NULL, *line;
    size_t size;
    write_value_text(table, exception, &text, &size);
    int line_size = asprintf(&line, "UNHANDLED TASK ERROR: %.*s\n", (int)size, text);
    if (line_size < 0) fail("cannot write the exception of a task");
    finish_output(false);               // the text of the program comes before the line
    ssize_t written = write(STDERR_FILENO, line, (size_t)line_size);      // nobody can read a text that the system does not take
    (void)written;
    free(line);
    free(text);
}

// Calls a function that is a value, without other values, as the code of a program does (`write_find_entry_helper` of `compiler/LlvmHelper.gl`).
char *call_function_value(char **table, char *function) {
    char *entry = find_marked_entry(table, function, 0);
    if (entry) return ((char *(*)(char **, char *))entry)(table, function);
    ((char *)table)[-get_type(function)] = 1;
    if (write_call_reason(table, (int64_t)function, 0, true) != FAULT_METHOD) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    refuse_values(table, 0, 0, NULL);
}

static void fix_address(char **table, char *value) {
    check_memory_change(table, "fix_address!");
    for (int64_t index = 0; index < fixed_count; index++) {
        if (fixed_values[index].value == value) {
            fixed_values[index].count++;
            return;
        }
    }
    if (fixed_count == fixed_room) {
        fixed_room = 2 * fixed_room + 8;
        fixed_values = reallocate(fixed_values, fixed_room * sizeof *fixed_values);
    }
    fixed_values[fixed_count++] = (FixedValue){value, 1};
}

// The highest bit of the 4 bytes after the number of the type: C saw the address of the value, so the value does not move any more, as in Julia.
// A block of elements has a negative number of 8 bytes there, so only a struct that can change, an array and a text has this bit.
static const uint32_t C_ADDRESS_BIT = (uint32_t)1 << 31;

// The lowest of the other 31 bits of a text, whose number of `objectid` comes from its bytes: the text is a copy of another one, or it has one.
static const uint32_t COPIED_BIT = 1;

static uint32_t *get_flags(char *value) { return (uint32_t *)(value - HEADER_SIZE + 4); }

void set_c_address_bit(char *value) { *get_flags(value) |= C_ADDRESS_BIT; }

// Gives whether the value had the bit. It writes only a bit that is there, so it never writes into a constant in the block of the code.
static bool clear_c_address_bit(char *value) {
    if (!(*get_flags(value) & C_ADDRESS_BIT)) return false;
    *get_flags(value) &= ~C_ADDRESS_BIT;
    return true;
}

// The last free of a fixed value, or the first free of a value that C saw, lets it move again.
static void free_address(char **table, char *value) {
    check_memory_change(table, "free_address!");
    for (int64_t index = 0; index < fixed_count; index++) {
        if (fixed_values[index].value == value) {
            if (--fixed_values[index].count == 0) {
                fixed_values[index] = fixed_values[--fixed_count];
                clear_c_address_bit(value);
            }
            return;
        }
    }
    if (!clear_c_address_bit(value)) stop(table, FAULT_NOT_FIXED, 0, 0);
}

// The number of `objectid` of an array or of a struct that can change: the next number of the run at the first ask. It lies in the other 31 bits
// of the flags, so a move copies it with the value. After 2^31 - 1 numbers the numbers start again at 1. This does no harm, because an `IdDict`
// compares the values too.
static void write_constant_flags(ConstantValues *constants, char *value, uint32_t flags);
static int64_t compute_object_number(char **table, char *value) {
    check_memory_change(table, "objectid");
    check_same_result(table, "objectid");
    uint32_t *flags = get_flags(value);
    if (!(*flags & ~C_ADDRESS_BIT)) {
        Machine *run = get_machine(table);
        run->object_count = run->object_count % ~C_ADDRESS_BIT + 1;
        write_constant_flags(run->constant_values, value, *flags | run->object_count);
    }
    return *flags & ~C_ADDRESS_BIT;
}

static void search_on_request(char **table);
static void note_c_address(char **table, char *value);
static void arrive_at_check(char **table);
static void (*call_code_hook)(char **table);    // while new code with a hook runs (`NewCode.h`)

// The value of `checks_left` when no stop and no setting waits for a check. A run does not count it down in a hundred years.
static const int64_t CHECKS_WITHOUT_STOP = (int64_t)1 << 62;

// ---------------------------------------------------------------------------------------------------------------- the table of selections
//
// A call with values of open types asks `select_method` for the entry of the method that wins for the types of these values, and `hasmethod`
// asks `has_method`. A row of the table holds the block of `methods` of the call, the descriptions of the types, and the slot of the entry, or 0 when no
// method fits: `has_method` then gives false, and a call ends the run. The block of `compiler/SelectionCode.gl` names the methods that can fit, and
// the description of a type its supertypes. A comparison of the types in braces reads other descriptions too, as that of `Label` for the question whether
// a `Vector{Label}` is a `Vector{<:Item}`. So the row has the number and the description of each type that the selection read, and it counts only while these types
// have these descriptions. Two programs with another block or with another supertype of a type have other rows, so a traced run, a program
// after an edit and an instance after an update never use a row of another program. The table lies outside the region, so a search does not see it. A
// copy of the process of the tests starts with the table of this process, which ran no function.

// The bit in the number of the methods of a block, when the language computes the call for values that no method of the program takes, such as `a + b`.
// `select_method` then gives NULL for such values, and the code of the call computes them.
static const int64_t LANGUAGE_MARK = (int64_t)1 << 32;
// The bit there when the block has the types of its methods as forms, which `TypeMatch.h` reads.
static const int64_t FORMS_MARK = (int64_t)1 << 33;
// The bit for the call of a struct, whose first value is this struct and no argument.
static const int64_t CALLED_MARK = (int64_t)1 << 34;
// The bit there when Julia can have a winner for two methods where none accepts fewer types. The block then has the rows of the sure losses behind those of the order.
static const int64_t HIDDEN_WINNER_MARK = (int64_t)1 << 36;
// The bit for the call of a type in braces, such as `Held{Int}(value)`. The last type of the call is then `Vector{Held{Int}}`, which stands for this type and for no value.
static const int64_t MADE_MARK = (int64_t)1 << 35;

// The bit there when a method has a type such as `Type{Label}` or `Val{:dark}`. The numbers of `DataType`, `UnionAll`, `Union`, `Core.TypeofBottom` and `Val` stand before the methods then. The key of a value that is a type is the address
// of this value, a description, with `TYPE_VALUE_MARK`, and the key of a `Val` is its 8 bytes.
static const int64_t TYPES_MARK = (int64_t)1 << 37;
// The bit for a call of a function with the name `map`, whose second value can be a tuple with names. The words before the methods then have the bit of each method that leaves such a tuple to
// the language, because it also takes other values.
static const int64_t MAP_MARK = (int64_t)1 << 38;
// The bit there when the block has exact codes of its methods. The last word of the block is the count of the words before it that they need: for each code the place of its
// method, its entry, and the type of each type parameter of the method.
static const int64_t EXACT_CODES_MARK = (int64_t)1 << 39;
// The bit for an `invoke` whose method can have type parameters. The first half of the types of the call are the written types, which select the method. The second half are the types of
// the values, which give the type parameters.
static const int64_t WRITTEN_MARK = (int64_t)1 << 40;
// The bit for a call of a type for which Julia has more constructors than the library, such as `Set`. `FEWER_NAMES` of the compiler has their names.
static const int64_t FEWER_MARK = (int64_t)1 << 41;

// The number of the places of a call with `count` types.
static int64_t count_places(const int64_t *methods, int64_t count) { return methods[0] & WRITTEN_MARK ? count / 2 : count; }

typedef struct {
    const int64_t *methods;             // NULL for an empty row
    int64_t entry;                      // the slot of the entry, or 0 when no method fits; for the use of a field what `find_field_entry` gives
    const int64_t *selected;            // the types that the selection found for the type parameters of the method, or NULL for a method without them
    uint32_t key_place;                 // the place of the key of the row beside `methods`, in `selection_keys`
    uint16_t count, read_count;         // the words of the key, and the types that the selection read, after the key: the type number and the address of the description of each one
} Selection;

// The types whose descriptions a comparison reads, each one with the address of its description.
struct TypeReads {
    int64_t count, room, *items;
};
static TypeReads selection_reads;       // of the selection that the process makes now; empty in a run whose program never changes, where no type gets another description
static bool is_program_fixed(void);

// The time limit can end a run between two instructions of C code, and the process of a program continues with the next step. So a room is written after the memory that has it, and the
// count of the keys before the row that uses them. An end between the two leaves memory that no row uses, or rows that a call selects again.
static Selection *selections;
static int64_t selection_room;          // a power of 2
static int64_t selection_count;
static int64_t *selection_keys;
static int64_t selection_keys_count, selection_keys_room;
// The record of a test: each new row, as the slot of `select`, the number of the types, and the types. The first number is the number of
// the numbers after it.
static int64_t *selection_record;
static int64_t selection_record_size;

void record_selections(int64_t *record, int64_t size) {
    selection_record = record;
    selection_record_size = size;
}

// The place for the key of a call, after the keys of the rows. A new row keeps it there, so a call that finds its row copies nothing.
static int64_t *make_key_room(int64_t count) {
    if (selection_keys_count + count > selection_keys_room) {
        int64_t room = 2 * (selection_keys_count + count) + 16;
        selection_keys = reallocate(selection_keys, room * sizeof *selection_keys);
        __atomic_signal_fence(__ATOMIC_SEQ_CST);
        selection_keys_room = room;
    }
    return selection_keys + selection_keys_count;
}

static uint64_t hash_selection(const int64_t *methods, const int64_t *key, int64_t count) {
    uint64_t hash = (uint64_t)methods * 0x9E3779B97F4A7C15u;
    for (int64_t index = 0; index < count; index++) hash = (hash ^ (uint64_t)key[index]) * 0x9E3779B97F4A7C15u;
    return hash ^ (hash >> 29);
}

// A key has few numbers, so a loop compares them with fewer instructions than `memcmp`.
static bool has_same_key(const Selection *row, const int64_t *key) {
    const int64_t *other = selection_keys + row->key_place;
    for (int64_t index = 0; index < row->count; index++)
        if (other[index] != key[index]) return false;
    return true;
}

// Whether each type that the selection of a row read has the same description now.
static bool has_same_reads(char **table, const Selection *row) {
    const int64_t *read = selection_keys + row->key_place + row->count;
    for (int64_t index = 0; index < row->read_count; index++)
        if ((int64_t)table[read[2 * index]] != read[2 * index + 1]) return false;
    return true;
}

// The row of a call, or the empty row at its place.
static Selection *find_selection_row(char **table, const int64_t *methods, const int64_t *key, int64_t count) {
    uint64_t index = hash_selection(methods, key, count) & (selection_room - 1);
    while (selections[index].methods) {
        Selection *row = &selections[index];
        if (row->methods == methods && row->count == count && has_same_key(row, key) && has_same_reads(table, row)) return row;
        index = (index + 1) & (selection_room - 1);
    }
    return &selections[index];
}

// The near rows: a small table before the table of selections, with the rows that the run used last. The key of a near row has the numbers of the slot and of the types, and not the
// addresses behind them, so a call that finds its row there reads no name, no description and no block of methods. A row stands at one of two places, which its hash gives. A new row takes its
// first place, and the old row there moves to its other one. With only one place for each key, two calls of a loop could take it from each other in each round.
// Such a row says nothing about the descriptions that its selection read. So the near rows hold only for the program table of the run, and each new run, entry and name empties them.
// A traced run has two tables with other code for the same slots, and none of them is that of the run, so it uses only the table of selections.
typedef struct {
    uint64_t place, others;             // the use, the slot and the first type; and the other types or the address of the name. No slot is 0, so the `place` of an empty row is 0
} NearKey;
typedef struct {
    NearKey key;
    int64_t entry;
    const int64_t *selected;
} NearRow;
enum NearUse { NEAR_SELECT, NEAR_FIELD, NEAR_CALLED_FIELD, NEAR_PROPERTY, NEAR_NEW_PROPERTY };
enum { NEAR_NUMBER_BITS = 25 };         // the bits of the number of a slot or of a type that the run made
_Static_assert(SLOT_LIMIT + MADE_TYPE_LIMIT < 1 << NEAR_NUMBER_BITS, "a number needs more bits in a near row");
// The near rows lie behind the table of selections in the same memory and grow with it, so a program with few rows writes into few pages.
enum { FIRST_ROOM_BITS = 6, LAST_NEAR_BITS = 10 };      // the first room of the table of selections and the largest number of near rows are 2 to these powers
enum { NEAR_MOVES = 4 };                // the most rows that a new near row moves. In a program with more calls than places, most new rows move so many
static NearRow no_near_rows[2];         // of a process whose table of selections is empty
static NearRow *near_rows = no_near_rows;
static int near_shift = 63;             // only the highest bits of a hash depend on each bit of the key, so they give the place
static bool has_near_rows;
static char **near_table;               // the program table of the run, or NULL

static NearKey make_near_key(enum NearUse use, int64_t slot, int64_t type, uint64_t others) {
    return (NearKey){(uint64_t)use << 2 * NEAR_NUMBER_BITS | (uint64_t)type << NEAR_NUMBER_BITS | (uint64_t)slot, others};
}

// The key of a call with at most three types, or an empty key. A type that is a value has no number, so it fits only in the last place of a call with one or two types.
static NearKey make_near_select_key(int64_t methods_slot, const int64_t *types, int64_t count) {
    if (count == 1) return make_near_key(NEAR_SELECT, methods_slot, 0, types[0]);
    if (count == 2 && types[0] >> NEAR_NUMBER_BITS == 0) return make_near_key(NEAR_SELECT, methods_slot, types[0], types[1]);
    if (count == 3 && (types[0] | types[1] | types[2]) >> NEAR_NUMBER_BITS == 0)
        return make_near_key(NEAR_SELECT, methods_slot, types[0], (uint64_t)types[1] << 32 | (uint64_t)types[2]);
    return (NearKey){0, 0};
}

// The first place of a key is `hash >> near_shift`.
static inline uint64_t hash_near_key(NearKey key) { return (key.place ^ (key.others << 32 | key.others >> 32)) * 0x9E3779B97F4A7C15u; }

// Of the two places of a key, the one that is not `place`.
static inline uint64_t get_other_place(uint64_t hash, uint64_t place) { return place ^ ((hash << LAST_NEAR_BITS) >> near_shift | 1); }

static inline bool is_near_row(const NearRow *row, NearKey key) { return row->key.place == key.place && row->key.others == key.others; }

// The near row at the first place of a key, or NULL. Most rows stand there, so each call begins with this search.
static inline const NearRow *find_near_row(char **table, NearKey key) {
    const NearRow *row = &near_rows[hash_near_key(key) >> near_shift];
    return is_near_row(row, key) && table == near_table ? row : NULL;
}

// The near row at the other place of a key, or NULL. Each function that asks the table of selections looks there first, so a call whose row stands at its first place pays nothing for this search.
static RARE const NearRow *find_moved_row(char **table, NearKey key) {
    uint64_t hash = hash_near_key(key);
    const NearRow *row = &near_rows[get_other_place(hash, hash >> near_shift)];
    return key.place && is_near_row(row, key) && table == near_table ? row : NULL;
}

// The time limit can end the run at each instruction here, and the process of a program continues with the next step. So the mark that there are rows comes first.
// No search sees a row in the middle of a move: only the thread of the run reads and writes the rows, each search copies its answer before other code runs, and a new run empties them.
static RARE void write_near_row(char **table, NearKey key, int64_t entry, const int64_t *selected) {
    if (!key.place || table != near_table) return;
    has_near_rows = true;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    NearRow row = {key, entry, selected};
    uint64_t place = hash_near_key(key) >> near_shift;
    for (int moves = 0;; moves++) {
        NearRow old = near_rows[place];
        near_rows[place] = row;
        if (!old.key.place || moves == NEAR_MOVES) return;
        row = old;
        place = get_other_place(hash_near_key(row.key), place);
    }
}

RARE void clear_near_rows(void) {
    if (has_near_rows) memset(near_rows, 0, sizeof *near_rows << (64 - near_shift));
    has_near_rows = false;
}

static Selection *find_empty_row(Selection *table, int64_t room, const int64_t *methods, const int64_t *key, int64_t count) {
    uint64_t index = hash_selection(methods, key, count) & (room - 1);
    while (table[index].methods) index = (index + 1) & (room - 1);
    return &table[index];
}

static RARE void grow_selections(void) {
    Selection *old = selections;
    int64_t old_room = selection_room, room = old_room ? 2 * old_room : 1 << FIRST_ROOM_BITS;
    int shift = __builtin_clzll(room) + 1;
    if (shift < 64 - LAST_NEAR_BITS) shift = 64 - LAST_NEAR_BITS;
    Selection *table = allocate(1, room * sizeof *table + (sizeof *near_rows << (64 - shift)));
    for (int64_t index = 0; index < old_room; index++) {
        if (!old[index].methods) continue;
        *find_empty_row(table, room, old[index].methods, selection_keys + old[index].key_place, old[index].count) = old[index];
    }
    near_shift = 63;                    // the two first places are there in each room
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    near_rows = (NearRow *)(table + room);
    selections = table;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    near_shift = shift;
    selection_room = room;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    free(old);
}

// Marks a type whose description a comparison reads, and puts it into `reads` when this is not NULL.
static const TypeDescription *read_type(char **table, int64_t type, TypeReads *reads) {
    mark_type(table, type);
    if (reads) {
        bool is_known = false;
        for (int64_t index = 0; index < reads->count; index++) is_known |= reads->items[2 * index] == type;
        if (!is_known) {
            if (reads->count == reads->room) {
                reads->room = 2 * reads->room + 8;
                reads->items = reallocate(reads->items, 2 * reads->room * sizeof *reads->items);
            }
            reads->items[2 * reads->count] = type;
            reads->items[2 * reads->count++ + 1] = (int64_t)table[type];
        }
    }
    return (const TypeDescription *)table[type];
}

static bool is_type_below(char **table, int64_t type, int64_t other, TypeReads *reads);

// The types of the parts of a tuple type without names: `count` types, with `step` words from one to the next, and the type of each part after them, or 0 when the type
// has no part that repeats. `Tuple` has a part that repeats, with the type `Any`.
typedef struct {
    int64_t count, step, repeated;
    const int64_t *types;
} TupleTypes;

static bool read_tuple_types(const TypeDescription *description, TupleTypes *found) {
    const int64_t *types = description->places + description->place_count + 1;
    const JuliaPart *part = find_julia_part(description);
    if (description->kind == DESCRIPTION_REPEATED) *found = (TupleTypes){types[-1] - 1, 1, types[types[-1] - 1], types};
    else if (description->kind == DESCRIPTION_TUPLE && !has_part_names(part)) *found = (TupleTypes){0, 1, part->fields[0], types};
    else if (part->kind == VALUE_TUPLE) *found = (TupleTypes){part->count, 2, 0, part->fields + 1};
    else return false;
    return true;
}

static int64_t get_tuple_type(const TupleTypes *tuple, int64_t place) { return place < tuple->count ? tuple->types[place * tuple->step] : tuple->repeated; }

// Whether each tuple with the parts `parts` is one with the parts `others`, as `is_tuple_subtype` of `compiler/Tuple.gl` says.
static bool is_tuple_below(char **table, const TupleTypes *parts, const TupleTypes *others, TypeReads *reads) {
    if (others->repeated ? parts->count < others->count : parts->repeated || parts->count != others->count) return false;
    for (int64_t place = 0; place < parts->count + (parts->repeated != 0); place++)
        if (!is_type_below(table, get_tuple_type(parts, place), get_tuple_type(others, place), reads)) return false;
    return true;
}

static bool is_inline_tuple_kind(int64_t kind) { return kind == VALUE_TUPLE || kind == VALUE_NAMED_TUPLE; }

// Whether no part of a tuple type leaves its type to the run.
static bool has_exact_parts(char **table, const JuliaPart *part, TypeReads *reads) {
    check_type_stack(table);
    for (int64_t index = 0; index < part->count; index++) {
        const TypeDescription *description = read_type(table, part->fields[2 * index + 1], reads);
        const JuliaPart *inner = find_julia_part(description);
        if (inner->kind == VALUE_OPEN || inner->kind == VALUE_OPEN_TUPLE) return false;
        if (inner->kind == VALUE_NAMED_TUPLE && has_parts_limit(inner)) return false;
        if (is_inline_tuple_kind(inner->kind) && !has_exact_parts(table, inner, reads)) return false;
    }
    return true;
}

static bool has_equal_names(const JuliaPart *part, const JuliaPart *other) {
    const Text *names = get_part_names(part), *other_names = get_part_names(other);
    return names->count == other_names->count && memcmp(names->bytes, other_names->bytes, names->count) == 0;
}

// The same for two different types of tuples with names, as `is_named_tuple_subtype` of `compiler/NamedTuple.gl` says.
static bool is_named_tuple_below(char **table, const JuliaPart *part, const JuliaPart *other, TypeReads *reads) {
    if (part->count != other->count || !has_parts_limit(other) || !has_equal_names(part, other)) return false;
    if (!has_parts_limit(part) && !has_exact_parts(table, part, reads)) return false;
    for (int64_t index = 0; index < part->count; index++)
        if (!is_type_below(table, part->fields[2 * index + 1], other->fields[2 * index + 1], reads)) return false;
    return true;
}

// Whether a type in braces fits the type at the same place of another type. As in Julia, `Box{Int}` is not below `Box{Any}`, and it is below `Box{<:Any}`.
static bool fits_part(char **table, bool is_limit, int64_t type, bool is_other_limit, int64_t other, TypeReads *reads) {
    return is_other_limit ? is_type_below(table, type, other, reads) : !is_limit && type == other;
}

static bool fits_braces(char **table, const BracesPart *braces, const BracesPart *other, TypeReads *reads) {
    for (int64_t index = 0; index < other->count; index++) {
        if (!fits_part(table, braces->parts[index].is_limit, braces->parts[index].type, other->parts[index].is_limit, other->parts[index].type, reads)) return false;
    }
    return true;
}

// The same for all types in the braces of a `Vector` type with elements of a type, or of a type below it. `Vector{Int}` is `Array{Int,1}` and below `AbstractArray{Int,1}`.
static bool fits_array_braces(char **table, bool is_limit, int64_t element, const TypeDescription *other_description, TypeReads *reads) {
    const BracesPart *other = find_braces_part(other_description);
    if (other->family != FAMILY_VECTOR && other->family != FAMILY_ABSTRACT_ARRAY && !is_array_struct(other_description)) return false;
    if (!fits_part(table, is_limit, element, other->parts[0].is_limit, other->parts[0].type, reads)) return false;
    return other->count == 1 || fits_part(table, false, PART_VALUE_NUMBER_START + 1, other->parts[1].is_limit, other->parts[1].type, reads);
}

// Whether a type is a union, also `Union{}`, whose list is empty. `Any` and `Type` have the description of a union too. The list of `Any` has a 0, and the one of `Type` has
// `DataType`, `UnionAll`, `Union` and `Core.TypeofBottom`. Each value of `Type` is of one of these types, but `Type` itself is not below their union, so its part for the print has a mark.
static bool is_union_description(const TypeDescription *description) {
    return description->kind == DESCRIPTION_UNION && description->places[description->place_count] != 1 && !find_julia_part(description)->count;
}

// Whether a type is `Union{}`, the type below each other one. No value has it.
static bool is_empty_union(const TypeDescription *description) { return description->kind == DESCRIPTION_UNION && !description->places[description->place_count]; }

// Whether a type is `Any`.
static bool is_any_description(const TypeDescription *description) {
    const int64_t *members = description->places + description->place_count;
    return description->kind == DESCRIPTION_UNION && members[0] == 1 && members[1] == 0;
}

// Whether each value of the type `type` is also a value of the type `other`, as `is_subtype` of `compiler/Subtype.gl` says. Each type in braces has a
// description, so the types can be unions and types that leave a part open. A value in braces has none, and only the limit `Any` takes it.
static bool is_type_below(char **table, int64_t type, int64_t other, TypeReads *reads) {
    if (type == other) return true;
    if (is_part_value(other)) return false;
    check_type_stack(table);
    const TypeDescription *other_description = read_type(table, other, reads);
    const int64_t *other_above = other_description->places + other_description->place_count;
    if (is_any_description(other_description)) return true;
    if (is_part_value(type)) return false;
    const TypeDescription *description = read_type(table, type, reads);
    const int64_t *above = description->places + description->place_count;
    if (is_union_description(description)) {
        for (int64_t index = 1; index <= above[0]; index++)
            if (!is_type_below(table, above[index], other, reads)) return false;
        return true;
    }
    if (other_description->kind == DESCRIPTION_UNION) {
        for (int64_t index = 1; index <= other_above[0]; index++)
            if (is_type_below(table, type, other_above[index], reads)) return true;
        // A type such as `Type{<:Item}` names the type `Type` above it.
        for (int64_t index = 1; index <= above[0]; index++)
            if (above[index] == other) return true;
        return false;
    }
    // Here the type is `Any` or `Type`, and the other type is neither one of them nor a union. The last type in the list of `Type` is `Core.AnyType`, which is above it too.
    if (description->kind == DESCRIPTION_UNION) return above[1] != 0 && other == above[above[0]];
    // The list of the supertypes has other types for a tuple type whose last part repeats.
    TupleTypes parts, others;
    if (read_tuple_types(description, &parts)) return read_tuple_types(other_description, &others) && is_tuple_below(table, &parts, &others, reads);
    for (int64_t index = 1; index <= above[0]; index++)
        if (above[index] == other) return true;
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    if (part->kind == VALUE_NAMED_TUPLE && other_part->kind == VALUE_NAMED_TUPLE) return is_named_tuple_below(table, part, other_part, reads);
    const BracesPart *other_braces = find_braces_part(other_description);
    if (!other_braces) return false;
    if (description->kind == DESCRIPTION_ARRAY) return fits_array_braces(table, false, part->count, other_description, reads);
    const BracesPart *braces = find_braces_part(description);
    if (braces && braces->family == FAMILY_VECTOR) return fits_array_braces(table, braces->parts[0].is_limit, braces->parts[0].type, other_description, reads);
    if (braces && braces->family == other_braces->family) return fits_braces(table, braces, other_braces, reads);
    for (int64_t index = 1; index <= above[0]; index++) {
        // The name alone, such as `AbstractBox`, stands behind the type with its braces.
        braces = find_braces_part(read_type(table, above[index], reads));
        if (braces && braces->family == other_braces->family) return fits_braces(table, braces, other_braces, reads);
    }
    return false;
}

static bool is_subtype(char **table, int64_t type, int64_t other) { return is_type_below(table, type, other, NULL); }

// Whether a type leaves a part in its braces open.
static bool has_open_part(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    for (int64_t index = 0; braces && index < braces->count; index++)
        if (braces->parts[index].is_limit) return true;
    return false;
}

// Whether a type can be below another one that is not in the list of its supertypes: the other one leaves a part open, or it is an abstract type of the arrays, which the
// description of an array does not list.
static bool needs_braces(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    return braces && (braces->family == FAMILY_ABSTRACT_ARRAY || has_open_part(description));
}

// Whether a value of the type `type` is of a type that a method accepts: the type itself or one above it. The supertypes follow the places
// in the description of the type.
static bool is_accepted(char **table, int64_t type, const int64_t *accepted, int64_t count, TypeReads *reads) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const int64_t *supertypes = description->places + description->place_count;
    for (int64_t index = 0; index < count; index++) {
        if (accepted[index] == type) return true;
        for (int64_t place = 1; place <= supertypes[0]; place++) {
            if (supertypes[place] == accepted[index]) return true;
        }
        if (needs_braces((const TypeDescription *)table[accepted[index]]) && is_type_below(table, type, accepted[index], reads)) return true;
    }
    return false;
}

// Each executable holds the code for the calls that select a method with type parameters, also one whose program has no such call. So this code is small and not fast. The
// result of a selection is kept, so a call meets it one time for each list of types.
#if !defined(__clang__)
#pragma GCC push_options
#pragma GCC optimize("Os")
#endif
#include "TypeMatch.h"
#if !defined(__clang__)
#pragma GCC pop_options
#endif

#include "FieldNames.h"

// The line `number` of the names of a block of `methods`, which start with the call and end with a zero byte.
static const char *find_selection_name(const char *names, int64_t number, int *size) {
    const char *name = names;
    for (int64_t line = 0; line < number; line++) name = strchr(name, '\n') + 1;
    const char *end = strchr(name, '\n');
    *size = end ? (int)(end - name) : (int)strlen(name);
    return name;
}

// Whether only the run knows the names of the keywords in the call of a block.
static RARE bool has_open_keywords(const char *call) {
    static const char end[] = "; ...::NamedTuple)";
    size_t size = strcspn(call, "\n");
    return size >= sizeof end - 1 && strncmp(call + size - (sizeof end - 1), end, sizeof end - 1) == 0;
}

// Writes the text of Julia for a call that no method fits, or that is ambiguous. The first type of the call of a struct is that of the struct. A text that ends with a `;` still
// needs the keywords of the call.
static RARE void write_selection_text(char **table, int64_t methods_slot, const int64_t *types, int64_t count, bool is_ambiguous) {
    const int64_t *methods = (const int64_t *)table[methods_slot];
    const char *call = (const char *)methods + methods[2];
    start_method_text(is_ambiguous ? "" : "no method matching ");
    if (types) {
        if (methods[0] & MADE_MARK) add_name_mark(find_julia_part((const TypeDescription *)table[types[--count]])->count, NAME_WHOLE);
        else add_name_mark(-methods_slot, NAME_FUNCTION);
        add_method_text(&method_text, "(");
        for (int64_t index = strncmp(call, "::(", 3) == 0; index < count; index++) add_argument_type(types[index]);
        if (!is_ambiguous && has_open_keywords(call)) {
            add_method_text(&method_text, ";");
            return;
        }
        add_name_mark(-methods_slot, NAME_KEYWORDS);
        add_method_text(&method_text, ")");
    } else {
        add_name_mark(-methods_slot, NAME_CALL);
    }
    if (is_ambiguous) add_method_text(&method_text, " is ambiguous.");
}

// Whether the process keeps the shown names of the slot of a block beside its table. The block itself has the long numbers of the things.
static bool has_shown_names(char **table, int64_t methods_slot) {
    Text *const *kept = get_machine(table)->names;
    return kept && kept[methods_slot];
}

// The names of a call and of its methods, one in each line.
static const char *find_block_names(char **table, int64_t methods_slot) {
    const int64_t *methods = (const int64_t *)table[methods_slot];
    return has_shown_names(table, methods_slot) ? get_machine(table)->names[methods_slot]->bytes : (const char *)methods + methods[2];
}

// Whether the name of a method of a block stands before that of another one.
static RARE bool is_named_before(char **table, int64_t methods_slot, int64_t method, int64_t other) {
    int size, other_size;
    const char *names = find_block_names(table, methods_slot);
    const char *name = find_selection_name(names, method + 1, &size), *other_name = find_selection_name(names, other + 1, &other_size);
    int order = memcmp(name, other_name, size < other_size ? size : other_size);
    return order < 0 || (order == 0 && size < other_size);
}

// Whether the key of a value is the type of a tuple with names.
static bool is_named_tuple_key(char **table, int64_t type) {
    return !is_type_value(type) && !is_part_value(type) && has_part_names(find_julia_part((const TypeDescription *)table[type]));
}

// The word of a block after its head and the numbers of `TYPES_MARK`, and the one of its first method.
static const int64_t *find_first_word(const int64_t *methods) { return methods + (methods[0] & TYPES_MARK ? 8 : 3); }

static const int64_t *find_first_method(const int64_t *methods) {
    const int64_t *word = find_first_word(methods);
    return methods[0] & MAP_MARK ? word + ((methods[0] & (LANGUAGE_MARK - 1)) + 63) / 64 : word;
}

// Ends a run at a call `map(f, size)` that no method takes, where `size` is a tuple with names. Julia makes a tuple with the same names, which only the compiler can write. The
// name of the function decides this, so the names of the call go into the record of a test, also for another function.
static RARE void refuse_open_map(char **table, int64_t methods_slot, bool has_map_name) {
    record_slot_name(table, methods_slot, (const Text *)table[methods_slot]);
    if (!has_map_name) return;
    snprintf(fault_text, sizeof fault_text, "`map` needs a tuple whose names the compiler knows");
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// The start of the text for two methods without a winner when Julia can have one. `make_winner_stop` of the compiler has the same text.
static const char NO_WINNER_FACT[] = "the language does not know which method Julia takes: ";

// Writes the reason of a `MethodError` when no method fits the types. The names are those of `find_block_names`.
//
// `types` has the types of the values at the open places of the call, or it is NULL when the names of the call have each type.
static RARE void write_selection_reason(char **table, int64_t methods_slot, const int64_t *types, int64_t count) {
    write_selection_text(table, methods_slot, types, count, false);
    int call_size;
    const char *call = find_selection_name(find_block_names(table, methods_slot), 0, &call_size);
    if (strncmp(call, "print(", 6) == 0) stop(table, write_output_reason(), 0, 0);
    if (((const int64_t *)table[methods_slot])[0] & FEWER_MARK) {
        // The run does not know the methods of Julia, so the reason says no more.
        snprintf(fault_text, sizeof fault_text, "Giulia has no call of this type with these values yet, and Julia can have one");
        stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    }
    if (count == 2 && is_named_tuple_key(table, types[1]))
        refuse_open_map(table, methods_slot, ((const int64_t *)table[methods_slot])[0] & MAP_MARK);
    if (strncmp(call, "setproperty!(", 13) == 0 && (!types || find_julia_part((const TypeDescription *)table[types[1]])->kind == VALUE_SYMBOL)) {
        // The general method of Julia takes each value, so no `catch` can get a `MethodError` here.
        snprintf(fault_text, sizeof fault_text, "no own method fits the call %.*s with the type of the new value; Julia writes the field then, which the language does not do yet; "
                 "test the new value with `isa` first", call_size, call);
        stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    }
    snprintf(fault_text, sizeof fault_text, "no method fits the call %.*s with the types of its values", call_size, call);
}

// Whether a text has the long number of a thing in the place of its name, as `has_thing_number` of the compiler finds it.
static RARE bool has_thing_number(const char *text) {
    for (; (text = strchr(text, '~')); text++)
        if (text[1] >= 'a' && text[1] <= 'z' && strspn(text + 1, "0123456789abcdefghijklmnopqrstuvwxyz") >= 10) return true;
    return false;
}

// The marks of a list whose entries get their order together with their names, as `make_shown_list` of the compiler writes them.
#define LIST_MARK "\U0010fff0"
#define ENTRY_MARK "\U0010fff2"
#define LIST_END_MARK "\U0010fff3"

// Writes the reason of a `MethodError` when the methods `named` fit the types and none of them wins. It names them in the order of the alphabet. When the block
// has long numbers in the place of names, the text has the marks of a list, and the server makes the order when it writes the names. When a name does not fit into the text, the count of
// the methods that are left stands in its place.
static RARE void write_winner_reason(char **table, int64_t methods_slot, const int64_t *types, int64_t count, const int64_t *named, int64_t named_count) {
    static const char end[] = " with the types of its values, and none of them accepts fewer types", separator[] = " and ";
    const int room = sizeof fault_text - sizeof NO_WINNER_FACT - sizeof end - sizeof " and 1234567890123456789 others" - sizeof separator - 3 * sizeof LIST_MARK;
    write_selection_text(table, methods_slot, types, count, true);
    const char *names = find_block_names(table, methods_slot);
    bool has_names = has_shown_names(table, methods_slot) || !has_thing_number(names);
    int name_size;
    const char *name = find_selection_name(names, 0, &name_size);
    int size = snprintf(fault_text, room, "the call %.*s fits ", name_size, name);
    if (size >= room) size = room - 1;
    int start = size;
    if (!has_names) size += sprintf(fault_text + size, LIST_MARK "%s", separator);
    int64_t index = 0;
    for (; index < named_count; index++) {
        const char *before = !has_names ? ENTRY_MARK : index ? separator : "";
        name = find_selection_name(names, named[index] + 1, &name_size);
        if (size + (int)strlen(before) + name_size >= room) break;
        size += sprintf(fault_text + size, "%s%.*s", before, name_size, name);
    }
    if (!has_names) size += sprintf(fault_text + size, LIST_END_MARK);
    if (index == 0) size = start + sprintf(fault_text + start, "%" PRId64 " methods", named_count);
    else if (index < named_count) size += sprintf(fault_text + size, " and %" PRId64 " other%s", named_count - index, named_count - index == 1 ? "" : "s");
    memcpy(fault_text + size, end, sizeof end);
}

// Throws the `MethodError` of a call that no method takes. The code of the call calls this function in place of a method, so the values of the call are its
// arguments. A result of many words comes back at an address, which stands before the arguments then.
static char *throw_refused_call(char **first, ...) {
    va_list rest;
    va_start(rest, first);
    char **table = refused_call.table;
    if (first != table) va_arg(rest, char **);
    if (refused_call.has_called) va_arg(rest, char *);
    for (int64_t index = 0; index < refused_call.count; index++) refused_call.values[index] = va_arg(rest, const char *);
    if (needs_keywords()) {
        method_text.size--;
        add_keyword_types(table, va_arg(rest, const Tuple *));
    }
    va_end(rest);
    if (refused_call.type) write_conversion_text(table, refused_call.values[0], refused_call.type);
    if (refused_call.range_types) refuse_range(table, refused_call.count, refused_call.values, refused_call.range_types);
    finish_method_text(table);
    stop(table, FAULT_METHOD, 0, 0);
}

__attribute__((visibility("hidden"))) extern __typeof__(throw_refused_call) enter_throw_refused_call;

// Gives this function for a call with `count` arguments, whose reason is in `fault_text`.
static RARE char *take_refused_call(char **table, int64_t count, bool has_called) {
    note_refused_call(0, count);
    refused_call.table = table;
    refused_call.has_called = has_called;
    return (char *)enter_throw_refused_call;
}

// The same for a call that selects its method. `count` is the count of the values that select it, with the called struct.
static char *take_refused_selection(char **table, int64_t methods_slot, int64_t count) {
    bool has_called = ((const int64_t *)table[methods_slot])[0] & CALLED_MARK;
    return take_refused_call(table, count - has_called, has_called);
}

static RARE void add_keyword_types(char **table, const Tuple *keywords) {
    TuplePart part = {.tuple = keywords};
    find_next_part(table, &part);
    for (const char *name = read_part_names(table, keywords); find_next_part(table, &part);) {
        int size = (int)strcspn(name, ",");
        add_method_text(&method_text, "%s%.*s::", part.index == 2 ? "; " : ", ", size, name);
        add_value_type(table, make_part_value(table, &part));
        name += size + 1;
    }
    add_method_text(&method_text, ")");
}

// Throws the `MethodError` of a call with the parts of a tuple, whose text of Julia names the type of each part. The parts are the values of the exception. `keywords` is NULL when
// the block has the names of the keywords. `made_type` is the slot of the called type when the block does not name it, and 0 else.
_Noreturn static RARE void refuse_list(char **table, int64_t methods_slot, const Tuple *tuple, const Tuple *keywords, int64_t made_type, bool has_map_name) {
    bool has_called = ((const int64_t *)table[methods_slot])[0] & CALLED_MARK;
    write_selection_reason(table, methods_slot, NULL, 0);
    if (made_type) snprintf(fault_text, sizeof fault_text, "no method of the called type takes each keyword of the call, and their names are %s", read_part_names(table, keywords));
    start_method_text("no method matching ");
    TuplePart part = {.tuple = tuple};
    const char *values[tuple->count + 1];
    int64_t count = 0;
    if (made_type) add_name_mark(made_type, NAME_WHOLE);
    else if (has_called && find_next_part(table, &part)) add_name_mark(get_type(make_part_value(table, &part)), NAME_CALLED);
    else add_name_mark(-methods_slot, NAME_FUNCTION);
    add_method_text(&method_text, "(");
    while (find_next_part(table, &part)) {
        values[count] = make_part_value(table, &part);
        add_value_argument(table, values[count++]);
    }
    if (count == 2 && is_named_tuple(table, values[1])) refuse_open_map(table, methods_slot, has_map_name);
    if (keywords) {
        add_keyword_types(table, keywords);
    } else {
        add_name_mark(-methods_slot, NAME_KEYWORDS);
        add_method_text(&method_text, ")");
    }
    refuse_values(table, 0, count, values);
}

// Calls the entry for each other count of values (`called f(Vararg{Any})`). The code of the call calls this function in place of the entry, with the values of the call as its arguments: the
// first four in registers, and the others behind the return address. The function puts all of them into its frame, behind the called value, so a search for free memory finds them:
//
//   the stack pointer at the call:   | the words of this frame | called | the values | 0, when the count is even | the place behind the call in the code |
//
// The first word is the size of the frame, so a walk of the calls that wait goes over it (`leave_list_frame`). The stack pointer is a multiple of 16 at the call.
__attribute__((visibility("hidden"))) extern char *call_list_entry(char **table, const char *called, ...);
__attribute__((visibility("hidden"))) extern __typeof__(call_list_entry) enter_call_list_entry;
__asm__(".pushsection .text\n"
        ".type call_list_entry, @function\n"
        ".globl call_list_entry\n"
        ".hidden call_list_entry\n"
        "call_list_entry:\n"
        "\tmovq %rsp, %r10\n"
        "\tmovq listed_call+8(%rip), %rax\n"
        "\ttestb $1, %al\n"
        "\tjne 5f\n"
        "\tpushq $0\n"
        "5:\tcmpq $4, %rax\n"
        "\tjbe 6f\n"
        "\tpushq -32(%r10,%rax,8)\n"
        "\tdecq %rax\n"
        "\tjmp 5b\n"
        "6:\tje 4f\n"
        "\tcmpq $2, %rax\n"
        "\tja 3f\n"
        "\tje 2f\n"
        "\ttestq %rax, %rax\n"
        "\tjne 1f\n"
        "\tjmp 0f\n"
        "4:\tpushq %r9\n"
        "3:\tpushq %r8\n"
        "2:\tpushq %rcx\n"
        "1:\tpushq %rdx\n"
        "0:\tpushq %rsi\n"
        "\tmovq %rsp, %rsi\n"
        "\tmovq listed_call+8(%rip), %rdx\n"
        "\tincq %rdx\n"
        "\tsubq %rsp, %r10\n"
        "\tshrq $3, %r10\n"
        "\tincq %r10\n"
        "\tpushq %r10\n"
        "\tcall *listed_call(%rip)\n"
        ".globl list_entry_return\n"
        ".hidden list_entry_return\n"
        "list_entry_return:\n"
        "\tpopq %rcx\n"
        "\tleaq -8(%rsp,%rcx,8), %rsp\n"
        "\tret\n"
        ".popsection\n");

// Whether a value has an entry for each other count of values, which the next call of `call_list_entry` then calls.
static bool find_list_entry(char **table, const char *called, int64_t count) {
    char *entry = find_marked_entry(table, called, CALL_WITH_EACH_COUNT);
    if (!entry) return false;
    listed_call.entry = (__typeof__(listed_call.entry))entry;
    listed_call.count = count;
    return true;
}

// Throws the `MethodError` of a call with keywords, whose called value takes none, or of a call whose values a closure with an argument such as `rest...` does not take, where `keywords` is
// NULL. `values` starts with the called one.
_Noreturn static RARE void refuse_keywords(char **table, const char *const *values, int64_t count, const Tuple *keywords) {
    const char *name = get_type_name(table, (int64_t)values[0]);
    if (has_julia_keywords(name)) {
        snprintf(fault_text, sizeof fault_text, "Giulia has no call of %s as a value with a keyword yet, and Julia has one", name);
        stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    }
    if (write_call_reason(table, (int64_t)values[0], count - 1, false) != FAULT_METHOD) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    if (keywords && method_text.bytes[method_text.size - 1] == '(') {
        for (int64_t index = 1; index < count; index++) add_value_argument(table, values[index]);
        add_keyword_types(table, keywords);
    }
    refuse_values(table, 0, count - 1, values + 1);
}

// Throws the `MethodError` of a call with a list, whose called value takes no such count of values. `values` starts with the called one.
_Noreturn static RARE void refuse_listed_values(char **table, const char *const *values, int64_t count) {
    if (write_call_reason(table, (int64_t)values[0], count - 1, true) != FAULT_METHOD) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    refuse_values(table, 0, count - 1, values + 1);
}

// Whether each value of the call of a block has the type `Any` there, as in `nameof(Any)`. Such a call stands in a text of the language, and Julia names the types of its values.
static RARE bool has_open_values(const char *call) {
    call = strchr(call, '(') + 1;
    while (strncmp(call, "Any, ", 5) == 0) call += 5;
    return strncmp(call, "Any)", 4) == 0;
}

// The same for the code, with the reason: the value `first` takes no such values, `first` is the text, or `first` is the slot of the block of a call.
static char *refuse_call(char **table, int64_t kind, int64_t first, int64_t count, int64_t called) {
    if (kind == CALL_WITH_KEYWORDS || kind == REFUSED_KEYWORDS) {
        const char *const *values = (const char *const *)first;
        if (count < 0) stop_at_list_constructor(table);
        char *entry = kind == CALL_WITH_KEYWORDS ? find_marked_entry(table, values[0], CALL_WITH_NAMES) : NULL;
        if (!entry) refuse_keywords(table, values, count, (const Tuple *)called);
        return entry;
    }
    if (kind == CALL_WITH_LIST) {
        const char *const *values = (const char *const *)first;
        char *entry = find_marked_entry(table, values[0], CALL_WITH_EACH_COUNT);
        if (!entry && takes_count(table, values[0], count - 1)) entry = find_marked_entry(table, values[0], CALL_WITH_MANY);
        if (!entry) refuse_listed_values(table, values, count);
        return entry;
    }
    bool fits_count = count >= 0;
    if (!fits_count) count = -1 - count;
    if (kind == REFUSED_VALUE && fits_count && !called && (is_called_type(table, (const char *)first) || get_type((const char *)first) > SLOT_LIMIT)) {
        // The code looks only in the description of the value, which has no calls of the type itself, and none of a made type in a program that changed them.
        char *entry = find_marked_entry(table, (const char *)first, count);
        if (entry) return entry;
    }
    if (kind == REFUSED_VALUE && fits_count && find_list_entry(table, (const char *)first, count)) return (char *)enter_call_list_entry;
    if (kind == REFUSED_VALUE && write_call_reason(table, first, count, fits_count) != FAULT_METHOD) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    if (kind == REFUSED_TEXT || kind == REFUSED_CONVERSION) copy_reason((const Text *)first);
    if (kind == REFUSED_TEXT) start_refused_text(called);
    if (kind == REFUSED_SELECTION) {
        const char *call = (const char *)table[first] + ((const int64_t *)table[first])[2];
        write_selection_reason(table, first, NULL, 0);
        if (has_open_values(call)) start_refused_text(first);
        char *thrower = take_refused_selection(table, first, count);
        refused_call.has_pairs = count > 2 && strncmp(call, "IOContext(", 10) == 0;
        return thrower;
    }
    if (kind == REFUSED_LIST) refuse_list(table, first, (const Tuple *)called, NULL, 0, count == 1);
    if (kind == REFUSED_LIST_WITH_NAMES) refuse_list(table, (uint32_t)first, (const Tuple *)called, (const Tuple *)count, first >> 32, false);
    char *thrower = take_refused_call(table, count, kind == REFUSED_VALUE);
    if (kind == REFUSED_CONVERSION) refused_call.type = called;
    return thrower;
}

_Noreturn static void stop_full_record(char **table) {
    set_fault(sprintf(fault_text, "the test selected more methods than its record holds"));
    get_machine(table)->leave();
    fail("cannot leave a run");
}

static void append_record_row(char **table, int64_t select_slot, const int64_t *words, int64_t count) {
    int64_t used = selection_record[0];
    if (used + 2 + count > selection_record_size - 1) stop_full_record(table);
    int64_t *row = selection_record + 1 + used;
    row[0] = select_slot;
    row[1] = count;
    memcpy(row + 2, words, count * sizeof *words);
    selection_record[0] = used + 2 + count;
}

// Whether the name of a type can have a symbol in its braces, by the same rule as `can_be_symbol_part` in `compiler/Type.gl`. The record leaves a very long one out too.
enum { LONGEST_SYMBOL_NAME = 1 << 10 };

static bool can_be_in_braces(const Text *symbol) {
    if (symbol->count > LONGEST_SYMBOL_NAME) return false;
    for (int64_t index = 0; index < symbol->count; index++) {
        unsigned char byte = symbol->bytes[index];
        if (byte < 32 || byte == 127 || strchr("{},\"\\$", byte)) return false;
    }
    return true;
}

static bool has_unnamed;

// Whether the result of a test depends on something that its record can not name: a symbol by which it selected a method, or that no text of the program names a type. The test then
// runs at each request.
bool has_unnamed_need(void) { return has_unnamed; }

// Writes the words of a type in the record of a test. A type has one word, and a type that the run made has the number that its own row gives (`record_made_types`). A `Val` with
// a symbol has more: the word has the count of the bytes in the place of the address, and the bytes follow. Returns the count of the words, or 0 for a symbol that the record can not name. `words` can be NULL.
static int64_t write_type_words(int64_t *words, int64_t type) {
    if (words) words[0] = type;
    if (!is_part_value(type) || get_val_kind(type) != VAL_SYMBOL) return 1;
    const Text *symbol = (const Text *)get_val_word(type);
    if (!can_be_in_braces(symbol)) return 0;
    int64_t count = (symbol->count + 7) / 8;
    if (words) {
        words[count] = 0;
        words[0] = make_val_word(VAL_SYMBOL, symbol->count);
        memcpy(words + 1, symbol->bytes, symbol->count);
    }
    return 1 + count;
}

// Adds the types of a selection to the record of a test.
static void add_to_record(char **table, int64_t select_slot, const int64_t *types, int64_t count) {
    int64_t size = 0;
    for (int64_t index = 0; index < count; index++) {
        int64_t added = write_type_words(NULL, types[index]);
        if (added == 0) {
            has_unnamed = true;
            return;
        }
        size += added;
    }
    if (size > selection_record_size) stop_full_record(table);
    int64_t words[size + 1], place = 0;
    for (int64_t index = 0; index < count; index++) place += write_type_words(words + place, types[index]);
    append_record_row(table, select_slot, words, size);
}

// The bit of another method in the row of a method.
static bool has_method_bit(const int64_t *rows, int64_t row_size, int64_t method, int64_t other) {
    return (uint64_t)rows[method * row_size + other / 64] >> (other % 64) & 1;
}

// What a selection knows about a method of a block.
typedef struct {
    bool fits;
    bool needs_parts;                   // only the types in the value of a tuple say whether it fits
    int64_t entry;
    const int64_t *word;                // the word of the block after the entry
} ComparedMethod;

// Whether Julia has no winner either, when two methods fit and none of them wins here: each method that fits surely does not win against another one that fits.
static bool lacks_winner(const int64_t *rows, int64_t method_count, int64_t row_size, const ComparedMethod *compared) {
    const int64_t *losses = rows + method_count * row_size;
    for (int64_t method = 0; method < method_count; method++) {
        if (!compared[method].fits) continue;
        bool loses = false;
        for (int64_t other = 0; other < method_count; other++)
            loses |= other != method && compared[other].fits && (has_method_bit(rows, row_size, other, method) || has_method_bit(losses, row_size, method, other));
        if (!loses) return false;
    }
    return true;
}

// Whether a method for which only the types in the value of a tuple say whether it fits can change the winner. It can not when the winner accepts fewer types, or when both have
// the same code, as the two methods of the language for `convert`. `winner` is -1 when no method wins.
static bool can_parts_decide(const int64_t *rows, int64_t row_size, int64_t method_count, const ComparedMethod *compared, int64_t winner) {
    for (int64_t method = 0; method < method_count; method++)
        if (compared[method].needs_parts && (winner < 0 || (!has_method_bit(rows, row_size, winner, method) && compared[winner].entry != compared[method].entry))) return true;
    return false;
}

// What `choose_winner` gives in the place of a method: no method fits; two or more fit and none of them wins; or only the types in the value of a tuple say which one wins.
enum { NO_FIT = -1, TWO_FIT = -2, PARTS_NEEDED = -3 };

// Puts a method behind the `count` methods of `named`, which are in the order of their names, at its place in this order.
static RARE void add_named_method(char **table, int64_t methods_slot, int64_t *named, int64_t count, int64_t method) {
    int64_t place = count;
    for (; place > 0 && is_named_before(table, methods_slot, method, named[place - 1]); place--) named[place] = named[place - 1];
    named[place] = method;
}

// The method that wins: it fits, and it accepts fewer types than each other method that fits. `rows` has the order of the methods. When two or more fit and none of them wins, the
// reason has its text. The text then names each method that fits and that no other method that fits beats, as the compiler names them for exact types. So it does not depend on the
// numbers of the slots. When Julia can have a winner there, the run ends, and no `catch` takes this end.
static int64_t choose_winner(char **table, int64_t methods_slot, const int64_t *types, int64_t count, const ComparedMethod *compared, const int64_t *rows) {
    const int64_t *methods = (const int64_t *)table[methods_slot];
    int64_t method_count = methods[0] & (LANGUAGE_MARK - 1);
    int64_t row_size = (method_count + 63) / 64;
    int64_t named[method_count + 1], named_count = 0;
    for (int64_t method = 0; method < method_count; method++) {
        if (!compared[method].fits) continue;
        bool wins = true, loses = false;
        for (int64_t other = 0; other < method_count; other++) {
            if (other == method || !compared[other].fits) continue;
            if (!has_method_bit(rows, row_size, method, other)) wins = false;
            if (has_method_bit(rows, row_size, other, method)) loses = true;
        }
        if (wins) return can_parts_decide(rows, row_size, method_count, compared, method) ? PARTS_NEEDED : method;
        if (!loses) named[named_count++] = method;
    }
    if (can_parts_decide(rows, row_size, method_count, compared, -1)) return PARTS_NEEDED;
    if (named_count == 0) return NO_FIT;
    // Another method beats each of the others, but not the first one, so the text names those that the first one does not beat.
    int64_t first = named[0];
    bool is_alone = named_count == 1;
    for (int64_t method = 0; is_alone && method < method_count; method++)
        if (method != first && compared[method].fits && !has_method_bit(rows, row_size, first, method)) named[named_count++] = method;
    for (int64_t index = 1; index < named_count; index++) add_named_method(table, methods_slot, named, index, named[index]);
    write_winner_reason(table, methods_slot, types, count, named, named_count);
    if (methods[0] & HIDDEN_WINNER_MARK && !lacks_winner(rows, method_count, row_size, compared)) {
        size_t size = sizeof NO_WINNER_FACT - 1;
        memmove(fault_text + size, fault_text, strlen(fault_text) + 1);
        memcpy(fault_text, NO_WINNER_FACT, size);
        stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    }
    return TWO_FIT;
}

// Compares the types of a call with each method of a block, and gives the word after the methods, where the order of the methods starts. `types` has no value of a tuple, so a method can
// need the types of its parts.
static const int64_t *compare_methods(char **table, const int64_t *methods, const int64_t *types, int64_t count, ComparedMethod *compared) {
    TypeReads *reads = is_program_fixed() ? NULL : &selection_reads;
    int64_t method_count = methods[0] & (LANGUAGE_MARK - 1);
    const int64_t *word = find_first_method(methods);
    const int64_t *leaving = methods[0] & MAP_MARK && is_named_tuple_key(table, types[1]) ? find_first_word(methods) : NULL;
    for (int64_t method = 0; method < method_count; method++) {
        int64_t entry = *word++;
        compared[method] = (ComparedMethod){true, false, entry, word};
        if (methods[0] & FORMS_MARK) {
            compared[method].fits = fits_method(table, word, types, count, NULL, reads, NULL, &compared[method].needs_parts);
            word = skip_method(word, count);
            continue;
        }
        for (int64_t place = 0; place < count; place++) {
            int64_t accepted_count = *word++;
            if (accepted_count > 0 && !is_accepted(table, types[place], word, accepted_count, reads)) compared[method].fits = false;
            word += accepted_count;
        }
    }
    for (int64_t method = 0; leaving && method < method_count; method++)
        if (has_method_bit(leaving, 0, 0, method)) compared[method].fits = compared[method].needs_parts = false;
    return word;
}

// Whether two values are the same, as `===` says: they have one type, and a text has the same bytes, a number, `Nothing` and a struct that can
// not change have the same parts and the same values at their pointers, and each other value has the same address. Two closures of one place in the text can have two types, one for
// each code of the method. They are the same when they use the same types and hold the same values.
static bool is_same_value(char **table, const char *value, const char *other);
static const int64_t *get_kept_types(const int64_t *selected);
static bool names_value_types(char **table, int64_t type);
static bool lies_in_place(int64_t kind);
static int64_t get_value_kind(char **table, int64_t type);
static RARE bool is_same_type(char **table, int64_t type, int64_t other_type);

// `===` of two types as values, which are the addresses of their descriptions.
static RARE bool is_same_description(char **table, const TypeDescription *type, const TypeDescription *other) {
    if (!has_placed_closure(type) || !has_placed_closure(other)) return type == other;
    return is_same_type(table, find_julia_part(type)->type, find_julia_part(other)->type);
}

// Whether two values of a type whose values are the same when their contents are.
static bool is_same_content(char **table, const TypeDescription *description, const char *value, const char *other) {
    const int64_t *identity = find_identity(description);
    for (int64_t part = 0; part < identity[1]; part++) {
        int64_t place = identity[2 + 2 * part], size = identity[3 + 2 * part];
        if (size == TYPE_PART_SIZE) {
            if (!is_same_description(table, *(const TypeDescription *const *)(value + place), *(const TypeDescription *const *)(other + place))) return false;
        } else if (memcmp(value + place, other + place, size) != 0) {
            return false;
        }
    }
    check_stack();
    for (int64_t index = 0; index < description->place_count; index++) {
        int64_t place = description->places[index];
        if (!is_same_value(table, *(char *const *)(value + place), *(char *const *)(other + place))) return false;
    }
    return true;
}

// In a program that changed while it runs, the version of each type of a closure that is not that of now (`NewCode.h`). A closure of another version has another code, so the two are not the same.
static struct {
    int32_t *items;
    int64_t count;
} closure_versions;

static int32_t get_closure_version(int64_t type) { return type < closure_versions.count ? closure_versions.items[type] : 0; }

// Whether two types differ, but values of them can be the same: they are the types of one closure of the text in two codes of its method, or a struct with such types in its braces.
static RARE bool have_same_place(char **table, int64_t type, int64_t other_type) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other = (const TypeDescription *)table[other_type];
    if (!has_placed_closure(description) || !has_placed_closure(other)) return false;
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other);
    if (part->kind != other_part->kind || part->seed != other_part->seed) return false;
    if (is_fixed_struct_kind(part->kind)) return true;
    if (get_closure_version(type) != get_closure_version(other_type)) return false;
    const ClosurePlace *place = find_closure_place(part), *other_place = find_closure_place(other_part);
    if (!place || !other_place || place->used_count != other_place->used_count) return false;
    const Text *text = (const Text *)&place->used[place->used_count], *other_text = (const Text *)&other_place->used[other_place->used_count];
    return text->count == other_text->count && memcmp(text->bytes, other_text->bytes, text->count) == 0;
}

// The type or the value of a type parameter that a closure uses. A general code finds it in the list that the closure holds.
static RARE int64_t get_used_type(const ClosurePlace *place, const char *closure, int64_t index) {
    if (place->types_place < 0) return place->used[index];
    return get_kept_types(*(const int64_t *const *)(closure + place->types_place))[place->used[index]];
}

static RARE bool have_same_names(const JuliaPart *part, const JuliaPart *other_part) {
    const Text *names = get_part_names(part), *other_names = get_part_names(other_part);
    return names->count == other_names->count && memcmp(names->bytes, other_names->bytes, names->count) == 0;
}

// Whether two types are one type in Julia. The type of a closure in Julia names the types of the values in its variables, so for a variable of an open type only a value can say it.
enum TypeAnswer { OTHER_TYPE, SAME_TYPE, UNKNOWN_TYPE };

static RARE enum TypeAnswer compare_types(char **table, int64_t type, int64_t other_type) {
    // In the list of a selection, a written `Tuple` is a negative number.
    type = llabs(type), other_type = llabs(other_type);
    if (!type || !other_type || is_part_value(type) || is_part_value(other_type)) return type == other_type ? SAME_TYPE : OTHER_TYPE;
    const TypeDescription *description = (const TypeDescription *)table[type], *other = (const TypeDescription *)table[other_type];
    if (!has_placed_closure(description) || !has_placed_closure(other)) return type == other_type ? SAME_TYPE : OTHER_TYPE;
    check_stack();
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other);
    if (part->kind != other_part->kind) return OTHER_TYPE;
    if (part->kind == VALUE_ARRAY) return compare_types(table, part->count, other_part->count);
    bool has_parts = part->kind == VALUE_TUPLE || part->kind == VALUE_NAMED_TUPLE;
    const ClosurePlace *place = find_closure_place(part), *other_place = find_closure_place(other_part);
    const BracesPart *braces = find_braces_part(description), *other_braces = find_braces_part(other);
    int64_t count = part->count;
    if (has_parts) {
        if (count != other_part->count || (part->kind == VALUE_NAMED_TUPLE && !have_same_names(part, other_part))) return OTHER_TYPE;
    } else if (place && other_place) {
        if (type != other_type && !have_same_place(table, type, other_type)) return OTHER_TYPE;
        count += place->used_count;
    } else if (braces && other_braces) {
        if (braces->family != other_braces->family || braces->count != other_braces->count) return OTHER_TYPE;
        count = braces->count;
    } else {
        return UNKNOWN_TYPE;
    }
    enum TypeAnswer answer = SAME_TYPE;
    for (int64_t index = 0; index < count; index++) {
        enum TypeAnswer found;
        if (has_parts) {
            found = compare_types(table, part->fields[2 * index + 1], other_part->fields[2 * index + 1]);
        } else if (!place) {
            found = braces->parts[index].is_limit != other_braces->parts[index].is_limit ? OTHER_TYPE : compare_types(table, braces->parts[index].type, other_braces->parts[index].type);
        } else if (index < part->count) {
            int64_t field = part->fields[2 * index + 1], other_field = other_part->fields[2 * index + 1];
            bool is_open = names_value_types(table, field) || names_value_types(table, other_field);
            found = is_open ? UNKNOWN_TYPE : compare_types(table, field, other_field);
        } else if (place->types_place >= 0 || other_place->types_place >= 0) {
            found = UNKNOWN_TYPE;
        } else {
            found = compare_types(table, place->used[index - part->count], other_place->used[index - part->count]);
        }
        if (found == OTHER_TYPE) return OTHER_TYPE;
        if (found == UNKNOWN_TYPE) answer = UNKNOWN_TYPE;
    }
    return answer;
}

// `===` of two types that are values.
static RARE bool is_same_type(char **table, int64_t type, int64_t other_type) {
    enum TypeAnswer answer = compare_types(table, type, other_type);
    if (answer == UNKNOWN_TYPE) stop_match(table, "a comparison of the types of two closures that use a variable of an open type, because Julia has another type for each value,");
    return answer == SAME_TYPE;
}

static RARE bool is_same_open(char **table, const char *value, const char *other, bool only_types);
static RARE bool is_same_inline_tuple(char **table, const Tuple *tuple, const JuliaPart *other_part, const char *other, bool only_types);
static RARE bool is_same_part(char **table, int64_t type, const char *value, int64_t other_type, const char *other, bool only_types);

// Whether two structs of one name have the same types in their braces. The value in a field whose type is one of them says what the type alone does not.
static RARE bool have_same_braces(char **table, int64_t type, const char *value, int64_t other_type, const char *other) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other_type];
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    const BracesPart *braces = find_braces_part(description), *other_braces = find_braces_part(other_description);
    if (!braces || !other_braces || braces->count != other_braces->count) return false;
    for (int64_t index = 0; index < braces->count; index++) {
        int64_t inner = braces->parts[index].type, other_inner = other_braces->parts[index].type, field = 0;
        if (braces->parts[index].is_limit != other_braces->parts[index].is_limit) return false;
        while (field < part->count && (part->fields[2 * field + 1] != inner || other_part->fields[2 * field + 1] != other_inner)) field++;
        bool is_same = field == part->count ? is_same_type(table, inner, other_inner) :
                       is_same_part(table, inner, value + part->fields[2 * field], other_inner, other + other_part->fields[2 * field], true);
        if (!is_same) return false;
    }
    return true;
}

// Whether two values in their places are the same, or with `only_types` whether Julia gives them one type. Each place has the type that its code gives it, so one of them can hold an
// `Int` and the other one the address of a value of an open type.
static RARE bool is_same_part(char **table, int64_t type, const char *value, int64_t other_type, const char *other, bool only_types) {
    check_stack();
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other_type];
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    bool is_address = !lies_in_place(part->kind), is_other_address = !lies_in_place(other_part->kind);
    if (is_address && is_other_address) return is_same_open(table, *(char *const *)value, *(char *const *)other, only_types);
    if (is_other_address) return is_same_part(table, other_type, other, type, value, only_types);
    if (is_address) {
        const char *open = *(char *const *)value;
        if (is_tuple(table, open)) return is_same_inline_tuple(table, (const Tuple *)open, other_part, other, only_types);
        int64_t open_type = get_type(open);
        return lies_in_place(find_julia_part((const TypeDescription *)table[open_type])->kind) && is_same_part(table, open_type, open, other_type, other, only_types);
    }
    if (type == other_type) {
        if (only_types && !has_placed_closure(description)) return true;
        if (!only_types && find_identity(description)[0] != IDENTITY_FIELDS) return is_same_content(table, description, value, other);
    }
    if (!has_inline_parts(part->kind) || part->kind != other_part->kind || part->count != other_part->count) return false;
    if (part->kind == VALUE_NAMED_TUPLE) {
        if (!have_same_names(part, other_part)) return false;
    } else if (part->kind != VALUE_TUPLE && type != other_type && !have_same_place(table, type, other_type)) {
        return false;
    }
    // The type of a struct names only the types in its braces, and that of a closure or of a tuple names the type of each value in it.
    for (int64_t index = 0; index < part->count && !(only_types && is_fixed_struct_kind(part->kind)); index++) {
        const char *field = value + part->fields[2 * index], *other_field = other + other_part->fields[2 * index];
        if (!is_same_part(table, part->fields[2 * index + 1], field, other_part->fields[2 * index + 1], other_field, only_types)) return false;
    }
    if (is_fixed_struct_kind(part->kind)) return (type == other_type && !only_types) || have_same_braces(table, type, value, other_type, other);
    const ClosurePlace *place = find_closure_place(part), *other_place = find_closure_place(other_part);
    for (int64_t index = 0; place && index < place->used_count; index++)
        if (!is_same_type(table, get_used_type(place, value, index), get_used_type(other_place, other, index))) return false;
    return true;
}

// The same for a tuple in the place of an open type and one whose type names its parts.
static RARE bool is_same_inline_tuple(char **table, const Tuple *tuple, const JuliaPart *other_part, const char *other, bool only_types) {
    if (other_part->kind != VALUE_TUPLE && other_part->kind != VALUE_NAMED_TUPLE) return false;
    TuplePart part = {.tuple = tuple};
    bool has_names = has_part_names(find_julia_part((const TypeDescription *)table[get_type((const char *)tuple)]));
    if (has_names != (other_part->kind == VALUE_NAMED_TUPLE) || tuple->count != other_part->count + has_names) return false;
    if (has_names) {
        const Text *other_names = get_part_names(other_part);
        find_next_part(table, &part);
        const Text *names = *(const Text *const *)part.value;
        if (names->count != other_names->count || memcmp(names->bytes, other_names->bytes, names->count) != 0) return false;
    }
    for (int64_t index = 0; find_next_part(table, &part); index++)
        if (!is_same_part(table, part.type, part.value, other_part->fields[2 * index + 1], other + other_part->fields[2 * index], only_types)) return false;
    return true;
}

// The same for two tuples in the place of an open type whose parts have other types, or closures, or with `only_types`.
static RARE bool have_same_parts(char **table, const Tuple *tuple, const Tuple *other, bool only_types) {
    if (tuple->count != other->count) return false;
    for (int64_t index = 0; index < tuple->count; index++)
        if (tuple->types[index] != other->types[index] && !have_same_place(table, tuple->types[index], other->types[index])) return false;
    check_stack();
    TuplePart part = {.tuple = tuple}, other_part = {.tuple = other};
    // The names of the parts are the first part, and they belong to the type.
    bool compares_names = only_types && has_part_names(find_julia_part((const TypeDescription *)table[get_type((const char *)tuple)]));
    while (find_next_part(table, &part) && find_next_part(table, &other_part)) {
        bool is_same;
        if (compares_names) {
            is_same = is_same_value(table, *(char *const *)part.value, *(char *const *)other_part.value);
            compares_names = false;
        } else {
            is_same = is_same_part(table, part.type, part.value, other_part.type, other_part.value, only_types);
        }
        if (!is_same) return false;
    }
    return true;
}

// Whether two tuples in the place of an open type are the same. In `is_same_value`, its walk would cost each comparison a frame.
static __attribute__((noinline)) bool is_same_tuple(char **table, const Tuple *tuple, const Tuple *other) {
    if (tuple->count != other->count) return false;
    if (memcmp(tuple->types, other->types, tuple->count * sizeof *tuple->types) != 0) return have_same_parts(table, tuple, other, false);
    check_stack();
    TuplePart part = {.tuple = tuple};
    while (find_next_part(table, &part)) {
        const char *other_value = (const char *)other + (part.value - (const char *)tuple);
        if (part.is_address) {
            if (!is_same_value(table, *(char *const *)part.value, *(char *const *)other_value)) return false;
        } else if (find_identity(part.description)[0] == IDENTITY_FIELDS) {
            if (!is_same_part(table, part.type, part.value, part.type, other_value, false)) return false;
        } else if (!is_same_content(table, part.description, part.value, other_value)) {
            return false;
        }
    }
    return true;
}

// The same for two values with two type numbers, of which one names a closure with a place. The code can give a tuple whose type names its parts, with the number of this type before it.
static RARE bool is_same_placed(char **table, const char *value, const char *other, bool only_types) {
    int64_t type = get_type(value), other_type = get_type(other);
    if (is_tuple(table, value)) return is_same_inline_tuple(table, (const Tuple *)value, find_julia_part((const TypeDescription *)table[other_type]), other, only_types);
    if (is_tuple(table, other)) return is_same_inline_tuple(table, (const Tuple *)other, find_julia_part((const TypeDescription *)table[type]), value, only_types);
    if (!lies_in_place(get_value_kind(table, type)) || !lies_in_place(get_value_kind(table, other_type))) return only_types && is_same_type(table, type, other_type);
    return is_same_part(table, type, value, other_type, other, only_types);
}

// Whether two values at one address are the same, or with `only_types` whether Julia gives them one type. Each closure without a variable has the address of one constant for its type, so
// two of them can use two types.
static RARE bool is_same_empty(char **table, const char *value, bool only_types) {
    int64_t type = get_type(value);
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (description->size > 0 || find_identity(description)[0] != IDENTITY_FIELDS) return true;
    return is_same_part(table, type, value, type, value, only_types);
}

static bool is_same_address(char **table, const char *value, bool only_types) {
    return !value || !has_placed_closure((const TypeDescription *)table[get_type(value)]) || is_same_empty(table, value, only_types);
}

static bool is_same_value(char **table, const char *value, const char *other) {
    if (value == other) return is_same_address(table, value, false);
    int32_t type = get_type(value), other_type = get_type(other);
    if (type != other_type) {
        bool has_closure = has_placed_closure((const TypeDescription *)table[type]) || has_placed_closure((const TypeDescription *)table[other_type]);
        return has_closure && is_same_placed(table, value, other, false);
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (description->kind == DESCRIPTION_TEXT) {
        const Text *text = (const Text *)value, *other_text = (const Text *)other;
        return text->count == other_text->count && memcmp(text->bytes, other_text->bytes, text->count) == 0;
    }
    if (description->kind == DESCRIPTION_TUPLE) return is_same_tuple(table, (const Tuple *)value, (const Tuple *)other);
    if (description->kind == DESCRIPTION_MISSING) return true;
    if (description->kind != DESCRIPTION_STRUCT) return false;
    int64_t identity = find_identity(description)[0];
    return identity == IDENTITY_CONTENTS ? is_same_content(table, description, value, other) : identity == IDENTITY_FIELDS && is_same_part(table, type, value, type, other, false);
}

// `typeof(value) === typeof(other)`.
static RARE bool have_same_type(char **table, const char *value, const char *other) {
    if (value == other) return is_same_address(table, value, true);
    int64_t type = get_type(value), other_type = get_type(other);
    if (type == other_type && is_tuple(table, value)) return have_same_parts(table, (const Tuple *)value, (const Tuple *)other, true);
    bool has_closure = has_placed_closure((const TypeDescription *)table[type]) || has_placed_closure((const TypeDescription *)table[other_type]);
    return has_closure ? is_same_placed(table, value, other, true) : type == other_type;
}

static RARE bool is_same_open(char **table, const char *value, const char *other, bool only_types) {
    return only_types ? have_same_type(table, value, other) : is_same_value(table, value, other);
}

// ------------------------------------------------------------------------------------------------------------- `objectid` of an open value
//
// The code of `objectid` for an exact type computes the number from the type that the compiler knows. A value of an open type carries its type
// in the 8 bytes before it, so these functions read the part for Julia of its description and give the number that the code for this type gives.

static uint64_t mix_text_parts(uint64_t hash, uint64_t first, uint64_t second) {
    unsigned __int128 product = (unsigned __int128)(first ^ 0x9e3779b97f4a7c15u) * (second ^ hash);
    return (uint64_t)product ^ (uint64_t)(product >> 64);
}

// `size` bytes at a place as a number, the first byte in the low bits.
static uint64_t read_text_part(const char *bytes, size_t size) {
    uint64_t part = 0;
    memcpy(&part, bytes, size);
    return part;
}

// The hash of the bytes of a text. It gives the number of the helper `compute_text_hash` of the machine code, which says how the steps work.
__attribute__((noinline)) static uint64_t compute_text_hash(const Text *text) {
    const char *bytes = text->bytes, *end = bytes + text->count;
    uint64_t hash = ((uint64_t)text->count + 1) * 0x2d358dccaa6c78a5u, first = 0, second = 0;
    if (text->count >= 8) {
        for (; end - bytes > 16; bytes += 16) hash = mix_text_parts(hash, read_text_part(bytes, 8), read_text_part(bytes + 8, 8));
        if (text->count > 16) bytes = end - 16;
        first = read_text_part(bytes, 8);
        second = read_text_part(end - 8, 8);
    } else if (text->count >= 4) {
        first = read_text_part(bytes, 4);
        second = read_text_part(end - 4, 4);
    } else if (text->count > 0) {
        first = read_text_part(bytes, 1) | read_text_part(bytes + text->count / 2, 1) << 8;
        second = read_text_part(end - 1, 1);
    }
    return mix_text_parts(hash, first, second);
}

// The last step of SplitMix64 on the bits of a value and a seed, as the helper `mix_object_id`.
static uint64_t mix_object_id(uint64_t bits, uint64_t seed) {
    uint64_t mixed = bits + seed * 0x9e3779b97f4a7c15u;
    mixed = (mixed ^ (mixed >> 30)) * 0xbf58476d1ce4e5b9u;
    mixed = (mixed ^ (mixed >> 27)) * 0x94d049bb133111ebu;
    return mixed ^ (mixed >> 31);
}

static int64_t compute_open_object_id(char **table, char *value);

// A number for a type parameter that a closure uses. Two types of one closure of the text can be one type in Julia, so they have the same number.
static RARE uint64_t compute_used_type_id(char **table, int64_t type) {
    type = llabs(type);
    if (!type || is_part_value(type) || !has_placed_closure((const TypeDescription *)table[type])) return type;
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    return part->kind == VALUE_FUNCTION || is_fixed_struct_kind(part->kind) ? part->seed : part->kind;
}

static RARE uint64_t mix_used_types(char **table, const ClosurePlace *place, const char *closure, uint64_t id) {
    for (int64_t index = 0; place && index < place->used_count; index++) id = mix_object_id(compute_used_type_id(table, get_used_type(place, closure, index)), id);
    return id;
}

// A number for the value in the braces of a `Val`, which does not depend on the address of a symbol.
static uint64_t compute_val_number(int64_t key) {
    if (key == 0) return 0;
    return (uint64_t)get_val_kind(key) << VAL_KIND_PLACE ^ (get_val_kind(key) == VAL_SYMBOL ? compute_text_hash((const Text *)get_val_word(key)) : (uint64_t)get_val_word(key));
}

// `objectid` of the value at `value`, which has the type with the number `type`. A text, an array and a struct that can change are an address
// at `value`. A struct that can not change and a tuple mix the numbers of their fields into the number with which their type starts. Each tuple
// starts with the number of the slot `type Tuple`, so a tuple has one number in each place. One with names starts with that of `type NamedTuple`, and mixes
// the symbol with its names first.
static uint64_t compute_value_id(char **table, int64_t type, char *value) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    uint64_t bits = 0;
    switch ((enum ValueKind)part->kind) {
    case VALUE_OPEN: return compute_open_object_id(table, *(char **)value);
    case VALUE_TEXT: return compute_text_hash(*(const Text **)value);
    case VALUE_ARRAY:
    case VALUE_MUTABLE_STRUCT: return compute_object_number(table, *(char **)value);
    case VALUE_OPEN_TUPLE: {
        check_stack();
        TuplePart tuple_part = {.tuple = *(const Tuple *const *)value};
        uint64_t id = part->seed;
        while (find_next_part(table, &tuple_part)) id = mix_object_id(compute_value_id(table, tuple_part.type, (char *)tuple_part.value), id);
        return id;
    }
    case VALUE_STRUCT:
    case VALUE_PRIMITIVE:
    case VALUE_TUPLE:
    case VALUE_NAMED_TUPLE:
    case VALUE_FUNCTION: {
        uint64_t id = part->seed;
        if (part->kind == VALUE_NAMED_TUPLE && part->count > 0) {
            const Text *names = get_part_names(part);
            id = mix_object_id(compute_value_id(table, part->fields[2 * part->count], (char *)&names), id);
        }
        for (int64_t field = 0; field < part->count; field++)
            id = mix_object_id(compute_value_id(table, part->fields[2 * field + 1], value + part->fields[2 * field]), id);
        return part->kind == VALUE_FUNCTION ? mix_used_types(table, find_closure_place(part), value, id) : id;
    }
    case VALUE_SYMBOL: {
        const Text *symbol;
        memcpy(&symbol, value, sizeof symbol);
        bits = compute_text_hash(symbol);
        break;
    }
    case VALUE_INT:
    case VALUE_UINT64:
    case VALUE_FLOAT64:
    case VALUE_POINTER: memcpy(&bits, value, sizeof bits); break;
    case VALUE_DATA_TYPE: {
        const TypeDescription *description = *(const TypeDescription *const *)value;
        bits = find_julia_part(description)->type;
        if (has_placed_closure(description)) bits = compute_used_type_id(table, (int64_t)bits);
        break;
    }
    case VALUE_INT32:
    case VALUE_UINT32:
    case VALUE_FLOAT32:
    case VALUE_CHAR: {
        uint32_t number;
        memcpy(&number, value, sizeof number);
        bits = number;
        break;
    }
    case VALUE_INT16:
    case VALUE_UINT16: {
        uint16_t number;
        memcpy(&number, value, sizeof number);
        bits = number;
        break;
    }
    case VALUE_INT8:
    case VALUE_UINT8: bits = *(const uint8_t *)value; break;
    case VALUE_BOOL: bits = *value & 1; break;
    case VALUE_NOTHING: break;
    case VALUE_VAL: bits = compute_val_number(*(const int64_t *)value); break;
    }
    return mix_object_id(bits, part->seed);
}

// `objectid` of a value of an open type, at the address `value`. A text, an array, a struct that can change and a tuple are this address, and
// another value is in a box at it.
static int64_t compute_open_object_id(char **table, char *value) {
    check_stack();
    int32_t type = get_type(value);
    int64_t kind = find_julia_part((const TypeDescription *)table[type])->kind;
    if (is_address_kind(kind)) return compute_value_id(table, type, (char *)&value);
    return compute_value_id(table, type, value);
}

// A new code file can put another block at the address of an old one, so its program starts with an empty table of selections.
RARE void clear_selections(void) {
    free(selections);
    free(selection_keys);
    selections = NULL;
    selection_keys = NULL;
    selection_room = selection_count = selection_keys_count = selection_keys_room = 0;
    near_rows = no_near_rows;
    near_shift = 63;
}

// Puts a new row into the table, which grows when it is three quarters full, with the types that its selection read. Its key lies at the place that `make_key_room` gave.
static RARE Selection *add_selection_row(const int64_t *methods, int64_t count, int64_t entry, const int64_t *selected, const TypeReads *reads) {
    int64_t read_count = reads ? reads->count : 0;
    const int64_t *key = make_key_room(count + 2 * read_count);
    if (read_count) memcpy(selection_keys + selection_keys_count + count, reads->items, 2 * read_count * sizeof *reads->items);
    if (4 * (selection_count + 1) > 3 * selection_room) grow_selections();
    if (selection_keys_count > UINT32_MAX || count > UINT16_MAX || read_count > UINT16_MAX) fail("the table of selections has too many keys");
    Selection *row = find_empty_row(selections, selection_room, methods, key, count);
    uint32_t place = (uint32_t)selection_keys_count;
    selection_keys_count += count + 2 * read_count;
    selection_count++;
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    *row = (Selection){.entry = entry, .selected = selected, .key_place = place, .count = (uint16_t)count, .read_count = (uint16_t)read_count};
    __atomic_signal_fence(__ATOMIC_SEQ_CST);
    row->methods = methods;             // a row without it is empty
    return row;
}

// Puts the slot whose name is in a text of a test into the record, one time, as its row without types: a type, a method in a list of calls, or a block of methods.
// So a kept result of the test goes when a thing in the name gets another name. The row in the table has the address of the name as its methods. A type that the
// run made has no slot, and the row that says what it is stands for its name too.
static void record_slot_name(char **table, int64_t slot, const Text *text) {
    if (!selection_record || slot > SLOT_LIMIT) return;
    const int64_t *name = (const int64_t *)text;
    int64_t *key = make_key_room(1);
    key[0] = slot;
    if (selection_room && find_selection_row(table, name, key, 1)->methods) return;
    add_to_record(table, slot, key, 0);
    add_selection_row(name, 1, 0, NULL, NULL);
}

void record_type_name(char **table, int64_t type) { record_slot_name(table, type, get_machine(table)->names[type]); }

static const int64_t *keep_selected_types(char **table, const int64_t *method, const int64_t *types, int64_t count, const char *const *values);

// The entry of a row for types that two methods fit and where none wins, and that of a row for which only the types in the value of a tuple say which method wins.
enum { NO_WINNER = -1, PARTS_DECIDE = -2 };

// The types of a call for the comparisons and for the texts. A value that is a type has the numbers of its type, such as `DataType`, and of itself there, and not its address. A `Val` keeps its key.
static void read_type_values(char **table, const int64_t *methods, const int64_t *types, int64_t count, int64_t *found) {
    if (methods[0] & TYPES_MARK) selected_val_type = methods[7];
    for (int64_t index = 0; index < count; index++) {
        found[index] = types[index];
        if (!is_type_value(types[index])) continue;
        const TypeDescription *value = (const TypeDescription *)(types[index] & ~TYPE_VALUE_MARK);
        int64_t type = find_julia_part(value)->type;
        check_type_value(table, type);
        found[index] = TYPE_VALUE_MARK | methods[3 + get_type_place(table, type)] << 32 | type;
    }
}

// The number of the type parameters of the method at a place of a block with forms.
static int64_t count_method_parameters(const int64_t *methods, int64_t place) {
    const int64_t *word = find_first_method(methods);
    for (; place > 0; place--) word = skip_method(word + 1, methods[1]);
    return word[1];
}

// The entry of the exact code that a block has for the method at `place` with the types `selected` of its type parameters, or `entry`, the general code. A type parameter that stands for
// a tuple in the place of an open type has the type `Tuple` or `NamedTuple` here, and the block has a code for it only when the code does not depend on the exact type.
static int64_t find_exact_entry(const int64_t *methods, int64_t place, const int64_t *selected, int64_t entry) {
    const int64_t *end = methods + methods[2] / 8 - 1, *code = end - *end, *types = get_kept_types(selected);
    while (code < end) {
        int64_t count = count_method_parameters(methods, code[0]);
        if (code[0] == place && memcmp(code + 2, types, count * sizeof *types) == 0) return code[1];
        code += 2 + count;
    }
    return entry;
}

// The methods of a block that a row leaves to the values of a call, because only the types in a tuple say which one wins: their count, the place in the block of the word after the methods,
// and for each method its number and the place of its word. The list stays until the process ends, as its row does. It does not depend on the types in the tuple.
static const int64_t *keep_left_methods(const int64_t *methods, const ComparedMethod *compared, const int64_t *rows) {
    int64_t method_count = methods[0] & (LANGUAGE_MARK - 1), count = 0;
    for (int64_t method = 0; method < method_count; method++) count += compared[method].fits || compared[method].needs_parts;
    int64_t *left = allocate(2 + 2 * count, sizeof *left), *word = left;
    *word++ = count;
    *word++ = rows - methods;
    for (int64_t method = 0; method < method_count; method++) {
        if (!compared[method].fits && !compared[method].needs_parts) continue;
        *word++ = method;
        *word++ = compared[method].word - methods;
    }
    return left;
}

// Whether the types of the values of an `invoke` give the type parameters of the method that its written types select. When only the types in a tuple give them, this method is the only one that
// is left for the values.
static bool find_value_types(char **table, const int64_t *methods, const int64_t *types, int64_t count, ComparedMethod *compared, int64_t winner) {
    bool needs_parts;
    bool fits = fits_method(table, compared[winner].word, types, count, NULL, is_program_fixed() ? NULL : &selection_reads, NULL, &needs_parts);
    if (!fits && !needs_parts) stop_match(table, "an `invoke` whose values give a type parameter no type");
    for (int64_t method = 0; needs_parts && method < (methods[0] & (LANGUAGE_MARK - 1)); method++)
        if (method != winner) compared[method].fits = compared[method].needs_parts = false;
    return fits;
}

// The row of a call, whose entry is that of the method that wins for the types, 0 when no method fits, `NO_WINNER`, or `PARTS_DECIDE` with the list of the methods that are left. A new row goes into the table and into the record of
// a test, also without a winner: a `catch` can take the exception, and the result of the test then depends on the methods. `select` is the slot of `select f(T)`, of
// `has f(T)` or of `properties f(T)`, which name the call of the row. In the block of `has f(T)`, the entry of a method is its place in the block, and nobody asks for its types.
static const Selection *select_row(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count, bool keeps_types) {
    const int64_t *methods = (const int64_t *)table[methods_slot];
    int64_t *key = make_key_room(count);
    for (int64_t index = 0; index < count; index++) key[index] = types[index] & TYPE_VALUE_MARK ? types[index] : (int64_t)table[types[index]];
    const Selection *known = selection_room ? find_selection_row(table, methods, key, count) : NULL;
    if (known && !known->methods) known = NULL;
    if (known && known->entry != NO_WINNER) return known;
    const int64_t *selected = NULL;
    int64_t found[count + 1], place_count = count_places(methods, count);
    read_type_values(table, methods, types, count, found);
    selection_reads.count = 0;
    // The search can end the run, and the result of the test depends on the methods then too.
    if (selection_record && !known) add_to_record(table, select_slot, found, place_count);
    ComparedMethod compared[(methods[0] & (LANGUAGE_MARK - 1)) + 1];
    const int64_t *rows = compare_methods(table, methods, found, place_count, compared);
    int64_t place = choose_winner(table, methods_slot, found, place_count, compared, rows);
    const int64_t *given = found + count - place_count;
    if (place >= 0 && given != found && !find_value_types(table, methods, given, place_count, compared, place)) place = PARTS_NEEDED;
    int64_t entry = place >= 0 ? compared[place].entry : place == TWO_FIT ? NO_WINNER : place == PARTS_NEEDED ? PARTS_DECIDE : 0;
    if (known) return known;            // each call without a winner needs the text of its reason
    if (place == PARTS_NEEDED) selected = keep_left_methods(methods, compared, rows);
    if (keeps_types && place >= 0 && methods[0] & FORMS_MARK && compared[place].word[0] > 0) selected = keep_selected_types(table, compared[place].word, given, place_count, NULL);
    if (selected && place >= 0 && methods[0] & EXACT_CODES_MARK) entry = find_exact_entry(methods, place, selected, entry);
    return add_selection_row(methods, count, entry, selected, &selection_reads);
}

// What a selection found: the entry of a method, 0 or `NO_WINNER`, and the types of its type parameters.
typedef struct {
    int64_t entry;
    const int64_t *selected;
} FoundMethod;

// Selects one of the methods that a row leaves to the values of a call. `values` has the address of each value, or NULL for a written type. The selection leaves no row, because a program
// can have any number of types of tuples.
static RARE FoundMethod select_left_method(char **table, int64_t methods_slot, const int64_t *left, const int64_t *types, int64_t count, const char *const *values, bool keeps_types) {
    const int64_t *methods = (const int64_t *)table[methods_slot];
    int64_t method_count = methods[0] & (LANGUAGE_MARK - 1), place_count = count_places(methods, count), found[count + 1];
    ComparedMethod compared[method_count];
    memset(compared, 0, sizeof compared);
    types += count - place_count;
    count = place_count;
    read_type_values(table, methods, types, count, found);
    for (int64_t index = 0; index < left[0]; index++) {
        const int64_t *word = methods + left[3 + 2 * index];
        ComparedMethod *method = &compared[left[2 + 2 * index]];
        *method = (ComparedMethod){.entry = word[-1], .word = word};
        method->fits = fits_method(table, word, found, count, values, NULL, NULL, &method->needs_parts);
    }
    int64_t place = choose_winner(table, methods_slot, found, count, compared, methods + left[1]);
    if (place < 0) return (FoundMethod){place == TWO_FIT ? NO_WINNER : 0, NULL};
    FoundMethod winner = {compared[place].entry, NULL};
    if (keeps_types && compared[place].word[0] > 0) winner.selected = keep_selected_types(table, compared[place].word, found, count, values);
    if (winner.selected && methods[0] & EXACT_CODES_MARK) winner.entry = find_exact_entry(methods, place, winner.selected, winner.entry);
    return winner;
}

// The address of the code for what a selection found. When no method wins, it is the function that throws the reason, or NULL when the language computes the call.
static RARE char *take_found_method(char **table, int64_t methods_slot, const int64_t *types, int64_t count, FoundMethod method) {
    get_machine(table)->selected_types = method.selected;
    if (method.entry > 0) return table[method.entry];
    if (method.entry == PARTS_DECIDE) stop_match(table, "a call that selects a method by the types in a tuple");
    const int64_t *methods = (const int64_t *)table[methods_slot];
    int64_t marks = methods[0], found[count + 1];
    count = count_places(methods, count);
    if (method.entry == 0 && marks & LANGUAGE_MARK) return NULL;
    read_type_values(table, methods, types, count, found);
    if (method.entry == 0) write_selection_reason(table, methods_slot, found, count);
    return take_refused_selection(table, methods_slot, marks & MADE_MARK ? count - 1 : count);
}

// Selects the method of `select_method` with the table of selections.
static RARE char *select_other_method(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count, NearKey key) {
    const NearRow *near = find_moved_row(table, key);
    if (near) {
        get_machine(table)->selected_types = near->selected;
        return table[near->entry];
    }
    const Selection *row = select_row(table, select_slot, methods_slot, types, count, true);
    if (row->entry > 0) write_near_row(table, key, row->entry, row->selected);
    return take_found_method(table, methods_slot, types, count, (FoundMethod){row->entry, row->selected});
}

// The entry of the method that wins for the types of the values of a call. The code of a method with type parameters reads the types that the selection found for them
// before it does something else.
static char *select_method(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count) {
    NearKey key = make_near_select_key(methods_slot, types, count);
    const NearRow *near = key.place ? find_near_row(table, key) : NULL;
    if (!near) return select_other_method(table, select_slot, methods_slot, types, count, key);
    get_machine(table)->selected_types = near->selected;
    return table[near->entry];
}

// The same for a call that can meet a method with a tuple type at the place of a value of an open type. The addresses of the values stand behind the types, with 0 for a written type. A row
// and a near row for the types of the values have the methods that are left when the types in a tuple decide.
static char *select_by_parts(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count) {
    NearKey key = make_near_select_key(methods_slot, types, count);
    const NearRow *near = key.place ? find_near_row(table, key) : NULL;
    if (!near) near = find_moved_row(table, key);
    FoundMethod method = {0};
    if (near) {
        method = (FoundMethod){near->entry, near->selected};
    } else {
        const Selection *row = select_row(table, select_slot, methods_slot, types, count, true);
        method = (FoundMethod){row->entry, row->selected};
        if (row->entry > 0 || row->entry == PARTS_DECIDE) write_near_row(table, key, row->entry, row->selected);
    }
    if (method.entry == PARTS_DECIDE) method = select_left_method(table, methods_slot, method.selected, types, count, (const char *const *)(types + count), true);
    return take_found_method(table, methods_slot, types, count, method);
}

// Without a winner, `hasmethod` gives false, as in Julia.
static bool has_method(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count) {
    const Selection *row = select_row(table, select_slot, methods_slot, types, count, false);
    if (row->entry == PARTS_DECIDE) stop_match(table, "a `hasmethod` for a value that is a tuple");
    return row->entry > 0;
}

// The same for a question that can meet a method with a tuple type, with the addresses of the values behind the types as in `select_by_parts`.
static bool has_method_by_parts(char **table, int64_t select_slot, int64_t methods_slot, const int64_t *types, int64_t count) {
    const Selection *row = select_row(table, select_slot, methods_slot, types, count, false);
    if (row->entry != PARTS_DECIDE) return row->entry > 0;
    return select_left_method(table, methods_slot, row->selected, types, count, (const char *const *)(types + count), false).entry > 0;
}

// ---------------------------------------------------------------------------------------------- the fields that a run finds by their names
//
// The code of a use such as `item.size`, where the compiler does not know the struct of `item`, calls one of the three functions below. The process
// keeps the name of the field beside its table, for the slot `field size`, and for the slot of each type the names of its fields. So no block of code
// holds a name of a field, and a new name of a field compiles nothing. The first use that meets a type compares the names, and puts what it finds
// into the table of selections. The row has the names of the fields of the type, the slot of the use, and the description of the type.

// The marks before the names of the fields of a type, as in `compiler/OpenField.gl`.
enum { READ_FIELD_MARK = '.', OTHER_FIELD_MARK = ':', JULIA_FIELD_MARK = '-', HIDDEN_FIELD_MARK = '+' };
// The entry of a row for a type without the field, for a field that only Julia has, and for a type with more than one field of the name, which it can get by a
// new name or by a merge. Each other entry is the address of the offset and of the type of the field in the description.
enum { NO_FIELD = 0, JULIA_FIELD = 1, MORE_FIELDS = 2 };
enum { TASK_FIELD_COUNT = 5 };          // the fields of a task that a program can read, as in `compiler/Type.gl`; a print shows only the first one

// Ends the run for a use of a field that Julia allows and that the language does not have. No `catch` takes this end.
_Noreturn __attribute__((format(printf, 2, 3))) static void stop_field(char **table, const char *format, ...) {
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(fault_text, sizeof fault_text, format, arguments);
    va_end(arguments);
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// Whether the lines after the fields of a type name an own method, which is `getproperty` or `setproperty!`.
static bool has_own_method(const Text *fields, const char *method) {
    size_t size = strlen(method);
    for (const char *line = fields->bytes; line; line = strchr(line, '\n')) {
        line += *line == '\n';
        if (*line == HIDDEN_FIELD_MARK && strncmp(line + 1, method, size) == 0 && (line[size + 1] == '\n' || line[size + 1] == 0)) return true;
    }
    return false;
}

// Whether the names of the fields of a type can end with the line of an own method. The answer is also true for a last field with such an end in its name.
static bool can_have_own_method(const Text *fields) {
    static const char READ[] = "getproperty", WRITE[] = "setproperty!";
    const char *end = fields->bytes + fields->count;
    return fields->count >= (int64_t)sizeof WRITE && (memcmp(end - strlen(READ), READ, strlen(READ)) == 0 || memcmp(end - strlen(WRITE), WRITE, strlen(WRITE)) == 0);
}

// Whether the type of a description stands for the structs with each type in its braces, such as `Box`, or for each array.
static bool is_open_struct(const JuliaPart *part) { return part->kind == VALUE_OPEN && part->count >= OPEN_STRUCT; }

// The number of the fields of a struct that leaves a type parameter open, and the type number of each one, which stand behind the types in the braces.
static const int64_t *find_open_fields(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    return (const int64_t *)(braces->parts + braces->count);
}

// The place in the description of a closure for the variable of a line. The lines have the order of the names, and the last one has the places, such as `+2 1`.
static int64_t find_variable_place(const Text *fields, int64_t place) {
    const char *number = strrchr(fields->bytes, HIDDEN_FIELD_MARK);
    for (; number && place > 0; place--) number = strchr(number + 1, ' ');
    if (!number) fail("a closure has more names of fields than places");
    return read_count(number + 1) - 1;
}

// The entry of the field whose name stands in a line of the names of the fields of a type. `place` is how many lines are before it. The entry of a field of a struct that leaves a type parameter
// open is the address of the word before its type, so the type stands at the same place as in each other entry. A type of this form that the run made has no such words, and the address of
// its description says that it has the field.
static int64_t get_field_entry(const TypeDescription *description, const Text *fields, int64_t place) {
    const JuliaPart *part = find_julia_part(description);
    bool is_open = is_open_struct(part);
    if (is_open && part->type > SLOT_LIMIT) return (int64_t)description;
    if (part->kind == VALUE_FUNCTION) place = find_variable_place(fields, place);
    if (place >= (description->kind == DESCRIPTION_TASK ? TASK_FIELD_COUNT : is_open ? *find_open_fields(description) : part->count)) fail("a type has more names of fields than fields");
    return (int64_t)(is_open ? find_open_fields(description) + place : part->fields + 2 * place);
}

// Looks for the name in the names of the fields of a type: one in each line, with its mark, in the order of the description or of `find_variable_place`.
static int64_t find_field_entry(const TypeDescription *description, const Text *fields, const Text *name) {
    const char *line = fields->bytes, *end = line + fields->count;
    int64_t found = NO_FIELD;
    for (int64_t place = 0; line < end; place++) {
        const char *line_end = memchr(line, '\n', end - line);
        if (!line_end) line_end = end;
        if (*line != HIDDEN_FIELD_MARK && line_end - line == name->count + 1 && memcmp(line + 1, name->bytes, name->count) == 0) {
            if (*line == JULIA_FIELD_MARK) return JULIA_FIELD;
            if (found != NO_FIELD) return MORE_FIELDS;
            found = get_field_entry(description, fields, place);
        }
        line = line_end + 1;
    }
    return found;
}

// The entry for a use with the name of the field in the text. Its code has the type of the fields of the structs with this name, and a variable of a closure can have another one.
static int64_t refuse_variable(const TypeDescription *description, int64_t entry) {
    return entry > MORE_FIELDS && find_julia_part(description)->kind == VALUE_FUNCTION ? JULIA_FIELD : entry;
}

// Ends the run for a value in which the search found no field that the program can use.
_Noreturn static RARE void stop_search(char **table, const char *value, int64_t entry, const Text *name) {
    int64_t type = get_type(value);
    // A read gives the part of a tuple with names, so this is a write.
    bool has_part = entry == NO_FIELD && is_named_tuple(table, value) && find_named_part(table, (const Tuple *)value, name);
    if (has_part) stop_field(table, "the value is a tuple with names, and its part %s can not change", name->bytes);
    if (entry == NO_FIELD && is_tuple(table, value)) throw_part_error(table, (const Tuple *)value, name);
    if (entry == NO_FIELD && is_tuple(table, value)) stop_field(table, "a value of %s has no field %s", get_type_name(table, (int64_t)value), name->bytes);
    if (entry == NO_FIELD) stop(table, FAULT_FIELD, type, (int64_t)find_symbol(table, name));
    if (entry == JULIA_FIELD) stop_field(table, "the language does not have the field %s of %s", name->bytes, name_type(table, type));
    stop_field(table, "%s has more than one field %s", name_type(table, type), name->bytes);
}

// Looks for the field of `find_used_entry` in the table of selections, and adds a row for a new one.
static RARE int64_t find_used_row(char **table, int64_t slot, int64_t type, NearKey near_key) {
    const NearRow *near = find_moved_row(table, near_key);
    if (near) return near->entry;
    const Text *name = get_slot_field(table, slot), *fields = get_field_names(table, type);
    if (!name) fail("the process does not have the name of a field");
    int64_t *key = make_key_room(2);
    key[0] = slot;
    key[1] = (int64_t)table[type];
    Selection *row = selection_room ? find_selection_row(table, (const int64_t *)fields, key, 2) : NULL;
    if (row && row->methods) {
        write_near_row(table, near_key, row->entry, NULL);
        return row->entry;
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t entry = refuse_variable(description, find_field_entry(description, fields, name));
    if (selection_record) add_to_record(table, slot, &type, 1);
    add_selection_row((const int64_t *)fields, 2, entry, NULL, NULL);
    return entry;
}

// The entry of the field in the value, as `find_field_entry` gives it.
static __attribute__((noinline)) int64_t find_used_entry(char **table, int64_t slot, const char *value) {
    int64_t type = get_type(value);
    NearKey key = make_near_key(NEAR_FIELD, slot, type, 0);
    const NearRow *near = find_near_row(table, key);
    return near ? near->entry : find_used_row(table, slot, type, key);
}

// The offset of the field in the value, and the type of the field after it.
static const int64_t *find_field_part(char **table, int64_t slot, const char *value) {
    int64_t entry = find_used_entry(table, slot, value);
    if (entry <= MORE_FIELDS) stop_search(table, value, entry, get_slot_field(table, slot));
    return (const int64_t *)entry;
}

static char *find_field(char **table, int64_t slot, char *value) { return value + find_field_part(table, slot, value)[0]; }

// Whether a place of a type holds the address of a value with the number of its type before it.
static bool holds_address(const JuliaPart *part) { return part->kind == VALUE_OPEN || is_address_kind(part->kind); }

// Whether the parts of a tuple of a kind lie in the value itself, and not behind an address.

static char *make_open_value(char **table, int64_t type, const char *place);

// The open tuple of the tuple with names at a place. Each part keeps the written type of the tuple type, also an open one.
static RARE char *make_open_named_tuple(char **table, const JuliaPart *part, const char *place) {
    if (part->count == 0) return make_tuple(table, part->seed, 0, NULL);
    const Text *symbol = find_symbol(table, get_part_names(part));
    int64_t types[part->count + 1];
    char *values[part->count + 1];
    types[0] = part->fields[2 * part->count];
    values[0] = (char *)&symbol;
    for (int64_t index = 0; index < part->count; index++) {
        int64_t type = part->fields[2 * index + 1];
        const char *value = place + part->fields[2 * index];
        const JuliaPart *inner = find_julia_part((const TypeDescription *)table[type]);
        if (is_inline_tuple_kind(inner->kind)) {
            values[index + 1] = make_open_value(table, type, value);
            types[index + 1] = get_type(values[index + 1]);
        } else {
            values[index + 1] = holds_address(inner) ? *(char *const *)value : (char *)value;
            types[index + 1] = type;
        }
    }
    return make_typed_tuple(table, part->seed, part->count + 1, types, values);
}

// The value at a place of a type, as a value of an open type. This function still has the place, so a search for free memory does not move its object.
static char *make_open_value(char **table, int64_t type, const char *place) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (holds_address(part)) return *(char *const *)place;
    if (part->kind == VALUE_TUPLE) {
        char *values[part->count + 1];
        for (int64_t index = 0; index < part->count; index++)
            values[index] = make_open_value(table, part->fields[2 * index + 1], place + part->fields[2 * index]);
        // The number with which `objectid` starts is that of the slot `type Tuple`.
        return make_tuple(table, part->seed, part->count, values);
    } else if (part->kind == VALUE_NAMED_TUPLE) {
        return make_open_named_tuple(table, part, place);
    }
    char *box = make_object(table, type, description->size);
    memcpy(box, place, description->size);
    return box;
}

static int find_undefined(char **table, int64_t type, const char *place);

// Whether a `new` left a field of an object without a value. The `result` of a task whose code gives no value is the address 0 too, and it is no empty field.
static bool is_empty_field(char **table, const char *value, const int64_t *field) {
    return ((const TypeDescription *)table[get_type(value)])->kind == DESCRIPTION_STRUCT && find_undefined(table, field[1], value + field[0]) == 1;
}

// Throws an `UndefRefError` for the read of an empty field.
static void check_field_value(char **table, const char *value, const int64_t *field, const Text *name) {
    if (!is_empty_field(table, value, field)) return;
    write_undefined_text(table, get_type(value), name->bytes, name->count);
    stop(table, FAULT_UNDEFINED, UNDEFINED_FIELD, 0);
}

static char *read_field(char **table, int64_t slot, char *value) {
    const Text *name = get_slot_field(table, slot);
    int64_t entry = find_used_entry(table, slot, value);
    if (entry == NO_FIELD && is_named_tuple(table, value)) return take_named_part(table, (const Tuple *)value, name);
    if (entry <= MORE_FIELDS) stop_search(table, value, entry, name);
    const int64_t *field = (const int64_t *)entry;
    if (((const TypeDescription *)table[get_type(value)])->kind == DESCRIPTION_WEAK) check_same_result(table, "getproperty(WeakRef, :value)");
    check_field_value(table, value, field, name);
    return make_open_value(table, field[1], value + field[0]);
}

// Whether a field of a type can hold a value of the type `type`.
static bool can_hold_type(char **table, int64_t field_type, int64_t type) {
    if (field_type == type) return true;
    const TypeDescription *description = (const TypeDescription *)table[field_type];
    const int64_t *accepted = &field_type;
    int64_t count = 1;
    if (description->kind == DESCRIPTION_UNION) {
        accepted = description->places + description->place_count + 1;
        count = accepted[-1];
    } else if (description->kind != DESCRIPTION_ABSTRACT) {
        return false;
    }
    for (int64_t index = 0; index < count; index++) {
        if (accepted[index] == 0 || accepted[index] == type) return true;
    }
    mark_type(table, type);
    return is_accepted(table, type, accepted, count, NULL);
}

static bool can_hold_value(char **table, int64_t place_type, const char *value);

// Whether a tuple with names has the names of a tuple type. The first part of its value holds them.
static RARE bool has_written_names(char **table, const JuliaPart *place_part, const char *value) {
    TuplePart part = {.tuple = (const Tuple *)value};
    if (part.tuple->count != (place_part->count ? place_part->count + 1 : 0)) return false;
    if (place_part->count == 0) return true;
    const Text *names = get_part_names(place_part);
    find_next_part(table, &part);
    const Text *symbol = *(const Text *const *)part.value;
    return symbol->count == names->count && memcmp(symbol->bytes, names->bytes, names->count) == 0;
}

// Whether a tuple with names has the names and the written types of a tuple type. Julia converts the parts for such a place, and the run process does not.
static RARE bool has_written_parts(char **table, const JuliaPart *place_part, const char *value) {
    if (!has_written_names(table, place_part, value)) return false;
    TuplePart part = {.tuple = (const Tuple *)value};
    find_next_part(table, &part);
    while (find_next_part(table, &part)) {
        int64_t type = place_part->fields[2 * part.index - 3];
        if (is_inline_tuple_kind(find_julia_part((const TypeDescription *)table[type])->kind)) {
            if (part.description->kind != DESCRIPTION_TUPLE || !can_hold_value(table, type, *(char *const *)part.value)) return false;
        } else if (part.type != type) {
            return false;
        }
    }
    return true;
}

// Whether a place of a type can hold the part of a tuple where a walk is.
static bool can_hold_part(char **table, int64_t type, const TuplePart *part) {
    return part->is_address ? can_hold_value(table, type, *(char *const *)part->value) : can_hold_type(table, type, part->type);
}

// Whether a tuple has the parts of a type such as `Tuple{Int,Vararg{String}}`.
static bool has_repeated_parts(char **table, const TypeDescription *description, const char *value) {
    TuplePart part = {.tuple = (const Tuple *)value};
    if (part.tuple->count < description->places[description->place_count] - 1) return false;
    while (find_next_part(table, &part))
        if (!can_hold_part(table, get_repeated_type(description, part.index), &part)) return false;
    return true;
}

// Whether a type is that of a signature, such as `Tuple{typeof(make),Type{Label}}`, which only stands as a value.
static bool is_signature_description(const TypeDescription *description) { return description->kind == DESCRIPTION_ABSTRACT && find_julia_part(description)->kind == VALUE_TUPLE; }

// Whether a place of a type can hold a value of an open type. The own data of a tuple says which types its parts have.
static bool can_hold_value(char **table, int64_t place_type, const char *value) {
    if (!is_tuple(table, value) || get_type(value) == place_type) return can_hold_type(table, place_type, get_type(value));
    const TypeDescription *description = (const TypeDescription *)table[place_type];
    if (description->kind == DESCRIPTION_UNION) {
        const int64_t *members = description->places + description->place_count + 1;
        for (int64_t index = 0; index < members[-1]; index++)
            if (members[index] == 0 || can_hold_value(table, members[index], value)) return true;
        return false;
    }
    if (description->kind == DESCRIPTION_REPEATED) return !is_named_tuple(table, value) && has_repeated_parts(table, description, value);
    const JuliaPart *place_part = find_julia_part(description);
    if (is_named_tuple(table, value)) return place_part->kind == VALUE_NAMED_TUPLE && has_written_parts(table, place_part, value);
    TuplePart part = {.tuple = (const Tuple *)value};
    if (place_part->kind != VALUE_TUPLE || place_part->count != part.tuple->count) return false;
    while (find_next_part(table, &part))
        if (!can_hold_part(table, place_part->fields[2 * part.index - 1], &part)) return false;
    return true;
}

static bool holds_value(char **table, int64_t type, const char *value) { return can_hold_value(table, type, value); }

// Puts a value of an open type into a place whose type can hold it.
static void write_kept_value(char **table, int64_t type, const char *owner, char *place, char *value);

static void write_open_value(char **table, int64_t type, char *place, char *value) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *place_part = find_julia_part(description);
    if (holds_address(place_part)) {
        *(char **)place = value;
    } else if (!is_inline_tuple_kind(place_part->kind)) {
        memcpy(place, value, description->size);
    } else {
        TuplePart part = {.tuple = (const Tuple *)value};
        // The first part of a tuple with names is the symbol with its names.
        const int64_t first = place_part->kind == VALUE_NAMED_TUPLE ? 2 : 1;
        while (find_next_part(table, &part)) {
            if (part.index < first) continue;
            const int64_t *field = place_part->fields + 2 * (part.index - first);
            if (part.is_address || holds_address(find_julia_part((const TypeDescription *)table[field[1]])))
                write_open_value(table, field[1], place + field[0], make_part_value(table, &part));
            else
                memcpy(place + field[0], part.value, part.description->size);
        }
    }
}

// The same for a value that can be older than the new one.
static void write_into_value(char **table, int64_t type, const char *owner, char *place, char *value) {
    if (get_machine(table)->blocks) write_kept_value(table, type, owner, place, value);
    else write_open_value(table, type, place, value);
}

static char *convert_value(char **table, int64_t type, char *value, const int64_t *types);

// As Julia, converts the new value to the type of the field. Gives the value that the field then has, or NULL as `convert_value` does.
static char *write_found_field(char **table, const int64_t *field, const char *field_name, char *value, char *new_value, const int64_t *types) {
    int64_t type = get_type(value);
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    mark_type(table, type);
    if (((const TypeDescription *)table[type])->kind == DESCRIPTION_TASK && field[0] != offsetof(Task, storage) && field[0] != offsetof(Task, is_sticky))
        stop_field(table, "a program can only read the field %s of a Task; `schedule(task, exception; error = true)` ends its wait with an exception", field_name);
    if (part->kind != VALUE_MUTABLE_STRUCT)
        stop_field(table, "%s is no `mutable struct`, so its field %s can not change", name_type(table, type), field_name);
    new_value = convert_value(table, field[1], new_value, types);
    if (!new_value) return NULL;
    write_into_value(table, field[1], value, value + field[0], new_value);
    void (*note_write)(char **, char *, int64_t, int64_t) = get_machine(table)->note_write;
    if (note_write) note_write(table, value, (field - part->fields) / 2 + 1, type);
    return new_value;
}

static char *write_field(char **table, int64_t slot, char *value, char *new_value, const int64_t *types) {
    return write_found_field(table, find_field_part(table, slot, value), get_slot_field(table, slot)->bytes, value, new_value, types);
}

// The functions of the language that find a field by a name, such as `getfield(x, name)`. A name that is a value has no slot of its own, so the record of a test
// keeps the name itself: a row has the slot `field ()`, and for the types the type, the count of the bytes of the name, and the bytes. A row with only the type
// stands for all names of its fields.
enum { LONGEST_FIELD_NAME = 1 << 12 };

// The numbers of `compiler/FieldName.gl`.
enum FieldQuestion { FIELD_QUESTION_HAS = 1, FIELD_QUESTION_DEFINED, FIELD_QUESTION_TYPE, FIELD_QUESTION_COUNT, FIELD_QUESTION_PROPERTY, FIELD_QUESTION_TYPE_AT };

// Julia has other fields of a task, of a `Base.Condition` and of an output than the language. A line without a name says so. In a closure with keywords, this line is only the second
// function, whose name no program can write, so the search finds each other field.
static void check_julia_fields(char **table, int64_t type, const Text *fields) {
    if ((strncmp(fields->bytes, "-\n", 2) == 0 || strstr(fields->bytes, "\n-\n")) && find_julia_part((const TypeDescription *)table[type])->kind != VALUE_FUNCTION)
        stop_field(table, "the language does not find the fields of %s by their names, because Julia has other fields there", name_type(table, type));
}

// Adds a name that is a value to the record of a test. No field has a name with a line end, so such a name needs no row.
static void record_field_name(char **table, int64_t slot, int64_t type, const Text *name) {
    if (memchr(name->bytes, '\n', name->count)) return;
    if (name->count > LONGEST_FIELD_NAME) stop_full_record(table);
    int64_t words[2 + LONGEST_FIELD_NAME / 8 + 1] = {type, name->count};
    memcpy(words + 2, name->bytes, name->count);
    append_record_row(table, slot, words, 2 + (name->count + 7) / 8);
}

// Looks for the name of `find_called_entry` in the table of selections, and adds a row for a new one.
static RARE int64_t find_called_row(char **table, int64_t slot, int64_t type, const Text *symbol, NearKey near_key) {
    const NearRow *near = find_moved_row(table, near_key);
    if (near) return near->entry;
    const Text *name = symbol ? symbol : get_slot_field(table, slot), *fields = get_field_names(table, type);
    if (!name) fail("the process does not have the name of a field");
    int64_t *key = make_key_room(3);
    key[0] = slot;
    key[1] = (int64_t)table[type];
    key[2] = symbol ? (int64_t)symbol : 1;                  // another key than that of `find_field_part`, which takes a task
    Selection *row = selection_room ? find_selection_row(table, (const int64_t *)fields, key, 3) : NULL;
    if (row && row->methods) {
        write_near_row(table, near_key, row->entry, NULL);
        return row->entry;
    }
    check_julia_fields(table, type, fields);
    int64_t entry = find_field_entry((const TypeDescription *)table[type], fields, name);
    if (selection_record && symbol) record_field_name(table, slot, type, symbol);
    else if (selection_record) add_to_record(table, slot, &type, 1);
    add_selection_row((const int64_t *)fields, 3, entry, NULL, NULL);
    return entry;
}

// The entry of a name in a type, as `find_field_entry` gives it. `symbol` is NULL when the slot has the name.
static int64_t find_called_entry(char **table, int64_t slot, int64_t type, const Text *symbol) {
    NearKey key = make_near_key(NEAR_CALLED_FIELD, slot, type, (uint64_t)symbol);
    const NearRow *near = find_near_row(table, key);
    return near ? near->entry : find_called_row(table, slot, type, symbol, key);
}

static const int64_t *find_called_part(char **table, int64_t slot, const char *value, const Text *symbol) {
    int64_t entry = find_called_entry(table, slot, get_type(value), symbol);
    if (!symbol) entry = refuse_variable((const TypeDescription *)table[get_type(value)], entry);
    if (entry <= MORE_FIELDS) stop_search(table, value, entry, symbol ? symbol : get_slot_field(table, slot));
    return (const int64_t *)entry;
}

// The numbers of `compiler/FieldName.gl`.
enum CalledField { CALLED_FIELD_VALUE, CALLED_FIELD_ADDRESS };

static char *take_called_field(char **table, int64_t slot, char *value, const Text *symbol, int64_t form) {
    if (form == CALLED_FIELD_VALUE && is_named_tuple(table, value))
        return take_named_part(table, (const Tuple *)value, symbol ? symbol : get_slot_field(table, slot));
    const int64_t *field = find_called_part(table, slot, value, symbol);
    if (((const TypeDescription *)table[get_type(value)])->kind == DESCRIPTION_WEAK) check_same_result(table, "getfield(WeakRef, :value)");
    check_field_value(table, value, field, symbol ? symbol : get_slot_field(table, slot));
    return form == CALLED_FIELD_ADDRESS ? value + field[0] : make_open_value(table, field[1], value + field[0]);
}

// `setfield!` of Julia asks first whether the value can change, and then for the field. It converts nothing. With `types`, this is the write of `setproperty!`.
static const char *write_called_field(char **table, int64_t slot, char *value, const Text *symbol, char *new_value, const int64_t *types) {
    if (types) return write_found_field(table, find_called_part(table, slot, value, symbol), symbol->bytes, value, new_value, types);
    int64_t type = get_type(value);
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind != VALUE_MUTABLE_STRUCT) {
        const char *name = is_tuple(table, value) ? get_type_name(table, (int64_t)value) : name_type(table, type);
        stop_field(table, "%s is no `mutable struct`, so `setfield!` can not change its fields", name);
    }
    const int64_t *field = find_called_part(table, slot, value, symbol);
    mark_type(table, type);
    if (!can_hold_value(table, field[1], new_value)) return table[field[1]];
    write_into_value(table, field[1], value, value + field[0], new_value);
    void (*note_write)(char **, char *, int64_t, int64_t) = get_machine(table)->note_write;
    if (note_write) note_write(table, value, (field - part->fields) / 2 + 1, type);
    return NULL;
}

// ------------------------------------------------------------------------------------------------ the properties that only the run knows
//
// A use such as `item.size` whose struct can have an own `getproperty` calls `take_property`. It looks one time for the struct of the value and for the name, and one row keeps what it found:
// the field of a plain struct, or the entry of an own method. So a plain field costs one search, as in `find_field_part`.
// The key of a plain struct has the slot of the use, the struct, and a name that is a value. The key of a struct with own methods has the addresses of the two blocks in place of the slot, because
// an edit of a method changes them, and the type of a new value.

// The words of the block `properties getproperty(Item, Symbol) where {.size}`, which `compiler/OpenProperty.gl` writes: the slot `field size`, the slot of the block of the own methods, and the slot
// of the type `Symbol`. A struct with a code of its method for this name has two words after the count: the slot of its type, and the slot of the entry of the code.
enum { PROPERTY_FIELD, PROPERTY_METHODS, PROPERTY_SYMBOL, PROPERTY_COUNT, PROPERTY_CODES };

static int64_t find_property_code(const int64_t *list, int64_t type) {
    for (int64_t index = 0; index < list[PROPERTY_COUNT]; index++)
        if (list[PROPERTY_CODES + 2 * index] == type) return list[PROPERTY_CODES + 2 * index + 1];
    return 0;
}

// The type of a new value that selects an own `setproperty!`, as the code of `select f(T)` gives it.
static int64_t get_new_type(const int64_t *methods, const char *new_value) {
    int64_t type = get_type(new_value);
    if (!(methods[0] & TYPES_MARK)) return type;
    if (type == methods[7]) return *(const int64_t *)new_value;
    for (int64_t place = 3; place < 7; place++)
        if (type == methods[place]) return *(const int64_t *)new_value | TYPE_VALUE_MARK;
    return type;
}

static RARE char *make_symbol_value(char **table, int64_t symbol_type, const Text *name) {
    const Text *symbol = find_symbol(table, name);
    char *value = make_object(table, symbol_type, sizeof symbol);
    memcpy(value, &symbol, sizeof symbol);
    return value;
}

// Lets a second row rest on the selection of a row: puts the types that this selection read into `selection_reads`.
static void copy_type_reads(const Selection *row) {
    if (selection_reads.room < row->read_count) {
        selection_reads.room = row->read_count;
        selection_reads.items = reallocate(selection_reads.items, 2 * selection_reads.room * sizeof *selection_reads.items);
    }
    selection_reads.count = row->read_count;
    if (row->read_count) memcpy(selection_reads.items, selection_keys + row->key_place + row->count, 2 * row->read_count * sizeof *selection_keys);
}

// What a new row keeps. An entry below 0 is that of an own method: two times the slot, and 1 more when the method gets the name.
typedef struct {
    int64_t entry;
    const int64_t *selected;
    bool needs_value;                   // the types in the tuple that a write gives selected the method, so no row can keep it
} FoundProperty;

// Looks for the property of a struct. The record of a test gets the name of the field, whose key says which own methods the struct has, and the selection of an own method.
static RARE FoundProperty find_property(char **table, int64_t list_slot, const int64_t *types, int64_t count, const Text *symbol, const Text *name, const char *new_value) {
    const int64_t *list = (const int64_t *)table[list_slot];
    int64_t type = types[0], slot = list[PROPERTY_FIELD], methods = list[PROPERTY_METHODS];
    const Text *fields = get_field_names(table, type);
    bool needs_value = false;
    selection_reads.count = 0;
    if (selection_record && symbol) record_field_name(table, slot, type, symbol);
    else if (selection_record) add_to_record(table, slot, &type, 1);
    if (has_own_method(fields, count == 3 ? "setproperty!" : "getproperty")) {
        const Selection *row = select_row(table, list_slot, methods, types, count, true);
        FoundMethod method = {row->entry, row->selected};
        needs_value = row->entry == PARTS_DECIDE;
        if (needs_value) method = select_left_method(table, methods, row->selected, types, count, (const char *const[]){NULL, NULL, new_value}, true);
        if (method.entry == NO_WINNER) return (FoundProperty){NO_WINNER, NULL, needs_value};
        copy_type_reads(row);
        // The code for one name stands for the method that wins for each value of the struct.
        int64_t code = find_property_code(list, type);
        if (code) return (FoundProperty){-2 * code, NULL, false};
        if (method.entry) return (FoundProperty){-2 * method.entry - 1, method.selected, needs_value};
        // The method of Julia itself takes the values that no own method takes.
    }
    if (symbol) check_julia_fields(table, type, fields);
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t entry = find_field_entry(description, fields, name);
    return (FoundProperty){symbol ? entry : refuse_variable(description, entry), NULL, needs_value};
}

// Looks for the property of a struct in the table of selections, and adds a row for a new one. A write that can reach an own method depends on the type of the new value too, so it gets
// no near row.
static RARE FoundProperty find_property_row(char **table, int64_t list_slot, int64_t type, const Text *symbol, const Text *field_name, const char *new_value, NearKey near_key) {
    const NearRow *near = find_moved_row(table, near_key);
    if (near) return (FoundProperty){near->entry, near->selected, false};
    const int64_t *list = (const int64_t *)table[list_slot];
    int64_t types[3] = {type, list[PROPERTY_SYMBOL], 0}, key[5], size = 0;
    const Text *fields = get_field_names(table, type);
    bool can_have_method = can_have_own_method(fields);
    if (can_have_method) {
        const int64_t *methods = (const int64_t *)table[list[PROPERTY_METHODS]];
        key[size++] = (int64_t)list;
        key[size++] = (int64_t)methods;
        if (new_value) {
            types[2] = get_new_type(methods, new_value);
            key[size++] = types[2] & TYPE_VALUE_MARK ? types[2] : (int64_t)table[types[2]];
        }
    } else {
        key[size++] = list_slot;
    }
    key[size++] = (int64_t)table[type];
    if (symbol) key[size++] = (int64_t)symbol;
    const Selection *row = selection_room ? find_selection_row(table, (const int64_t *)fields, key, size) : NULL;
    if (row && row->methods) {
        if (!new_value || !can_have_method) write_near_row(table, near_key, row->entry, row->selected);
        return (FoundProperty){row->entry, row->selected, false};
    }
    FoundProperty found = find_property(table, list_slot, types, new_value ? 3 : 2, symbol, field_name, new_value);
    memcpy(make_key_room(size), key, size * sizeof *key);
    if (found.entry != NO_WINNER && !found.needs_value) add_selection_row((const int64_t *)fields, size, found.entry, found.selected, &selection_reads);
    return found;
}

// What the code of `compiler/FieldNumber.gl` needs of the field at a place.
enum FieldUse { FIELD_USE_VALUE, FIELD_USE_ADDRESS, FIELD_USE_DEFINED, FIELD_USE_NAME };
static char *take_field_at(char **table, int64_t slot, char *value, int64_t number, int64_t use);

// The property of a name that is no symbol. As in Julia, `getproperty(pair, 1)` is a part of a tuple, and no method takes another such name: an own method takes only a symbol.
static RARE char *take_numbered_property(char **table, int64_t list_slot, char *value, char *name, char *new_value) {
    Machine *machine = get_machine(table);
    const int64_t *list = (const int64_t *)table[list_slot];
    int64_t types[3] = {get_type(value), get_type(name), new_value ? get_type(new_value) : 0}, count = new_value ? 3 : 2;
    if (is_tuple(table, value) && !is_named_tuple(table, value) && find_julia_part((const TypeDescription *)table[types[1]])->kind == VALUE_INT) {
        if (new_value) stop_field(table, "%s is no `mutable struct`, so its fields can not change", get_type_name(table, (int64_t)value));
        machine->property_method = NULL;
        return take_field_at(table, list[PROPERTY_FIELD], value, *(const int64_t *)name, FIELD_USE_VALUE);
    }
    write_selection_reason(table, list[PROPERTY_METHODS], types, count);
    machine->property_name = name;
    machine->property_method = take_refused_selection(table, list[PROPERTY_METHODS], count);
    machine->selected_types = NULL;
    return NULL;
}

static char *take_property(char **table, int64_t list_slot, char *value, char *name, char *new_value, const int64_t *language_types) {
    Machine *machine = get_machine(table);
    const int64_t *list = (const int64_t *)table[list_slot];
    if (name && get_type(name) != list[PROPERTY_SYMBOL]) return take_numbered_property(table, list_slot, value, name, new_value);
    const Text *symbol = name ? *(const Text **)name : NULL, *field_name = symbol ? symbol : get_slot_field(table, list[PROPERTY_FIELD]);
    int64_t type = get_type(value), count = new_value ? 3 : 2;
    NearKey near_key = make_near_key(new_value ? NEAR_NEW_PROPERTY : NEAR_PROPERTY, list_slot, type, (uint64_t)symbol);
    const NearRow *near = find_near_row(table, near_key);
    FoundProperty found = near ? (FoundProperty){near->entry, near->selected, false} : find_property_row(table, list_slot, type, symbol, field_name, new_value, near_key);
    if (found.entry < 0) {
        bool needs_name = found.entry == NO_WINNER || -found.entry % 2;
        machine->property_name = !needs_name ? value : name ? name : make_symbol_value(table, list[PROPERTY_SYMBOL], field_name);
        machine->property_method = found.entry == NO_WINNER ? take_refused_selection(table, list[PROPERTY_METHODS], count) : table[-found.entry / 2];
        machine->selected_types = found.selected;
        return NULL;
    }
    machine->property_method = NULL;
    if (found.entry == NO_FIELD && !new_value && is_named_tuple(table, value)) return take_named_part(table, (const Tuple *)value, field_name);
    if (found.entry <= MORE_FIELDS) stop_search(table, value, found.entry, field_name);
    const int64_t *field = (const int64_t *)found.entry;
    if (new_value) return write_found_field(table, field, field_name->bytes, value, new_value, language_types);
    if (((const TypeDescription *)table[type])->kind == DESCRIPTION_WEAK) check_same_result(table, "getproperty(WeakRef, :value)");
    check_field_value(table, value, field, field_name);
    return make_open_value(table, field[1], value + field[0]);
}

// Whether a description is that of a type for which Julia gives no fields: an abstract type, `Any`, `Tuple`, `NamedTuple` or `Tuple{Int,Vararg{String}}`.
static bool lacks_fields(const TypeDescription *description) {
    if (is_open_struct(find_julia_part(description))) return false;
    return description->kind == DESCRIPTION_ABSTRACT || description->kind == DESCRIPTION_UNION || description->kind == DESCRIPTION_TUPLE || description->kind == DESCRIPTION_REPEATED;
}

// Puts a row for all names of a type into the record of a test, one time.
static const Text *read_field_names(char **table, int64_t slot, int64_t type) {
    const Text *fields = get_field_names(table, type);
    check_julia_fields(table, type, fields);
    int64_t *key = make_key_room(3);
    key[0] = slot;
    key[1] = (int64_t)table[type];
    key[2] = 0;
    Selection *row = selection_room ? find_selection_row(table, (const int64_t *)fields, key, 3) : NULL;
    if (row && row->methods) return fields;
    if (selection_record) add_to_record(table, slot, &type, 1);
    add_selection_row((const int64_t *)fields, 3, 0, NULL, NULL);
    return fields;
}

static int64_t count_field_names(const Text *fields) {
    int64_t count = 0;
    for (int64_t index = 0; index < fields->count; index++) count += (index == 0 || fields->bytes[index - 1] == '\n') && fields->bytes[index] != HIDDEN_FIELD_MARK;
    return count;
}

// The line of the field `number` in the names of the fields of a type, without its end, and in `place` how many lines are before it. A hidden field has a line and no number.
// NULL when the type has no such field.
static const char *find_field_line(const Text *fields, int64_t number, int64_t *place) {
    const char *line = fields->bytes, *end = line + fields->count;
    for (*place = 0; line < end; ++*place) {
        if (*line != HIDDEN_FIELD_MARK && --number == 0) return line;
        const char *line_end = memchr(line, '\n', end - line);
        if (!line_end) break;
        line = line_end + 1;
    }
    return NULL;
}

// The entry of the field at a place of a type, as `find_field_entry` gives it. The record of a test gets the row of all names of the type, whose text has the order of the fields.
static int64_t find_entry_at(char **table, int64_t slot, int64_t type, int64_t number) {
    const Text *fields = get_field_names(table, type);
    int64_t key[] = {slot, (int64_t)table[type], 1, number};
    Selection *row = selection_room ? find_selection_row(table, (const int64_t *)fields, key, 4) : NULL;
    if (row && row->methods) return row->entry;
    read_field_names(table, slot, type);
    int64_t place;
    const char *line = number > 0 ? find_field_line(fields, number, &place) : NULL;
    if (!line) return NO_FIELD;                                 // a program can ask for each number, so a wrong one gets no row
    int64_t entry = *line == JULIA_FIELD_MARK ? JULIA_FIELD : get_field_entry((const TypeDescription *)table[type], fields, place);
    memcpy(make_key_room(4), key, sizeof key);
    add_selection_row((const int64_t *)fields, 4, entry, NULL, NULL);
    return entry;
}

// The symbol of the name of the field `number` of a type that has this field.
static const Text *find_name_at(char **table, int64_t type, int64_t number) {
    int64_t place;
    const char *start = find_field_line(get_field_names(table, type), number, &place) + 1;
    int64_t size = (int64_t)strcspn(start, "\n");
    _Alignas(Text) char room[sizeof(Text) + size + 1];
    Text *name = (Text *)room;
    name->count = size;
    memcpy(name->bytes, start, size);
    return find_symbol(table, name);
}

static char *take_field_at(char **table, int64_t slot, char *value, int64_t number, int64_t use) {
    // A `setfield!` of a value that can not change ends the run for each name.
    if (use == FIELD_USE_NAME && find_julia_part((const TypeDescription *)table[get_type(value)])->kind != VALUE_MUTABLE_STRUCT) return NULL;
    if (is_tuple(table, value)) {
        const Tuple *parts = (const Tuple *)value;
        bool has_part = number >= 1 && number <= count_shown_parts(table, parts);
        if (use == FIELD_USE_DEFINED) return has_part ? value : NULL;
        if (!has_part) stop(table, FAULT_INDEX, number, (int64_t)value);
        return take_part(table, parts, number + is_named_tuple(table, value));
    }
    int64_t type = get_type(value), entry = find_entry_at(table, slot, type, number);
    const int64_t *field = (const int64_t *)entry;
    bool is_empty = use != FIELD_USE_NAME && entry > MORE_FIELDS && is_empty_field(table, value, field);
    if (use == FIELD_USE_DEFINED) return entry == NO_FIELD || is_empty ? NULL : value;
    if (entry == NO_FIELD) stop(table, FAULT_FIELD_BOUNDS, number, (int64_t)value);
    if (entry == JULIA_FIELD || is_empty) {
        int64_t place;
        const char *name = find_field_line(get_field_names(table, type), number, &place) + 1;
        int size = (int)strcspn(name, "\n");
        if (entry == JULIA_FIELD && size == 0) stop_field(table, "the language does not have all fields of %s", name_type(table, type));
        if (entry == JULIA_FIELD) stop_field(table, "the language does not have the field %.*s of %s", size, name, name_type(table, type));
        write_undefined_text(table, type, name, size);
        stop(table, FAULT_UNDEFINED, UNDEFINED_FIELD, 0);
    }
    if (use == FIELD_USE_NAME) return (char *)find_name_at(table, type, number);
    if (((const TypeDescription *)table[type])->kind == DESCRIPTION_WEAK) check_same_result(table, "getfield(WeakRef, :value)");
    return use == FIELD_USE_ADDRESS ? value + field[0] : make_open_value(table, field[1], value + field[0]);
}

// The type of the field of an entry, as the address of its description.
static int64_t get_called_type(char **table, int64_t type, int64_t entry, const Text *name) {
    if (entry == NO_FIELD) stop(table, FAULT_FIELD, type, (int64_t)find_symbol(table, name));
    if (entry == JULIA_FIELD) stop_field(table, "the language does not have the field %s of %s", name->bytes, name_type(table, type));
    if (entry == MORE_FIELDS) stop_field(table, "%s has more than one field %s", name_type(table, type), name->bytes);
    // All fields of a type of the language have the same mark. A closure can also have a variable in a `Core.Box`.
    if (get_field_names(table, type)->bytes[0] == OTHER_FIELD_MARK || find_julia_part((const TypeDescription *)table[type])->kind == VALUE_FUNCTION)
        stop_field(table, "the field %s of %s can have another type in Julia, so `fieldtype` does not give it", name->bytes, name_type(table, type));
    const char *asked = table[type];
    if (entry == (int64_t)asked) {
        has_unnamed = true;
        stop_field(table, "the language does not find the type of the field %s of %s, which leaves a type parameter open, because no text of the program names this type", name->bytes,
                   name_type(table, type));
    }
    int64_t field_type = ((const int64_t *)entry)[1];
    if (!field_type) stop_field(table, "the type of the field %s of %s has a `where` in Julia, and it is no value in the language yet", name->bytes, name_type(table, type));
    return (int64_t)table[field_type];
}

// The type of the field with a number in a type, or of the part of a tuple, as the address of its description. An abstract type has no field.
static int64_t get_type_at(char **table, int64_t slot, const TypeDescription *asked, int64_t number) {
    if (number > 0 && asked->kind == DESCRIPTION_REPEATED) return (int64_t)table[get_repeated_type(asked, number)];
    int64_t type = find_julia_part(asked)->type;
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (number > 0 && part->kind == VALUE_TUPLE && number <= part->count) return (int64_t)table[part->fields[2 * number - 1]];
    int64_t entry = part->kind == VALUE_TUPLE || lacks_fields(asked) ? NO_FIELD : find_entry_at(table, slot, type, number);
    if (entry == NO_FIELD) stop(table, FAULT_FIELD_BOUNDS, number, -(int64_t)asked);
    return get_called_type(table, type, entry, find_name_at(table, type, number));
}

static int64_t ask_fields(char **table, int64_t slot, int64_t question, const char *asked, const Text *symbol) {
    const TypeDescription *description = (const TypeDescription *)asked;
    if (question == FIELD_QUESTION_TYPE_AT) return get_type_at(table, slot, description, (int64_t)symbol);
    int64_t type;
    if (question == FIELD_QUESTION_DEFINED || question == FIELD_QUESTION_PROPERTY) {
        if (is_named_tuple(table, asked))
            return find_named_part(table, (const Tuple *)asked, symbol ? symbol : get_slot_field(table, slot)) != 0;
        if (is_tuple(table, asked)) return false;               // its parts have numbers and no names
        type = get_type(asked);
        // Julia hides the fields of an array.
        const TypeDescription *value_description = (const TypeDescription *)table[type];
        if (question == FIELD_QUESTION_PROPERTY && (value_description->kind == DESCRIPTION_ARRAY || is_array_struct(value_description))) return false;
    } else {
        type = find_julia_part(description)->type;
        if (lacks_fields(description)) {
            if (question == FIELD_QUESTION_HAS) return false;
            if (question == FIELD_QUESTION_COUNT) stop(table, FAULT_ARGUMENT, ARGUMENT_FIELDS, 0);
            stop(table, FAULT_FIELD, type, (int64_t)find_symbol(table, symbol ? symbol : get_slot_field(table, slot)));
        }
    }
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (question == FIELD_QUESTION_COUNT) return part->kind == VALUE_TUPLE ? part->count : count_field_names(read_field_names(table, slot, type));
    int64_t entry = find_called_entry(table, slot, type, symbol);
    const Text *name = symbol ? symbol : get_slot_field(table, slot);
    if (question == FIELD_QUESTION_TYPE) return get_called_type(table, type, entry, name);
    if (entry == MORE_FIELDS) stop_field(table, "%s has more than one field %s", name_type(table, type), name->bytes);
    if (question == FIELD_QUESTION_DEFINED && entry > MORE_FIELDS) return !is_empty_field(table, asked, (const int64_t *)entry);
    return entry != NO_FIELD;
}

// The names of the parts of a tuple with names, as a tuple of symbols.
static char *list_part_names(char **table, const Tuple *tuple, int64_t tuple_type, int64_t symbol_type) {
    int64_t count = tuple->count ? tuple->count - 1 : 0, types[count + 1];
    const Text *symbols[count + 1];
    char *values[count + 1];
    const char *start = read_part_names(table, tuple);
    for (int64_t index = 0; index < count; index++) {
        int64_t size = (int64_t)strcspn(start, ",");
        _Alignas(Text) char room[sizeof(Text) + size + 1];
        Text *name = (Text *)room;
        name->count = size;
        memcpy(name->bytes, start, size);
        symbols[index] = find_symbol(table, name);
        types[index] = symbol_type;
        values[index] = (char *)&symbols[index];
        start += size + 1;
    }
    return make_typed_tuple(table, tuple_type, count, types, values);
}

// The names of the parts of a tuple without names: the numbers from 1 to `count`.
static char *list_part_numbers(char **table, int64_t count, int64_t tuple_type, int64_t number_type) {
    int64_t place = (get_values_place(count) + 7) & -8;
    Tuple *numbers = (Tuple *)make_object(table, tuple_type, place + count * (int64_t)sizeof(int64_t));
    numbers->count = count;
    for (int64_t index = 0; index < count; index++) {
        numbers->types[index] = number_type;
        ((int64_t *)((char *)numbers + place))[index] = index + 1;
    }
    return (char *)numbers;
}

static char *list_field_names(char **table, int64_t slot, const char *asked, int64_t tuple_type, int64_t symbol_type, int64_t takes_value, int64_t number_type) {
    if (takes_value && is_named_tuple(table, asked)) return list_part_names(table, (const Tuple *)asked, tuple_type, symbol_type);
    if (takes_value && is_tuple(table, asked)) return list_part_numbers(table, count_shown_parts(table, (const Tuple *)asked), tuple_type, number_type);
    const TypeDescription *description = (const TypeDescription *)(takes_value ? table[get_type(asked)] : asked);
    if (takes_value && (description->kind == DESCRIPTION_ARRAY || is_array_struct(description))) return make_typed_tuple(table, tuple_type, 0, NULL, NULL);
    const JuliaPart *part = find_julia_part(description);
    if (lacks_fields(description)) stop(table, FAULT_ARGUMENT, ARGUMENT_FIELDS, 0);
    if (part->kind == VALUE_TUPLE) return list_part_numbers(table, part->count, tuple_type, number_type);
    const Text *fields = read_field_names(table, slot, part->type);
    int64_t count = count_field_names(fields);
    if (count == 0) return make_typed_tuple(table, tuple_type, 0, NULL, NULL);
    const Text *symbols[count];
    int64_t types[count];
    char *values[count];
    const char *line = fields->bytes, *end = line + fields->count;
    for (int64_t index = 0; index < count; index++) {
        const char *line_end = memchr(line, '\n', end - line);
        if (!line_end) line_end = end;
        if (*line == HIDDEN_FIELD_MARK) {
            line = line_end + 1;
            index--;
            continue;
        }
        // A closure has the name of a variable in a `Core.Box`, and only the box is missing. The second function of a closure with keywords has no name here.
        if (*line == JULIA_FIELD_MARK && (part->kind != VALUE_FUNCTION || line_end == line + 1)) stop_field(table, "the language does not have all fields of %s", name_type(table, part->type));
        _Alignas(Text) char room[sizeof(Text) + (line_end - line)];
        Text *name = (Text *)room;
        name->count = line_end - line - 1;
        memcpy(name->bytes, line + 1, name->count);
        symbols[index] = find_symbol(table, name);
        for (int64_t before = 0; before < index; before++)
            if (symbols[before] == symbols[index]) stop_field(table, "%s has more than one field %s", name_type(table, part->type), symbols[index]->bytes);
        types[index] = symbol_type;
        values[index] = (char *)&symbols[index];
        line = line_end + 1;
    }
    return make_typed_tuple(table, tuple_type, count, types, values);
}

// ----------------------------------------------------------------------------------------------------------------- the content of a value
//
// At the safety level 2, the code of a method that declares what it changes asks for a number of the content of each argument that it keeps: at
// its start, and at each end. Two different numbers say that the run changed the argument. The number reads the value and each value that it
// reaches. An array and a struct that can change is an object: it has the number of its place in the order in which the walk finds the
// objects, so the number of the content does not depend on an address, and a cycle of objects ends. The content of an object comes when its
// turn comes in this order. Each other value has only its content: its type and its bits, the bytes of a text, and for a value of an open
// type what it holds. So two values with the same content give the same number, also when a struct that can not change lies in another box.
//
// The declaration lets the method change each object that a declared argument reaches at the start of the call. A kept argument that reaches
// one of these objects has no check: its number is 0 at the start, and the code asks for no number at the end.
//
// The same walk says whether the arguments of a call are or hold a value whose condition is broken (`is_given`). It then needs no number, and ends when it
// reads this value.
//
// A search can make a weak reference empty between the two numbers of a kept argument, so the number does not read the value of a `WeakRef`. The walk
// of a declared argument follows it, because the method can change an object that it finds there.

typedef struct {
    const char *value;                  // an object, or what a value of an open type holds
    int64_t type;
    bool is_object;
} ContentPart;

typedef struct {
    const char *object;
    int64_t number;
    uint64_t walk;                      // the entry counts only in the walk with this number, so a new walk clears nothing
} ContentPlace;

// The objects of a walk, by the hash of their address.
typedef struct {
    ContentPlace *places;
    int64_t room, count;
} ContentSet;

static struct {
    ContentPart *parts;                 // what the walk still reads, in the order in which it found it
    int64_t part_count, part_room;
    ContentSet objects, declared;       // the objects of the walk of a kept argument, and those that the declared arguments reach
    ContentSet *found;                  // the set that gets a new object
    uint64_t walk;
    bool is_shared;                     // the walk of a kept argument found an object of a declared argument
    const int64_t *skipped;
    int64_t skipped_count;
    const TouchedValue *sought;         // the walk looks for the value of this entry, or NULL
    bool is_found;                      // it read this value
} content;

// One multiplication for each word, because the walk mixes each word of each value that an argument reaches.
static uint64_t mix_content(uint64_t number, uint64_t bits) {
    number = (number ^ bits) * 0x9e3779b97f4a7c15u;
    return number ^ (number >> 29);
}

// Whether the bits of a value of a kind are its whole content, so the elements of an array of this kind are mixed as one row of bytes.
static bool has_plain_content(int64_t kind) {
    switch ((enum ValueKind)kind) {
    case VALUE_INT:
    case VALUE_UINT64:
    case VALUE_FLOAT64:
    case VALUE_POINTER:
    case VALUE_DATA_TYPE:
    case VALUE_INT32:
    case VALUE_UINT32:
    case VALUE_FLOAT32:
    case VALUE_CHAR:
    case VALUE_INT16:
    case VALUE_UINT16:
    case VALUE_INT8:
    case VALUE_UINT8: return true;
    default: return false;
    }
}

static uint64_t mix_content_bytes(uint64_t number, const char *bytes, int64_t size) {
    int64_t place = 0;
    for (; place + 8 <= size; place += 8) {
        uint64_t word;
        memcpy(&word, bytes + place, 8);
        number = mix_content(number, word);
    }
    for (; place < size; place++) number = mix_content(number, (uint8_t)bytes[place]);
    return number;
}

static void add_content_part(const char *value, int64_t type, bool is_object) {
    if (content.part_count == content.part_room) {
        content.part_room = 2 * content.part_room + 64;
        content.parts = reallocate(content.parts, content.part_room * sizeof *content.parts);
    }
    content.parts[content.part_count++] = (ContentPart){value, type, is_object};
}

static ContentPlace *find_content_place(const ContentSet *set, const char *object) {
    uint64_t index = mix_object_id((uint64_t)(uintptr_t)object, 0) & (uint64_t)(set->room - 1);
    while (set->places[index].walk == content.walk && set->places[index].object != object) index = (index + 1) & (uint64_t)(set->room - 1);
    return &set->places[index];
}

// Whether the walk looks for the value at `value`: for this object, or for a value of a struct that can not change with the same parts. A part without a value,
// as in a new array, is the same only as another one without a value.
static bool is_sought(char **table, int64_t type, const char *value) {
    const TouchedValue *entry = content.sought;
    if (!entry || entry->header != type) return false;
    if (!entry->size) return value == entry->value;
    const TypeDescription *description = find_description(table, (int32_t)type, value);
    for (int64_t index = 0; index < description->place_count; index++) {
        const int64_t place = description->places[index];
        if (!*(const char *const *)(value + place) != !*(const char *const *)(entry->value + place)) return false;
    }
    return is_same_content(table, description, value, entry->value);
}

// The number of an object in the order of the walk. A new object gets the next number, and the walk reads its content later.
static int64_t find_content_number(char **table, const char *object, int64_t type) {
    ContentSet *set = content.found;
    if (2 * (set->count + 1) > set->room) {
        int64_t old_room = set->room;
        ContentPlace *old_places = set->places;
        set->room = old_room ? 2 * old_room : 256;
        set->places = allocate(set->room, sizeof *set->places);
        for (int64_t index = 0; index < old_room; index++)
            if (old_places[index].walk == content.walk) *find_content_place(set, old_places[index].object) = old_places[index];
        free(old_places);
    }
    ContentPlace *place = find_content_place(set, object);
    if (place->walk != content.walk) {
        if (is_sought(table, type, object)) content.is_found = true;
        *place = (ContentPlace){object, ++set->count, content.walk};
        add_content_part(object, type, true);
        if (set == &content.objects && content.declared.count && find_content_place(&content.declared, object)->walk == content.walk)
            content.is_shared = true;
    }
    return place->number;
}

static bool is_skipped_field(int64_t type, int64_t field) {
    for (int64_t index = 0; index < content.skipped_count; index++)
        if (content.skipped[2 * index] == type && content.skipped[2 * index + 1] == field) return true;
    return false;
}

// Mixes the value at `value`, which has the type with the number `type`, into a number. An object gives its number in the order of the walk,
// and what a value of an open type holds and a tuple in a tuple wait for their turn, so the depth of this function is that of the structs in one
// value.
static uint64_t mix_content_value(char **table, int64_t type, const char *value, uint64_t number) {
    const JuliaPart *part = find_julia_part(find_description(table, (int32_t)type, value));
    uint64_t bits = 0;
    switch ((enum ValueKind)part->kind) {
    case VALUE_OPEN: {
        const char *held = *(const char *const *)value;
        if (!held) return mix_content(number, 0);
        int32_t held_type = get_type(held);
        int64_t kind = find_julia_part(find_description(table, held_type, held))->kind;
        number = mix_content(number, (uint64_t)held_type);
        if (kind == VALUE_ARRAY || kind == VALUE_MUTABLE_STRUCT) return mix_content(number, (uint64_t)find_content_number(table, held, held_type));
        if (kind == VALUE_TEXT) return mix_content(number, compute_text_hash((const Text *)held));
        // The part of a tuple is the place that holds its address, as in a tuple around it.
        add_content_part(kind == VALUE_OPEN_TUPLE ? value : held, held_type, false);
        return number;
    }
    case VALUE_OPEN_TUPLE: {
        TuplePart tuple_part = {.tuple = *(const Tuple *const *)value};
        number = mix_content(number, (uint64_t)tuple_part.tuple->count);
        while (find_next_part(table, &tuple_part)) {
            number = mix_content(number, (uint64_t)tuple_part.type);
            if (find_julia_part(tuple_part.description)->kind == VALUE_OPEN_TUPLE) add_content_part(tuple_part.value, tuple_part.type, false);
            else number = mix_content_value(table, tuple_part.type, tuple_part.value, number);
        }
        return number;
    }
    case VALUE_TEXT:
    case VALUE_SYMBOL: {
        const Text *text = *(const Text *const *)value;
        return mix_content(number, text ? compute_text_hash(text) : 0);
    }
    case VALUE_ARRAY:
    case VALUE_MUTABLE_STRUCT: {
        const char *object = *(const char *const *)value;
        return mix_content(number, object ? (uint64_t)find_content_number(table, object, get_type(object)) : 0);
    }
    case VALUE_STRUCT:
        if (is_sought(table, type, value)) content.is_found = true;
        if (content.sought && has_text(get_machine(table)->names[type], "ConditionError")) return number;
        __attribute__((fallthrough));
    case VALUE_PRIMITIVE:
    case VALUE_TUPLE:
    case VALUE_NAMED_TUPLE:
    case VALUE_FUNCTION:
        for (int64_t field = 0; field < part->count; field++)
            number = mix_content_value(table, part->fields[2 * field + 1], value + part->fields[2 * field], number);
        return number;
    case VALUE_INT:
    case VALUE_UINT64:
    case VALUE_FLOAT64:
    case VALUE_POINTER:
    case VALUE_DATA_TYPE: memcpy(&bits, value, 8); break;
    case VALUE_INT32:
    case VALUE_UINT32:
    case VALUE_FLOAT32:
    case VALUE_CHAR: memcpy(&bits, value, 4); break;
    case VALUE_INT16:
    case VALUE_UINT16: memcpy(&bits, value, 2); break;
    case VALUE_INT8:
    case VALUE_UINT8: bits = *(const uint8_t *)value; break;
    case VALUE_BOOL: bits = *value & 1; break;
    case VALUE_NOTHING: break;
    case VALUE_VAL: bits = compute_val_number(*(const int64_t *)value); break;
    }
    return mix_content(number, bits);
}

// Walks through the parts that the walk still reads, and gives the number of what it read, after the number before them.
static uint64_t walk_content_parts(char **table, uint64_t number) {
    for (int64_t index = 0; index < content.part_count && !content.is_found; index++) {
        ContentPart found = content.parts[index];
        if (!found.is_object) {
            number = mix_content_value(table, found.type, found.value, number);
            continue;
        }
        const TypeDescription *description = find_description(table, (int32_t)found.type, found.value);
        const JuliaPart *part = find_julia_part(description);
        if (part->kind == VALUE_ARRAY) {
            const Array *array = (const Array *)found.value;
            number = mix_content(number, (uint64_t)array->count);
            if (has_plain_content(find_julia_part(find_description(table, (int32_t)part->count, found.value))->kind)) {
                number = mix_content_bytes(number, array->elements, array->count * description->size);
                continue;
            }
            for (int64_t element = 0; element < array->count; element++)
                number = mix_content_value(table, part->count, array->elements + element * description->size, number);
        } else if (description->kind != DESCRIPTION_WEAK || content.found == &content.declared) {
            for (int64_t field = 0; field < part->count; field++)
                if (!is_skipped_field(found.type, field))
                    number = mix_content_value(table, part->fields[2 * field + 1], found.value + part->fields[2 * field], number);
        }
    }
    return number;
}

// Walks from the value at `value` into the set `found`, and gives the number of what it read.
static uint64_t walk_content(char **table, int64_t type, const char *value) {
    content.part_count = 0;
    return walk_content_parts(table, mix_content_value(table, type, value, 0));
}

static uint64_t compute_content(char **table, int64_t type, const char *value, const int64_t *skipped, int64_t count, const int64_t *declared,
                                int64_t declared_count) {
    content.sought = NULL;              // a full stack can end a walk of `is_given`
    content.is_found = false;
    content.walk++;
    content.skipped = skipped;
    content.skipped_count = count;
    content.is_shared = false;
    content.declared.count = 0;
    content.found = &content.declared;
    for (int64_t index = 0; index < declared_count; index++) walk_content(table, declared[2 * index], (const char *)declared[2 * index + 1]);
    content.objects.count = 0;
    content.found = &content.objects;
    uint64_t number = walk_content(table, type, value);
    if (content.is_shared) return 0;
    return number ? number : 1;
}

// Whether one of `count` arguments, each one a pair of a type and an address, is or holds the value of an entry. The walk reads the arguments themselves before
// what they hold. It does not read a `ConditionError`: this exception names a broken value, so a `catch` can give it to a method that describes it. `uncounted` is the bytes of the exception that ended the check of the value, or 0.
static int64_t is_given(char **table, const TouchedValue *entry, const int64_t *values, int64_t count, int64_t uncounted) {
    get_machine(table)->touched_values->uncounted += uncounted;
    content.walk++;
    content.skipped_count = 0;
    content.declared.count = 0;
    content.objects.count = 0;
    content.found = &content.objects;
    content.part_count = 0;
    content.sought = entry;
    content.is_found = false;
    for (int64_t index = 0; index < count; index++) mix_content_value(table, values[2 * index], (const char *)values[2 * index + 1], 0);
    walk_content_parts(table, 0);
    const bool is_found = content.is_found;
    content.sought = NULL;
    content.is_found = false;
    return is_found;
}

#include "OpenOperation.h"
#if !defined(__clang__)
#pragma GCC push_options
#pragma GCC optimize("Os")
#endif
#include "MadeType.h"
#if !defined(__clang__)
#pragma GCC pop_options
#endif

// The types that the last forms gave. A general code in a loop makes the same types again, and then the run process reads no form. The place in the table depends on the address of
// the form, so two forms of one loop can have the same place in one run and not in the next one. So each place has two types, and the first one is the one of the last use.
typedef struct {
    const int64_t *form;
    int64_t type, count, room, *types;
} FoundType;

enum { FOUND_PLACE_COUNT = 1 << 8 };
static LARGE_TABLE(found_types) FoundType found_types[FOUND_PLACE_COUNT][2];

static bool is_found_type(const FoundType *found, const int64_t *form, const int64_t *types, int64_t count) {
    if (found->form != form || found->count != count) return false;
    for (int64_t index = 0; index < count; index++)
        if (found->types[index] != types[index]) return false;
    return true;
}

// The entry for a form with some types, or the older one of its two entries, which stands first then.
static FoundType *find_type_place(const int64_t *form, const int64_t *types, int64_t count) {
    uint64_t hash = (uint64_t)form;
    for (int64_t index = 0; index < count; index++) hash = hash * 31 + types[index];
    FoundType *found = found_types[hash * 0x9E3779B97F4A7C15 >> 56];
    if (is_found_type(&found[0], form, types, count)) return found;
    FoundType second = found[1];
    found[1] = found[0];
    found[0] = second;
    return found;
}

static void set_found_type(FoundType *found, const int64_t *form, const int64_t *types, int64_t count, int64_t type) {
    if (found->room < count) {
        found->types = reallocate(found->types, count * sizeof *types);
        found->room = count;
    }
    found->form = form;
    found->type = type;
    found->count = count;
    memcpy(found->types, types, count * sizeof *types);
}

// `new{typeof(a), typeof(b)}(a, b)` gives the types of a struct with any number of type parameters.
static int64_t make_computed_type(char **table, const int64_t *form, const int64_t *types, int64_t count) {
    FoundType *found = find_type_place(form, types, count);
    if (!is_found_type(found, form, types, count)) set_found_type(found, form, types, count, read_made_type(table, form, types, count));
    return found->type;
}

// The last types that the forms of the general codes gave, with the list of the types of the type parameters. Equal lists have one address.
typedef struct {
    const int64_t *form, *selected;
    int64_t type;
} FormResult;

static LARGE_TABLE(form_results) FormResult form_results[FOUND_PLACE_COUNT][2];

static int64_t make_type(char **table, const int64_t *form, const int64_t *selected) {
    FormResult *found = form_results[((uint64_t)form * 31 + (uint64_t)selected) * 0x9E3779B97F4A7C15 >> 56];
    if (found[0].form == form && found[0].selected == selected) return found[0].type;
    FormResult second = found[1];
    if (second.form != form || second.selected != selected) second = (FormResult){form, selected, read_made_type(table, form, selected, PARAMETER_LIMIT)};
    found[1] = found[0];
    found[0] = second;
    return second.type;
}

// The list of the types of the type parameters for a call in which one of them stands for a tuple in the place of an open type. `marked` is the list of the selection, and `values` has
// the value at each place of the call whose type is open there, or NULL. The exact types of the tuples give each type parameter its type.
static const int64_t *complete_selected_types(char **table, const int64_t *marked, const char *const *values) {
    const KeptTypes *kept = (const KeptTypes *)((const char *)marked - TUPLE_LIST_MARK - offsetof(KeptTypes, types));
    int64_t types[kept->count + 1];
    for (int64_t place = 0; place < kept->count; place++) {
        types[place] = kept->call_types[place];
        if (types[place] & TYPE_VALUE_MARK || is_part_value(types[place]) || !is_any_tuple(table, types[place])) continue;
        if (!values[place]) stop_match(table, "a type parameter as a type, when its value is a tuple in the place of an open type,");
        types[place] = find_exact_type(table, values[place]);
    }
    FoundType *found = find_type_place(kept->call_types, types, kept->count);
    if (!is_found_type(found, kept->call_types, types, kept->count))
        set_found_type(found, kept->call_types, types, kept->count, (int64_t)keep_selected_types(table, kept->method, types, kept->count, NULL));
    return (const int64_t *)found->type;
}

// Whether this process read the types of its program, which it does when a run makes a type.
bool has_known_types(void) { return known_types; }

// Reads the types of a program outside of a run, so that each copy of this process has them.
void read_known_types(Program *program) {
    program->table[0] = (char *)&machine;
    machine.names = program->names;
    machine.name_count = program->slot_count;
    make_known_types(program->table);
}

// The next use of a form reads the types of the program again, because the program changed.
void forget_known_types(void) {
    free(known_types);
    known_types = NULL;
    // A write to an empty type would give the process a page of memory for it. A run that stopped inside `read_made_type` can leave the first type of a place empty and the second one not.
    for (int64_t place = 0; place < FOUND_PLACE_COUNT; place++)
        for (int64_t index = 0; index < 2; index++)
            if (found_types[place][index].form != NULL || form_results[place][index].form != NULL) found_types[place][index].form = form_results[place][index].form = NULL;
}
#include "ShownValue.h"
#include "TypeQuestion.h"
#if !defined(__clang__)
#pragma GCC push_options
#pragma GCC optimize("Os")
#endif
#include "MethodQuestion.h"
#include "JoinedType.h"
#include "PromotedType.h"
#if !defined(__clang__)
#pragma GCC pop_options
#endif

// An element that has no value yet ends the run, as an index of it does.
void check_element(char **table, const Array *array, const char *element) {
    if (find_undefined(table, find_julia_part(describe_array(table, array))->count, element) == 1) stop(table, FAULT_UNDEFINED, 0, 0);
}

// The entries of the machine for the code of a program. A `catch` or a `finally` near the end of the stack can have no stack for a function, so the
// entry of `take_exception` gives an exception that is there itself: 256 is the place of `exception` in the machine.
_Static_assert(offsetof(Machine, exception) == 256, "the entry of `take_exception` reads the wrong place");
_Static_assert(offsetof(Machine, find_field) == 112 * sizeof(void *), "the code calls `find_field` at the wrong place");
_Static_assert(offsetof(Machine, compute_operation) == 132 * sizeof(void *), "the code calls `compute_operation` at the wrong place");
_Static_assert(offsetof(Machine, append_text) == 152 * sizeof(void *), "the code calls `append_text` at the wrong place");
_Static_assert(offsetof(Machine, read_part) == 154 * sizeof(void *), "the code calls `read_part` at the wrong place");
_Static_assert(offsetof(Machine, compute_open_hash) == 172 * sizeof(void *), "the code calls `compute_open_hash` at the wrong place");
_Static_assert(offsetof(Machine, take_property) == 173 * sizeof(void *), "the code calls `take_property` at the wrong place");
_Static_assert(offsetof(Machine, copy_c_text) == 117 * sizeof(void *), "the code of `unsafe_string` reads the wrong place");
_Static_assert(offsetof(Machine, touched_values) == 136 * sizeof(void *) && offsetof(Machine, is_given) == 139 * sizeof(void *),
               "the code of a condition of a struct reads the wrong place");
_Static_assert(offsetof(Machine, is_subtype) == 140 * sizeof(void *), "the test of a value for a type in braces reads the wrong place");
_Static_assert(offsetof(Machine, page_memories) == 157 * sizeof(void *) && offsetof(Machine, keep_reference) == 147 * sizeof(void *) &&
               offsetof(Machine, region_size) == 153 * sizeof(void *) && offsetof(Machine, region) == 199 * sizeof(void *) && offsetof(Machine, set_search_limit) == 185 * sizeof(void *),
               "the check of a write and its entry read the wrong place");
_Static_assert(offsetof(Machine, make_type) == 163 * sizeof(void *), "the code of a method with type parameters reads the wrong place");
_Static_assert(offsetof(Machine, make_computed_type) == 186 * sizeof(void *), "the code of `new{typeof(a)}(a)` calls `make_computed_type` at the wrong place");
_Static_assert(offsetof(Machine, empty_items) == 187 * sizeof(void *), "the code of `resize!` calls `empty_items` at the wrong place");
_Static_assert(offsetof(Machine, take_called_field) == 158 * sizeof(void *), "the code calls `take_called_field` at the wrong place");
_Static_assert(offsetof(Machine, ask_type) == 189 * sizeof(void *), "the code calls `ask_type` at the wrong place");
_Static_assert(offsetof(Machine, list_types) == 190 * sizeof(void *), "the code calls `list_types` at the wrong place");
_Static_assert(offsetof(Machine, constants) == 191 * sizeof(void *), "the use of a computed constant reads the wrong place");
MAKE_ENTRY(take_exception, "\tmovq (%rdi), %rax\n\tmovq 256(%rax), %rax\n\ttestq %rax, %rax\n\tje 1f\n\tret\n1:\n");
MAKE_ENTRY(stop, "");
MAKE_ENTRY(grow_array, "");
MAKE_ENTRY(copy_array, "");
MAKE_ENTRY(make_undefined_array, "");
MAKE_ENTRY(make_text, "");
MAKE_ENTRY(join_parts, "");
MAKE_ENTRY(print_parts, "");
MAKE_ENTRY(append_text, "");
MAKE_ENTRY(read_part, "");
MAKE_ENTRY(describe_value, "");
MAKE_ENTRY(get_part_type, "");
MAKE_ENTRY(parse_number, "");
MAKE_ENTRY(copy_c_text, "");
MAKE_OPEN_ENTRY(find_c_function, "");
MAKE_ENTRY(fix_address, "");
MAKE_ENTRY(free_address, "");
MAKE_ENTRY(search_on_request, "");
MAKE_ENTRY(note_c_address, "");
MAKE_ENTRY(compute_object_number, "");
MAKE_ENTRY(select_method, "");
MAKE_ENTRY(is_same_value, "");
MAKE_ENTRY(has_method, "");
MAKE_ENTRY(select_by_parts, "");
MAKE_ENTRY(has_method_by_parts, "");
MAKE_ENTRY(find_field, "");
MAKE_ENTRY(read_field, "");
MAKE_ENTRY(write_field, "");
// The entries jump to `.Lend_of_stack`. It lies in the middle of them and is a name that the assembler keeps for itself, so more of the jumps are short.
__asm__(".pushsection giulia_entries,\"ax\",@progbits\n"
        ".globl read_limit_page\n"
        ".type read_limit_page, @function\n"
        "read_limit_page:\n"
        ".Lend_of_stack:\n"
        "\tmovq call_stack(%rip), %rax\n"
        "\tmovq (%rax), %rax\n"
        "full_stack_access:\n"
        "\tmovb (%rax), %al\n"
        "\tud2\n"
        ".popsection\n");
MAKE_ENTRY(raise_float, "");
MAKE_ENTRY(raise_single, "");
MAKE_ENTRY(raise_whole, "");
MAKE_ENTRY(find_symbol, "");
MAKE_ENTRY(arrive_at_check, "");
MAKE_ENTRY(compute_open_object_id, "");
MAKE_ENTRY(compute_content, "");
MAKE_ENTRY(throw_exception, "");
MAKE_ENTRY(make_tuple, "");
MAKE_ENTRY(find_part, "");
MAKE_ENTRY(take_part, "");
MAKE_ENTRY(rethrow, "");
MAKE_ENTRY(make_backtrace, "");
MAKE_ENTRY(set_scoped_value, "");
MAKE_ENTRY(leave_scoped_values, "");
MAKE_ENTRY(compute_float_rest, "");
MAKE_ENTRY(take_named_part, "");
MAKE_ENTRY(compute_operation, "");
MAKE_ENTRY(test_operation, "");
MAKE_ENTRY(compute_open_hash, "");
MAKE_ENTRY(convert_value, "");
MAKE_ENTRY(holds_value, "");
MAKE_ENTRY(collect_tuple, "");
MAKE_ENTRY(collect_list, "");
MAKE_ENTRY(collect_names, "");
MAKE_ENTRY(name_values, "");
MAKE_ENTRY(refuse_call, "");
MAKE_ENTRY(throw_refused_call, "");
MAKE_OPEN_ENTRY(call_list_entry, "");
MAKE_ENTRY(allocate_in_pages, "");
MAKE_ENTRY(count_method_memory, "");
MAKE_ENTRY(touch_value, "");
MAKE_ENTRY(is_given, "");
MAKE_ENTRY(is_subtype, "");
MAKE_ENTRY(take_called_field, "");
MAKE_ENTRY(write_called_field, "");
MAKE_ENTRY(ask_fields, "");
MAKE_ENTRY(list_field_names, "");
MAKE_ENTRY(take_field_at, "");
MAKE_ENTRY(take_property, "");
MAKE_ENTRY(ask_type, "");
MAKE_ENTRY(list_types, "");
MAKE_ENTRY(start_constant, "");
MAKE_ENTRY(keep_constant, "");
MAKE_ENTRY(make_type, "");
MAKE_ENTRY(make_computed_type, "");
MAKE_ENTRY(empty_items, "");
MAKE_ENTRY(make_struct, "");
MAKE_ENTRY(make_array, "");
MAKE_ENTRY(collect_values, "");
MAKE_ENTRY(iterate_value, "");
MAKE_OPEN_ENTRY(make_task, "");
MAKE_OPEN_ENTRY(get_current_task, "");
MAKE_OPEN_ENTRY(schedule_task, "");
MAKE_OPEN_ENTRY(yield_task, "");
MAKE_OPEN_ENTRY(wait_for_task, "");
MAKE_OPEN_ENTRY(wait_for_notice, "");
MAKE_OPEN_ENTRY(notify_tasks, "");
MAKE_OPEN_ENTRY(sleep_task, "");
MAKE_OPEN_ENTRY(read_time, "");
MAKE_OPEN_ENTRY(read_clock, "");
MAKE_OPEN_ENTRY(add_waiter, "");
MAKE_OPEN_ENTRY(monitor_task, "");
MAKE_OPEN_ENTRY(draw_number, "");
MAKE_OPEN_ENTRY(fill_array, "");
MAKE_OPEN_ENTRY(seed_numbers, "");
MAKE_OPEN_ENTRY(call_system, "");
// The check of a write calls this entry while a block is open. Most values can stay as they are: a value outside of the pages, one of the common memory, and one of the memory
// of its new owner. So the entry looks at the numbers of the memories first, and only the other values reach the function.
MAKE_OPEN_ENTRY(keep_reference,
                "\tmovq (%rdi), %rax\n\tmovq 1256(%rax), %r9\n\tmovq 1592(%rax), %r8\n\tmovq 1224(%rax), %rcx\n\taddq $8, %r8\n"      // `page_memories`, `region`, `region_size`
                "\tmovq %rdx, %r10\n\tsubq %r8, %r10\n\tcmpq %rcx, %r10\n\tjae 1f\n"                                             // a value outside of the pages
                "\tshrq $16, %r10\n\tmovzwl (%r9,%r10,2), %r10d\n\ttestl %r10d, %r10d\n\tje 1f\n"                                // the common memory
                "\tmovq %rsi, %r11\n\tsubq %r8, %r11\n\tcmpq %rcx, %r11\n\tjae 2f\n"                                             // an owner outside of the pages
                "\tshrq $16, %r11\n\tcmpw (%r9,%r11,2), %r10w\n\tjne 2f\n"
                "1:\n\tmovq %rdx, %rax\n\tret\n2:\n");
MAKE_ENTRY(start_arena_block, "");
MAKE_ENTRY(start_beside_block, "");
MAKE_ENTRY(end_block, "");
MAKE_ENTRY(search_innermost_arena, "");
MAKE_ENTRY(set_search_limit, "");

// The region uses only the pages that a run writes. `leave` ends the run in its process, and it does not return.
Machine make_machine(size_t size, void (*leave)(void)) {
    char *region = map_memory(size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    fixed_count = 0;
    return (Machine){.next = region, .end = region + size, .region_size = size, .stop = enter_stop, .allocate = allocate_in_region, .grow = enter_grow_array, .copy = enter_copy_array,
                     .make_text = enter_make_text, .join_parts = enter_join_parts, .compare = memcmp, .find_c_function = enter_find_c_function, .fix_address = enter_fix_address,
                     .free_address = enter_free_address, .search = enter_search_on_request, .note_c_address = enter_note_c_address,
                     .compute_object_number = enter_compute_object_number, .select_method = enter_select_method, .is_same_value = enter_is_same_value, .has_method = enter_has_method,
                     .find_field = enter_find_field, .read_field = enter_read_field, .write_field = enter_write_field,
                     .compute_float_power = enter_raise_float, .compute_single_power = enter_raise_single, .compute_whole_power = enter_raise_whole, .find_symbol = enter_find_symbol,
                     .checks_left = CHECKS_WITHOUT_STOP, .arrive_at_check = enter_arrive_at_check, .compute_open_object_id = enter_compute_open_object_id,
                     .compute_content = enter_compute_content, .throw_exception = enter_throw_exception, .take_exception = enter_take_exception,
                     .make_tuple = enter_make_tuple, .find_part = enter_find_part, .take_part = enter_take_part,
                     .thrown_calls = &thrown_calls, .rethrow = enter_rethrow, .make_backtrace = enter_make_backtrace,
                     .scoped_values = &main_scoped_values, .set_scoped_value = enter_set_scoped_value, .leave_scoped_values = enter_leave_scoped_values,
                     .move_bytes = memmove,
                     .make_undefined_array = enter_make_undefined_array,
                     .compute_float_rest = enter_compute_float_rest,
                     .take_named_part = enter_take_named_part,
                     .count_memory = enter_count_method_memory,
                     .copy_c_text = enter_copy_c_text,
                     .make_task = enter_make_task, .get_current_task = enter_get_current_task, .schedule_task = enter_schedule_task, .yield_task = enter_yield_task,
                     .wait_for_task = enter_wait_for_task, .wait_for_notice = enter_wait_for_notice, .notify_tasks = enter_notify_tasks,
                     .sleep_task = enter_sleep_task, .read_time = enter_read_time, .read_clock = enter_read_clock,
                     .add_waiter = enter_add_waiter, .monitor_task = enter_monitor_task,
                     .compute_operation = enter_compute_operation, .test_operation = enter_test_operation, .compute_open_hash = enter_compute_open_hash, .convert_value = enter_convert_value,
                     .print_parts = enter_print_parts,
                     .touched_values = &main_touched_values, .touch_value = enter_touch_value, .is_given = enter_is_given,
                     .is_subtype = enter_is_subtype, .make_type = enter_make_type, .make_computed_type = enter_make_computed_type, .empty_items = enter_empty_items, .make_struct = enter_make_struct, .make_array = enter_make_array,
                     .collect_values = enter_collect_values, .iterate_value = enter_iterate_value,
                     .parse_number = enter_parse_number,
                     .draw_number = enter_draw_number, .fill_array = enter_fill_array, .seed_numbers = enter_seed_numbers, .call_system = enter_call_system,
                     .holds_value = enter_holds_value, .collect_tuple = enter_collect_tuple, .refuse_call = enter_refuse_call,
                     .collect_list = enter_collect_list, .collect_names = enter_collect_names, .name_values = enter_name_values,
                     .select_by_parts = enter_select_by_parts, .has_method_by_parts = enter_has_method_by_parts,
                     .append_text = enter_append_text,
                     .read_part = enter_read_part, .describe_value = enter_describe_value, .get_part_type = enter_get_part_type,
                     .take_called_field = enter_take_called_field, .write_called_field = enter_write_called_field, .ask_fields = enter_ask_fields,
                     .list_field_names = enter_list_field_names, .take_field_at = enter_take_field_at, .take_property = enter_take_property, .ask_type = enter_ask_type, .list_types = enter_list_types,
                     .keep_reference = enter_keep_reference, .start_arena_block = enter_start_arena_block, .start_beside_block = enter_start_beside_block, .end_block = enter_end_block,
                     .search_arena = enter_search_innermost_arena, .set_search_limit = enter_set_search_limit,
                     .start_constant = enter_start_constant, .keep_constant = enter_keep_constant, .constant_values = &main_constant_values,
                     .tasks = &main_tasks, .switch_task = switch_task, .region = region, .leave = leave};
}

// ------------------------------------------------------------------------------------------------------- the pages and the search for free memory
//
// A run of `call_function` keeps its values in pages of 64 KB. New values lie one after the other in the room of a page, from `next` to
// `end` of the machine. A value larger than `LARGE_SIZE` gets pages of its own. When the run took the bytes that `compute_search_size`
// gives, a search marks each value that the run can reach, and frees each page without a marked value. A page is cleared before its next
// use, so each part of a value that the code did not write yet is 0.
//
// The search starts at the words of the stack of the run and of the registers. A word counts when it points into a value, with the 8 bytes
// before it, or exactly to its end. In a page that got values after the last search, the values lie one after the other. In another page,
// only a value with a mark of the last search counts, because a value without one was dead then. A block of elements counts with all its
// room, so a place behind the last element holds 0 or a value that lives.

enum { SYSTEM_PAGE = 4096, PAGE_SIZE = 1 << 16, LARGE_SIZE = PAGE_SIZE / 4, FREE_PATTERN = 0xdb };
enum { HELD_WORD_ROOM = 1 << 20 };     // the held words of `hold_words`
enum { HELD_ROOM = 1 << 16 };          // the first size of the list of the held values, which grows with the stacks of the tasks
static const int64_t SMALLEST_SEARCH_SIZE = (int64_t)64 << 20, LARGEST_SEARCH_SIZE = (int64_t)256 << 20, LARGEST_DELAY = (int64_t)1 << 30;
static const int64_t ALONE_SIZE = (int64_t)4 << 20;      // one thread marks so many bytes in the time in which the helpers start
enum { SEARCH_FACTOR = 32 };
enum PageState { PAGE_UNUSED, PAGE_SMALL, PAGE_LARGE_FIRST, PAGE_LARGE_REST };

typedef struct {
    int64_t used;                       // the bytes from the start of the page that hold values; of all pages of a large value; in a later page of it: the number of its first page
    int64_t live;                       // the bytes of the values that the last search marked
    uint8_t state;
    bool is_new;                        // it got values after the last search, so they lie one after the other and have no marks
    bool is_dirty;                      // it can have bytes other than 0
    bool has_starts;                    // in a search: the marks have the start of each value of this new page, until `clear_marks`
    bool is_fixed;                      // in a search: a word of the stack points into it, so its values stay
    bool is_shared;                     // a copy of the process, or the process that this is a copy of, still had a part of it at the last search
    uint16_t shared_parts;              // in a search: a bit for each page of 4 KB of the system in it that the other process still has
    bool has_weak_reference;            // in a search: a marked `WeakRef` lies in it
    bool is_target;                     // in a search: it gets the moved values
    bool is_emptied;                    // in a search: its values moved, and the 8 bytes before each one hold its new address
    bool is_searched;                   // in a search of an arena: the search covers it
    int32_t next_page;                  // of an arena, and of an ended block: the next page of the chain, or `NO_PAGE`
} Page;

// A memory is a set of pages. The common memory has the number 0, and each open arena has another number. Each page has the number of its memory in `memory.page_memories`. A
// value moves only inside its memory. `Arena.h` describes the memories.
enum { COMMON_MEMORY = 0, MEMORY_COUNT = 1 << 16, NO_PAGE = -1 };
enum MemoryState { MEMORY_FREE, MEMORY_OPEN, MEMORY_JOINED };
typedef struct {
    char *next;                         // its room while the machine has that of another memory, or NULL
    int64_t room_page;
    char *moved_next, *moved_end;       // in a search: the free part of the page that gets its moved values
    int64_t moved_page;
    int64_t since, live;                // of an arena: the bytes that it took after its last search, and those that lived then
    int64_t limit;                      // of an arena: the number of `search_after`, or 0
    int32_t first_page, last_page;      // of an arena: the chain of its pages, or `NO_PAGE`
    int32_t depth;                      // 0 for the common memory. A new arena has one more than the innermost arena of its task
    uint16_t joined;                    // the memory that an arena joined; for a free record the next free one, or 0
    uint8_t state;
} MemoryRecord;

static LARGE_TABLE(memory_records) MemoryRecord memory_records[MEMORY_COUNT];

typedef struct {
    bool is_used;                       // the runs of `call_function` keep their values in pages
    bool is_checked;                    // the setting `GIULIA_CHECK_MEMORY`: a check after each call, and a pattern in each free page
    int64_t values_between_searches;    // the setting `GIULIA_SEARCH_EACH`, or 0
    int64_t checks_between_searches;    // the setting `GIULIA_SEARCH_EACH_CHECKS`, or 0
    int64_t move_below;                 // a page with fewer live bytes is nearly empty; all pages with the setting `GIULIA_MOVE_ALL`
    char *region;
    size_t size;                        // of the region
    int64_t page_room;                  // the number of the pages of the region
    Page *pages;
    uint16_t *page_memories;            // the number of the memory of each page. The numbers lie close together, because a write into an older value reads them
    uint64_t *marks;                    // one bit for each 8 bytes of the region, at the start of a marked value with the 8 bytes before it
    int64_t page_count;                 // no page from here on has values
    int32_t *searched_pages;            // in a search of an arena: the numbers of the pages that it covers, or NULL when the search covers all pages
    size_t covered_size;                // the bytes of all pages while a search of all of them marks the values, and 0 in a search of an arena
    int64_t searched_count;             // and their count
    int32_t *page_list;                 // the room for these numbers, or NULL before the first block of the process
    uint16_t current;                   // the number of the memory that takes the new values
    uint16_t free_record;               // the first free one of the records that arenas had, or 0
    int64_t record_count;               // the largest number that an arena had, or 0
    int64_t open_count;                 // so many arenas are open
    int64_t joined_count;               // so many arenas joined since the last walk over all pages, so their records are not free yet
    int64_t ended_page;                 // the first page of the chain that the ended blocks left behind, or `NO_PAGE`
    int64_t next_look;                  // `find_due_arena` looks at the arenas when the run took so many bytes
    int64_t arena_since, arena_live;    // the bytes that the open arenas without a limit of their own took after their last searches, and those that lived then
    int64_t search_turn;                // with a setting of the tests: which memory the next search covers
    bool has_no_arenas;                 // the setting `GIULIA_ARENAS=0`: each block runs as a plain call
    int64_t writes_between_joins;       // the setting `GIULIA_JOIN_EACH`, or 0: each n-th write that needs a copy or a join joins
    int64_t writes_since_join;
    int64_t block_count, join_count, joined_size;       // for the report: the blocks, the arenas that joined, and their bytes
    Block *blocks, *free_block;         // the records of the blocks, and the first free one that a block had
    int64_t block_room;                 // so many of them had a block
    bool has_common_chain;              // a `make_beside` runs whose new values lie in the common memory: its new pages form a chain too
    int64_t given_limit;                // of the common memory: the number of `set_search_limit!`, or 0
    int64_t live_size;                  // the bytes that lived in it after the last search
    int64_t dirty_count;                // no page from here on has bytes other than 0
    int64_t free_page;                  // no page before this one is free
    int64_t room_page;                  // the page of the room of the machine
    char *room_end;                     // the end of the room; `end` of the machine is `next` when the setting counts values
    int64_t since;                      // the bytes, or the values with the setting, since the last search
    int64_t taken;                      // the bytes that the runs of the process took for values until now, but for those in the room of the machine
    int64_t limit;                      // the bytes, or the values, after which the next search starts; 0 while a search works, for a sample of the run
    int64_t kept_limit;                 // the limit that a delay replaced, or 0
    int64_t (*read_free_memory)(void);  // in a process that uses it (`delay_searches`, `watch_free_memory`), or NULL
    bool is_delayed;                    // a search that is due waits (`delay_searches`)
    int64_t delay_reserve;              // while this function gives as many bytes or more
    int64_t delay_percent;              // the part of the largest delay, and of the bytes that live, after which such a process searches
    int64_t watched_page;               // the first page that `watch_free_memory` watches, or the number of the pages of the region
    int64_t watch_reserve;              // the bytes that the system must have beside a new page from there on
    int64_t watched_room;               // the bytes that the run can take from the system before it reads the free memory again
    int64_t row_count;                  // in the last search before a run stops: the free pages in a row that the run needs, or 0
    int64_t row_first;                  // and the first page of the row that this search empties
    bool has_new_copy;                  // the process made a copy, or became one, after the last search, so any page can be shared
    bool is_searched;                   // a search, also one of an arena, ended since the region was empty, so its pages have marks
    int64_t live_values;                // the values that the last search marked
    int64_t thread_count;               // the largest number of the threads of a search (`set_search_threads`), or 0
    int64_t alone_size;                 // a search starts its helpers when one thread found more live bytes than this
    char **held;                        // the values that the words of the stacks point into
    int64_t held_count, held_room;
    int64_t root_count;                 // the first ones of them, which live in each case; each other one is in the part of a task
    const char *report_path;            // the setting `GIULIA_SEARCH_REPORT`: the file of the report about the searches, or NULL
    int64_t search_count;               // with a report: the searches since the start of the process that did not give up
    int64_t search_start;               // and the time of the start of the last one in ns
    int64_t longest_search;             // and the time of the longest one in ns
    int64_t most_threads;               // and the largest number of the threads of one of them
    const char *const *held_words;      // words outside of the stack that count as those of the stack: the variables of an instance
    int64_t held_word_count;
} Memory;

static Memory memory;

static size_t get_memory_size(const Machine *run) { return has_pages(run) ? memory.size : (size_t)(run->end - run->region); }

static char *get_page_start(int64_t page) { return memory.region + page * PAGE_SIZE; }
// The number of the page of an address in the region. The address is not before the region, so the division needs no sign.
static int64_t find_page(const char *address) { return (int64_t)((size_t)(address - memory.region) / PAGE_SIZE); }
// One comparison is enough, because the distance of an address before the region is a very large number without a sign.
static bool is_in_pages(const char *address) { return (uintptr_t)address - (uintptr_t)memory.region < (size_t)(memory.page_count * PAGE_SIZE); }
// The walks of a search go over its pages. The later pages of a large value follow its first one in a list too.
static inline int64_t count_searched_pages(void) { return memory.searched_pages ? memory.searched_count : memory.page_count; }
static inline int64_t get_searched_page(int64_t index) { return memory.searched_pages ? memory.searched_pages[index] : index; }

static MemoryRecord *get_memory_record(int64_t page) { return &memory_records[memory.page_memories[page]]; }

// Whether a value lies in the pages. The address of a value can be the end of its memory: the block of an array without room has only the
// 16 bytes before its elements. So the 8 bytes before the value decide, and not its address.
static bool is_value_in_pages(const char *value) { return is_in_pages((const char *)((uintptr_t)value - HEADER_SIZE)); }

// A search calls these functions for each value and each reference. Without the attribute, the C compiler puts them outside of its loops, because other code calls them too.
#define IN_PLACE static inline __attribute__((always_inline))

// Whether a value lies in the pages that the search covers. An older value lives in a search of an arena, and the search does not follow it.
IN_PLACE bool is_searched_value(const char *value) {
    if ((uintptr_t)value - HEADER_SIZE - (uintptr_t)memory.region < memory.covered_size) return true;
    return __builtin_expect(memory.searched_pages != NULL, 0) && is_value_in_pages(value) && memory.pages[find_page(value - HEADER_SIZE)].is_searched;
}

static RARE _Noreturn void fail_without_description(int32_t type, const char *value) {
    char message[200];
    snprintf(message, sizeof message, "the value at %p has the type %d, which has no description", (void *)value, type);
    fail(message);
}

// The description of the type of a value. The value is only for the message of a fault.
IN_PLACE const TypeDescription *find_description(char **table, int32_t type, const char *value) {
    if (type <= 0 || !table[type]) fail_without_description(type, value);
    return (const TypeDescription *)table[type];
}

// The size of a value whose type has this description, with the 8 bytes before it, rounded up to 8.
IN_PLACE int64_t compute_value_size(char **table, const char *value, const TypeDescription *description) {
    if (get_type(value) < 0) return round_size(HEADER_SIZE + 8 + *(const int64_t *)value * description->size);
    if (description->kind == DESCRIPTION_ARRAY) return HEADER_SIZE + sizeof(Array);
    if (description->kind == DESCRIPTION_TEXT) return round_size(HEADER_SIZE + sizeof(Text) + ((const Text *)value)->count + 1);
    if (description->kind == DESCRIPTION_TUPLE) return round_size(HEADER_SIZE + get_tuple_size(table, value));
    return round_size(HEADER_SIZE + description->size);
}

static int64_t get_value_size(char **table, const char *value) {
    int32_t type = get_type(value);
    return compute_value_size(table, value, find_description(table, type < 0 ? -type : type, value));
}

static bool has_bit(const uint64_t *bits, int64_t bit) { return bits[bit / 64] >> (bit % 64) & 1; }

// The first bit from `bit` on that is set in the marks, or `last`. It reads 64 bits at a time, so a walk over the marks of a page reads 1,024
// words and not 8,192 bits. `last` is the end of a page, so it ends a word too.
static int64_t find_mark(int64_t bit, int64_t last) {
    while (bit < last) {
        uint64_t bits = memory.marks[bit / 64] >> (bit % 64);
        if (bits) return bit + __builtin_ctzll(bits);
        bit = (bit / 64 + 1) * 64;
    }
    return last;
}

// The last bit up to `bit` that is set in the marks, or -1 when none is set from `first` on. `first` is the start of a page, so it starts a word too.
static int64_t find_mark_before(int64_t bit, int64_t first) {
    while (bit >= first) {
        uint64_t bits = memory.marks[bit / 64] << (63 - bit % 64);
        if (bits) return bit - __builtin_clzll(bits);
        bit = bit / 64 * 64 - 1;
    }
    return -1;
}
static int64_t get_mark_bit(const char *value) { return (int64_t)((size_t)(value - HEADER_SIZE - memory.region) / 8); }

// Marks a value, and gives whether it had no mark.
IN_PLACE bool mark_value(const char *value) {
    int64_t bit = get_mark_bit(value);
    uint64_t mask = (uint64_t)1 << (bit % 64), old = memory.marks[bit / 64];
    memory.marks[bit / 64] = old | mask;
    return !(old & mask);
}

// Marks a value while other threads mark values too, and gives whether it had no mark. Of two threads with the same value, exactly one gets `true`.
static inline bool mark_value_together(const char *value) {
    int64_t bit = get_mark_bit(value);
    uint64_t mask = (uint64_t)1 << (bit % 64);
    _Atomic uint64_t *word = (_Atomic uint64_t *)&memory.marks[bit / 64];
    return !(atomic_load_explicit(word, memory_order_relaxed) & mask) && !(atomic_fetch_or_explicit(word, mask, memory_order_relaxed) & mask);
}

static int64_t compute_search_size(int64_t live);
static void forget_copied_texts(void);
static void join_loose_blocks(Machine *run);
#include "Arena.h"

// Writes the start of each value of a new page into the marks. The marks of the last search say nothing about a new page, and `clear_marks` clears them
// after the search read the stack. A deep recursion can have a word in each frame that points into the page, so only one of them pays for this walk.
static void mark_starts(char **table, Page *entry, char *place) {
    for (char *end = place + entry->used; place < end; place += get_value_size(table, place + HEADER_SIZE)) mark_value(place + HEADER_SIZE);
    entry->has_starts = true;
}

// The value of the search whose bytes, with the 8 bytes before it, hold the byte at `byte`, or NULL. It runs before `clear_marks`.
static char *find_value(char **table, const char *byte) {
    if (!is_in_pages(byte)) return NULL;
    int64_t page = find_page(byte);
    if (memory.pages[page].state == PAGE_LARGE_REST) page = memory.pages[page].used;
    Page *entry = &memory.pages[page];
    if (memory.searched_pages && !entry->is_searched) return NULL;
    char *place = get_page_start(page);
    if (entry->state == PAGE_UNUSED || byte >= place + entry->used) return NULL;
    if (entry->state == PAGE_LARGE_FIRST) return entry->is_new || has_bit(memory.marks, get_mark_bit(place + HEADER_SIZE)) ? place + HEADER_SIZE : NULL;
    if (entry->is_new && !entry->has_starts) mark_starts(table, entry, place);
    int64_t bit = find_mark_before((byte - memory.region) / 8, page * (PAGE_SIZE / 8));
    if (bit < 0) return NULL;
    char *value = memory.region + bit * 8 + HEADER_SIZE;
    return byte < value - HEADER_SIZE + get_value_size(table, value) ? value : NULL;
}

static void add_held_value(char *value) {
    if (!value) return;
    if (memory.held_count == memory.held_room) {
        size_t size = memory.held_room * sizeof *memory.held;
        memory.held = mremap(memory.held, size, 2 * size, MREMAP_MAYMOVE);
        if (memory.held == MAP_FAILED) fail("cannot get memory");
        memory.held_room *= 2;
    }
    memory.held[memory.held_count++] = value;
    memory.pages[find_page(value - HEADER_SIZE)].is_fixed = true;
}

static void add_held_word(char **table, const char *word) {
    add_held_value(find_value(table, word));
    add_held_value(find_value(table, (const char *)((uintptr_t)word - 1)));             // a word that points exactly to the end of a value
}

// Adds words that lie `step` words from each other.
static __attribute__((noinline)) void add_held_words(char **table, const void *start, int64_t count, int64_t step) {
    for (const char *const *word = start; count > 0; count--, word += step) add_held_word(table, *word);
}

void hold_task_words(char **table, const char *const *words, int64_t count, const ScopedChange *changes, int64_t change_count) {
    add_held_words(table, words, count, 1);
    add_held_words(table, changes, change_count, sizeof(ScopedChange) / sizeof(char *));
}

// The values of a list whose conditions wait for a check. The bytes of a struct that can not change lie in the list.
void hold_touched_values(char **table, const TouchedList *list) {
    for (const TouchedValue *entry = list->newest; entry && entry->number; entry = entry->before) {
        if (entry->size) add_held_words(table, entry->value, entry->size / 8, 1);
        else add_held_word(table, entry->value);
    }
}

int64_t get_held_count(void) { return memory.held_count; }

bool is_marked(const char *value) { return has_bit(memory.marks, get_mark_bit(value)); }

// Reads each word of the stack from the frame of this function to the start of the task that runs, each held word of `hold_words`, the exception of the
// last throw, the value of each `with` that waits, the touched values, and the words of the other tasks. It runs before the marks of the last search go. Only the task that runs can
// have an address in its arenas, so a search of an arena reads no other words.
static __attribute__((noinline)) void find_held_values(char **table) {
    volatile int64_t here = 0;
    const char *stack = (const char *)((uintptr_t)&here & -(uintptr_t)8);
    const Machine *machine = get_machine(table);
    memory.held_count = 0;
    add_held_words(table, stack, (call_stack->end - stack + 7) / 8, 1);
    add_held_words(table, &machine->exception, 1, 1);
    add_held_words(table, machine->scoped_values->changes, machine->scoped_values->change_count, sizeof(ScopedChange) / sizeof(char *));
    hold_touched_values(table, &machine->touched_values->list);
    if (memory.searched_pages) {
        memory.root_count = memory.held_count;
        return;
    }
    add_held_words(table, memory.held_words, memory.held_word_count, 1);
    find_task_values(table);
    memory.root_count = memory.held_count;
    list_task_values(table);
}

// The block of an array when it lies in the pages, or NULL. The 8 bytes before the first element are always in the block.
static char *find_block(const Array *array, const TypeDescription *description) {
    return is_value_in_pages(array->elements - 8) ? get_block(array, description->size) : NULL;
}

// A thread of a search. The first one is that of the run. A long search starts more of them, the helpers, for its marks.
enum { NEXT_VALUES = 32 };              // a power of 2
enum { MOST_THREADS = 64, SHARED_VALUES = 128 };
typedef struct {
    // The marked values whose pointers the search did not follow yet, from `work_start` to `work_end`. The thread takes them from the end, and gives those at the
    // start to other threads.
    char **work;
    int64_t work_start, work_end;
    // The next values that the thread follows. The bytes of a value are mostly not in the cache of the processor, so the processor fetches the first
    // 128 bytes of each one while it waits here. The values lie one after the other, up to the place `next_place` - 1 modulo `NEXT_VALUES`, and
    // each other place is NULL.
    char *next_values[NEXT_VALUES];
    uint64_t next_place, next_count;
    // With helpers: the values that wait for their mark. The word of a mark is often in the cache of another processor, so this processor fetches it for a write meanwhile.
    char *unmarked[NEXT_VALUES];
    uint64_t unmarked_place, unmarked_count;
    // With helpers: what this thread found, the live bytes of each page and the count of the values.
    int64_t *live, live_values;
    char **table;
    pthread_t thread;
    int64_t processor_time;             // of the last shared step, in microseconds
    // With helpers: the values that another thread can take. The count is 0 while only this thread uses the place, and -1 while another one takes the values.
    _Alignas(128) _Atomic int64_t shared_count;
    char *shared[SHARED_VALUES];
} SearchThread;
static LARGE_TABLE(search_threads) SearchThread search_threads[MOST_THREADS];

// The functions with `is_alone` have two forms in the machine code: for a search on one thread, without atomic operations, and for one with helpers.

IN_PLACE void add_work(SearchThread *thread, char *value, bool is_alone) {
    if (!is_alone) {
        __builtin_prefetch(&memory.marks[get_mark_bit(value) / 64], 1);
        char **place = &thread->unmarked[thread->unmarked_place++ % NEXT_VALUES], *next = value;
        value = *place;
        *place = next;
        if (!value) {
            thread->unmarked_count++;
            return;
        }
    }
    if (is_alone ? mark_value(value) : mark_value_together(value)) thread->work[thread->work_end++] = value;
}

// Marks the values that still wait for their mark.
static void mark_waiting_values(SearchThread *thread) {
    for (; thread->unmarked_count > 0; thread->unmarked_count--) {
        char **place = &thread->unmarked[(thread->unmarked_place - thread->unmarked_count) % NEXT_VALUES];
        if (mark_value_together(*place)) thread->work[thread->work_end++] = *place;
        *place = NULL;
    }
}

// Sets a sign of a page, which only changes from false to true during the marks. So two threads can set it at the same time.
static inline void set_sign(bool *sign) { atomic_store_explicit((_Atomic bool *)sign, true, memory_order_relaxed); }

#include "ConstantValue.h"

// The page of a value whose address C has does not move. C has the address of the elements of an array, so the page of its block does not move
// either.
static void fix_pages(char *value, const TypeDescription *description) {
    set_sign(&memory.pages[find_page(value - HEADER_SIZE)].is_fixed);
    if (description->kind == DESCRIPTION_ARRAY) {
        char *block = find_block((const Array *)value, description);
        if (block) set_sign(&memory.pages[find_page(block - HEADER_SIZE)].is_fixed);
    }
}

// The copy of a test or of a call is not dumpable, so that the system writes no report of its crash, and then only root can open its pagemap. So
// it is dumpable for the open only. The open file reads the pages of this process, also after the flag goes back.
static int open_pagemap(void) {
    int was_dumpable = prctl(PR_GET_DUMPABLE);
    if (was_dumpable == 0) prctl(PR_SET_DUMPABLE, 1);
    int file = open("/proc/self/pagemap", O_RDONLY | O_CLOEXEC);
    if (was_dumpable == 0) prctl(PR_SET_DUMPABLE, 0);
    return file;
}

enum { PARTS = PAGE_SIZE / SYSTEM_PAGE, GROUP = 32, NO_FILE = -2 };

// Sets `is_zero` for each page of 4 KB of the `count` from `start` on that is the page of zeros of the kernel. The kernel maps this page where a
// process read memory that it never wrote, for example the room of a block of elements that the search follows, and `/proc/self/pagemap`
// gives it as shared. A write there gives the process a new page in each case, so it is no page of a copy. The ioctl `PAGEMAP_SCAN` names it
// from Linux 6.7 on; with an older kernel, or with older headers at the build, no page counts as the page of zeros.
static void find_zero_pages(int file, const char *start, int64_t count, bool *is_zero) {
    memset(is_zero, 0, count * sizeof *is_zero);
#ifdef PAGEMAP_SCAN
    struct page_region regions[GROUP * PARTS];
    struct pm_scan_arg scan = {.size = sizeof scan, .start = (uintptr_t)start, .end = (uintptr_t)start + count * SYSTEM_PAGE,
                               .vec = (uintptr_t)regions, .vec_len = GROUP * PARTS, .category_mask = PAGE_IS_PFNZERO,
                               .return_mask = PAGE_IS_PFNZERO};
    long found = ioctl(file, PAGEMAP_SCAN, &scan);
    for (long index = 0; index < found; index++)
        for (uint64_t page = (regions[index].start - (uintptr_t)start) / SYSTEM_PAGE; page < (regions[index].end - (uintptr_t)start) / SYSTEM_PAGE; page++)
            is_zero[page] = true;
#else
    (void)file;
    (void)start;
#endif
}

// The process makes a copy of itself now. Both processes then share all their pages, so the next search of each one reads all of them. The C library calls this before
// its `fork`. Code that asks the system directly for a copy calls it itself. Without the call, a search moves values into shared pages, which costs memory but
// changes no value.
void note_copy(void) { memory.has_new_copy = true; }

// Reads from the kernel which pages the process still shares with a copy of itself, or with the process that it is a copy of. A move would write
// into such a page, and the kernel would then make a second copy of it, so the page does not move. `/proc/self/pagemap` has 8 bytes for each page
// of 4 KB: bit 63 says that the page is in memory, and bit 56 that only this process maps it. The page of zeros of the kernel does not count. A
// large value counts as shared when one of its pages is. Without the file, each page counts as only here.
//
// Only a new copy can make a page shared that was not. So without one since the last search, it reads only the pages that were shared then, and a process without
// copies reads nothing.
static void find_shared_pages(void) {
    // A search of an arena reads only its pages, one after the other, and the next search of the common memory still reads all pages.
    const bool reads_all = memory.has_new_copy, covers_all = memory.searched_pages == NULL;
    if (covers_all) memory.has_new_copy = false;
    uint64_t entries[GROUP * PARTS];
    bool is_zero[GROUP * PARTS];
    int file = NO_FILE;
    for (int64_t place = 0, end = count_searched_pages(), count; place < end; place += count) {
        const int64_t start = get_searched_page(place);
        count = !covers_all ? 1 : end - start < GROUP ? end - start : GROUP;
        bool is_read = reads_all;
        for (int64_t page = start; page < start + count; page++) {
            is_read |= memory.pages[page].is_shared;
            memory.pages[page].is_shared = false;
            memory.pages[page].shared_parts = 0;
        }
        if (is_read && file == NO_FILE) file = open_pagemap();
        ssize_t size = count * PARTS * (ssize_t)sizeof *entries;
        if (!is_read || file < 0 || pread(file, entries, size, (off_t)((uintptr_t)get_page_start(start) / SYSTEM_PAGE * 8)) != size) continue;
        bool has_shared = false;
        for (int64_t index = 0; index < count * PARTS; index++) has_shared |= (entries[index] >> 63 & 1) && !(entries[index] >> 56 & 1);
        if (has_shared) find_zero_pages(file, get_page_start(start), count * PARTS, is_zero);
        for (int64_t index = 0; index < count; index++) {
            const int64_t page = start + index, first = memory.pages[page].state == PAGE_LARGE_REST ? memory.pages[page].used : page;
            for (int64_t part = 0; has_shared && part < PARTS; part++) {
                uint64_t entry = entries[index * PARTS + part];
                if ((entry >> 63 & 1) && !(entry >> 56 & 1) && !is_zero[index * PARTS + part]) {
                    memory.pages[page].is_shared = memory.pages[first].is_shared = true;
                    memory.pages[page].shared_parts |= 1 << part;
                }
            }
            if (memory.pages[page].is_shared) memory.pages[page].is_fixed = true;
        }
    }
    if (file >= 0) close(file);
}

// Each fixed value is alive, and its pages do not move.
static void add_fixed_values(char **table) {
    for (int64_t index = 0; index < fixed_count; index++) {
        char *value = fixed_values[index].value;
        if (!is_searched_value(value)) continue;
        add_work(&search_threads[0], value, true);
        fix_pages(value, find_description(table, get_type(value), value));
    }
}

static bool has_fields(const TypeDescription *description) {
    return description->kind == DESCRIPTION_STRUCT || description->kind == DESCRIPTION_WEAK || description->kind == DESCRIPTION_TASK;
}

// Whether the other process still has the 4 KB with the pointer at `place`. A correction of the pointer would then make a second copy of them. The
// other parts of the page belong to this process alone, for example because it wrote the pointer, and a write there takes no memory.
IN_PLACE bool is_place_shared(const char *place) {
    int64_t offset = place - memory.region;
    return memory.pages[offset / PAGE_SIZE].shared_parts >> offset % PAGE_SIZE / SYSTEM_PAGE & 1;
}

// Adds the value that the pointer at `place` names to the work. `is_shared` says if the page with the pointer has a shared part. The correction of a
// pointer in a shared part would write into it, so its value does not move.
IN_PLACE void add_followed_value(SearchThread *thread, char *value, const char *place, bool is_shared, bool is_alone) {
    if (is_shared && is_place_shared(place)) set_sign(&memory.pages[find_page(value - HEADER_SIZE)].is_fixed);
    add_work(thread, value, is_alone);
}

// Whether a weak reference keeps this value: a text that a write or the end of a block copied. The program can have the other text, and for the program the two are one.
static bool has_kept_copy(char **table, char *value) {
    const int32_t type = get_type(value);
    return type > 0 && find_description(table, type, value)->kind == DESCRIPTION_TEXT && *get_flags(value) & COPIED_BIT;
}

// A weak reference does not mark its value. Its page gets a sign, so that `empty_references` finds the reference without a list. The correction of
// a reference in a shared part would write into it, so its value does not move.
static RARE void follow_weak_reference(SearchThread *thread, char **table, const char *reference, const TypeDescription *description, bool is_shared, bool is_alone) {
    const char *place = reference + description->places[0];
    char *value = *(char *const *)place;
    if (is_searched_value(value) && has_kept_copy(table, value)) {
        add_followed_value(thread, value, place, is_shared, is_alone);
        return;
    }
    set_sign(&memory.pages[find_page(reference - HEADER_SIZE)].has_weak_reference);
    if (is_shared && is_searched_value(value) && is_place_shared(place)) set_sign(&memory.pages[find_page(value - HEADER_SIZE)].is_fixed);
}

static RARE void follow_tuple(SearchThread *thread, char **table, const char *tuple, bool is_shared, bool is_alone) {
    TuplePart part = {.tuple = (const Tuple *)tuple};
    for (char **place; (place = find_next_pointer(table, &part));)
        if (is_searched_value(*place)) add_followed_value(thread, *place, (const char *)place, is_shared, is_alone);
}

// A task that did not end lives, so the values that its stack holds live too.
static RARE void follow_task(SearchThread *thread, const Task *task, bool is_alone) {
    const TaskRecord *record = task->record;
    for (int64_t index = 0; record && index < record->held_count; index++) add_work(thread, memory.held[record->first_held + index], is_alone);
}

// Takes the value that waited for the longest time, or NULL without one.
static char *take_waiting_value(SearchThread *thread) {
    if (thread->next_count == 0) return NULL;
    char **place = &thread->next_values[(thread->next_place - thread->next_count--) % NEXT_VALUES], *value = *place;
    *place = NULL;
    return value;
}

// Takes the value that the thread follows next, or NULL when it followed all of them. While the work has values, each one takes the place of the value
// that waited for the longest time.
IN_PLACE char *take_work(SearchThread *thread, bool is_alone) {
    while (thread->work_end > (is_alone ? 0 : thread->work_start)) {
        char *next = thread->work[--thread->work_end];
        __builtin_prefetch(next - HEADER_SIZE);
        __builtin_prefetch(next - HEADER_SIZE + 64);
        char **place = &thread->next_values[thread->next_place++ % NEXT_VALUES], *value = *place;
        *place = next;
        if (value) return value;
        thread->next_count++;
    }
    return take_waiting_value(thread);
}

// With helpers, a block with more than `LONG_BLOCK` elements is work for more than one thread. The search divides its elements into halves until a part has at most
// so many. Each part has a place in this list, and the work gets twice the number of the place plus 1, which is no address of a value. The part with the most elements is
// the oldest one in the work, so another thread takes it first.
enum { LONG_BLOCK = 1024 };
typedef struct { const char *value; int64_t first, end; } LongBlock;
static struct {
    LongBlock *blocks;
    _Atomic int64_t block_count;
    _Atomic int64_t thread_count;       // of the step that runs, or INT64_MAX until all helpers started
    _Atomic int64_t idle_count;         // the threads without work
    _Atomic int64_t next_page;          // the place in the walk of the first page that no thread has corrected or corrects now
    int64_t search_threads;             // of this search, or 1 when it needs no helper
    int64_t next_threads;               // the threads that the last shared step proposes for the next one, or 0 before the first one
    int64_t searches_alone;             // the long searches on one thread since a step proposed it
    void (*step)(SearchThread *thread);
} together;

static void add_long_block(SearchThread *thread, const char *value, int64_t first, int64_t end) {
    int64_t index = atomic_fetch_add_explicit(&together.block_count, 1, memory_order_relaxed);
    together.blocks[index] = (LongBlock){value, first, end};
    thread->work[thread->work_end++] = (char *)(uintptr_t)(2 * index + 1);
}

IN_PLACE void follow_places(SearchThread *thread, const char *data, const TypeDescription *description, int64_t first, int64_t end, int64_t step, bool is_shared, bool is_alone) {
    for (int64_t element = first; element < end; element++)
        for (int64_t index = 0; index < description->place_count; index++) {
            const char *place = data + element * step + description->places[index];
            char *pointer = *(char *const *)place;
            if (is_searched_value(pointer)) add_followed_value(thread, pointer, place, is_shared, is_alone);
        }
}

// Follows each pointer of a marked value, marks each value that it reaches, and gives the size of the value.
IN_PLACE int64_t follow_marked_value(SearchThread *thread, char **table, char *value, bool is_alone) {
    int32_t type = get_type(value);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, value);
    int64_t size = compute_value_size(table, value, description);
    if (is_alone) {
        memory.pages[find_page(value - HEADER_SIZE)].live += size;
        memory.live_values++;
    } else {
        thread->live[find_page(value - HEADER_SIZE)] += size;
        thread->live_values++;
    }
    if (type > 0 && *get_flags(value) & C_ADDRESS_BIT) fix_pages(value, description);
    bool is_shared = memory.pages[find_page(value - HEADER_SIZE)].is_shared;
    const char *data = value;
    int64_t count = 0, step = 0;
    if (type < 0) {
        count = *(const int64_t *)value;
        data = value + 8;
        step = description->size;
        if (!is_alone && count > LONG_BLOCK && description->place_count > 0) {
            add_long_block(thread, value, 0, count);
            return size;
        }
    } else if (description->kind == DESCRIPTION_STRUCT) {
        count = 1;
    } else if (description->kind == DESCRIPTION_TASK) {
        count = 1;
        follow_task(thread, (const Task *)value, is_alone);
    } else if (description->kind == DESCRIPTION_WEAK) {
        follow_weak_reference(thread, table, value, description, is_shared, is_alone);
    } else if (description->kind == DESCRIPTION_ARRAY) {
        char *block = find_block((const Array *)value, description);
        if (block) add_followed_value(thread, block, (const char *)&((const Array *)value)->elements, is_shared, is_alone);
    } else if (description->kind == DESCRIPTION_TUPLE) {
        follow_tuple(thread, table, value, is_shared, is_alone);
    }
    follow_places(thread, data, description, 0, count, step, is_shared, is_alone);
    return size;
}

// Follows the values in the work on one thread, and gives the bytes of all live values until now, of which `live` are from before. It gives up, with values in the
// work, when they are more than `most_live`.
static int64_t follow_alone(char **table, int64_t live, int64_t most_live) {
    SearchThread *thread = &search_threads[0];
    for (char *value; live <= most_live && (value = take_work(thread, true));) live += follow_marked_value(thread, table, value, true);
    for (char *value; (value = take_waiting_value(thread));) thread->work[thread->work_end++] = value;
    return live;
}

// The marks with helpers.
//
// Each thread has work of its own. It gives the oldest values of its work to the others, because these lead to the most other values: 128 when it has twice as many,
// and a half of its work when a thread has none. The marks are complete when no thread has work. A thread takes the values that it gave back before it says
// so, so none stays behind.
//
// A search on one thread and one with helpers give the same memory: the marks, the live bytes and the signs of the pages do not depend on the order in which the
// threads follow the values, and the steps after the marks read only these.

static __attribute__((noinline)) void give_work(SearchThread *thread, int64_t count) {
    memcpy(thread->shared, thread->work + thread->work_start, count * sizeof *thread->shared);
    thread->work_start += count;
    atomic_store_explicit(&thread->shared_count, count, memory_order_release);
}

// Takes the values that a thread gave, also its own ones, into the empty work of `thread`, and gives whether there were some.
static bool take_shared_work(SearchThread *thread, SearchThread *owner) {
    int64_t count = atomic_load_explicit(&owner->shared_count, memory_order_relaxed);
    if (count <= 0 || !atomic_compare_exchange_strong_explicit(&owner->shared_count, &count, -1, memory_order_acquire, memory_order_relaxed)) return false;
    memcpy(thread->work, owner->shared, count * sizeof *owner->shared);
    thread->work_start = 0;
    thread->work_end = count;
    atomic_store_explicit(&owner->shared_count, 0, memory_order_release);
    return true;
}

// Waits for work of another thread, and gives `false` when no thread has work. A thread that finds some for a long time gives its processor to other work.
static bool find_shared_work(SearchThread *thread) {
    if (take_shared_work(thread, thread)) return true;
    int64_t number = thread - search_threads;
    atomic_fetch_add(&together.idle_count, 1);
    for (int64_t turn = 1;; turn++) {
        int64_t count = atomic_load(&together.thread_count);
        if (atomic_load(&together.idle_count) == count) return false;
        for (int64_t step = 1; count <= MOST_THREADS && step < count; step++) {
            SearchThread *owner = &search_threads[(number + step) % count];
            if (atomic_load_explicit(&owner->shared_count, memory_order_relaxed) <= 0) continue;
            atomic_fetch_sub(&together.idle_count, 1);
            if (take_shared_work(thread, owner)) return true;
            atomic_fetch_add(&together.idle_count, 1);
        }
        if (turn % 64 == 0) syscall(SYS_sched_yield);
        else __builtin_ia32_pause();
    }
}

// Gives a part of the work to the other threads when the last part is gone: a full place when the work has twice as much, and a half of the work when a thread waits. The
// thread itself still has the next values, so also one value of the work is enough.
static inline void offer_work(SearchThread *thread, int64_t least) {
    int64_t count = thread->work_end - thread->work_start;
    // The order of this read says that the thread that took the last part copied all of it.
    if (count < least || atomic_load_explicit(&thread->shared_count, memory_order_acquire) != 0) return;
    if (count >= 2 * SHARED_VALUES) give_work(thread, SHARED_VALUES);
    else if (atomic_load_explicit(&together.idle_count, memory_order_relaxed) > 0) give_work(thread, (count + 1) / 2);
}

static void follow_long_block(SearchThread *thread, char **table, char *entry) {
    LongBlock block = together.blocks[(uintptr_t)entry / 2];
    while (block.end - block.first > LONG_BLOCK) {
        int64_t half = block.first + (block.end - block.first) / 2;
        add_long_block(thread, block.value, half, block.end);
        block.end = half;
    }
    offer_work(thread, 1);
    const TypeDescription *description = find_description(table, -get_type(block.value), block.value);
    follow_places(thread, block.value + 8, description, block.first, block.end, description->size, memory.pages[find_page(block.value - HEADER_SIZE)].is_shared, false);
}

static void follow_together(SearchThread *thread) {
    char **table = thread->table;
    do {
        for (char *value; (value = take_work(thread, false));) {
            if ((uintptr_t)value & 1) follow_long_block(thread, table, value);
            else follow_marked_value(thread, table, value, false);
            offer_work(thread, 2);
        }
        mark_waiting_values(thread);
    } while (thread->work_end > thread->work_start || find_shared_work(thread));
}

static void *run_helper(void *thread) {
    together.step(thread);
    ((SearchThread *)thread)->processor_time = read_processor_time();
    return NULL;
}

// Proposes the threads of the next shared step. A thread of a step always has work or looks for some, so it waits only for a processor. So the processor time of all
// threads says how many processors worked for the step, and so many threads are useful. When each thread had one, the next step tries one thread more. A short step says
// nothing. Both times are in microseconds.
static void propose_threads(int64_t count, int64_t processor_time, int64_t time) {
    enum { SHORT_STEP = 1000 };
    if (time < SHORT_STEP) return;
    const int64_t processors = (2 * processor_time + time) / (2 * time);
    together.next_threads = processors >= count ? count + 1 : processors > 1 ? processors : 1;
    together.searches_alone = 0;
}

// Runs a step of a search on this thread and on helpers, which live only during the step. So a copy of the process never misses a thread, and a program that runs or
// waits has none. A helper starts with all signals blocked, so the signals of the process stay with the thread of the run: `sigprocmask` of Linux changes only the
// thread that calls it. When the system gives no thread, the step has fewer.
static void run_together(char **table, int64_t count, void (*step)(SearchThread *thread)) {
    static const size_t HELPER_STACK_SIZE = 256 << 10;
    const int64_t start = read_steady_time(), thread_start = read_processor_time();
    int64_t started = 1;
    sigset_t all, before;
    pthread_attr_t attributes;
    memset(&all, 0xff, sizeof all);
    sigprocmask(SIG_SETMASK, &all, &before);
    pthread_attr_init(&attributes);
    pthread_attr_setstacksize(&attributes, HELPER_STACK_SIZE);
    together.step = step;
    atomic_store(&together.idle_count, 0);
    atomic_store(&together.thread_count, INT64_MAX);
    search_threads[0].table = table;
    for (; started < count; started++) {
        search_threads[started].table = table;
        if (pthread_create(&search_threads[started].thread, &attributes, run_helper, &search_threads[started]) != 0) break;
    }
    atomic_store(&together.thread_count, started);
    step(&search_threads[0]);
    int64_t processor_time = read_processor_time() - thread_start;
    for (int64_t number = 1; number < started; number++) {
        pthread_join(search_threads[number].thread, NULL);
        processor_time += search_threads[number].processor_time;
    }
    propose_threads(started, processor_time, (read_steady_time() - start) / 1000);
    pthread_attr_destroy(&attributes);
    sigprocmask(SIG_SETMASK, &before, NULL);
}

// Follows the values in the work of the first thread with helpers. Without memory for their lists, it does nothing.
static void follow_with_helpers(char **table, int64_t count) {
    // A page has at most 4,096 values. A part of a long block has more than a half of `LONG_BLOCK` elements of 8 bytes or more, and each part has one place.
    const size_t work_size = memory.page_count * (PAGE_SIZE / 16) * sizeof(char *), live_size = memory.page_count * sizeof(int64_t);
    const size_t block_size = memory.page_count * (PAGE_SIZE / (LONG_BLOCK * 4) + 1) * sizeof(LongBlock), size = block_size + count * (live_size + work_size);
    char *lists = mmap(NULL, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS | MAP_NORESERVE, -1, 0);
    if (lists == MAP_FAILED) return;
    together.blocks = (LongBlock *)lists;
    atomic_store(&together.block_count, 0);
    for (int64_t number = 0; number < count; number++) {
        SearchThread *thread = &search_threads[number];
        thread->live = (int64_t *)(lists + block_size + number * (live_size + work_size));
        thread->live_values = 0;
        if (number > 0) thread->work = (char **)((char *)thread->live + live_size);
    }
    run_together(table, count, follow_together);
    search_threads[0].work_start = search_threads[0].work_end = 0;
    for (int64_t number = 0; number < count; number++) {
        memory.live_values += search_threads[number].live_values;
        for (int64_t page = 0; page < memory.page_count; page++) memory.pages[page].live += search_threads[number].live[page];
    }
    munmap(lists, size);
}

// The most threads of a long search: the number of the setting, or else at most 8 and at most as many as the process has processors. It asks the system without
// the functions of the C library for it, because the start of each executable would look for each of them.
static int64_t find_most_threads(void) {
    if (memory.thread_count > 0) return memory.thread_count;
    enum { USUAL_THREADS = 8 };
    uint64_t processors[128];           // one bit for each of 8,192 processors
    const long size = syscall(SYS_sched_getaffinity, 0, sizeof processors, processors);
    int64_t count = 0;
    for (long index = 0; index < size / 8; index++)
        for (uint64_t rest = processors[index]; rest != 0; rest &= rest - 1) count++;
    return count < 1 ? 1 : count > USUAL_THREADS ? USUAL_THREADS : count;
}

// The threads of a long search. No file of the system says how many processors are free for this process: other processes can have the same ones, and a group of
// processes can have a limit of its processor time. So the last shared step says it. A search on one thread says nothing, so after some of them, one search tries a
// helper. A search of the tests always has the number of its setting.
static int64_t find_thread_count(void) {
    enum { SEARCHES_BEFORE_TRIAL = 8 };
    const int64_t most = find_most_threads();
    if (memory.alone_size == 0 || together.next_threads == 0 || together.next_threads > most) return most;
    if (together.next_threads > 1 || most == 1) return together.next_threads;
    return together.searches_alone++ < SEARCHES_BEFORE_TRIAL ? 1 : 2;
}

// Follows each pointer of each value in the work, and marks each value that it reaches. It gives up, with values in the work, when more than `most_live`
// bytes live. A search with few live values ends on one thread before a helper could start.
static void follow_values(char **table, int64_t most_live) {
    int error = errno;                  // a search can come between a call of C and the read of its error number
    int64_t live = follow_alone(table, 0, most_live < memory.alone_size ? most_live : memory.alone_size);
    together.search_threads = 1;
    if (search_threads[0].work_end == 0 || live > most_live) return;
    together.search_threads = find_thread_count();
    if (together.search_threads > 1) follow_with_helpers(table, together.search_threads);
    follow_alone(table, live, most_live);
    errno = error;
}

// The value `nothing` for a weak reference that a search makes empty. It lies outside of the pages, as the constant of the code does, and the search
// writes the number of its type, which stands in the description of `WeakRef`.
static struct { _Alignas(8) int64_t type; char data[8]; } empty_value;
static bool has_emptied_reference;      // a search of the last run made a weak reference empty

bool was_reference_emptied(void) { return has_emptied_reference; }

static void empty_reference(char *reference, const TypeDescription *description) {
    char **place = (char **)(reference + description->places[0]);
    if (!is_searched_value(*place) || has_bit(memory.marks, get_mark_bit(*place))) return;
    const JuliaPart *part = find_julia_part(description);
    empty_value.type = part->fields[2 * part->count];
    *place = empty_value.data;
    has_emptied_reference = true;
}

// Puts `nothing` into each marked weak reference whose value has no mark, because this value goes. It runs before `free_pages`, which clears marks.
static void empty_references(char **table) {
    for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
        const int64_t page = get_searched_page(index);
        if (!memory.pages[page].has_weak_reference) continue;
        for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last)) {
            char *value = memory.region + bit * 8 + HEADER_SIZE;
            int32_t type = get_type(value);
            const TypeDescription *description = type < 0 ? NULL : find_description(table, type, value);
            if (description && description->kind == DESCRIPTION_WEAK) empty_reference(value, description);
        }
    }
}

// Frees each page of the search without a marked value, and gives the bytes of the marked values.
static int64_t free_pages(void) {
    int64_t live = 0, first_free = -1, last_used = -1;
    for (int64_t index = 0, end = count_searched_pages(), count; index < end; index += count) {
        const int64_t page = get_searched_page(index);
        const Page *entry = &memory.pages[page];
        count = entry->state == PAGE_LARGE_FIRST ? (entry->used + PAGE_SIZE - 1) / PAGE_SIZE : 1;
        if (entry->state != PAGE_UNUSED && entry->live > 0) {
            live += entry->live;
            last_used = page + count - 1;
            for (int64_t used = page; used < page + count; used++) memory.pages[used].is_new = false;
        } else {
            for (int64_t freed = page; freed < page + count; freed++)
                if (memory.pages[freed].state != PAGE_UNUSED) free_page(freed);
            if (first_free < 0 || page < first_free) first_free = page;
        }
    }
    if (memory.searched_pages) {
        if (first_free >= 0 && first_free < memory.free_page) memory.free_page = first_free;
        return live;
    }
    memory.page_count = last_used + 1;
    memory.free_page = first_free < 0 || first_free > memory.page_count ? memory.page_count : first_free;
    return live;
}

static int64_t find_free_pages(int64_t count);

static bool is_in_row(int64_t page) { return page >= memory.row_first && page < memory.row_first + memory.row_count; }

// Gives the next free page for moved values, which is not in the row that the last search empties, or the number of the pages of the region.
static int64_t find_target_page(void) {
    while (memory.free_page < memory.page_room && (memory.pages[memory.free_page].state != PAGE_UNUSED || is_in_row(memory.free_page))) memory.free_page++;
    return memory.free_page;
}

// The free bytes that a search uses up when it empties this page: its values go into other pages, and a free page of the row can not take values.
static int64_t get_row_cost(int64_t page) { return memory.pages[page].state == PAGE_UNUSED ? PAGE_SIZE : memory.pages[page].live; }

// Chooses the row of `row_count` pages that the last search empties, and gives whether there is one: the row with the lowest cost. A row has no large value and no
// page that can not move, and its cost is not more than all free pages have. Without a choice, no value moves, also when the frees made such a row.
static bool choose_row(void) {
    if (find_free_pages(memory.row_count) >= 0) return false;
    int64_t free_count = 0, start = 0, cost = 0, least = INT64_MAX;
    for (int64_t page = 0; page < memory.page_room; page++) {
        const Page *entry = &memory.pages[page];
        free_count += entry->state == PAGE_UNUSED;
        if (entry->state != PAGE_UNUSED && (entry->state != PAGE_SMALL || entry->is_fixed)) {
            start = page + 1;
            cost = 0;
            continue;
        }
        cost += get_row_cost(page);
        if (page - start == memory.row_count) cost -= get_row_cost(start++);
        if (page - start + 1 < memory.row_count || cost >= least) continue;
        least = cost;
        memory.row_first = start;
    }
    return least <= free_count * PAGE_SIZE;
}

static void close_moved_room(MemoryRecord *record) {
    if (record->moved_next) memory.pages[record->moved_page].used = record->moved_next - get_page_start(record->moved_page);
    record->moved_next = record->moved_end = NULL;
}

// Gives memory for a moved value of a memory. The caller knows that a free page is left when the room has no space.
static char *allocate_moved(MemoryRecord *record, int64_t size) {
    if (!record->moved_next || size > record->moved_end - record->moved_next) {
        close_moved_room(record);
        int64_t page = find_target_page();
        if (memory.pages[page].is_dirty) memset(get_page_start(page), 0, PAGE_SIZE);
        if (memory.searched_pages && !memory.pages[page].is_searched) memory.searched_pages[memory.searched_count++] = (int32_t)page;
        memory.pages[page] = (Page){.state = PAGE_SMALL, .is_dirty = true, .is_target = true, .is_searched = memory.searched_pages != NULL};
        if (memory.record_count > 0) memory.page_memories[page] = (uint16_t)(record - memory_records);
        if (page >= memory.page_count) memory.page_count = page + 1;
        if (memory.page_count > memory.dirty_count) memory.dirty_count = memory.page_count;
        record->moved_page = page;
        record->moved_next = get_page_start(page);
        record->moved_end = record->moved_next + PAGE_SIZE;
    }
    char *place = record->moved_next;
    record->moved_next += size;
    return place;
}

// Copies a marked value into the page of the moved values of its memory, and writes its new address into the 8 bytes before it.
static void move_value(char **table, MemoryRecord *record, char *value) {
    int64_t size = get_value_size(table, value);
    char *moved = allocate_moved(record, size) + HEADER_SIZE;
    memcpy(moved - HEADER_SIZE, value - HEADER_SIZE, size);
    *(char **)(value - HEADER_SIZE) = moved;
    mark_value(moved);
    memory.pages[record->moved_page].live += size;
}

// Moves the values of each nearly empty page that no word of the stack points into, and gives whether a value moved. A page moves only
// when its values fit into the room and one free page. The last search before a run stops moves the values of each page of its row, and no others.
static bool empty_pages(char **table) {
    bool has_moved = false;
    if (memory.row_count > 0 && !choose_row()) return false;
    for (int64_t index = 0; index < count_searched_pages(); index++) {
        const int64_t page = get_searched_page(index);
        Page *entry = &memory.pages[page];
        if (entry->state != PAGE_SMALL || entry->is_fixed || entry->is_target || entry->live == 0) continue;
        if (memory.row_count > 0 ? !is_in_row(page) : entry->live >= memory.move_below) continue;
        MemoryRecord *record = get_memory_record(page);
        if (entry->live > record->moved_end - record->moved_next && find_target_page() == memory.page_room) break;
        for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last))
            move_value(table, record, memory.region + bit * 8 + HEADER_SIZE);
        entry->is_emptied = true;
        has_moved = true;
    }
    for (int64_t number = 0; number <= memory.record_count; number++) close_moved_room(&memory_records[number]);
    return has_moved;
}

// The new address of a value that moved, or the same address.
static inline char *get_moved(char *pointer) {
    if (!is_value_in_pages(pointer) || !memory.pages[find_page(pointer - HEADER_SIZE)].is_emptied) return pointer;
    return *(char **)(pointer - HEADER_SIZE);
}

// A write only where a pointer changes keeps a page that a copy of the process shares equal.
static inline void correct_pointer(char **place) {
    char *moved = get_moved(*place);
    if (moved != *place) *place = moved;
}

static RARE void correct_tuple(char **table, const char *tuple) {
    TuplePart part = {.tuple = (const Tuple *)tuple};
    for (char **place; (place = find_next_pointer(table, &part));) correct_pointer(place);
}

static inline void correct_places(char *data, const TypeDescription *description) {
    for (int64_t index = 0; index < description->place_count; index++) correct_pointer((char **)(data + description->places[index]));
}

// Corrects each pointer of a marked value to a value that moved.
static void correct_value(char **table, char *value) {
    int32_t type = get_type(value);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, value);
    if (type < 0) {
        const int64_t count = *(const int64_t *)value;
        for (int64_t element = 0; element < count; element++) correct_places(value + 8 + element * description->size, description);
    } else if (has_fields(description)) {
        correct_places(value, description);
    } else if (description->kind == DESCRIPTION_ARRAY) {
        // The old block keeps its contents until its page is free, so the number of the dropped elements is still there.
        Array *array = (Array *)value;
        char *block = find_block(array, description), *moved = block ? get_moved(block) : NULL;
        if (moved != block) array->elements = moved + (array->elements - block);
    } else if (description->kind == DESCRIPTION_TUPLE) {
        correct_tuple(table, value);
    }
}

// The first element of a block with elements of `size` bytes that starts at an address or behind it. `elements` is the address of the first one.
static int64_t find_element(const char *elements, int64_t size, const char *address) { return address <= elements ? 0 : (address - elements + size - 1) / size; }

// Corrects the pointers of a page of a large value. Each page of a block has the elements that start in it, so more than one thread can correct a large block. Another large
// value is work of its first page.
static void correct_large_page(char **table, int64_t page) {
    const Page *entry = &memory.pages[page];
    char *value = get_page_start(entry->state == PAGE_LARGE_FIRST ? page : entry->used) + HEADER_SIZE;
    int32_t type = get_type(value);
    if (type > 0) {
        if (entry->state == PAGE_LARGE_FIRST) correct_value(table, value);
        return;
    }
    const TypeDescription *description = find_description(table, -type, value);
    if (description->place_count == 0) return;
    int64_t end = find_element(value + 8, description->size, get_page_start(page + 1)), count = *(const int64_t *)value;
    if (end > count) end = count;
    for (int64_t element = find_element(value + 8, description->size, get_page_start(page)); element < end; element++) correct_places(value + 8 + element * description->size, description);
}

// Corrects the pages from the place `first` of the walk up to the place `end`.
static void correct_pages(char **table, int64_t first, int64_t end) {
    for (int64_t index = first; index < end; index++) {
        const int64_t page = get_searched_page(index);
        const Page *entry = &memory.pages[page];
        if (entry->state == PAGE_LARGE_FIRST || entry->state == PAGE_LARGE_REST) {
            correct_large_page(table, page);
        } else if (entry->state == PAGE_SMALL && !entry->is_emptied) {
            for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last))
                correct_value(table, memory.region + bit * 8 + HEADER_SIZE);
        }
    }
}

// Each thread takes the next pages from one counter. A pointer lies in exactly one page, so no two threads write the same place, and the moves are complete, so nobody
// writes the new addresses that they read.
static void correct_together(SearchThread *thread) {
    enum { GROUP_PAGES = 16 };
    const int64_t count = count_searched_pages();
    for (int64_t first; (first = atomic_fetch_add_explicit(&together.next_page, GROUP_PAGES, memory_order_relaxed)) < count;)
        correct_pages(thread->table, first, first + GROUP_PAGES < count ? first + GROUP_PAGES : count);
}

// Corrects the pointers to the values that moved, with helpers when the marks had some and these got processors.
static void correct_pointers(char **table) {
    int64_t count = together.search_threads;
    if (count > together.next_threads && together.next_threads > 0 && memory.alone_size > 0) count = together.next_threads;
    if (count < 2) return correct_pages(table, 0, count_searched_pages());
    atomic_store(&together.next_page, 0);
    run_together(table, count, correct_together);
}

// The part of a limit of the common memory that `delay_searches` gave to this process.
static int64_t compute_delay_part(int64_t size) { return memory.is_delayed ? size / 100 * memory.delay_percent : size; }

// The bytes after which the next search starts outside of the tests, when the values that live after a search have `live` bytes. A search costs time for the
// values that live, so with `SEARCH_FACTOR` times as many bytes between two searches, the searches stay a small part of the run. A run with few live
// values then uses the same pages again and again. A quarter of a small region is the largest size, so that a move finds free pages. A run in which
// more lives than this takes as many bytes as live, or the part of them that `delay_searches` gave.
static int64_t compute_search_size(int64_t live) {
    int64_t size = live > LARGEST_SEARCH_SIZE / SEARCH_FACTOR ? LARGEST_SEARCH_SIZE : live * SEARCH_FACTOR;
    if (size < SMALLEST_SEARCH_SIZE) size = SMALLEST_SEARCH_SIZE;
    if (size > (int64_t)memory.size / 4) size = (int64_t)memory.size / 4;
    const int64_t part = compute_delay_part(live);
    return size > part ? size : part;
}

// Reads the start of a small file of the system as a text. Without the file, the text is empty. A search can come between a call of C and the read of its
// error number, so this number stays.
static void read_system_file(const char *path, char *text, size_t room) {
    int error = errno, file = open(path, O_RDONLY | O_CLOEXEC);
    ssize_t size = file < 0 ? 0 : read(file, text, room - 1);
    if (file >= 0) close(file);
    text[size > 0 ? size : 0] = '\0';
    errno = error;
}

// The number after a name in the text of a file of the system, or 0 without the name.
static int64_t find_count(const char *text, const char *name) {
    const char *place = strstr(text, name);
    if (place == NULL) return 0;
    place += strlen(name);
    return read_count(place + strspn(place, " "));
}

// The bytes of memory that this process can still take: the free memory of the machine, with the memory of files that the system can take back, or less when
// the control group of the process, or a group above it, has a limit. 0 when the system does not say it.
static int64_t read_free_memory(void) {
    char text[4096], groups[4200], path[4300];
    read_system_file("/proc/meminfo", text, sizeof text);
    int64_t free = find_count(text, "MemAvailable:") * 1024;
    read_system_file("/proc/self/cgroup", groups, sizeof groups);
    const char *group = strstr(groups, "0::/");
    if (group == NULL) return free;
    group += strlen("0::");
    for (int length = strcspn(group, "\n"); length >= 0; length--) {
        if (length > 0 && group[length] != '/' && group[length] != '\n') continue;
        snprintf(path, sizeof path, "/sys/fs/cgroup%.*s/memory.max", length, group);
        read_system_file(path, text, sizeof text);
        if (*text < '0' || *text > '9') continue;       // `max`, or no file
        int64_t rest = read_count(text);
        snprintf(path, sizeof path, "/sys/fs/cgroup%.*s/memory.current", length, group);
        read_system_file(path, text, sizeof text);
        rest -= read_count(text);
        snprintf(path, sizeof path, "/sys/fs/cgroup%.*s/memory.stat", length, group);
        read_system_file(path, text, sizeof text);
        rest += find_count(text, "\ninactive_file ") + find_count(text, "\nactive_file ");
        if (rest < free) free = rest > 0 ? rest : 0;
    }
    return free;
}

// How many processes the system ended in the control group of this process because its memory was full, or because that of a group above it was. A process
// that such an end hits gets no word of it, so another process of the group compares two counts. 0 when the system does not say it.
int64_t count_memory_kills(void) {
    char text[4096], groups[4200], path[4300];
    read_system_file("/proc/self/cgroup", groups, sizeof groups);
    const char *group = strstr(groups, "0::/");
    if (group == NULL) return 0;
    group += strlen("0::");
    snprintf(path, sizeof path, "/sys/fs/cgroup%.*s/memory.events", (int)strcspn(group, "\n"), group);
    read_system_file(path, text, sizeof text);
    return find_count(text, "\noom_kill ");
}

static bool has_delay_reserve(void) { return memory.is_delayed && memory.read_free_memory() >= memory.delay_reserve; }

// The most bytes that a run takes before a search that waits: the part of `LARGEST_DELAY`, or of a quarter of a smaller region.
static int64_t get_last_delay(void) { return compute_delay_part((int64_t)memory.size / 4 < LARGEST_DELAY ? (int64_t)memory.size / 4 : LARGEST_DELAY); }

// Whether a search that is due waits, in a process that `delay_searches` prepared. It waits for `LARGEST_SEARCH_SIZE` more bytes, and then the free memory
// decides again, because other processes take memory at the same time.
static bool delay_search(void) {
    int64_t last = get_last_delay();
    if (memory.given_limit || memory.limit >= last || memory.since >= last || !has_delay_reserve()) return false;
    if (!memory.kept_limit) memory.kept_limit = memory.limit;
    memory.limit = memory.since + LARGEST_SEARCH_SIZE < last ? memory.since + LARGEST_SEARCH_SIZE : last;
    return true;
}

// For a process that ends soon, whose memory then goes back to the system: from now on, a search that is due waits until the run took the bytes of
// `get_last_delay`, as long as the process can still take `reserve` bytes of memory. The pages that a search frees stay for the run until then. `percent`
// is the part of the largest delay and of the bytes that live: with fewer percent, the process has less memory and more searches. Only this function and
// `watch_free_memory` name `read_free_memory`, so the run process of an executable does not have it.
void delay_searches(int64_t reserve, int64_t percent) {
    memory.is_delayed = true;
    memory.delay_reserve = reserve;
    memory.delay_percent = percent;
    memory.read_free_memory = read_free_memory;
}

// From now on, the runs of this process use the pages of the region behind the first `size` bytes only while the system has `reserve` bytes more than they need.
void watch_free_memory(int64_t size, int64_t reserve) {
    memory.watched_page = size / PAGE_SIZE;
    memory.watch_reserve = reserve;
    memory.read_free_memory = read_free_memory;
}

// Whether the system has the memory for `count` pages from `first` on, in a process that `watch_free_memory` prepared. The run reads the free memory again after
// `LARGEST_SEARCH_SIZE` more bytes, because other processes take memory at the same time. A page that the run wrote before needs no new memory.
static bool has_system_memory(int64_t first, int64_t count) {
    if (first + count <= memory.watched_page) return true;
    int64_t size = 0;
    for (int64_t page = first; page < first + count; page++) size += memory.pages[page].is_dirty ? 0 : PAGE_SIZE;
    if (size > memory.watched_room) {
        if (memory.read_free_memory() < size + memory.watch_reserve) return false;
        memory.watched_room = size + LARGEST_SEARCH_SIZE;
    }
    memory.watched_room -= size;
    return true;
}

// The searches start at their usual limits again.
void end_search_delay(void) {
    memory.is_delayed = false;
    if (memory.kept_limit) memory.limit = memory.kept_limit;
    memory.kept_limit = 0;
}

// The most bytes that can live at a search which starts at the limit, before the search gives up. Only the first search of a run can give up: it comes
// early, for the runs that go on with the smallest size. In a run with more live values, it would cost much and give almost nothing back. After a search of an
// arena, no search gives up: the marks say then where the values of the older pages start, and a search that gives up loses them.
static int64_t get_most_live(void) {
    bool is_early = !memory.is_searched && !memory.given_limit && memory.limit < compute_search_size(LARGEST_SEARCH_SIZE / SEARCH_FACTOR);
    return is_early ? memory.limit / SEARCH_FACTOR : INT64_MAX;
}

// Gives the system back each free page that the run wrote, beyond the `room` bytes that the run can take until the next search. These stay,
// because a clear costs less than a new page from the system.
static void give_back_pages(int64_t room) {
    int64_t kept = room / PAGE_SIZE, written = 0, first = -1;
    for (int64_t page = 0; page <= memory.dirty_count; page++) {
        bool is_given = page < memory.dirty_count && memory.pages[page].state == PAGE_UNUSED && memory.pages[page].is_dirty && written++ >= kept;
        if (is_given && first < 0) first = page;
        if (!is_given && first >= 0) {
            madvise(get_page_start(first), (page - first) * PAGE_SIZE, MADV_DONTNEED);
            for (int64_t given = first; given < page; given++) memory.pages[given].is_dirty = false;
            first = -1;
        }
    }
    while (memory.dirty_count > 0 && !memory.pages[memory.dirty_count - 1].is_dirty) memory.dirty_count--;
}

// Clears the marks of each page in use. The marks of a free page are clear, because `free_pages` clears them when it frees the page. A copy of the
// process shares the marks with it, and a write into them gives the copy memory of its own, so the search writes only where a mark can be.
static void clear_marks(void) {
    for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
        const int64_t page = get_searched_page(index);
        if (memory.pages[page].state != PAGE_UNUSED) memset(&memory.marks[page * (PAGE_SIZE / 512)], 0, PAGE_SIZE / 64);
        memory.pages[page].has_starts = false;
    }
}

// Marks each value that the run can reach. The pages of the held values and the shared pages have their signs already.
static void mark_values(char **table, int64_t most_live) {
    memory.live_values = search_threads[0].work_end = 0;
    for (int64_t index = 0; index < memory.root_count; index++) add_work(&search_threads[0], memory.held[index], true);
    add_fixed_values(table);
    follow_values(table, most_live);
}

// With the setting `GIULIA_CHECK_MEMORY`, marks the values again on one thread after a search with helpers, and compares.
static void check_marks(char **table) {
    if (!memory.is_checked || memory.thread_count < 2) return;
    const size_t mark_size = memory.page_count * (PAGE_SIZE / 64), page_size = memory.page_count * sizeof *memory.pages;
    const int64_t live_values = memory.live_values, alone_size = memory.alone_size, search_threads = together.search_threads;
    char *kept = calloc(1, mark_size + page_size + 1);
    if (!kept) fail("cannot get memory");
    memcpy(kept, memory.marks, mark_size);
    memcpy(kept + mark_size, memory.pages, page_size);
    clear_marks();
    for (int64_t index = 0; index < count_searched_pages(); index++) memory.pages[get_searched_page(index)].live = 0;
    memory.alone_size = INT64_MAX;
    mark_values(table, INT64_MAX);
    memory.alone_size = alone_size;
    together.search_threads = search_threads;       // the corrections use the same threads
    if (live_values != memory.live_values || memcmp(kept, memory.marks, mark_size) || memcmp(kept + mark_size, memory.pages, page_size))
        fail("a search with helpers has other marks than one without them");
    free(kept);
}

// Marks each value that the run can reach, empties the weak references to the others, frees each page without a marked value, moves the values of
// the nearly empty pages, and frees these pages too. The registers that a caller keeps lie on the stack then, where `find_held_values` reads them.
// When more than `most_live` bytes live, it changes no value and no page, the next search starts when the run took the largest size, and the result
// is false. With the number of an arena, it does so only in this arena and in those inside it.
static __attribute__((noinline)) bool search_pages(char **table, int64_t arena, int64_t most_live) {
    __builtin_unwind_init();
    Machine *run = get_machine(table);
    const int64_t kept_limit = memory.limit;
    memory.limit = 0;
    last_walk = (TuplePart){0};
    forget_copied_texts();
    if (arena == COMMON_MEMORY) join_loose_blocks(run);
    start_searched_memories(run, arena);
    if (arena == COMMON_MEMORY) free_ended_pages();
    else list_arena_pages(run, arena);
    memory.covered_size = memory.searched_pages ? 0 : memory.page_count * PAGE_SIZE;
    find_held_values(table);
    clear_marks();
    for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
        Page *entry = &memory.pages[get_searched_page(index)];
        entry->live = 0;
        entry->has_weak_reference = false;
    }
    find_shared_pages();
    mark_values(table, most_live);
    if (search_threads[0].work_end > 0) {
        clear_marks();                              // outside of a search, a new page has no marks
        for (int64_t page = 0; page < memory.page_count; page++) memory.pages[page].is_fixed = false;
        memory.limit = compute_search_size(LARGEST_SEARCH_SIZE / SEARCH_FACTOR);
        return false;
    }
    check_marks(table);
    memory.is_searched = true;
    if (arena == COMMON_MEMORY) free_lost_tasks(table);
    empty_references(table);
    free_pages();
    if (empty_pages(table)) {
        correct_pointers(table);
        for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
            Page *entry = &memory.pages[get_searched_page(index)];
            if (entry->is_emptied) entry->live = 0;
        }
    }
    int64_t live = free_pages();
    for (int64_t index = 0, count = count_searched_pages(); index < count; index++) {
        Page *entry = &memory.pages[get_searched_page(index)];
        entry->is_fixed = entry->is_target = entry->is_searched = false;
    }
    live -= link_pages(run, arena);
    if (arena != COMMON_MEMORY) {
        memory.searched_pages = NULL;
        memory.limit = kept_limit;
        if (memory.values_between_searches) memory.since = 0;
        return true;
    }
    const int64_t size = memory.given_limit ? memory.given_limit : compute_search_size(live), last = get_last_delay();
    give_back_pages(size < last && has_delay_reserve() ? last : size);
    memory.since = memory.kept_limit = 0;
    memory.live_size = live;
    if (memory.values_between_searches) memory.limit = memory.live_values > memory.values_between_searches ? memory.live_values : memory.values_between_searches;
    else memory.limit = size;
    return true;
}

bool is_searching(void) { return memory.limit == 0; }

// Clears 16 KB of the stack below the caller.
static __attribute__((noinline)) void clear_stack(void) {
    char area[16 << 10];
    explicit_bzero(area, sizeof area);
}

// What comes after a search, while its marks are still there. It has a frame of its own, because each word more in the frame of `search_from` could keep a dead value alive.
static __attribute__((noinline)) void note_search(char **table, int64_t arena, bool is_done) {
    if (is_done && arena == COMMON_MEMORY && follow_search) follow_search(table);
    if (!memory.report_path) return;
    const int64_t time = read_steady_time() - memory.search_start;
    memory.search_count += is_done;
    if (time > memory.longest_search) memory.longest_search = time;
    if (is_done && together.search_threads > memory.most_threads) memory.most_threads = together.search_threads;
}

// The frames of the search lie where a function that returned had its frames. The stack below is clear first, so that an old address there does not
// keep a dead value alive. The frame of this function lies above the clear part, so it holds only words that the function writes as a whole: an old address in a byte, in a struct that
// nothing filled, or in a word that only aligns the frame would keep a dead value alive. So the arguments have 64 bits each, and the frame has the room of these three and nothing else.
static __attribute__((noinline)) void search_from(char **table, int64_t arena, int64_t most_live) {
    if (memory.report_path) memory.search_start = read_steady_time();
    clear_stack();
    const bool is_done = search_pages(table, arena, most_live);
    if (memory.report_path || follow_search) note_search(table, arena, is_done);
}

// A search of all memories.
static void search_memory(char **table, int64_t most_live) { search_from(table, COMMON_MEMORY, most_live); }

// With the setting `GIULIA_SEARCH_REPORT`, adds a line about the searches of this process to the file that the setting names:
//
//   searches 14 longest_ns 1873201 threads 8
//
// A program that ran a block of `run_in_arena` also has the number of these blocks, how many of their arenas joined, and the bytes of these arenas:
//
//   searches 0 longest_ns 0 threads 0 blocks 1000 joins 2 joined_bytes 131072
//
// It is a function for `atexit`, so it changes no exit code. A program that starts another executable gives it the setting, and each one adds its
// own line.
void report_searches(void) {
    if (!memory.report_path) return;
    FILE *file = fopen(memory.report_path, "a");
    if (file) fprintf(file, "searches %" PRId64 " longest_ns %" PRId64 " threads %" PRId64, memory.search_count, memory.longest_search, memory.most_threads);
    if (file && memory.block_count > 0) fprintf(file, " blocks %" PRId64 " joins %" PRId64 " joined_bytes %" PRId64, memory.block_count, memory.join_count, memory.joined_size);
    if (file) fputc('\n', file);
    if (!file || fclose(file) != 0) fprintf(stderr, "cannot write the report about the searches to %s\n", memory.report_path);
}

// A `ccall` gives C the address of a text or of the elements of an array. The bit goes only into the memory of the run: a constant text lies in
// the block of the code, which does not change, and never moves. A traced run has its own function, because it has two regions.
static void note_c_address(char **table, char *value) {
    const Machine *run = get_machine(table);
    if (has_pages(run) ? is_value_in_pages(value) : value >= run->region && value < run->next) set_c_address_bit(value);
}

// `GC.gc()`: a search now, in a run with pages. In a region nothing becomes free during a run.
static void search_on_request(char **table) {
    check_memory_change(table, "GC.gc");
    if (has_pages(get_machine(table))) search_memory(table, INT64_MAX);
}

volatile bool is_time_over, is_end_asked, is_writing;

// The first value of `checks_left` in a run.
static int64_t get_first_checks(void) { return memory.checks_between_searches ? memory.checks_between_searches - 1 : CHECKS_WITHOUT_STOP; }

// A check of the code calls this when `checks_left` goes below 0. With the setting `GIULIA_SEARCH_EACH_CHECKS`, a search starts at each n-th check
// of a run with pages, or after as many checks as values were alive after the last search when this is more. The code keeps its values on the
// stack or in the registers that the search reads, as at a call of `allocate`.
static void open_arena_again(Machine *run);
static void arrive_at_check(char **table) {
    Machine *run = get_machine(table);
    if (has_pages(run) && memory.checks_between_searches) {
        search_from(table, choose_tried_arena(run), INT64_MAX);
        run->checks_left = (memory.live_values > memory.checks_between_searches ? memory.live_values : memory.checks_between_searches) - 1;
    } else {
        run->checks_left = CHECKS_WITHOUT_STOP;
    }
    if (is_time_over) end_at_time_limit();
    if (is_end_asked) end_at_asked_signal();
    if (is_stop_asked) stop_at_check(table);
    if (call_code_hook) call_code_hook(table);
    open_arena_again(run);
}

// Lets the next check of the code call `arrive_at_check`. The handler of a signal calls this. The code of a check reads the word, counts it down and writes it,
// so a signal between the read and the write is lost. So the signal comes again until the check arrived.
void ask_for_check(void) { machine.checks_left = 0; }

void ask_for_stop(void) {
    is_stop_asked = true;
    ask_for_check();
}

// Whether the last run ended with the exception of a stop, or ended before the stop arrived.
bool has_stop_ended_run(void) {
    static const char print[] = "InterruptException()";
    return is_stop_asked || (fault.kind == FAULT_THROWN && fault.size == sizeof print - 1 && memcmp(fault.text, print, sizeof print - 1) == 0);
}

// The first of `count` free pages in a row, or -1.
static int64_t find_free_pages(int64_t count) {
    int64_t first = memory.free_page;
    for (int64_t page = memory.free_page; page < memory.page_room; page++) {
        if (memory.pages[page].state != PAGE_UNUSED) {
            first = page + 1;
        } else if (page - first + 1 == count) {
            if (count == 1) memory.free_page = page + 1;
            return first;
        }
    }
    return -1;
}

// Starts a search when the common memory or the open arenas took enough bytes since their last one. In a `make_beside` with loose values, it waits until the end of the block, or until the
// block took so much that the arenas around it join.
static void search_when_due(char **table) {
    if (memory.values_between_searches) return;
    Machine *run = get_machine(table);
    if (run->blocks) {
        const Block *loose = find_loose_block(run);
        if (loose && memory.taken - loose->taken >= LEAST_ARENA_SIZE) join_loose_blocks(run);
        else if (loose && loose->memory == memory.current) return;
        if (memory.current != COMMON_MEMORY) {
            const uint16_t arena = find_due_arena(run);
            if (arena != COMMON_MEMORY) search_from(table, arena, INT64_MAX);
            if (find_loose_block(run)) return;
        }
    }
    if (memory.since >= memory.limit && !delay_search()) search_memory(table, get_most_live());
}

// The first of `count` free pages in a row for new values, or -1. `has_memory` gets whether the system has the memory for them.
static int64_t find_new_pages(int64_t count, bool *has_memory) {
    const int64_t first = find_free_pages(count);
    *has_memory = first < 0 || has_system_memory(first, count);
    return first;
}

// Gives the first of `count` free pages in a row, cleared, for values from now on. A search can start first.
static int64_t take_pages(char **table, int64_t count, enum PageState state) {
    search_when_due(table);
    if (is_arena_due(get_machine(table))) ask_for_check();
    if (count == 1 && memory.ended_page != NO_PAGE) {
        const int64_t page = take_ended_page();
        claim_pages(page, 1, state);
        return page;
    }
    free_ended_pages();
    bool has_memory;
    int64_t first = find_new_pages(count, &has_memory);
    if ((first < 0 || !has_memory) && (memory.since > 0 || memory.arena_since > 0)) {
        search_memory(table, INT64_MAX);
        first = find_new_pages(count, &has_memory);
    }
    if (first < 0) {
        memory.row_count = count;
        search_memory(table, INT64_MAX);
        memory.row_count = 0;
        first = find_new_pages(count, &has_memory);
    }
    if (!has_memory) stop(table, FAULT_MEMORY, 1, memory.read_free_memory());
    if (first < 0) stop(table, FAULT_MEMORY, 0, 0);
    claim_pages(first, count, state);
    return first;
}

// The samples of the memory (`Samples.c`). A sample place is a number of taken bytes, and the value that goes over it is the sample. The distance from one place to the next one changes, from a half
// of the step to one and a half of it. With equal distances, a loop whose values take a part of the step would give the same value each time. The distances are the same in each run.
static struct {
    int64_t step;                       // the middle distance in bytes, or 1 when each value is a sample
    int64_t next;                       // the next place
    int64_t rest;                       // between two runs: the bytes up to the next place
    uint64_t random;
    void (*take)(int64_t bytes);        // gets the bytes that a sample stands for
} value_samples;

static int64_t make_sample_distance(void) {
    value_samples.random = value_samples.random * 6364136223846793005u + 1442695040888963407u;
    return value_samples.step / 2 + (int64_t)((value_samples.random >> 33) % (uint64_t)value_samples.step);
}

// Takes a sample when the last value went over a place, and ends the room of the machine at the next place, so that the code calls the machine there.
static void sample_value(char **table) {
    Machine *run = get_machine(table);
    const int64_t taken = count_memory(table);
    int64_t bytes = 0;
    if (value_samples.step == 1 && value_samples.next < taken) {
        bytes = taken - value_samples.next;
        value_samples.next = taken;
    }
    while (value_samples.next < taken) {
        const int64_t distance = make_sample_distance();
        value_samples.next += distance;
        bytes += distance;
    }
    if (bytes > 0) value_samples.take(bytes);
    if (run->next && run->end - run->next > value_samples.next - taken) run->end = run->next + (value_samples.next - taken);
}

// Says how the runs of this process take the samples of their values. Processes with other numbers for `random` have other places.
void prepare_value_samples(int64_t step, uint64_t random, void (*take)(int64_t bytes)) {
    value_samples.step = step;
    value_samples.random = random;
    value_samples.take = take;
    value_samples.rest = step > 1 ? make_sample_distance() : 0;
}

// Starts the samples of a run, at its start or in a new copy of its process. The distance to the first place goes on from the run before it, so many short runs have samples too.
void start_value_samples(char **table) {
    value_samples.next = count_memory(table) + value_samples.rest;
    follow_taken_bytes = sample_value;
}

void end_value_samples(char **table) {
    const int64_t rest = value_samples.next - count_memory(table);
    value_samples.rest = rest > 0 ? rest : 0;
    follow_taken_bytes = NULL;
}

// The `allocate` of a run of `call_function`. The code calls it when the room has no space for `size` bytes, and for each value when the
// setting counts values.
static char *allocate_in_pages(char **table, int64_t size) {
    Machine *run = get_machine(table);
    if (memory.values_between_searches && ++memory.since >= memory.limit) search_from(table, choose_tried_arena(run), INT64_MAX);
    char *value;
    if (run->next && size <= memory.room_end - run->next) {
        value = run->next;
    } else if (size > LARGE_SIZE) {
        int64_t first = take_pages(table, (size + PAGE_SIZE - 1) / PAGE_SIZE, PAGE_LARGE_FIRST);
        memory.pages[first].used = size;
        memory.taken += size;
        if (follow_taken_bytes) follow_taken_bytes(table);
        return get_page_start(first);
    } else {
        close_room(run);
        memory.room_page = take_pages(table, 1, PAGE_SMALL);
        value = get_page_start(memory.room_page);
        memory.room_end = value + PAGE_SIZE;
    }
    run->next = value + size;
    run->end = memory.values_between_searches ? run->next : memory.room_end;
    if (follow_taken_bytes) follow_taken_bytes(table);
    return value;
}

// The bytes that the run took for its values until now, also those that a search gave back.
int64_t count_memory(char **table) {
    const Machine *run = get_machine(table);
    const int64_t uncounted = run->touched_values->uncounted;
    if (!has_pages(run)) return run->next - run->region - uncounted;
    return memory.taken + (run->next ? run->next - get_page_start(memory.room_page) - memory.pages[memory.room_page].used : 0) - uncounted;
}

// The same for a method, which did not make the values of the code that ran beside it.
static int64_t count_method_memory(char **table) { return count_memory(table) - get_machine(table)->touched_values->beside; }

#include "ArenaValue.h"

// ------------------------------------------------------------------------------------------------------------------------ the check

// Calls `visit` for each value that can live: each value of a page that got values after the last search, and each marked value of
// another page.
static void visit_values(char **table, void (*visit)(char **table, char *value, uint64_t *starts), uint64_t *starts) {
    for (int64_t page = 0; page < memory.page_count; page++) {
        const Page *entry = &memory.pages[page];
        char *place = get_page_start(page);
        if (entry->state == PAGE_LARGE_FIRST) {
            visit(table, place + HEADER_SIZE, starts);
        } else if (entry->state == PAGE_SMALL && entry->is_new) {
            for (char *end = place + entry->used; place < end; place += get_value_size(table, place + HEADER_SIZE)) visit(table, place + HEADER_SIZE, starts);
        } else if (entry->state == PAGE_SMALL) {
            for (int64_t last = (page + 1) * (PAGE_SIZE / 8), bit = find_mark(page * (PAGE_SIZE / 8), last); bit < last; bit = find_mark(bit + 1, last))
                visit(table, memory.region + bit * 8 + HEADER_SIZE, starts);
        }
    }
}

static void add_start(char **table, char *value, uint64_t *starts) {
    (void)table;
    int64_t bit = (value - memory.region) / 8;
    starts[bit / 64] |= (uint64_t)1 << (bit % 64);
}

static void check_pointer(const char *value, const char *pointer, const uint64_t *starts) {
    char message[200];
    if (is_value_in_pages(pointer) && ((pointer - memory.region) % 8 != 0 || !has_bit(starts, (pointer - memory.region) / 8))) {
        snprintf(message, sizeof message, "the value at %p points to %p, where no value lives", (void *)value, (void *)pointer);
        fail(message);
    }
    if (get_depth(find_memory(pointer)) > get_depth(find_memory(value)) && !find_loose_block(&machine)) {
        snprintf(message, sizeof message, "the value at %p points to %p, which lies in a younger memory", (void *)value, (void *)pointer);
        fail(message);
    }
}

// Checks that a value has a description that fits it, and that each pointer of it into the pages points to a value that can live.
static void check_value(char **table, char *value, uint64_t *starts) {
    char message[200];
    int32_t type = get_type(value);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, value);
    const char *data = value;
    int64_t count = 0, step = 0;
    if (type < 0) {
        count = *(const int64_t *)value;
        data = value + 8;
        step = description->size;
    } else if (has_fields(description)) {
        count = 1;
    } else if (description->kind == DESCRIPTION_ARRAY) {
        const Array *array = (const Array *)value;
        const char *block = find_block(array, description);
        if (!block || !is_value_in_pages(block) || !has_bit(starts, (block - memory.region) / 8) || get_type(block) != -type || array->count > array->room ||
            *(const int64_t *)block != get_dropped(array) + array->room) {
            snprintf(message, sizeof message, "the array at %p does not fit its elements at %p", (void *)value, (void *)array->elements);
            fail(message);
        }
    } else if (description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)value};
        for (char **place; (place = find_next_pointer(table, &part));) check_pointer(value, *place, starts);
    }
    for (int64_t element = 0; element < count; element++)
        for (int64_t index = 0; index < description->place_count; index++)
            check_pointer(value, *(char *const *)(data + element * step + description->places[index]), starts);
}

// Checks that the room of each memory is a page of this memory.
static void check_rooms(const Machine *run) {
    if (run->next && find_joined_memory(memory.page_memories[memory.room_page]) != memory.current) fail("the machine takes new values from a page of another memory");
    for (int64_t number = 0; number <= memory.record_count; number++)
        if (memory_records[number].next && find_joined_memory(memory.page_memories[memory_records[number].room_page]) != number) fail("the room of a memory is a page of another one");
}

// With the setting `GIULIA_CHECK_MEMORY`, it checks each value that can live after a call. It is for the tests of the search for free memory.
void check_memory(char **table) {
    if (!memory.is_checked) return;
    note_room(get_machine(table));
    free_ended_pages();
    check_rooms(get_machine(table));
    uint64_t *starts = calloc(memory.page_count * (PAGE_SIZE / 512) + 1, sizeof *starts);         // one bit for each 8 bytes
    if (!starts) fail("cannot get memory");
    visit_values(table, add_start, starts);
    visit_values(table, check_value, starts);
    free(starts);
}

// Copies of the process keep what this function does.
void prepare_memory(size_t size, void (*leave)(void)) { machine = make_machine(size, leave); }

void set_value_print(PrintValue *function) { print_value = function; }

// Gives the text of each `print` of the next runs to a function of the process. `finish` writes what this function kept, or it is NULL.
static void (*finish_kept_output)(bool is_signal);

void set_output(TakeOutput *take_output, TakeOutput *take_error_output, void (*finish)(bool is_signal)) {
    machine.take_output = take_output;
    machine.take_error_output = take_error_output;
    finish_kept_output = finish;
}

// Writes the text of the program that is still in a buffer: before the program waits, so that a reader sees all lines, and before a signal ends the process.
void finish_output(bool is_signal) {
    if (finish_kept_output) finish_kept_output(is_signal);
}

// The largest number of the threads of a search from now on, with that of the run. With 0, each long search chooses its number.
void set_search_threads(int64_t count) {
    // A search of the tests has few values, so it starts its helpers at once, and only with a number.
    bool is_tested = memory.values_between_searches || memory.checks_between_searches;
    memory.thread_count = count;
    memory.alone_size = count == 1 || (is_tested && !count) ? INT64_MAX : is_tested ? 0 : ALONE_SIZE;
}

int64_t get_search_threads(void) { return memory.thread_count; }

// Does the same for the runs of `call_function`, which keep their values in pages.
void prepare_pages(size_t size, void (*leave)(void)) {
    prepare_memory(size, leave);
    const char *checked = getenv("GIULIA_CHECK_MEMORY"), *each = getenv("GIULIA_SEARCH_EACH"), *threads = getenv("GIULIA_SEARCH_THREADS");
    const int64_t thread_count = read_count(threads);
    const char *rest = threads;
    while (rest && *rest >= '0' && *rest <= '9') rest++;
    if (threads && *threads && (thread_count < 1 || thread_count > MOST_THREADS || *rest))
        fail("GIULIA_SEARCH_THREADS is not a number from 1 to 64");
    memory = (Memory){.is_used = true, .is_checked = checked != NULL, .values_between_searches = read_count(each),
                      .checks_between_searches = read_count(getenv("GIULIA_SEARCH_EACH_CHECKS")),
                      .move_below = getenv("GIULIA_MOVE_ALL") ? PAGE_SIZE + 1 : PAGE_SIZE / 2, .region = machine.region,
                      .report_path = getenv("GIULIA_SEARCH_REPORT"),
                      .size = size, .page_room = size / PAGE_SIZE, .watched_page = size / PAGE_SIZE, .ended_page = NO_PAGE};
    memory.has_new_copy = true;
    static bool is_told;                // of each copy that the C library makes
    if (!is_told && pthread_atfork(note_copy, NULL, NULL) != 0) fail("cannot learn of the copies of the process");
    is_told = true;
    memory.pages = map_memory(memory.page_room * (sizeof *memory.pages + sizeof *memory.page_memories) + 1, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    memory.page_memories = (uint16_t *)(memory.pages + memory.page_room);
    memory.marks = map_memory(size / 64 + 8, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    set_search_threads(thread_count);
    search_threads[0].work = map_memory(size / 2 + 8, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);               // a value has 16 bytes or more
    memory.held_room = HELD_ROOM;
    memory.held = map_memory(HELD_ROOM * sizeof *memory.held, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    machine.allocate = enter_allocate_in_pages;
    machine.next = machine.end = NULL;
    // No search runs during a copy, so the copies have their places in its list.
    prepare_constants(size, (uint32_t *)search_threads[0].work);
}

// Each run after this one continues with all that the runs before it made: the values, the marks of the last search, and the fixed values.
void keep_region(void) { is_region_kept = true; }

// Whether the next run continues with what another run made.
bool has_run_before(void) { return is_region_kept && has_kept_run; }

// The words of the machine at the start of a run. A run that a fault ended left them as they were at the fault.
static void clear_run_words(void) {
    machine.stop_delays = 0;
    is_stop_asked = false;
    thrown_calls.count = 0;
    machine.active_declaration = 0;
    machine.active_writes_declaration = 0;
    machine.handler = NULL;
    machine.exception = NULL;
    last_walk = (TuplePart){0};
    memset(machine.active_measures, 0, sizeof machine.active_measures);
    machine.active_throws = NULL;
    machine.active_constants = NULL;
    machine.needed_type = NULL;         // the limit of the time can end a run between the write of this type and the call of `convert`
    leave_scopes(machine.scoped_values, NULL);
}

// Gives the machine to a program, with its whole region free, or with what the runs of an instance made. `stack` is that of the first task of the run.
void start_run(Program *program, const CallStack *stack) {
    clear_near_rows();
    near_table = program->table;
    program->table[0] = (char *)&machine;
    machine.names = program->names;
    machine.name_count = program->slot_count;
    machine.missing_entry = program->missing_entry;
    machine.field_names = program->field_names;
    read_waiting_calls = program->add_waiting_calls;
    lists_each_fault = program->lists_each_fault;
    has_emptied_reference = false;
    clear_run_words();
    close_arenas(&machine);
    start_tasks(&machine, stack);
    clear_fault();
    map_constants(&machine, program->table, 0);
    close_constants(machine.constant_values);
    if (is_region_kept && has_kept_run) return;
    has_kept_run = is_region_kept;
    clear_constants(machine.constant_values);
    machine.checks_left = get_first_checks();
    if (!memory.is_used) {
        char *kept_end = machine.region + KEPT_SIZE;
        if (machine.next > kept_end) madvise(kept_end, machine.next - kept_end, MADV_DONTNEED);
        machine.next = machine.region;
    } else {
        memset(memory.marks, 0, memory.page_count * (PAGE_SIZE / 64));
        for (int64_t page = 0; page < memory.page_count; page++) memory.pages[page] = (Page){.is_dirty = memory.pages[page].is_dirty};
        int64_t kept = KEPT_SIZE / PAGE_SIZE;
        if (memory.dirty_count > kept) {
            madvise(get_page_start(kept), (memory.dirty_count - kept) * PAGE_SIZE, MADV_DONTNEED);
            for (int64_t page = kept; page < memory.dirty_count; page++) memory.pages[page].is_dirty = false;
            memory.dirty_count = kept;
        }
        memory.has_new_copy = true;     // the pages do not say any more which ones a copy has
        memory.page_count = memory.free_page = memory.since = memory.kept_limit = 0;
        memory.limit = memory.values_between_searches ? memory.values_between_searches : compute_search_size(0);
        memory.is_searched = false;
        memory.given_limit = memory.live_size = 0;
        release_joined_records();
        memory.ended_page = NO_PAGE;
        machine.next = machine.end = memory.room_end = NULL;
    }
    fixed_count = 0;
}

// Makes the machine ready for a function that runs after the end of the run, with the values and the tasks of this run.
void restart_after_end(char **table) {
    clear_run_words();
    clear_fault();
    close_constants(machine.constant_values);
    return_to_first_task(table);
}

// Search for free memory between two runs of an instance, and give the system each free page, also those that the next run would take. No run has a value on
// a stack then, so the words of `hold_words` and the values whose address C keeps say what lives. A process that was just copied does this: it shares each
// page with the other process, and a page that it keeps costs memory when the other one writes into it. The work of the search is done after it, and its list
// can have 8 bytes for each value, so its pages go back too.
void search_kept_region(Program *program) {
    if (!memory.is_used || !has_kept_run) return;
    start_tasks(&machine, &(CallStack){.end = NULL});
    search_memory(program->table, INT64_MAX);
    give_back_pages(0);
    madvise(search_threads[0].work, memory.size / 2, MADV_DONTNEED);
}

// Searches for free memory after a run of an instance, so that each task that nobody can wake goes away. The words of `hold_words` say what the next run can
// reach.
void free_kept_tasks(Program *program) {
    if (!memory.is_used) return;
    main_tasks.first_record.stack = (CallStack){.end = NULL};
    set_stack(&main_tasks.first_record.stack, NULL);
    search_memory(program->table, INT64_MAX);
}

// The values that `words` point into live in the next runs, and their pages do not move, as for the words of the stack. `size` is in bytes, and
// the words stay where they are until the next call of this function.
void hold_words(const char *words, int64_t size) {
    if (size / 8 > HELD_WORD_ROOM) fail("the held words are too many");
    memory.held_words = (const char *const *)words;
    memory.held_word_count = size / 8;
}

#include "OldValue.h"
#include "LiveValue.h"
#include "NewCode.h"

// The bytes of the pages that hold values, or of the region that the runs use without pages.
size_t get_used_memory(void) {
    if (!memory.is_used) return machine.next - machine.region;
    free_ended_pages();
    size_t size = 0;
    for (int64_t page = 0; page < memory.page_count; page++) size += memory.pages[page].state != PAGE_UNUSED ? PAGE_SIZE : 0;
    return size;
}

// The bytes of the pages that the run wrote and that the system did not get back, also those that hold no value now.
size_t get_written_memory(void) {
    if (!memory.is_used) return machine.next - machine.region;
    size_t size = 0;
    for (int64_t page = 0; page < memory.dirty_count; page++) size += memory.pages[page].is_dirty ? PAGE_SIZE : 0;
    return size;
}

// The most bytes that a search and `give_back_free_memory` can give back: what the run took since its last search, and the pages that it wrote and that hold no value now. A copy of a process starts
// with the count of this process, so the living values of a large program do not count.
size_t get_spare_memory(void) {
    if (!memory.is_used) return 0;
    free_ended_pages();
    size_t size = memory.since + memory.arena_since;
    for (int64_t page = 0; page < memory.dirty_count; page++) size += memory.pages[page].is_dirty && memory.pages[page].state == PAGE_UNUSED ? PAGE_SIZE : 0;
    return size;
}

// Gives the system back each free page that the run wrote, also those that `give_back_pages` keeps for the run. A process calls it after a search and before
// it waits.
void give_back_free_memory(void) { give_back_pages(0); }

const Fault *get_fault(void) { return &fault; }

const char *get_fault_reason(int64_t *size) {
    static LARGE_TABLE(reason) char reason[sizeof fault_text + 100];
    int64_t slot = fault.first % CONDITION_PLACE_UNIT, place = fault.first / CONDITION_PLACE_UNIT;
    int count;
    if (fault.kind == FAULT_REQUIRES)
        count = snprintf(reason, sizeof reason, "the caller broke the `requires` %" PRId64 " of the function in the slot %" PRId64, place, slot);
    else if (fault.kind == FAULT_PROVIDES && fault.size > 0)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " broke its `provides` %" PRId64 ", with the value %.*s",
                         slot, place, (int)(fault.size < 300 ? fault.size : 300), fault.text);
    else if (fault.kind == FAULT_PROVIDES)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " broke its `provides` %" PRId64, slot, place);
    else if (fault.kind == FAULT_MAINTAINS)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " broke the condition in the slot %" PRId64 " of the value %.*s",
                         slot, place, (int)(fault.size < 300 ? fault.size : 300), fault.text);
    else if (fault.kind == FAULT_DECLARES && place >= DECLARATION_ARGUMENT_UNIT)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " declares the fact %" PRId64 ", and its run changed its argument %" PRId64,
                         slot, place % DECLARATION_ARGUMENT_UNIT, place / DECLARATION_ARGUMENT_UNIT);
    else if (fault.kind == FAULT_DECLARES && place == FACT_THROWS_NOTHING)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " declares the fact %" PRId64 ", and its run threw `%.*s`",
                         slot, place, (int)fault.size, fault.text);
    else if (fault.kind == FAULT_DECLARES && place == FACT_MAKES_NOTHING)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " declares the fact %" PRId64 ", and its run made a value", slot, place);
    else if (fault.kind == FAULT_CONSTANT)
        count = snprintf(reason, sizeof reason, "the constant in the slot %" PRId64 " has the fault %" PRId64, slot, place);
    else if (fault.kind == FAULT_DECLARES)
        count = snprintf(reason, sizeof reason, "the function in the slot %" PRId64 " declares the fact %" PRId64 ", and its run called the function `%.*s`",
                         slot, place, (int)fault.size, fault.text);
    else {
        *size = fault.size;
        return fault.text;
    }
    *size = count < (int)sizeof reason ? count : (int)sizeof reason - 1;
    return reason;
}
