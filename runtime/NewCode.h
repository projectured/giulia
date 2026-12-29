// New code in the process of an executable. The compiler in the program calls these functions by name (`parser/NewCode.gl`), so its run process is a copy of the file `giulia`. The small run
// process does not call them, and the linker leaves them out there. `Machine.c` includes this file.

static const size_t NEW_CODE_SPACE = (size_t)1 << 30;

static struct {
    char *code;                         // the machine code that the program got while it runs
    int64_t size;
    char *entries;                      // the code of the functions that wait for their first call
    int64_t entry_count;
    int64_t asked_slot;                 // the function whose first call waits now
    char *answer;                       // the code of the program that makes the machine code of `asked_slot`
} new_code;

enum { WAITING_ENTRY_SIZE = 16, WAITING_ENTRY_LIMIT = 1 << 22 };

static bool is_new_code(const char *address) { return new_code.code && address >= new_code.code && address < new_code.code + new_code.size; }

static bool is_waiting_entry(const char *address) {
    return new_code.entries && address >= new_code.entries && address < new_code.entries + (int64_t)WAITING_ENTRY_LIMIT * WAITING_ENTRY_SIZE;
}

// Whether the process has the code or the description of a slot, also that of a type that the run made.
int64_t has_process_slot(int64_t slot) {
    const char *entry = slot < 1 || slot > SLOT_LIMIT + made_count ? NULL : get_called_program()->table[slot];
    return entry && (is_made_type(slot) || is_program_code(get_called_program(), entry) || is_new_code(entry) || is_waiting_entry(entry));
}

// The number of the type with a key as `write_made_key` writes it, or 0 when neither the program nor the run has it.
int64_t find_process_type(const int64_t *words, int64_t count) {
    char **table = get_called_program()->table;
    if (!known_types) make_known_types(table);
    TypeKey key = {.count = count, .words = (int64_t *)words};
    if (count > 1 && words[0] == KEY_UNION) sort_words(key.words + 1, count - 1);
    return *find_known_place(table, &key);
}

// Writes the key of a type that the run made, and gives the count of its words. The count is 0 when the list has no room for them, and for a type whose braces hold a value.
int64_t read_process_type(int64_t type, int64_t *words, int64_t room) {
    static TypeKey key;
    if (!is_made_type(type)) return 0;
    const MadeType *made = get_made_type(type);
    for (int64_t index = 0; index < made->parts.count; index++)
        if (is_part_value(made->parts.items[index].type)) return 0;
    write_made_key(made, &key);
    if (key.count > room) return 0;
    memcpy(words, key.words, key.count * sizeof *words);
    return key.count;
}

int64_t count_made_types(void) { return made_count; }

// The values in the list that the innermost `with` gives. The program can not give a value of an open type to C.
static char *const *get_given_values(void) {
    const ScopedValues *scoped = machine.scoped_values;
    return (char *const *)((const Array *)scoped->changes[scoped->change_count - 1].value)->elements;
}

int64_t get_given_type(int64_t place) { return find_exact_type(get_called_program()->table, get_given_values()[place - 1]); }

// Lets the scoped value of the innermost `with` keep its value after the `with`, in each task and until the process ends. The program fixes the address of the value before.
void keep_scoped_value(void) {
    ScopedChange *change = &machine.scoped_values->changes[machine.scoped_values->change_count - 1];
    change->before = change->value;
}

// Puts the machine code of a function behind the other new code, and gives its address.
int64_t add_new_code(const char *bytes, int64_t size) {
    if (!new_code.code) new_code.code = map_memory(NEW_CODE_SPACE, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_NORESERVE);
    has_new_code = true;
    int64_t place = (new_code.size + 63) / 64 * 64;
    if (place + size > (int64_t)NEW_CODE_SPACE) fail("the new code of the program is too large");
    memcpy(new_code.code + place, bytes, size);
    new_code.size = place + size;
    return (int64_t)(new_code.code + place);
}

void set_new_entry(int64_t slot, int64_t address) {
    grow_table(get_called_program(), slot);
    machine.name_count = get_called_program()->slot_count;
    get_called_program()->table[slot] = (char *)address;
}

// Makes the machine code of the function whose first call waits, and gives its address. `enter_waiting_slot` calls it.
__attribute__((used)) char *fill_waiting_slot(int64_t slot) {
    char **table = get_called_program()->table;
    if (is_waiting_entry(table[slot])) {
        int64_t result[2] = {0};
        new_code.asked_slot = slot;
        ((SignatureCode *)new_code.answer)(table, table[0], result, NULL);
        if (is_waiting_entry(get_called_program()->table[slot])) fail("the new code of a function is missing");
    }
    return get_called_program()->table[slot];
}

// The first call of a function: it keeps the arguments, which are in registers or on the stack, gets the machine code, and jumps to it. The register r11 has the slot.
__asm__(".text\n.type enter_waiting_slot,@function\nenter_waiting_slot:\n"
        "push %rbp\nmov %rsp,%rbp\npush %rdi\npush %rsi\npush %rdx\npush %rcx\npush %r8\npush %r9\npush %rax\npush %r10\nsub $128,%rsp\n"
        "movups %xmm0,(%rsp)\nmovups %xmm1,16(%rsp)\nmovups %xmm2,32(%rsp)\nmovups %xmm3,48(%rsp)\n"
        "movups %xmm4,64(%rsp)\nmovups %xmm5,80(%rsp)\nmovups %xmm6,96(%rsp)\nmovups %xmm7,112(%rsp)\n"
        "mov %r11,%rdi\ncall fill_waiting_slot\nmov %rax,%r11\n"
        "movups (%rsp),%xmm0\nmovups 16(%rsp),%xmm1\nmovups 32(%rsp),%xmm2\nmovups 48(%rsp),%xmm3\n"
        "movups 64(%rsp),%xmm4\nmovups 80(%rsp),%xmm5\nmovups 96(%rsp),%xmm6\nmovups 112(%rsp),%xmm7\n"
        "add $128,%rsp\npop %r10\npop %rax\npop %r9\npop %r8\npop %rcx\npop %rdx\npop %rsi\npop %rdi\npop %rbp\njmp *%r11\n"
        ".size enter_waiting_slot,.-enter_waiting_slot\n");
extern char enter_waiting_slot[] __attribute__((visibility("hidden")));

// Gives a slot an entry that makes the machine code at the first call: `mov $slot, %r11` and a jump to `enter_waiting_slot`, whose address is the first word.
void set_waiting_entry(int64_t slot) {
    if (!new_code.entries) {
        new_code.entries = map_memory((size_t)WAITING_ENTRY_LIMIT * WAITING_ENTRY_SIZE, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_NORESERVE);
        *(char **)new_code.entries = enter_waiting_slot;
        new_code.entry_count = 1;
    }
    if (new_code.entry_count == WAITING_ENTRY_LIMIT) fail("too many functions of the program wait for their first call");
    char *entry = new_code.entries + new_code.entry_count++ * WAITING_ENTRY_SIZE;
    int32_t distance = (int32_t)(new_code.entries - (entry + WAITING_ENTRY_SIZE));
    memcpy(entry, "\x49\xbb", 2);
    memcpy(entry + 2, &slot, sizeof slot);
    memcpy(entry + 10, "\xff\x25", 2);
    memcpy(entry + 12, &distance, sizeof distance);
    set_new_entry(slot, (int64_t)entry);
}

void set_waiting_answer(int64_t address) { new_code.answer = (char *)address; }

int64_t get_asked_slot(void) { return new_code.asked_slot; }

void set_new_name(int64_t place, const char *bytes, int64_t size) {
    Text *name = allocate(1, sizeof *name + size + 1);
    name->count = size;
    memcpy(name->bytes, bytes, size);
    name->bytes[size] = 0;
    set_name(get_called_program(), place, name);
    machine.field_names = get_called_program()->field_names;
}

// Runs the code of a request on the stack of its caller, with the given values as its arguments. The search for free memory reads the words of this frame too.
void run_new_code(int64_t address, int64_t result_size) {
    int64_t result[result_size / 8 + 1];
    memset(result, 0, sizeof result);
    char **table = get_called_program()->table;
    ((SignatureCode *)address)(table, table[0], result, (char *)get_given_values());
}
