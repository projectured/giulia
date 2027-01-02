// The executable `giulia`. With a program behind the end of its file, it runs this program. Else it sends the
// command of an agent to the server. For `giulia run`, it then runs the program itself. The server also starts it
// as the run process of tests. Both hold one program: the code file in shared memory, and a program table of
// their own.
//
// The entry of the slot `n` is the address at `table + 8n`, and the mark of the slot is the byte at
// `table - n`. A function writes 1 into its mark when it starts, and a read of the abstract types above a type
// writes 1 into the mark of this type. The marks lie in pages of their own,
// directly before the table. The first slot is 1, and the entry of the slot 0 holds the machine of
// `Machine.c`.

#pragma once

#include <signal.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#ifndef sigev_notify_thread_id
#define sigev_notify_thread_id _sigev_un._tid
#endif

// A function that runs seldom. It has small code, and its callers do not hold it. The C compiler also takes each path to a call of it as rare. So a function that each search calls does
// not have this mark: with it, the whole search would get small and slow code.
#define RARE __attribute__((noinline, cold))

// The mark of a fixed table of 2,000 bytes or more, with the name of the table. The linker puts these tables behind all small variables. So the small ones lie close
// together, and a process that writes many of them touches few pages. The tables take no bytes in the file.
#define LARGE_TABLE(name) __attribute__((section(".lbss." #name)))

// Adds the calls that wait for an instruction to a list (`WaitingCalls.c`).
struct WaitingCalls;
typedef void AddWaitingCalls(struct WaitingCalls *list, const char *instruction, bool is_waiting, const char *const *stack, const char *end);

enum { SLOT_LIMIT = 1 << 24 };         // the most slots of a program
enum { MADE_TYPE_LIMIT = 1 << 16 };    // the most types that one run can make; their numbers are above those of the slots
enum { PLACE_COUNT = SLOT_LIMIT + MADE_TYPE_LIMIT + 1 };     // the entries of a program table, before the list with the values of the constants; `compiler/ComputedConstant.gl` has the same number
enum { CONSTANT_VERSION_LIMIT = 1 << 16 };                   // the system maps no memory below this address
enum { MADE_NAME_LIMIT = 1 << 24 };    // the most bytes of the names of these types together
enum { KEPT_NAME_LIMIT = 1 << 18 };    // the most bytes of these names in a test whose result the server keeps

typedef struct {
    int code_file;
    const char *code;
    int64_t code_size;                  // what the process knows; the file can be larger now
    size_t code_space;                  // the size of the range of addresses that is for the code
    char **table;
    int64_t slot_count;
    char *missing_entry;                // what stands in the table for a slot without code, or NULL
    char *marks;                        // the first page of the marks
    size_t marks_size;
    struct Text **names;                // the names of some slots, which the server gives: the name that Julia prints of a type, and for a
                                        // block `methods f(T)` the names of the call and of its methods, which a selection that stops writes,
                                        // and for a slot `field X` the name of the field
    struct Text **field_names;          // for the slot of a type the names of its fields, or NULL for a program without a slot `field X`
    // The code that reads the tables of the calls, or NULL without tables. The code file of a store has the table of the calls of each block
    // behind its code (`BlockSizes`). An executable has only the sizes of the frames, and code of its own that reads them (`FrameSizes.h`).
    AddWaitingCalls *add_waiting_calls;
    bool lists_each_fault;              // the end of a run also has the calls that waited when no exception was the cause
} Program;

// The two numbers before each block in the code file of a store: the size of its code, and the size of the sizes of its frames for an executable, which lie
// behind the code. The table of its calls lies behind them. `server/CodeBlock.gl` writes these parts.
typedef struct {
    uint32_t code_size, frame_size;
} BlockSizes;

static inline BlockSizes read_block_sizes(const char *block) {
    BlockSizes sizes;
    memcpy(&sizes, block - sizeof sizes, sizeof sizes);
    return sizes;
}

// A struct that can change, an array and a text is the address of its data. The 8 bytes before the data start with 4 bytes with the number of
// the type, which is the number of a slot. The highest bit of the other 4 bytes says that C saw the address of the value, and the other 31 bits hold
// the number of `objectid`, or 0. The elements of an array lie in a block of their own: the 8 bytes before the block hold the number
// of the type of the array as a negative number, the block starts with the number of elements that have room, and the elements follow.
// `popfirst!` leaves the other elements at their places: the array starts at a later element of its block, and the 8 bytes before that element
// hold the number of the elements that the array dropped, as a negative number. So the 8 bytes before the first element of an array always
// give the start of its block. The places of the dropped elements hold no pointer. Only elements whose size is a multiple of 8 bytes
// have this place, so `popfirst!` moves the elements of each other size.
enum { HEADER_SIZE = 8, ELEMENTS_START = 16 };

// The entry of the slot of a type is its description. `compiler/Description.gl` writes it. The supertypes of the type follow the places: their
// number and their type numbers. Then come how `===` compares two values, the number of the parts of a value that are no pointers, and the
// place and the size of each part. Only `isa`, a call with values of open types, a write into a field that the run finds, `===` and the walk over a
// tuple read what follows the places. No value has the type of a description of the kind `DESCRIPTION_ABSTRACT` or `DESCRIPTION_UNION`. The second one
// is a union, `Any` or `Type`: it has the type numbers of its members in the place of the supertypes. `Any` has a 0 there, `Union{}` has none, and `Type`
// has `DataType`, `UnionAll`, `Union` and `Core.TypeofBottom`. `DESCRIPTION_TUPLE` is the kind of two descriptions only, those of the slots `type Tuple` and
// `type NamedTuple`. `DESCRIPTION_WEAK` is `WeakRef`, a struct with one pointer that keeps nothing alive. `DESCRIPTION_TASK` is `Task`, a struct whose stack
// keeps values alive too. `DESCRIPTION_MISSING` is `Missing`, a struct without fields. `DESCRIPTION_REPEATED` is a type such as `Tuple{Int,Vararg{String}}`, which no value has: the types of its parts are in the place of
// the supertypes, and the last one is that of each part from there on. The description of `Tuple` has the type number of `Any` at its end, which is the type
// of each part.
enum DescriptionKind { DESCRIPTION_STRUCT = 1, DESCRIPTION_ARRAY, DESCRIPTION_TEXT, DESCRIPTION_ABSTRACT, DESCRIPTION_TUPLE, DESCRIPTION_WEAK,
                       DESCRIPTION_UNION, DESCRIPTION_TASK, DESCRIPTION_MISSING, DESCRIPTION_REPEATED };
// `IDENTITY_FIELDS` is that of a closure that uses a type parameter which its type does not tell, and of a struct with such a closure in a field. A closure of a general code has the
// list of the types that a selection found, and only the types that its text uses count. In an exact code, the type can be that of a closure with a variable of an open type. So `===`
// walks over the fields and over these types. The size of a part that is a type, the address of its description, is `TYPE_PART_SIZE`, because two types at two addresses can be one type
// in Julia.
enum { TYPE_PART_SIZE = -8 };
enum Identity { IDENTITY_ADDRESS, IDENTITY_CONTENTS, IDENTITY_FIELDS };
typedef struct {
    int32_t kind;
    int32_t constructors;               // the number of the slot with the calls of the type itself, such as `calls Label`, or 0. The program has this block only when it can call the type
    int64_t size;                       // of a struct or a box, or of one element of an array
    int32_t calls_place;                // the place in bytes of the list of the calls of a value of the type, or 0 for a value that no call takes; only the code reads the list
    int32_t braces_place;               // the place in bytes of a `BracesPart`, or 0, and the marks `PLACED_CLOSURE_MARK` and `ARRAY_MARK`
    int64_t place_count;
    int64_t places[];                   // the places of the pointers in a struct, or in one element
} TypeDescription;

// Added to `braces_place` for the type of a closure with a place in the text (`ClosurePlace`), and for a type with such a type in its braces or as its elements. Two such types can be one
// type in Julia. For each other type, two descriptions at two addresses are two types.
//
// `ARRAY_MARK` stands in the description of `Array` and of each type of it, such as `Matrix{Int}` and `Array{Int}`. `Vector{Int}` is `Array{Int,1}` for these types, and it has no such mark.
enum { PLACED_CLOSURE_MARK = 1, ARRAY_MARK = 2 };
static inline bool is_array_struct(const TypeDescription *description) { return description->braces_place & ARRAY_MARK; }
static inline bool has_placed_closure(const TypeDescription *description) { return description->braces_place & PLACED_CLOSURE_MARK; }

// The names of the language in the place of a type number before the types in braces. The number of a slot is 1 or more, and the slot with the number 1 can be a type too.
// `TypeMatch.h` has -1 and -2.
enum { FAMILY_VECTOR = 0, FAMILY_ABSTRACT_ARRAY = -3 };

// The types in the braces of a type of the program, such as `Box{Int}`, of a type that leaves the elements of an array open, such as `Vector{<:Item}`, and of an abstract type of the
// arrays, such as `AbstractVector{Item}`, which is `AbstractArray{Item,1}`.
typedef struct {
    int64_t family;                     // the type number of the name before the braces, `FAMILY_VECTOR` or `FAMILY_ABSTRACT_ARRAY`
    int64_t count;
    struct {
        int64_t is_limit;               // 1 for `<:Item` and for a type parameter that the type leaves open, and 0 for the type itself
        int64_t type;                   // the type number, or the word of a value such as the `1` of `AbstractArray{Item,1}`
    } parts[];
} BracesPart;

// The words of the values in braces, which are larger than each type number and than each type with `TYPE_VALUE_MARK`. `compiler/Type.gl` has the same numbers. The 8 bytes of a `Val`
// are such a word too, and also its key in a selection.
#define PART_VALUE_SYMBOL_START (INT64_C(5) << 60)
#define PART_VALUE_NUMBER_START (INT64_C(6) << 60)      // the number is in the lowest 59 bits
#define PART_VALUE_BOOL_START (INT64_C(7) << 60)
static inline bool is_part_value(int64_t word) { return word >= PART_VALUE_SYMBOL_START; }

static inline const BracesPart *find_braces_part(const TypeDescription *description) {
    int32_t place = description->braces_place & ~(PLACED_CLOSURE_MARK | ARRAY_MARK);
    return place ? (const BracesPart *)((const char *)description + place) : NULL;
}

// The type number of the part at a place of a tuple, from 1 on, in a description of the kind `DESCRIPTION_REPEATED`.
static inline int64_t get_repeated_type(const TypeDescription *description, int64_t index) {
    const int64_t *types = description->places + description->place_count + 1, count = types[-1];
    return types[(index < count ? index : count) - 1];
}

// The part for Julia of a description, which the print and `objectid` read. It follows the parts of `===`, and `compiler/Description.gl` writes it.
// It holds no name: the print reads the name of a type in the names of the program, by the type number.
enum ValueKind {
    VALUE_INT = 1, VALUE_BOOL, VALUE_UINT8, VALUE_INT32, VALUE_UINT32, VALUE_UINT64, VALUE_TEXT, VALUE_POINTER, VALUE_INT8, VALUE_INT16,
    VALUE_UINT16, VALUE_FLOAT64, VALUE_FLOAT32, VALUE_CHAR, VALUE_SYMBOL, VALUE_ARRAY, VALUE_STRUCT, VALUE_MUTABLE_STRUCT, VALUE_NOTHING,
    VALUE_DATA_TYPE,                    // the address of a description
    VALUE_OPEN,                         // an abstract type, `Any` or a union: an address with the type number of the value before it
    VALUE_FUNCTION,                     // a closure or a function with a name: as a struct, but the print shows no field
    VALUE_TUPLE,                        // a tuple in a field, in an array or as a result: as a struct whose type names its parts
    VALUE_OPEN_TUPLE,                   // a tuple in the place of an open type: the address of a `Tuple`
    VALUE_NAMED_TUPLE,                  // as `VALUE_TUPLE`, for a tuple whose parts have names
    VALUE_VAL,                          // a `Val`: 8 bytes that hold a symbol, a whole number or a `Bool`; its part has the count 0, and then the type numbers of these three types
    VALUE_PRIMITIVE                     // a value of a `primitive type`: as a struct with one field, its bits, which Julia does not have
};

// The 8 bytes of a `Val`, which are also its key in a selection: the bit 62, 2 bits that say what stands in the braces, a 0, and 59 bits with the address of the symbol, the whole
// number, or a 0 or 1. `compiler/Val.gl` has the same limit of the numbers.
enum { VAL_SYMBOL = 5, VAL_NUMBER, VAL_BOOL };
enum { VAL_KIND_PLACE = 60, VAL_VALUE_BITS = 59 };
static inline int64_t get_val_kind(int64_t key) { return key >> VAL_KIND_PLACE; }
static inline int64_t make_val_word(int64_t kind, int64_t value) { return kind << VAL_KIND_PLACE | (value & (((int64_t)1 << VAL_VALUE_BITS) - 1)); }
static inline int64_t get_val_word(int64_t key) { return (int64_t)((uint64_t)key << 5) >> 5; }

// Whether a value of a kind is the address of its data in each place. A value of another type lies in the place itself, and in the place of an
// open type, it lies in a box.
static inline bool is_address_kind(int64_t kind) {
    return kind == VALUE_TEXT || kind == VALUE_ARRAY || kind == VALUE_MUTABLE_STRUCT || kind == VALUE_OPEN_TUPLE;
}

// Whether a value of a kind has the form of a struct that can not change.
static inline bool is_fixed_struct_kind(int64_t kind) { return kind == VALUE_STRUCT || kind == VALUE_PRIMITIVE; }

// Whether the parts of a value of a kind lie in the value itself: the fields of a struct that can not change, the variables of a closure, or the parts of a tuple whose type names them.
static inline bool has_inline_parts(int64_t kind) {
    return is_fixed_struct_kind(kind) || kind == VALUE_FUNCTION || kind == VALUE_TUPLE || kind == VALUE_NAMED_TUPLE;
}

// The definition behind a type such as `Box` without all its types in braces, whose kind is `VALUE_OPEN` as that of an abstract type. `Vector` is a struct that can change.
enum OpenStruct { OPEN_STRUCT = 2, OPEN_MUTABLE_STRUCT, OPEN_PRIMITIVE };

typedef struct {
    int64_t kind;
    int64_t type;                       // the type number of the type itself
    int64_t seed;                       // the number with which `objectid` starts for the type; for a struct that can change 1 when it can not change in Julia, and else 0
    int64_t count;                      // for an array the type number of its elements; for a struct the count of its fields; 1 for `type NamedTuple`, `UnionAll`, `Union` and `Type`; 2 for `Core.TypeofBottom`;
                                        // for a struct that leaves a type parameter open, an `OpenStruct`
    int64_t fields[];                   // for each field: its offset, and the type number of its type; for `WeakRef` also the type number of `Nothing`;
                                        // for a tuple with names also the type number of `Symbol`, whether only the run
                                        // knows the type of a part, and a `Text` with the names; for a closure with a place, a `ClosurePlace`
} JuliaPart;

// The place in the text of a closure whose method can have more than one code. Each code gives the closure a type of its own, and in Julia they are one type. The `seed` of such a type is
// the hash of the text of the place, which is larger than each type number. The `seed` of a struct with such a type in its braces is the type number of the name before the braces.
typedef struct {
    int64_t used_count;                 // how many type parameters of the method the closure uses
    int64_t types_place;                // for a general code, the place in the closure of the list of the types that the selection found, or else -1
    int64_t used[];                     // for each one its type number or its value, or for a general code its place in the list; then a `Text` such as `Closure {1, f(Any)}`
} ClosurePlace;

static inline const ClosurePlace *find_closure_place(const JuliaPart *part) {
    return part->kind == VALUE_FUNCTION && part->seed > INT32_MAX ? (const ClosurePlace *)&part->fields[2 * part->count] : NULL;
}

static inline const JuliaPart *find_julia_part(const TypeDescription *description) {
    const int64_t *word = description->places + description->place_count;
    word += 1 + word[0];                // the supertypes
    word += 2 + 2 * word[1];            // how `===` compares, and the parts
    return (const JuliaPart *)word;
}

// The type beside `Nothing` and `Missing` of a place: the type of the place, or the only other type in a union. It is 0 for a union with more types and for `Any`.
static inline int64_t find_needed_type(char *const *table, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (description->kind != DESCRIPTION_UNION) return type;
    const int64_t *members = description->places + description->place_count + 1;
    int64_t needed = 0;
    for (int64_t index = 0; index < members[-1]; index++) {
        if (!members[index]) return 0;
        const TypeDescription *member = (const TypeDescription *)table[members[index]];
        if (member->kind == DESCRIPTION_MISSING || find_julia_part(member)->kind == VALUE_NOTHING) continue;
        if (needed) return 0;
        needed = members[index];
    }
    return needed;
}

// Whether a type is `Core.TypeofBottom`, whose only value is `Union{}`.
static inline bool is_type_of_empty_union(const JuliaPart *part) { return part->kind == VALUE_DATA_TYPE && part->count == 2; }

// Whether a type has only one value: `Nothing`, the type of `Union{}`, and a struct that can not change, a function or a tuple whose parts all have such types.
static inline bool has_one_value(char *const *table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind == VALUE_NOTHING || is_type_of_empty_union(part)) return true;
    if (!has_inline_parts(part->kind)) return false;
    for (int64_t index = 0; index < part->count; index++)
        if (!has_one_value(table, part->fields[2 * index + 1])) return false;
    return true;
}

// How `===` compares two values of a type: an `Identity`, the number of the parts that are no pointers, and the place and the size of each one.
static inline const int64_t *find_identity(const TypeDescription *description) {
    const int64_t *supertypes = description->places + description->place_count;
    return supertypes + 1 + supertypes[0];
}

// A tuple in the place of an open type. The number of its type is that of the slot `type Tuple`, so its own data says which types its parts have.
// The value of each part follows the types, at the place that a struct of LLVM gives it. A part whose kind is `is_address_kind` is an address. The
// type of a part is that of its value, so it is no open type. `compiler/LlvmTuple.gl` writes the same form.
//
// A tuple whose parts have names has the number of the slot `type NamedTuple`. Its first part is a symbol with all names, such as `width,height`, and the
// parts follow, so `count` is one more. The empty one has no part. A part has the type that the type of the tuple gives it, which can be an open type: the
// part is then the address of a value with the number of its own type before it.
typedef struct {
    int64_t count;
    int32_t types[];
} Tuple;

// One part in a walk over the parts of a tuple. A walk starts with the tuple and with 0 in each other field.
typedef struct {
    const Tuple *tuple;
    int64_t index;                      // of the part, from 1 on
    int64_t type;
    const TypeDescription *description;
    bool is_address;
    const char *value;                  // the place of the part
    int64_t end;                        // the bytes from the start of the tuple to the end of the part
    int64_t pointer_count;              // how many pointers of the part `find_next_pointer` gave
} TuplePart;

// A text of the language. A zero byte is after the bytes.
typedef struct Text {
    int64_t count;
    char bytes[];
} Text;

// Whether the parts of a tuple of a type have names.
static inline bool has_part_names(const JuliaPart *part) {
    return part->kind == VALUE_NAMED_TUPLE || (part->kind == VALUE_OPEN_TUPLE && part->count == 1);
}

// The names of the parts of a tuple of the kind `VALUE_NAMED_TUPLE`, such as `width,height`.
static inline const Text *get_part_names(const JuliaPart *part) { return (const Text *)&part->fields[2 * part->count + 2]; }

// Whether a part with an open type in a tuple of this kind has the type of its value. The type of the tuple is then one that no program can write.
static inline bool has_parts_limit(const JuliaPart *part) { return part->fields[2 * part->count + 1]; }

typedef struct {
    char *elements;
    int64_t count, room;                // `room` is the number of elements that fit into the block from `elements` on
} Array;

// The number of the elements that `popfirst!` dropped before the first element of an array. The 8 bytes before this element hold it as a
// negative number, or the room of the block when the array starts at the start of its block.
static inline int64_t get_dropped(const Array *array) {
    int64_t word = ((const int64_t *)array->elements)[-1];
    return word < 0 ? -word : 0;
}

// The expression of a call of `select f(T)` in traced code. It has none of its own, because it is the same call of the program as the call of
// the method that it selects.
enum { SELECTION_NODE = -1 };

// A call of a function in a traced run. Its code has this on its stack. `compiler/LlvmText.gl` has the same size, and the place of
// `node`.
typedef struct Call {
    struct Call *caller;
    int64_t slot;
    int64_t node;                       // the number of the expression that the function computes now, or `SELECTION_NODE`
    const char *arguments, *result;     // `result` has a value when the call ends
    int64_t number;                     // how many calls of changed functions started until this one, or 0 for a function that did not change
} Call;

// The handler of a `try` in the frame of its function. The code fills the second and the third word as `llvm.eh.sjlj.setjmp` needs them: the
// place where the code continues, and the stack pointer. The first word has the number of the newest touched value at the start of the `try`, in a program with a
// condition of a struct at the safety level 2. The handler before it in the list of the machine follows. Three words that only the code
// reads and writes come after it.
typedef struct Handler {
    void *registers[5];
    uintptr_t before;                   // the address of this handler, plus 1 for the handler of a `finally` and of a task, which have no `catch`
} Handler;

static inline bool has_catch(const Handler *handler) { return !(handler->before & 1); }
static inline Handler *get_handler_before(const Handler *handler) { return (Handler *)(handler->before & ~(uintptr_t)1); }

// The calls that waited at a throw, the innermost one first. A call is the slot of its method and its place among the calls in the text for LLVM of the
// method, from 1. The compiler has the expression at this place (`ASK_CALL_NODES`). Of a list with more than `WAITING_CALL_LIMIT` calls, only the first ones
// and the last ones are here, so a list has a fixed size and a `catch` can keep it in the frame of its function. The last ones go around in their part: the
// next call takes the place of the first of them. `compiler/LlvmText.gl` has the size.
enum { WAITING_CALL_LIMIT = 20, LAST_CALL_COUNT = 5 };
typedef struct WaitingCalls {
    int64_t count;                      // of all calls
    struct { int32_t slot, call; } calls[WAITING_CALL_LIMIT];
} WaitingCalls;

// The index of the call at a place of a list, in the order of the calls.
static inline int64_t find_call_index(int64_t count, int64_t place) {
    int64_t first_last = WAITING_CALL_LIMIT - LAST_CALL_COUNT;
    return count <= WAITING_CALL_LIMIT || place < first_last ? place : first_last + (count + place - first_last) % LAST_CALL_COUNT;
}

// Adds a call to a list. Behind a full list, it takes the place of the first of the last calls. A call of a made slot has the number 0, because it belongs to no expression.
static inline void add_waiting_call(WaitingCalls *list, int64_t slot, int64_t call) {
    if (slot == 0 || call == 0) return;
    int64_t index = list->count < WAITING_CALL_LIMIT ? list->count : WAITING_CALL_LIMIT - LAST_CALL_COUNT + list->count % LAST_CALL_COUNT;
    list->calls[index].slot = (int32_t)slot;
    list->calls[index].call = (int32_t)call;
    list->count++;
}

// Reads a number with 7 bits in each byte, the lowest bits first. The highest bit of a byte says that the number goes on.
static inline int64_t read_packed_number(const unsigned char **bytes) {
    int64_t number = 0;
    for (int shift = 0;; shift += 7) {
        unsigned char byte = *(*bytes)++;
        number |= (int64_t)(byte & 127) << shift;
        if (byte < 128) return number;
    }
}

// The numbers of a list in an answer: the count of all calls, and the slot and the place of each call that is here, in their order.
enum { WAITING_CALL_NUMBERS = 1 + 2 * WAITING_CALL_LIMIT };
int64_t get_call_numbers(const WaitingCalls *list, int64_t *numbers);
void read_call_numbers(WaitingCalls *list, const int64_t *numbers);

// The calls of the tasks of a run that ended because each task waits for another one: first the task that the run started with, and then the others, the
// oldest one first. Only the first tasks are here.
enum { WAITING_TASK_LIMIT = 20 };
typedef struct {
    int64_t count;                      // of all tasks
    WaitingCalls calls[WAITING_TASK_LIMIT];
} WaitingTasks;

// How many words the machine has for the records of the measures. `compiler/LlvmHelper.gl` has the same number, which is a power of 2.
#define MEASURE_GROUP_COUNT 64

// The record of a call of a method with a measure, in the frame of the call. For a method with a depth, the measure is how many calls of the method can
// still wait, with this one. `compiler/LlvmHelper.gl` has the same type.
typedef struct MeasureRecord {
    int64_t slot, measure;
    const struct MeasureRecord *outer;  // the record of the group before it
} MeasureRecord;

// Which exceptions can leave a method that declares `!throws` or `throws`: a constant of its code.
typedef struct {
    int64_t slot;
    int64_t kinds;                      // for each kind of fault whose exception can leave the method, the bit with the number of the kind
    int64_t count;
    int64_t types[];                    // the numbers of the declared types; a type stands for each type under it
} ThrowsDeclaration;

// The record of a call of such a method, in the frame of the call. `compiler/LlvmHelper.gl` has the same type.
typedef struct ThrowsRecord {
    const ThrowsDeclaration *declaration;
    const struct ThrowsRecord *outer;   // the record of the call before it
} ThrowsRecord;

// What a `with` did: the new address of the scoped value of a slot, the one before, and a place in the stack below the frame of the `with`. The search
// for free memory reads the first word.
typedef struct {
    char *value, *before;
    int64_t slot;
    const void *frame;
} ScopedChange;

enum { SCOPED_CHANGE_ROOM = 1 << 20 };  // the most changes of the first task

// The scoped values of a run. The code reads the first word: the list with an address for each slot, or NULL before the first `with`. For the slot
// `first DEPTH()` it is the address of the value that the innermost `with` gives `DEPTH`, in the form of a value of an open type. It is NULL when no
// `with` gives it one, and for each other slot. The changes are those of each `with` of the task that runs that did not end yet.
typedef struct {
    char **values;
    ScopedChange *changes;
    int64_t change_count, change_room;
    ScopedChange *first_changes;        // the memory for the changes of the first task, or NULL before the first `with`
} ScopedValues;

// The computation of a constant that did not end yet, in the frame of its method. `compiler/ComputedConstant.gl` has the same type.
typedef struct ConstantRecord {
    int64_t slot;                       // of the method, such as `value WHITE()`
    const struct ConstantRecord *outer; // the computation that needs this one, or NULL
    char *next;                         // the free part of the region of the run at the start
} ConstantRecord;

// The words before the copies of a constant. The next entry starts at the end of this one.
typedef struct {
    int64_t slot;
    char *end;
} ConstantEntry;

// The computed constants of a run. Each program table has a list of their values behind its entries, with an address for each slot: that of the value of a constant in the form of a value
// of an open type. Before the first use, it is a number below `CONSTANT_VERSION_LIMIT`: two tables with the same number have the same constant, so the first use gives its value to both.
// `ConstantValue.h` describes the memory.
typedef struct {
    char **tables[2];                   // those of the run: both of a side of a traced run, or the one of now, beside `version_tables`
    char *memory, *end, *next;          // NULL before the first value; the entries lie before `end`, and the copies that the run makes now before `next`
    size_t size, place_size;            // of the memory, and of the places in bytes
    uint32_t *places;                   // of the copies in units of 8 bytes, one for each 8 bytes of the regions; empty but for the time of a copy
    char *open_start, *open_end;        // the pages that are not read-only now, or NULL
    const struct Machine *regions[2];   // the machines whose regions have the values of the run: both of a side of a traced run, or the one of a run with pages
} ConstantValues;

// A value in a text that the process joins from values: its kind and its 8 bytes. `compiler/LlvmOperation.gl` has the same numbers.
enum PartKind {
    PART_TEXT, PART_SIGNED, PART_UNSIGNED,
    PART_FLOAT64, PART_FLOAT32,         // the bits of a `Float64`, also for a `Float32`
    PART_CHARACTER, PART_BOOL,
    // The other ones have the text that `show` writes. The number of digits of the first four is 2, 4, 8 and 16.
    PART_HEXADECIMAL_2, PART_HEXADECIMAL_4, PART_HEXADECIMAL_8, PART_HEXADECIMAL_16,
    PART_SHOWN_FLOAT32, PART_KNOWN_FLOAT32,     // as `1.0f0`, and as `1.0` where the type is known
    PART_SHOWN_CHARACTER,
    PART_SHORT_FLOAT64, PART_SHORT_FLOAT32, PART_SHORT_SHOWN_FLOAT32,       // the floats above with at most six digits, and without `f0`
    // The machine makes the text of each of the next ones before it joins the texts.
    PART_SHOWN_VALUE,                   // a plain value of an open type
    PART_TYPE,                          // the name of the type at an address of a description
    PART_VALUE_TYPE,                    // the name of the type of a value of an open type, or the name of a function
    PART_FUNCTION,                      // the name of the function whose type is this one
    PART_PRINTED_VALUE,                 // a plain value of an open type, as `print` writes it
    PART_CALL,                          // the name of the method with this slot, as a list of calls has it
    PART_CALL_TEXT,                     // a text with marks for the names of a call, as the machine wrote it for a `MethodError`
    PART_PLACE_UNIT = 256               // times a place: the name of the part at this place of a tuple with names
};
typedef struct {
    int64_t kind, word;
} TextPart;

// The condition of a struct in the code of a method that can break it: a constant of this code. The first two words are the first number of the fault.
typedef struct {
    int32_t method, condition;          // the slot of the method, or 0 for a request, and that of the condition, as `maintains(List)`
    int64_t entry;                      // the slot `open maintains(List)`, whose code gets the address of the value
    int64_t type;                       // the number of the struct, or 0 for each type of a struct such as `Box`: the value then has the number before it
    int64_t size;                       // the bytes of a value of a struct that can not change, or -1 when its type says them, else 0
} TouchedCondition;

// A value whose condition a method can break, in the list of the run. The frames of the methods that a method called are below its mark. A mark is two words in
// the frame: the number of the newest entry at the start of the method, and the number up to which the entries need no check before the next call.
typedef struct TouchedValue {
    struct TouchedValue *before;
    const char *mark;                   // an address in the frame of the method, or of the check that runs, or NULL when the value needs no check any more
    const TouchedCondition *condition;  // NULL when its check started, or when the value needs no check any more
    char *value;                        // the object, or the address of the bytes behind this entry for a struct that can not change
    int64_t size;                       // the bytes behind this entry
    int64_t number;                     // from 1 on, larger than that of each entry before it
    int64_t header;                     // the number of the type, as before each value
} TouchedValue;

// The values of a task whose conditions wait for a check, at the safety level 2. The entries lie one after the other in `memory`.
typedef struct {
    TouchedValue *newest;               // or an entry with the number 0
    char *memory;                       // NULL before the first entry
    int64_t limit;                      // the bytes that the entries can use before the run looks for equal ones
} TouchedList;

// The touched values of a run. The code reads the first word, and takes entries out.
typedef struct {
    TouchedList list;                   // of the task that runs
    int64_t last_number;                // that of the last new entry; no other entry gets it, also when its entry goes out of the list
    int64_t uncounted;                  // what `count_memory` leaves out: the bytes of the exceptions that ended a check before a call, which no method threw, and
                                        // those of a move that only a traced run makes, less the bytes that an array did not take because it grew in its place
    int64_t beside;                     // the bytes of the code that `run_beside_method` runs, which no method with `makes` made
} TouchedValues;
// Takes the text of one `print` of a program.
typedef void TakeOutput(const char *bytes, int64_t size);

// Writes the text of a value that is no plain one, for the reason of the end of a run. The text lies in memory of `reallocate`. `giulia` has a print in C for it, and an executable has
// functions of the program, which call an own `showerror` or `show`.
typedef void PrintValue(char **table, const char *value, char **text, size_t *size);

// The stack of a task. A page without access is at its end, and the reserve follows.
typedef struct {
    const char *page;
    const char *limit;                  // a function of the machine starts only above it
    const char *end;                    // the highest address
} CallStack;

// Tasks in the order in which they go on.
typedef struct {
    struct Task *first, *last;
} TaskList;

// The state of the random numbers of a task: the words of the generator, and the word that gives each new task a state of its own. The words of the
// generator are never all 0, so such a state did not start.
typedef struct {
    uint64_t words[4], split;
} RandomState;

// Where a task waits: nowhere when it runs or was never scheduled, in the line of the tasks that can run, for a `Base.Condition`, for the end of
// another task, or for a time.
enum TaskWait { WAIT_NONE, WAIT_LINE, WAIT_CONDITION, WAIT_TASK, WAIT_TIME, WAIT_FILE, WAIT_END };

// A value of the type `Task`. `make_defined_type_tree` of `compiler/Type.gl` has the same fields. Each address is that of a value, or NULL for none.
typedef struct Task {
    int64_t state;                      // a symbol: `:runnable`, `:done` or `:failed`
    char *result;                       // what the function of the task gave, or the exception that ended it
    char *exception;                    // this exception, or `nothing`
    char *storage;                      // what the program keeps for this task, or `nothing`
    bool is_sticky;                     // whether the task stays on the thread of its maker
    char *backtrace;                    // the calls that waited at the exception
    char *code;                         // the function, until the task ends
    TaskList waiting;                   // the tasks that wait for the end of this one
    struct Task *next;                  // the task after this one in the list where it waits
    char *holder;                       // the condition or the task that has this list
    char *given;                        // the value, or the exception, that the wait gives when it ends
    int64_t wait;                       // an `enum TaskWait`
    int64_t is_exception, is_ended, has_failed, is_monitored;
    int64_t active_declaration, active_writes_declaration;     // those of the task that made this one
    struct TaskRecord *record;          // NULL before the first run of the task and after its end
    RandomState random;                 // of each task but the first one of a run
} Task;

// A block of `run_in_arena` or of `make_beside` that runs. `Machine` has the innermost one of the task that runs. `Arena.h` describes the memories.
typedef struct Block {
    struct Block *before;               // the block around it. For a record without a block, the next one of these
    struct Block *beside;               // the innermost block of `make_beside` from this one outwards, or NULL
    const char *frame;                  // an address behind the frame of the function that started the block, and before the frames of its later calls
    int64_t taken;                      // the bytes that the run took at its start
    int64_t limit;                      // the number of `search_after`, or 0
    int64_t opens_at;                   // after its arena joined: how many bytes the run took when the block gets a new one
    int64_t first_touch;                // the number of the newest touched value at its start
    int64_t first_used;                 // of `make_beside`: its new values start behind so many bytes of the page `first_page`,
    int32_t first_page, last_page;      // which can be `NO_PAGE`, and go on in the pages of its memory behind `last_page` in the chain
    uint16_t memory;                    // the number of the memory that takes the new values while this block is the innermost one
    uint16_t arena;                     // that of its open arena, or 0
    uint16_t innermost_arena;           // that of the innermost open arena from this block outwards, or 0
    bool wants_arena;                   // of `run_in_arena`
    bool is_beside;                     // of `make_beside`
    bool starts_chain;                  // of `make_beside`: the common memory has a chain of its new pages until the end of the block
} Block;

// The kinds of a result for `end_block` of `Machine`: the address of a value, and a value without a reference.
enum { END_ADDRESS = -1, END_PLAIN = 0 };

// The words of the machine that belong to the task that runs. `Machine` describes them.
typedef struct {
    Handler *handler;
    int64_t active_declaration, active_writes_declaration;
    const ThrowsRecord *active_throws;
    const MeasureRecord *active_measures[MEASURE_GROUP_COUNT];
    const ConstantRecord *active_constants;
    int64_t stop_delays;
    Block *blocks;
} TaskWords;

// What a task has outside of the memory of the run: its stack, and the words of the machine that belong to it. A switch between two tasks saves the words
// of the one and takes those of the other.
typedef struct TaskRecord {
    Task *task;                         // NULL for the first task until something asks for it
    char *place;                        // the stack pointer where a task that does not run continues
    CallStack stack;
    char **table;                       // the program table of the code that waits
    Handler base;                       // takes the exception that leaves the function of the task
    TaskWords words;
    ScopedChange *changes;
    int64_t change_count, change_room;
    TouchedList touched;                // of a task that does not run
    bool is_checked;                    // the check of the touched values started, which follows an exception that left the function of the task
    const char *const *entry_stack;
    int64_t wake_time;                  // of a task that sleeps, on the clock of `read_clock`
    int file;                           // the open file that a task waits for
    int64_t events;                     // the events of `poll` that end this wait, and after it those that came, or an error below 0
    Call *call;                         // in a traced run: the innermost open call of the task
    struct TaskRecord *before, *next;
    int64_t first_held, held_count;     // in a search: the values that the words of the stack point into, in the list of the held values
} TaskRecord;

// The tasks of a run. The first two words are the line, a `TaskList`.
typedef struct TaskLine {
    Task *first, *last;
    TaskList sleeping;                  // the tasks that wait for a time, in the order of their times
    TaskList polling;                   // the tasks that wait for an open file, in the order of their calls
    TaskList ending;                    // the tasks whose functions the process calls at the end of the run, the last one first
    int64_t look_time;                  // when the run looked at the files of these tasks for the last time, on the clock of `read_steady_time`
    int64_t test_time;                  // what the clock of a test shows, in nanoseconds since 1970, or 0 for a run with the clocks of the system
    struct TestFolder *folder;          // the files of a test, from its first use of one on
    RandomState random;                 // of the first task of the run
    TaskRecord *current;
    TaskRecord first_record;            // of the task that the run starts with
    TaskRecord *records;                // of each other task that started and did not end
    TaskRecord *free;                   // without a task
    TaskRecord *ended;                  // of a task that ended and still runs its last function
    char **table;                       // the program table that each task starts with, or NULL for that of the code that starts it
    const int64_t *types;               // the numbers of the types that `make_task_object` and an exception need, in the order of `enum ExceptionType`
} TaskLine;

// What the code of a program needs from its process. `Machine.c` and `compiler/LlvmHelper.gl` describe it.
typedef struct Machine {
    char *next, *end;                   // the free part of the region
    void (*stop)(char **table, int64_t fault, int64_t first, int64_t second);      // it does not return
    char *(*allocate)(char **table, int64_t size);
    void (*grow)(char **table, Array *array, int64_t size);
    Array *(*copy)(char **table, const Array *array, int64_t size);
    Text *(*make_text)(char **table, const Array *bytes, int64_t type);
    int (*compare)(const void *bytes, const void *other, size_t count);
    void *(*find_c_function)(char **table, int64_t slot, const char *library, const char *name);
    // Only the code of a traced run uses these three.
    char **(*start_call)(char **table, Call *call, int64_t slot, const char *arguments, const char *result);
    void (*end_call)(char **table, Call *call);
    void (*note_write)(char **table, char *object, int64_t index, int64_t type);
    // `fix_address!`, `free_address!` and `GC.gc()` use these three, and a `ccall` with the address of a text or an array the fourth.
    void (*fix_address)(char **table, char *value);
    void (*free_address)(char **table, char *value);
    void (*search)(char **table);
    void (*note_c_address)(char **table, char *value);
    // `objectid` of an array or of a struct that can change uses this one.
    int64_t (*compute_object_number)(char **table, char *value);
    // A call with values of open types uses this one. It gives the entry of the method that wins for the types of the values.
    char *(*select_method)(char **table, int64_t select, int64_t methods, const int64_t *types, int64_t count);
    // `===` with two values of open types uses this one.
    bool (*is_same_value)(char **table, const char *value, const char *other);
    // `hasmethod` with `typeof` of a value of an open type uses this one. It says whether a method wins for the types.
    bool (*has_method)(char **table, int64_t select, int64_t methods, const int64_t *types, int64_t count);
    // `^` of a `Float64`, of a `Float32` and of a whole number with `bits` bits uses these three, but for some exponents that are written as
    // numbers. They end the run for an exponent that the language does not compute.
    double (*compute_float_power)(char **table, double x, int64_t n);
    float (*compute_single_power)(char **table, float x, int64_t n);
    int64_t (*compute_whole_power)(char **table, int64_t x, int64_t n, int64_t bits);
    // A symbol, `:name` or `Symbol(text)`, uses this one. It gives the symbol of a text, or ends the run for a text with a byte 0.
    const Text *(*find_symbol)(char **table, const Text *text);
    // Each check of the code counts down the word, and calls the function when the word goes below 0.
    int64_t checks_left;
    void (*arrive_at_check)(char **table);
    // `objectid` of a value of an open type uses this one.
    int64_t (*compute_open_object_id)(char **table, char *value);
    // The declaration `!outside_effect` or `same_result` that is active in the run, or 0: the slot of the method that declares, and the number of
    // the fact times `CONDITION_PLACE_UNIT`. At the safety level 2, the code of a method that declares one of them and of a test writes the word
    // at its start and writes the old value back at its end, and the code of a C function without the pure declaration ends the run when the
    // word is not 0. `objectid` of a value that can change and a read of the value of a `WeakRef` end the run when the fact is `FACT_SAME_RESULT`.
    // A test that declares nothing about its effect can print, so its word is this number below 0.
    int64_t active_declaration;
    // The same for the declaration of what a method changes, `!writes` or `writes`. `GC.gc`, `fix_address!`, `free_address!` and `objectid`
    // of a value that can change end the run when the word is not 0.
    int64_t active_writes_declaration;
    // The code of a method that declares what it changes uses this one, at the safety level 2. It gives a number of the content of the value
    // at `value`, which has the type with the number `type`: of the value itself and of each value that it reaches. `skipped` has `count`
    // pairs of the type number of a struct and the place of a field, from 0, that the number does not read. `declared` has `declared_count`
    // pairs of a type number and the address of a value. The number is 0 when the value reaches an object that one of these values reaches,
    // and it is not 0 in each other case.
    uint64_t (*compute_content)(char **table, int64_t type, const char *value, const int64_t *skipped, int64_t count, const int64_t *declared,
                                int64_t declared_count);
    // `try` and `throw` use these four: the handler of the last `try` that waits, the function that throws, the exception of the last throw, or
    // NULL after a fault, and the function that gives this exception to a `catch` or a `finally`. It makes the exception of a fault. `types`
    // has the numbers of the types that it needs, in the order of `enum ExceptionType` of `Machine.c`.
    Handler *handler;
    void (*throw_exception)(char **table, char *exception);   // it does not return
    char *exception;
    char *(*take_exception)(char **table, const int64_t *types);
    // For each group of methods, the record of the newest call of a method of the group with a measure that did not end yet, or 0. A method is
    // in the group of its slot modulo `MEASURE_GROUP_COUNT`. At the safety level 2, the code of a method that declares `ends` has a record in
    // its frame. The code writes the address of its record at its start, after the check of the measure, and writes the old value back at its
    // end. An exception that leaves the call takes the record away.
    const MeasureRecord *active_measures[MEASURE_GROUP_COUNT];
    // The record of the newest call that did not end yet of a method that declares which exceptions can leave it, or 0. At the safety level 2,
    // the code of such a method writes the address of its record after the check of each `requires`, and writes the old value back at its end.
    // An exception that leaves the call takes the record away, and ends the run when the declaration does not name its type.
    const ThrowsRecord *active_throws;
    // A tuple in the place of an open type uses these three. The first one makes it from `count` values of open types. The second one gives the
    // place of the part `index`, and the third one gives the part as a value of an open type.
    char *(*make_tuple)(char **table, int64_t type, int64_t count, char *const *values);
    const char *(*find_part)(char **table, const Tuple *tuple, int64_t index);
    char *(*take_part)(char **table, const Tuple *tuple, int64_t index);
    // A `finally`, and a `catch` with `rethrow()` or `catch_backtrace()`, copy the list of the last throw into the frame of their function. The list ends
    // at this function. The next two functions add the calls that wait for it. `rethrow` throws an exception with such a list. `make_backtrace` makes the
    // value of `catch_backtrace()`, whose type has the number `type`, and it holds the numbers of the list in an array of the type `array_type`.
    WaitingCalls *thrown_calls;
    void (*rethrow)(char **table, char *exception, const WaitingCalls *calls);     // it does not return
    char *(*make_backtrace)(char **table, const WaitingCalls *calls, int64_t type, int64_t array_type);
    // `with` and the read of a scoped value use these three. The number of a scoped value is that of the slot of its first value. The end of a `with`
    // gives back what its changes replaced, and an exception that leaves it does so too.
    ScopedValues *scoped_values;
    void (*set_scoped_value)(char **table, int64_t slot, char *value);
    void (*leave_scoped_values)(char **table, int64_t count);
    // `popfirst!` of an array whose elements have no place for the number of the dropped ones moves the other elements with it.
    void *(*move_bytes)(void *target, const void *source, size_t count);
    // A text with values in it, `"$a: $b"` or `string(a, b)`, uses this one. It gives the text of the parts, and it changes them.
    Text *(*join_parts)(char **table, TextPart *parts, int64_t count, int64_t type);
    // `Vector{T}(undef, count)` uses the next one. It gives an array with `count` elements of `size` bytes, or throws for a bad count. Each element is
    // 0, or `filler` when this is not NULL. An element whose first address is 0 has no value yet, and the code throws when it reads it.
    Array *(*make_undefined_array)(char **table, int64_t type, int64_t count, int64_t size, const char *filler);
    // `rem` of two floats uses the next one.
    double (*compute_float_rest)(char **table, double x, double y);
    // The use of a field whose struct the compiler does not know, such as `item.size`, uses the next three. `slot` is the slot `field size` of the
    // name, and `value` is a value of an open type. `find_field` gives the address of the field in the value, and `read_field` gives the value of
    // the field as a value of an open type. `write_field` writes the value `new_value` of an open type, and changes it into the type of the field as
    // `convert` of Julia does, with the `types` of `convert_value`. It gives the value that the field then has. A value without the field throws a `FieldError`.
    // `read_field` gives the part of a tuple with names, as `take_named_part` does.
    char *(*find_field)(char **table, int64_t slot, char *value);
    char *(*read_field)(char **table, int64_t slot, char *value);
    char *(*write_field)(char **table, int64_t slot, char *value, char *new_value, const int64_t *types);
    // The part of an open tuple with the name `name`, which is a symbol, as a value of an open type. The run ends when no part has the name.
    char *(*take_named_part)(char **table, const Tuple *tuple, const Text *name);
    // The code of a method that declares `!makes` or `makes` uses this one, at the safety level 2, at its start and at each end. It gives the bytes that
    // the run took for its values until now. A search for free memory does not change the number, and an array that grows in its place counts as one that moves.
    // It leaves out the bytes of the code that `run_beside_method` runs.
    int64_t (*count_memory)(char **table);
    // `unsafe_string` uses this one. It gives a text with `count` bytes at an address of C, or without a count with those before the first byte 0.
    Text *(*copy_c_text)(char **table, const char *address, bool has_count, int64_t count, int64_t type);
    // The functions of the tasks use these seven. `types` has the numbers of the types that they need, in the order of `enum ExceptionType` of
    // `Machine.c`. An address of a value is NULL when a function gave none.
    Task *(*make_task)(char **table, char *function, const int64_t *types);
    Task *(*get_current_task)(char **table, const int64_t *types);
    void (*schedule_task)(char **table, Task *task, char *value, bool is_exception, const int64_t *types);
    void (*yield_task)(char **table);
    void (*wait_for_task)(char **table, Task *task, const int64_t *types);
    char *(*wait_for_notice)(char **table, TaskList *condition);
    int64_t (*notify_tasks)(char **table, TaskList *condition, char *value, bool wakes_all, bool is_exception);
    // The functions of the clock use these three.
    void (*sleep_task)(char **table, Task *waiter, double seconds, char *value, const int64_t *types);
    double (*read_time)(char **table);
    int64_t (*read_clock)(char **table);
    // `Base._wait2` and `errormonitor` use these two.
    void (*add_waiter)(char **table, Task *task, Task *waiter, const int64_t *types);
    void (*monitor_task)(char **table, Task *task);
    // Only the process uses this one.
    TaskLine *tasks;
    // How many `finally` blocks and calls of `disable_sigint` the task that runs is in. A stop by a person waits while it is not 0. The code of a `try`
    // keeps the number at its start and writes it back when it takes an exception.
    int64_t stop_delays;
    // An operation of the language on values of open types, such as `a + b` with `a::Any`, uses these three. `operation` is a number of
    // `runtime/OpenOperation.h`, and `types` has the numbers of the types of its `enum LanguageType`. `compute_operation` gives the result as a value of an
    // open type, and `test_operation` gives 0 or 1. The first one gives NULL, and the second one a number below 0, when a method of the program or a tree of
    // the language computes the operation. `convert_value` gives the value for a place with a type.
    char *(*compute_operation)(char **table, int64_t operation, char *first, char *second, char *third, const int64_t *types);
    int64_t (*test_operation)(char **table, int64_t operation, char *first, char *second, const int64_t *types);
    char *(*convert_value)(char **table, int64_t type, char *value, const int64_t *types);
    // `print` and `println` use the next one. It gives the texts of the parts, which it changes, and a line end after them to `take_output`. It ends the run
    // when `active_declaration` is above 0.
    void (*print_parts)(char **table, TextPart *parts, int64_t count, int64_t has_line_end);
    // The code of a method that can break the condition of a struct uses these two, at the safety level 2. The function puts a value into the list before the
    // method changes it, with an address in the frame of the method. The end of the method checks the values that are newer than its start, and takes them out. A
    // `catch` does so for the calls that the exception left: the values that are newer than its `try`, with an address in the frames of these calls.
    TouchedValues *touched_values;
    int64_t (*touch_value)(char **table, int64_t *mark, const TouchedCondition *condition, char *value);
    // `parse` and `tryparse` use this one. It writes the number in the text to `word`. For a text without such a number it gives false when `can_miss` is
    // true, and it ends the run else.
    bool (*parse_number)(char **table, const Text *text, int64_t kind, int64_t bits, bool can_miss, int64_t *word);
    // A method gives no value with a broken condition to another method. This one says whether arguments are or hold the value of an entry.
    int64_t (*is_given)(char **table, const TouchedValue *entry, const int64_t *values, int64_t count, int64_t uncounted);
    // The test of a value of an open type for a type such as `Box{<:Item}` uses this one. It says whether the first type is below the second one.
    bool (*is_subtype)(char **table, int64_t type, int64_t other);
    // A place needs a value of another type than the one that the code gives, and a method of `convert` can change it. The function that writes the place then changes nothing and gives NULL, and
    // `needed_type` is the type of the place. The code calls the method of the language `%placed` with this type and the value, and then the function again. `needed_value` is the index of
    // the value in the list of values of `make_struct` and `collect_values`.
    const TypeDescription *needed_type;
    // The random numbers use the next three. `draw_number` gives a number from `first` to `last`. `fill_array` writes random elements into a new array: those
    // of `values`, or without it floats into an array of floats, and else numbers from `first` to `last`. `types` is that of the tasks.
    int64_t (*draw_number)(char **table, int64_t first, int64_t last, const int64_t *types);
    void (*fill_array)(char **table, Array *array, const Array *values, int64_t first, int64_t last, const int64_t *types);
    void (*seed_numbers)(char **table, int64_t seed);
    // `call_system` uses the next one. `call` is the number of a function of Linux for files. The result is its number, or that of its error below 0.
    int64_t (*call_system)(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other);
    int64_t needed_value;
    // Before a write of `value` into the value `owner`, `keep_reference` gives what the write puts there: the value or its copy. `run_in_arena`, `make_beside`, `place_beside`,
    // `search_arena` and `set_search_limit!` use the next four and the entry 186.
    // `end_block` gets the address of the result, and the number of its type when it is a struct or a tuple with references, `END_ADDRESS` for one address, and `END_PLAIN` for a
    // value without a reference.
    char *(*keep_reference)(char **table, const char *owner, char *value);
    void (*start_arena_block)(char **table, int64_t limit);
    void (*start_beside_block)(char **table, const char *owner);
    void (*end_block)(char **table, char *result, int64_t type);
    void (*search_arena)(char **table);
    // The methods of `write` for an `IOBuffer` use the next one. It adds the bytes of a text to the end of an array of bytes.
    void (*append_text)(char **table, Array *array, const Text *text);
    // The size of `region` in a run with pages. The check of a write reads it with `region`.
    int64_t region_size;
    // The print of a value of an open type uses the next three. `runtime/ShownValue.h` describes them.
    char *(*read_part)(char **table, char *value, int64_t index);
    int64_t (*describe_value)(char **table, int64_t question, const char *value, int64_t index);
    const TypeDescription *(*get_part_type)(char **table, const TypeDescription *type, int64_t index);
    // The check of a write, in a program that uses `run_in_arena`. While a block is open, this is the address of the numbers of the memories of all pages, and else NULL. The code
    // calls the entry `keep_reference` only while a block is open. The entry looks here for the memories of the value and of its new owner, and calls the function only when they are
    // different and the value has not the common one. The entry `region` has the address of the first page.
    const uint16_t *page_memories;
    // The functions that find a field by its name, such as `getfield(x, name)`, use the next four. `name` is the symbol of a name that is a value, or NULL: then
    // `slot` is the slot `field size` of the name. `take_called_field` gives the field as `enum CalledField` says. `write_called_field` writes a value of an
    // open type and gives NULL. For a value that has not the type of the field, it writes nothing and gives this type. With `types`, it does what `write_field` does.
    // `ask_fields` answers an `enum FieldQuestion` about the type `asked`, or about a value. `list_field_names` gives an open tuple with the names of all fields of a type, as
    // symbols, or with the names of the properties of the value `asked`. The names of the parts of a tuple are their numbers, of the type `number_type`.
    char *(*take_called_field)(char **table, int64_t slot, char *value, const Text *name, int64_t form);
    const char *(*write_called_field)(char **table, int64_t slot, char *value, const Text *name, char *new_value, const int64_t *types);
    int64_t (*ask_fields)(char **table, int64_t slot, int64_t question, const char *asked, const Text *name);
    char *(*list_field_names)(char **table, int64_t slot, const char *asked, int64_t tuple_type, int64_t symbol_type, int64_t takes_value, int64_t number_type);
    // `getfield(x, i)` and `isdefined(x, i)` with a number use the next one. It gives the field at this place, as `enum FieldUse` says: as a value of an open type, as
    // its address, or NULL for a field that Julia calls undefined, or as the symbol of its name. `slot` is the slot `field ()`.
    char *(*take_field_at)(char **table, int64_t slot, char *value, int64_t number, int64_t use);
    // The code of a method with type parameters that compiles one time for each type uses the next six. `make_type` gives the number of the type of a form of
    // `MadeType.h`, in which the type parameters have the types at `types`. `make_struct` gives a struct of a type from the `count` values of its first fields, which are
    // values of open types, with the `types` of `convert_value`. When a field has no value, the value `nothing` stands behind them. `make_array` gives an array of a type with some elements without a value, and `collect_values` one with some values.
    // For a list from a rule whose elements only the run knows, `collect_values` gets the type of an empty list as a negative number, and the array with the elements as `values`.
    // `selected_types` has the types that the last selection of a method found for its type parameters, a 0 for one without a type, or it is NULL.
    int64_t (*make_type)(char **table, const int64_t *form, const int64_t *types);
    char *(*make_struct)(char **table, int64_t type, char *const *values, int64_t count, const int64_t *types);
    Array *(*make_array)(char **table, int64_t type, int64_t count, char *nothing);
    Array *(*collect_values)(char **table, int64_t type, char *const *values, int64_t count, const int64_t *types);
    // `holds_value` says whether a value is one of a type.
    const int64_t *selected_types;
    bool (*holds_value)(char **table, int64_t type, const char *value);
    // A loop over a value of an open type, and `a, b = value`, use this one. It gives the next element of the value, or NULL after the last one. `place` starts with a 0. The run
    // throws when the value does not have its element `needed`, which is 0 in a loop. `types` is that of the operations.
    char *(*iterate_value)(char **table, char *value, int64_t *place, int64_t needed, const int64_t *types);
    // The entries 171, 172, 177 and 178 are empty.
    void *more_empty_entries[2];
    // `hash` of a value of an open type, which `test_operation` does not leave to a method of the program. For an array or a tuple, it is the start for the tree of the elements.
    int64_t (*compute_open_hash)(char **table, char *value, int64_t seed, const int64_t *types);
    // A use such as `item.size` whose struct can have an own `getproperty` or `setproperty!` uses these three. `list` is the slot of its block
    // `properties getproperty(Item, Symbol) where {.size}`, and `name` the symbol of a name that is a value, as a value of an open type, or NULL. Without a `new_value`,
    // `take_property` gives the field of a plain struct, or the part of a tuple with names, as a value of an open type. With one, it writes the field and gives the value that the field then has.
    // `property_method` is NULL then. Else it is the entry of the own method, and `property_name` the second value for it.
    char *(*take_property)(char **table, int64_t list, char *value, char *name, char *new_value, const int64_t *types);
    char *property_method;
    char *property_name;
    void *last_empty_entries[2];
    // A tuple such as `(steps..., step)` uses this one. It makes a tuple in the place of an open type from `count` values of open types. A value whose place in
    // `are_lists` has a 1 gives its elements, and each other value is one part. `types` is that of the operations.
    char *(*collect_tuple)(char **table, int64_t type, int64_t count, char *const *values, const int8_t *are_lists, const int64_t *types);
    // A call that no method takes uses this one. It gives the function that the code calls in place of a method, with the values of the call. This function
    // throws the `MethodError`. `kind` says what the number `first` is, and `count` is the count of the values, or -1 minus it when a value has a wrong type.
    char *(*refuse_call)(char **table, int64_t kind, int64_t first, int64_t count, int64_t called);
    // An array such as `Item[first, rest...]` uses this one. It makes an array of a type with the parts that `collect_tuple` gives to a tuple, and changes each one into the
    // type of the elements. The type is 0 for `[first, rest...]`, where the values give it, and `empty` is the type of the array when no list has an element.
    Array *(*collect_list)(char **table, int64_t type, int64_t empty, int64_t count, char *const *values, const int8_t *are_lists, const int64_t *types);
    // A tuple with names such as `(; width = 3, options...)` uses this one. `names` has the symbol of each value that is no list. The number of a list is 1 and the count of its first parts that
    // the new tuple does not get.
    char *(*collect_names)(char **table, int64_t type, int64_t count, char *const *values, const int8_t *are_lists, const Text *const *names, const int64_t *types);
    // `NamedTuple{names}(values)` uses this one. `tuple_type` is the type `Tuple`, which `names` must have.
    char *(*name_values)(char **table, int64_t type, int64_t tuple_type, const char *names, char *values, const int64_t *types);
    // A call and a `hasmethod` whose methods can have a tuple type at the place of a value of an open type use these two in the place of `select_method` and `has_method`. The addresses of
    // the values stand behind the types.
    char *(*select_by_parts)(char **table, int64_t select, int64_t methods, const int64_t *types, int64_t count);
    bool (*has_method_by_parts)(char **table, int64_t select, int64_t methods, const int64_t *types, int64_t count);
    // `set_search_limit!` uses this one. It gets the bytes that the run takes between two searches of the common memory, or 0. The entry 189 is empty.
    void (*set_search_limit)(char **table, int64_t size);
    // `new{typeof(a), typeof(b)}(a, b)` uses this one: `make_type` for `count` type parameters.
    int64_t (*make_computed_type)(char **table, const int64_t *form, const int64_t *types, int64_t count);
    // `Base._empty_items!` of the library uses this one. The elements of the array from `first` to `last` get no value, and the array has `count` elements then.
    void (*empty_items)(char **table, char *items, int64_t first, int64_t last, int64_t count, char *nothing);
    void *empty_entry_before_questions;
    // The questions about a type that only the run knows, such as `supertype(T)`, use the next one. `runtime/TypeQuestion.h` describes it.
    int64_t (*ask_type)(char **table, int64_t question, const char *asked, const char *other);
    // The next one makes the array of `subtypes(T)` or of `list_argument_types(f, place)`, or that of `uniontypes(T)` for the slot 0.
    char *(*list_types)(char **table, int64_t slot, const char *asked, int64_t array_type, int64_t element_type);
    // The use of a computed constant reads the first word, a list with an address for each slot, and calls the method of the constant when the address is NULL. The method
    // uses the two others. `start_constant` puts its record in the frame into the list of the computations, and ends the run when the same one waits already. `keep_constant`
    // gives the constant its value, and says where the value lies from now on.
    char **constants;
    void (*start_constant)(char **table, int64_t slot, ConstantRecord *record);
    char *(*keep_constant)(char **table, int64_t slot, char *value);
    // Only the process uses the rest.
    TakeOutput *take_output;            // what the process does with the text of a print, or NULL when it goes nowhere
    TakeOutput *take_error_output;      // the same for the text that a program writes to `stderr`
    Text **names;                       // those of the program that runs, which the print reads
    int64_t name_count;
    Text **field_names;
    char *region;
    char *missing_entry;                // as in its `Program`
    void (*leave)(void);
    uint32_t object_count;              // the last number of `objectid` that the run gave, or 0
    void (*switch_task)(char **table, TaskRecord *next);
    ConstantValues *constant_values;
    const ConstantRecord *active_constants;     // the innermost computation of the task that runs, or NULL
    Block *blocks;                      // the innermost block of `run_in_arena` or of `make_beside` of the task that runs, or NULL
} Machine;

// Gets a type whose name decides something in a run, because the result of a test then depends on this name. It is NULL for a print, whose text is no part of a result.
typedef void RecordName(char **table, int64_t type);

// Whether a type is a `Pair{A,B}`, a `Dict{K,V}` or an `IdDict{K,V}` of the library, by its name. The first two fields of a pair have its two types, and those of a dictionary
// are the array of its keys and the array of its values. `record` gets the type when its name decides.
static inline bool is_entry_type(char **table, int64_t type, const JuliaPart *part, RecordName *record) {
    if ((part->kind != VALUE_STRUCT && part->kind != VALUE_MUTABLE_STRUCT) || part->count < 2) return false;
    Text *const *names = ((const Machine *)table[0])->names;
    const Text *name = names ? names[type] : NULL;
    if (!name) return false;
    if (record) record(table, type);
    if (part->kind == VALUE_STRUCT) return name->count > 5 && memcmp(name->bytes, "Pair{", 5) == 0;
    return name->count > 7 && (memcmp(name->bytes, "Dict{", 5) == 0 || memcmp(name->bytes, "IdDict{", 7) == 0);
}

// The number of the dimensions of an array with a size, such as 2 for a `Matrix{Int}`, or 0 for a value of each other type, also for a `Vector{Int}`.
static inline int64_t count_dimensions(const TypeDescription *description) {
    return is_array_struct(description) && find_julia_part(description)->kind == VALUE_STRUCT ? find_braces_part(description)->parts[1].type - PART_VALUE_NUMBER_START : 0;
}

// The size of such an array in each dimension, which is its second field.
static inline const int64_t *get_array_size(const JuliaPart *part, const char *value) { return (const int64_t *)(value + part->fields[2]); }

// Whether the print of an array does not show the type of its elements, because each element shows it, as `typeinfo_implicit` of Julia says.
static inline bool is_implicit_type(char **table, int64_t type, RecordName *record) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind == VALUE_ARRAY) return is_implicit_type(table, part->count, record);
    if (count_dimensions((const TypeDescription *)table[type])) return is_implicit_type(table, part->fields[1], record);
    if (is_entry_type(table, type, part, record)) return is_implicit_type(table, part->fields[1], record) && is_implicit_type(table, part->fields[3], record);
    if (part->kind != VALUE_TUPLE && part->kind != VALUE_NAMED_TUPLE)
        return part->kind == VALUE_INT || part->kind == VALUE_FLOAT64 || part->kind == VALUE_CHAR || part->kind == VALUE_SYMBOL || part->kind == VALUE_TEXT || has_one_value(table, type);
    for (int64_t index = 0; index < part->count; index++)
        if (!is_implicit_type(table, part->fields[2 * index + 1], record)) return false;
    return true;
}

// `compiler/LlvmHelper.gl` has the same numbers for the second to the seventh, for `FAULT_FLOAT` and `FAULT_SQRT`, for the three before
// `FAULT_SYMBOL`, for `FAULT_DECLARES`, for `FAULT_TEXT_BOUNDS`, for `FAULT_ARGUMENT`, for `FAULT_UNDEFINED`, for `FAULT_VARIABLE` and for `FAULT_FIELD_BOUNDS`. The code and the machine give these numbers to `stop`:
//   FAULT_INDEX, FAULT_TEXT_BOUNDS, FAULT_TEXT_INDEX   the index, and the address of the array, of the tuple or of the text
//   FAULT_NUMBER                                       the number, and the number of `make_conversion_number` for the function of Julia that
//                                                      throws the exception and for the two types
//   FAULT_FLOAT                                        the bits of the float as a `Float64`, and two times the place of the other type after
//                                                      `FIRST_TYPE`, where `Bool` stands after the whole numbers, and 1 more for a `Float32`
//   FAULT_SQRT                                         the bits of the float as a `Float64`, and 1 for a `Float32`
//   FAULT_EXPONENT, FAULT_FLOAT_EXPONENT               the exponent
//   FAULT_CODE_POINT, FAULT_CHARACTER                  the code point, or the bits of the character
//   FAULT_METHOD                                       the address of the text of the reason, or 0 when the machine has it. The code does not give it to
//                                                      `stop`, but calls the function that `refuse_call` gives
//   FAULT_TYPE                                         the address of the value, and the number of the type that it needs, below 0 for a condition
//   FAULT_ARGUMENT                                     which argument Julia refuses: a number of `enum BadArgument`
//   FAULT_FIELD                                        the number of the type without the field, and the address of the symbol of the field
//   FAULT_UNDEFINED                                    the number of a struct and the slot of the name of its field, or a number of `enum UndefinedRead`
//   FAULT_VARIABLE                                     the address of the name of a variable without a value: a constant text of the code, or a symbol. The second number is
//                                                      1 for a type parameter that the call leaves without a type
//   FAULT_LANGUAGE_LIMIT                               0, because the machine has the text of the reason
//   FAULT_MAINTAINS                                    the slot of the method, and the slot of the condition times `CONDITION_PLACE_UNIT`, and the address of
//                                                      the value, whose print is the text of the fault
//   FAULT_NO_NUMBER, FAULT_OVERFLOW                    the same: the text of the exception is the reason
//   FAULT_NOT_YET                                      the address of the text of the reason
//   FAULT_FIELD_BOUNDS                                 the number of a field that the value does not have, and the address of the value. For a type, the negative address of its description
//   FAULT_FILE                                         0 and 0: a test that did with a file what no test can do, an `exit`, or a C function that ended the process, and the machine has the text
//   FAULT_CONSTANT                                     the slot of the method of a computed constant, and a number of `enum ConstantFault`. The fault has the sum: the number
//                                                      times `CONDITION_PLACE_UNIT`, and the slot
// The fault that a run gives has the number of the elements, of the parts or of the bytes in place of an address.
// `FAULT_DECLARES` is a run that broke the declaration of a method. Its first number is the word of the declaration in the machine. For a
// method that changed an argument which it declares to keep, the place of this argument times `DECLARATION_ARGUMENT_UNIT` times
// `CONDITION_PLACE_UNIT` is added, and the second number is 0. Else the second number is the address of the name of the function that the run
// called: a C function, or a function of the language that changes the memory of the run. For a method that an exception left which its
// declaration does not name, the second number is the address of the name of the type of the exception. For a `same_result`, 0 as the second number
// says that the run read the value of a `WeakRef`. `FAULT_THROWN` has the address of an exception that no
// `catch` took, whose print is the reason. The fault that a run gives has the number of its type in place of the address. All tuples have one number, so
// for a tuple the text starts with the name of its type, and the size of this name times `CONDITION_PLACE_UNIT` is added to the number.
enum FaultKind { FAULT_ERROR = 1, FAULT_INDEX, FAULT_DIVISION, FAULT_NUMBER, FAULT_EMPTY_ARRAY, FAULT_REQUIRES, FAULT_PROVIDES, FAULT_MEMORY,
             FAULT_C_FUNCTION, FAULT_UNKNOWN_FUNCTION, FAULT_NOT_FIXED, FAULT_FLOAT, FAULT_SQRT, FAULT_EXPONENT, FAULT_CODE_POINT, FAULT_CHARACTER,
             FAULT_TEXT_INDEX, FAULT_SYMBOL, FAULT_DECLARES, FAULT_THROWN, FAULT_TEXT_BOUNDS, FAULT_METHOD, FAULT_FLOAT_EXPONENT,
             FAULT_STACK, FAULT_VARIABLE, FAULT_TYPE, FAULT_NO_VALUE, FAULT_ARGUMENT, FAULT_UNDEFINED,
             FAULT_FIELD, FAULT_LANGUAGE_LIMIT, FAULT_NULL_ADDRESS, FAULT_WAIT, FAULT_NOT_YET, FAULT_MAINTAINS, FAULT_NO_NUMBER, FAULT_OVERFLOW,
             FAULT_FIELD_BOUNDS, FAULT_FILE, FAULT_CONSTANT };
// What a run did with a computed constant that it can not do: its computation needed its own value, the run wrote into the value, or the value has a task that did not end.
enum ConstantFault { CONSTANT_NEEDS_ITSELF = 1, CONSTANT_IS_WRITTEN, CONSTANT_HAS_TASK };
// What a program read before its first write, when the code does not give a field: an element of an array, a field whose text the machine has, or an element or a field
// whose `UndefRefError` the program threw itself.
enum UndefinedRead { UNDEFINED_ELEMENT, UNDEFINED_FIELD = -1, UNDEFINED_THROWN = -2 };
// The step 0 of a loop, a count of elements that is negative or too large, an index of an array that is no whole number, whose text the machine has, and a type
// without a definite number of fields, as an abstract type.
enum BadArgument { ARGUMENT_STEP = 1, ARGUMENT_COUNT, ARGUMENT_INDEX, ARGUMENT_FIELDS, ARGUMENT_NO_VALUE };
// The number `first` of `refuse_call`: the address of the called value, which is the first value then, the address of the text of the reason, or the slot of the block
// of a call that no method fits. `compiler/LlvmHelper.gl` has the same numbers.
//
// With the address of a text, the number `called` says what the text of `showerror` names: the slot of the block of the call, or minus the slot of the type of a called
// value that has no method. For `REFUSED_CONVERSION` it is the slot of the type into which Julia can not change the value. For `REFUSED_LIST` it is the
// address of the open tuple with the values of the call, `first` is the slot of the block, and `count` is 1 for a function with the name `map`, and else 0. It is 0 for the two
// others.
//
// `REFUSED_KEYWORDS` is for the call of a value with keywords. `first` is the address of the list of the values, the called one first, `count` is their count, and `called` is the address
// of the tuple with the keywords, or 0 for a call without keywords that a closure with an argument such as `rest...` refuses. `CALL_WITH_KEYWORDS` has the same numbers and asks for the entry
// of the called value for such a call, so only a value without this entry refuses it. A `count` below 0 says that a constructor with keywords and any number of values can take the
// call, which the language does not have yet for a type that only the run makes. `CALL_WITH_LIST` asks in the same way for the entry for this count of values, for a call without keywords.
//
// `REFUSED_LIST_WITH_NAMES` is `REFUSED_LIST` for a call with keywords whose names only the run knows: `count` is the address of the tuple with them. The high 32 bits
// of `first` are the slot of the called type when the names of the block have only the numbers of its type parameters, and 0 else.
enum RefusedCall { REFUSED_VALUE = 1, REFUSED_TEXT, REFUSED_SELECTION, REFUSED_CONVERSION, REFUSED_LIST, REFUSED_KEYWORDS, CALL_WITH_KEYWORDS, REFUSED_LIST_WITH_NAMES, CALL_WITH_LIST };

// The marks in the place of the count in a list of calls: the entry for each count without an entry of its own, and the entry for each call with keywords. `CALL_WITH_FEWER` has no entry:
// Julia has more constructors for the type than the library. `CALL_WITH_MANY` is the entry of a function without `...` that has a method for so many values that a call with a list has no branch
// for their count. It takes only the counts of its methods.
enum CallMark { CALL_WITH_EACH_COUNT = -1, CALL_WITH_NAMES = -2, CALL_WITH_FEWER = -3, CALL_WITH_MANY = -4 };

// The first number of a broken condition is the slot of the method, and the place of the condition in its part times this number. The first
// number of a broken declaration is the slot of the method, and the place of the declaration times this number: the number of the fact, and
// `DECLARATION_ARGUMENT_UNIT` times the place of the argument that the run changed, or 0.
#define CONDITION_PLACE_UNIT ((int64_t)1 << 32)
enum { DECLARATION_ARGUMENT_UNIT = 256 };
// The numbers of the facts that a method gives the same result each time, that no exception leaves it and that it makes no value, as in `compiler/Summary.gl`.
enum { FACT_SAME_RESULT = 4, FACT_THROWS_NOTHING = 5, FACT_MAKES_NOTHING = 7 };

// Why the last run ended, as data: the kind of the fault, two numbers, a text, the calls that waited, and the tasks when each one waits for another one.
// The text is that of `error`, the value of a broken `provides`, or what a fault of the language says. Whoever shows the fault writes its reason from this data, with the names of the program that it has.
typedef struct {
    int64_t kind, first, second;
    const char *text;
    int64_t size;
    WaitingCalls calls;
    WaitingTasks tasks;
} Fault;

// Calls a function of one signature from outside of the language.
typedef void SignatureCode(char **table, const char *function, void *result, const void *arguments);

// How a call ended. A test passes when its call is complete and gives `true`. `STOPPED` is a program that ended its run, such as
// with `error` or with an index outside of an array. `UNMADE` is a run that called a function whose machine code the server could not make (`LateCode.c`).
enum Outcome { COMPLETE, PASSED = COMPLETE, FAILED, STACK_FULL, TIME_OVER, STOPPED, CRASHED, UNMADE, SIGNALLED };

// The memory that one run can use. It is the same on each machine, so that a run does not depend on the machine.
#define MEMORY_LIMIT ((size_t)4 << 30)
// The memory that each process of the server can use, which checks and compiles whole programs. A process that has more than `MEMORY_LIMIT` stops when the
// system has less than `SYSTEM_RESERVE` for it (`watch_free_memory`), so on a small machine, or in a job with a limit, it ends with a reason.
#define SERVER_MEMORY_LIMIT ((size_t)8 << 30)
#define SYSTEM_RESERVE ((int64_t)512 << 20)

Program open_program(const char *code_path, int64_t slot_count);
Program open_program_part(int file, int64_t place, int64_t size, int64_t slot_count);
Program copy_program(const Program *program);
char **copy_table(const Program *program, int64_t made_count);
static inline char **get_constant_list(char **table) { return table + PLACE_COUNT; }
static inline bool is_constant_value(const char *entry) { return (uintptr_t)entry >= CONSTANT_VERSION_LIMIT; }
void replace_code(Program *program, const char *code_path, int64_t slot_count);
void grow_table(Program *program, int64_t slot_count);
void read_entries(Program *program, int file, int64_t entry_count);
bool has_name_place(int64_t place, int64_t slot_count);
void set_name(Program *program, int64_t place, Text *name);
void read_names(Program *program, int file);
bool is_program_code(const Program *program, const char *address);
bool has_code(Program *program, int64_t offset);
const char *get_code(Program *program, int64_t offset);
char *make_room_for_late_code(Program *program, size_t size, int late_file);
const char *get_late_code(const Program *program, int64_t place);

// The memory that the processes of the tests share with the compile processes of the server, which make the code of a function at its first call (`LateCode.c`).
typedef struct Exchange Exchange;
Exchange *open_exchange(int file);
int64_t count_late_functions(const Exchange *exchange);
int64_t get_late_slot(const Exchange *exchange, int64_t index);
int64_t wait_for_late_code(Exchange *exchange, int64_t index);
int64_t get_ready_function(Exchange *exchange, int64_t number);
int64_t get_late_place(const Exchange *exchange, int64_t index);
size_t compute_late_entry_size(int64_t count);
const char *get_late_entry(const char *entries, int64_t index);
void make_late_entries(char *entries, int64_t count, const char *(*find)(int64_t index));

void prepare_calls(size_t memory_size);
// Lets each run of the process make types (`MadeType.h`), and says whether a run made one.
void allow_made_types(void);
void refuse_made_types(const char *reason);
void forget_known_types(void);
bool has_known_types(void);
void read_known_types(Program *program);
void record_made_types(void);
bool has_unnamed_need(void);
bool has_long_names(void);
void take_interrupts(void);
void take_end_signal(void);
void finish_end_signal(void);
void end_at_signal(int number);
_Noreturn void end_at_asked_signal(void);
// The code in the empty places of the table of an executable.
const char *get_missing_method(void);
// The program of the last call.
Program *get_called_program(void);
enum Outcome call_function(Program *program, int64_t caller_offset, int64_t slot, void *result, const void *arguments, int64_t time_limit);
int64_t call_end_functions(bool is_of_last_run);
bool was_stack_full(void);
// Each run after this one calls the function before its code starts, and at each way out of the run.
void follow_runs(void (*follow)(const Program *program, bool is_start));
int64_t read_processor_time(void);
int64_t read_steady_time(void);
_Noreturn void end_at_time_limit(void);
struct pollfd;
void sleep_in_run(int64_t end, struct pollfd *files, int64_t count);

Machine make_machine(size_t size, void (*leave)(void));
void set_c_address_bit(char *value);
void leave_scopes(ScopedValues *scoped, const Handler *handler);
void clear_touched_values(TouchedValues *touched);
void map_constants(Machine *machine, char **table, int index);
void clear_constants(ConstantValues *constants);
void close_constants(ConstantValues *constants);
int64_t find_constant_slot(const ConstantValues *constants, const char *address);
bool has_constant_value(int64_t slot);
void forget_constant_value(int64_t slot);
bool write_constant_fault(const Program *program, const char *address, const char *instruction, const char *const *stack);
TouchedList make_touched_list(TouchedList old);
void free_touched_list(TouchedList *list);
void hold_touched_values(char **table, const TouchedList *list);
const char *find_broken_value(char **table, int64_t *fault);
void prepare_memory(size_t size, void (*leave)(void));
void prepare_pages(size_t size, void (*leave)(void));
void set_search_threads(int64_t count);
int64_t read_count(const char *text);
void note_copy(void);
int64_t get_search_threads(void);
void set_value_print(PrintValue *print_value);
// From now on, a missing form is a `MissingFormError`, which a `catch` takes. When a handler takes it, `note` gets its fault, whose list has all calls, and the address behind the
// call that came to the form.
typedef void NoteMissingForm(const Fault *fault, const char *place);
void throw_missing_forms(NoteMissingForm *note);
void set_output(TakeOutput *take_output, TakeOutput *take_error_output, void (*finish)(bool is_signal));
void finish_output(bool is_signal);

// The programs that a program starts, in `Command.c`. In a run of the server, the process takes their text as that of a print. `Main.c`
// writes these functions into `server_programs`. An executable has none of them: its programs write to its own files 1 and 2.
typedef struct {
    int (*find_output)(const Machine *machine, int file);   // the pipe in the place of the file 1 or 2, or an error below 0
    int (*list_outputs)(int files[2]);                      // the pipes with the text; gives the count of them
    void (*take_outputs)(const Machine *machine);
} ServerPrograms;
extern const ServerPrograms *server_programs, SERVER_PROGRAMS;
void open_outputs(void);
void forget_outputs(void);
extern const char CLEANER_NAME[];               // of the process that deletes the folder of a test, below 16 bytes
void continue_in_copy(void (*finish)(void));    // this process then only waits for the copy, and calls `finish` after its end
void end_programs_with_process(void);           // the same, and no program lives longer than the copy, as in a test
void end_at_closed_pipe(void);                  // ends the process at an output that nobody reads any more, when a write of the program changed the signal for it
int64_t read_instruction_sets(void);
int write_instruction_sets(int64_t sets, char *text, size_t room);
void move_array(char **table, Array *array, int64_t size);
void check_memory(char **table);
void report_searches(void);
_Noreturn void stop_unknown_function(char **table);
bool has_type_name(char **table, const char *value, const char *type_name);
// Puts the name of a type into the record of a test, because a text of the run has it.
void record_type_name(char **table, int64_t type);
const Handler *throw_full_stack(const Program *program, const char *instruction, const char *const *stack);
bool was_reference_emptied(void);

// The tasks (`Task.c`). `is_switching` is true while the words of the machine belong to no task, so a signal must not read the stack then. The server calls
// none of the functions of the tasks, so `giulia` does not export their names.
#pragma GCC visibility push(hidden)
extern TaskLine main_tasks;
extern const CallStack *call_stack;     // that of the task that runs; the entries of the machine read it
// `is_stop_asked` is true from Ctrl-C on until the first task gets the exception.
extern volatile bool is_switching, is_stop_asked;
extern volatile bool is_time_over;      // the run used its time, and it ends at its next check
extern volatile bool is_end_asked;      // `SIGTERM` arrived, and the run ends at its next check
extern volatile bool is_writing;        // a write of the file 1 is in work, so nobody knows how much of its text is out
void use_test_clock(bool is_test);
void note_outside_use(void);
bool was_outside_used(void);
int64_t read_run_clock(TaskLine *tasks);
void start_tasks(Machine *machine, const CallStack *stack);
void switch_task(char **table, TaskRecord *next);
void save_task_words(const Machine *machine, TaskWords *words);
void load_task_words(Machine *machine, const TaskWords *words);
void switch_blocks(Machine *run, Block *blocks);
void leave_lost_blocks(Block *blocks);
void leave_ended_blocks(Machine *run, Block *blocks);
char *keep_reference(char **table, const char *owner, char *value);
uint16_t enter_common_memory(char **table);
void leave_common_memory(char **table, uint16_t before);
int64_t count_open_tasks(void);
void end_tasks(char **table, bool is_complete);
void return_to_first_task(char **table);
bool has_end_function(char **table);
char *take_end_function(char **table);
void find_task_values(char **table);
void list_task_values(char **table);
void free_lost_tasks(char **table);
Task *make_task(char **table, char *function, const int64_t *types);
Task *get_current_task(char **table, const int64_t *types);
void schedule_task(char **table, Task *task, char *value, bool is_exception, const int64_t *types);
void yield_task(char **table);
void wait_for_task(char **table, Task *task, const int64_t *types);
char *wait_for_notice(char **table, TaskList *condition);
int64_t notify_tasks(char **table, TaskList *condition, char *value, bool wakes_all, bool is_exception);
void sleep_task(char **table, Task *waiter, double seconds, char *value, const int64_t *types);
int64_t wait_for_file(char **table, int64_t file, int64_t events, const int64_t *types);
void wake_file_tasks(TaskLine *tasks, int64_t file, int64_t result);
double read_time(char **table);
int64_t read_clock(char **table);
void add_waiter(char **table, Task *task, Task *waiter, const int64_t *types);
void monitor_task(char **table, Task *task);
int64_t draw_number(char **table, int64_t first, int64_t last, const int64_t *types);
void fill_array(char **table, Array *array, const Array *values, int64_t first, int64_t last, const int64_t *types);
void seed_numbers(char **table, int64_t seed);

// The files, in `File.c`.
int64_t call_system(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other);

// The same in a run with the clock of a test, in `TestFolder.c`. `Main.c` writes it into `call_test_files`, and an executable has none.
int64_t call_system_in_test(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other);
void close_test_folder(TaskLine *tasks);        // deletes the files of the run before, if it had some

// The first place where the files of two runs of a test differ.
typedef struct {
    const char *path;                   // until the next look
    const char *state, *other_state;    // what stands there, or NULL when the bytes of a file or of a link differ
    const char *bytes, *other_bytes;
    int64_t count, other_count;
} FileDifference;
bool find_file_difference(const TaskLine *tasks, const TaskLine *other, FileDifference *difference);
extern int64_t (*call_test_files)(char **table, int64_t call, char *first, char *second, int64_t number, int64_t other);

// The random numbers, in `Random.c`.
uint64_t draw_below(RandomState *state, uint64_t count);
void draw_floats(RandomState *state, double *floats, int64_t count);
void split_random_state(RandomState *made, RandomState *maker);
void start_random_state(RandomState *state);
void seed_random_state(RandomState *state, int64_t seed);

// What the tasks need from `Machine.c`.
void set_stack(const CallStack *stack, const char *const *entry_stack);
_Noreturn void stop_in_run(char **table, int64_t kind, int64_t first, int64_t second);
_Noreturn void throw_in_run(char **table, char *exception);
_Noreturn void throw_error(char **table, const char *message);
_Noreturn void throw_task_failure(char **table, Task *task);
void check_task_use(char **table, const char *function_name, bool is_wait);
void check_outside_effect(char **table, const char *function_name);
_Noreturn void stop_at_file(char **table, const char *text);
_Noreturn void stop_at_exit(char **table, int64_t code);
int64_t take_exit_code(void);
void write_task_failure(char **table, const Task *task);
_Noreturn void throw_sleep_error(char **table, double seconds, char *value);
_Noreturn void throw_argument_error(char **table, const char *message);
int64_t find_element_size(char **table, const Array *array);
bool has_floats(char **table, const Array *array);
void check_element(char **table, const Array *array, const char *element);
bool has_run_before(void);
Task *make_task_object(char **table, const int64_t *types);
int64_t get_task_type(const TaskLine *tasks);
void note_task_failure(char **table, Task *task);
void stop_at_check(char **table);
char *make_interrupt(char **table);
void ask_for_check(void);
void ask_for_stop(void);
bool has_stop_ended_run(void);
char *call_function_value(char **table, char *function);
int64_t get_named_symbol(char **table, const char *name);
void hold_task_words(char **table, const char *const *words, int64_t count, const ScopedChange *changes, int64_t change_count);
int64_t get_held_count(void);
bool is_marked(const char *value);
#pragma GCC visibility pop

// The questions of a test about files of the machine, in `Input.c`. The record gets each question with its key: two texts, each one with a zero byte after it. Its
// first 8 bytes are the count of the bytes behind them. The server in the language calls `find_input_key`.
void record_inputs(char *record, int64_t size);
const char *find_input_key(const char *agent_folder, const char *name);
void find_input_keys(const char *agent_folder);
void enter_agent_folder(const char *path);      // a relative path of a test starts there

// The stack pointer at the start of the last function of the machine that the code called, where the return address lies.
extern const char *const *entry_stack;
bool is_searching(void);
typedef void *FindCFunction(char **table, int64_t slot, const char *library, const char *name);
__attribute__((visibility("hidden"))) FindCFunction find_c_function;
// After this, the code asks `find` for the address of a C function, and calls `compare` in place of `memcmp` and `move` in place of `memmove`.
void replace_c_functions(FindCFunction *find, int (*compare)(const void *bytes, const void *other, size_t count),
                         void *(*move)(void *target, const void *source, size_t count));

// What an update asks an instance about its values. `OldValue.h` describes the check, and `server/InstanceUpdate.gl` gives each type its kind.
enum OldKind {
    KEPT_TYPE,
    OLD_TYPE,                           // no value of it can stay: a struct with other fields, a function that is gone, or a closure with other variables
    OLD_HOLDER                          // its own memory holds a value of an old type, or its name has a type that is gone
};
typedef struct {
    int64_t type;                       // the number of its type, or 0 when the table has no description of it
    char *bytes;
    int64_t size;
} HeldVariable;
typedef struct {
    int64_t slot_count;
    uint8_t *kinds;                     // an `enum OldKind` for the number of each type
    int64_t pair_count;
    int64_t *pairs;                     // for each pair the type of a place, and that of a value that this place can not hold in the newer program
    int64_t variable_count;
    HeldVariable *variables;
} OldTypes;

// The values that can not stay. A way leads from a start to one of them. Its parts are in the order from the old value to the start.
enum { TYPE_WAY_LIMIT = 10 };                // the ways for each type
enum WayStart {
    START_VARIABLE,                     // `number` is the place of the variable in `OldTypes`
    START_SCOPED_VALUE,                 // the slot of the scoped value that a `with` gave
    START_C,                            // C keeps the address
    START_WORD,                         // a word of a variable that can be an address; `number` as for a variable
    START_TASK,                         // a task that waits or can run; `number` is the type of its function, or 0
    START_STACK,                        // the stack of a task; `number` is the type of its function, or 0 for the task that runs
    // Only for the list of the values that stay alive (`LiveValue.h`):
    START_CALL,                         // a call that waits; `number` is the slot of its method
    START_CONSTANT                      // a computed constant, with its slot
};
typedef struct {
    int64_t type, index;                // the type of what has the part, and the number of the part from 1 on
    const Text *names;                  // the names of all parts of a tuple with names, or NULL when the type has them
} WayPart;
typedef struct {
    enum WayStart start;
    int64_t number;
    int64_t first_type;                 // the type of the value at the start, or 0 when the old value itself is there; below 0 for the block of an array
    int64_t part_count, room;
    WayPart *parts;
} Way;
typedef struct {
    int64_t type, count, way_count;
    uint64_t patterns[TYPE_WAY_LIMIT];       // the hash of each way without the indexes of arrays
    Way ways[TYPE_WAY_LIMIT];
} OldValues;
typedef struct {
    int64_t count;
    OldValues *types;
} OldReport;

void start_run(Program *program, const CallStack *stack);
void restart_after_end(char **table);
void prepare_walk(const Program *program, const char *start_code);
void prepare_value_samples(int64_t step, uint64_t random, void (*take)(int64_t bytes));
void start_value_samples(char **table);
void end_value_samples(char **table);
AddWaitingCalls add_waiting_calls;

// The place behind the call in `call_list_entry` of `Machine.c`, whose frame starts with its size in words.
extern __attribute__((visibility("hidden"))) const char list_entry_return[];

// Goes over the frame of this function to the call in the code that waits for it, when `instruction` is the last byte of the call in the function. `stack` is the stack pointer there.
static inline void leave_list_frame(const char **instruction, const char *const **stack) {
    if (*instruction + 1 != list_entry_return) return;
    *stack += (int64_t)**stack;
    *instruction = *(*stack)++ - 1;
}

// What `LiveValue.h` gives about the runs of a function: the most bytes that lived after a search, and the bytes that the run took until then. Then the list of the second run: the calls that waited at
// this moment, and the words that `write_live_groups` writes, or none.
enum { LIVE_WORD_ROOM = 1 << 26 };
typedef struct {
    int64_t living_bytes, moment_bytes;
    WaitingCalls calls;
    int64_t word_count;
    int64_t words[LIVE_WORD_ROOM];
} LiveReport;
void start_live_watch(char **table, LiveReport *report, bool makes_list);
void start_register_notes(Machine *run);
int64_t end_live_watch(char **table);
void list_held_values(char **table, const OldTypes *held, LiveReport *report);

// The frame of a function of the program on a stack. The words of the frame lie between the stack pointer and the return address.
enum { SAVED_REGISTER_COUNT = 6 };      // `rbx`, `rbp` and `r12` to `r15`, which each function gives back as it got them
// The registers of the code when it called the machine the last time: `rbx`, `rbp` and `r12` to `r15`, and the place on the stack with the address behind the call, as in `entry_stack`. Only a process that lists its living
// values notes them (`Samples.c`).
typedef struct {
    const char *values[SAVED_REGISTER_COUNT];
    const char *const *entry;
} NotedRegisters;
extern __attribute__((visibility("hidden"))) NotedRegisters noted_registers;
typedef struct {
    int64_t slot;                       // of the method, or 0 for made code, which belongs to its caller
    int64_t distance;                   // the words of the frame
    bool is_start;                      // it is the frame of the code that started the run
    int64_t saved_depths[SAVED_REGISTER_COUNT];         // how many words before the return address the function saved each register, or 0
} StackFrame;
bool read_stack_frame(const char *instruction, StackFrame *frame);
int64_t read_block_distance(const char *block, int64_t offset);
int64_t find_executable_frame(const char *instruction, int64_t *slot);
// The calls that wait at a sample. The innermost call is the first one, with the number 0 when the run is in the code of its function. Of a deeper list, only
// the first `SAMPLED_CALL_LIMIT - LAST_SAMPLED_CALLS` calls and the last ones are here. `count` is the count of all calls.
enum { SAMPLED_CALL_LIMIT = 1000, LAST_SAMPLED_CALLS = 100 };
typedef struct { int32_t slot, call; } SampledCall;
typedef struct { int64_t count; SampledCall calls[SAMPLED_CALL_LIMIT]; } SampledCalls;
bool list_sampled_calls(SampledCalls *list, const char *instruction, bool is_waiting, const char *const *stack);
void forget_frames(void);
void keep_region(void);
void search_kept_region(Program *program);
void free_kept_tasks(Program *program);
void forget_last_run(Program *program);
void find_old_values(char **table, const OldTypes *old, OldReport *report);
void free_old_report(OldReport *report);
void correct_type_values(char **table, const OldTypes *types);
void hold_words(const char *words, int64_t size);
size_t get_used_memory(void);
size_t get_written_memory(void);
size_t get_spare_memory(void);
void give_back_free_memory(void);
void delay_searches(int64_t reserve, int64_t percent);
void end_search_delay(void);
void watch_free_memory(int64_t size, int64_t reserve);
int64_t count_memory(char **table);
int64_t count_memory_kills(void);
const Fault *get_fault(void);
// The reason of the last fault for a process that has no names of the program: a broken condition names the slot of its method and the place
// of the condition.
const char *get_fault_reason(int64_t *size);

// What the programs of a request printed, for its answer: the bytes of the whole text, its first bytes, and the last ones of the rest, which go around in
// their part.
enum { OUTPUT_START = 5050, OUTPUT_END = 4950 };
typedef struct {
    int64_t size;
    char start[OUTPUT_START], end[OUTPUT_END];
} KeptOutput;
void keep_output(KeptOutput *output, const char *bytes, int64_t size);
// Copies the kept bytes after the start in their order, and gives their count.
int64_t copy_output_end(const KeptOutput *output, char *bytes);

void run_tests(const char *code_path, const char *agent_folder, int exchange_file, int late_file);
void run_functions(const char *code_path);
_Noreturn void run_instance(const char *code_path);
// The next part of a walk over a tuple. Returns false after the last one.
bool find_next_part(char **table, TuplePart *part);
void print_open_value(char **table, const char *value, char **text, size_t *size);
// The name that Julia prints of the type of a value of an open type, with a zero byte at the end, or NULL when the process does not have it. The
// text lies in memory of `reallocate`.
char *make_type_name(char **table, const char *value);
// The same with a mark in the place of each name, as `add_name_mark` of the machine writes it.
char *make_type_mark(char **table, const char *value);
// The print of the value of a request, which the server cuts after it shows the names that the agent sees: the first and the last bytes of the
// print, the bytes of the whole print, and for each slot how often the print wrote the name of its type. It is empty when the request ends with the
// call of a value whose function gives no value: the address of the value is then 0. The print of each value has a byte or more.
typedef struct {
    char *start, *end;
    size_t start_size, end_size, size;
    int64_t *name_counts;
} AnswerPrint;
bool print_answer_value(char **table, int64_t slot_count, int64_t type, const char *value, int64_t time_end, AnswerPrint *print);
void free_answer_print(AnswerPrint *print);
const Array *find_backtrace_calls(char **table, int64_t type, const char *place);
// The shortest text of a float that reads back as the float, as `show` of Julia writes it with `is_typed`, and as `string` without it. A
// `Float32` has the value of `value`, and its exponent comes after `exponent_mark`. The text has at most 32 bytes.
size_t write_float_text(char *bytes, double value, bool is_single, bool is_typed, char exponent_mark, bool is_short);
// The 64 highest bits of 5^exponent.
enum { LEAST_POWER_OF_FIVE = -291, MOST_POWER_OF_FIVE = 308 };
uint64_t get_power_of_five(int64_t exponent);
// `rem(x, y)` of Julia for two floats, as `fmod` of C: `x - n * y`, where `n` is `x / y` without its fraction. The result is exact.
double compute_remainder(double x, double y);
// The text of a character with the 32 bits of `Char` in Julia, as `show` writes it, such as `'a'`, `'\n'`, `'\u200b'` and `'\xc0\x80'`. The
// text has at most 18 bytes.
size_t write_character_text(char *bytes, uint32_t bits);
// The character at a place of a text, as the 32 bits of `Char` in Julia. The place moves behind it.
uint32_t read_character(const unsigned char *bytes, int64_t count, int64_t *place);
bool is_space(uint32_t bits);
bool is_printable(uint32_t code_point);
// A text of the process with `start`, the text as `show` writes it when it is not NULL, and `end`. It lies in memory of `reallocate`.
Text *make_message(const char *start, const Text *text, const char *end);
// Reads the number in a text, as `parse` of Julia does, and writes it to `word`: a number of `enum PartKind` with `bits` bits, in the lowest bits of the word.
// When the text has no such number, `message` gets the message of the exception of Julia, as `make_message` gives it, unless it is NULL.
enum NumberEnd { NUMBER_FOUND, NUMBER_MISSED, NUMBER_OVERFLOW };
enum NumberEnd find_text_number(const Text *text, int64_t kind, int64_t bits, int64_t *word, Text **message);
bool is_number_message(const Text *text, enum NumberEnd end);
// The text of a symbol, which is the address of its record, as `show` writes it, such as `:size`, `:+`, `:(==)` and `Symbol("a b")`. The text
// lies in memory of `reallocate`.
char *make_symbol_text(const Text *symbol, size_t *size);
// The name of a part of a tuple as a print writes it, such as `width` and `var"a b"`. It lies in memory of `reallocate` too.
char *make_part_name_text(const char *name, size_t name_size, size_t *size);
// The text of a `Val`, such as `Val{:dark}()`, from the 8 bytes that say what stands in the braces. It lies in memory of `reallocate` too.
char *make_val_text(int64_t key, size_t *size);
double compute_float_power(double x, int64_t n);
float compute_single_power(float x, int64_t n);
int64_t compute_whole_power(int64_t x, int64_t p);
void compare_test_runs(const char *code_path, const char *agent_folder);
int run_client(int argument_count, char **arguments);
void check_store_path(void);
int answer_help(int count, char **words);
const char *find_help_page(const char *command, int64_t *size);
_Noreturn void run_program(int connection, const char *folder);
// The server puts the fault of a process after all that the process sent: a zero byte, and the answer with the error. A comment of a program can have a zero
// byte too, so the first bytes of the error belong to the mark.
#define FAULT_START "\0" "1{\"error"
_Noreturn void start_server(const char *folder);
void run_executable(int argument_count, char **arguments);
const char *get_executable_run_process(int64_t *size);

bool read_bytes(int file, void *bytes, size_t size);
void read_request(void *bytes, size_t size);
int64_t read_number(void);
Text *read_text(void);
void write_bytes(int file, const void *bytes, size_t size);
// Points a file number to `/dev/null`: a read finds the end of the file, and what a program writes there is lost.
void empty_file(int file);
// Gives a new number for the standard output of the process, and empties the standard output. The process writes its answers to the new
// number, so what a C function of the program writes to the standard output is not in them.
int take_answer_file(void);
void *allocate(size_t count, size_t size);
// An object with its header outside of the region, for a value that a call gets from outside. `type` is the number of its type in the program,
// which the maker of the request or of the executable gives.
void *allocate_object(int64_t type, size_t size);
void free_object(void *object);
void *reallocate(void *memory, size_t size);
void *map_memory(size_t size, int protection, int flags);
// Gives 0 in a copy of this process, and the number of the copy in this process. Without a copy, the process ends.
int make_copy(void);
// Whether the error output of this process is the log of a server. No request may wait for the log, and a fault of the log is no fault of a request.
extern bool has_log;
// Writes a text to the error output as far as it takes the text now, and leaves the rest out.
void write_log(const char *text, int64_t size);
// Ends the process with the status 100. A C function of the program can end it with each status too, so a copy that runs a function gives `mark_failure` a byte that it
// shares with its parent, and `fail` of this copy sets it.
_Noreturn void fail(const char *message);
void mark_failure(bool *mark);
void clear_selections(void);
void clear_near_rows(void);
void record_selections(int64_t *record, int64_t size);
