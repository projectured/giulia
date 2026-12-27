// The values of the computed constants. `Machine.c` includes this file after the functions that walk through a value.
//
// `const WHITE = make_color(255, 255, 255)` is a method that the compiler makes, `value WHITE()`, and the run calls it at the first use. The method gives its value
// to `keep_constant`, which copies all that the value reaches into memory that belongs to the constants alone. After the copy, this memory is read-only, so a
// write into a part of a constant is a fault of the processor, whose handler ends the run and names the constant.
//
// The copies lie one after the other in the order of their computations. An array gets the room of its elements, so each growth of it is a write into the array. A
// value outside of the memory of the run stays where it is: a symbol, a constant of the code, or a part of another constant. A search for free memory reads no
// constant, because a copy has no pointer into the memory of the run.
//
// A run without pages has its values in one region, and a traced run in two (`ConstantValues`).
//
// An instance can forget a value, because an update changed the code of its computation. The next use computes it again, and the old copies stay where they are: a
// variable of the instance can hold a part of them.

// A value of the run and its copy. The rows are a table with free places, whose size is a power of 2.
typedef struct {
    const char *value;
    char *copy;
} CopiedValue;

static struct {
    CopiedValue *rows;
    char **work;                        // the copies whose pointers still name values of the run
    int64_t row_count, room, work_count, work_room;
} copying;

enum { FIRST_COPY_ROOM = 64, KEPT_COPY_ROOM = 1 << 12, CONSTANT_STEP = 1 << 16 };

static char *round_to_system_page(const char *address, bool is_up) {
    return (char *)(((uintptr_t)address + (is_up ? SYSTEM_PAGE - 1 : 0)) & -(uintptr_t)SYSTEM_PAGE);
}

static void protect_constants(char *start, char *end, int protection) {
    if (end > start && mprotect(start, end - start, protection) < 0) fail("cannot change the memory of the constants");
}

// Whether a value lies in the memory of the run, so that a constant needs a copy of it.
static bool is_run_value(const ConstantValues *constants, const char *value) {
    if (!constants->regions[0]) return is_value_in_pages(value);
    for (int index = 0; index < 2; index++) {
        const Machine *run = constants->regions[index];
        if (run && value >= run->region + HEADER_SIZE && value <= run->next) return true;
    }
    return false;
}

static CopiedValue *find_copy_row(const char *value) {
    uint64_t place = mix_word((uint64_t)(uintptr_t)value, 0);
    while (copying.rows[place &= copying.room - 1].value && copying.rows[place].value != value) place++;
    return &copying.rows[place];
}

static void grow_copy_rows(void) {
    CopiedValue *old = copying.rows;
    int64_t old_room = copying.room;
    copying.room = old_room ? 2 * old_room : FIRST_COPY_ROOM;
    copying.rows = allocate(copying.room, sizeof *copying.rows);
    for (int64_t index = 0; index < old_room; index++)
        if (old[index].value) *find_copy_row(old[index].value) = old[index];
    free(old);
}

// Gives memory for a copy. The pages from the first copy of the constant on stay open for the next one.
static char *allocate_constant(char **table, ConstantValues *constants, int64_t size) {
    if (size > constants->memory + constants->size - constants->next) stop(table, FAULT_MEMORY, 0, 0);
    char *copy = constants->next;
    constants->next += size;
    if (constants->next > constants->open_end) {
        char *start = constants->open_end, *end = round_to_system_page(constants->next + CONSTANT_STEP + (constants->next - constants->open_start), true);
        if (end > constants->memory + constants->size) end = constants->memory + constants->size;
        protect_constants(start, end, PROT_READ | PROT_WRITE);
        constants->open_end = end;
    }
    return copy;
}

// The copy of a value, or the value itself when it does not lie in the memory of the run. The pointers of a new copy wait in the work.
static char *copy_into_constant(char **table, ConstantValues *constants, char *value) {
    if (!is_run_value(constants, value)) return value;
    if (2 * copying.row_count >= copying.room) grow_copy_rows();
    CopiedValue *row = find_copy_row(value);
    if (row->value) return row->copy;
    int64_t size = get_value_size(table, value);
    char *copy = allocate_constant(table, constants, size) + HEADER_SIZE;
    memcpy(copy - HEADER_SIZE, value - HEADER_SIZE, size);
    // The address that C has is that of the first value.
    clear_c_address_bit(copy);
    *row = (CopiedValue){value, copy};
    copying.row_count++;
    if (copying.work_count == copying.work_room) {
        copying.work_room = 2 * copying.work_room + FIRST_COPY_ROOM;
        copying.work = reallocate(copying.work, copying.work_room * sizeof *copying.work);
    }
    copying.work[copying.work_count++] = copy;
    return copy;
}

static void copy_places(char **table, ConstantValues *constants, char *data, int64_t count, const TypeDescription *description) {
    for (int64_t element = 0; element < count; element++)
        for (int64_t index = 0; index < description->place_count; index++) {
            char **place = (char **)(data + element * description->size + description->places[index]);
            *place = copy_into_constant(table, constants, *place);
        }
}

// Gives the copy of an array a block with its elements alone.
static void copy_elements(char **table, ConstantValues *constants, Array *array, const TypeDescription *description) {
    if (!is_run_value(constants, array->elements - 8)) return;
    int64_t size = array->count * description->size;
    int64_t *block = (int64_t *)allocate_constant(table, constants, round_size(ELEMENTS_START + size));
    block[0] = -(int64_t)get_type(array);
    memcpy(block + 2, array->elements, size);
    array->elements = (char *)(block + 2);
    set_room(array, array->count);
    copy_places(table, constants, array->elements, array->count, description);
}

static void copy_kept_parts(char **table, ConstantValues *constants, int64_t slot, char *copy) {
    const TypeDescription *description = find_description(table, get_type(copy), copy);
    if (description->kind == DESCRIPTION_ARRAY) {
        copy_elements(table, constants, (Array *)copy, description);
    } else if (description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)copy};
        for (char **place; (place = find_next_pointer(table, &part));) *place = copy_into_constant(table, constants, *place);
    } else if (description->kind != DESCRIPTION_TEXT) {
        if (description->kind == DESCRIPTION_TASK && !((const Task *)copy)->is_ended) stop(table, FAULT_CONSTANT, slot, CONSTANT_HAS_TASK);
        copy_places(table, constants, copy, 1, description);
    }
}

static void clear_copy_rows(void) {
    if (copying.room > KEPT_COPY_ROOM) {
        free(copying.rows);
        copying.rows = NULL;
        copying.room = 0;
    }
    if (copying.row_count > 0 && copying.rows) memset(copying.rows, 0, copying.room * sizeof *copying.rows);
    copying.row_count = copying.work_count = 0;
}

static char *copy_constant(char **table, ConstantValues *constants, int64_t slot, char *value) {
    if (!constants->memory) {
        constants->size = MEMORY_LIMIT;
        constants->memory = constants->next = map_memory(constants->size, PROT_READ, MAP_PRIVATE | MAP_NORESERVE);
    }
    clear_copy_rows();                  // a run can end in the middle of a copy
    constants->next = constants->count ? (char *)constants->entries[constants->count - 1].end : constants->memory;
    constants->open_start = constants->open_end = round_to_system_page(constants->next, false);
    char *copy = copy_into_constant(table, constants, value);
    while (copying.work_count > 0) copy_kept_parts(table, constants, slot, copying.work[--copying.work_count]);
    protect_constants(constants->open_start, constants->open_end, PROT_READ);
    clear_copy_rows();
    return copy;
}

// The end of the computation of a constant. Another task can have ended the same computation before, and then its value stays.
static char *keep_constant(char **table, int64_t slot, char *value) {
    Machine *run = get_machine(table);
    ConstantValues *constants = run->constant_values;
    const ConstantRecord *record = run->active_constants;
    if (!constants->values[slot]) {
        if (constants->count == SCOPED_ROOM) stop(table, FAULT_MEMORY, 0, 0);
        char *copy = copy_constant(table, constants, slot, value);
        constants->entries[constants->count++] = (ConstantEntry){slot, constants->next};
        constants->values[slot] = copy;
    }
    run->active_constants = record->outer;
    // Both traced runs need the same places in the outer region, and only one of them can have computed the constant there.
    if (run == constants->regions[0] && constants->regions[1]) {
        memset(record->next, 0, run->next - record->next);
        run->next = record->next;
    }
    return constants->values[slot];
}

// The slot of the constant that has the value at an address, or 0.
int64_t find_constant_slot(const ConstantValues *constants, const char *address) {
    if (!constants->memory || address < constants->memory || address >= constants->next) return 0;
    int64_t first = 0, last = constants->count - 1;
    while (first < last) {
        int64_t middle = (first + last) / 2;
        if (address < constants->entries[middle].end) last = middle;
        else first = middle + 1;
    }
    return first < constants->count && address < constants->entries[first].end ? constants->entries[first].slot : 0;
}

// Writes the flags of a value that lies in the memory of the constants: `objectid` gives an object its number at the first ask, and this is no change of the constant.
static void write_constant_flags(const ConstantValues *constants, char *value, uint32_t flags) {
    uint32_t *place = get_flags(value);
    bool is_constant = find_constant_slot(constants, value) != 0;
    char *start = round_to_system_page((const char *)place, false);
    if (is_constant) protect_constants(start, start + SYSTEM_PAGE, PROT_READ | PROT_WRITE);
    *place = flags;
    if (is_constant) protect_constants(start, start + SYSTEM_PAGE, PROT_READ);
}

// Forgets each value, so that the next run computes it again. A run that ended in the middle of a copy left open pages.
void clear_constants(ConstantValues *constants) {
    for (int64_t index = 0; index < constants->count; index++) constants->values[constants->entries[index].slot] = NULL;
    constants->count = 0;
    if (!constants->memory) return;
    char *end = constants->open_end > constants->next ? constants->open_end : round_to_system_page(constants->next, true);
    if (end == constants->memory) return;
    protect_constants(constants->memory, end, PROT_READ);
    madvise(constants->memory, end - constants->memory, MADV_DONTNEED);
    constants->next = constants->open_start = constants->open_end = constants->memory;
}

bool has_constant_value(int64_t slot) { return main_constant_values.values[slot] != NULL; }

// Forgets the value of one constant, so that the next use computes it again.
void forget_constant_value(int64_t slot) { main_constant_values.values[slot] = NULL; }

// Writes the fault of a write into a constant, or gives false when no constant lies at the address. `instruction` wrote, and `stack` is the stack pointer there. The
// function of the machine that wrote was called last, so its caller is known too.
bool write_constant_fault(const Program *program, const char *address, const char *instruction, const char *const *stack) {
    int64_t slot = find_constant_slot(machine.constant_values, address);
    if (!slot) return false;
    thrown_calls.count = 0;
    if (is_program_code(program, instruction)) add_calls(&thrown_calls, instruction, false, stack, NULL);
    else list_thrown_calls(NULL);
    write_fault(program->table, FAULT_CONSTANT, slot, CONSTANT_IS_WRITTEN);
    return true;
}
