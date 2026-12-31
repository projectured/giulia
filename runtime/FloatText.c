// The shortest text of a float that reads back as the same float, in the forms of `show` and `string` of Julia: the algorithm Ryū of Ulf Adams
// as `base/ryu/shortest.jl` and `base/ryu/utils.jl` of Julia 1.14 have it (Boost licence), with the rules of Julia for the place of the point
// and for the exponent. The tables of the powers of five come from exact whole numbers at the first use.

#include "DigitText.h"
#include "Runtime.h"
#include <math.h>
#include <pthread.h>
#include <string.h>

typedef unsigned __int128 uint128;

enum { DOUBLE_INVERSE_COUNT = 1 - LEAST_POWER_OF_FIVE, DOUBLE_POWER_COUNT = 326, SINGLE_INVERSE_COUNT = 31, SINGLE_POWER_COUNT = 48 };
enum { DOUBLE_POWER_BITS = 121, DOUBLE_INVERSE_BITS = 122, SINGLE_POWER_BITS = 61, SINGLE_INVERSE_BITS = 59 };

// `floor(2^k / 5^i) + 1` with `k = pow5bits(i) - 1 + inverse bits`, and `floor(5^i / 2^k)` with `k = pow5bits(i) - power bits`.
static LARGE_TABLE(double_inverses) uint128 double_inverses[DOUBLE_INVERSE_COUNT], double_powers[DOUBLE_POWER_COUNT];
static uint64_t single_inverses[SINGLE_INVERSE_COUNT], single_powers[SINGLE_POWER_COUNT];
static pthread_once_t tables_once = PTHREAD_ONCE_INIT;

// A large whole number: limbs of 32 bits, the lowest limb first. 5^325 times 2^128 has fewer bits than it holds.
enum { LIMB_COUNT = 40 };
typedef struct {
    uint64_t limbs[LIMB_COUNT];
} Large;

static int count_large_bits(const Large *number) {
    for (int index = LIMB_COUNT - 1; index >= 0; index--)
        if (number->limbs[index]) return 32 * index + 64 - __builtin_clzll(number->limbs[index]);
    return 0;
}

static void shift_large(Large *result, const Large *number, int distance) {
    memset(result, 0, sizeof *result);
    int limbs = distance / 32, bits = distance % 32;
    for (int index = 0; index + limbs < LIMB_COUNT; index++) {
        uint64_t value = number->limbs[index] << bits;
        result->limbs[index + limbs] |= value & 0xffffffff;
        if (index + limbs + 1 < LIMB_COUNT) result->limbs[index + limbs + 1] |= value >> 32;
    }
}

static int compare_large(const Large *left, const Large *right) {
    for (int index = LIMB_COUNT - 1; index >= 0; index--)
        if (left->limbs[index] != right->limbs[index]) return left->limbs[index] < right->limbs[index] ? -1 : 1;
    return 0;
}

static void subtract_large(Large *number, const Large *other) {
    uint64_t borrow = 0;
    for (int index = 0; index < LIMB_COUNT; index++) {
        uint64_t value = number->limbs[index] - other->limbs[index] - borrow;
        borrow = value >> 63;
        number->limbs[index] = value & 0xffffffff;
    }
}

// The lowest 128 bits of a large number divided by 2^distance.
static uint128 get_large_bits(const Large *number, int distance) {
    uint128 result = 0;
    for (int index = LIMB_COUNT - 1; index >= 0; index--) {
        int place = 32 * index - distance;
        if (place >= 128 || place <= -32) continue;
        result |= place >= 0 ? (uint128)number->limbs[index] << place : (uint128)(number->limbs[index] >> -place);
    }
    return result;
}

// `pow5split` and `pow5invsplit` of Julia for the exponent `i`.
static uint128 compute_power_split(const Large *power, int power_bits) {
    int distance = count_large_bits(power) - power_bits;
    if (distance >= 0) return get_large_bits(power, distance);
    return get_large_bits(power, 0) << -distance;
}

static uint128 compute_inverse_split(const Large *power, int inverse_bits) {
    Large rest = {{0}}, part;
    int exponent = count_large_bits(power) - 1 + inverse_bits;
    rest.limbs[exponent / 32] = 1ull << (exponent % 32);
    uint128 quotient = 0;
    for (int place = 127; place >= 0; place--) {
        if (count_large_bits(power) + place > 32 * LIMB_COUNT) continue;
        shift_large(&part, power, place);
        if (compare_large(&rest, &part) >= 0) {
            subtract_large(&rest, &part);
            quotient |= (uint128)1 << place;
        }
    }
    return quotient + 1;
}

static void make_tables(void) {
    Large power = {{1}};
    for (int exponent = 0; exponent < DOUBLE_POWER_COUNT; exponent++) {
        if (exponent < DOUBLE_INVERSE_COUNT) double_inverses[exponent] = compute_inverse_split(&power, DOUBLE_INVERSE_BITS);
        double_powers[exponent] = compute_power_split(&power, DOUBLE_POWER_BITS);
        if (exponent < SINGLE_INVERSE_COUNT) single_inverses[exponent] = (uint64_t)compute_inverse_split(&power, SINGLE_INVERSE_BITS);
        if (exponent < SINGLE_POWER_COUNT) single_powers[exponent] = (uint64_t)compute_power_split(&power, SINGLE_POWER_BITS);
        uint64_t carry = 0;
        for (int index = 0; index < LIMB_COUNT; index++) {
            uint64_t value = power.limbs[index] * 5 + carry;
            power.limbs[index] = value & 0xffffffff;
            carry = value >> 32;
        }
    }
}

// The 64 highest bits of 5^exponent. `NumberText.c` reads a float with them.
uint64_t get_power_of_five(int64_t exponent) {
    pthread_once(&tables_once, make_tables);
    return exponent < 0 ? (uint64_t)(double_inverses[-exponent] >> (DOUBLE_INVERSE_BITS - 64)) : (uint64_t)(double_powers[exponent] >> (DOUBLE_POWER_BITS - 64));
}

static int64_t get_log10_of_power_of_two(int64_t e) { return (e * 78913) >> 18; }
static int64_t get_log10_of_power_of_five(int64_t e) { return (e * 732923) >> 20; }
static int64_t count_power_of_five_bits(int64_t e) { return ((e * 1217359) >> 19) + 1; }

// `mulshift` of Julia: `(m * mul) >> j` without the bits below 64 or 32 of the product.
static uint64_t multiply_and_shift_double(uint64_t m, uint128 mul, int64_t j) {
    uint128 low = ((uint128)m * (uint64_t)mul) >> 64;
    return (uint64_t)((low + (uint128)m * (uint64_t)(mul >> 64)) >> (j - 64));
}

static uint32_t multiply_and_shift_single(uint32_t m, uint64_t mul, int64_t j) {
    uint64_t low = ((uint64_t)m * (uint32_t)mul) >> 32;
    return (uint32_t)((low + (uint64_t)m * (mul >> 32)) >> (j - 32));
}

// `pow5(x, p)` of Julia: whether 5^p, computed with 64 bits that wrap, divides x.
static bool is_multiple_of_power_of_five(uint64_t x, int64_t p) {
    uint64_t power = 1;
    for (int64_t step = 0; step < p; step++) power *= 5;
    return x % power == 0;
}

static bool is_multiple_of_power_of_two(uint64_t x, int64_t p) { return (x & (((uint64_t)1 << p) - 1)) == 0; }

// What the search for the shortest digits leaves beside them: their exponent of ten, and what a text with fewer digits must know about the digits that went away. `round_up`
// says that they rounded the result up, and `is_exact` that all of them are zero, without a look at the highest one. Where the lower end of the interval is exact, `lower`
// holds its digits, else zero, and `last_digit` is the highest digit that went away.
typedef struct {
    int64_t exponent10;
    uint64_t lower;
    uint8_t last_digit;
    bool round_up, is_exact;
} DigitSearch;

// `reduce_shortest` of Julia for a `Float64`: the digits and the exponent of ten of the shortest decimal that reads back as `f`.
static uint64_t reduce_double(double f, DigitSearch *search) {
    uint64_t uf;
    memcpy(&uf, &f, sizeof uf);
    uint64_t m = uf & 0xfffffffffffff, mf = ((uint64_t)1 << 52) | m;
    int64_t e = (int64_t)((uf >> 52) & 0x7ff), ef = e - 1023 - 52, e10;
    if (!(ef > 0 || ef < -52 || (mf & (((uint64_t)1 << -ef) - 1)) != 0)) {
        uint64_t b = mf >> -ef;
        e10 = 0;
        while (b % 10 == 0) {
            b /= 10;
            e10++;
        }
        search->exponent10 = e10;
        return b;
    }
    if (e == 0) {
        ef = 1 - 1023 - 52;
        mf = m;
    }
    int64_t e2 = ef - 2;
    bool mf_iseven = (mf & 1) == 0, u_shift_half = m == 0 && e > 1, a_allzero = false, b_allzero = false;
    uint64_t v = 4 * mf, w = v + 2, u = v - 2 + u_shift_half, a, b, c;
    uint8_t b_lastdigit = 0;
    if (e2 >= 0) {
        int64_t q = get_log10_of_power_of_two(e2) - (e2 > 3);
        e10 = q;
        int64_t k = DOUBLE_INVERSE_BITS + count_power_of_five_bits(q) - 1, i = -e2 + q + k;
        a = multiply_and_shift_double(u, double_inverses[q], i);
        b = multiply_and_shift_double(v, double_inverses[q], i);
        c = multiply_and_shift_double(w, double_inverses[q], i);
        if (q <= 21) {
            // Julia computes this test in 64 bits after it takes the lowest 32 bits of `v`.
            if ((uint64_t)(uint32_t)v - 5 * (v / 5) == 0) b_allzero = is_multiple_of_power_of_five(v, q);
            else if (mf_iseven) a_allzero = is_multiple_of_power_of_five(u, q);
            else c -= is_multiple_of_power_of_five(w, q);
        }
    } else {
        int64_t q = get_log10_of_power_of_five(-e2) - (-e2 > 1);
        e10 = q + e2;
        int64_t i = -e2 - q, k = count_power_of_five_bits(i) - DOUBLE_POWER_BITS, j = q - k;
        a = multiply_and_shift_double(u, double_powers[i], j);
        b = multiply_and_shift_double(v, double_powers[i], j);
        c = multiply_and_shift_double(w, double_powers[i], j);
        if (q <= 1) {
            b_allzero = true;
            if (mf_iseven) a_allzero = !u_shift_half;
            else c -= 1;
        } else if (q < 63) {
            b_allzero = is_multiple_of_power_of_two(v, q);
        }
    }
    bool roundup;
    if (a_allzero || b_allzero) {
        while (c / 10 > a / 10) {
            a_allzero &= a % 10 == 0;
            b_allzero &= b_lastdigit == 0;
            b_lastdigit = (uint8_t)(b % 10);
            a /= 10;
            b /= 10;
            c /= 10;
            e10++;
        }
        if (a_allzero) {
            while (a % 10 == 0) {
                b_allzero &= b_lastdigit == 0;
                b_lastdigit = (uint8_t)(b % 10);
                a /= 10;
                b /= 10;
                c /= 10;
                e10++;
            }
            search->lower = a;
            search->last_digit = b_lastdigit;
        }
        if (b_allzero && b_lastdigit == 5 && b % 2 == 0) b_lastdigit = 4;
        roundup = (b == a && (!mf_iseven || !a_allzero)) || b_lastdigit >= 5;
    } else {
        roundup = b_lastdigit >= 5;
        if (c / 100 > a / 100) {
            roundup = b % 100 >= 50;
            a /= 100;
            b /= 100;
            c /= 100;
            e10 += 2;
        }
        while (c / 10 > a / 10) {
            roundup = b % 10 >= 5;
            a /= 10;
            b /= 10;
            c /= 10;
            e10++;
        }
        roundup = b == a || roundup;
    }
    search->exponent10 = e10;
    search->round_up = roundup;
    search->is_exact = b_allzero;
    return b + roundup;
}

// `reduce_shortest` of Julia for a `Float32`, which computes with 32 bits.
static uint32_t reduce_single(float f, DigitSearch *search) {
    uint32_t uf;
    memcpy(&uf, &f, sizeof uf);
    uint32_t m = uf & 0x7fffff, mf = ((uint32_t)1 << 23) | m;
    int64_t e = (int64_t)((uf >> 23) & 0xff), ef = e - 127 - 23, e10;
    if (!(ef > 0 || ef < -23 || (mf & (((uint32_t)1 << -ef) - 1)) != 0)) {
        uint32_t b = mf >> -ef;
        e10 = 0;
        while (b % 10 == 0) {
            b /= 10;
            e10++;
        }
        search->exponent10 = e10;
        return b;
    }
    if (e == 0) {
        ef = 1 - 127 - 23;
        mf = m;
    }
    int64_t e2 = ef - 2;
    bool mf_iseven = (mf & 1) == 0, u_shift_half = m == 0 && e > 1, a_allzero = false, b_allzero = false;
    uint32_t v = 4 * mf, w = v + 2, u = v - 2 + u_shift_half, a, b, c;
    uint8_t b_lastdigit = 0;
    if (e2 >= 0) {
        int64_t q = get_log10_of_power_of_two(e2);
        e10 = q;
        int64_t k = SINGLE_INVERSE_BITS + count_power_of_five_bits(q) - 1, i = -e2 + q + k;
        a = multiply_and_shift_single(u, single_inverses[q], i);
        b = multiply_and_shift_single(v, single_inverses[q], i);
        c = multiply_and_shift_single(w, single_inverses[q], i);
        if (q != 0 && ((int64_t)c - 1) / 10 <= (int64_t)(a / 10)) {
            int64_t l = SINGLE_INVERSE_BITS + count_power_of_five_bits(q - 1) - 1;
            b_lastdigit = (uint8_t)(multiply_and_shift_single(v, single_inverses[q - 1], -e2 + q - 1 + l) % 10);
        }
        if (q <= 9) {
            if (v % 5 == 0) b_allzero = is_multiple_of_power_of_five(v, q);
            else if (mf_iseven) a_allzero = is_multiple_of_power_of_five(u, q);
            else c -= is_multiple_of_power_of_five(w, q);
        }
    } else {
        int64_t q = get_log10_of_power_of_five(-e2);
        e10 = q + e2;
        int64_t i = -e2 - q, k = count_power_of_five_bits(i) - SINGLE_POWER_BITS, j = q - k;
        a = multiply_and_shift_single(u, single_powers[i], j);
        b = multiply_and_shift_single(v, single_powers[i], j);
        c = multiply_and_shift_single(w, single_powers[i], j);
        if (q != 0 && ((int64_t)c - 1) / 10 <= (int64_t)(a / 10)) {
            j = q - 1 - (count_power_of_five_bits(i + 1) - SINGLE_POWER_BITS);
            b_lastdigit = (uint8_t)(multiply_and_shift_single(v, single_powers[i + 1], j) % 10);
        }
        if (q <= 1) {
            b_allzero = true;
            if (mf_iseven) a_allzero = !u_shift_half;
            else c -= 1;
        } else if (q < 31) {
            b_allzero = is_multiple_of_power_of_two(v, q - 1);
        }
    }
    bool roundup;
    if (a_allzero || b_allzero) {
        while (c / 10 > a / 10) {
            a_allzero &= a % 10 == 0;
            b_allzero &= b_lastdigit == 0;
            b_lastdigit = (uint8_t)(b % 10);
            a /= 10;
            b /= 10;
            c /= 10;
            e10++;
        }
        if (a_allzero) {
            while (a % 10 == 0) {
                b_allzero &= b_lastdigit == 0;
                b_lastdigit = (uint8_t)(b % 10);
                a /= 10;
                b /= 10;
                c /= 10;
                e10++;
            }
            search->lower = a;
            search->last_digit = b_lastdigit;
        }
        if (b_allzero && b_lastdigit == 5 && b % 2 == 0) b_lastdigit = 4;
        roundup = (b == a && (!mf_iseven || !a_allzero)) || b_lastdigit >= 5;
    } else {
        roundup = b_lastdigit >= 5;
        if (c / 100 > a / 100) {
            roundup = b % 100 >= 50;
            a /= 100;
            b /= 100;
            c /= 100;
            e10 += 2;
        }
        while (c / 10 > a / 10) {
            roundup = b % 10 >= 5;
            a /= 10;
            b /= 10;
            c /= 10;
            e10++;
        }
        roundup = b == a || roundup;
    }
    search->exponent10 = e10;
    search->round_up = roundup;
    search->is_exact = b_allzero;
    return b + roundup;
}

// The digits of a float, and their exponent of ten.
typedef struct {
    uint64_t digits;
    int64_t exponent10;
} FloatDigits;

// The rest of `reduce_shortest` of Julia for a text with `:compact`: at most six of the shortest digits, rounded. The search comes by value, so that a text in full holds it
// in registers.
enum { LARGEST_SHORT_DIGITS = 999999 };
static RARE FloatDigits shorten_digits(uint64_t digits, DigitSearch search) {
    if (digits - search.round_up <= LARGEST_SHORT_DIGITS - (search.lower != 0)) return (FloatDigits){digits, search.exponent10};
    digits -= search.round_up;
    bool round_up = false, is_exact = search.is_exact;
    if (search.lower != 0) {
        uint64_t digit = search.last_digit;
        for (uint64_t lower = search.lower; lower % 10 == 0 || digits >= LARGEST_SHORT_DIGITS; lower /= 10) {
            is_exact &= digit == 0;
            digit = digits % 10;
            digits /= 10;
            search.exponent10++;
        }
        return (FloatDigits){digits + (is_exact && digits % 2 == 0 ? digit > 5 : digit >= 5), search.exponent10};
    }
    while (digits > LARGEST_SHORT_DIGITS) {
        uint64_t digit = digits % 10;
        digits /= 10;
        round_up = is_exact && digits % 2 == 0 ? digit > 5 : digit >= 5;
        is_exact &= digit == 0;
        search.exponent10++;
    }
    digits += round_up;
    for (; digits % 10 == 0; digits /= 10) search.exponent10++;
    return (FloatDigits){digits, search.exponent10};
}

// `mod(x, y)` of Julia for two floats: the rest has the sign of `y`.
static double compute_modulo(double x, double y) {
    double rest = compute_remainder(x, y);
    if (rest == 0) return copysign(rest, y);
    if ((rest > 0) != (y > 0)) return rest + y;
    return rest;
}

static size_t write_text(char *bytes, size_t place, const char *text) {
    size_t size = strlen(text);
    memcpy(bytes + place, text, size);
    return place + size;
}

// Write the text of a float, as `writeshortest` of Julia with `hash` and without a precision, and return its size. With `is_single`, `value`
// is a `Float32`. `is_typed` adds `f0` or `32` to a `Float32`, as `show` does where the type is not known. `exponent_mark` is `e`, or `f`
// for `show` of a `Float32`. `is_short` keeps at most six digits. The text has at most 32 bytes.
size_t write_float_text(char *bytes, double value, bool is_single, bool is_typed, char exponent_mark, bool is_short) {
    size_t place = 0;
    const char *type_end = is_typed && is_single ? "f0" : "";
    if (value == 0) {
        if (signbit(value)) bytes[place++] = '-';
        place = write_text(bytes, place, "0.0");
        return write_text(bytes, place, type_end);
    } else if (isnan(value)) {
        return write_text(bytes, write_text(bytes, place, "NaN"), is_typed && is_single ? "32" : "");
    } else if (isinf(value)) {
        if (signbit(value)) bytes[place++] = '-';
        return write_text(bytes, write_text(bytes, place, "Inf"), is_typed && is_single ? "32" : "");
    }
    pthread_once(&tables_once, make_tables);
    DigitSearch search = {.is_exact = true};
    uint64_t output = is_single ? reduce_single((float)value, &search) : reduce_double(value, &search);
    int64_t nexp = search.exponent10;
    if (is_short) {
        FloatDigits short_digits = shorten_digits(output, search);
        output = short_digits.digits;
        nexp = short_digits.exponent10;
    }
    if (signbit(value)) bytes[place++] = '-';
    // The digits stand behind the longest start, `-0.000`, until their place is known.
    char *digits = bytes + 8;
    int64_t olength = write_digits(digits, output);
    int64_t pt = nexp + olength;
    bool is_exponent_form = true;
    // `10^(pt - olength)` of Julia is a whole number, which a `Float64` holds exactly.
    double scale = 1;
    for (int64_t step = 0; step < pt - olength; step++) scale *= 10;
    if (-4 < pt && pt <= 6 && !(pt >= olength && fabs(compute_modulo(value + 0.05, scale) - 0.05) > 0.05)) {
        is_exponent_form = false;
        if (pt <= 0) {
            place = write_text(bytes, place, "0.");
            for (int64_t step = 0; step < -pt; step++) bytes[place++] = '0';
        }
    } else {
        place++;
    }
    memmove(bytes + place, digits, olength);
    if (!is_exponent_form) {
        if (pt <= 0) {
            place += olength;
        } else if (pt >= olength) {
            place += olength;
            for (int64_t step = 0; step < nexp; step++) bytes[place++] = '0';
            place = write_text(bytes, place, ".0");
        } else {
            int64_t point = olength + nexp;
            memmove(bytes + place + point + 1, bytes + place + point, olength - point);
            bytes[place + point] = '.';
            place += olength + 1;
        }
        return write_text(bytes, place, type_end);
    }
    bytes[place - 1] = bytes[place];
    bytes[place] = '.';
    place += olength;
    if (olength == 1) bytes[place++] = '0';
    bytes[place++] = exponent_mark;
    int64_t exponent = nexp + olength - 1;
    if (exponent < 0) {
        bytes[place++] = '-';
        exponent = -exponent;
    }
    if (exponent >= 100) bytes[place++] = (char)('0' + exponent / 100);
    if (exponent >= 10) bytes[place++] = (char)('0' + exponent / 10 % 10);
    bytes[place++] = (char)('0' + exponent % 10);
    return place;
}
