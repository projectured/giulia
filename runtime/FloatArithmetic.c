// The arithmetic of floats that the run process needs and that the C library would give: `fma`, the remainder of a division, and the power
// of a number with a whole exponent. The executable of `giulia build` loads only `libc`, so these functions do not come from `libm`. `fma`
// and the remainder are exact, so they give the bits of the processor. The power is `^(x::Float64, n::Integer)`, `^(x::Float32,
// n::Integer)` and `power_by_squaring` of Julia 1.14 in `base/special/pow.jl` and `base/intfuncs.jl` (MIT licence). A `muladd` of Julia is a
// multiplication and then an addition here, as stock Julia computes it. The exponent of a float is from -4,096 to 24,576, where Julia uses
// the squaring.
#include "Runtime.h"
#include <math.h>
#include <string.h>

static int count_leading_zeros(unsigned __int128 value) {
    uint64_t high = (uint64_t)(value >> 64);
    return high != 0 ? __builtin_clzll(high) : 64 + __builtin_clzll((uint64_t)value);
}

// The parts of a finite float that is not zero: its size is `*mantissa * 2^*exponent`, with `*mantissa` from 2^52 to 2^53 - 1.
static void read_float_parts(double value, uint64_t *mantissa, int64_t *exponent) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof bits);
    int64_t biased = (int64_t)((bits >> 52) & 2047);
    uint64_t fraction = bits & ((1ULL << 52) - 1);
    if (biased == 0) {
        int shift = __builtin_clzll(fraction) - 11;
        *mantissa = fraction << shift;
        *exponent = -1074 - shift;
    } else {
        *mantissa = fraction | (1ULL << 52);
        *exponent = biased - 1075;
    }
}

// The float that is nearest to `mantissa * 2^exponent`, negative with `is_negative`. A tie goes to the even mantissa, as on the processor. A
// mantissa of 0 gives a zero.
static double make_rounded_float(bool is_negative, unsigned __int128 mantissa, int64_t exponent) {
    uint64_t bits = is_negative ? 1ULL << 63 : 0;
    if (mantissa != 0) {
        int64_t shift = 127 - count_leading_zeros(mantissa) - 52;
        if (exponent + shift < -1074) shift = -1074 - exponent;
        uint64_t result;
        if (shift <= 0) {
            result = (uint64_t)(mantissa << -shift);
        } else if (shift >= 128) {
            result = shift == 128 && mantissa > (unsigned __int128)1 << 127;
        } else {
            unsigned __int128 rest = mantissa & (((unsigned __int128)1 << shift) - 1), half = (unsigned __int128)1 << (shift - 1);
            result = (uint64_t)(mantissa >> shift);
            if (rest > half || (rest == half && (result & 1) != 0)) result++;
        }
        exponent += shift;
        if (result >> 53 != 0) {
            result >>= 1;
            exponent++;
        }
        if (result < 1ULL << 52) {
            bits |= result;
        } else if (exponent + 1075 >= 2047) {
            bits |= 2047ULL << 52;
        } else {
            bits |= (uint64_t)(exponent + 1075) << 52 | (result - (1ULL << 52));
        }
    }
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

// `value >> count`, where bit 0 is 1 if a bit that goes away is 1. The rounding of a sum then sees whether a rest is there.
static unsigned __int128 shift_right_with_rest(unsigned __int128 value, int64_t count) {
    if (count == 0) return value;
    if (count >= 128) return value != 0;
    return value >> count | ((value & (((unsigned __int128)1 << count) - 1)) != 0);
}

// `fma(x, y, z)`: `x * y + z` with one rounding, as the processor computes it.
static double compute_fused_sum(double x, double y, double z) {
    if (isnan(x) || isnan(y) || isnan(z) || isinf(x) || isinf(y)) return x * y + z;
    if (isinf(z)) return z;
    if (x == 0 || y == 0) return x * y + z;
    if (z == 0) return x * y;
    uint64_t x_mantissa, y_mantissa, z_mantissa;
    int64_t x_exponent, y_exponent, z_exponent;
    read_float_parts(x, &x_mantissa, &x_exponent);
    read_float_parts(y, &y_mantissa, &y_exponent);
    read_float_parts(z, &z_mantissa, &z_exponent);
    // Both terms get their top bit at bit 125, so that their sum fits, and at least 72 bits below the 53 bits of the result decide the rounding.
    unsigned __int128 product = (unsigned __int128)x_mantissa * y_mantissa, addend = (unsigned __int128)z_mantissa << 73;
    int shift = 125 - (127 - count_leading_zeros(product));
    product <<= shift;
    int64_t product_exponent = x_exponent + y_exponent - shift, exponent = z_exponent - 73;
    if (product_exponent >= exponent) {
        addend = shift_right_with_rest(addend, product_exponent - exponent);
        exponent = product_exponent;
    } else {
        product = shift_right_with_rest(product, exponent - product_exponent);
    }
    bool is_product_negative = signbit(x) != signbit(y), is_addend_negative = signbit(z);
    if (is_product_negative == is_addend_negative) return make_rounded_float(is_product_negative, product + addend, exponent);
    if (product == addend) return 0.0;
    if (product > addend) return make_rounded_float(is_product_negative, product - addend, exponent);
    return make_rounded_float(is_addend_negative, addend - product, exponent);
}

double compute_remainder(double x, double y) {
    if (isnan(x) || isnan(y) || isinf(x) || y == 0) return NAN;
    if (isinf(y) || x == 0) return x;
    uint64_t x_mantissa, y_mantissa;
    int64_t x_exponent, y_exponent;
    read_float_parts(x, &x_mantissa, &x_exponent);
    read_float_parts(y, &y_mantissa, &y_exponent);
    if (x_exponent < y_exponent || (x_exponent == y_exponent && x_mantissa < y_mantissa)) return x;
    // The rest of `x_mantissa * 2^(x_exponent - y_exponent)` divided by `y_mantissa`, 11 bits at a time, so that each step fits into 64 bits.
    uint64_t rest = x_mantissa % y_mantissa;
    for (int64_t count = x_exponent - y_exponent; count > 0 && rest != 0;) {
        int step = count < 11 ? (int)count : 11;
        rest = (rest << step) % y_mantissa;
        count -= step;
    }
    return make_rounded_float(signbit(x), rest, y_exponent);
}

// `two_mul` of Julia: the product and its error, which together are the exact product.
static double multiply_exactly(double x, double y, double *error) {
    double product = x * y;
    *error = compute_fused_sum(x, y, -product);
    return product;
}

// `pow_body(x::Float64, n::Integer)` of Julia: the squaring that keeps the error of each product.
static double compute_compensated_power(double x, int64_t n) {
    double y = 1.0, x_error = 0.0, y_error = 0.0;
    if (n == 3) return x * x * x;
    if (n < 0) {
        double inverse = 1.0 / x;
        if (n == -2) return inverse * inverse;
        if (isfinite(x)) x_error = -compute_fused_sum(x, inverse, -1.0) * inverse;
        x = inverse;
        n = -n;
    }
    while (n > 1) {
        if ((n & 1) > 0) {
            double error = y * x_error + x * y_error;
            y = multiply_exactly(x, y, &y_error);
            y_error += error;
        }
        double error = x * 2 * x_error;
        x = multiply_exactly(x, x, &x_error);
        x_error += error;
        n >>= 1;
    }
    double error = y * x_error + x * y_error;
    return isfinite(x) && isfinite(error) && error != 0 ? x * y + error : x * y;
}

// `power_by_squaring(x, p)` of Julia for a float and an exponent from 1 on.
static double compute_squared_power(double x, int64_t p) {
    if (p == 1) return x;
    if (p == 2) return x * x;
    int t = __builtin_ctzll((uint64_t)p) + 1;
    p >>= t;
    while (--t > 0) x = x * x;
    double y = x;
    while (p > 0) {
        t = __builtin_ctzll((uint64_t)p) + 1;
        p >>= t;
        while (--t >= 0) x = x * x;
        y = y * x;
    }
    return y;
}

// `x ^ n` of Julia. The square has no part for its error, and `x ^ 2.0` in library/library/power.gl has it.
double compute_float_power(double x, int64_t n) {
    if (n == 0) return 1.0;
    if (n == 1) return x;
    if (n == 2) return x * x;
    return compute_compensated_power(x, n);
}

float compute_single_power(float x, int64_t n) {
    if (n == 0) return 1.0f;
    if (n == -2) {
        float inverse = 1.0f / x;
        return inverse * inverse;
    }
    if (n == 3) return x * x * x;
    if (n < 0) return (float)compute_squared_power(1.0 / (double)x, -n);
    return (float)compute_squared_power((double)x, n);
}

// `power_by_squaring(x, p)` of Julia for a whole number and an exponent from 0 on. The bits above those of the type go away, as in Julia.
int64_t compute_whole_power(int64_t x, int64_t p) {
    uint64_t base = (uint64_t)x, result = 1;
    for (uint64_t rest = (uint64_t)p; rest > 0; rest >>= 1) {
        if (rest & 1) result *= base;
        base *= base;
    }
    return (int64_t)result;
}
