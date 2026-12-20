// Prints a value as `repr(value; context = :limit => true)` in Julia. It reads the type of the value in its description in the program table: the
// part for Julia of a description gives the kind of the value, and the fields of a struct or the elements of an array. The name that Julia prints
// of a type is in the names of the program, which the machine in the table reaches.
// The rules are those of `show` in `base/show.jl`, `base/arrayshow.jl` and `base/strings/io.jl` of Julia: the type before an array whose
// elements do not show it, the first ten and the last ten elements of a longer array than 20, `Bool` as `1` and `0` where the type is
// known, the escapes of a text, and the mark of a value that holds itself.

#include "Runtime.h"
#include "Printable.h"
#include <inttypes.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

// A value that the print shows now, from the outermost one. A value is in it when it holds others.
typedef struct {
    int64_t type;
    const char *value;                  // the address of an array or a struct that can change, or the bytes of one that can not
} Shown;

// A type is the number of its slot, whose entry in `table` is its description. A `typeinfo` of 0 is `Any`.
typedef struct {
    char **table;
    char *text;
    size_t size, room;
    Shown *shown;
    int64_t shown_count, shown_room;
} Printer;

static void put_bytes(Printer *printer, const char *bytes, size_t size) {
    if (printer->size + size > printer->room) {
        printer->room = 2 * (printer->size + size) + 64;
        printer->text = reallocate(printer->text, printer->room);
    }
    memcpy(printer->text + printer->size, bytes, size);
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
    Text *const *names = ((const Machine *)printer->table[0])->names;
    const Text *name = names ? names[type] : NULL;
    if (!name) fail("the print meets a type that has no name in the program");
    put_bytes(printer, name->bytes, name->count);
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
// the 8 bytes before the value start with the number of its type. A text, an array and a struct that can change are this address, and the
// value of another type is in a box at it.
static int64_t read_open_value(Printer *printer, const char *place, const char **value) {
    const char *address = read_address(place);
    int64_t type = *(const int32_t *)(address - HEADER_SIZE);
    int64_t kind = get_kind(printer, type);
    *value = kind == VALUE_TEXT || kind == VALUE_ARRAY || kind == VALUE_MUTABLE_STRUCT ? place : address;
    return type;
}

static bool is_identity(int64_t kind) { return kind == VALUE_ARRAY || kind == VALUE_MUTABLE_STRUCT; }

// Whether two values of a type are the same object, as `===` in Julia.
static bool is_same(Printer *printer, int64_t type, const char *value, const char *other) {
    const JuliaPart *part = get_part(printer, type);
    if (part->kind == VALUE_OPEN) {
        const char *open_value, *open_other;
        int64_t value_type = read_open_value(printer, value, &open_value);
        return value_type == read_open_value(printer, other, &open_other) && is_same(printer, value_type, open_value, open_other);
    }
    if (is_identity(part->kind) || part->kind == VALUE_TEXT || part->kind == VALUE_POINTER || part->kind == VALUE_DATA_TYPE)
        return read_address(value) == read_address(other);
    if (part->kind == VALUE_NOTHING) return true;
    if (part->kind == VALUE_BOOL) return (*value & 1) == (*other & 1);
    if (part->kind != VALUE_STRUCT) return memcmp(value, other, get_description(printer, type)->size) == 0;
    for (int64_t field = 0; field < part->count; field++) {
        int64_t offset = get_field_offset(part, field);
        if (!is_same(printer, get_field_type(part, field), value + offset, other + offset)) return false;
    }
    return true;
}

// Show the mark of a value that an outer one is. Julia counts the values that hold others, from the innermost one.
static bool show_circular(Printer *printer, int64_t type, const char *value) {
    for (int64_t index = printer->shown_count - 1; index >= 0; index--) {
        Shown *shown = &printer->shown[index];
        if (shown->type == type &&
            (is_identity(get_kind(printer, type)) ? shown->value == value : is_same(printer, type, shown->value, value))) {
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
static bool is_implicit(Printer *printer, int64_t type) {
    const JuliaPart *part = get_part(printer, type);
    return part->kind == VALUE_INT || part->kind == VALUE_TEXT || part->kind == VALUE_NOTHING || (part->kind == VALUE_STRUCT && part->count == 0) ||
           (part->kind == VALUE_ARRAY && is_implicit(printer, part->count));
}

static void show_elements(Printer *printer, int64_t type, const Array *array, const char *open, const char *close, int64_t first,
                          int64_t last, int64_t typeinfo) {
    put(printer, open);
    if (!show_circular(printer, type, (const char *)array)) {
        push_shown(printer, type, (const char *)array);
        int64_t element = get_part(printer, type)->count, size = get_description(printer, type)->size;
        for (int64_t index = first; index <= last; index++) {
            show(printer, element, array->elements + index * size, typeinfo);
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
    } else if (array->count > 0 && is_implicit(printer, element)) element_typeinfo = typeinfo;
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
            show(printer, get_field_type(part, field), bytes + get_field_offset(part, field), 0);
            if (field + 1 < part->count) put(printer, ", ");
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
    case VALUE_BOOL:
        if (typeinfo == type) put(printer, *value & 1 ? "1" : "0");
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
    case VALUE_POINTER:
        put_format(printer, "Ptr{UInt8}(0x%0*" PRIx64, (uint64_t)read_address(value), 16);
        put(printer, ")");
        break;
    case VALUE_TEXT: show_text(printer, (const Text *)read_address(value)); break;
    case VALUE_ARRAY: show_array(printer, type, (const Array *)read_address(value), typeinfo); break;
    case VALUE_STRUCT: show_struct(printer, type, value, value); break;
    case VALUE_MUTABLE_STRUCT: show_struct(printer, type, read_address(value), read_address(value)); break;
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

void print_value(char **table, int64_t type, const char *value, char **text, size_t *size) {
    Printer printer = {.table = table};
    show(&printer, type, value, 0);
    free(printer.shown);
    *text = printer.text;
    *size = printer.size;
}
