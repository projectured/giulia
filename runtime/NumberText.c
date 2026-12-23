// Reads a number from a text as `parse` and `tryparse` of Julia do. The rules for a whole number are those of `tryparse_internal` in `base/parse.jl`, and
// those for a float are those of `jl_try_substrtod` in `src/rtutils.c`. The messages of the exceptions are those of Julia, byte by byte.

#include <errno.h>
#include <locale.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "Runtime.h"

static const char NO_DIGIT_MESSAGE[] = "input string is empty or only contains whitespace";
static const char SHORT_MESSAGE[] = "premature end of integer: ";
static const char DIGIT_MESSAGE[] = "invalid base ";
static const char REST_MESSAGE[] = "extra characters after whitespace in ";
static const char FLOAT_MESSAGE[] = "cannot parse ";
static const char OVERFLOW_MESSAGE[] = "overflow parsing ";

static bool has_start(const Text *text, const char *start) {
    int64_t size = (int64_t)strlen(start);
    return text->count >= size && memcmp(text->bytes, start, size) == 0;
}

// Whether a text is the message of the exception of a `parse` with this end.
bool is_number_message(const Text *text, enum NumberEnd end) {
    if (end == NUMBER_OVERFLOW) return has_start(text, OVERFLOW_MESSAGE);
    static const char *const starts[] = {NO_DIGIT_MESSAGE, SHORT_MESSAGE, DIGIT_MESSAGE, REST_MESSAGE, FLOAT_MESSAGE};
    for (size_t index = 0; index < sizeof starts / sizeof starts[0]; index++)
        if (has_start(text, starts[index])) return true;
    return false;
}

// The place of the first character from a place on that is no space, or the end of the text.
static int64_t skip_spaces(const Text *text, int64_t place) {
    while (place < text->count) {
        int64_t next = place;
        if (!is_space(read_character((const unsigned char *)text->bytes, text->count, &next))) break;
        place = next;
    }
    return place;
}

// The value of a digit, or a number above each base for another byte.
static unsigned get_digit(unsigned char byte) {
    if (byte >= '0' && byte <= '9') return byte - '0';
    if (byte >= 'a' && byte <= 'z') return byte - 'a' + 10;
    if (byte >= 'A' && byte <= 'Z') return byte - 'A' + 10;
    return 255;
}

// Makes the message for a byte that is no digit of the base.
static Text *make_digit_message(const Text *text, int64_t place, unsigned base) {
    char start[64], *end = start + sprintf(start, "%s%u digit ", DIGIT_MESSAGE, base);
    end += write_character_text(end, read_character((const unsigned char *)text->bytes, text->count, &place));
    memcpy(end, " in ", sizeof " in ");
    return make_message(start, text, "");
}

// Gives how the read of the number ended. `message` gets the message of the exception, unless it is NULL.
static enum NumberEnd miss_number(Text **message, const char *start, const Text *text, const char *end) {
    if (message) *message = make_message(start, text, end);
    return NUMBER_MISSED;
}

static enum NumberEnd read_whole_number(const Text *text, bool is_signed, int64_t bits, int64_t *word, Text **message) {
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    const int64_t count = text->count;
    int64_t place = skip_spaces(text, 0);
    bool is_negative = false;
    if (is_signed && place < count && (bytes[place] == '-' || bytes[place] == '+')) {
        is_negative = bytes[place] == '-';
        place = skip_spaces(text, place + 1);
    }
    if (place == count) return miss_number(message, NO_DIGIT_MESSAGE, NULL, "");
    unsigned base = 10;
    if (bytes[place] == '0' && place + 1 < count) {
        unsigned char letter = bytes[place + 1];
        base = letter == 'b' ? 2 : letter == 'o' ? 8 : letter == 'x' ? 16 : 10;
        if (base != 10) place += 2;
        if (place == count) return miss_number(message, SHORT_MESSAGE, text, "");
    }
    // The largest number without its sign.
    const uint64_t most = is_signed ? ((uint64_t)1 << (bits - 1)) - !is_negative : UINT64_MAX >> (64 - bits);
    uint64_t value = 0;
    while (true) {
        unsigned digit = get_digit(bytes[place]);
        if (digit >= base) {
            if (message) *message = make_digit_message(text, place, base);
            return NUMBER_MISSED;
        }
        if (__builtin_mul_overflow(value, base, &value) || __builtin_add_overflow(value, digit, &value) || value > most) {
            if (message) *message = make_message(OVERFLOW_MESSAGE, text, "");
            return NUMBER_OVERFLOW;
        }
        if (++place == count) break;
        if (get_digit(bytes[place]) >= base) {
            int64_t next = skip_spaces(text, place);
            if (next == count) break;
            if (next > place) return miss_number(message, REST_MESSAGE, text, "");
        }
    }
    *word = (int64_t)(is_negative ? -value : value);
    return NUMBER_FOUND;
}

// The C library reads the float with the rules of the locale `C`, so a C library that sets another locale changes no number. The byte 0 after a text ends
// the read, and a byte 0 in the text is no space.
static enum NumberEnd read_float(const Text *text, bool is_single, int64_t *word, Text **message) {
    static locale_t locale;
    if (!locale) locale = newlocale(LC_ALL_MASK, "C", (locale_t)0);
    char *end;
    errno = 0;
    double value;
    *word = 0;
    if (is_single) {
        float single = strtof_l(text->bytes, &end, locale);
        memcpy(word, &single, sizeof single);
        value = single;
    } else {
        value = strtod_l(text->bytes, &end, locale);
        memcpy(word, &value, sizeof value);
    }
    bool is_found = end != text->bytes && !(errno == ERANGE && (value == 0 || isinf(value)));
    for (const char *last = text->bytes + text->count; is_found && end < last; end++) is_found = *end == ' ' || (*end >= '\t' && *end <= '\r');
    return is_found ? NUMBER_FOUND : miss_number(message, FLOAT_MESSAGE, text, is_single ? " as Float32" : " as Float64");
}

enum NumberEnd find_text_number(const Text *text, int64_t kind, int64_t bits, int64_t *word, Text **message) {
    if (kind == PART_FLOAT64 || kind == PART_FLOAT32) return read_float(text, kind == PART_FLOAT32, word, message);
    return read_whole_number(text, kind == PART_SIGNED, bits, word, message);
}
