// The work of `Hanoi.gl` in C, with `printf`. Its output has a buffer of 64 kB, as an executable of Giulia has, so a comparison of the two shows the code and
// not the size of the buffer: the buffer of the C library alone has 4 kB for a file. `test/MeasurePrograms.jl` builds it.
//
//   cc -O2 -march=native -o hanoi measure/Hanoi.c
//   hanoi <count of the rounds>

#include <stdio.h>
#include <stdlib.h>

static char output_buffer[64 << 10];

static long print_steps(long count, const char *from, const char *to, const char *other) {
    if (count == 0) return 0;
    long before = print_steps(count - 1, from, other, to);
    printf("Move disk %ld from %s to %s\n", count, from, to);
    return before + 1 + print_steps(count - 1, other, to, from);
}

int main(int argument_count, char **arguments) {
    setvbuf(stdout, output_buffer, _IOFBF, sizeof output_buffer);
    long rounds = argument_count > 1 ? atol(arguments[1]) : 1, total = 0;
    for (long round = 0; round < rounds; round++) total += print_steps(12, "A", "C", "B");
    printf("%ld\n", total);
}
