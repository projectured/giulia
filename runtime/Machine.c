// What the code of a program needs from its process: memory, some functions, and a way to end the run. The entry of the slot 0 of
// the program table holds the address of the machine. `compiler/LlvmHelper.jl` writes the code that uses it.
//
// The texts, the arrays and the structs of a run lie in one region of memory, one after the other. Nothing becomes free before the
// end of the run. Then the whole region is free.

#include "Runtime.h"
#include <dlfcn.h>
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

// After a run, the process keeps this much memory for the next one.
static const size_t KEPT_SIZE = 16 << 20;

typedef struct {
    char *elements;
    int64_t count, room;                // `room` is the number of elements that fit into the memory of the array
} Array;

typedef struct {
    char *next, *end;                   // the free part of the region
    void (*stop)(char **table, int64_t fault, int64_t first, int64_t second);      // it does not return
    char *(*allocate)(char **table, int64_t size);
    void (*grow)(char **table, Array *array, int64_t size);
    Array *(*copy)(char **table, const Array *array, int64_t size);
    Text *(*make_text)(char **table, const Array *bytes);
    int (*compare)(const void *bytes, const void *other, size_t count);
    void *(*find_c_function)(char **table, int64_t slot, const char *library, const char *name);
} Machine;

// `compiler/LlvmHelper.jl` has the same numbers for the first five.
enum Fault { FAULT_ERROR = 1, FAULT_INDEX, FAULT_DIVISION, FAULT_NUMBER, FAULT_EMPTY_ARRAY, FAULT_MEMORY, FAULT_C_FUNCTION };

static Machine machine;
static char *region;
static size_t region_size;
static char fault_text[400];
static const char *fault;               // why the last run ended, and the number of its bytes
static int64_t fault_size;

static void set_fault(int64_t size) {
    fault = fault_text;
    fault_size = size;
}

_Noreturn static void stop(char **table, int64_t kind, int64_t first, int64_t second) {
    (void)table;
    switch ((enum Fault)kind) {
    case FAULT_ERROR: {
        const Text *text = (const Text *)first;
        fault = text->bytes;
        fault_size = text->count;
        break;
    }
    case FAULT_INDEX:
        set_fault(sprintf(fault_text, "the index %" PRId64 " is outside, the number of elements is %" PRId64, first, second));
        break;
    case FAULT_DIVISION: set_fault(sprintf(fault_text, "a division by zero, or the smallest number divided by -1")); break;
    case FAULT_NUMBER: set_fault(sprintf(fault_text, "the number %" PRId64 " does not fit into the type", first)); break;
    case FAULT_EMPTY_ARRAY: set_fault(sprintf(fault_text, "`pop!` of an array without elements")); break;
    case FAULT_MEMORY: set_fault(sprintf(fault_text, "the run used %zu bytes of memory", region_size)); break;
    case FAULT_C_FUNCTION: set_fault(snprintf(fault_text, sizeof fault_text, "%s", dlerror())); break;
    }
    stop_run();
}

static int64_t round_size(int64_t size) { return (size + 7) & -8; }

static char *allocate_memory(char **table, int64_t size) {
    size = round_size(size);
    if (size > machine.end - machine.next) stop(table, FAULT_MEMORY, 0, 0);
    char *memory = machine.next;
    machine.next += size;
    return memory;
}

// Gives the array room for two times as many elements. An array at the end of the used memory stays in its place.
static void grow_array(char **table, Array *array, int64_t size) {
    int64_t room = array->room < 4 ? 8 : 2 * array->room;
    if (array->room > 0 && array->elements + round_size(array->room * size) == machine.next) {
        allocate_memory(table, round_size(room * size) - round_size(array->room * size));
    } else {
        char *elements = allocate_memory(table, room * size);
        if (array->count > 0) memcpy(elements, array->elements, array->count * size);
        array->elements = elements;
    }
    array->room = room;
}

static Array *copy_array(char **table, const Array *array, int64_t size) {
    Array *copy = (Array *)allocate_memory(table, sizeof *copy);
    *copy = (Array){allocate_memory(table, array->count * size), array->count, array->count};
    if (array->count > 0) memcpy(copy->elements, array->elements, array->count * size);
    return copy;
}

// A zero byte is after the text, as C needs it.
static Text *make_text(char **table, const Array *bytes) {
    Text *text = (Text *)allocate_memory(table, sizeof *text + bytes->count + 1);
    text->count = bytes->count;
    if (bytes->count > 0) memcpy(text->bytes, bytes->elements, bytes->count);
    text->bytes[text->count] = 0;
    return text;
}

// The address of the C function of a slot, when it is known. `library` is the text with the name of the library in the code of the
// slot. Another code of the slot, which an edit gave to a program that runs, has its text at another place.
typedef struct {
    const char *library;
    void *address;
} CFunction;

static CFunction *c_functions;
static int64_t c_function_count;

// The process keeps each library that it opened, so a program that runs takes no new version of a library.
static void *find_c_function(char **table, int64_t slot, const char *library, const char *name) {
    if (slot < c_function_count && c_functions[slot].library == library) return c_functions[slot].address;
    void *handle = dlopen(library, RTLD_LAZY);
    void *address = handle ? dlsym(handle, name) : NULL;
    if (!address) stop(table, FAULT_C_FUNCTION, 0, 0);
    if (slot >= c_function_count) {
        c_functions = reallocate(c_functions, (2 * slot + 1) * sizeof *c_functions);
        memset(c_functions + c_function_count, 0, (2 * slot + 1 - c_function_count) * sizeof *c_functions);
        c_function_count = 2 * slot + 1;
    }
    c_functions[slot] = (CFunction){library, address};
    return address;
}

// Copies of the process keep what this function does. The region uses only the pages that a run writes.
void prepare_memory(size_t size) {
    region_size = size;
    region = map_memory(size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    machine = (Machine){region, region + size, stop, allocate_memory, grow_array, copy_array, make_text, memcmp, find_c_function};
}

// Gives the machine to a program, with its whole region free.
void start_run(Program *program) {
    program->table[0] = (char *)&machine;
    if (machine.next > region + KEPT_SIZE) madvise(region + KEPT_SIZE, machine.next - region - KEPT_SIZE, MADV_DONTNEED);
    machine.next = region;
    set_fault(0);
}

const char *get_fault(int64_t *size) {
    *size = fault_size;
    return fault;
}
