// Prints a value as `repr(value; context = :limit => true)` in Julia. It reads the type of the value in its description in the program table: the
// part for Julia of a description gives the kind of the value, and the fields of a struct or the elements of an array. The name that Julia prints
// of a type is in the names of the program, which the machine in the table reaches.
// The rules are those of `show` in `base/show.jl`, `base/arrayshow.jl` and `base/strings/io.jl` of Julia: the type before an array whose
// elements do not show it, the first ten and the last ten elements of a longer array than 20, `Bool` as `1` and `0` where the type is
// known, the escapes of a text, and the mark of a value that holds itself.
//
// The answer of a request shows at most 10,000 bytes of a print with the names that the agent sees, and the server cuts it. The print of the
// instance writes the names with the long numbers of things, so it keeps the start and the end of a long print, and how often it wrote the name
// of each type. This print counts in the time of the request.

#include "Runtime.h"
#include "Printable.h"
#include "SymbolText.h"
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// A value that the print shows now, from the outermost one. A value is in it when it holds others.
typedef struct {
    int64_t type;
    const char *value;                  // the address of an array or a struct that can change, or the bytes of one that can not
} Shown;

// A long number of a thing has 11 bytes, and a name at least 1 byte. So the first and the last `PRINT_PART` bytes of a print hold the first 5,001
// and the last 4,950 bytes of the print with names, which the server cuts. The print reads the clock after each `STEPS_BETWEEN_CLOCKS` values.
enum { THING_NUMBER_SIZE = 11, PRINT_PART = (5000 + 2) * THING_NUMBER_SIZE, STEPS_BETWEEN_CLOCKS = 4096 };

// A type is the number of its slot, whose entry in `table` is its description. A `typeinfo` of 0 is `Any`.
typedef struct {
    char **table;
    bool is_answer;                     // the print is for an answer: it keeps its first and its last bytes, counts the names, and stops at `time_end`
    char *text;                         // the bytes of the print, or its first `PRINT_PART` bytes in an answer
    size_t size, room;                  // the bytes of the whole print, and the room of `text`
    char *end;                          // in an answer, the last `PRINT_PART` bytes of the print in a circle: the byte `n` of the print is at `n % PRINT_PART`
    int64_t *name_counts;               // in an answer, how often the print wrote the name of the type of each slot
    Shown *shown;
    int64_t shown_count, shown_room;
    int64_t steps;                      // the values that the print showed
    int64_t time_end;                   // the processor time at which the request has used its time
    bool is_over;                       // the request used its time, and the print stops
    bool writes_marks;                  // a name of a type is a mark with the number of its slot, as `add_name_mark` of the machine writes it
} Printer;

static void put_bytes(Printer *printer, const char *bytes, size_t size) {
    if (printer->is_over) return;
    size_t kept = size;
    if (printer->is_answer) kept = printer->size >= PRINT_PART ? 0 : size < PRINT_PART - printer->size ? size : PRINT_PART - printer->size;
    if (kept > 0) {
        if (printer->size + kept > printer->room) {
            printer->room = 2 * (printer->size + kept) + 64;
            printer->text = reallocate(printer->text, printer->room);
        }
        memcpy(printer->text + printer->size, bytes, kept);
    }
    if (printer->is_answer) {
        size_t index = size > PRINT_PART ? size - PRINT_PART : 0;
        size_t place = (printer->size + index) % PRINT_PART;
        while (index < size) {
            size_t count = size - index < PRINT_PART - place ? size - index : PRINT_PART - place;
            memcpy(printer->end + place, bytes + index, count);
            index += count;
            place = 0;
        }
    }
    printer->size += size;
}

static void put(Printer *printer, const char *text) { put_bytes(printer, text, strlen(text)); }

static void put_format(Printer *printer, const char *format, uint64_t number, int width) {
    char bytes[40];
    put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, format, width, number));
}

// ------------------------------------------------------------------------------------------------------------------------- the types

static const TypeDescription *get_description(Printer *printer, int64_t type) {
    if (type <= 0 || !printer->table[type]) fail("the print meets a type that has no description in the table");
    return (const TypeDescription *)printer->table[type];
}

static const JuliaPart *get_part(Printer *printer, int64_t type) { return find_julia_part(get_description(printer, type)); }

static int64_t get_kind(Printer *printer, int64_t type) { return get_part(printer, type)->kind; }

static void put_name(Printer *printer, int64_t type) {
    if (printer->writes_marks) {
        char mark[32];
        put_bytes(printer, mark, (size_t)snprintf(mark, sizeof mark, "\1" "0%" PRId64 "\2", type));
        return;
    }
    Text *const *names = ((const Machine *)printer->table[0])->names;
    const Text *name = names ? names[type] : NULL;
    if (!name) fail("the print meets a type that has no name in the program");
    if (printer->name_counts) printer->name_counts[type]++;
    record_type_name(printer->table, type);
    put_bytes(printer, name->bytes, name->count);
}

static bool is_any(Printer *printer, int64_t type) {
    Text *const *names = ((const Machine *)printer->table[0])->names;
    return names && names[type] && names[type]->count == 3 && memcmp(names[type]->bytes, "Any", 3) == 0;
}

static int64_t get_field_offset(const JuliaPart *part, int64_t field) { return part->fields[2 * field]; }

static int64_t get_field_type(const JuliaPart *part, int64_t field) { return part->fields[2 * field + 1]; }

// ------------------------------------------------------------------------------------------------------------------------- the values

static void show(Printer *printer, int64_t type, const char *value, int64_t typeinfo);

static const char *read_address(const char *value) {
    const char *address;
    memcpy(&address, value, sizeof address);
    return address;
}

// The type of the value in a place of an open type, and the place of the value as one of its type: the place holds the address of the value, and
// the 8 bytes before the value start with the number of its type. A text, an array, a struct that can change and a tuple are this address, and
// the value of another type is in a box at it.
static int64_t read_open_value(Printer *printer, const char *place, const char **value) {
    const char *address = read_address(place);
    int64_t type = *(const int32_t *)(address - HEADER_SIZE);
    *value = is_address_kind(get_kind(printer, type)) ? place : address;
    return type;
}

// Whether the program did not write an element of an array or a field yet: the first address in it is 0, as `isassigned` and `isdefined` of Julia say.
static bool is_undefined(Printer *printer, int64_t type, const char *value) {
    const JuliaPart *part = get_part(printer, type);
    switch ((enum ValueKind)part->kind) {
    case VALUE_TEXT: case VALUE_SYMBOL: case VALUE_ARRAY: case VALUE_MUTABLE_STRUCT: case VALUE_DATA_TYPE: case VALUE_OPEN: case VALUE_OPEN_TUPLE: case VALUE_VAL: return !read_address(value);
    case VALUE_STRUCT: case VALUE_PRIMITIVE: case VALUE_FUNCTION: case VALUE_TUPLE: case VALUE_NAMED_TUPLE:
        for (int64_t field = 0; field < part->count; field++)
            if (is_undefined(printer, get_field_type(part, field), value + get_field_offset(part, field))) return true;
        return false;
    default: return false;
    }
}

// A walk over the parts of a tuple: of one whose type names its parts, or of one in the place of an open type.
typedef struct {
    const JuliaPart *type_part;
    const char *value;                  // of the tuple, whose type names its parts
    const Text *names;                  // such as `width,height`, or NULL when the parts have no names, or when there is no part
    TuplePart open;
    int64_t count, index;               // the parts of the tuple, and those that the walk read
    int64_t part_type;
    const char *part_value;
} PartWalk;

static bool is_tuple_kind(int64_t kind) { return kind == VALUE_TUPLE || kind == VALUE_NAMED_TUPLE || kind == VALUE_OPEN_TUPLE; }

static PartWalk start_parts(Printer *printer, int64_t type, const char *value) {
    PartWalk walk = {.type_part = get_part(printer, type), .value = value};
    walk.count = walk.type_part->count;
    if (walk.type_part->kind == VALUE_OPEN_TUPLE) {
        walk.open.tuple = (const Tuple *)read_address(value);
        walk.count = walk.open.tuple->count;
    }
    if (walk.count > 0 && has_part_names(walk.type_part)) {
        if (walk.open.tuple) {
            find_next_part(printer->table, &walk.open);
            walk.names = (const Text *)read_address(walk.open.value);
            walk.count--;
        } else walk.names = get_part_names(walk.type_part);
    }
    return walk;
}

static bool read_next_part(Printer *printer, PartWalk *walk) {
    if (walk->index == walk->count) return false;
    if (walk->open.tuple) {
        find_next_part(printer->table, &walk->open);
        walk->part_type = walk->open.type;
        walk->part_value = walk->open.value;
    } else {
        walk->part_type = get_field_type(walk->type_part, walk->index);
        walk->part_value = walk->value + get_field_offset(walk->type_part, walk->index);
    }
    walk->index++;
    return true;
}

static bool is_identity(int64_t kind) { return kind == VALUE_ARRAY || kind == VALUE_MUTABLE_STRUCT; }

static bool is_same(Printer *printer, int64_t type, const char *value, const char *other);

static bool is_same_object(Printer *printer, int64_t type, const char *value, int64_t other_type, const char *other);

// Whether the parts of two tuples are the same. Two tuples with names have one type only when each part has the same open type, or two times an exact one.
static bool has_same_parts(Printer *printer, PartWalk *walk, PartWalk *other_walk, bool has_names) {
    if (walk->count != other_walk->count) return false;
    while (read_next_part(printer, walk) && read_next_part(printer, other_walk)) {
        if (has_names && walk->part_type != other_walk->part_type &&
            (get_kind(printer, walk->part_type) == VALUE_OPEN || get_kind(printer, other_walk->part_type) == VALUE_OPEN)) return false;
        if (!is_same_object(printer, walk->part_type, walk->part_value, other_walk->part_type, other_walk->part_value)) return false;
    }
    return true;
}

// Whether two values are the same object, as `===` in Julia, where the places of the values can have two types.
static bool is_same_object(Printer *printer, int64_t type, const char *value, int64_t other_type, const char *other) {
    if (get_kind(printer, type) == VALUE_OPEN) type = read_open_value(printer, value, &value);
    if (get_kind(printer, other_type) == VALUE_OPEN) other_type = read_open_value(printer, other, &other);
    if (!is_tuple_kind(get_kind(printer, type)) || !is_tuple_kind(get_kind(printer, other_type)))
        return type == other_type && is_same(printer, type, value, other);
    PartWalk walk = start_parts(printer, type, value), other_walk = start_parts(printer, other_type, other);
    bool has_names = has_part_names(walk.type_part);
    if (has_names != has_part_names(other_walk.type_part)) return false;
    if (walk.names && other_walk.names && strcmp(walk.names->bytes, other_walk.names->bytes) != 0) return false;
    return has_same_parts(printer, &walk, &other_walk, has_names);
}

// The same for two values of one type.
static bool is_same(Printer *printer, int64_t type, const char *value, const char *other) {
    const JuliaPart *part = get_part(printer, type);
    if (part->kind == VALUE_OPEN || is_tuple_kind(part->kind)) return is_same_object(printer, type, value, type, other);
    if (is_identity(part->kind) || part->kind == VALUE_TEXT || part->kind == VALUE_POINTER || part->kind == VALUE_DATA_TYPE)
        return read_address(value) == read_address(other);
    if (part->kind == VALUE_NOTHING) return true;
    if (part->kind == VALUE_BOOL) return (*value & 1) == (*other & 1);
    if (!is_fixed_struct_kind(part->kind) && part->kind != VALUE_FUNCTION) return memcmp(value, other, get_description(printer, type)->size) == 0;
    for (int64_t field = 0; field < part->count; field++) {
        int64_t offset = get_field_offset(part, field);
        if (!is_same(printer, get_field_type(part, field), value + offset, other + offset)) return false;
    }
    return true;
}

// Whether an outer value is the value. A tuple with names is there only when the print shows its parts as a tuple without names, so two tuples need no names.
static bool is_shown(Printer *printer, const Shown *shown, int64_t type, const char *value) {
    int64_t kind = get_kind(printer, type);
    if (is_identity(kind)) return shown->type == type && shown->value == value;
    if (is_tuple_kind(kind) && is_tuple_kind(get_kind(printer, shown->type))) {
        PartWalk walk = start_parts(printer, shown->type, shown->value), other_walk = start_parts(printer, type, value);
        return has_same_parts(printer, &walk, &other_walk, false);
    }
    return is_same_object(printer, shown->type, shown->value, type, value);
}

// Show the mark of a value that an outer one is. Julia counts the values that hold others, from the innermost one.
static bool show_circular(Printer *printer, int64_t type, const char *value) {
    for (int64_t index = printer->shown_count - 1; index >= 0; index--) {
        if (is_shown(printer, &printer->shown[index], type, value)) {
            put_format(printer, "#= circular reference @-%*" PRIu64 " =#", printer->shown_count - index, 0);
            return true;
        }
    }
    return false;
}

static void push_shown(Printer *printer, int64_t type, const char *value) {
    if (printer->shown_count == printer->shown_room) {
        printer->shown_room = 2 * printer->shown_room + 8;
        printer->shown = reallocate(printer->shown, printer->shown_room * sizeof(Shown));
    }
    printer->shown[printer->shown_count++] = (Shown){type, value};
}

static void show_elements(Printer *printer, int64_t type, const Array *array, const char *open, const char *close, int64_t first,
                          int64_t last, int64_t typeinfo) {
    put(printer, open);
    if (!show_circular(printer, type, (const char *)array)) {
        push_shown(printer, type, (const char *)array);
        int64_t element = get_part(printer, type)->count, size = get_description(printer, type)->size;
        for (int64_t index = first; index <= last; index++) {
            if (is_undefined(printer, element, array->elements + index * size)) put(printer, "#undef");
            else show(printer, element, array->elements + index * size, typeinfo);
            if (index < last) put(printer, ", ");
        }
        printer->shown_count--;
    }
    put(printer, close);
}

static void show_array(Printer *printer, int64_t type, const Array *array, int64_t typeinfo) {
    int64_t element = get_part(printer, type)->count;
    int64_t known_element = typeinfo == type ? element : 0;
    int64_t element_typeinfo = element;
    if (element == known_element) {
    } else if (array->count > 0 && is_implicit_type(printer->table, element, NULL)) element_typeinfo = typeinfo;
    else put_name(printer, element);
    if (array->count > 20) {
        show_elements(printer, type, array, "[", "", 0, 9, element_typeinfo);
        put(printer, "  …  ");
        show_elements(printer, type, array, "", "]", array->count - 10, array->count - 1, element_typeinfo);
    } else show_elements(printer, type, array, "[", "]", 0, array->count - 1, element_typeinfo);
}

static void show_struct(Printer *printer, int64_t type, const char *bytes, const char *identity) {
    const JuliaPart *part = get_part(printer, type);
    put_name(printer, type);
    put(printer, "(");
    if (!show_circular(printer, type, identity)) {
        push_shown(printer, type, identity);
        for (int64_t field = 0; field < part->count; field++) {
            const char *place = bytes + get_field_offset(part, field);
            if (is_undefined(printer, get_field_type(part, field), place)) put(printer, "#undef");
            else show(printer, get_field_type(part, field), place, 0);
            if (field + 1 < part->count) put(printer, ", ");
        }
        printer->shown_count--;
    }
    put(printer, ")");
}

// The places of a row or of a column that a print shows: of more than four, the first two and the last two.
static bool is_cut_out(int64_t place, int64_t count) { return count > 4 && place > 1 && place < count - 2; }

// `[1 2; 3 4]`, `[1; 2;;]` for one column, and `Matrix{Int64}(undef, 0, 2)` for a matrix without elements.
static void show_matrix(Printer *printer, int64_t type, const char *bytes, int64_t typeinfo) {
    const JuliaPart *part = get_part(printer, type);
    int64_t items_type = get_field_type(part, 0), element = get_part(printer, items_type)->count, size = get_description(printer, items_type)->size;
    const Array *items = (const Array *)read_address(bytes + get_field_offset(part, 0));
    int64_t height = get_array_size(part, bytes)[0], width = get_array_size(part, bytes)[1];
    if (show_circular(printer, items_type, (const char *)items)) return;
    if (items->count == 0) {
        put_name(printer, type);
        put_format(printer, "(undef, %*" PRId64, (uint64_t)height, 0);
        put_format(printer, ", %*" PRId64 ")", (uint64_t)width, 0);
        return;
    }
    if (typeinfo != type && !is_implicit_type(printer->table, element, NULL)) put_name(printer, element);
    put(printer, "[");
    push_shown(printer, items_type, (const char *)items);
    for (int64_t row = 0; row < height; row++) {
        if (is_cut_out(row, height)) {
            if (row == 2) put(printer, "… ; ");
            continue;
        }
        for (int64_t column = 0; column < width; column++) {
            if (is_cut_out(column, width)) {
                if (column == 2) put(printer, " … ");
                continue;
            }
            if (column > 0 && !(width > 4 && column == width - 2)) put(printer, " ");
            const char *place = items->elements + (column * height + row) * size;
            if (is_undefined(printer, element, place)) put(printer, "#undef");
            else show(printer, element, place, element);
        }
        if (row < height - 1) put(printer, "; ");
    }
    printer->shown_count--;
    put(printer, width == 1 ? ";;]" : "]");
}

// The type that is known of the part where a walk is, or 0. The tuple is in a place with the type `typeinfo`: in a `Vector{Tuple{Vararg{Bool}}}`, each part is a
// `Bool`, and in a `Vector{Tuple}`, nothing is known about the parts.
static int64_t find_known_part_type(Printer *printer, const PartWalk *walk, int64_t typeinfo) {
    if (!typeinfo) return 0;
    const TypeDescription *description = get_description(printer, typeinfo);
    if (description->kind == DESCRIPTION_REPEATED) return get_repeated_type(description, walk->index);
    const JuliaPart *part = find_julia_part(description);
    bool has_parts = part->kind == VALUE_TUPLE || (part->kind == VALUE_NAMED_TUPLE && !has_parts_limit(part));
    return has_parts && part->count == walk->count ? get_field_type(part, walk->index - 1) : 0;
}

// Shows `(1, "a")`. Where the type of the tuple is known, as in an array, the types of its parts are known too.
static void show_tuple(Printer *printer, int64_t type, const char *value, int64_t typeinfo) {
    put(printer, "(");
    if (!show_circular(printer, type, value)) {
        push_shown(printer, type, value);
        PartWalk walk = start_parts(printer, type, value);
        while (read_next_part(printer, &walk)) {
            if (walk.index > 1) put(printer, ", ");
            show(printer, walk.part_type, walk.part_value, walk.names ? 0 : find_known_part_type(printer, &walk, typeinfo));
        }
        if (walk.count == 1) put(printer, ",");
        printer->shown_count--;
    }
    put(printer, ")");
}

static void put_tuple_type(Printer *printer, int64_t type, const Tuple *tuple);

static void put_part_name(Printer *printer, const char *name, size_t size, bool is_in_type);

// Shows `(a = 1, b = "a")`. A part with a written open type does not show its type, so the type of the tuple stands before the parts, which then have no names, as
// in `@NamedTuple{a}((1,))`.
static RARE void show_named_tuple(Printer *printer, int64_t type, const char *value, int64_t typeinfo) {
    PartWalk walk = start_parts(printer, type, value);
    if (walk.count == 0) {
        put(printer, "NamedTuple()");
        return;
    }
    bool is_written = walk.open.tuple || !has_parts_limit(walk.type_part);
    for (PartWalk part = walk; is_written && read_next_part(printer, &part);) {
        if (get_kind(printer, part.part_type) != VALUE_OPEN) continue;
        if (walk.open.tuple) put_tuple_type(printer, type, walk.open.tuple);
        else put_name(printer, type);
        put(printer, "(");
        show_tuple(printer, type, value, typeinfo);
        put(printer, ")");
        return;
    }
    const char *name = walk.names->bytes;
    put(printer, "(");
    while (read_next_part(printer, &walk)) {
        if (walk.index > 1) put(printer, ", ");
        size_t size = strcspn(name, ",");
        put_part_name(printer, name, size, false);
        name += size + 1;
        put(printer, " = ");
        // An array with elements of the type `NamedTuple` says nothing about the parts.
        show(printer, walk.part_type, walk.part_value, find_known_part_type(printer, &walk, typeinfo));
    }
    put(printer, walk.count == 1 ? ",)" : ")");
}

// Whether two parts of a tuple have the same type.
static bool has_same_type(Printer *printer, const TuplePart *part, const TuplePart *other) {
    if (part->type != other->type) return false;
    if (get_kind(printer, part->type) != VALUE_OPEN_TUPLE) return true;
    TuplePart inner = {.tuple = (const Tuple *)read_address(part->value)}, other_inner = {.tuple = (const Tuple *)read_address(other->value)};
    if (inner.tuple->count != other_inner.tuple->count) return false;
    bool has_names = has_part_names(get_part(printer, part->type));
    while (find_next_part(printer->table, &inner) && find_next_part(printer->table, &other_inner)) {
        if (!has_same_type(printer, &inner, &other_inner)) return false;
        if (has_names && inner.index == 1 && read_address(inner.value) != read_address(other_inner.value)) return false;
    }
    return true;
}

static void put_part_type(Printer *printer, const TuplePart *part) {
    if (get_kind(printer, part->type) == VALUE_OPEN_TUPLE) put_tuple_type(printer, part->type, (const Tuple *)read_address(part->value));
    else put_name(printer, part->type);
}

// Writes `@NamedTuple{a::Int64, b}`, where `b` has the type `Any`. `get_julia_named_tuple_name` of `compiler/NamedTuple.gl` has the same rule.
static RARE void put_named_tuple_type(Printer *printer, const Tuple *tuple) {
    TuplePart part = {.tuple = tuple};
    const char *name = find_next_part(printer->table, &part) ? ((const Text *)read_address(part.value))->bytes : "";
    put(printer, "@NamedTuple{");
    while (find_next_part(printer->table, &part)) {
        if (part.index > 2) put(printer, ", ");
        size_t size = strcspn(name, ",");
        put_part_name(printer, name, size, true);
        name += size + 1;
        if (is_any(printer, part.type)) continue;
        put(printer, "::");
        put_part_type(printer, &part);
    }
    put(printer, "}");
}

// Writes the name of the type of a tuple in the place of an open type, as Julia does: more than three equal types at the end are one, such as
// `NTuple{4, Int64}` and `Tuple{String, Vararg{Int64, 4}}`. `get_julia_tuple_name` of `compiler/Tuple.gl` has the same rule. `type` is the number before
// the tuple.
static void put_tuple_type(Printer *printer, int64_t type, const Tuple *tuple) {
    if (has_part_names(get_part(printer, type))) {
        put_named_tuple_type(printer, tuple);
        return;
    }
    int64_t count = tuple->count, tail = 0;
    TuplePart *parts = allocate(count + 1, sizeof *parts);
    TuplePart part = {.tuple = tuple};
    while (find_next_part(printer->table, &part)) parts[part.index - 1] = part;
    while (tail < count && has_same_type(printer, &parts[count - 1 - tail], &parts[count - 1])) tail++;
    if (tail <= 3) tail = 1;
    bool is_one = tail > 1, is_whole = is_one && tail == count;
    if (is_whole) put_format(printer, "NTuple{%*" PRId64 ", ", (uint64_t)count, 0);
    else put(printer, "Tuple{");
    for (int64_t index = 0; index <= count - tail && index < count; index++) {
        if (index > 0) put(printer, ", ");
        bool is_vararg = is_one && !is_whole && index == count - tail;
        if (is_vararg) put(printer, "Vararg{");
        put_part_type(printer, &parts[index]);
        if (is_vararg) put_format(printer, ", %*" PRId64 "}", (uint64_t)tail, 0);
    }
    put(printer, "}");
    free(parts);
}

// ---------------------------------------------------------------------------------------------------------------------------- texts

static int count_leading_ones(uint32_t u) { return u == 0xffffffff ? 32 : __builtin_clz(~u); }

static int count_trailing_zeros(uint32_t u) { return u == 0 ? 32 : __builtin_ctz(u); }

// The next character of a text, as `iterate` of a `String` in Julia: the bytes of a character from the highest byte of the number on.
uint32_t read_character(const unsigned char *bytes, int64_t count, int64_t *place) {
    uint32_t u = (uint32_t)bytes[*place] << 24;
    ++*place;
    if (bytes[*place - 1] < 0x80 || bytes[*place - 1] > 0xf7 || u < 0xc0000000) return u;
    if (*place >= count || (bytes[*place] & 0xc0) != 0x80) return u;
    u |= (uint32_t)bytes[(*place)++] << 16;
    if (*place >= count || u < 0xe0000000 || (bytes[*place] & 0xc0) != 0x80) return u;
    u |= (uint32_t)bytes[(*place)++] << 8;
    if (*place >= count || u < 0xf0000000 || (bytes[*place] & 0xc0) != 0x80) return u;
    return u | bytes[(*place)++];
}

static bool is_malformed(uint32_t u) {
    int l1 = count_leading_ones(u) << 3, t0 = count_trailing_zeros(u) & 56;
    return l1 == 8 || l1 + t0 > 32 || (((u & 0x00c0c0c0) ^ 0x00808080) >> t0) != 0;
}

static bool is_overlong(uint32_t u) { return u >> 25 == 0x60 || u >> 21 == 0x0704 || u >> 20 == 0x0f08; }

static uint32_t get_code_point(uint32_t u) {
    if (u < 0x80000000) return u >> 24;
    int l1 = count_leading_ones(u), t0 = count_trailing_zeros(u) & 56;
    u &= 0xffffffff >> l1;
    u >>= t0;
    return ((u & 0x7f000000) >> 6) | ((u & 0x007f0000) >> 4) | ((u & 0x00007f00) >> 2) | (u & 0x0000007f);
}

// `isspace` of a `Char` in Julia: the spaces of ASCII, U+0085, and from U+00A0 on the classes Zs, Zl and Zp of Unicode. An encoding with too many bytes counts
// from three bytes on.
bool is_space(uint32_t u) {
    if (u < 0x80000000) return u >> 24 == ' ' || (u >> 24 >= '\t' && u >> 24 <= '\r');
    if (u == 0xc2850000) return true;
    if (u < 0xc2a00000 || is_malformed(u)) return false;
    uint32_t code_point = get_code_point(u);
    return code_point == ' ' || code_point == 0xa0 || code_point == 0x1680 || (code_point >= 0x2000 && code_point <= 0x200a) || code_point == 0x2028 ||
           code_point == 0x2029 || code_point == 0x202f || code_point == 0x205f || code_point == 0x3000;
}

// Whether a code point is in one of the ranges of a table, which are in their order.
static bool is_in_ranges(const uint32_t (*ranges)[2], int64_t count, uint32_t code_point) {
    int64_t low = 0, high = count - 1;
    while (low <= high) {
        int64_t middle = (low + high) / 2;
        if (code_point < ranges[middle][0]) high = middle - 1;
        else if (code_point > ranges[middle][1]) low = middle + 1;
        else return true;
    }
    return false;
}

#define IS_IN_RANGES(ranges, code_point) is_in_ranges(ranges, sizeof ranges / sizeof ranges[0], code_point)

bool is_printable(uint32_t code_point) { return IS_IN_RANGES(printable_ranges, code_point); }

// `isvalid` of a `Char` in Julia, which compares the bits of the characters.
static bool is_valid_character(uint32_t u) {
    return !is_malformed(u) && !is_overlong(u) && (u <= 0xed9fbf00 || (u >= 0xee808000 && u <= 0xf48fbfbf));
}

static bool is_hex_digit(uint32_t u) {
    if (u >= 0x80000000) return false;
    char letter = u >> 24;
    return (letter >= '0' && letter <= '9') || (letter >= 'a' && letter <= 'f') || (letter >= 'A' && letter <= 'F');
}

// The letter after the `\` of a character that `show` writes in this form, or 0.
static char find_character_escape(uint32_t u) {
    if ((u & 0xffffff) != 0) return 0;
    uint32_t letter = u >> 24;
    if (letter == 0) return '0';
    if (letter >= 7 && letter <= 13) return "abtnvfr"[letter - 7];
    if (letter == 0x1b) return 'e';
    if (letter == '\'' || letter == '\\') return (char)letter;
    return 0;
}

size_t write_character_text(char *bytes, uint32_t u) {
    static const char hex[] = "0123456789abcdef";
    size_t size = 0;
    bytes[size++] = '\'';
    char escape = find_character_escape(u);
    if (escape) {
        bytes[size++] = '\\';
        bytes[size++] = escape;
    } else if (is_overlong(u) || is_malformed(u)) {
        do {
            bytes[size++] = '\\';
            bytes[size++] = 'x';
            bytes[size++] = hex[u >> 28];
            bytes[size++] = hex[(u >> 24) & 0xf];
            u <<= 8;
        } while (u != 0);
    } else {
        uint32_t code_point = get_code_point(u);
        if ((code_point >= 0x20 && code_point < 0x7f) || (code_point >= 0x80 && is_printable(code_point))) {
            for (int shift = 24; shift >= 0; shift -= 8)
                if (shift == 24 || ((u >> shift) & 0xff) != 0) bytes[size++] = (char)(u >> shift);
        } else {
            bytes[size++] = '\\';
            bytes[size++] = code_point <= 0x7f ? 'x' : code_point <= 0xffff ? 'u' : 'U';
            int digits = 8 - __builtin_clz(code_point) / 4;
            if (digits < 2) digits = 2;
            while (digits > 0) bytes[size++] = hex[(code_point >> (4 * --digits)) & 0xf];
        }
    }
    bytes[size++] = '\'';
    return size;
}

static void show_text(Printer *printer, const Text *text) {
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    put(printer, "\"");
    int64_t place = 0;
    while (place < text->count) {
        int64_t first = place;
        uint32_t u = read_character(bytes, text->count, &place);
        int64_t next_place = place;
        bool has_next = place < text->count;
        uint32_t next = has_next ? read_character(bytes, text->count, &next_place) : 0;
        if (u < 0x80000000) {
            char letter = u >> 24;
            if (letter == '"' || letter == '$') {
                put(printer, "\\");
                put_bytes(printer, &letter, 1);
            } else if (letter == 0) put(printer, has_next && next < 0x80000000 && (next >> 24) >= '0' && (next >> 24) <= '7' ? "\\x00" : "\\0");
            else if (letter == 0x1b) put(printer, "\\e");
            else if (letter == '\\') put(printer, "\\\\");
            else if (letter >= 7 && letter <= 13) {
                char escape[2] = {'\\', "abtnvfr"[letter - 7]};
                put_bytes(printer, escape, 2);
            } else if (letter >= 0x20 && letter < 0x7f) put_bytes(printer, &letter, 1);
            else put_format(printer, "\\x%0*" PRIx64, letter, 2);
        } else if (!is_overlong(u) && !is_malformed(u)) {
            uint32_t code_point = get_code_point(u);
            bool is_full = has_next && is_hex_digit(next);
            if (is_printable(code_point)) put_bytes(printer, (const char *)bytes + first, place - first);
            else if (code_point <= 0xffff) put_format(printer, "\\u%0*" PRIx64, code_point, is_full ? 4 : 2);
            else put_format(printer, "\\U%0*" PRIx64, code_point, is_full ? 8 : 4);
        } else
            for (int64_t index = first; index < place; index++) put_format(printer, "\\x%0*" PRIx64, bytes[index], 2);
    }
    put(printer, "\"");
}

Text *make_message(const char *start, const Text *text, const char *end) {
    Printer printer = {0};
    const Text head = {0};
    put_bytes(&printer, (const char *)&head, sizeof head);
    put(&printer, start);
    if (text) show_text(&printer, text);
    put_bytes(&printer, end, strlen(end) + 1);
    Text *message = (Text *)printer.text;
    message->count = (int64_t)(printer.size - sizeof head - 1);
    return message;
}

// ----------------------------------------------------------------------------------------------------------------------- symbols

static bool is_text(const Text *text, const char *other) {
    return text->count == (int64_t)strlen(other) && memcmp(text->bytes, other, text->count) == 0;
}

// The classes of a character in the tables of `SymbolText.h`.
enum CharacterClass {
    STARTS_NAME = 1,
    IS_IN_NAME = 2,
    FOLLOWS_OPERATOR = 4,
    IS_OPERATOR = 8,
    TAKES_SUFFIX = 16,
};

// A number of a table, whose digits have 90 values: the signs from `#` to `~` without `$` and `\`.
static int64_t read_digits(const char *digits, int count) {
    int64_t number = 0;
    for (int index = 0; index < count; index++) number = 90 * number + digits[index] - '#' - (digits[index] > '$') - (digits[index] > '\\');
    return number;
}

// The classes of a code point: those of the last border that is not behind it.
static int find_classes(uint32_t code_point) {
    enum { START_SIZE = 6, LAST_DIGITS = 74 };
    const int64_t mask_count = sizeof class_masks - 1;
    int64_t low = 0, high = (int64_t)(sizeof class_starts - 1) / START_SIZE - 1;
    while (low < high) {
        int64_t middle = (low + high + 1) / 2;
        if (read_digits(class_starts + START_SIZE * middle, 4) / mask_count <= code_point) low = middle;
        else high = middle - 1;
    }
    int64_t start = read_digits(class_starts + START_SIZE * low, 4), border = start / mask_count, mask = start % mask_count;
    for (const char *step = class_steps + read_digits(class_starts + START_SIZE * low + 4, 2) - 1; *step; step++) {
        int64_t number = 0;
        for (; read_digits(step, 1) >= LAST_DIGITS; step++) number = 16 * number + read_digits(step, 1) - LAST_DIGITS;
        number = LAST_DIGITS * number + read_digits(step, 1);
        border += number / mask_count + 1;
        if (border > code_point) break;
        mask = number % mask_count;
    }
    return class_masks[mask] - '0';
}

// `isidentifier` of Julia: a character that can start a name, then characters that can be in a name, but not `true` and `false`.
static bool is_identifier(const Text *text) {
    if (text->count == 0 || is_text(text, "true") || is_text(text, "false")) return false;
    int64_t place = 0;
    while (place < text->count) {
        int class = place == 0 ? STARTS_NAME : IS_IN_NAME;
        uint32_t u = read_character((const unsigned char *)text->bytes, text->count, &place);
        if (!is_valid_character(u) || !(find_classes(get_code_point(u)) & class)) return false;
    }
    return true;
}

// The next code point of a text with a zero byte after it, as `u8_nextchar` of the parser of Julia reads it: the first byte gives the
// number of bytes, and the bits of each byte count.
static uint32_t read_lisp_character(const unsigned char *bytes, int64_t *place) {
    static const uint32_t offsets[6] = {0x00000000, 0x00003080, 0x000e2080, 0x03c82080, 0xfa082080, 0x82082080};
    unsigned char first = bytes[*place];
    int size = first <= 0xbf ? 1 : first <= 0xdf ? 2 : first <= 0xef ? 3 : first <= 0xf7 ? 4 : first <= 0xfb ? 5 : 6;
    uint32_t code_point = 0;
    for (int index = 0; index < size; index++) code_point = (code_point << 6) + bytes[(*place)++];
    return code_point - offsets[size - 1];
}

// Whether a table has a line with the bytes and then the end.
static bool has_line(const char *lines, const char *bytes, int64_t count, const char *end) {
    int64_t end_size = (int64_t)strlen(end);
    for (const char *line = lines + 1, *after; *line; line = after + 1) {
        after = strchr(line, '\n');
        if (after - line == count + end_size && memcmp(line, bytes, count) == 0 && memcmp(line + count, end, end_size) == 0) return true;
    }
    return false;
}

// Whether the bytes are an operator without a suffix, or one that takes a suffix.
static bool is_known_operator(const char *bytes, int64_t count, bool takes_suffix) {
    if (count == 0) return false;
    if (has_line(sign_operators, bytes, count, "+") || (!takes_suffix && has_line(sign_operators, bytes, count, "-"))) return true;
    if (bytes[0] == '.' && count > 1) return bytes[1] != '.' && !has_line(dotless_operators, bytes + 1, count - 1, "") && is_known_operator(bytes + 1, count - 1, takes_suffix);
    int64_t place = 0;
    uint32_t u = read_character((const unsigned char *)bytes, count, &place);
    return place == count && is_valid_character(u) && find_classes(get_code_point(u)) & (takes_suffix ? TAKES_SUFFIX : IS_OPERATOR);
}

// `operator?` of the parser of Julia: the text is an operator, or an operator that takes a suffix comes before its first character of a
// suffix. The record of a symbol has zero bytes after the text, so the reading does not leave the record.
static bool is_operator(const Text *text) {
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    int64_t place = 0;
    while (bytes[place] != 0) {
        int64_t next = place;
        uint32_t code_point = read_lisp_character(bytes, &next);
        if (code_point >= 0xa1 && code_point <= 0x10ffff && find_classes(code_point) & FOLLOWS_OPERATOR) break;
        place = next;
    }
    if (bytes[place] == 0 || place == 0) return is_known_operator(text->bytes, text->count, false);
    // No operator in the tables has a character of a suffix, so the text is an operator only through the operator before it.
    return is_known_operator(text->bytes, place, true);
}

// `show` of a `Symbol` in Julia: `:(==)` for the operators that need parentheses, `:name` for a name and for each other operator but `'`,
// and `Symbol("…")` with the text for each other symbol.
static void show_symbol(Printer *printer, const Text *symbol) {
    static const char *const quoted_operators[] = {":", "::", ":=", "=", "==", "===", "=>"};
    for (size_t index = 0; index < sizeof quoted_operators / sizeof quoted_operators[0]; index++) {
        if (is_text(symbol, quoted_operators[index])) {
            put(printer, ":(");
            put(printer, quoted_operators[index]);
            put(printer, ")");
            return;
        }
    }
    if (is_identifier(symbol) || (!is_text(symbol, "'") && is_operator(symbol))) {
        put(printer, ":");
        put_bytes(printer, symbol->bytes, symbol->count);
    } else {
        put(printer, "Symbol(");
        show_text(printer, symbol);
        put(printer, ")");
    }
}

// `is_valid_identifier` of Julia: a print writes a name that is no word of the language, and each operator that can stand alone. A type has only the names.
static bool is_plain_name(const Text *name, bool is_in_type) {
    static const char words[] = "\nbaremodule\nbegin\nbreak\ncatch\nconst\ncontinue\ndo\nelse\nelseif\nend\nexport\nfinally\nfor\nfunction\nglobal\nif\nimport\nlet\nlocal\n"
                                "macro\nmodule\npublic\nquote\nreturn\nstruct\ntry\nusing\nwhile\n";
    static const char syntax[] = "\n'\n::\n?\n:=\n$=\n.\n...\n->\n";
    static const char dotted_syntax[] = "\n&&\n||\n=\n+=\n-=\n*=\n/=\n//=\n\\=\n^=\n÷=\n%=\n<<=\n>>=\n>>>=\n|=\n&=\n⊻=\n";
    if (is_identifier(name)) return !has_line(words, name->bytes, name->count, "");
    int64_t dot = name->count > 1 && name->bytes[0] == '.';
    return !is_in_type && is_operator(name) && !has_line(syntax, name->bytes, name->count, "") && !has_line(dotted_syntax, name->bytes + dot, name->count - dot, "");
}

// The name of a part of a tuple. Another name than a plain one stands as `var"a b"`, with a `\` before each `"`, and two in the place of each `\` before a `"`.
static void put_part_name(Printer *printer, const char *name, size_t size, bool is_in_type) {
    // `is_operator` needs zero bytes after the text.
    int64_t words[(sizeof(Text) + size) / 8 + 2];
    memset(words, 0, sizeof words);
    Text *text = (Text *)words;
    text->count = (int64_t)size;
    memcpy(text->bytes, name, size);
    if (is_plain_name(text, is_in_type)) {
        put_bytes(printer, name, size);
        return;
    }
    put(printer, "var\"");
    size_t escape_count = 0;
    for (size_t place = 0; place <= size; place++) {
        bool is_end = place == size || name[place] == '"';
        if (is_end) {
            for (size_t index = 0; index < escape_count; index++) put(printer, "\\");
            if (place < size) put(printer, "\\");
        }
        escape_count = !is_end && name[place] == '\\' ? escape_count + 1 : 0;
        if (place < size) put_bytes(printer, name + place, 1);
    }
    put(printer, "\"");
}

char *make_part_name_text(const char *name, size_t name_size, size_t *size) {
    Printer printer = {0};
    put_part_name(&printer, name, name_size, false);
    *size = printer.size;
    return printer.text;
}

// `Val{:dark}`, from the 8 bytes of a `Val`.
static void put_val_type(Printer *printer, int64_t key) {
    put(printer, "Val{");
    if (get_val_kind(key) == VAL_SYMBOL) {
        show_symbol(printer, (const Text *)get_val_word(key));
    } else if (get_val_kind(key) == VAL_BOOL) {
        put(printer, get_val_word(key) ? "true" : "false");
    } else {
        char bytes[24];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%" PRId64, get_val_word(key)));
    }
    put(printer, "}");
}

char *make_symbol_text(const Text *symbol, size_t *size) {
    Printer printer = {0};
    show_symbol(&printer, symbol);
    *size = printer.size;
    return printer.text;
}

char *make_val_text(int64_t key, size_t *size) {
    Printer printer = {0};
    put_val_type(&printer, key);
    put(&printer, "()");
    *size = printer.size;
    return printer.text;
}

// ----------------------------------------------------------------------------------------------------------------------- the print

// Whether a `Bool` or a `Float32` stands where its type is known, also as `Union{Nothing,Bool}`. An array and a tuple need exactly their type.
static bool is_known_type(Printer *printer, int64_t type, int64_t typeinfo) { return typeinfo && find_needed_type(printer->table, typeinfo) == type; }

static void show(Printer *printer, int64_t type, const char *value, int64_t typeinfo) {
    if (printer->is_over) return;
    if (printer->is_answer && ++printer->steps % STEPS_BETWEEN_CLOCKS == 0 && read_processor_time() >= printer->time_end) {
        printer->is_over = true;
        return;
    }
    switch ((enum ValueKind)get_kind(printer, type)) {
    case VALUE_INT: {
        int64_t number;
        memcpy(&number, value, sizeof number);
        char bytes[24];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%" PRId64, number));
        break;
    }
    case VALUE_INT32: {
        int32_t number;
        memcpy(&number, value, sizeof number);
        char bytes[16];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%" PRId32, number));
        break;
    }
    case VALUE_INT16: {
        int16_t number;
        memcpy(&number, value, sizeof number);
        char bytes[8];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%d", number));
        break;
    }
    case VALUE_INT8: {
        char bytes[8];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%d", *(const int8_t *)value));
        break;
    }
    case VALUE_UINT16: {
        uint16_t number;
        memcpy(&number, value, sizeof number);
        put_format(printer, "0x%0*" PRIx64, number, 4);
        break;
    }
    case VALUE_BOOL:
        if (is_known_type(printer, type, typeinfo)) put(printer, *value & 1 ? "1" : "0");
        else put(printer, *value & 1 ? "true" : "false");
        break;
    case VALUE_UINT8: put_format(printer, "0x%0*" PRIx64, *(const uint8_t *)value, 2); break;
    case VALUE_UINT32: {
        uint32_t number;
        memcpy(&number, value, sizeof number);
        put_format(printer, "0x%0*" PRIx64, number, 8);
        break;
    }
    case VALUE_UINT64: {
        uint64_t number;
        memcpy(&number, value, sizeof number);
        put_format(printer, "0x%0*" PRIx64, number, 16);
        break;
    }
    case VALUE_FLOAT64: {
        double number;
        memcpy(&number, value, sizeof number);
        char bytes[40];
        put_bytes(printer, bytes, write_float_text(bytes, number, false, true, 'e', false));
        break;
    }
    case VALUE_FLOAT32: {
        // A `Float32` shows its type with `f`, but where the type is known, as in the elements of `Float32[1.5, 2.0]`.
        float number;
        memcpy(&number, value, sizeof number);
        char bytes[40];
        put_bytes(printer, bytes, write_float_text(bytes, number, true, !is_known_type(printer, type, typeinfo), 'f', false));
        break;
    }
    case VALUE_POINTER:
        put_name(printer, type);
        put_format(printer, "(0x%0*" PRIx64, (uint64_t)read_address(value), 16);
        put(printer, ")");
        break;
    case VALUE_CHAR: {
        uint32_t bits;
        memcpy(&bits, value, sizeof bits);
        char bytes[24];
        put_bytes(printer, bytes, write_character_text(bytes, bits));
        break;
    }
    case VALUE_SYMBOL: show_symbol(printer, (const Text *)read_address(value)); break;
    case VALUE_TEXT: show_text(printer, (const Text *)read_address(value)); break;
    case VALUE_VAL:
        put_val_type(printer, *(const int64_t *)value);
        put(printer, "()");
        break;
    case VALUE_ARRAY: show_array(printer, type, (const Array *)read_address(value), typeinfo); break;
    case VALUE_STRUCT: case VALUE_PRIMITIVE:
        if (get_description(printer, type)->kind == DESCRIPTION_MISSING) put(printer, "missing");
        else if (count_dimensions(get_description(printer, type)) == 2) show_matrix(printer, type, value, typeinfo);
        else show_struct(printer, type, value, value);
        break;
    case VALUE_MUTABLE_STRUCT: show_struct(printer, type, read_address(value), read_address(value)); break;
    case VALUE_FUNCTION: put_name(printer, type); break;
    case VALUE_TUPLE:
    case VALUE_NAMED_TUPLE:
    case VALUE_OPEN_TUPLE:
        if (has_part_names(get_part(printer, type))) show_named_tuple(printer, type, value, typeinfo);
        else show_tuple(printer, type, value, typeinfo);
        break;
    case VALUE_NOTHING: put(printer, "nothing"); break;
    case VALUE_DATA_TYPE: put_name(printer, find_julia_part((const TypeDescription *)read_address(value))->type); break;
    case VALUE_OPEN: {
        const char *open_value;
        int64_t open_type = read_open_value(printer, value, &open_value);
        show(printer, open_type, open_value, typeinfo);
        break;
    }
    default: fail("the description has a type of an unknown kind");
    }
}

// Prints a value of an open type, as a whole.
void print_open_value(char **table, const char *address, char **text, size_t *size) {
    Printer printer = {.table = table};
    const char *value;
    int64_t type = read_open_value(&printer, (const char *)&address, &value);
    show(&printer, type, value, 0);
    free(printer.shown);
    *text = printer.text;
    *size = printer.size;
}

static char *write_type(char **table, const char *value, bool writes_marks) {
    Printer printer = {.table = table, .writes_marks = writes_marks};
    int64_t type = *(const int32_t *)(value - HEADER_SIZE);
    if (get_kind(&printer, type) == VALUE_OPEN_TUPLE) put_tuple_type(&printer, type, (const Tuple *)value);
    else if (get_kind(&printer, type) == VALUE_VAL) put_val_type(&printer, *(const int64_t *)value);
    else put_name(&printer, type);
    put_bytes(&printer, "", 1);
    return printer.text;
}

char *make_type_name(char **table, const char *value) {
    Text *const *names = ((const Machine *)table[0])->names;
    int64_t type = *(const int32_t *)(value - HEADER_SIZE);
    Printer printer = {.table = table};
    if (!names || (get_kind(&printer, type) != VALUE_OPEN_TUPLE && !names[type])) return NULL;
    return write_type(table, value, false);
}

char *make_type_mark(char **table, const char *value) { return write_type(table, value, true); }

// Prints a value for the answer of a request. Returns false when the request used its time before the print ended. `time_end` is the processor
// time at which it has used its time.
bool print_answer_value(char **table, int64_t slot_count, int64_t type, const char *value, int64_t time_end, AnswerPrint *print) {
    Printer printer = {.table = table, .is_answer = true, .time_end = time_end};
    if (get_kind(&printer, type) == VALUE_OPEN && !read_address(value)) {
        *print = (AnswerPrint){0};
        return true;
    }
    printer.end = allocate(PRINT_PART, 1);
    printer.name_counts = allocate(slot_count + 1, sizeof(int64_t));
    show(&printer, type, value, 0);
    free(printer.shown);
    size_t start_size = printer.size < PRINT_PART ? printer.size : PRINT_PART;
    size_t end_size = printer.size - start_size < PRINT_PART ? printer.size - start_size : PRINT_PART;
    *print = (AnswerPrint){.start = printer.text, .start_size = start_size, .end = allocate(end_size, 1), .end_size = end_size,
                           .size = printer.size, .name_counts = printer.name_counts};
    size_t first = (printer.size - end_size) % PRINT_PART;
    size_t head = end_size < PRINT_PART - first ? end_size : PRINT_PART - first;
    memcpy(print->end, printer.end + first, head);
    memcpy(print->end + head, printer.end, end_size - head);
    free(printer.end);
    if (printer.is_over) {
        free_answer_print(print);
        return false;
    }
    return true;
}

// The numbers of the calls that the value of a request holds, or NULL when it is no value of `catch_backtrace()`. The print shows none of them. The address
// of the value is 0 when the request ends with the call of a value whose function gives no value.
const Array *find_backtrace_calls(char **table, int64_t type, const char *place) {
    int64_t kind = find_julia_part((const TypeDescription *)table[type])->kind;
    if (kind != VALUE_OPEN && kind != VALUE_MUTABLE_STRUCT) return NULL;
    const char *value = read_address(place);
    return value && has_type_name(table, value, "Base.Backtrace") ? (const Array *)read_address(value) : NULL;
}

void free_answer_print(AnswerPrint *print) {
    free(print->start);
    free(print->end);
    free(print->name_counts);
    *print = (AnswerPrint){0};
}
