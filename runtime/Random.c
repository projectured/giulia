// The random numbers of a program: the generator xoshiro256++ with the seeds, the ranges and the tasks of Julia 1.14, so that the same seed gives the same
// numbers. The rules are those of `stdlib/Random/src/Xoshiro.jl`, `XoshiroSimd.jl`, `generation.jl` and `RNGs.jl`, and of `jl_rng_split` in `src/task.c`
// (MIT licence, see `THIRD-PARTY.md`).
//
// Each task has a state of its own, which comes from the state of the task that makes it. So the numbers of a task do not depend on the order of the tasks.

#include "Runtime.h"
#include <string.h>
#include <sys/syscall.h>
#include <unistd.h>

typedef unsigned __int128 uint128;

static uint64_t turn_left(uint64_t word, int count) { return word << count | word >> (64 - count); }

// ------------------------------------------------------------------------------------------------------------------------------ the numbers

// Any number of 64 bits.
static uint64_t draw_word(uint64_t *words) {
    uint64_t word = turn_left(words[0] + words[3], 23) + words[0], moved = words[1] << 17;
    words[2] ^= words[0];
    words[3] ^= words[1];
    words[1] ^= words[2];
    words[0] ^= words[3];
    words[2] ^= moved;
    words[3] = turn_left(words[3], 45);
    return word;
}

// A number from 0 to `count` - 1, or any number of 64 bits for the count 0. The high half of a product is such a number. A few products must go away,
// because 2^64 is no multiple of `count`.
uint64_t draw_below(RandomState *state, uint64_t count) {
    uint64_t word = draw_word(state->words);
    if (count == 0) return word;
    uint128 product = (uint128)word * count;
    if ((uint64_t)product < count) {
        uint64_t least = -count % count;
        while ((uint64_t)product < least) product = (uint128)draw_word(state->words) * count;
    }
    return (uint64_t)(product >> 64);
}

// A float from 0 to below 1. The code of `rand()` in `compiler/Random.gl` does the same with a number of 64 bits.
static double make_float(uint64_t word) { return (double)(word >> 11) * 0x1p-53; }

// Writes `count` floats. As in Julia, 8 generators in turn give each whole group of 8, and the generator of the task gives the rest.
void draw_floats(RandomState *state, double *floats, int64_t count) {
    enum { LANE_COUNT = 8 };
    static const uint64_t factors[4] = {0x02011ce34bce797f, 0x5a94851fb48a6e05, 0x3688cf5d48899fa7, 0x867b4bb4c42e5661};
    int64_t index = 0;
    if (count >= LANE_COUNT) {
        uint64_t lanes[LANE_COUNT][4];
        for (int word = 0; word < 4; word++)
            for (int lane = 0; lane < LANE_COUNT; lane++) lanes[lane][word] = factors[word] * draw_word(state->words);
        for (; index + LANE_COUNT <= count; index += LANE_COUNT)
            for (int lane = 0; lane < LANE_COUNT; lane++) floats[index + lane] = make_float(draw_word(lanes[lane]));
    }
    for (; index < count; index++) floats[index] = make_float(draw_word(state->words));
}

// ------------------------------------------------------------------------------------------------------------------------------ the states

// The state of a new task. The state of its maker gives the same numbers as before, and the next new task gets another state.
void split_random_state(RandomState *made, RandomState *maker) {
    static const uint64_t changes[4] = {0x214c146c88e47cb7, 0xa66d8cc21285aafa, 0x68c7ef2d7b1a54d4, 0xb053a7d7aa238c61};
    static const uint64_t factors[4] = {0xaef17502108ef2d9, 0xf34026eeb86766af, 0x38fd70ad58dd9fbb, 0x6677f9b93ab0c04d};
    uint64_t split = maker->split;
    maker->split = made->split = split * 0xd1342543de82ef95 + 1;
    for (int index = 0; index < 4; index++) {
        uint64_t word = maker->words[index];
        word += (split ^ changes[index]) * (2 * word + 1);
        word ^= word >> ((word >> 59) + 5);
        word *= factors[index];
        made->words[index] = word ^ word >> 43;
    }
}

static void set_random_words(RandomState *state, const uint64_t *words) {
    memcpy(state->words, words, sizeof state->words);
    state->split = words[0] + 3 * words[1] + 5 * words[2] + 7 * words[3];
}

// The state with numbers of the system. `getrandom` of the C library can block all signals for a moment, and then a process that stops after each
// instruction ends. So this calls the system itself.
void start_random_state(RandomState *state) {
    uint64_t words[4];
    if (syscall(SYS_getrandom, words, sizeof words, 0) != sizeof words) fail("the system gave no random numbers");
    set_random_words(state, words);
}

static uint32_t turn_right(uint32_t word, int count) { return word >> count | word << (32 - count); }

// The hash SHA-256 of one block of 64 bytes, as the standard FIPS 180-4 describes it.
static void hash_block(const uint8_t *block, uint32_t *hash) {
    static const uint32_t constants[64] = {
        0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74,
        0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da, 0x983e5152, 0xa831c66d,
        0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e,
        0x92722c85, 0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070, 0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
        0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2};
    static const uint32_t start[8] = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19};
    uint32_t words[64], parts[8];
    for (int index = 0; index < 16; index++)
        words[index] = (uint32_t)block[4 * index] << 24 | block[4 * index + 1] << 16 | block[4 * index + 2] << 8 | block[4 * index + 3];
    for (int index = 16; index < 64; index++) {
        uint32_t early = words[index - 15], late = words[index - 2];
        words[index] = words[index - 16] + words[index - 7] + (turn_right(early, 7) ^ turn_right(early, 18) ^ early >> 3) +
                       (turn_right(late, 17) ^ turn_right(late, 19) ^ late >> 10);
    }
    memcpy(parts, start, sizeof parts);
    for (int index = 0; index < 64; index++) {
        uint32_t first = parts[0], fifth = parts[4];
        uint32_t next = parts[7] + (turn_right(fifth, 6) ^ turn_right(fifth, 11) ^ turn_right(fifth, 25)) + ((fifth & parts[5]) ^ (~fifth & parts[6])) +
                        constants[index] + words[index];
        uint32_t other = (turn_right(first, 2) ^ turn_right(first, 13) ^ turn_right(first, 22)) + ((first & parts[1]) ^ (first & parts[2]) ^ (parts[1] & parts[2]));
        memmove(parts + 1, parts, 7 * sizeof *parts);
        parts[4] += next;
        parts[0] = next + other;
    }
    for (int index = 0; index < 8; index++) hash[index] = start[index] + parts[index];
}

// `Random.seed!(seed)`. The state is the hash of the bytes of the seed: 4 or 8 bytes for its size, and one byte more for a negative number.
void seed_random_state(RandomState *state, int64_t seed) {
    uint8_t block[64] = {0};
    uint64_t size = (uint64_t)(seed < 0 ? ~seed : seed);
    int count = size >> 32 ? 8 : 4;
    memcpy(block, &size, count);
    if (seed < 0) block[count++] = 1;
    block[count] = 0x80;                // the end of the bytes, and their number in bits as the last byte
    block[63] = (uint8_t)(8 * count);
    uint32_t hash[8];
    hash_block(block, hash);
    uint64_t words[4];
    for (int index = 0; index < 4; index++) words[index] = __builtin_bswap32(hash[2 * index]) | (uint64_t)__builtin_bswap32(hash[2 * index + 1]) << 32;
    set_random_words(state, words);
}
