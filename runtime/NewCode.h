// New code in the process of an executable. The compiler in the program calls these functions by name (`parser/NewCode.gl`), so its run process is a copy of the file `giulia`. The small run
// process does not call them, and the linker leaves them out there. `Machine.c` includes this file.

static const size_t NEW_CODE_SPACE = (size_t)1 << 30;

static struct {
    char *code;                         // the machine code that the program got while it runs
    int64_t size;
    char *entries;                      // the code of the functions that wait for their first call
    int64_t entry_count;
    char *answer;                       // the code of the program that makes the machine code of a function whose first call waits
} new_code;

enum { WAITING_ENTRY_SIZE = 16, WAITING_ENTRY_LIMIT = 2 * SLOT_LIMIT };

static bool is_new_code(const char *address) { return new_code.code && address >= new_code.code && address < new_code.code + new_code.size; }

static bool is_waiting_entry(const char *address) {
    return new_code.entries && address >= new_code.entries && address < new_code.entries + (int64_t)WAITING_ENTRY_LIMIT * WAITING_ENTRY_SIZE;
}

// Whether the file has the code or the description of a slot, or the run made a type with this number. Only an entry that still is that of the file can say this.
int64_t has_file_slot(int64_t slot) {
    const char *entry = slot < 1 || slot > SLOT_LIMIT + made_count ? NULL : get_called_program()->table[slot];
    return entry && (is_made_type(slot) || is_program_code(get_called_program(), entry));
}

// The number of the type with a key as `write_made_key` writes it, or 0 when neither the program nor the run has it.
int64_t find_process_type(const int64_t *words, int64_t count) {
    char **table = get_called_program()->table;
    if (!known_types) make_known_types(table);
    TypeKey key = {.count = count, .words = (int64_t *)words};
    if (count > 1 && words[0] == KEY_UNION) sort_words(key.words + 1, count - 1);
    return *find_known_place(table, &key);
}

// Writes the key of a type that the run made, and gives the count of its words. The count is 0 when the list has no room for them, for a type whose braces hold a value, and for one that only an exception shows.
int64_t read_process_type(int64_t type, int64_t *words, int64_t room) {
    static TypeKey key;
    if (!is_made_type(type)) return 0;
    const MadeType *made = get_made_type(type);
    if (made->text) return 0;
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

// The number of the type that is the value at a place.
int64_t get_described_type(int64_t place) {
    const TypeDescription *description = *(const TypeDescription *const *)get_given_values()[place - 1];
    int64_t type = find_julia_part(description)->type;
    mark_type(get_called_program()->table, type);
    return type;
}

// Lets the scoped value of the innermost `with` keep its value after the `with`, in each task and until the process ends. The program fixes the address of the value before.
void keep_scoped_value(void) {
    ScopedChange *change = &machine.scoped_values->changes[machine.scoped_values->change_count - 1];
    change->before = change->value;
}

// Gives slots of a table of the process other code. Nothing runs between two of them.
void set_table_entries(int64_t table, const int64_t *slots, const int64_t *addresses, int64_t count) {
    for (int64_t index = 0; index < count; index++) {
        grow_table(get_called_program(), slots[index]);
        ((char **)table)[slots[index]] = (char *)addresses[index];
    }
    machine.name_count = get_called_program()->slot_count;
}

// Runs code of the process that no method of the run calls: the compiler at a first call, or a hook. It is no part of the method that waits for it, so no declaration of this method counts for it, the
// computation of a constant does not call it, and its values are none of this method. An exception that leaves this function needs no more for the declarations: each `catch` gives the machine the two words
// from its own `try` (`copy_machine_words!`). The values that the code made before such an exception count for the method that catches it, as the exception does.
static void run_beside_method(const char *code, char **table, int64_t *result, const void *arguments) {
    Machine *run = get_machine(table);
    int64_t declaration = run->active_declaration, writes_declaration = run->active_writes_declaration;
    int64_t start = count_method_memory(table);
    run->active_declaration = run->active_writes_declaration = 0;
    ((SignatureCode *)code)(table, table[0], result, arguments);
    run->touched_values->beside += count_method_memory(table) - start;
    run->active_declaration = declaration;
    run->active_writes_declaration = writes_declaration;
}

// Makes the machine code of the function whose first call waits, and gives its address. `enter_waiting_slot` calls it, and `find_kept_block` for a block of data. The table is that of the caller,
// which can be one of an older version. The code that answers always runs with the table of now. It gets the slot and the table as its arguments, so a hook that calls another function that waits does not change them.
__attribute__((used)) char *fill_waiting_slot(int64_t slot, char **table) {
    if (is_waiting_entry(table[slot])) {
        char **own_table = get_called_program()->table;
        // The arguments of a request are the elements of a `Vector{Any}`, so each one is the address of a value. The code knows the two types and reads no type in front of a value.
        const int64_t numbers[2] = {slot, (int64_t)table};
        const int64_t *arguments[2] = {&numbers[0], &numbers[1]};
        int64_t result[2] = {0};
        run_beside_method(new_code.answer, own_table, result, arguments);
        if (is_waiting_entry(table[slot])) fail("the new code of a function is missing");
    }
    return table[slot];
}

// The same for a call, which gives the table in its first or in its second register: a function with a large struct as its result gets the address of the memory for this struct before its table.
__attribute__((used)) static char *fill_called_slot(int64_t slot, char **first, char **second) {
    bool is_table = first == get_called_program()->table;
    for (int64_t index = 0; !is_table && index < version_tables.count; index++) is_table = first == version_tables.items[index].table;
    return fill_waiting_slot(slot, is_table ? first : second);
}

// Refuses the call of a value whose function has no method with this count of values in the version of the caller, or gives the entry for each other count. `count` is that of the list of calls, so
// `called` can also be the address of the values with the called one first.
__attribute__((used)) static char *refuse_gone_call(int64_t count, char **table, int64_t called, int64_t value_count, const Tuple *keywords) {
    const char *const *values = (const char *const *)called;
    if (count == CALL_WITH_NAMES) refuse_keywords(table, values, value_count, keywords);
    // The 1 says that the list of calls has only this refusal.
    if (count != CALL_WITH_EACH_COUNT && count != CALL_WITH_MANY) return refuse_call(table, REFUSED_VALUE, called, count, 1);
    refuse_listed_values(table, values, value_count);
}

// Such an entry keeps the arguments of the call, which are in registers or on the stack, asks a function for the machine code, and jumps to it. The register r11 has the number of the entry. When
// less than the reserve is left on the stack, it throws the exception of a full stack, as `MAKE_ENTRY` does.
#define MAKE_ASKING_ENTRY(name, function, arguments) \
    __asm__(".text\n.type " name ",@function\n" name ":\n" \
            "movq %rsp,entry_stack(%rip)\ncmpq stack_limit(%rip),%rsp\njb .Lend_of_stack\n" \
            "push %rbp\nmov %rsp,%rbp\npush %rdi\npush %rsi\npush %rdx\npush %rcx\npush %r8\npush %r9\npush %rax\npush %r10\nsub $128,%rsp\n" \
            "movups %xmm0,(%rsp)\nmovups %xmm1,16(%rsp)\nmovups %xmm2,32(%rsp)\nmovups %xmm3,48(%rsp)\n" \
            "movups %xmm4,64(%rsp)\nmovups %xmm5,80(%rsp)\nmovups %xmm6,96(%rsp)\nmovups %xmm7,112(%rsp)\n" \
            arguments "mov %rdi,%rsi\nmov %r11,%rdi\ncall " function "\nmov %rax,%r11\n" \
            "movups (%rsp),%xmm0\nmovups 16(%rsp),%xmm1\nmovups 32(%rsp),%xmm2\nmovups 48(%rsp),%xmm3\n" \
            "movups 64(%rsp),%xmm4\nmovups 80(%rsp),%xmm5\nmovups 96(%rsp),%xmm6\nmovups 112(%rsp),%xmm7\n" \
            "add $128,%rsp\npop %r10\npop %rax\npop %r9\npop %r8\npop %rcx\npop %rdx\npop %rsi\npop %rdi\npop %rbp\njmp *%r11\n" \
            ".size " name ",.-" name "\n")

MAKE_ASKING_ENTRY("enter_waiting_slot", "fill_called_slot", "mov %rsi,%rdx\n");
MAKE_ASKING_ENTRY("enter_gone_call", "refuse_gone_call", "mov %rcx,%r8\nmov %rdx,%rcx\nmov %rsi,%rdx\n");
extern char enter_waiting_slot[] __attribute__((visibility("hidden"))), enter_gone_call[] __attribute__((visibility("hidden")));

// Makes an entry with a number: `mov $number, %r11` and a jump to the function whose address is one of the first two words.
static int64_t add_asking_entry(int64_t number, int64_t word) {
    if (!new_code.entries) {
        new_code.entries = map_memory((size_t)WAITING_ENTRY_LIMIT * WAITING_ENTRY_SIZE, PROT_READ | PROT_WRITE | PROT_EXEC, MAP_PRIVATE | MAP_NORESERVE);
        ((char **)new_code.entries)[0] = enter_waiting_slot;
        ((char **)new_code.entries)[1] = enter_gone_call;
        new_code.entry_count = 1;
    }
    if (new_code.entry_count == WAITING_ENTRY_LIMIT) fail("too many functions of the program wait for their first call");
    char *entry = new_code.entries + new_code.entry_count++ * WAITING_ENTRY_SIZE;
    int32_t distance = (int32_t)(new_code.entries + 8 * word - (entry + WAITING_ENTRY_SIZE));
    memcpy(entry, "\x49\xbb", 2);
    memcpy(entry + 2, &number, sizeof number);
    memcpy(entry + 10, "\xff\x25", 2);
    memcpy(entry + 12, &distance, sizeof distance);
    return (int64_t)entry;
}

// The entry of a slot that makes the machine code at the first call. Each table can have it.
int64_t add_waiting_entry(int64_t slot) { return add_asking_entry(slot, 0); }

// The entry for the call of a value with a count of values that its function takes only in other versions.
int64_t add_refusing_entry(int64_t count) { return add_asking_entry(count, 1); }

// Gives each method that the build left out such an entry. New code can make a value that such a method takes, and the open calls of the file name its slot. The table of an executable has an
// entry outside of the code of the file for such a method (`fill_empty_places`).
void add_missing_entries(void) {
    char **table = get_called_program()->table;
    for (int64_t slot = 1; slot <= get_called_program()->slot_count; slot++)
        if (!has_file_slot(slot)) table[slot] = (char *)add_waiting_entry(slot);
}

void set_waiting_answer(int64_t address) {
    new_code.answer = (char *)address;
    fill_entry = fill_waiting_slot;
}

static Text *make_name(const char *bytes, int64_t size) {
    Text *name = allocate(1, sizeof *name + size + 1);
    name->count = size;
    memcpy(name->bytes, bytes, size);
    name->bytes[size] = 0;
    return name;
}

static bool is_same_name(const Text *first, const Text *second) { return first->count == second->count && memcmp(first->bytes, second->bytes, first->count) == 0; }

// The name of now at a place, or NULL.
static Text **find_name_of_now(int64_t place) {
    Program *program = get_called_program();
    Text **names = place < 0 ? program->field_names : program->names;
    Text **name = names ? &names[place < 0 ? -place : place] : NULL;
    return name && *name ? name : NULL;
}

// Gives a place its name in the version of now. When code finds a field by this name, the code of each older version goes on with the name that it has (`FieldNames.h`).
void set_new_name(int64_t place, const char *bytes, int64_t size, int64_t is_field) {
    Text *name = make_name(bytes, size), **before = find_name_of_now(place);
    Program *program = get_called_program();
    bool is_known = place < 0 && before, is_kept = false;
    for (int64_t index = 0; is_field && before && !is_same_name(*before, name) && index < version_tables.count; index++) {
        if (find_version_name(&version_tables.items[index], place)) continue;
        keep_version_name(&version_tables.items[index], place, *before);
        is_kept = true;
    }
    if (is_kept) *before = NULL;        // `set_name` makes the memory of the old name free
    set_name(program, place, name);
    machine.field_names = program->field_names;
    if (is_known) change_made_types(program, -place);
}

// Gives a place the name by which the code of an older version finds a field. Most names are those of now, and then the version keeps none. A block `forms Box` that the version of now has too can have
// other calls there.
void set_version_name(int64_t table, int64_t place, const char *bytes, int64_t size) {
    Text *name = make_name(bytes, size), **now = find_name_of_now(place);
    if (place < 0 && now) change_made_types(get_called_program(), -place);
    VersionTable *version = find_version_table((char **)table);
    if (!version) fail("a table of an older version is missing");
    if (!find_version_name(version, place) && now && is_same_name(*now, name)) {
        free(name);
        return;
    }
    keep_version_name(version, place, name);
    clear_selections();
}

// Runs the code of a request on the stack of its caller, with the given values as its arguments. The search for free memory reads the words of this frame too.
void run_new_code(int64_t address, int64_t result_size) {
    int64_t result[result_size / 8 + 1];
    memset(result, 0, sizeof result);
    char **table = get_called_program()->table;
    ((SignatureCode *)address)(table, table[0], result, (char *)get_given_values());
}

// The hook of new code: a function of the program that a check of the code calls about each 10 ms. A thread asks for these checks, because a signal would also end the wait of a C function.
static struct {
    char *answer;                       // the code of the program that calls the hook of the task that runs
    int64_t count;                      // the runs of new code with a hook
    int64_t time;                       // before this time, no check calls it
    bool has_thread;
    pthread_mutex_t lock;
    pthread_cond_t has_run;
} hook = {.lock = PTHREAD_MUTEX_INITIALIZER, .has_run = PTHREAD_COND_INITIALIZER};

static const int64_t HOOK_PAUSE = 10000000;

static int64_t compute_time_to_hook(void) { return __atomic_load_n(&hook.time, __ATOMIC_RELAXED) - read_steady_time(); }

static void delay_hook(void) { __atomic_store_n(&hook.time, read_steady_time() + HOOK_PAUSE, __ATOMIC_RELAXED); }

// The code counts the word down without a lock, so it can overwrite a request. The thread asks again each millisecond until a check calls the hook.
static void *ask_for_hook(void *argument) {
    (void)argument;
    for (;;) {
        pthread_mutex_lock(&hook.lock);
        while (hook.count == 0) pthread_cond_wait(&hook.has_run, &hook.lock);
        pthread_mutex_unlock(&hook.lock);
        int64_t time = compute_time_to_hook();
        nanosleep(&(struct timespec){.tv_nsec = time < 1000000 ? 1000000 : time > HOOK_PAUSE ? HOOK_PAUSE : time}, NULL);
        if (compute_time_to_hook() <= 0) __atomic_store_n(&machine.checks_left, 0, __ATOMIC_RELAXED);
    }
    return NULL;
}

// The hook can throw an exception, which leaves this function. A `finally` and a `disable_sigint` run to their end first.
static void call_hook_at_check(char **table) {
    if (get_machine(table)->stop_delays > 0 || compute_time_to_hook() > 0) return;
    int64_t result[2] = {0};
    delay_hook();
    run_beside_method(hook.answer, table, result, NULL);
    delay_hook();    // so the code goes on for a time also after a slow hook
}

void set_hook_answer(int64_t address) { hook.answer = (char *)address; }

void start_code_hook(void) {
    pthread_mutex_lock(&hook.lock);
    if (!hook.has_thread) {
        // The signals of the process belong to the thread of the program.
        sigset_t signals, before;
        sigfillset(&signals);
        pthread_t thread;
        pthread_sigmask(SIG_BLOCK, &signals, &before);
        if (pthread_create(&thread, NULL, ask_for_hook, NULL) != 0) fail("cannot start the thread for the hook of new code");
        pthread_sigmask(SIG_SETMASK, &before, NULL);
        pthread_detach(thread);
        hook.has_thread = true;
    }
    if (hook.count++ == 0) delay_hook();
    call_code_hook = call_hook_at_check;
    pthread_cond_signal(&hook.has_run);
    pthread_mutex_unlock(&hook.lock);
}

// In how many `finally` blocks and calls of `disable_sigint` the task is. No check calls the hook there.
int64_t get_stop_delays(void) { return machine.stop_delays; }

void end_code_hook(void) {
    pthread_mutex_lock(&hook.lock);
    if (--hook.count == 0) call_code_hook = NULL;
    pthread_mutex_unlock(&hook.lock);
}

// ----------------------------------------------------------------------------------------------------------------- the change to another version

// The blocks that the process got while it runs, in the order of their addresses. The table has only the newest block of a slot, and an older one can still wait on a stack.
typedef struct {
    const char *start;
    int64_t slot, code_size;
} NewBlock;

static struct {
    NewBlock *items;
    int64_t count, room;
} new_blocks;

// The memory for the new code. A description in the program names its list of calls by a distance of 32 bits, so the memory lies behind the program when there is room. The stack of the C code grows
// down, so it keeps the room below it.
static char *map_new_code(void) {
    const uintptr_t step = (uintptr_t)64 << 20, stack = (uintptr_t)environ, start = (uintptr_t)get_called_program()->code;
    const int protection = PROT_READ | PROT_WRITE | PROT_EXEC, flags = MAP_PRIVATE | MAP_NORESERVE;
    for (uintptr_t place = (start + get_called_program()->code_space + step) / step * step; place + NEW_CODE_SPACE - start < INT32_MAX; place += step) {
        if (place < stack && place + NEW_CODE_SPACE + step > stack) continue;
        char *memory = mmap((void *)place, NEW_CODE_SPACE, protection, flags | MAP_ANONYMOUS | MAP_FIXED_NOREPLACE, -1, 0);
        if (memory == (char *)place) return memory;
        if (memory != MAP_FAILED) munmap(memory, NEW_CODE_SPACE);
    }
    return map_memory(NEW_CODE_SPACE, protection, flags);
}

// Puts some bytes behind the other new code, and gives the address behind the first `head_size` of them, which is a multiple of 64. Without memory for them, the answer is NULL.
static char *add_code_bytes(const char *bytes, int64_t size, int64_t head_size) {
    if (!new_code.code) new_code.code = map_new_code();
    int64_t place = (new_code.size + head_size + 63) / 64 * 64;
    if (place + size > (int64_t)NEW_CODE_SPACE) return NULL;
    memcpy(new_code.code + place - head_size, bytes, size);
    new_code.size = place - head_size + size;
    return new_code.code + place;
}

// Puts a block of the store with its two sizes, the sizes of its frames and the table of its calls behind the other new code. Gives the address of its code, or 0 when the memory for new code is full.
int64_t add_new_block(const char *bytes, int64_t size, int64_t slot) {
    char *start = add_code_bytes(bytes, size, sizeof(BlockSizes));
    if (!start) return 0;
    if (new_blocks.count == new_blocks.room) {
        new_blocks.room = new_blocks.room ? 2 * new_blocks.room : 256;
        new_blocks.items = realloc(new_blocks.items, new_blocks.room * sizeof *new_blocks.items);
        if (!new_blocks.items) fail("there is no memory for the list of the new code");
    }
    new_blocks.items[new_blocks.count++] = (NewBlock){start, slot, read_block_sizes(start).code_size};
    return (int64_t)start;
}

// The same as `find_executable_frame` for the code that the process got while it runs. `block` gets the address of the code of the function.
static int64_t find_new_frame(const char *instruction, int64_t *slot, const char **block) {
    int64_t first = 0, last = new_blocks.count - 1;
    if (last < 0 || !is_new_code(instruction)) return -2;
    while (first < last) {
        int64_t middle = (first + last + 1) / 2;
        if (new_blocks.items[middle].start <= instruction) first = middle;
        else last = middle - 1;
    }
    const NewBlock *found = &new_blocks.items[first];
    if (instruction < found->start || instruction >= found->start + found->code_size) return -2;
    *slot = found->slot;
    *block = found->start;
    return read_block_distance(found->start, instruction - found->start);
}

static int64_t find_process_frame(const char *instruction, int64_t *slot, const char **block) {
    *block = NULL;
    int64_t distance = find_executable_frame(instruction, slot);
    return distance == -2 ? find_new_frame(instruction, slot, block) : distance;
}

// Writes four numbers for each function that waits in a task: the number of the task, the slot, the address of its code when the process got it while it runs, or else 0, and whether it waits for
// sure. `entry` is the place of the return address into the code. Behind the frame of a C function, nobody knows where the next return address lies. So from there on, each word that is an
// address in the code counts, and a function can then be in the list although it does not wait.
static int64_t add_waiting_functions(int64_t *numbers, int64_t count, int64_t room, int64_t task, const char *const *entry, const char *end) {
    const char *const *stack = entry;
    bool has_gap = false;
    while ((const char *)stack < end) {
        int64_t slot = 0;
        const char *block;
        const char *instruction = *stack++ - 1;
        if (!has_gap) leave_list_frame(&instruction, &stack);
        int64_t distance = find_process_frame(instruction, &slot, &block);
        if (distance == -2) {
            has_gap = true;
            continue;
        }
        if (slot && count + 4 <= room) {
            numbers[count] = task;
            numbers[count + 1] = slot;
            numbers[count + 2] = (int64_t)block;
            numbers[count + 3] = !has_gap;
        }
        if (slot) count += 4;
        if (distance < 0) has_gap = true;
        else if (!has_gap) stack += distance;
    }
    return count;
}

// Lists the functions that wait in each task: first those of the first task, and then those of the others, the oldest task first. The function that a task called last comes first. Gives the count of the numbers, which can be larger than `room`.
__attribute__((noinline)) int64_t list_waiting_functions(int64_t *numbers, int64_t room) {
    const char *const *own_entry = (const char *const *)__builtin_frame_address(0) + 1;
    const TaskLine *tasks = machine.tasks;
    const TaskRecord *oldest = tasks->records, *first = &tasks->first_record;
    while (oldest && oldest->next) oldest = oldest->next;
    int64_t count = 0, task = 0;
    for (const TaskRecord *record = first; record; record = record == first ? oldest : record->before) {
        const char *const *entry = record == tasks->current ? own_entry : record->entry_stack;
        count = add_waiting_functions(numbers, count, room, ++task, entry, record->stack.end);
    }
    return count;
}

int64_t get_slot_entry(int64_t slot) { return slot < 1 || slot > get_called_program()->slot_count ? 0 : (int64_t)get_called_program()->table[slot]; }

// The table that each function of the version of now has. It keeps its address, because each function that waits holds it.
int64_t get_program_table(void) { return (int64_t)get_called_program()->table; }

// The entry of a slot that a version does not have. A call of it ends the run with a clear reason.
int64_t get_missing_entry(void) { return (int64_t)get_missing_method(); }

// Copies the table of now for the version that the process leaves. An old closure and all that it calls run with the copy.
int64_t copy_program_table(void) {
    char **table = copy_table(get_called_program(), made_count);
    if (version_tables.count == version_tables.room) {
        version_tables.room = version_tables.room ? 2 * version_tables.room : 16;
        version_tables.items = reallocate(version_tables.items, version_tables.room * sizeof *version_tables.items);
    }
    version_tables.items[version_tables.count++] = (VersionTable){.table = table};
    return (int64_t)table;
}

// Makes the entry of a function that the version of a table does not have: `mov $target, %rdi` and `jmp *8 * slot(%rdi)`. It goes on with the table `target` and with the same arguments, so it
// fits each function that gives its result in a register, as each entry `called f(Any)` does. The answer is 0 when the memory for new code is full.
int64_t add_table_jump(int64_t slot, int64_t target) {
    char code[16];
    int32_t distance = (int32_t)(slot * 8);
    memcpy(code, "\x48\xbf", 2);
    memcpy(code + 2, &target, sizeof target);
    memcpy(code + 10, "\xff\xa7", 2);
    memcpy(code + 12, &distance, sizeof distance);
    return (int64_t)add_code_bytes(code, sizeof code, 0);
}

// The address of a description is the type as a value, so a type keeps its first description in all versions. In another version, only its list of calls can differ. This function adds the calls of
// `other` that the first description does not have. A table has an entry for each of them, which can refuse the call. The answer is 0 when the memory has no place for the new list, or only one too far away.
int64_t add_type_calls(TypeDescription *first, const TypeDescription *other) {
    if (!other->calls_place) return 1;
    const int64_t *added = (const int64_t *)((const char *)other + other->calls_place);
    const int64_t *calls = first->calls_place ? (const int64_t *)((const char *)first + first->calls_place) : NULL;
    int64_t count = calls ? calls[0] : 0, words[2 + 2 * (count + added[0])];
    if (calls) memcpy(words, calls, (1 + 2 * count) * sizeof *words);
    words[0] = count;
    for (int64_t index = 0; index < added[0]; index++) {
        int64_t place = 0;
        while (place < count && (words[1 + 2 * place] != added[1 + 2 * index] || words[2 + 2 * place] != added[2 + 2 * index])) place++;
        if (place < count) continue;
        memcpy(words + 1 + 2 * words[0]++, added + 1 + 2 * index, 2 * sizeof *words);
    }
    // Behind the calls stands the slot of the questions about them.
    words[1 + 2 * words[0]] = added[1 + 2 * added[0]];
    if (words[0] == count && words[1 + 2 * count] == calls[1 + 2 * count]) return 1;
    const char *list = add_code_bytes((const char *)words, (2 + 2 * words[0]) * sizeof *words, 0);
    int64_t distance = list - (const char *)first;
    if (!list || distance < 0 || distance > INT32_MAX) return 0;
    if (is_program_code(get_called_program(), (const char *)first)) {
        char *page = (char *)((uintptr_t)first / PAGE_SIZE * PAGE_SIZE);
        size_t size = (const char *)(first + 1) - page;
        if (mprotect(page, size, PROT_READ | PROT_WRITE | PROT_EXEC) < 0) return 0;
        first->calls_place = (int32_t)distance;
        mprotect(page, size, PROT_READ | PROT_EXEC);
        return 1;
    }
    first->calls_place = (int32_t)distance;
    return 1;
}

// Says that a type of a closure is not that of the version of now, and gives the version where it came. A 0 says that it is that of now.
void set_closure_version(int64_t type, int64_t version) {
    if (type >= closure_versions.count) {
        int64_t count = type + 1024;
        closure_versions.items = reallocate(closure_versions.items, count * sizeof *closure_versions.items);
        memset(closure_versions.items + closure_versions.count, 0, (count - closure_versions.count) * sizeof *closure_versions.items);
        closure_versions.count = count;
    }
    closure_versions.items[type] = (int32_t)version;
}

// Forgets what the process computed from the old table: the selections of the open calls, and the numbers of the types that the run looked up.
void forget_old_program(void) {
    clear_selections();
    forget_known_types();
    forget_frames();
}

// The value of a constant in a table, or the number of its version before the first use.
int64_t get_constant_entry(int64_t table, int64_t slot) { return (int64_t)get_constant_list((char **)table)[slot]; }

void set_constant_entry(int64_t table, int64_t slot, int64_t entry) { get_constant_list((char **)table)[slot] = (char *)entry; }
