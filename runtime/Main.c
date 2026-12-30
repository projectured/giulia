// The command `giulia`: the client of an agent, the server, and the processes that the server starts. Most executables have another `main`, in `ExecutableMain.c`. A program that compiles
// new code calls functions of `giulia`, so its executable is a copy of this file with the program behind its end.

#include "Samples.h"
#include <stdio.h>
#include <string.h>

int main(int argument_count, char **arguments) {
    run_executable(argument_count, arguments);
    set_value_print(print_open_value);
    call_test_files = call_system_in_test;
    server_programs = &SERVER_PROGRAMS;
    int help_code = answer_help(argument_count - 1, arguments + 1);
    if (help_code >= 0) return help_code;
    // With late code, the last two arguments are the numbers of the files of `LateCode.c`.
    if ((argument_count == 4 || argument_count == 6) && strcmp(arguments[1], "run-tests") == 0) {
        bool has_late_code = argument_count == 6;
        run_tests(arguments[2], arguments[3], has_late_code ? (int)read_count(arguments[4]) : -1, has_late_code ? (int)read_count(arguments[5]) : -1);
        return 0;
    }
    if (argument_count == 4 && strcmp(arguments[1], "run-profile") == 0) {
        run_profile(arguments[2], arguments[3]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "run-functions") == 0) {
        run_functions(arguments[2]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "run-instance") == 0) {
        run_instance(arguments[2]);
    }
    if (argument_count == 4 && strcmp(arguments[1], "compare-test-runs") == 0) {
        compare_test_runs(arguments[2], arguments[3]);
        return 0;
    }
    if (argument_count == 3 && strcmp(arguments[1], "start") == 0) start_server(arguments[2]);
    if (argument_count == 3 && strcmp(arguments[1], "find-input-keys") == 0) {
        find_input_keys(arguments[2]);
        return 0;
    }
    if (argument_count == 2 && strcmp(arguments[1], "runtime-version") == 0) return puts(RUNTIME_VERSION) == EOF;
    return run_client(argument_count - 1, arguments + 1);
}
