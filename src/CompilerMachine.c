// Calls the compiler, which is written in its own language, inside of a Julia process. The call uses the stack of Julia. Each call
// gets its region of memory, and what the call made stays in the region.

#include "../runtime/Machine.c"
#include "../runtime/Print.c"
#include <errno.h>
#include <setjmp.h>

static jmp_buf start;

// The library contains the list of the living values (`LiveValue.h`), but no call of the compiler makes a list. So nobody notes the registers here.
NotedRegisters noted_registers;

static void leave_call(void) { longjmp(start, 1); }

// The reason of a fault goes to Julia, without the calls that waited.
int64_t get_call_numbers(const WaitingCalls *list, int64_t *numbers) {
    numbers[0] = list->count;
    return 1;
}

_Noreturn void fail(const char *message) {
    fprintf(stderr, errno ? "%s: %s\n" : "%s\n", message, strerror(errno));
    _Exit(100);
}

void *allocate(size_t count, size_t size) {
    void *memory = calloc(count ? count : 1, size ? size : 1);
    if (!memory) fail("cannot get memory");
    return memory;
}

void *reallocate(void *memory, size_t size) {
    memory = realloc(memory, size);
    if (!memory) fail("cannot get memory");
    return memory;
}

void *map_memory(size_t size, int protection, int flags) {
    void *memory = mmap(NULL, size, protection, flags | MAP_ANONYMOUS, -1, 0);
    if (memory == MAP_FAILED) fail("cannot get memory");
    return memory;
}

// Each type of the compiler has the number 0 (`compute_llvm_text` of `CompilerCode.jl`). The machine reads the type of a thrown value only, and the compiler throws only the value of an
// `error(text)`.
static struct { int64_t count; char bytes[sizeof "ErrorException"]; } thrown_type = {sizeof "ErrorException" - 1, "ErrorException"};
static Text *type_names[] = {(Text *)&thrown_type};

// The table gets the machine one time. `map_table` of `Compiler.jl` gives the memory, with the list of the constants behind the entries.
void prepare_table(char **table) {
    prepare_memory(0x1000, leave_call);
    map_constants(&machine, table, 0);
    machine.names = type_names;
    prepare_constants(MEMORY_LIMIT, map_memory(MEMORY_LIMIT / 2, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE));
    table[0] = (char *)&machine;
}

// Gives whether the call is complete. The region begins with the arguments. `next` is the free place in it, and then the free place
// after the call.
bool call_compiler(char **table, SignatureCode *code, const char *function, void *result, const void *arguments, char **next, char *end) {
    machine.next = *next;
    machine.end = end;
    machine.region = (char *)arguments;
    machine.active_constants = NULL;
    close_constants(machine.constant_values);
    if (_setjmp(start)) return false;
    code(table, function, result, arguments);
    *next = machine.next;
    return true;
}
