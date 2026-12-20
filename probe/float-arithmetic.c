// Do the `fma` and the remainder of runtime/FloatArithmetic.c give the bits of the processor and of the C library?
//
// The program compares them with the instruction `fma` of the processor and with `fmod` for random floats: any bits, subnormal ones, large
// ones, sums near zero, and whole numbers whose exact sum has 54 to 57 bits, so that one rounding and two roundings differ. Then it compares
// each combination of some floats at the edges. Two `NaN`s are equal.
//
// Run: cc -std=c11 -D_GNU_SOURCE -O2 -ffp-contract=off -mfma -I runtime probe/float-arithmetic.c -o float-arithmetic -lm
//      ./float-arithmetic [<rounds, 10000000>]
#include "FloatArithmetic.c"
#include <stdio.h>
#include <stdlib.h>

static uint64_t state = 88172645463325252ULL;

static uint64_t make_random(void) {
    state ^= state << 13;
    state ^= state >> 7;
    state ^= state << 17;
    return state;
}

static double from_bits(uint64_t bits) {
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

static uint64_t to_bits(double value) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof bits);
    return bits;
}

static double make_float(void) {
    uint64_t kind = make_random() % 8, bits = make_random(), sign_and_fraction = bits & 0x800FFFFFFFFFFFFFULL;
    if (kind == 0) return from_bits(bits);
    if (kind == 1) return from_bits(sign_and_fraction);
    if (kind == 2) return from_bits(sign_and_fraction | (uint64_t)(1023 + (int)(make_random() % 64) - 32) << 52);
    if (kind == 3) return from_bits(sign_and_fraction | (make_random() % 60 + 1) << 52);
    if (kind == 4) return from_bits(sign_and_fraction | (2046 - make_random() % 60) << 52);
    if (kind == 5) return (double)(int64_t)(make_random() % 2001) - 1000;
    if (kind == 6) return from_bits((bits & 0x8000000000000000ULL) | 0x3FF0000000000000ULL | (make_random() & 15));
    return from_bits(sign_and_fraction | (1 + make_random() % 2046) << 52);
}

static bool is_same(double value, double other) {
    return (isnan(value) && isnan(other)) || to_bits(value) == to_bits(other);
}

static long sum_faults = 0, rest_faults = 0;

static void compare_sum(double x, double y, double z) {
    double expected = __builtin_fma(x, y, z), result = compute_fused_sum(x, y, z);
    if (!is_same(expected, result) && sum_faults++ < 10) printf("fma(%a, %a, %a): processor %a, here %a\n", x, y, z, expected, result);
}

static void compare_rest(double x, double y) {
    double expected = fmod(x, y), result = compute_remainder(x, y);
    if (!is_same(expected, result) && rest_faults++ < 10) printf("fmod(%a, %a): C library %a, here %a\n", x, y, expected, result);
}

int main(int count, char **arguments) {
    long rounds = count > 1 ? atol(arguments[1]) : 10000000, other_roundings = 0;
    for (long round = 0; round < rounds; round++) {
        double x = make_float(), y = make_float(), z = make_float();
        uint64_t mode = make_random() % 4;
        if (mode == 0) z = -(x * y);
        if (mode == 1) z = from_bits(to_bits(-(x * y)) + make_random() % 5 - 2);
        if (mode == 2) z = ldexp(z, -(int)(make_random() % 200));
        compare_sum(x, y, z);
        double a = make_float(), b = make_float();
        if (make_random() % 3 == 0) b = ldexp(b, (int)(make_random() % 2000) - 1000);
        compare_rest(a, b);
        // Whole numbers of 27 and 28 bits give an exact product of 54 to 56 bits, so the rounding often has a tie.
        x = (double)((1LL << 26) + (int64_t)(make_random() % (3ULL << 26)));
        y = (double)((1LL << 26) + (int64_t)(make_random() % (3ULL << 26)));
        z = (double)((int64_t)(make_random() % (1ULL << 31)) - (1LL << 30));
        int scale = (int)(make_random() % 2200) - 1100;
        x = ldexp(make_random() & 1 ? -x : x, scale);
        z = ldexp(z, scale);
        if (to_bits(__builtin_fma(x, y, z)) != to_bits(x * y + z)) other_roundings++;
        compare_sum(x, y, z);
    }
    double edges[] = {0.0, -0.0, 1.0, -1.0, 0x1p-1074, -0x1p-1074, 0x1p-1022, 0x1.fffffffffffffp1023, -0x1.fffffffffffffp1023, INFINITY,
                      -INFINITY, NAN, 0x1p-537, 0x1p512, 3.0, 0x1.0000000000001p0, 0x1.fffffffffffffp-1, 0x1p-1060};
    int size = sizeof edges / sizeof edges[0];
    for (int i = 0; i < size; i++)
        for (int j = 0; j < size; j++) {
            compare_rest(edges[i], edges[j]);
            for (int k = 0; k < size; k++) compare_sum(edges[i], edges[j], edges[k]);
        }
    printf("%ld rounds: %ld sums different, %ld rests different; %ld sums where one rounding differs from two\n", rounds, sum_faults,
           rest_faults, other_roundings);
    return sum_faults + rest_faults != 0;
}
