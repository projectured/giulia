// The hash BLAKE2b with 256 bits, as RFC 7693 describes it. A person can check a hash with the command `b2sum -l 256`.
//
// In plain C it needs a quarter of the time of SHA-256: 7 ms for 100 files of 100 KB with the reads, and not 25 ms.

#include "File.h"
#include <stdio.h>
#include <string.h>

enum { BLOCK_SIZE = 128 };

static uint64_t turn_right(uint64_t word, int count) { return word >> count | word << (64 - count); }

// The C compiler gets each place as a constant, because it copies these two functions into each round. With loops, a hash takes three times as long.
#define IN_PLACE static inline __attribute__((always_inline))

IN_PLACE void mix(uint64_t *state, int a, int b, int c, int d, uint64_t first, uint64_t second) {
    state[a] += state[b] + first;
    state[d] = turn_right(state[d] ^ state[a], 32);
    state[c] += state[d];
    state[b] = turn_right(state[b] ^ state[c], 24);
    state[a] += state[b] + second;
    state[d] = turn_right(state[d] ^ state[a], 16);
    state[c] += state[d];
    state[b] = turn_right(state[b] ^ state[c], 63);
}

static const uint8_t ORDER[10][16] = {
    {0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15}, {14, 10, 4, 8, 9, 15, 13, 6, 1, 12, 0, 2, 11, 7, 5, 3},
    {11, 8, 12, 0, 5, 2, 15, 13, 10, 14, 3, 6, 7, 1, 9, 4}, {7, 9, 3, 1, 13, 12, 11, 14, 2, 6, 5, 10, 4, 0, 15, 8},
    {9, 0, 5, 7, 2, 4, 10, 15, 14, 1, 11, 12, 6, 8, 3, 13}, {2, 12, 6, 10, 0, 11, 8, 3, 4, 13, 7, 5, 15, 14, 1, 9},
    {12, 5, 1, 15, 14, 13, 4, 10, 0, 7, 6, 3, 9, 2, 8, 11}, {13, 11, 7, 14, 12, 1, 3, 9, 5, 0, 15, 4, 8, 6, 2, 10},
    {6, 15, 14, 9, 11, 3, 0, 8, 12, 2, 13, 7, 1, 4, 10, 5}, {10, 2, 8, 4, 7, 6, 1, 5, 15, 11, 9, 14, 3, 12, 13, 0}};

IN_PLACE void mix_round(uint64_t *state, const uint64_t *words, const uint8_t *order) {
    mix(state, 0, 4, 8, 12, words[order[0]], words[order[1]]);
    mix(state, 1, 5, 9, 13, words[order[2]], words[order[3]]);
    mix(state, 2, 6, 10, 14, words[order[4]], words[order[5]]);
    mix(state, 3, 7, 11, 15, words[order[6]], words[order[7]]);
    mix(state, 0, 5, 10, 15, words[order[8]], words[order[9]]);
    mix(state, 1, 6, 11, 12, words[order[10]], words[order[11]]);
    mix(state, 2, 7, 8, 13, words[order[12]], words[order[13]]);
    mix(state, 3, 4, 9, 14, words[order[14]], words[order[15]]);
}

static const uint64_t START[8] = {0x6a09e667f3bcc908, 0xbb67ae8584caa73b, 0x3c6ef372fe94f82b, 0xa54ff53a5f1d36f1,
                                  0x510e527fade682d1, 0x9b05688c2b3e6c1f, 0x1f83d9abfb41bd6b, 0x5be0cd19137e2179};

// Takes up to 128 bytes into the hash. `total` is the number of the bytes until the end of these ones.
static void hash_block(uint64_t *hash, const char *bytes, int64_t count, uint64_t total, bool is_last) {
    uint64_t words[BLOCK_SIZE / 8] = {0}, state[16];
    memcpy(words, bytes, count);
    memcpy(state, hash, sizeof START);
    memcpy(state + 8, START, sizeof START);
    state[12] ^= total;
    if (is_last) state[14] = ~state[14];
    mix_round(state, words, ORDER[0]);
    mix_round(state, words, ORDER[1]);
    mix_round(state, words, ORDER[2]);
    mix_round(state, words, ORDER[3]);
    mix_round(state, words, ORDER[4]);
    mix_round(state, words, ORDER[5]);
    mix_round(state, words, ORDER[6]);
    mix_round(state, words, ORDER[7]);
    mix_round(state, words, ORDER[8]);
    mix_round(state, words, ORDER[9]);
    mix_round(state, words, ORDER[0]);
    mix_round(state, words, ORDER[1]);
    for (int index = 0; index < 8; index++) hash[index] ^= state[index] ^ state[index + 8];
}

void write_hash(const char *bytes, int64_t count, char digits[HASH_DIGITS + 1]) {
    uint64_t hash[8];
    memcpy(hash, START, sizeof START);
    hash[0] ^= 0x01010000 ^ HASH_DIGITS / 2;        // no key, and the size of the hash in bytes
    int64_t place = 0;
    for (; count - place > BLOCK_SIZE; place += BLOCK_SIZE) hash_block(hash, bytes + place, BLOCK_SIZE, place + BLOCK_SIZE, false);
    hash_block(hash, bytes + place, count - place, count, true);
    for (int index = 0; index < HASH_DIGITS / 16; index++) sprintf(digits + 16 * index, "%016llx", (unsigned long long)__builtin_bswap64(hash[index]));
}
