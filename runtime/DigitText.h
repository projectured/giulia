// The decimal digits of a whole number, for the text of a number and for the digits of a float.
#include <stdint.h>
#include <string.h>

static void write_pair(char *bytes, uint32_t pair) {
    static const char pairs[] = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869"
                                "707172737475767778798081828384858687888990919293949596979899";
    memcpy(bytes, pairs + 2 * pair, 2);
}

// Writes a number with decimal digits and returns their count. Each step takes eight digits, and the processor computes the four pairs of a step side by side.
static int64_t write_digits(char *bytes, uint64_t value) {
    static const uint64_t powers[20] = {1, 10, 100, 1000, 10000, 100000, 1000000, 10000000, 100000000, 1000000000, 10000000000, 100000000000, 1000000000000,
        10000000000000, 100000000000000, 1000000000000000, 10000000000000000, 100000000000000000, 1000000000000000000, 10000000000000000000u};
    // 1233 / 4096 is a little more than the logarithm of 2 for the base 10. So this is the number of digits, or one less.
    int64_t count = ((64 - __builtin_clzll(value | 1)) * 1233) >> 12;
    count += (value | 1) >= powers[count];
    char *end = bytes + count;
    while (value >= 100000000) {
        uint32_t part = (uint32_t)(value % 100000000), high = part / 10000, low = part % 10000;
        value /= 100000000;
        end -= 8;
        write_pair(end, high / 100);
        write_pair(end + 2, high % 100);
        write_pair(end + 4, low / 100);
        write_pair(end + 6, low % 100);
    }
    uint32_t rest = (uint32_t)value;
    for (; rest >= 100; rest /= 100) write_pair(end -= 2, rest % 100);
    if (rest >= 10) {
        write_pair(end - 2, rest);
    } else {
        end[-1] = (char)('0' + rest);
    }
    return count;
}
