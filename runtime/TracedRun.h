// The parts of `TracedRun.c`, which runs a test in two programs side by side, and of `Comparison.c`, which compares the memory of the two
// runs and describes values.

#include "Runtime.h"
#include <setjmp.h>

// `TYPE_OPEN` is the kind of `Any`, of an abstract type and of a union: a value of it is an address, and the 8 bytes before the address hold
// the number of the type of the value. `TYPE_DATA_TYPE` is the kind of `DataType`: a value of it is the address of a description.
// `TYPE_FUNCTION` is the kind of the type of a closure or of a function with a name: a struct with the variables of the closure, whose text is its name.
// `TYPE_TUPLE` is the kind of a type such as `Tuple{Int,String}`: a struct whose fields have the names 1, 2 and so on. `TYPE_OPEN_TUPLE` is the kind of
// `Tuple`, the type of each tuple in a place of an open type: a value of it is the address of a `Tuple` of `Runtime.h`.
// `TYPE_NAMED_TUPLE` is the kind of a type such as `@NamedTuple{width::Int}`: a struct whose fields have the names of the parts. `TYPE_OPEN_NAMED_TUPLE` is the
// kind of `NamedTuple`: a value of it is the address of a `Tuple`, whose first part is the symbol of the names, such as `width,height`.
// `TYPE_VAL` is the kind of `Val`: a value of it is the 8 bytes that say what stands in the braces.
enum TypeKind { TYPE_NOTHING = 1, TYPE_INT, TYPE_UINT8, TYPE_INT32, TYPE_UINT32, TYPE_UINT64, TYPE_INT8, TYPE_INT16, TYPE_UINT16, TYPE_FLOAT64,
                TYPE_FLOAT32, TYPE_CHAR, TYPE_SYMBOL, TYPE_BOOL, TYPE_TEXT, TYPE_POINTER, TYPE_ARRAY, TYPE_STRUCT, TYPE_MUTABLE_STRUCT, TYPE_OPEN,
                TYPE_DATA_TYPE, TYPE_FUNCTION, TYPE_TUPLE, TYPE_OPEN_TUPLE, TYPE_NAMED_TUPLE, TYPE_OPEN_NAMED_TUPLE, TYPE_VAL };

// A field of a struct or an argument of a function. `other` is its place in the program of the other run, or -1.
typedef struct {
    const Text *name;
    int64_t type, offset, other;
} Field;

// A type of one program. Its number is the same in both programs. A value of a struct that can change is an address, and `fields` lie there.
// A field without a name comes after the others. It has a size, but no comparison and no text of a value shows it.
typedef struct {
    const Text *name;
    enum TypeKind kind;
    int64_t size, alignment;            // of a value; 0 while they are not known
    int64_t element;                    // the type of the elements of an array
    int64_t field_count, shown_count;
    Field *fields;
    int64_t *order;                     // the numbers of the fields in the order of the memory, from 1 on, or NULL for the arguments of a function, which have the order of the text
} Type;

typedef struct {
    Type arguments;                     // as the fields of a struct
    int64_t result;
} Signature;

// A place that a call wrote: the field of a struct, or the element of an array, counted from 1. With the index 0, only the number of the
// elements changed. With -1, each element can have changed.
typedef struct {
    char *object;
    int64_t index, type;
} Write;

// A changed call starts, ends, or gives way to another task, which sees what the call did until then. The last two are the end of the run.
enum Event { EVENT_START, EVENT_END, EVENT_WAIT, EVENT_COMPLETE, EVENT_FAULT };

typedef struct {
    Machine machine;                    // the first part, because the program table has its address
    struct Side *side;
} SideMachine;

// What one of the two programs is, as the request says it. The arrays have a place for each slot.
typedef struct {
    Program program;                    // the names of the types and of the fields; its table is empty
    int64_t *normal_offsets, *traced_offsets;      // -1 for a slot without code
    bool *is_changed;
    Type *types;
    Signature *signatures;
} SideInput;

// Each of the two regions of a side has the memory of a normal run. Behind it, the inner one has the memory of the constants.
#define CONSTANT_SIZE ((size_t)1 << 30)
#define REGION_SIZE (MEMORY_LIMIT + CONSTANT_SIZE)

enum { DESCRIPTION_LIMIT = 2000, VALUE_ROOM = 300, FAULT_LIMIT = 400, RECENT_COUNT = 1024 };

// A text for the report. Its end is missing when it is full.
typedef struct {
    int64_t count;
    char bytes[DESCRIPTION_LIMIT + 8];
    bool is_full;
} Description;

// One of the two runs. The calls of changed functions, and all calls in them, use the table `inner`. So they write down the places that they
// change, and they take their memory from a region of their own. The record of each task has the innermost open call of the task.
typedef struct Side {
    const SideInput *input;
    Program outer, inner;
    SideMachine outer_machine, inner_machine;
    ScopedValues scoped_values;         // of both machines
    TouchedValues touched_values;       // of both machines
    ConstantValues constant_values;     // of both machines; their memory is the end of the inner region
    TaskLine tasks;                     // of both machines
    Task *next_task;                    // when a call gives way: the task that goes on, which is no longer in the line
    char **partners;                    // for each 8 bytes of the inner region: the address of the same object in the other run, or NULL
    char *young;                        // the objects in the inner region from here on are not known outside of the open call
    Write *writes;                      // since both runs had the same memory for the last time
    int64_t write_count;
    int64_t recent[RECENT_COUNT];       // the places in `writes` of some places, which need not be written down again
    int64_t call_count;                 // how many calls of changed functions started
    Call *awaited;                      // the run stops only when this call ends or gives way, or at each event when it is NULL
    enum Event event;                   // why the run stopped
    Call *call;                         // the call that starts, ends or gives way
    const char *const *entry_stack;     // of the function of the machine that the run stopped in
    jmp_buf place;
    char *stack;
    bool has_started;
    int64_t tick_count;                 // the time that the run used
    int64_t tick_limit;                 // when the run must stop, or 0 for the limits of the request
    unsigned char result;               // of the test
    int64_t fault_numbers[3];           // the kind of the fault of the run and its two numbers, as in `Fault`, or 0
    char fault[FAULT_LIMIT];
} Side;

void prepare_types(SideInput *input, int64_t slot_count);
void connect_types(SideInput *input, SideInput *other, int64_t slot_count);
bool compare_arguments(Side *before, Side *now);
bool compare_results(Side *before, Side *now);
bool compare_waits(Side *before, Side *now);
void describe_difference(const Side *before, Description *place, Description *old_value, Description *new_value);
void describe_value(Description *description, const SideInput *input, int64_t type, const char *value);
void describe_arguments(Description *description, const SideInput *input, const Call *call, int64_t room);
void add_bytes(Description *description, const char *bytes, int64_t count);
