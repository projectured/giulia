// The operations of the language on values whose types only the run knows, such as `a + b` with `a::Any`. `Machine.c` holds this file.
//
// The code of a slot such as `select +(Any, Any)` gives each value as a value of an open type. The functions read the kind of each value in the
// description of its type. They do what the code for these exact types does, and they throw the same exceptions. A value of a struct can have an own method of
// the program, so the code first asks the table of selections for it.
//
// Julia has methods for some lists of types that the language does not have, such as `2 * [1, 2]`. There, the run ends with a reason, and no `catch` takes
// this end. The test `OpenOperationTest.jl` compares the lists with stock Julia.

// `compiler/OpenOperation.gl` has the same numbers. The comparisons stand together.
enum OpenOperation {
    OPERATION_ADD = 1, OPERATION_SUBTRACT, OPERATION_MULTIPLY, OPERATION_DIVIDE, OPERATION_POWER, OPERATION_WRITTEN_POWER, OPERATION_AND, OPERATION_OR, OPERATION_XOR,
    OPERATION_SHIFT_LEFT, OPERATION_SHIFT_RIGHT, OPERATION_SIGNED_SHIFT, OPERATION_QUOTIENT, OPERATION_REST,
    OPERATION_NEGATE, OPERATION_NOT, OPERATION_SQRT, OPERATION_ROUND, OPERATION_ROUND_TO, OPERATION_CHANGE, OPERATION_LENGTH, OPERATION_COPY, OPERATION_POP,
    OPERATION_POP_FIRST, OPERATION_BYTE, OPERATION_BYTE_COUNT, OPERATION_READ, OPERATION_WRITE, OPERATION_PUSH, OPERATION_COMPOSE, OPERATION_PIPE, OPERATION_OTHER_COUNT,
    OPERATION_EQUAL, OPERATION_NOT_EQUAL, OPERATION_LESS, OPERATION_LESS_EQUAL, OPERATION_GREATER, OPERATION_GREATER_EQUAL, OPERATION_IS_LESS, OPERATION_IS_EQUAL,
    OPERATION_HASH, OPERATION_LAST_INDEX, OPERATION_IN, OPERATION_PAIR, OPERATION_ITERATE, OPERATION_RANGE,
    OPERATION_PLACES, OPERATION_GENERATOR, OPERATION_ENUMERATE, OPERATION_ZIP, OPERATION_OTHER_BITS
};
// The code adds the first number to the number of an operation when no method of the program takes the values. The function then computes the operation or ends the run. Without it, the code
// looks for a method when a value can have an own one, and when the language computes nothing for the kinds of the values. The code adds the second number to a comparison that also has
// no tree of the language.
enum { OPERATION_WITHOUT_METHOD = 256, OPERATION_WITHOUT_TREE = 512 };

// The `enum OpenOperation` in the number of an operation of the code.
static int64_t get_operation(int64_t number) { return number & (OPERATION_WITHOUT_METHOD - 1); }

static const char *const operation_names[] = {
    [OPERATION_ADD] = "+", [OPERATION_SUBTRACT] = "-", [OPERATION_MULTIPLY] = "*", [OPERATION_DIVIDE] = "/", [OPERATION_POWER] = "^", [OPERATION_WRITTEN_POWER] = "^",
    [OPERATION_AND] = "&", [OPERATION_OR] = "|", [OPERATION_XOR] = "xor", [OPERATION_SHIFT_LEFT] = "<<", [OPERATION_SHIFT_RIGHT] = ">>>", [OPERATION_SIGNED_SHIFT] = ">>",
    [OPERATION_QUOTIENT] = "div", [OPERATION_REST] = "rem", [OPERATION_NEGATE] = "-", [OPERATION_NOT] = "!", [OPERATION_SQRT] = "sqrt", [OPERATION_ROUND] = "round", [OPERATION_ROUND_TO] = "round",
    [OPERATION_CHANGE] = "convert", [OPERATION_LENGTH] = "length", [OPERATION_COPY] = "copy", [OPERATION_POP] = "pop!", [OPERATION_POP_FIRST] = "popfirst!",
    [OPERATION_BYTE] = "codeunit", [OPERATION_BYTE_COUNT] = "ncodeunits", [OPERATION_READ] = "getindex", [OPERATION_WRITE] = "setindex!", [OPERATION_PUSH] = "push!",
    [OPERATION_COMPOSE] = "∘", [OPERATION_PIPE] = "|>",
    [OPERATION_EQUAL] = "==", [OPERATION_NOT_EQUAL] = "!=", [OPERATION_LESS] = "<", [OPERATION_LESS_EQUAL] = "<=", [OPERATION_GREATER] = ">",
    [OPERATION_GREATER_EQUAL] = ">=", [OPERATION_IS_LESS] = "isless", [OPERATION_IS_EQUAL] = "isequal", [OPERATION_HASH] = "hash",
    [OPERATION_LAST_INDEX] = "lastindex", [OPERATION_IN] = "in", [OPERATION_PAIR] = "=>", [OPERATION_ITERATE] = "iterate",
    [OPERATION_RANGE] = ":", [OPERATION_PLACES] = "eachindex", [OPERATION_GENERATOR] = "Base.Generator", [OPERATION_ENUMERATE] = "enumerate", [OPERATION_ZIP] = "zip",
    [OPERATION_OTHER_BITS] = "~"};

// The places of the types in the list that the code gives, as `write_language_types!` of the compiler writes it: the types of numbers and characters, `Symbol`
// and `Bool`, in their order, four abstract types above a struct, `String`, and `Integer` and `AbstractFloat`, which are above a struct too.
enum LanguageType { TYPE_INT, TYPE_UINT8, TYPE_INT32, TYPE_UINT32, TYPE_UINT64, TYPE_INT8, TYPE_INT16, TYPE_UINT16, TYPE_FLOAT64, TYPE_FLOAT32, TYPE_CHAR,
                    TYPE_SYMBOL, TYPE_BOOL, TYPE_NUMBER, TYPE_REAL, TYPE_ABSTRACT_STRING, TYPE_ABSTRACT_CHAR, TYPE_STRING, TYPE_INTEGER,
                    TYPE_ABSTRACT_FLOAT,
                    TAKES_NEEDED_TYPE,                                           // no type: 1 when the code calls a method of `convert` for a value (`needed_type`)
                    TYPE_NOTHING, TYPE_TUPLE };                                  // only in the code of `iterate`

// What an operation needs to know about the type of a number. A `Bool` has one bit here.
typedef struct {
    int8_t bits;                        // 0 for a kind that is no number
    bool is_signed, is_float;
    int8_t type;                        // an `enum LanguageType`
} NumberKind;
static const NumberKind number_kinds[VALUE_PRIMITIVE + 1] = {
    [VALUE_INT] = {64, true, false, TYPE_INT},        [VALUE_UINT8] = {8, false, false, TYPE_UINT8},     [VALUE_INT32] = {32, true, false, TYPE_INT32},
    [VALUE_UINT32] = {32, false, false, TYPE_UINT32}, [VALUE_UINT64] = {64, false, false, TYPE_UINT64},  [VALUE_INT8] = {8, true, false, TYPE_INT8},
    [VALUE_INT16] = {16, true, false, TYPE_INT16},    [VALUE_UINT16] = {16, false, false, TYPE_UINT16},  [VALUE_FLOAT64] = {64, true, true, TYPE_FLOAT64},
    [VALUE_FLOAT32] = {32, true, true, TYPE_FLOAT32}, [VALUE_BOOL] = {1, false, false, TYPE_BOOL}};

// A number: a whole number has its value in `whole`, and one without a sign has its bits there. A float has its value in `real`, also a `Float32`.
typedef struct {
    int64_t kind;                       // an `enum ValueKind`
    int64_t whole;
    double real;
} Number;

// A value of an operation.
typedef struct {
    char *value;
    int64_t type, kind;
    const JuliaPart *part;
} Operand;

static Operand read_operand(char **table, char *value) {
    int64_t type = get_type(value);
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    return (Operand){value, type, part->kind, part};
}

static bool is_number_kind(int64_t kind) { return number_kinds[kind].bits != 0; }
static bool is_whole_kind(int64_t kind) { return is_number_kind(kind) && !number_kinds[kind].is_float; }
static bool is_float_kind(int64_t kind) { return number_kinds[kind].is_float; }

static bool is_struct_kind(int64_t kind) { return is_fixed_struct_kind(kind) || kind == VALUE_MUTABLE_STRUCT; }

// Whether the type of a value can stand in the types of a method of the program. The exceptions are structs too, and the table of selections then finds no
// method for them.
static bool can_have_method(const Operand *operand) { return is_struct_kind(operand->kind) || operand->kind == VALUE_FUNCTION; }

// Whether a value is a weak reference, which Julia compares by the value that it holds.
static bool is_weak(char **table, const Operand *operand) { return ((const TypeDescription *)table[operand->type])->kind == DESCRIPTION_WEAK; }

// Whether a value is `missing`. In Julia, many operations give `missing` for it. The language has no such result, so the run ends there.
static bool is_missing(char **table, const Operand *operand) { return ((const TypeDescription *)table[operand->type])->kind == DESCRIPTION_MISSING; }

static Number read_whole_or_real(int64_t kind, const void *place) {
    Number number = {.kind = kind};
    switch (kind) {
    case VALUE_INT: case VALUE_UINT64: number.whole = *(const int64_t *)place; break;
    case VALUE_INT32: number.whole = *(const int32_t *)place; break;
    case VALUE_UINT32: number.whole = *(const uint32_t *)place; break;
    case VALUE_INT16: number.whole = *(const int16_t *)place; break;
    case VALUE_UINT16: number.whole = *(const uint16_t *)place; break;
    case VALUE_INT8: number.whole = *(const int8_t *)place; break;
    case VALUE_UINT8: number.whole = *(const uint8_t *)place; break;
    case VALUE_BOOL: number.whole = *(const uint8_t *)place & 1; break;
    case VALUE_FLOAT64: number.real = *(const double *)place; break;
    case VALUE_FLOAT32: number.real = *(const float *)place; break;
    }
    return number;
}

static Number read_operand_number(const Operand *operand) { return read_whole_or_real(operand->kind, operand->value); }

// The lowest bits of a whole number as a number of a kind.
static Number make_whole(int64_t kind, int64_t whole) {
    int rest = 64 - number_kinds[kind].bits;
    whole = number_kinds[kind].is_signed ? (int64_t)((uint64_t)whole << rest) >> rest : (int64_t)((uint64_t)whole << rest >> rest);
    return (Number){.kind = kind, .whole = whole};
}

static Number make_real(int64_t kind, double real) { return (Number){.kind = kind, .real = real}; }

// A number as a value of an open type.
static char *box_number(char **table, int64_t type, Number number) {
    char *box = make_object(table, type, 8);
    if (number.kind == VALUE_FLOAT64) *(double *)box = number.real;
    else if (number.kind == VALUE_FLOAT32) *(int64_t *)box = 0, *(float *)box = (float)number.real;
    else *(int64_t *)box = number.whole;
    return box;
}

static char *box_character(char **table, int64_t type, uint32_t character) {
    char *box = make_object(table, type, 8);
    *(int64_t *)box = character;
    return box;
}

static bool is_negative(Number number) { return number_kinds[number.kind].is_signed && number.whole < 0; }

// A number as a float of a kind: the nearest one. A whole number changes in one step, so it is rounded once.
static double convert_to_real(Number number, int64_t kind) {
    if (is_float_kind(number.kind)) return kind == VALUE_FLOAT32 ? (double)(float)number.real : number.real;
    if (number_kinds[number.kind].is_signed) return kind == VALUE_FLOAT32 ? (double)(float)number.whole : (double)number.whole;
    return kind == VALUE_FLOAT32 ? (double)(float)(uint64_t)number.whole : (double)(uint64_t)number.whole;
}

// The kind to which an operation changes two numbers, as `find_common_number_type` of the compiler.
static int64_t find_common_kind(int64_t kind, int64_t other) {
    const NumberKind *first = &number_kinds[kind], *second = &number_kinds[other];
    if (first->is_float != second->is_float) return first->is_float ? kind : other;
    if (first->bits != second->bits) return first->bits > second->bits ? kind : other;
    return first->is_signed ? other : kind;
}

// The kind of whole numbers with the same size and the other sign.
static int64_t get_kind_of_other_sign(int64_t kind) {
    switch (kind) {
    case VALUE_INT: return VALUE_UINT64;
    case VALUE_UINT64: return VALUE_INT;
    case VALUE_INT32: return VALUE_UINT32;
    case VALUE_UINT32: return VALUE_INT32;
    case VALUE_INT16: return VALUE_UINT16;
    case VALUE_UINT16: return VALUE_INT16;
    case VALUE_INT8: return VALUE_UINT8;
    default: return VALUE_INT8;
    }
}

static int64_t write_bits(double real) {
    int64_t bits;
    memcpy(&bits, &real, sizeof bits);
    return bits;
}

// The nearest whole float, ties to even. Each float from 2^52 on is whole, and below it the sum with 2^52 rounds so. The sign of `x` stays.
static double round_real(double x) {
    double size = __builtin_fabs(x);
    return size < 0x1p52 ? __builtin_copysign(size + 0x1p52 - 0x1p52, x) : x;
}

// ------------------------------------------------------------------------------------------------------------- a number of another type

// Whether each number of the kind `other` is one of the kind `kind`, for two kinds of whole numbers.
static bool holds_each_whole(int64_t kind, int64_t other) {
    const NumberKind *to = &number_kinds[kind], *from = &number_kinds[other];
    if (from->is_signed) return to->is_signed && to->bits >= from->bits;
    return to->is_signed ? to->bits > from->bits : to->bits >= from->bits;
}

// The second number of the fault of a whole number that does not fit, as `make_conversion_number` of the compiler gives it.
static int64_t make_conversion_number(const NumberKind *from, const NumberKind *to) {
    int64_t function = to->bits == 1 ? 2 : from->is_signed != to->is_signed && from->bits == to->bits;
    return function + 4 * to->type + 64 * from->type;
}

// The number as one of another kind, as `convert` of Julia, or an `InexactError`.
static Number convert_number(char **table, Number number, int64_t kind) {
    if (number.kind == kind) return number;
    if (is_float_kind(kind)) return make_real(kind, convert_to_real(number, kind));
    const NumberKind *to = &number_kinds[kind], *from = &number_kinds[number.kind];
    if (from->is_float) {
        double high = to->bits == 1 ? 2 : (double)((uint64_t)1 << (to->bits - 1)) * (to->is_signed ? 1 : 2), low = to->is_signed ? -high : 0;
        if (number.real >= low && number.real < high) {
            int64_t whole = to->is_signed ? (int64_t)number.real : (int64_t)(uint64_t)number.real;
            if ((to->is_signed ? (double)whole : (double)(uint64_t)whole) == number.real) return make_whole(kind, whole);
        }
        stop(table, FAULT_FLOAT, write_bits(number.real), 2 * to->type + (number.kind == VALUE_FLOAT32));
    }
    if (kind == VALUE_BOOL) {
        if ((uint64_t)number.whole >= 2) stop(table, FAULT_NUMBER, number.whole, make_conversion_number(from, to));
    } else if (!holds_each_whole(kind, number.kind)) {
        // A number of the other sign fits when it is below the half of the range of the wider kind.
        bool fits = make_whole(kind, number.whole).whole == number.whole && is_negative(number) == (to->is_signed && number.whole < 0);
        if (!fits) stop(table, FAULT_NUMBER, number.whole, make_conversion_number(from, to));
    }
    return make_whole(kind, number.whole);
}

// The code point of a character, as `UInt32(c)` of Julia, or a `Base.InvalidCharError`.
static uint32_t read_code_point(char **table, uint32_t character) {
    if (character < 0x80000000) return character >> 24;
    int ones = character == UINT32_MAX ? 32 : __builtin_clz(~character), zeros = __builtin_ctz(character) & 56;
    if (ones == 1 || 8 * ones + zeros > 32 || ((character & 0x00c0c0c0) ^ 0x00808080) >> zeros != 0) stop(table, FAULT_CHARACTER, character, 0);
    uint32_t bits = (character & (UINT32_MAX >> ones)) >> zeros;
    return (bits & 0x7f) | (bits & 0x7f00) >> 2 | (bits & 0x7f0000) >> 4 | (bits & 0x7f000000) >> 6;
}

// The character of a code point, as `Char(n)` of Julia, or a `Base.CodePointError`.
static uint32_t make_character(char **table, uint32_t code_point) {
    if (code_point < 0x80) return code_point << 24;
    if (code_point >= 0x200000) stop(table, FAULT_CODE_POINT, code_point, 0);
    uint32_t bits = (code_point & 0x3f) | (code_point << 2 & 0x3f00) | (code_point << 4 & 0x3f0000) | (code_point << 6 & 0x3f000000);
    return code_point < 0x800 ? bits << 16 | 0xc0800000 : code_point < 0x10000 ? bits << 8 | 0xe0808000 : bits | 0xf0808080;
}

// A number, a `Bool` or a character as a value of the type `type` of numbers or of characters, whose kind is `kind`.
static char *convert_operand(char **table, const Operand *operand, int64_t type, int64_t kind) {
    if (operand->kind == kind) return operand->value;
    Number number = operand->kind == VALUE_CHAR ? make_whole(VALUE_UINT32, read_code_point(table, *(const uint32_t *)operand->value)) : read_operand_number(operand);
    if (kind == VALUE_CHAR) return box_character(table, type, make_character(table, (uint32_t)convert_number(table, number, VALUE_UINT32).whole));
    return box_number(table, type, convert_number(table, number, kind));
}

// ------------------------------------------------------------------------------------------------------ the lists of types without an operation

enum { TYPE_NAME_ROOM = 120 };

static void write_type_name(char **table, char *text, const Operand *operand) {
    char *name = make_type_name(table, operand->value);
    snprintf(text, TYPE_NAME_ROOM, "%s", name ? name : "a value");
    free(name);
}

// Ends the run for a list of types that Julia takes and that the language does not have. No `catch` takes this end.
_Noreturn static RARE void stop_operation(char **table, int64_t operation, const Operand *first, const Operand *second) {
    char name[TYPE_NAME_ROOM], other[TYPE_NAME_ROOM];
    write_type_name(table, name, first);
    if (second) write_type_name(table, other, second);
    if (second)
        snprintf(fault_text, sizeof fault_text, "Giulia has no `%s` of `%s` and `%s` yet, and Julia has one", operation_names[operation], name, other);
    else
        snprintf(fault_text, sizeof fault_text, "Giulia has no `%s` of `%s` yet, and Julia has one", operation_names[operation], name);
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// Writes the reason of a `MethodError` for a list of types that Julia does not take either, and the start of its text. Julia computes `>`, `<=` and `>=` with `<`, and
// `<` with `isless`.
static void write_missing_method(char **table, int64_t operation, const Operand *first, const Operand *second) {
    char name[TYPE_NAME_ROOM], other[TYPE_NAME_ROOM];
    write_type_name(table, name, first);
    if (second) write_type_name(table, other, second);
    snprintf(fault_text, sizeof fault_text, second ? "no method fits the call %s(%s, %s)" : "no method fits the call %s(%s)", operation_names[operation], name, other);
    bool is_order = operation >= OPERATION_LESS && operation <= OPERATION_GREATER_EQUAL;
    start_method_text("no method matching ");
    add_method_text(&method_text, "%s(", is_order ? "isless" : operation_names[operation]);
}

// Throws this `MethodError`. For `a > b` and `a >= b`, Julia calls `isless(b, a)`.
_Noreturn static RARE void throw_missing_method(char **table, int64_t operation, const Operand *first, const Operand *second) {
    write_missing_method(table, operation, first, second);
    bool is_swapped = operation == OPERATION_GREATER || operation == OPERATION_GREATER_EQUAL;
    const char *values[] = {is_swapped ? second->value : first->value, is_swapped ? first->value : second ? second->value : NULL};
    refuse_values(table, 0, second ? 2 : 1, values);
}

// Whether the type `type` is below an abstract type.
static RARE bool is_below(char **table, int64_t type, int64_t supertype) {
    mark_type(table, type);
    return is_accepted(table, type, &supertype, 1, NULL);
}

// Whether a value is a struct below an abstract type of the language.
static bool is_struct_below(char **table, const Operand *operand, int64_t supertype) {
    return is_struct_kind(operand->kind) && is_below(table, operand->type, supertype);
}

// Whether a value is a number of Julia: one of the language, or a struct below `Number`.
static bool is_julia_number(char **table, const Operand *operand, const int64_t *types) {
    return is_number_kind(operand->kind) || is_struct_below(table, operand, types[TYPE_NUMBER]);
}

// Whether a value is a whole number of Julia: one of the language, or a struct below `Integer`.
static bool is_julia_whole(char **table, const Operand *operand, const int64_t *types) {
    return is_whole_kind(operand->kind) || is_struct_below(table, operand, types[TYPE_INTEGER]);
}

static bool is_text_kind(int64_t kind) { return kind == VALUE_TEXT || kind == VALUE_CHAR; }

// Whether a value is a text or a character of Julia: one of the language, or a struct below `AbstractString` or `AbstractChar`.
static bool is_julia_text(char **table, const Operand *operand, const int64_t *types) {
    return is_text_kind(operand->kind) || is_struct_below(table, operand, types[TYPE_ABSTRACT_STRING]) || is_struct_below(table, operand, types[TYPE_ABSTRACT_CHAR]);
}

// Whether both values are below `Real`, and at least one of them is a struct. Julia then changes both into one type, and no program can write how.
static bool are_own_reals(char **table, const Operand *first, const Operand *second, const int64_t *types) {
    if (!is_struct_kind(first->kind) && !is_struct_kind(second->kind)) return false;
    return is_below(table, first->type, types[TYPE_REAL]) && is_below(table, second->type, types[TYPE_REAL]);
}

// The types in the braces of the `AbstractArray` that is the type or that stands above it, or NULL for a type that is not below it. No description of an array lists this type.
static const BracesPart *find_array_braces(char **table, const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    if (description->kind == DESCRIPTION_ARRAY || description->kind == DESCRIPTION_UNION || description->kind == DESCRIPTION_REPEATED) return NULL;
    const int64_t *above = description->places + description->place_count;
    for (int64_t index = 1; index <= above[0] && !(braces && braces->family == FAMILY_ABSTRACT_ARRAY); index++) {
        mark_type(table, above[index]);
        braces = find_braces_part((const TypeDescription *)table[above[index]]);
    }
    return braces && braces->family == FAMILY_ABSTRACT_ARRAY ? braces : NULL;
}

// The type of the items of an array, of `Vector{<:Item}` or of a type below `AbstractArray`, or 0 for another type.
static int64_t find_item_type(char **table, const TypeDescription *description) {
    if (description->kind == DESCRIPTION_ARRAY) return find_julia_part(description)->count;
    const BracesPart *braces = find_braces_part(description);
    if (!braces || braces->family != FAMILY_VECTOR) braces = find_array_braces(table, description);
    return braces ? braces->parts[0].type : 0;
}

// Whether a value is an array of Julia: one of the language, or a struct below `AbstractArray`. The description of the struct lists a type such as `AbstractVector{Int}`.
static bool is_julia_array(char **table, const Operand *operand) {
    if (!is_struct_kind(operand->kind)) return operand->kind == VALUE_ARRAY;
    return find_array_braces(table, (const TypeDescription *)table[operand->type]) != NULL;
}

// Whether a struct is a list: it is below `AbstractArray{T,1}`.
static bool is_own_list(char **table, const TypeDescription *description) {
    const BracesPart *braces = find_array_braces(table, description);
    return braces && !braces->parts[1].is_limit && braces->parts[1].type == PART_VALUE_NUMBER_START + 1;
}

// Whether both values are arrays of Julia, and at least one of them is a struct. Julia then reads their elements with the methods of the program.
static bool are_own_arrays(char **table, const Operand *first, const Operand *second) {
    return (is_struct_kind(first->kind) || is_struct_kind(second->kind)) && is_julia_array(table, first) && is_julia_array(table, second);
}

// Whether Julia gives `missing` for an operation on two values, at least one of which is `missing`. The other one can be a number, for `*` also a text or a character, and for `&`, `|` and `xor`
// only a whole number.
static RARE bool gives_missing(char **table, int64_t operation, const Operand *first, const Operand *second, const int64_t *types) {
    bool is_first = is_missing(table, first), is_second = is_missing(table, second);
    if (!is_first && !is_second) return false;
    const Operand *other = is_first ? second : first;
    switch (operation) {
    case OPERATION_MULTIPLY:
        if (is_julia_text(table, other, types)) return true;
        // fall through
    case OPERATION_ADD: case OPERATION_SUBTRACT: case OPERATION_DIVIDE: case OPERATION_POWER: case OPERATION_WRITTEN_POWER: case OPERATION_QUOTIENT: case OPERATION_REST:
        return (is_first && is_second) || is_julia_number(table, other, types);
    case OPERATION_AND: case OPERATION_OR: case OPERATION_XOR:
        return (is_first && is_second) || is_julia_whole(table, other, types);
    default:
        return false;
    }
}

// Whether Julia takes two values for an operation that the language does not compute for them. Julia adds and subtracts two arrays, and multiplies and divides an array by a
// number, one element after the other. So an empty array gives an empty one, also when its elements are no numbers.
static RARE bool takes_two_values(char **table, int64_t operation, const Operand *first, const Operand *second, const int64_t *types) {
    int64_t kind = first->kind, other = second->kind;
    if (gives_missing(table, operation, first, second, types)) return true;
    bool are_numbers = is_julia_number(table, first, types) && is_julia_number(table, second, types);
    bool is_array = is_julia_array(table, first), is_other_array = is_julia_array(table, second);
    switch (operation) {
    case OPERATION_ADD:
        return are_numbers || (is_array && is_other_array) || (kind == VALUE_POINTER && other == VALUE_BOOL) || (other == VALUE_POINTER && is_whole_kind(kind)) ||
               (kind == VALUE_CHAR && is_julia_whole(table, second, types)) || (other == VALUE_CHAR && is_julia_whole(table, first, types));
    case OPERATION_SUBTRACT:
        return are_numbers || (is_array && is_other_array) || (kind == VALUE_POINTER && (other == VALUE_BOOL || other == VALUE_POINTER)) ||
               (kind == VALUE_CHAR && is_julia_whole(table, second, types));
    case OPERATION_MULTIPLY:
        return are_numbers || (is_julia_text(table, first, types) && is_julia_text(table, second, types)) || (is_array && is_julia_number(table, second, types)) ||
               (is_other_array && is_julia_number(table, first, types));
    case OPERATION_DIVIDE:
        return are_numbers || (is_array && is_julia_number(table, second, types)) || (is_other_array && (is_array || is_julia_number(table, first, types)));
    case OPERATION_POWER: case OPERATION_WRITTEN_POWER:
        return are_numbers || (is_julia_text(table, first, types) && is_julia_whole(table, second, types));
    case OPERATION_AND: case OPERATION_OR: case OPERATION_XOR: case OPERATION_SHIFT_LEFT: case OPERATION_SHIFT_RIGHT: case OPERATION_SIGNED_SHIFT:
        return is_julia_whole(table, first, types) && is_julia_whole(table, second, types);
    case OPERATION_QUOTIENT:
        return first->type != second->type && kind != VALUE_BOOL && other != VALUE_BOOL && are_own_reals(table, first, second, types);
    case OPERATION_REST:
        // `x % Signed` and `x % T` for an own type `T` of whole numbers have a method in Julia.
        return are_own_reals(table, first, second, types) ||
               ((is_whole_kind(kind) || kind == VALUE_CHAR) && other == VALUE_DATA_TYPE && is_subtype(table, find_julia_part(*(const TypeDescription *const *)second->value)->type, types[TYPE_INTEGER]));
    default:
        return false;
    }
}

_Noreturn static RARE void refuse_two_values(char **table, int64_t operation, const Operand *first, const Operand *second, const int64_t *types) {
    if (takes_two_values(table, operation, first, second, types)) stop_operation(table, operation, first, second);
    throw_missing_method(table, operation, first, second);
}

// ------------------------------------------------------------------------------------------------------------- the operations of two numbers

// `x ^ n` of a number and a whole number. Julia computes the exponents 0 to 3 that stand in the text as numbers with multiplications.
static Number raise_number(char **table, Number number, Number exponent, bool is_written) {
    const NumberKind *kind = &number_kinds[number.kind];
    int64_t count = exponent.whole;
    if (is_written && count >= 0 && count <= 3) {
        if (kind->is_float) {
            double power = count == 0 ? 1 : number.real;
            for (int64_t index = 2; index <= count; index++) power = number.kind == VALUE_FLOAT32 ? (double)((float)power * (float)number.real) : power * number.real;
            return make_real(number.kind, power);
        }
        uint64_t power = 1;
        for (int64_t index = 1; index <= count; index++) power *= (uint64_t)number.whole;
        return make_whole(number.kind, (int64_t)power);
    }
    // As `write_exponent!` of the compiler says for an exponent that is no `Int`.
    if (exponent.kind == VALUE_UINT64 && count < 0) count = kind->is_float ? INT64_MAX : (count & (((int64_t)1 << 62) - 1)) | (int64_t)1 << 62;
    if (number.kind == VALUE_FLOAT64) return make_real(VALUE_FLOAT64, raise_float(table, number.real, count));
    if (number.kind == VALUE_FLOAT32) return make_real(VALUE_FLOAT32, raise_single(table, (float)number.real, count));
    return make_whole(number.kind, raise_whole(table, number.whole, count, kind->bits));
}

// A shift by a distance, where a negative one shifts to the other side. Only `>>>` fills the new bits of a signed number with 0.
static Number shift_number(int64_t operation, Number number, Number distance) {
    int64_t kind = number.kind == VALUE_BOOL ? VALUE_INT : number.kind;
    int64_t bits = distance.kind == VALUE_UINT64 && distance.whole < 0 ? 64 : distance.whole;
    bool is_left = operation == OPERATION_SHIFT_LEFT;
    if (bits < 0) {
        is_left = !is_left;
        bits = bits == INT64_MIN ? 64 : -bits;
    }
    if (!is_left && operation != OPERATION_SHIFT_RIGHT && number_kinds[kind].is_signed) return make_whole(kind, number.whole >> (bits > 63 ? 63 : bits));
    if (bits > 63) return make_whole(kind, 0);
    if (is_left) return make_whole(kind, (int64_t)((uint64_t)number.whole << bits));
    uint64_t mask = number_kinds[kind].bits == 64 ? UINT64_MAX : ((uint64_t)1 << number_kinds[kind].bits) - 1;
    return make_whole(kind, (int64_t)(((uint64_t)number.whole & mask) >> bits));
}

// The distance of a number from 0.
static uint64_t get_magnitude(Number number) { return is_negative(number) ? -(uint64_t)number.whole : (uint64_t)number.whole; }

// `div` and `rem` of two numbers. The type of a number with a sign and one without has the size of the larger one and the sign of the first one.
static Number divide_numbers(char **table, int64_t operation, Number number, Number divisor) {
    int64_t kind = find_common_kind(number.kind, divisor.kind);
    if (is_float_kind(kind)) {
        double x = convert_to_real(number, kind), y = convert_to_real(divisor, kind), rest = compute_remainder(x, y);
        if (operation == OPERATION_REST) return make_real(kind, kind == VALUE_FLOAT32 ? (double)(float)rest : rest);
        double quotient = kind == VALUE_FLOAT32 ? (double)((float)((float)x / (float)y) - (float)((float)rest / (float)y)) : x / y - rest / y;
        if (kind == VALUE_FLOAT32) quotient = (float)quotient;
        return make_real(kind, round_real(quotient));
    }
    if (number.kind != VALUE_BOOL && divisor.kind != VALUE_BOOL && number_kinds[kind].is_signed != number_kinds[number.kind].is_signed)
        kind = get_kind_of_other_sign(kind);
    uint64_t size = get_magnitude(number), other = get_magnitude(divisor);
    if (other == 0) stop(table, FAULT_DIVISION, 0, 0);
    if (operation == OPERATION_REST) {
        uint64_t rest = size % other;
        return make_whole(kind, (int64_t)(is_negative(number) ? -rest : rest));
    }
    uint64_t quotient = size / other;
    bool is_below = is_negative(number) != is_negative(divisor);
    // The smallest number divided by -1 does not fit into its type.
    if (!is_below && number_kinds[number.kind].is_signed && number_kinds[divisor.kind].is_signed && quotient >> (number_kinds[kind].bits - 1) != 0)
        stop(table, FAULT_DIVISION, 0, 0);
    return make_whole(kind, (int64_t)(is_below ? -quotient : quotient));
}

// An operation on two numbers. The kind of the result is that of Julia.
static Number compute_numbers(char **table, int64_t operation, const Operand *first, const Operand *second, const int64_t *types) {
    Number number = read_operand_number(first), other = read_operand_number(second);
    bool has_float = is_float_kind(number.kind) || is_float_kind(other.kind);
    int64_t kind = find_common_kind(number.kind, other.kind);
    switch (operation) {
    case OPERATION_POWER: case OPERATION_WRITTEN_POWER:
        if (is_float_kind(other.kind)) stop_operation(table, operation, first, second);
        return raise_number(table, number, other, operation == OPERATION_WRITTEN_POWER);
    case OPERATION_QUOTIENT: case OPERATION_REST: return divide_numbers(table, operation, number, other);
    case OPERATION_DIVIDE: {
        if (!has_float) kind = VALUE_FLOAT64;
        double x = convert_to_real(number, kind), y = convert_to_real(other, kind);
        return make_real(kind, kind == VALUE_FLOAT32 ? (double)((float)x / (float)y) : x / y);
    }
    case OPERATION_AND: case OPERATION_OR: case OPERATION_XOR: case OPERATION_SHIFT_LEFT: case OPERATION_SHIFT_RIGHT: case OPERATION_SIGNED_SHIFT:
        if (has_float) refuse_two_values(table, operation, first, second, types);
        if (operation >= OPERATION_SHIFT_LEFT && operation <= OPERATION_SIGNED_SHIFT) return shift_number(operation, number, other);
        return make_whole(kind, operation == OPERATION_AND ? number.whole & other.whole : operation == OPERATION_OR ? number.whole | other.whole : number.whole ^ other.whole);
    }
    if (has_float) {
        // Julia adds a `Bool` and a float, and multiplies them, without a change of the `Bool`. So `false + -0.0` is `-0.0`.
        if (operation != OPERATION_SUBTRACT && (number.kind == VALUE_BOOL || other.kind == VALUE_BOOL)) {
            bool is_one = number.kind == VALUE_BOOL ? number.whole : other.whole;
            double real = number.kind == VALUE_BOOL ? other.real : number.real;
            if (operation == OPERATION_ADD) return make_real(kind, !is_one ? real : kind == VALUE_FLOAT32 ? (double)(1.0f + (float)real) : 1.0 + real);
            return make_real(kind, is_one ? real : __builtin_copysign(0.0, real));
        }
        double x = convert_to_real(number, kind), y = convert_to_real(other, kind);
        if (kind == VALUE_FLOAT32) {
            float a = (float)x, b = (float)y;
            return make_real(kind, operation == OPERATION_ADD ? a + b : operation == OPERATION_SUBTRACT ? a - b : a * b);
        }
        return make_real(kind, operation == OPERATION_ADD ? x + y : operation == OPERATION_SUBTRACT ? x - y : x * y);
    }
    uint64_t a = (uint64_t)number.whole, b = (uint64_t)other.whole;
    if (operation == OPERATION_MULTIPLY) return make_whole(kind, (int64_t)(a * b));
    return make_whole(kind == VALUE_BOOL ? VALUE_INT : kind, (int64_t)(operation == OPERATION_ADD ? a + b : a - b));
}

// `c + n` and `c - n` of a character. The sum has the type of Julia for the type of `n`, and a character behind the 128 of ASCII needs an `n` that fits
// into an `Int32`.
static char *move_character(char **table, int64_t operation, const Operand *character, const Operand *distance, const int64_t *types) {
    Number code_point = make_whole(VALUE_INT32, read_code_point(table, *(const uint32_t *)character->value)), number = read_operand_number(distance);
    if (code_point.whole >= 128) number = convert_number(table, number, VALUE_INT32);
    int64_t kind = find_common_kind(VALUE_INT32, number.kind);
    uint64_t whole = operation == OPERATION_ADD ? (uint64_t)code_point.whole + (uint64_t)number.whole : (uint64_t)code_point.whole - (uint64_t)number.whole;
    Number sum = convert_number(table, make_whole(kind, (int64_t)whole), VALUE_UINT32);
    return box_character(table, types[TYPE_CHAR], make_character(table, (uint32_t)sum.whole));
}

static char *box_result(char **table, Number number, const int64_t *types) { return box_number(table, types[number_kinds[number.kind].type], number); }

static bool are_two_floats(const Operand *first, const Operand *second) { return first->kind == VALUE_FLOAT64 && second->kind == VALUE_FLOAT64; }

// `x % T`: the low bits of a whole number or of the code point of a character, as a number of the type `T`. The result is NULL for a type that is no whole number of the language.
static char *compute_low_bits(char **table, const Operand *value, const Operand *type, const int64_t *types) {
    int place = 0;
    if (!is_whole_kind(value->kind) && value->kind != VALUE_CHAR) return NULL;
    while (place <= TYPE_BOOL && table[types[place]] != *(char *const *)type->value) place++;
    if (place > TYPE_BOOL) return NULL;
    int64_t kind = find_julia_part((const TypeDescription *)table[types[place]])->kind;
    if (!is_whole_kind(kind)) return NULL;
    int64_t whole = value->kind == VALUE_CHAR ? read_code_point(table, *(const uint32_t *)value->value) : read_operand_number(value).whole;
    return box_number(table, types[place], make_whole(kind, whole));
}

// `+` and the operations like it. Each function with `has_method` gives NULL for kinds of values for which the language computes nothing, when the code can then look for a method.
static char *compute_two_values(char **table, int64_t operation, bool has_method, const Operand *first, const Operand *second, const int64_t *types) {
    int64_t kind = first->kind, other = second->kind;
    // A shorter way to the result of `compute_numbers`.
    if (are_two_floats(first, second) && operation <= OPERATION_MULTIPLY) {
        double x = *(const double *)first->value, y = *(const double *)second->value;
        char *box = make_object(table, first->type, 8);
        *(double *)box = operation == OPERATION_ADD ? x + y : operation == OPERATION_SUBTRACT ? x - y : x * y;
        return box;
    }
    if (is_number_kind(kind) && is_number_kind(other)) return box_result(table, compute_numbers(table, operation, first, second, types), types);
    if (operation == OPERATION_ADD || operation == OPERATION_SUBTRACT) {
        if (kind == VALUE_CHAR && is_whole_kind(other)) return move_character(table, operation, first, second, types);
        if (operation == OPERATION_ADD && other == VALUE_CHAR && is_whole_kind(kind)) return move_character(table, operation, second, first, types);
        if (operation == OPERATION_SUBTRACT && kind == VALUE_CHAR && other == VALUE_CHAR) {
            int64_t code_point = read_code_point(table, *(const uint32_t *)first->value);
            return box_result(table, make_whole(VALUE_INT, code_point - (int64_t)read_code_point(table, *(const uint32_t *)second->value)), types);
        }
        if (kind == VALUE_POINTER && is_whole_kind(other) && other != VALUE_BOOL) {
            uint64_t address = *(const uint64_t *)first->value, distance = (uint64_t)read_operand_number(second).whole;
            char *box = make_object(table, first->type, 8);
            *(uint64_t *)box = operation == OPERATION_ADD ? address + distance : address - distance;
            return box;
        }
    }
    if (has_method) return NULL;
    char *bits = operation == OPERATION_REST && other == VALUE_DATA_TYPE ? compute_low_bits(table, first, second, types) : NULL;
    if (bits) return bits;
    refuse_two_values(table, operation, first, second, types);
}

// --------------------------------------------------------------------------------------------------------------------------- comparisons

enum { ORDER_LESS = -1, ORDER_EQUAL, ORDER_GREATER, ORDER_NONE };

static int compare_reals(double x, double y) { return x < y ? ORDER_LESS : x > y ? ORDER_GREATER : x == y ? ORDER_EQUAL : ORDER_NONE; }

// The order of a whole number and a float, by their exact values.
static int compare_whole_and_real(Number number, double real) {
    if (real != real) return ORDER_NONE;
    if (is_negative(number)) {
        if (real >= 0) return ORDER_LESS;
        if (real < -0x1p63) return ORDER_GREATER;
        int64_t whole = (int64_t)real;
        return number.whole != whole ? (number.whole < whole ? ORDER_LESS : ORDER_GREATER) : compare_reals((double)whole, real);
    }
    if (real < 0) return ORDER_GREATER;
    if (real >= 0x1p64) return ORDER_LESS;
    uint64_t whole = (uint64_t)real, own = (uint64_t)number.whole;
    return own != whole ? (own < whole ? ORDER_LESS : ORDER_GREATER) : compare_reals((double)whole, real);
}

static int compare_numbers(Number number, Number other) {
    bool is_real = is_float_kind(number.kind), is_other_real = is_float_kind(other.kind);
    if (is_real && is_other_real) return compare_reals(number.real, other.real);
    if (is_other_real) return compare_whole_and_real(number, other.real);
    if (is_real) {
        int order = compare_whole_and_real(other, number.real);
        return order == ORDER_NONE ? order : -order;
    }
    if (is_negative(number) != is_negative(other)) return is_negative(number) ? ORDER_LESS : ORDER_GREATER;
    return number.whole == other.whole ? ORDER_EQUAL : (uint64_t)number.whole < (uint64_t)other.whole ? ORDER_LESS : ORDER_GREATER;
}

// `isless` orders all floats: `-0.0` stands before `0.0`, and `NaN` behind each other number.
static bool is_number_less(Number number, Number other) {
    bool is_real = is_float_kind(number.kind), is_other_real = is_float_kind(other.kind);
    if (is_real && number.real != number.real) return false;
    if (is_other_real && other.real != other.real) return true;
    int order = compare_numbers(number, other);
    if (order != ORDER_EQUAL || !is_real) return order == ORDER_LESS;
    return __builtin_signbit(number.real) && !(is_other_real && __builtin_signbit(other.real)) && number.real == 0;
}

static bool holds_order(int64_t operation, int order) {
    switch (operation) {
    case OPERATION_LESS: return order == ORDER_LESS;
    case OPERATION_LESS_EQUAL: return order == ORDER_LESS || order == ORDER_EQUAL;
    case OPERATION_GREATER: return order == ORDER_GREATER;
    default: return order == ORDER_GREATER || order == ORDER_EQUAL;
    }
}

// What `test_operation` gives when the code must look for a method of the program, and when the tree of the language compares the two values: two arrays or
// two tuples by their elements, and values of the program by another comparison, such as `a < b` by `isless(a, b)`.
enum { TEST_NEEDS_METHOD = -1, TEST_NEEDS_TREE = -2 };

static bool is_open_tuple_kind(int64_t kind) { return kind == VALUE_OPEN_TUPLE; }

static int64_t count_elements(char **table, const Operand *operand) {
    return operand->kind == VALUE_ARRAY ? ((const Array *)operand->value)->count : count_shown_parts(table, (const Tuple *)operand->value);
}

// Whether two arrays, or two tuples, can be equal: they have the same count of elements, and the same names or none.
static bool have_same_shape(char **table, const Operand *first, const Operand *second) {
    if (count_elements(table, first) != count_elements(table, second)) return false;
    if (first->kind == VALUE_ARRAY) return true;
    bool has_names = is_named_tuple(table, first->value);
    if (has_names != is_named_tuple(table, second->value)) return false;
    const Tuple *tuple = (const Tuple *)first->value, *other = (const Tuple *)second->value;
    // The first part of a tuple with names is the symbol of its names.
    return !has_names || tuple->count == 0 || *(char *const *)find_part(table, tuple, 1) == *(char *const *)find_part(table, other, 1);
}

// Whether Julia has a method of `==` that no program can write for two values below an abstract type of the language, as `find_stopping_supertype` of the
// compiler says.
static bool has_missing_equality(char **table, const Operand *first, const Operand *second, const int64_t *types) {
    if (!is_struct_kind(first->kind) && !is_struct_kind(second->kind)) return false;
    for (int place = TYPE_NUMBER; place <= TYPE_ABSTRACT_CHAR; place++) {
        if (place == TYPE_REAL || (place == TYPE_NUMBER && first->type == second->type)) continue;
        if (is_below(table, first->type, types[place]) && is_below(table, second->type, types[place])) return true;
    }
    return is_weak(table, first) || is_weak(table, second) || is_missing(table, first) || is_missing(table, second) || are_own_arrays(table, first, second);
}

// `==` of two values. Without a method of the program, two values of a struct are equal when they are the same.
static int64_t test_equality(char **table, const Operand *first, const Operand *second, const int64_t *types) {
    int64_t kind = first->kind, other = second->kind;
    if (is_number_kind(kind) && is_number_kind(other)) return compare_numbers(read_operand_number(first), read_operand_number(second)) == ORDER_EQUAL;
    if (kind == VALUE_POINTER && other == VALUE_POINTER) return *(char *const *)first->value == *(char *const *)second->value;
    if (kind == other && (kind == VALUE_ARRAY || is_open_tuple_kind(kind))) return have_same_shape(table, first, second) ? TEST_NEEDS_TREE : false;
    if (has_missing_equality(table, first, second, types)) stop_operation(table, OPERATION_EQUAL, first, second);
    return is_same_value(table, first->value, second->value);
}

// Whether a value is a float of Julia: one of the language, or a struct below `AbstractFloat`.
static bool is_julia_float(char **table, const Operand *operand, const int64_t *types) {
    return is_float_kind(operand->kind) || is_struct_below(table, operand, types[TYPE_ABSTRACT_FLOAT]);
}

static bool has_minus_sign(Number number) { return is_float_kind(number.kind) ? __builtin_signbit(number.real) != 0 : is_negative(number); }

// `isequal` of two values. It is `==` but for floats, for addresses of two types, and for an array, which is equal to itself. The code makes the call `==` for a struct, which
// can have a method of the program.
static int64_t test_isequal(char **table, const Operand *first, const Operand *second, bool has_own, const int64_t *types) {
    if (is_missing(table, first) || is_missing(table, second)) return first->type == second->type;
    if (has_own) {
        // Julia asks for the sign of two values below `Real` when one of them is a float, and no program can write how.
        bool has_float = is_julia_float(table, first, types) || is_julia_float(table, second, types);
        // It compares the elements of two arrays with `isequal`, and never with the `==` of the program for the two arrays.
        if ((has_float && are_own_reals(table, first, second, types)) || are_own_arrays(table, first, second)) stop_operation(table, OPERATION_IS_EQUAL, first, second);
        return TEST_NEEDS_TREE;
    }
    if (is_number_kind(first->kind) && is_number_kind(second->kind)) {
        Number number = read_operand_number(first), other = read_operand_number(second);
        bool is_nan = number.real != number.real, is_other_nan = other.real != other.real;
        if (is_nan || is_other_nan) return is_nan && is_other_nan;
        return has_minus_sign(number) == has_minus_sign(other) && compare_numbers(number, other) == ORDER_EQUAL;
    }
    if (first->kind == VALUE_POINTER || first->value == second->value) return is_same_value(table, first->value, second->value);
    return test_equality(table, first, second, types);
}

// Who computes `hash(value, seed)`: the run process, a method of the program, or the tree of the language for the elements of an array or of a tuple. The code asks
// with the number of an operation without a method when the program has its own `==` or `isequal` for the value. Then two equal values can differ in each part, so
// the language has no hash for them.
static int64_t test_hash(char **table, int64_t operation, const Operand *first, const Operand *second) {
    if (second->kind != VALUE_UINT64 || operation >= OPERATION_WITHOUT_METHOD) throw_missing_method(table, OPERATION_HASH, first, second);
    if (can_have_method(first)) return TEST_NEEDS_METHOD;
    return first->kind == VALUE_ARRAY || is_open_tuple_kind(first->kind) ? TEST_NEEDS_TREE : true;
}

// The bits of a number for its hash, which two equal numbers of different types share: those of the whole number, or of the `Float64` when the value is no whole number.
// `-0.0` has other bits than `0`, and each `NaN` has the same ones.
static uint64_t read_hash_bits(Number number) {
    if (!is_float_kind(number.kind)) return (uint64_t)number.whole;
    double real = number.real;
    if (real >= -0x1p63 && real < 0x1p63 && real == (double)(int64_t)real && (real != 0 || !__builtin_signbit(real))) return (uint64_t)(int64_t)real;
    if (real >= 0x1p63 && real < 0x1p64) return (uint64_t)real;
    return real != real ? 0x7ff8000000000000u : (uint64_t)write_bits(real);
}

// `compiler/LanguageMethod.gl` has the same two numbers and computes the same hash for each exact type.
#define HASH_ARRAY_START ((int64_t)1 << 40)
#define HASH_TUPLE_START ((int64_t)2 << 40)

// `hash(value, seed)` of a value of an open type. For an array or a tuple, it is the hash of its count and of its names, with which the tree of the elements starts.
static int64_t compute_open_hash(char **table, char *value, int64_t seed, const int64_t *types) {
    Operand operand = read_operand(table, value);
    if (is_number_kind(operand.kind)) return mix_object_id(read_hash_bits(read_operand_number(&operand)), seed);
    if (operand.kind == VALUE_ARRAY) return mix_object_id(HASH_ARRAY_START + count_elements(table, &operand), seed);
    if (is_open_tuple_kind(operand.kind)) {
        const Tuple *tuple = (const Tuple *)value;
        uint64_t hash = mix_object_id(HASH_TUPLE_START + count_elements(table, &operand), seed);
        if (!is_named_tuple(table, value)) return hash;
        static const Text no_names = {.count = 0};
        // The first part of a tuple with names is the symbol of its names.
        return mix_object_id(compute_text_hash(tuple->count ? *(const Text *const *)find_part(table, tuple, 1) : &no_names), hash);
    }
    if (is_struct_kind(operand.kind)) {
        // Julia reads the parts of a number, the characters of a text and the elements of an array.
        bool is_julia_value = is_below(table, operand.type, types[TYPE_REAL]) || is_below(table, operand.type, types[TYPE_ABSTRACT_STRING]) ||
                              is_below(table, operand.type, types[TYPE_ABSTRACT_CHAR]) || is_julia_array(table, &operand);
        if (is_julia_value || is_weak(table, &operand)) stop_operation(table, OPERATION_HASH, &operand, NULL);
    }
    return mix_object_id(compute_open_object_id(table, value), seed);
}

// Whether Julia orders two values that the language does not order: two texts, symbols, arrays or tuples, and two values below `Real`, one of which is a struct.
// It has only `<` for two addresses of different types.
static bool orders_values(char **table, int64_t operation, const Operand *first, const Operand *second, const int64_t *types) {
    int64_t kind = first->kind;
    if (is_struct_kind(kind) || is_struct_kind(second->kind)) {
        if (are_own_reals(table, first, second, types)) return true;
        for (int place = TYPE_ABSTRACT_STRING; place <= TYPE_ABSTRACT_CHAR; place++) {
            if (is_below(table, first->type, types[place]) && is_below(table, second->type, types[place])) return true;
        }
        return are_own_arrays(table, first, second);
    }
    if (kind != second->kind) return false;
    if (kind == VALUE_POINTER) return first->type == second->type || operation == OPERATION_LESS;
    if (is_open_tuple_kind(kind)) return is_named_tuple(table, first->value) == is_named_tuple(table, second->value);
    return kind == VALUE_TEXT || kind == VALUE_SYMBOL || kind == VALUE_ARRAY;
}

// Whether `<` of Julia does not call `isless` for two values: it reads the numbers of two addresses, and compares the parts of two tuples without names with `==` and `<`.
static bool has_own_less(char **table, const Operand *first, const Operand *second) {
    if (first->kind != second->kind) return false;
    return first->kind == VALUE_POINTER || (is_open_tuple_kind(first->kind) && !is_named_tuple(table, first->value) && !is_named_tuple(table, second->value));
}

// A comparison of two values, as 0 or 1, or `TEST_NEEDS_METHOD` or `TEST_NEEDS_TREE`.
static int64_t test_operation(char **table, int64_t operation, char *first_value, char *second_value, const int64_t *types) {
    Operand first = read_operand(table, first_value), second = read_operand(table, second_value);
    // A loop asks whether `iterate_value` gives the elements of its value, and an `end` in an index asks for the last index. Each other value goes to `iterate` or to `lastindex`.
    if (operation == OPERATION_ITERATE || operation == OPERATION_LAST_INDEX) {
        if (first.kind == VALUE_ARRAY || is_open_tuple_kind(first.kind) || first.kind == VALUE_TEXT || first.kind == VALUE_CHAR || is_number_kind(first.kind)) return true;
        return operation == OPERATION_ITERATE && first.kind == VALUE_STRUCT && is_entry_type(table, first.type, first.part, record_type_name);
    }
    if (get_operation(operation) == OPERATION_HASH) return test_hash(table, operation, &first, &second);
    bool has_method = operation < OPERATION_WITHOUT_METHOD, has_tree = operation < OPERATION_WITHOUT_TREE;
    // In a code without a tree, each struct is one of the language, such as `missing` or an exception. No method of the program takes it, so the comparison ends here.
    bool has_own = has_tree && (can_have_method(&first) || can_have_method(&second));
    if (has_own && has_method) return TEST_NEEDS_METHOD;
    operation = get_operation(operation);
    if (operation == OPERATION_IS_EQUAL) return test_isequal(table, &first, &second, has_own, types);
    if (are_two_floats(&first, &second) && operation != OPERATION_IS_LESS) {
        int order = compare_reals(*(const double *)first.value, *(const double *)second.value);
        if (operation == OPERATION_EQUAL || operation == OPERATION_NOT_EQUAL) return (order == ORDER_EQUAL) == (operation == OPERATION_EQUAL);
        return holds_order(operation, order);
    }
    if (is_number_kind(first.kind) && is_number_kind(second.kind)) {
        Number number = read_operand_number(&first), other = read_operand_number(&second);
        if (operation == OPERATION_IS_LESS) return is_number_less(number, other);
        int order = compare_numbers(number, other);
        if (operation == OPERATION_EQUAL || operation == OPERATION_NOT_EQUAL) return (order == ORDER_EQUAL) == (operation == OPERATION_EQUAL);
        return holds_order(operation, order);
    }
    if (operation == OPERATION_EQUAL) return test_equality(table, &first, &second, types);
    if (operation == OPERATION_NOT_EQUAL) {
        int64_t result = has_own ? TEST_NEEDS_TREE : test_equality(table, &first, &second, types);
        return result < 0 ? result : !result;
    }
    if (first.kind == VALUE_CHAR && second.kind == VALUE_CHAR) {
        uint32_t character = *(const uint32_t *)first.value, other = *(const uint32_t *)second.value;
        return holds_order(operation == OPERATION_IS_LESS ? OPERATION_LESS : operation, character < other ? ORDER_LESS : character > other ? ORDER_GREATER : ORDER_EQUAL);
    }
    if (is_missing(table, &first) || is_missing(table, &second)) {
        // `missing` stands behind each other value in the order of `isless`.
        if (operation == OPERATION_IS_LESS) return !is_missing(table, &first);
        // The other comparisons of a struct call `<` and `==`, and the program can have these two for `Missing`.
        if (!has_own || operation == OPERATION_LESS) stop_operation(table, operation, &first, &second);
    }
    if (has_own && operation != OPERATION_IS_LESS) {
        // Julia changes two values below `Real` into one type for `<` and `<=`, and no program can write how.
        bool is_first = operation == OPERATION_LESS || operation == OPERATION_LESS_EQUAL;
        if (is_first && are_own_reals(table, &first, &second, types)) stop_operation(table, operation, &first, &second);
        return TEST_NEEDS_TREE;
    }
    // The language has no order of the two values. A method of the program can have one: the method of the operation, or the one that its tree calls.
    if (has_method) return TEST_NEEDS_METHOD;
    if (has_tree && !(operation == OPERATION_LESS && has_own_less(table, &first, &second))) return TEST_NEEDS_TREE;
    if (orders_values(table, operation, &first, &second, types)) stop_operation(table, operation, &first, &second);
    throw_missing_method(table, operation, &first, &second);
}

// ------------------------------------------------------------------------------------------------------------------ a place with a type

// Whether each part of a tuple can be a name with its value. `convert(NamedTuple, value)` of Julia takes only such a tuple: `()`, `((:a, 1),)` or `(:a => 1,)`.
static bool holds_pairs(char **table, const Tuple *tuple) {
    for (TuplePart part = {.tuple = tuple}; find_next_part(table, &part);) {
        const TypeDescription *description = (const TypeDescription *)table[part.type];
        int64_t kind = find_julia_part(description)->kind;
        if (!holds_parts(description) && !is_struct_kind(kind) && kind != VALUE_ARRAY) return false;
    }
    return true;
}

// Whether `convert` of Julia takes a value for a type that the language does not change it into. Each struct below `Number` or `AbstractChar` takes a number.
static RARE bool converts_value(char **table, int64_t needed, const JuliaPart *place, const Operand *value, const int64_t *types) {
    bool is_number = is_number_kind(value->kind);
    const TypeDescription *description = (const TypeDescription *)table[needed];
    if (place->kind == VALUE_NOTHING) return true;
    // Julia changes each part of a tuple for a type such as `Tuple{Int,Vararg{String}}`, whose list has one type more than each value has parts.
    if (description->kind == DESCRIPTION_REPEATED)
        return is_open_tuple_kind(value->kind) && !is_named_tuple(table, value->value) &&
               count_shown_parts(table, (const Tuple *)value->value) >= description->places[description->place_count] - 1;
    if (place->kind == VALUE_POINTER) return value->kind == VALUE_POINTER || value->kind == VALUE_INT;
    if (is_whole_kind(place->kind)) return value->kind == VALUE_POINTER || (place->kind == VALUE_BOOL && is_struct_below(table, value, types[TYPE_REAL]));
    // Julia makes a `Vector` only from an array with one dimension.
    if (place->kind == VALUE_ARRAY) return value->kind == VALUE_ARRAY || (is_struct_kind(value->kind) && is_own_list(table, (const TypeDescription *)table[value->type]));
    if (description->kind == DESCRIPTION_TUPLE) return has_part_names(place) && is_open_tuple_kind(value->kind) && holds_pairs(table, (const Tuple *)value->value);
    if (place->kind == VALUE_TUPLE || place->kind == VALUE_NAMED_TUPLE) {
        // Julia gives the parts of a tuple the names of the place, and it takes no names away.
        bool has_names = place->kind == VALUE_NAMED_TUPLE;
        if (!is_open_tuple_kind(value->kind)) return false;
        if (is_named_tuple(table, value->value)) return has_names && has_written_names(table, place, value->value);
        return has_names || place->count == count_shown_parts(table, (const Tuple *)value->value);
    }
    if ((is_struct_kind(place->kind) || place->kind == VALUE_OPEN) && (is_number || value->kind == VALUE_CHAR || value->kind == VALUE_POINTER)) {
        int64_t above = place->kind == VALUE_OPEN ? needed : 0;
        const int64_t numbers[] = {types[TYPE_INT], types[TYPE_UINT64], types[TYPE_FLOAT64], types[TYPE_CHAR]};
        for (int index = 0; index < 4; index++) {
            if (above && is_accepted(table, numbers[index], &above, 1, NULL)) return true;
        }
        return is_struct_kind(place->kind) && (is_below(table, needed, types[TYPE_NUMBER]) || is_below(table, needed, types[TYPE_ABSTRACT_CHAR]));
    }
    return false;
}

// A value of an open type as a value for a place of the type `type`, as `convert` of Julia does. A number and a character change into a type of numbers and
// into a character. The code or the caller then takes the value out of its box. The `MethodError` of a value that does not change has the type which
// Julia takes for the place: the other type of a union with `Nothing`. When a method of `convert` can change the value, the result is NULL, and the code calls
// the method (`needed_type`).
static char *convert_value(char **table, int64_t type, char *value, const int64_t *types) {
    if (can_hold_value(table, type, value)) return value;
    int64_t needed = find_needed_type(table, type);
    Operand operand = read_operand(table, value);
    if (needed) {
        const JuliaPart *place = find_julia_part((const TypeDescription *)table[needed]);
        if ((is_number_kind(place->kind) || place->kind == VALUE_CHAR) && (is_number_kind(operand.kind) || operand.kind == VALUE_CHAR))
            return convert_operand(table, &operand, needed, place->kind);
    }
    if (types[TAKES_NEEDED_TYPE]) {
        get_machine(table)->needed_type = (const TypeDescription *)table[type];
        return NULL;
    }
    if (needed) {
        const JuliaPart *place = find_julia_part((const TypeDescription *)table[needed]);
        if (converts_value(table, needed, place, &operand, types)) {
            char name[TYPE_NAME_ROOM];
            write_type_name(table, name, &operand);
            snprintf(fault_text, sizeof fault_text, "Giulia does not change a value of `%s` into `%s` yet, and Julia does", name, name_type(table, type));
            stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
        }
    }
    if (is_empty_union((const TypeDescription *)table[type])) {
        // Julia has a method of `convert` for this type, which throws.
        stop(table, FAULT_ARGUMENT, ARGUMENT_NO_VALUE, 0);
    }
    char name[TYPE_NAME_ROOM];
    write_type_name(table, name, &operand);
    snprintf(fault_text, sizeof fault_text, "no method changes a value of %s into %s", name, name_type(table, type));
    write_conversion_text(table, value, type);
    refuse_values(table, needed ? needed : type, 1, (const char *const *)&value);
}

// ------------------------------------------------------------------------------------------------------------------- arrays, texts and tuples

// Whether an element of an array or a field has no value yet: 0 or 1, or -1 for a type whose values always have one. The first address in the value says it.
static int find_undefined(char **table, int64_t type, const char *place) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (holds_address(part) || part->kind == VALUE_SYMBOL || part->kind == VALUE_DATA_TYPE || part->kind == VALUE_VAL) return *(char *const *)place == NULL;
    if (!has_inline_parts(part->kind)) return -1;
    for (int64_t index = 0; index < part->count; index++) {
        int found = find_undefined(table, part->fields[2 * index + 1], place + part->fields[2 * index]);
        if (found >= 0) return found;
    }
    return -1;
}

// The bytes of an element in an array: an address, or the value itself.
static int64_t get_element_size(char **table, const Operand *array) { return ((const TypeDescription *)table[array->type])->size; }

// The value of an element. An address is the value itself, and a number of 8 bytes needs only a box.
static char *read_element(char **table, const Operand *array, int64_t index) {
    const int64_t type = array->part->count;
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    const char *place = ((const Array *)array->value)->elements + index * get_element_size(table, array);
    if (holds_address(part)) {
        char *value = *(char *const *)place;
        if (!value) stop(table, FAULT_UNDEFINED, 0, 0);
        return value;
    }
    if (part->kind == VALUE_INT || part->kind == VALUE_FLOAT64) {
        char *box = make_object(table, type, 8);
        *(int64_t *)box = *(const int64_t *)place;
        return box;
    }
    if (find_undefined(table, type, place) == 1) stop(table, FAULT_UNDEFINED, 0, 0);
    return make_open_value(table, type, place);
}

// The place of the first byte of the character that has the byte at `place`. A byte that belongs to no character before it is a character of its own.
static int64_t find_character_start(const uint8_t *bytes, int64_t place) {
    if ((bytes[place] & 0xc0) != 0x80) return place;
    for (int64_t distance = 1; distance <= 3 && distance <= place; distance++) {
        uint8_t byte = bytes[place - distance];
        if ((byte & 0xc0) == 0x80) continue;
        // The first byte of a character says how many bytes follow it.
        return byte >= (distance == 1 ? 0xc0 : distance == 2 ? 0xe0 : 0xf0) && byte <= 0xf7 ? place - distance : place;
    }
    return place;
}

// The character that starts with the byte at `place`, from 0 on. A byte that starts none is a character of its own.
static uint32_t decode_character(const Text *text, int64_t place) {
    const uint8_t *bytes = (const uint8_t *)text->bytes;
    uint32_t character = (uint32_t)bytes[place] << 24;
    if (bytes[place] < 0xc0 || bytes[place] > 0xf7) return character;
    int more = character >= 0xf0000000 ? 3 : character >= 0xe0000000 ? 2 : 1;
    for (int part = 1; part <= more && place + part < text->count && (bytes[place + part] & 0xc0) == 0x80; part++)
        character |= (uint32_t)bytes[place + part] << (24 - 8 * part);
    return character;
}

// The character of a text at the index of a byte. A byte behind the first one of a character is no index.
static uint32_t read_text_character(char **table, const Text *text, int64_t index) {
    if ((uint64_t)index - 1 >= (uint64_t)text->count) stop(table, FAULT_TEXT_BOUNDS, index, (int64_t)text);
    if (find_character_start((const uint8_t *)text->bytes, index - 1) != index - 1) stop(table, FAULT_TEXT_INDEX, index, (int64_t)text);
    return decode_character(text, index - 1);
}

// The count of the bytes of a character in a text. The bytes stand at the high end of the character.
static int64_t count_character_bytes(uint32_t character) {
    return character ? 4 - __builtin_ctz(character) / 8 : 1;
}

// A walk over the parts that a tuple such as `(steps..., step)` gets.
typedef struct {
    char *const *sources;
    const int8_t *are_lists;            // NULL when no source is a list
    const int64_t *types;               // the numbers of the types of the language, as for an operation
    int64_t source_count, source, passed;    // where the walk is: the place of a source, and how many of its elements the walk passed, or in a text how many bytes
    TuplePart part;                     // the walk over a source that is a tuple
    int64_t type;                       // the type of the part in the new tuple
    const char *value;                  // its value, as `make_typed_tuple` takes it
    uint32_t character;                 // the value of a part that is a character of a text
    int64_t inline_type;                // the type of a tuple in the place of an element, whose part is a tuple of its own, or 0
} SourceWalk;

// The part is the value at a place of a type: an element of an array, or a field of a pair.
static void read_source_place(char **table, SourceWalk *walk, int64_t type, const char *place) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    walk->value = holds_address(part) ? *(const char *const *)place : place;
    walk->type = holds_address(part) ? get_type(walk->value) : type;
    if (is_inline_tuple_kind(part->kind)) {
        walk->type = part->seed;
        walk->inline_type = type;
    }
}

static void read_source_element(char **table, SourceWalk *walk, const Operand *array, int64_t index) {
    const char *place = ((const Array *)array->value)->elements + index * get_element_size(table, array);
    if (find_undefined(table, array->part->count, place) == 1) stop(table, FAULT_UNDEFINED, 0, 0);
    read_source_place(table, walk, array->part->count, place);
}

static bool find_next_source_part(char **table, SourceWalk *walk) {
    for (; walk->source < walk->source_count; walk->source++, walk->passed = 0) {
        char *source = walk->sources[walk->source];
        int64_t passed = walk->passed++;
        walk->inline_type = 0;
        if (!walk->are_lists || !walk->are_lists[walk->source]) {
            if (passed) continue;
            walk->value = source;
            walk->type = get_type(source);
            return true;
        }
        Operand list = read_operand(table, source);
        if (is_open_tuple_kind(list.kind)) {
            if (passed == 0) walk->part = (TuplePart){.tuple = (const Tuple *)source};
            // The first part of a tuple with names is the symbol with its names.
            if (passed == 0 && is_named_tuple(table, source)) find_next_part(table, &walk->part);
            // The number of a list is 1 and the count of the first parts that the new tuple does not get.
            for (int skipped = walk->are_lists[walk->source]; passed == 0 && skipped > 1; skipped--) find_next_part(table, &walk->part);
            if (!find_next_part(table, &walk->part)) continue;
            walk->value = walk->part.is_address ? *(const char *const *)walk->part.value : walk->part.value;
            walk->type = walk->part.is_address ? get_type(walk->value) : walk->part.type;
            return true;
        } else if (list.kind == VALUE_TEXT) {
            const Text *text = (const Text *)source;
            if (passed == text->count) continue;
            walk->character = read_text_character(table, text, passed + 1);
            walk->passed = passed + count_character_bytes(walk->character);
            walk->value = (const char *)&walk->character;
            walk->type = walk->types[TYPE_CHAR];
            return true;
        } else if (list.kind == VALUE_CHAR || is_julia_number(table, &list, walk->types)) {
            // A number and a character have one element, which is the value itself.
            if (passed) continue;
            walk->value = source;
            walk->type = get_type(source);
            return true;
        } else if (list.kind == VALUE_STRUCT && is_entry_type(table, list.type, list.part, record_type_name)) {
            // A pair gives its two values.
            if (passed == 2) continue;
            read_source_place(table, walk, list.part->fields[2 * passed + 1], source + list.part->fields[2 * passed]);
            return true;
        } else if (list.kind != VALUE_ARRAY) {
            char name[TYPE_NAME_ROOM];
            write_type_name(table, name, &list);
            snprintf(fault_text, sizeof fault_text, "`...` takes the elements of a tuple, a pair, an array, a text, a character or a number, and this value has the type %s", name);
            stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
        }
        if (passed == ((const Array *)source)->count) continue;
        read_source_element(table, walk, &list, passed);
        return true;
    }
    return false;
}

// The first walk finds the types of the parts, which say how large the tuple is. The tuple gets them before the second walk, because a search for free memory reads them when
// this walk makes a tuple for a part. The list of the types stays for the next tuple, with 4 bytes for each part of the largest one.
static char *collect_tuple(char **table, int64_t type, int64_t count, char *const *values, const int8_t *are_lists, const int64_t *types) {
    static int32_t *part_types;
    static int64_t room;
    const SourceWalk start = {.sources = values, .are_lists = are_lists, .types = types, .source_count = count};
    int64_t part_count = 0;
    for (SourceWalk walk = start; find_next_source_part(table, &walk);) {
        if (part_count == room) {
            room = 2 * room + 16;
            part_types = reallocate(part_types, room * sizeof *part_types);
        }
        part_types[part_count++] = (int32_t)walk.type;
    }
    TuplePart part = {.end = get_values_place(part_count)};
    for (int64_t index = 0; index < part_count; index++) add_part(table, &part, part_types[index]);
    Tuple *tuple = (Tuple *)make_object(table, type, part.end);
    tuple->count = part_count;
    if (part_count) memcpy(tuple->types, part_types, part_count * sizeof *part_types);
    part = (TuplePart){.tuple = tuple};
    for (SourceWalk walk = start; find_next_source_part(table, &walk);) {
        const char *value = walk.inline_type ? make_open_value(table, walk.inline_type, walk.value) : walk.value;
        find_next_part(table, &part);
        if (part.is_address) memcpy((char *)part.value, &value, sizeof value);
        else memcpy((char *)part.value, value, part.description->size);
    }
    return (char *)tuple;
}

// A part of a tuple with names. The name stands in the symbol with all names of a tuple or in one of its own.
typedef struct {
    const char *name;
    int64_t size, type;
    const char *value;                  // as `make_typed_tuple` takes it
} NamedPart;

// A name keeps its first place, and the last value with it wins.
static int64_t put_named_part(NamedPart *parts, int64_t count, NamedPart part) {
    int64_t place = 0;
    while (place < count && (parts[place].size != part.size || memcmp(parts[place].name, part.name, part.size) != 0)) place++;
    parts[place] = part;
    return place == count ? count + 1 : count;
}

// The symbol with the names of some parts, such as `width,height`.
static const Text *join_names(char **table, const NamedPart *parts, int64_t count) {
    int64_t name_bytes = 0;
    for (int64_t index = 0; index < count; index++) name_bytes += parts[index].size + 1;
    int64_t joined[(sizeof(Text) + name_bytes) / 8 + 1];
    Text *text = (Text *)joined;
    text->count = 0;
    for (int64_t index = 0; index < count; index++) {
        if (index) text->bytes[text->count++] = ',';
        memcpy(text->bytes + text->count, parts[index].name, parts[index].size);
        text->count += parts[index].size;
    }
    return find_symbol(table, text);
}

static char *make_named_parts(char **table, int64_t type, const NamedPart *parts, int64_t count, const int64_t *types) {
    if (!count) return make_tuple(table, type, 0, NULL);
    // The addresses of the values stand on the stack, so a search for free memory does not move them.
    int64_t part_types[count + 1];
    char *part_values[count + 1];
    const Text *symbol = join_names(table, parts, count);
    part_types[0] = types[TYPE_SYMBOL];
    part_values[0] = (char *)&symbol;
    for (int64_t index = 0; index < count; index++) {
        part_types[index + 1] = parts[index].type;
        part_values[index + 1] = (char *)parts[index].value;
    }
    return make_typed_tuple(table, type, count + 1, part_types, part_values);
}

static char *collect_names(char **table, int64_t type, int64_t count, char *const *values, const int8_t *are_lists, const Text *const *names, const int64_t *types) {
    int64_t limit = 0, part_count = 0;
    for (int64_t source = 0; source < count; source++) {
        limit += are_lists[source] ? ((const Tuple *)values[source])->count : 1;
    }
    NamedPart parts[limit + 1];
    for (int64_t source = 0; source < count; source++) {
        if (!are_lists[source]) {
            part_count = put_named_part(parts, part_count, (NamedPart){names[source]->bytes, names[source]->count, get_type(values[source]), values[source]});
            continue;
        }
        TuplePart part = {.tuple = (const Tuple *)values[source]};
        if (!find_next_part(table, &part)) continue;
        const char *name = (*(const Text *const *)part.value)->bytes;
        for (int64_t place = 1; find_next_part(table, &part); place++) {
            int64_t size = (int64_t)strcspn(name, ",");
            const char *value = part.is_address ? *(const char *const *)part.value : part.value;
            if (place >= are_lists[source]) part_count = put_named_part(parts, part_count, (NamedPart){name, size, part.type, value});
            name += size + 1;
        }
    }
    return make_named_parts(table, type, parts, part_count, types);
}

// The names of `NamedTuple{names}(values)`, which Julia checks from left to right: `names` is a tuple of symbols, and no two of them are equal.
static int64_t read_given_names(char **table, const char *names, const int64_t *types, NamedPart *parts) {
    int64_t count = 0;
    for (TuplePart part = {.tuple = (const Tuple *)names}; find_next_part(table, &part); count++) {
        if (find_julia_part(part.description)->kind != VALUE_SYMBOL) stop(table, FAULT_TYPE, (int64_t)take_part(table, part.tuple, part.index), types[TYPE_SYMBOL]);
        const Text *name = *(const Text *const *)part.value;
        if (memchr(name->bytes, ',', name->count)) {
            snprintf(fault_text, sizeof fault_text, "a part of a tuple with the name `%s` is not in the language yet, because the name has a comma", name->bytes);
            stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
        }
        // Two equal names are one symbol, so they have one address.
        for (int64_t place = 0; place < count; place++) {
            if (parts[place].name != name->bytes) continue;
            snprintf(fault_text, sizeof fault_text, "duplicate field name in NamedTuple: \"%s\" is not unique", name->bytes);
            stop(table, FAULT_C_FUNCTION, 0, 0);
        }
        parts[count] = (NamedPart){.name = name->bytes, .size = name->count};
    }
    return count;
}

// `NamedTuple{names}(values)`. The values are the elements of a list, as in `(values...,)`, and a tuple with names gives its parts with these names.
static char *name_values(char **table, int64_t type, int64_t tuple_type, const char *names, char *values, const int64_t *types) {
    if (!is_tuple(table, names) || is_named_tuple(table, names)) stop(table, FAULT_TYPE, (int64_t)names, tuple_type);
    NamedPart parts[((const Tuple *)names)->count + 1];
    int64_t count = read_given_names(table, names, types, parts);
    if (is_named_tuple(table, values)) {
        const Tuple *source = (const Tuple *)values;
        for (TuplePart name = {.tuple = (const Tuple *)names}; find_next_part(table, &name);) {
            const Text *symbol = *(const Text *const *)name.value;
            int64_t place = find_named_part(table, source, symbol);
            if (!place) take_named_part(table, source, symbol);
            TuplePart found = walk_to_part(table, source, place);
            parts[name.index - 1].type = found.type;
            parts[name.index - 1].value = found.is_address ? *(const char *const *)found.value : found.value;
        }
        return make_named_parts(table, type, parts, count, types);
    }
    // The symbol of the names is the first part. The tuple without parts has none.
    static const int8_t are_lists[] = {0, 1};
    char *sources[] = {NULL, values};
    bool has_names = count > 0;
    if (has_names) {
        const Text *symbol = join_names(table, parts, count);
        sources[0] = make_open_value(table, types[TYPE_SYMBOL], (const char *)&symbol);
    }
    char *tuple = collect_tuple(table, type, 1 + has_names, sources + !has_names, are_lists + !has_names, types);
    if (((const Tuple *)tuple)->count != count + has_names) {
        snprintf(fault_text, sizeof fault_text, "NamedTuple names and field types must have matching lengths");
        stop(table, FAULT_C_FUNCTION, 0, 0);
    }
    return tuple;
}

// An index that is no whole number throws the `ArgumentError` of Julia, and an array of indexes ends the run.
_Noreturn static RARE void refuse_index(char **table, int64_t operation, const Operand *array, const Operand *index) {
    if (index->kind == VALUE_ARRAY) stop_operation(table, operation, array, index);
    char name[TYPE_NAME_ROOM], *text;
    size_t size;
    write_type_name(table, name, index);
    write_value_text(table, index->value, &text, &size);
    snprintf(fault_text, sizeof fault_text, INDEX_MESSAGE_START "%.*s of type %s", (int)size, text, name);
    free(text);
    stop(table, FAULT_ARGUMENT, ARGUMENT_INDEX, 0);
}

// Whether a value can be the index of an element or of a character.
static bool is_index_kind(int64_t kind) { return kind == VALUE_INT || (is_whole_kind(kind) && kind != VALUE_BOOL); }

// The index of an array as a number.
static int64_t read_index(char **table, int64_t operation, const Operand *array, const Operand *index, const int64_t *types) {
    if (index->kind == VALUE_INT) return *(const int64_t *)index->value;
    if (is_struct_below(table, index, types[TYPE_INTEGER])) stop_operation(table, operation, array, index);
    if (!is_index_kind(index->kind)) refuse_index(table, operation, array, index);
    return read_operand_number(index).whole;
}

// The place of an element, from 0 on. A number without a sign from 2^63 on is outside of each array.
static int64_t check_place(char **table, const Operand *array, int64_t index) {
    if ((uint64_t)index - 1 >= (uint64_t)((const Array *)array->value)->count) stop(table, FAULT_INDEX, index, (int64_t)array->value);
    return index - 1;
}

static void note_array_write(char **table, const Operand *array, int64_t index) {
    void (*note_write)(char **, char *, int64_t, int64_t) = get_machine(table)->note_write;
    if (note_write) note_write(table, array->value, index, array->type);
}

// Whether a value is an array or a tuple of symbols, which gives some parts of a tuple with names.
static bool holds_symbols(char **table, const Operand *operand) {
    if (operand->kind == VALUE_ARRAY) return find_julia_part((const TypeDescription *)table[operand->part->count])->kind == VALUE_SYMBOL;
    if (!is_open_tuple_kind(operand->kind) || is_named_tuple(table, operand->value)) return false;
    const Tuple *parts = (const Tuple *)operand->value;
    for (int64_t place = 1; place <= count_shown_parts(table, parts); place++) {
        if (read_operand(table, take_part(table, parts, place)).kind != VALUE_SYMBOL) return false;
    }
    return true;
}

// Whether a value is an array or a list of whole numbers, which gives some characters of a text. The items of a `Vector{Union{}}` are whole numbers too, because it has none.
static bool holds_places(char **table, const Operand *operand) {
    if (!is_julia_array(table, operand)) return false;
    int64_t item = find_item_type(table, (const TypeDescription *)table[operand->type]);
    const TypeDescription *description = item ? (const TypeDescription *)table[item] : NULL;
    return description && (is_whole_kind(find_julia_part(description)->kind) || is_empty_union(description));
}

// The part of a tuple. Julia changes each number into an `Int` for it, and a symbol finds the part of a tuple with names.
static char *read_tuple_part(char **table, bool has_method, const Operand *tuple, const Operand *index) {
    const Tuple *parts = (const Tuple *)tuple->value;
    bool has_names = is_named_tuple(table, tuple->value);
    if (has_names && index->kind == VALUE_SYMBOL) return take_named_part(table, parts, *(const Text *const *)index->value);
    if (has_names ? index->kind != VALUE_INT : !is_number_kind(index->kind)) {
        if (has_method) return NULL;
        if (has_names ? holds_symbols(table, index) : is_julia_array(table, index)) stop_operation(table, OPERATION_READ, tuple, index);
        throw_missing_method(table, OPERATION_READ, tuple, index);
    }
    int64_t place = convert_number(table, read_operand_number(index), VALUE_INT).whole;
    if (place < 1 || place > count_shown_parts(table, parts)) stop(table, FAULT_INDEX, place, (int64_t)tuple->value);
    return take_part(table, parts, place + has_names);
}

static char *compute_read(char **table, bool has_method, const Operand *object, const Operand *index, const int64_t *types) {
    if (object->kind == VALUE_ARRAY) {
        if (!is_index_kind(index->kind) && has_method) return NULL;
        return read_element(table, object, check_place(table, object, read_index(table, OPERATION_READ, object, index, types)));
    }
    if (is_open_tuple_kind(object->kind)) return read_tuple_part(table, has_method, object, index);
    // A number without a sign from 2^63 on is outside of each text.
    if (object->kind == VALUE_TEXT && is_index_kind(index->kind))
        return box_character(table, types[TYPE_CHAR], read_text_character(table, (const Text *)object->value, read_operand_number(index).whole));
    if (has_method) return NULL;
    bool is_string = object->kind == VALUE_TEXT || is_struct_below(table, object, types[TYPE_ABSTRACT_STRING]);
    bool is_taken = object->kind == VALUE_DATA_TYPE || is_julia_array(table, object) || (is_string && holds_places(table, index)) ||
                      (is_number_kind(index->kind) && is_struct_kind(object->kind) && is_entry_type(table, object->type, object->part, record_type_name)) ||
                      (is_julia_whole(table, index, types) && (is_julia_text(table, object, types) || is_julia_number(table, object, types)));
    if (is_taken) stop_operation(table, OPERATION_READ, object, index);
    throw_missing_method(table, OPERATION_READ, object, index);
}

// The next element of a value in a place of an open type, as `iterate` of Julia gives it, or NULL after the last one. `place` starts with a 0 and says how far the walk
// is: the number of the elements before this one, and in a text the number of the bytes. An array can grow or lose elements between two calls. An assignment such as `a, b = value` needs its
// part `needed`, so the run throws the `BoundsError` of Julia when the value does not have it. In a loop, `needed` is 0.
static char *iterate_value(char **table, char *value, int64_t *place, int64_t needed, const int64_t *types) {
    Operand operand = read_operand(table, value);
    int64_t passed = (*place)++;
    if (operand.kind == VALUE_ARRAY) {
        if (passed < ((const Array *)value)->count) return read_element(table, &operand, passed);
    } else if (is_open_tuple_kind(operand.kind)) {
        const Tuple *parts = (const Tuple *)value;
        if (passed < count_shown_parts(table, parts)) return take_part(table, parts, passed + 1 + is_named_tuple(table, value));
    } else if (operand.kind == VALUE_TEXT) {
        const Text *text = (const Text *)value;
        if (passed < text->count) {
            uint32_t character = read_text_character(table, text, passed + 1);
            *place = passed + count_character_bytes(character);
            return box_character(table, types[TYPE_CHAR], character);
        }
    } else if (is_julia_number(table, &operand, types) || operand.kind == VALUE_CHAR) {
        if (passed == 0) return value;
    } else if (operand.kind == VALUE_STRUCT && is_entry_type(table, operand.type, operand.part, record_type_name)) {
        // A pair gives its two values.
        if (passed < 2) return make_open_value(table, operand.part->fields[2 * passed + 1], value + operand.part->fields[2 * passed]);
    } else {
        // The code calls an own `iterate` before it comes here, so no method takes the value.
        throw_missing_method(table, OPERATION_ITERATE, &operand, NULL);
    }
    if (needed) stop(table, FAULT_INDEX, needed, (int64_t)value);
    return NULL;
}

// The number of the elements of a value that has too few of them for an index or for `a, b = value`. A number and a character have one, and a pair has two. An array of a program
// without open values, such as the compiler, can have no number of a type.
static int64_t count_few_elements(char **table, char *value) {
    if (get_type(value) == 0) return ((const Array *)value)->count;
    Operand operand = read_operand(table, value);
    if (is_open_tuple_kind(operand.kind)) return count_shown_parts(table, (const Tuple *)value);
    if (operand.kind == VALUE_TEXT) return ((const Text *)value)->count;
    if (operand.kind == VALUE_STRUCT) return is_entry_type(table, operand.type, operand.part, record_type_name) ? 2 : 1;
    return is_number_kind(operand.kind) || operand.kind == VALUE_CHAR ? 1 : ((const Array *)value)->count;
}

static char *make_nothing(char **table, const int64_t *types) { return make_object(table, types[TYPE_NOTHING], 0); }

// What `iterate` gives for an element: a tuple with the element and the next state.
static char *make_element_pair(char **table, char *element, char *state, const int64_t *types) {
    char *parts[] = {element, state};
    return make_tuple(table, types[TYPE_TUPLE], 2, parts);
}

// `iterate(object)`, whose `state` is NULL, and `iterate(object, state)` for a value of the language. The state of an array, a tuple and a text is the index of the next element.
static char *compute_iterate(char **table, bool has_method, const Operand *object, const Operand *state, const int64_t *types) {
    int64_t kind = object->kind;
    bool has_places = kind == VALUE_ARRAY || is_open_tuple_kind(kind) || kind == VALUE_TEXT;
    bool is_character = kind == VALUE_CHAR || is_struct_below(table, object, types[TYPE_ABSTRACT_CHAR]);
    if (!has_places && !is_character && !is_julia_number(table, object, types)) {
        if (has_method) return NULL;
        if (is_julia_array(table, object) || is_struct_below(table, object, types[TYPE_ABSTRACT_STRING])) stop_operation(table, OPERATION_ITERATE, object, state);
        throw_missing_method(table, OPERATION_ITERATE, object, state);
    }
    if (state && (has_places ? state->kind != VALUE_INT : is_character && state->kind != VALUE_BOOL)) stop_operation(table, OPERATION_ITERATE, object, state);
    if (is_character && !(state && read_operand_number(state).whole)) return make_element_pair(table, object->value, box_result(table, make_whole(VALUE_BOOL, 1), types), types);
    if (!has_places) return state ? make_nothing(table, types) : make_element_pair(table, object->value, make_nothing(table, types), types);
    int64_t place = state ? *(const int64_t *)state->value : 1;
    int64_t count = kind == VALUE_TEXT ? ((const Text *)object->value)->count : count_elements(table, object);
    if (place < 1 && is_open_tuple_kind(kind) && is_named_tuple(table, object->value)) stop(table, FAULT_INDEX, place, (int64_t)object->value);
    if (place < 1 || place > count) return make_nothing(table, types);
    char *element;
    int64_t next = place + 1;
    if (kind == VALUE_ARRAY) {
        element = read_element(table, object, place - 1);
    } else if (kind == VALUE_TEXT) {
        uint32_t character = decode_character((const Text *)object->value, place - 1);
        next = place + count_character_bytes(character);
        element = box_character(table, types[TYPE_CHAR], character);
    } else {
        element = take_part(table, (const Tuple *)object->value, place + is_named_tuple(table, object->value));
    }
    return make_element_pair(table, element, box_result(table, make_whole(VALUE_INT, next), types), types);
}

// Julia changes the value into the type of the elements before it looks at the index, and it looks at the type of the index before both.
static char *compute_write(char **table, bool has_method, const Operand *array, const Operand *index, char *value, const int64_t *types) {
    if ((array->kind != VALUE_ARRAY || !is_index_kind(index->kind)) && has_method) return NULL;
    if (array->kind != VALUE_ARRAY) {
        if (is_julia_array(table, array)) stop_operation(table, OPERATION_WRITE, array, index);
        write_missing_method(table, OPERATION_WRITE, array, index);
        refuse_values(table, 0, 3, (const char *const[]){array->value, value, index->value});
    }
    int64_t place = read_index(table, OPERATION_WRITE, array, index, types);
    value = convert_value(table, array->part->count, value, types);
    if (!value) return NULL;
    place = check_place(table, array, place);
    write_into_value(table, array->part->count, array->value, ((const Array *)array->value)->elements + place * get_element_size(table, array), value);
    note_array_write(table, array, place + 1);
    return array->value;
}

static char *compute_push(char **table, bool has_method, const Operand *object, char *value, const int64_t *types) {
    if (object->kind != VALUE_ARRAY) {
        if (has_method) return NULL;
        Operand operand = read_operand(table, value);
        if (is_julia_array(table, object)) stop_operation(table, OPERATION_PUSH, object, &operand);
        throw_missing_method(table, OPERATION_PUSH, object, &operand);
    }
    value = convert_value(table, object->part->count, value, types);
    if (!value) return NULL;
    Array *array = (Array *)object->value;
    int64_t size = get_element_size(table, object);
    if (array->count == array->room) grow_array(table, array, size);
    write_into_value(table, object->part->count, object->value, array->elements + array->count * size, value);
    array->count++;
    note_array_write(table, object, array->count);
    return object->value;
}

// `pop!` and `popfirst!`, as `write_pop!` and `write_popfirst!` of the compiler do them.
static char *compute_pop(char **table, int64_t operation, bool has_method, const Operand *object) {
    if (object->kind != VALUE_ARRAY) {
        if (has_method) return NULL;
        if (is_julia_array(table, object)) stop_operation(table, operation, object, NULL);
        throw_missing_method(table, operation, object, NULL);
    }
    Array *array = (Array *)object->value;
    bool is_first = operation == OPERATION_POP_FIRST;
    if (array->count == 0) stop(table, FAULT_EMPTY_ARRAY, 0, 0);
    int64_t size = get_element_size(table, object);
    char *value = read_element(table, object, is_first ? 0 : array->count - 1);
    array->count--;
    char *place = array->elements + (is_first ? 0 : array->count * size);
    if (((const TypeDescription *)table[object->type])->place_count) memset(place, 0, size);
    if (is_first && size % 8 == 0 && size > 0) {
        int64_t dropped = get_dropped(array);
        *(int64_t *)(place + size - 8) = -(dropped + 1);
        array->elements = place + size;
        array->room--;
    } else if (is_first) {
        memmove(place, place + size, array->count * size);
    }
    note_array_write(table, object, is_first ? -1 : 0);
    return value;
}

// ------------------------------------------------------------------------------------------------------------------ the operations of one value

static double compute_square_root(double x) {
    __asm__("sqrtsd %0, %0" : "+x"(x));
    return x;
}

// The index of the first byte of the last character of a text, or 0 for the empty text.
static int64_t find_last_character(const Text *text) {
    return text->count == 0 ? 0 : find_character_start((const uint8_t *)text->bytes, text->count - 1) + 1;
}

// The number of the characters of a text. A loop over the text reads so many, also when a byte is wrong.
static int64_t count_characters(char **table, const Text *text) {
    int64_t characters = 0;
    for (int64_t passed = 0; passed < text->count; characters++) passed += count_character_bytes(read_text_character(table, text, passed + 1));
    return characters;
}

static char *compute_one_value(char **table, int64_t operation, bool has_method, const Operand *operand, const int64_t *types) {
    int64_t kind = operand->kind;
    bool is_number = is_number_kind(kind), is_other = is_julia_number(table, operand, types) || kind == VALUE_CHAR;
    bool takes_value = false;                                                    // whether Julia takes a value that the language does not take
    switch (operation) {
    case OPERATION_NEGATE:
        if (is_number) {
            Number number = read_operand_number(operand);
            if (is_float_kind(kind)) return box_result(table, make_real(kind, -number.real), types);
            return box_result(table, make_whole(kind == VALUE_BOOL ? VALUE_INT : kind, (int64_t)-(uint64_t)number.whole), types);
        }
        takes_value = is_julia_array(table, operand) || is_missing(table, operand);
        break;
    case OPERATION_NOT:
        if (kind == VALUE_BOOL) return box_result(table, make_whole(VALUE_BOOL, !read_operand_number(operand).whole), types);
        takes_value = kind == VALUE_FUNCTION || is_missing(table, operand);
        break;
    case OPERATION_SQRT:
        if (is_number) {
            int64_t result = kind == VALUE_FLOAT32 ? VALUE_FLOAT32 : VALUE_FLOAT64;
            double real = convert_to_real(read_operand_number(operand), result);
            if (real < 0) stop(table, FAULT_SQRT, write_bits(real), result == VALUE_FLOAT32);
            // The nearest `Float64` of the root of a `Float32` gives the nearest `Float32`.
            return box_result(table, make_real(result, result == VALUE_FLOAT32 ? (double)(float)compute_square_root(real) : compute_square_root(real)), types);
        }
        takes_value = is_missing(table, operand);
        break;
    case OPERATION_ROUND:
        if (is_float_kind(kind)) return box_result(table, make_real(kind, round_real(read_operand_number(operand).real)), types);
        if (is_number) return operand->value;
        takes_value = is_julia_whole(table, operand, types) || is_missing(table, operand);
        break;
    case OPERATION_LENGTH:
        if (kind == VALUE_ARRAY || is_open_tuple_kind(kind)) return box_result(table, make_whole(VALUE_INT, count_elements(table, operand)), types);
        if (kind == VALUE_TEXT) return box_result(table, make_whole(VALUE_INT, count_characters(table, (const Text *)operand->value)), types);
        takes_value = is_other || kind == VALUE_POINTER || is_struct_below(table, operand, types[TYPE_ABSTRACT_CHAR]) || is_julia_array(table, operand);
        break;
    case OPERATION_COPY:
        if (kind == VALUE_ARRAY) return (char *)copy_array(table, (const Array *)operand->value, get_element_size(table, operand));
        takes_value = (is_other && kind != VALUE_CHAR) || is_julia_array(table, operand);
        break;
    case OPERATION_LAST_INDEX:
        if (kind == VALUE_ARRAY || is_open_tuple_kind(kind)) return box_result(table, make_whole(VALUE_INT, count_elements(table, operand)), types);
        if (kind == VALUE_TEXT) return box_result(table, make_whole(VALUE_INT, find_last_character((const Text *)operand->value)), types);
        // Julia takes a number or a character as a list of one element.
        if (is_other || is_struct_below(table, operand, types[TYPE_ABSTRACT_CHAR])) return box_result(table, make_whole(VALUE_INT, 1), types);
        takes_value = is_struct_below(table, operand, types[TYPE_ABSTRACT_STRING]) || is_julia_array(table, operand);
        break;
    case OPERATION_BYTE_COUNT:
        if (kind == VALUE_TEXT) return box_result(table, make_whole(VALUE_INT, ((const Text *)operand->value)->count), types);
        takes_value = kind == VALUE_CHAR;
        break;
    default:
        return compute_pop(table, operation, has_method, operand);
    }
    if (has_method) return NULL;
    if (takes_value) stop_operation(table, operation, operand, NULL);
    throw_missing_method(table, operation, operand, NULL);
}

// Ends the run for a value that a type as a function does not take, such as `Int("a")`.
_Noreturn static RARE void refuse_change(char **table, int64_t type, const Operand *operand, bool takes_value) {
    char name[TYPE_NAME_ROOM];
    write_type_name(table, name, operand);
    snprintf(fault_text, sizeof fault_text, takes_value ? "Giulia has no `%s` of `%s` yet, and Julia has one" : "no method fits the call %s(%s)", name_type(table, type), name);
    if (takes_value) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    start_method_text("no method matching ");
    add_name_mark(type, NAME_WHOLE);
    add_method_text(&method_text, "(");
    refuse_values(table, 0, 1, (const char *const *)&operand->value);
}

static bool is_array_of(char **table, const Operand *operand, int64_t kind) {
    return operand->kind == VALUE_ARRAY && find_julia_part((const TypeDescription *)table[operand->part->count])->kind == kind;
}

// `T(x)` for a type of numbers, for `Bool`, `Char`, `Symbol` and `String`. `place` is the place of the type in `types`.
static char *compute_change(char **table, bool has_method, const Operand *operand, int64_t place, const int64_t *types) {
    int64_t type = types[place], kind = operand->kind;
    if (place == TYPE_STRING) {
        if (kind == VALUE_TEXT) return operand->value;
        if (is_array_of(table, operand, VALUE_UINT8)) {
            Array *bytes = (Array *)operand->value;
            Text *text = make_text(table, bytes, type);
            bytes->count = 0;
            note_array_write(table, operand, 0);
            return (char *)text;
        }
        if (has_method) return NULL;
        refuse_change(table, type, operand, kind == VALUE_SYMBOL || is_array_of(table, operand, VALUE_CHAR) || is_struct_below(table, operand, types[TYPE_ABSTRACT_STRING]));
    }
    if (place == TYPE_SYMBOL) {
        if (kind == VALUE_SYMBOL) return operand->value;
        if (kind != VALUE_TEXT && has_method) return NULL;
        if (kind != VALUE_TEXT) refuse_change(table, type, operand, true);
        char *box = make_object(table, type, 8);
        *(const Text **)box = find_symbol(table, (const Text *)operand->value);
        return box;
    }
    if (is_number_kind(kind) || kind == VALUE_CHAR) return convert_operand(table, operand, type, find_julia_part((const TypeDescription *)table[type])->kind);
    if (kind == VALUE_POINTER && (place == TYPE_INT || place == TYPE_UINT64)) {
        char *box = make_object(table, type, 8);
        *(int64_t *)box = *(const int64_t *)operand->value;
        return box;
    }
    if (has_method) return NULL;
    refuse_change(table, type, operand, place == TYPE_BOOL && is_struct_below(table, operand, types[TYPE_REAL]));
}

// `round(T, x)`, where the first value is the type.
static char *compute_round_to(char **table, bool has_method, const Operand *first, const Operand *second, const int64_t *types) {
    int place = 0;
    bool is_known = first->kind == VALUE_DATA_TYPE && is_number_kind(second->kind);
    if (!is_known && has_method) return NULL;
    // Julia throws a `MissingException` or gives `missing`.
    if (first->kind == VALUE_DATA_TYPE && is_missing(table, second)) stop_operation(table, OPERATION_ROUND_TO, first, second);
    if (!is_known) throw_missing_method(table, OPERATION_ROUND_TO, first, second);
    while (place <= TYPE_BOOL && table[types[place]] != *(char *const *)first->value) place++;
    if (place > TYPE_BOOL || place == TYPE_SYMBOL) throw_missing_method(table, OPERATION_ROUND_TO, first, second);
    if (place == TYPE_CHAR) stop_operation(table, OPERATION_ROUND_TO, first, second);
    Number number = read_operand_number(second);
    if (is_float_kind(number.kind)) number.real = round_real(number.real);
    return box_number(table, types[place], convert_number(table, number, find_julia_part((const TypeDescription *)table[types[place]])->kind));
}

// Refuses a call with another count of values than the language has, such as `items[1, 1]`. Julia has some of these methods. For each other call, it gives the
// function that takes the values.
static RARE char *refuse_count(char **table, int64_t operation, int64_t count, const Operand *first, const int64_t *types) {
    int64_t kind = first->kind;
    bool takes_value = false;
    switch (operation) {
    case OPERATION_BYTE: takes_value = kind == VALUE_TEXT; break;
    case OPERATION_AND: case OPERATION_OR: case OPERATION_XOR: case OPERATION_OTHER_BITS: takes_value = is_julia_whole(table, first, types) || is_missing(table, first); break;
    case OPERATION_ADD: takes_value = is_julia_number(table, first, types) || is_missing(table, first) || (count == 1 && is_julia_array(table, first)); break;
    case OPERATION_MULTIPLY: takes_value = is_julia_number(table, first, types) || is_missing(table, first) || is_julia_text(table, first, types); break;
    case OPERATION_READ: takes_value = is_julia_array(table, first) || is_number_kind(kind) || kind == VALUE_CHAR; break;
    case OPERATION_PUSH: takes_value = is_julia_array(table, first) || count == 1; break;
    case OPERATION_PIPE: case OPERATION_IN: case OPERATION_PAIR: takes_value = count == 2; break;
    case OPERATION_GENERATOR: case OPERATION_ENUMERATE: case OPERATION_ZIP: takes_value = true; break;
    case OPERATION_RANGE: break;        // `refuse_range` says it when it has each value
    case OPERATION_PLACES: takes_value = is_julia_array(table, first) || is_julia_text(table, first, types) || is_open_tuple_kind(kind) || is_number_kind(kind); break;
    // `==(x)`, `isequal(x)` and `f ∘ g` give a function in Julia, for values of each type.
    case OPERATION_COMPOSE:
    case OPERATION_EQUAL: case OPERATION_NOT_EQUAL: case OPERATION_LESS: case OPERATION_LESS_EQUAL: case OPERATION_GREATER: case OPERATION_GREATER_EQUAL:
    case OPERATION_IS_EQUAL: case OPERATION_CHANGE: takes_value = true; break;
    default: takes_value = is_julia_array(table, first);
    }
    char name[TYPE_NAME_ROOM];
    write_type_name(table, name, first);
    const char *function = operation == OPERATION_CHANGE ? "Symbol" : operation_names[operation];
    snprintf(fault_text, sizeof fault_text, takes_value ? "Giulia has no `%s` of `%s` with %d %s yet, and Julia has one" :
             "no method fits the call %s(%s, ...) with %d %s", function, name, (int)count, count == 1 ? "value" : "values");
    if (takes_value) stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    start_method_text("no method matching ");
    // Julia prints the function `:` as a value of the type `Colon`.
    add_method_text(&method_text, "%s(", operation == OPERATION_RANGE ? "(::Colon)" : function);
    char *thrower = take_refused_call(table, count, false);
    if (operation == OPERATION_RANGE) refused_call.range_types = types;
    return thrower;
}

// Ends a call `first:last` or `first:step:last` that no method of the program takes, when Julia has a method for it. Julia has one for two real numbers, and
// one for a first and a last value of one type. Without a step, the second one computes `last - first`, which no text, symbol or `nothing` has.
static RARE void refuse_range(char **table, int64_t count, const char *const *values, const int64_t *types) {
    if (count != 2 && count != 3) return;
    Operand first = read_operand(table, (char *)values[0]), last = read_operand(table, (char *)values[count - 1]);
    bool are_numbers = is_julia_number(table, &first, types) && is_julia_number(table, &last, types);
    if (!are_numbers && first.type != last.type) return;
    if (count == 2 && (first.kind == VALUE_TEXT || first.kind == VALUE_SYMBOL || first.kind == VALUE_NOTHING)) throw_missing_method(table, OPERATION_SUBTRACT, &last, &first);
    char first_name[TYPE_NAME_ROOM], last_name[TYPE_NAME_ROOM];
    write_type_name(table, first_name, &first);
    write_type_name(table, last_name, &last);
    snprintf(fault_text, sizeof fault_text, "Giulia has no range from `%s` to `%s` yet, and Julia has one", first_name, last_name);
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// Whether an operation takes only whole numbers at a place with a float: the exponent of a power, and both values of `&`, of a shift and of the operations like them.
static bool needs_whole_numbers(int64_t operation, const Operand *first, const Operand *second) {
    if (operation < OPERATION_POWER || operation > OPERATION_SIGNED_SHIFT) return false;
    return is_float_kind(second->kind) || (operation > OPERATION_WRITTEN_POWER && is_float_kind(first->kind));
}

// An operation that gives a value of an open type, or NULL when the code must look for a method of the program: for an own value, and for kinds of values for which the language
// computes nothing. An operation that gives no value returns its first
// value. `third` is the index of a write. For a change of a type, `second` is the place of the type in `types`. For another count of values, `second` is the
// operation with the count of the language, `third` is the count, and the result is the function that the code calls with the values.
static char *compute_operation(char **table, int64_t operation, char *first_value, char *second_value, char *third_value, const int64_t *types) {
    bool has_method = operation < OPERATION_WITHOUT_METHOD;
    operation = get_operation(operation);
    Operand first = read_operand(table, first_value);
    if (has_method && can_have_method(&first)) return NULL;
    if (operation == OPERATION_CHANGE) return compute_change(table, has_method, &first, (int64_t)second_value, types);
    if (operation == OPERATION_OTHER_COUNT) return refuse_count(table, (int64_t)second_value, (int64_t)third_value, &first, types);
    if (operation == OPERATION_ITERATE && !second_value) return compute_iterate(table, has_method, &first, NULL, types);
    if (!second_value) return compute_one_value(table, operation, has_method, &first, types);
    Operand second = read_operand(table, second_value);
    if (has_method && (can_have_method(&second) || needs_whole_numbers(operation, &first, &second))) return NULL;
    if (operation < OPERATION_NEGATE) return compute_two_values(table, operation, has_method, &first, &second, types);
    if (operation == OPERATION_READ) return compute_read(table, has_method, &first, &second, types);
    if (operation == OPERATION_ITERATE) return compute_iterate(table, has_method, &first, &second, types);
    if (operation == OPERATION_ROUND_TO) return compute_round_to(table, has_method, &first, &second, types);
    if (operation == OPERATION_BYTE) {
        if (first.kind != VALUE_TEXT || !is_whole_kind(second.kind)) {
            if (has_method) return NULL;
            // Julia has a method for each text, which changes the number first and then finds no other method.
            if (is_whole_kind(second.kind) && is_struct_below(table, &first, types[TYPE_ABSTRACT_STRING])) convert_number(table, read_operand_number(&second), VALUE_INT);
            throw_missing_method(table, operation, &first, &second);
        }
        const Text *text = (const Text *)first.value;
        int64_t index = convert_number(table, read_operand_number(&second), VALUE_INT).whole;
        if ((uint64_t)index - 1 >= (uint64_t)text->count) stop(table, FAULT_TEXT_BOUNDS, index, (int64_t)text);
        return box_result(table, make_whole(VALUE_UINT8, (uint8_t)text->bytes[index - 1]), types);
    }
    if (operation == OPERATION_PUSH) return compute_push(table, has_method, &first, second_value, types);
    Operand third = read_operand(table, third_value);
    if (has_method && can_have_method(&third)) return NULL;
    return compute_write(table, has_method, &first, &third, second_value, types);
}
