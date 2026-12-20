// Prints a value as `repr(value; context = :limit => true)` in Julia, from the description of its type that `compiler/Request.gl` gives.
// The rules are those of `show` in `base/show.jl`, `base/arrayshow.jl` and `base/strings/io.jl` of Julia: the type before an array whose
// elements do not show it, the first ten and the last ten elements of a longer array than 20, `Bool` as `1` and `0` where the type is
// known, the escapes of a text, and the mark of a value that holds itself.
//
// The answer of a request shows at most 10,000 bytes of a print, as the REPL of Julia shows a long text: the start, ` ⋯ n bytes ⋯ ` and the end. The
// print counts in the time of the request.

#include "Runtime.h"
#include "Printable.h"
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum Kind { KIND_INT = 1, KIND_BOOL, KIND_UINT8, KIND_INT32, KIND_UINT32, KIND_UINT64, KIND_TEXT, KIND_POINTER, KIND_ARRAY, KIND_STRUCT, KIND_MUTABLE_STRUCT };

typedef struct {
    int64_t kind, size, element;        // `element` is the place of the type of the elements of an array
    char *name;
    int64_t field_count;
    int64_t *offsets, *types;
} Type;

// A value that the print shows now, from the outermost one. A value is in it when it holds others.
typedef struct {
    int64_t type;
    const char *value;                  // the address of an array or a struct that can change, or the bytes of one that can not
} Shown;

// A longer print shows its first `ANSWER_START` bytes, the number of the bytes between, and its last `ANSWER_END` bytes. The print reads the clock
// after each `STEPS_BETWEEN_CLOCKS` values.
enum { ANSWER_LIMIT = 10000, ANSWER_START = 5000, ANSWER_END = 4950, STEPS_BETWEEN_CLOCKS = 4096 };

typedef struct {
    Type *types;                        // the first one has the place 1
    int64_t type_count;
    char *text;                         // the first `ANSWER_LIMIT` bytes of the print
    size_t size, room;                  // the bytes of the whole print, and the room of `text`
    char end[ANSWER_END];               // the last bytes of the print, in a circle: the oldest one is at `size % ANSWER_END`
    Shown *shown;
    int64_t shown_count, shown_room;
    int64_t steps;                      // the values that the print showed
    int64_t time_end;                   // the processor time at which the request has used its time
    bool is_over;                       // the request used its time, and the print stops
} Printer;

static void put_bytes(Printer *printer, const char *bytes, size_t size) {
    if (printer->is_over) return;
    if (printer->size < ANSWER_LIMIT) {
        size_t kept = size < ANSWER_LIMIT - printer->size ? size : ANSWER_LIMIT - printer->size;
        if (printer->size + kept > printer->room) {
            printer->room = 2 * (printer->size + kept) + 64;
            printer->text = reallocate(printer->text, printer->room);
        }
        memcpy(printer->text + printer->size, bytes, kept);
    }
    size_t index = size > ANSWER_END ? size - ANSWER_END : 0;
    size_t place = (printer->size + index) % ANSWER_END;
    while (index < size) {
        size_t count = size - index < ANSWER_END - place ? size - index : ANSWER_END - place;
        memcpy(printer->end + place, bytes + index, count);
        index += count;
        place = 0;
    }
    printer->size += size;
}

static void put(Printer *printer, const char *text) { put_bytes(printer, text, strlen(text)); }

static void put_format(Printer *printer, const char *format, uint64_t number, int width) {
    char bytes[40];
    put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, format, width, number));
}

// ------------------------------------------------------------------------------------------------------------------- the description

// Not `strtoll`: with `_GNU_SOURCE`, the headers of the C library 2.38 make it `__isoc23_strtoll`, and an executable then does not start with an
// older C library.
static int64_t read_description_number(const char **place) {
    while (**place == ' ' || **place == '\n') ++*place;
    bool is_negative = **place == '-';
    if (is_negative) ++*place;
    if (**place < '0' || **place > '9') fail("the description of a type is not complete");
    int64_t number = 0;
    for (; **place >= '0' && **place <= '9'; ++*place) number = 10 * number + (**place - '0');
    return is_negative ? -number : number;
}

static char *read_description_name(const char **place) {
    while (**place == ' ') ++*place;
    const char *end = strchr(*place, '\n');
    if (!end) fail("the description of a type is not complete");
    char *name = allocate(end - *place + 1, 1);
    memcpy(name, *place, end - *place);
    *place = end + 1;
    return name;
}

static void read_description(Printer *printer, const char *description) {
    const char *place = description;
    printer->type_count = read_description_number(&place);
    printer->types = allocate(printer->type_count + 1, sizeof(Type));
    for (int64_t index = 1; index <= printer->type_count; index++) {
        Type *type = &printer->types[index];
        type->kind = read_description_number(&place);
        type->size = read_description_number(&place);
        type->name = read_description_name(&place);
        if (type->kind == KIND_ARRAY) type->element = read_description_number(&place);
        else if (type->kind == KIND_STRUCT || type->kind == KIND_MUTABLE_STRUCT) {
            type->field_count = read_description_number(&place);
            type->offsets = allocate(type->field_count, sizeof(int64_t));
            type->types = allocate(type->field_count, sizeof(int64_t));
            for (int64_t field = 0; field < type->field_count; field++) {
                type->offsets[field] = read_description_number(&place);
                type->types[field] = read_description_number(&place);
                free(read_description_name(&place));
            }
        }
    }
}

// ------------------------------------------------------------------------------------------------------------------------- the values

static void show(Printer *printer, int64_t type, const char *value, int64_t typeinfo);

static const char *read_address(const char *value) {
    const char *address;
    memcpy(&address, value, sizeof address);
    return address;
}

static bool is_identity(const Type *type) { return type->kind == KIND_ARRAY || type->kind == KIND_MUTABLE_STRUCT; }

// Whether two values of a type are the same object, as `===` in Julia.
static bool is_same(Printer *printer, int64_t type_place, const char *value, const char *other) {
    Type *type = &printer->types[type_place];
    if (is_identity(type) || type->kind == KIND_TEXT || type->kind == KIND_POINTER) return read_address(value) == read_address(other);
    if (type->kind == KIND_BOOL) return (*value & 1) == (*other & 1);
    if (type->kind != KIND_STRUCT) return memcmp(value, other, type->size) == 0;
    for (int64_t field = 0; field < type->field_count; field++)
        if (!is_same(printer, type->types[field], value + type->offsets[field], other + type->offsets[field])) return false;
    return true;
}

// Show the mark of a value that an outer one is. Julia counts the values that hold others, from the innermost one.
static bool show_circular(Printer *printer, int64_t type, const char *value) {
    for (int64_t index = printer->shown_count - 1; index >= 0; index--) {
        Shown *shown = &printer->shown[index];
        if (shown->type == type &&
            (is_identity(&printer->types[type]) ? shown->value == value : is_same(printer, type, shown->value, value))) {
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

// Whether the elements of an array show their type, as `typeinfo_implicit` in Julia.
static bool is_implicit(Printer *printer, int64_t type_place) {
    Type *type = &printer->types[type_place];
    return type->kind == KIND_INT || type->kind == KIND_TEXT || (type->kind == KIND_STRUCT && type->field_count == 0) ||
           (type->kind == KIND_ARRAY && is_implicit(printer, type->element));
}

static void show_elements(Printer *printer, int64_t type, const Array *array, const char *open, const char *close, int64_t first,
                          int64_t last, int64_t typeinfo) {
    put(printer, open);
    if (!show_circular(printer, type, (const char *)array)) {
        push_shown(printer, type, (const char *)array);
        int64_t element = printer->types[type].element, size = printer->types[element].size;
        for (int64_t index = first; index <= last; index++) {
            show(printer, element, array->elements + index * size, typeinfo);
            if (index < last) put(printer, ", ");
        }
        printer->shown_count--;
    }
    put(printer, close);
}

static void show_array(Printer *printer, int64_t type, const Array *array, int64_t typeinfo) {
    int64_t element = printer->types[type].element;
    int64_t known_element = typeinfo == type ? element : 0;
    int64_t element_typeinfo = element;
    if (element == known_element) {
    } else if (array->count > 0 && is_implicit(printer, element)) element_typeinfo = typeinfo;
    else put(printer, printer->types[element].name);
    if (array->count > 20) {
        show_elements(printer, type, array, "[", "", 0, 9, element_typeinfo);
        put(printer, "  …  ");
        show_elements(printer, type, array, "", "]", array->count - 10, array->count - 1, element_typeinfo);
    } else show_elements(printer, type, array, "[", "]", 0, array->count - 1, element_typeinfo);
}

static void show_struct(Printer *printer, int64_t type_place, const char *bytes, const char *identity) {
    Type *type = &printer->types[type_place];
    put(printer, type->name);
    put(printer, "(");
    if (!show_circular(printer, type_place, identity)) {
        push_shown(printer, type_place, identity);
        for (int64_t field = 0; field < type->field_count; field++) {
            show(printer, type->types[field], bytes + type->offsets[field], 0);
            if (field + 1 < type->field_count) put(printer, ", ");
        }
        printer->shown_count--;
    }
    put(printer, ")");
}

// ---------------------------------------------------------------------------------------------------------------------------- texts

static int count_leading_ones(uint32_t u) { return u == 0xffffffff ? 32 : __builtin_clz(~u); }

static int count_trailing_zeros(uint32_t u) { return u == 0 ? 32 : __builtin_ctz(u); }

// The next character of a text, as `iterate` of a `String` in Julia: the bytes of a character from the highest byte of the number on.
static uint32_t read_character(const unsigned char *bytes, int64_t count, int64_t *place) {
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

static bool is_printable(uint32_t code_point) {
    int64_t low = 0, high = sizeof printable_ranges / sizeof printable_ranges[0] - 1;
    while (low <= high) {
        int64_t middle = (low + high) / 2;
        if (code_point < printable_ranges[middle][0]) high = middle - 1;
        else if (code_point > printable_ranges[middle][1]) low = middle + 1;
        else return true;
    }
    return false;
}

static bool is_hex_digit(uint32_t u) {
    if (u >= 0x80000000) return false;
    char letter = u >> 24;
    return (letter >= '0' && letter <= '9') || (letter >= 'a' && letter <= 'f') || (letter >= 'A' && letter <= 'F');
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

// ----------------------------------------------------------------------------------------------------------------------- the print

static void show(Printer *printer, int64_t type, const char *value, int64_t typeinfo) {
    if (printer->is_over) return;
    if (++printer->steps % STEPS_BETWEEN_CLOCKS == 0 && read_processor_time() >= printer->time_end) {
        printer->is_over = true;
        return;
    }
    switch ((enum Kind)printer->types[type].kind) {
    case KIND_INT: {
        int64_t number;
        memcpy(&number, value, sizeof number);
        char bytes[24];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%" PRId64, number));
        break;
    }
    case KIND_INT32: {
        int32_t number;
        memcpy(&number, value, sizeof number);
        char bytes[16];
        put_bytes(printer, bytes, snprintf(bytes, sizeof bytes, "%" PRId32, number));
        break;
    }
    case KIND_BOOL:
        if (typeinfo == type) put(printer, *value & 1 ? "1" : "0");
        else put(printer, *value & 1 ? "true" : "false");
        break;
    case KIND_UINT8: put_format(printer, "0x%0*" PRIx64, *(const uint8_t *)value, 2); break;
    case KIND_UINT32: {
        uint32_t number;
        memcpy(&number, value, sizeof number);
        put_format(printer, "0x%0*" PRIx64, number, 8);
        break;
    }
    case KIND_UINT64: {
        uint64_t number;
        memcpy(&number, value, sizeof number);
        put_format(printer, "0x%0*" PRIx64, number, 16);
        break;
    }
    case KIND_POINTER:
        put_format(printer, "Ptr{UInt8}(0x%0*" PRIx64, (uint64_t)read_address(value), 16);
        put(printer, ")");
        break;
    case KIND_TEXT: show_text(printer, (const Text *)read_address(value)); break;
    case KIND_ARRAY: show_array(printer, type, (const Array *)read_address(value), typeinfo); break;
    case KIND_STRUCT: show_struct(printer, type, value, value); break;
    case KIND_MUTABLE_STRUCT: show_struct(printer, type, read_address(value), read_address(value)); break;
    default: fail("the description has a type of an unknown kind");
    }
}

static bool is_continuation(char byte) { return ((unsigned char)byte & 0xc0) == 0x80; }

// The text of the answer: the whole print, or its start, the number of the bytes between and its end. The start ends before a byte that continues
// a character, and the end starts at the first byte of a character.
static void cut_print(Printer *printer, char **text, size_t *size) {
    if (printer->size <= ANSWER_LIMIT) {
        *text = printer->text;
        *size = printer->size;
        return;
    }
    size_t start = ANSWER_START;
    while (start > 0 && is_continuation(printer->text[start])) start--;
    char end[ANSWER_END];
    size_t oldest = printer->size % ANSWER_END;
    memcpy(end, printer->end + oldest, ANSWER_END - oldest);
    memcpy(end + ANSWER_END - oldest, printer->end, oldest);
    size_t first = 0;
    while (first < ANSWER_END && is_continuation(end[first])) first++;
    char mark[48];
    size_t mark_size = snprintf(mark, sizeof mark, " ⋯ %" PRIu64 " bytes ⋯ ", (uint64_t)(printer->size - start - (ANSWER_END - first)));
    *size = start + mark_size + ANSWER_END - first;
    *text = allocate(*size, 1);
    memcpy(*text, printer->text, start);
    memcpy(*text + start, mark, mark_size);
    memcpy(*text + start + mark_size, end + first, ANSWER_END - first);
    free(printer->text);
}

// Prints a value into the text of an answer. Returns false, with no text, when the request used its time before the print ended. `time_end` is the
// processor time at which it has used its time.
bool print_value(const char *description, const char *value, int64_t time_end, char **text, size_t *size) {
    Printer printer = {.time_end = time_end};
    read_description(&printer, description);
    show(&printer, 1, value, 0);
    for (int64_t index = 1; index <= printer.type_count; index++) {
        free(printer.types[index].name);
        free(printer.types[index].offsets);
        free(printer.types[index].types);
    }
    free(printer.types);
    free(printer.shown);
    if (printer.is_over) {
        free(printer.text);
        *text = NULL;
        *size = 0;
        return false;
    }
    cut_print(&printer, text, size);
    return true;
}
