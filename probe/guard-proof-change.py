# Applies one of the ten changes with a known cost of measure 3 to a checkout: guard-proof-change.py <folder> <number>
import sys
folder, number = sys.argv[1], int(sys.argv[2])

def replace(path, old, new):
    full = f"{folder}/{path}"
    text = open(full).read()
    assert text.count(old) == 1, f"{path}: {text.count(old)} places of {old!r}"
    open(full, "w").write(text.replace(old, new))

def append(path, text):
    with open(f"{folder}/{path}", "a") as file:
        file.write(text)

if number == 1:      # slower code of a program: LLVM optimizes the code of the programs less
    replace("server/Llvm.gl", '"verify,default<O2>"', '"verify,default<O1>"')
elif number == 2:    # slower code of a program: each new page of values costs 1,000 more steps of a loop, about 3 % of a round of `GrownArray`
    replace("runtime/Machine.c", "static char *allocate_in_pages(char **table, int64_t size) {\n    Machine *run = get_machine(table);\n",
            "static char *allocate_in_pages(char **table, int64_t size) {\n    Machine *run = get_machine(table);\n    for (volatile int spin = 0; spin < 1000; spin++) {}\n")
elif number == 3:    # more work in the compiler: the reader reads each text two times
    replace("compiler/Reader.gl", "function read_definitions(text::String, names::TextTable)\n", "function read_definitions_once(text::String, names::TextTable)\n")
    append("compiler/Reader.gl", "\nfunction read_definitions(text::String, names::TextTable)\n    read_definitions_once(text, names)\n    return read_definitions_once(text, names)\nend\n")
elif number == 4:    # more work in the compiler: the text for LLVM of each function is written two times
    replace("compiler/LlvmText.gl", "function write_function_code(checker::FunctionChecker, is_traced::Bool)\n",
            "function write_function_code_once(checker::FunctionChecker, is_traced::Bool)\n")
    append("compiler/LlvmText.gl", "\nfunction write_function_code(checker::FunctionChecker, is_traced::Bool)\n    write_function_code_once(checker, is_traced)\n    return write_function_code_once(checker, is_traced)\nend\n")
elif number == 5:    # one more read of the store in each request: a count of the texts
    replace("server/Command.gl", "    count = length(parameters)\n    if command == \"branch\" && count == 2\n",
            "    count = length(parameters)\n    read_first_number(store.database, \"SELECT COUNT(*) FROM texts\")\n    if command == \"branch\" && count == 2\n")
elif number == 6:    # one more read of the store in each edit: a count of the records
    replace("server/Command.gl", "        if is_edit_command(command, length(words))\n",
            "        if is_edit_command(command, length(words))\n            read_first_number(store.database, \"SELECT COUNT(*) FROM records\")\n")
elif number == 7:    # more bytes in an executable: a table of 4,096 bytes that the start of a run reads
    replace("runtime/Executable.c", "void run_executable(int argument_count, char **arguments) {\n",
            "static const unsigned char run_padding[4096] = {1};\n\nvoid run_executable(int argument_count, char **arguments) {\n"
            "    volatile unsigned char padding = run_padding[argument_count & 4095];\n    (void)padding;\n")
elif number == 8:    # more bytes in an executable: the code starts one page later
    replace("server/Build.gl", "    code_place = round_to_page(", "    code_place = PAGE_SIZE + round_to_page(")
elif number == 9:    # more memory in a run: the first search starts after 320 MB in place of 256 MB
    replace("runtime/Machine.c", "static const int64_t SEARCH_SIZE = (int64_t)256 << 20;", "static const int64_t SEARCH_SIZE = (int64_t)320 << 20;")
elif number == 10:   # more memory in a run: an executable writes 8 MB at its start
    replace("runtime/Executable.c", "void run_executable(int argument_count, char **arguments) {\n",
            "void run_executable(int argument_count, char **arguments) {\n    char *reserve = malloc(8 << 20);\n    memset(reserve, 1, 8 << 20);\n"
            "    __asm__ volatile(\"\" : : \"r\"(reserve) : \"memory\");\n")
else:
    sys.exit(f"no change {number}")
