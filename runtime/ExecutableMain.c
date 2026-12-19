// The `main` of the small run process, which `giulia build` copies into each executable. It runs the program behind the end of its own file.
// `compile.sh` links it with the other files but `Main.c`, and the linker keeps only the code that `run_executable` reaches.

#include "Runtime.h"
#include <stdio.h>

int main(int argument_count, char **arguments) {
    run_executable(argument_count, arguments);
    fprintf(stderr, "%s: this file has no program\n", arguments[0]);
    return 1;
}
