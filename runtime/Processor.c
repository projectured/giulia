// The instruction sets of the processor. `giulia build` makes code for the processor of the machine, and writes into the file which instruction sets this
// processor has. An executable compares them with those of its own processor before it runs code, because an instruction that a processor does not have ends
// the process without a reason.

#include "Runtime.h"
#include <cpuid.h>
#include <stdio.h>
#include <string.h>

enum Register { EAX, EBX, ECX, EDX };

// The registers that the system must save for an instruction set, as bits of the register `XCR0`.
enum SavedState { NOTHING_SAVED = 0, AVX_SAVED = 0x06, AVX512_SAVED = 0xe6, APX_SAVED = 0x80000 };

// An instruction set with its name in LLVM, and the place where `cpuid` shows it.
typedef struct {
    char name[20];
    uint32_t leaf;
    uint8_t part, place, bit;
    uint32_t saved;
} InstructionSet;

// Each instruction set that LLVM uses in the code of a program without a word of the program. The place in this list is the bit of the set in the word that an
// executable holds. The sets of one leaf and part stand together.
static const InstructionSet instruction_sets[] = {
    {"sse3", 1, 0, ECX, 0, NOTHING_SAVED},
    {"pclmul", 1, 0, ECX, 1, NOTHING_SAVED},
    {"ssse3", 1, 0, ECX, 9, NOTHING_SAVED},
    {"fma", 1, 0, ECX, 12, AVX_SAVED},
    {"cx16", 1, 0, ECX, 13, NOTHING_SAVED},
    {"sse4.1", 1, 0, ECX, 19, NOTHING_SAVED},
    {"sse4.2", 1, 0, ECX, 20, NOTHING_SAVED},
    {"movbe", 1, 0, ECX, 22, NOTHING_SAVED},
    {"popcnt", 1, 0, ECX, 23, NOTHING_SAVED},
    {"aes", 1, 0, ECX, 25, NOTHING_SAVED},
    {"avx", 1, 0, ECX, 28, AVX_SAVED},
    {"f16c", 1, 0, ECX, 29, AVX_SAVED},
    {"bmi", 7, 0, EBX, 3, NOTHING_SAVED},
    {"avx2", 7, 0, EBX, 5, AVX_SAVED},
    {"bmi2", 7, 0, EBX, 8, NOTHING_SAVED},
    {"avx512f", 7, 0, EBX, 16, AVX512_SAVED},
    {"avx512dq", 7, 0, EBX, 17, AVX512_SAVED},
    {"adx", 7, 0, EBX, 19, NOTHING_SAVED},
    {"avx512ifma", 7, 0, EBX, 21, AVX512_SAVED},
    {"avx512cd", 7, 0, EBX, 28, AVX512_SAVED},
    {"sha", 7, 0, EBX, 29, NOTHING_SAVED},
    {"avx512bw", 7, 0, EBX, 30, AVX512_SAVED},
    {"avx512vl", 7, 0, EBX, 31, AVX512_SAVED},
    {"avx512vbmi", 7, 0, ECX, 1, AVX512_SAVED},
    {"avx512vbmi2", 7, 0, ECX, 6, AVX512_SAVED},
    {"gfni", 7, 0, ECX, 8, NOTHING_SAVED},
    {"vaes", 7, 0, ECX, 9, AVX_SAVED},
    {"vpclmulqdq", 7, 0, ECX, 10, AVX_SAVED},
    {"avx512vnni", 7, 0, ECX, 11, AVX512_SAVED},
    {"avx512bitalg", 7, 0, ECX, 12, AVX512_SAVED},
    {"avx512vpopcntdq", 7, 0, ECX, 14, AVX512_SAVED},
    {"avx512vp2intersect", 7, 0, EDX, 8, AVX512_SAVED},
    {"avx512fp16", 7, 0, EDX, 23, AVX512_SAVED},
    {"avxvnni", 7, 1, EAX, 4, AVX_SAVED},
    {"avx512bf16", 7, 1, EAX, 5, AVX512_SAVED},
    {"cmpccxadd", 7, 1, EAX, 7, NOTHING_SAVED},
    {"avxifma", 7, 1, EAX, 23, AVX_SAVED},
    {"avxvnniint8", 7, 1, EDX, 4, AVX_SAVED},
    {"avxneconvert", 7, 1, EDX, 5, AVX_SAVED},
    {"avxvnniint16", 7, 1, EDX, 10, AVX_SAVED},
    {"egpr", 7, 1, EDX, 21, APX_SAVED},
    {"sahf", 0x80000001, 0, ECX, 0, NOTHING_SAVED},
    {"lzcnt", 0x80000001, 0, ECX, 5, NOTHING_SAVED},
    {"sse4a", 0x80000001, 0, ECX, 6, NOTHING_SAVED},
    {"xop", 0x80000001, 0, ECX, 11, AVX_SAVED},
    {"fma4", 0x80000001, 0, ECX, 16, AVX_SAVED},
    {"tbm", 0x80000001, 0, ECX, 21, NOTHING_SAVED},
    {"avx10.2", 0x24, 0, EBX, 1, AVX512_SAVED},             // the version of AVX10 is a number at this place, and the versions 2 and 3 have this bit
};
enum { SET_COUNT = sizeof instruction_sets / sizeof *instruction_sets };
_Static_assert(SET_COUNT <= 63, "the word of an executable has a bit for each instruction set");

// The registers that the system saves, or 0 on a processor without this question.
static uint64_t read_saved_state(void) {
    uint32_t registers[4];
    __cpuid(1, registers[EAX], registers[EBX], registers[ECX], registers[EDX]);
    if (!(registers[ECX] & bit_OSXSAVE)) return 0;
    uint32_t low, high;
    __asm__("xgetbv" : "=a"(low), "=d"(high) : "c"(0));
    return (uint64_t)high << 32 | low;
}

// Puts the answer of the processor for a part of a leaf into `registers`, or zeros when it does not have this part.
static void ask_processor(uint32_t leaf, uint32_t part, uint32_t *registers) {
    memset(registers, 0, 4 * sizeof *registers);
    if (__get_cpuid_max(leaf & 0x80000000, NULL) < leaf) return;
    __cpuid_count(leaf, part, registers[EAX], registers[EBX], registers[ECX], registers[EDX]);
}

// The instruction sets of this processor, a bit for each one. In a virtual machine, `cpuid` needs more than a microsecond, so neighbors in the table with
// one leaf and one part use the same answer.
int64_t read_instruction_sets(void) {
    uint64_t saved = read_saved_state();
    uint32_t leaf = 0, part = 0, registers[4], part_count = 0;
    int64_t found = 0;
    for (int index = 0; index < SET_COUNT; index++) {
        const InstructionSet *set = &instruction_sets[index];
        if (set->leaf != leaf || set->part != part) {
            leaf = set->leaf, part = set->part;
            // The first part of the leaf 7 says how many parts follow. Its sets stand before those of the next part.
            if (part > 0 && part > part_count) memset(registers, 0, sizeof registers);
            else ask_processor(leaf, part, registers);
            if (part == 0) part_count = registers[EAX];
        }
        if ((registers[set->place] >> set->bit & 1) && (saved & set->saved) == set->saved) found |= (int64_t)1 << index;
    }
    return found;
}

// Writes the names of some instruction sets with a `, ` between them, and gives the size of the text.
int write_instruction_sets(int64_t sets, char *text, size_t room) {
    size_t size = 0;
    text[0] = 0;
    for (int index = 0; index < SET_COUNT; index++) {
        const char *name = instruction_sets[index].name;
        if (!(sets >> index & 1) || size + strlen(name) + 3 > room) continue;
        size += snprintf(text + size, room - size, "%s%s", size ? ", " : "", name);
    }
    return (int)size;
}
