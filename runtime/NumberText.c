// Reads a number from a text as `parse` and `tryparse` of Julia do. The rules for a whole number and the messages of the exceptions are those of
// `base/parse.jl`, byte by byte. The step with eight digits is that of `base/parsers/ints.jl`, and the read of a float with at most 19 digits is that of
// `base/parsers/floats.jl`: the exact path of Clinger, and else the algorithm of Eisel and Lemire. The C library reads each other float.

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
static const char EMPTY_MESSAGE[] = "input string is empty";
static const char SPACE_MESSAGE[] = "input string only contains whitespace";
static const char BOOL_MESSAGE[] = "invalid Bool representation: ";

static bool has_start(const Text *text, const char *start) {
    int64_t size = (int64_t)strlen(start);
    return text->count >= size && memcmp(text->bytes, start, size) == 0;
}

// Whether a text is the message of the exception of a `parse` with this end.
bool is_number_message(const Text *text, enum NumberEnd end) {
    if (end == NUMBER_OVERFLOW) return has_start(text, OVERFLOW_MESSAGE);
    static const char *const starts[] = {EMPTY_MESSAGE, SHORT_MESSAGE, DIGIT_MESSAGE, REST_MESSAGE, FLOAT_MESSAGE, SPACE_MESSAGE, BOOL_MESSAGE};
    for (size_t index = 0; index < sizeof starts / sizeof starts[0]; index++)
        if (has_start(text, starts[index])) return true;
    return false;
}

static bool is_ascii_space(unsigned char byte) { return byte == ' ' || (byte >= '\t' && byte <= '\r'); }

// The place of the first character from a place on that is no space, or the end of the text.
static int64_t skip_spaces(const Text *text, int64_t place) {
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    while (place < text->count) {
        int64_t next = place;
        if (bytes[place] < 0x80) {
            if (!is_ascii_space(bytes[place])) break;
            next++;
        } else if (!is_space(read_character(bytes, text->count, &next))) break;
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

typedef struct {
    int64_t place;                               // the place after the digits
    uint64_t value;                              // modulo 2^64
} Digits;

// Reads decimal digits up to `end`, eight in one step. `value` is the value of the digits before them. A short whole number has a copy of this code, which saves
// a sixth of its time.
static inline __attribute__((always_inline)) Digits scan_digits(const unsigned char *bytes, int64_t place, int64_t end, uint64_t value) {
    for (; end - place >= 8; place += 8) {
        uint64_t word;
        memcpy(&word, bytes + place, sizeof word);
        // Each byte of a digit has the high half 3, also after the addition of 6.
        if (((word & 0xf0f0f0f0f0f0f0f0) | ((word + 0x0606060606060606) & 0xf0f0f0f0f0f0f0f0) >> 4) != 0x3333333333333333) break;
        word -= 0x3030303030303030;
        word = word * 10 + (word >> 8);
        word = ((word & 0x000000ff000000ff) * 0x000f424000000064 + ((word >> 16) & 0x000000ff000000ff) * 0x0000271000000001) >> 32;
        value = value * 100000000 + word;
    }
    for (; place < end && (unsigned)bytes[place] - '0' <= 9; place++) value = value * 10 + (bytes[place] - '0');
    return (Digits){place, value};
}

__attribute__((noinline)) static Digits read_digits(const unsigned char *bytes, int64_t place, int64_t end, uint64_t value) {
    return scan_digits(bytes, place, end, value);
}

// No number with this count of decimal digits goes over 2^64.
enum { SAFE_DIGIT_COUNT = 19 };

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

// The largest whole number of a type without its sign.
static uint64_t get_largest_size(bool is_signed, int64_t bits, bool is_negative) {
    return is_signed ? ((uint64_t)1 << (bits - 1)) - !is_negative : UINT64_MAX >> (64 - bits);
}

// Reads a decimal number with at most 19 digits, without a space, a `+` and a 0 at its start. Gives false for each other text.
static bool read_short_whole_number(const Text *text, bool is_signed, int64_t bits, int64_t *word) {
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    const int64_t count = text->count;
    const bool is_negative = is_signed && count > 0 && bytes[0] == '-';
    if (count - is_negative <= 0 || count - is_negative > SAFE_DIGIT_COUNT || (unsigned)bytes[is_negative] - '1' > 8) return false;
    const Digits digits = scan_digits(bytes, is_negative, count, 0);
    if (digits.place != count || digits.value > get_largest_size(is_signed, bits, is_negative)) return false;
    *word = (int64_t)(is_negative ? -digits.value : digits.value);
    return true;
}

__attribute__((noinline)) static enum NumberEnd read_whole_number(const Text *text, bool is_signed, int64_t bits, int64_t *word, Text **message) {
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
    const int64_t first = place;
    uint64_t value = 0;
    bool is_large = false;
    if (base == 10) {
        const Digits digits = read_digits(bytes, place, count - place > SAFE_DIGIT_COUNT ? place + SAFE_DIGIT_COUNT : count, 0);
        place = digits.place;
        value = digits.value;
    }
    for (; place < count && !is_large; place++) {
        unsigned digit = get_digit(bytes[place]);
        if (digit >= base) break;
        is_large = __builtin_mul_overflow(value, base, &value) || __builtin_add_overflow(value, digit, &value);
    }
    if (is_large || value > get_largest_size(is_signed, bits, is_negative)) {
        if (message) *message = make_message(OVERFLOW_MESSAGE, text, "");
        return NUMBER_OVERFLOW;
    }
    if (place < count) {
        int64_t next = place > first ? skip_spaces(text, place) : place;
        if (next < count) {
            if (next > place) return miss_number(message, REST_MESSAGE, text, "");
            if (message) *message = make_digit_message(text, place, base);
            return NUMBER_MISSED;
        }
    }
    *word = (int64_t)(is_negative ? -value : value);
    return NUMBER_FOUND;
}

// The bits of the `Float64` or the `Float32` nearest to `digits` times 10^exponent. Gives false when the first 64 bits of the power of 5 can not decide it, and
// for a number that is too large or too small for the usual form of a float.
static bool round_decimal(uint64_t digits, int64_t exponent, bool is_single, uint64_t *bits) {
    const int fraction_bits = is_single ? 23 : 52, bias = is_single ? 127 : 1023;
    if (exponent < LEAST_POWER_OF_FIVE || exponent > MOST_POWER_OF_FIVE) return false;
    const int zeros = __builtin_clzll(digits);
    // The exact product lies between this one and this one plus 2^64.
    const unsigned __int128 product = (unsigned __int128)(digits << zeros) * get_power_of_five(exponent);
    const uint64_t high = (uint64_t)(product >> 64);
    const int is_wide = (int)(high >> 63), shift = 64 - fraction_bits - 3 + is_wide;
    const uint64_t rest = high & (((uint64_t)1 << shift) - 1);
    uint64_t fraction = high >> shift;
    if (rest == ((uint64_t)1 << shift) - 1 || (rest == 0 && (uint64_t)product == 0)) return false;
    fraction = (fraction + (fraction & 1)) >> 1;
    int64_t biased = ((217706 * exponent) >> 16) + 63 + is_wide - zeros + bias;
    if (fraction >> (fraction_bits + 1)) {
        fraction >>= 1;
        biased++;
    }
    if (biased <= 0 || biased >= 2 * bias + 1) return false;
    *bits = (uint64_t)biased << fraction_bits | (fraction & (((uint64_t)1 << fraction_bits) - 1));
    return true;
}

// Reads a decimal number with at most 19 digits and without spaces. Gives false for each other text.
static bool read_short_float(const Text *text, bool is_single, int64_t *word) {
    static const double powers[] = {1e0,  1e1,  1e2,  1e3,  1e4,  1e5,  1e6,  1e7,  1e8,  1e9,  1e10, 1e11,
                                    1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22};
    const unsigned char *bytes = (const unsigned char *)text->bytes;
    const int64_t count = text->count;
    const bool is_negative = count > 0 && bytes[0] == '-';
    const int64_t first = is_negative || (count > 0 && bytes[0] == '+');
    Digits digits = read_digits(bytes, first, count, 0);
    int64_t digit_count = digits.place - first, exponent = 0;
    if (digits.place < count && bytes[digits.place] == '.') {
        const int64_t start = digits.place + 1;
        digits = read_digits(bytes, start, count, digits.value);
        exponent = start - digits.place;
        digit_count += digits.place - start;
    }
    if (digit_count == 0 || digit_count > SAFE_DIGIT_COUNT) return false;
    int64_t place = digits.place;
    if (place < count && (bytes[place] | 0x20) == 'e') {
        const bool is_small = ++place < count && bytes[place] == '-';
        place += is_small || (place < count && bytes[place] == '+');
        const Digits written = read_digits(bytes, place, count, 0);
        if (written.place == place || written.place - place > 4) return false;
        place = written.place;
        exponent += is_small ? -(int64_t)written.value : (int64_t)written.value;
    }
    if (place != count) return false;
    const int64_t size = exponent < 0 ? -exponent : exponent;
    uint64_t bits = 0;
    // One operation with two exact numbers gives the nearest float.
    if (is_single && digits.value <= (uint64_t)1 << 24 && size <= 10) {
        float value = exponent < 0 ? (float)digits.value / (float)powers[size] : (float)digits.value * (float)powers[size];
        memcpy(&bits, &value, sizeof value);
    } else if (!is_single && digits.value <= (uint64_t)1 << 53 && size <= 22) {
        double value = exponent < 0 ? (double)digits.value / powers[size] : (double)digits.value * powers[size];
        memcpy(&bits, &value, sizeof value);
    } else if (digits.value != 0 && !round_decimal(digits.value, exponent, is_single, &bits)) return false;
    *word = (int64_t)(bits | (uint64_t)is_negative << (is_single ? 31 : 63));
    return true;
}

// The C library reads the float with the rules of the locale `C`, so a C library that sets another locale changes no number. The byte 0 after a text ends
// the read, and a byte 0 in the text is no space.
__attribute__((noinline)) static enum NumberEnd read_float(const Text *text, bool is_single, int64_t *word, Text **message) {
    if (read_short_float(text, is_single, word)) return NUMBER_FOUND;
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
    for (const char *last = text->bytes + text->count; is_found && end < last; end++) is_found = is_ascii_space((unsigned char)*end);
    return is_found ? NUMBER_FOUND : miss_number(message, FLOAT_MESSAGE, text, is_single ? " as Float32" : " as Float64");
}

// Reads `true`, `false` or a whole number that is 0 or 1. Spaces can stand around the two words, and only after a number.
static enum NumberEnd read_bool(const Text *text, int64_t *word, Text **message) {
    const int64_t place = skip_spaces(text, 0);
    if (text->count > 0 && get_digit((unsigned char)text->bytes[0]) <= 9) {
        if (read_whole_number(text, false, 8, word, NULL) == NUMBER_FOUND && (uint64_t)*word <= 1) return NUMBER_FOUND;
    } else {
        for (int64_t value = 0; value <= 1; value++) {
            const char *name = value ? "true" : "false";
            const int64_t size = (int64_t)strlen(name);
            if (text->count - place < size || memcmp(text->bytes + place, name, size) != 0 || skip_spaces(text, place + size) != text->count) continue;
            *word = value;
            return NUMBER_FOUND;
        }
    }
    if (text->count == 0) return miss_number(message, EMPTY_MESSAGE, NULL, "");
    if (place == text->count) return miss_number(message, SPACE_MESSAGE, NULL, "");
    return miss_number(message, BOOL_MESSAGE, text, "");
}

enum NumberEnd find_text_number(const Text *text, int64_t kind, int64_t bits, int64_t *word, Text **message) {
    if (kind == PART_FLOAT64 || kind == PART_FLOAT32) return read_float(text, kind == PART_FLOAT32, word, message);
    if (kind == PART_BOOL) return read_bool(text, word, message);
    if (read_short_whole_number(text, kind == PART_SIGNED, bits, word)) return NUMBER_FOUND;
    return read_whole_number(text, kind == PART_SIGNED, bits, word, message);
}
