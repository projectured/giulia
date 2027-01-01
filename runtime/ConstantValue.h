// The values of the computed constants. `Machine.c` includes this file after the functions that walk through a value.
//
// `const WHITE = make_color(255, 255, 255)` is a method that the compiler makes, `value WHITE()`, and the run calls it at the first use. The method gives its value
// to `keep_constant`, which copies all that the value reaches into memory that belongs to the constants alone. After the copy, this memory is read-only, so a
// write into a part of a constant is a fault of the processor, whose handler ends the run and names the constant.
//
// The copies of a constant lie one after the other behind an entry with its slot, and the constants in the order of their computations. An array gets the room of its elements, so each growth of it is a write into the array. A
// value outside of the memory of the run stays where it is: a symbol, a constant of the code, or a part of another constant. A search for free memory reads no
// constant, because a copy has no pointer into the memory of the run.
//
// A run without pages has its values in one region, and a traced run in two (`ConstantValues`).
//
// An instance can forget a value, because an update changed the code of its computation. The next use computes it again, and the old copies stay where they are: a
// variable of the instance can hold a part of them.
//
// The time limit can end a run in the middle of a copy. The start of the next run makes the pages of this copy read-only, and the next copy starts with empty places.

static char *round_down_to_system_page(const char *address) { return (char *)((uintptr_t)address & -(uintptr_t)SYSTEM_PAGE); }

static void protect_constants(char *start, char *end, int protection) {
    if (end > start && mprotect(start, end - start, protection) < 0) fail("cannot change the memory of the constants");
}

// The place of a copy has 32 bits.
static const size_t CONSTANT_LIMIT = (size_t)8 << 32;

// Gives a machine the list of the constants of a table.
void map_constants(Machine *machine, char **table, int index) {
    machine->constant_values->tables[index] = table;
    machine->constants = get_constant_list(table);
}

// Gives the entry of a constant in each table of a run where it is `old` another value. A run whose program changed has the tables of its older versions too.
static void change_constant_entries(ConstantValues *constants, int64_t slot, const char *old, bool is_each, char *value) {
    for (int index = 0; index < 2; index++) {
        if (!constants->tables[index]) continue;
        char **entry = get_constant_list(constants->tables[index]) + slot;
        if (is_each || *entry == old) *entry = value;
    }
    if (constants != &main_constant_values) return;
    for (int64_t index = 0; index < version_tables.count; index++) {
        char **entry = get_constant_list(version_tables.items[index].table) + slot;
        if (is_each || *entry == old) *entry = value;
    }
}

// Says how much memory the run of the machine of this process can use. The constants can take a quarter of it.
static void prepare_constants(size_t size, uint32_t *places) {
    main_constant_values.regions[0] = &machine;
    main_constant_values.size = size / 4 < CONSTANT_LIMIT ? size / 4 & -(size_t)SYSTEM_PAGE : CONSTANT_LIMIT;
    main_constant_values.places = places;
    main_constant_values.place_size = size / 2;
}

// Makes the open pages read-only.
static RARE void close_open_constants(ConstantValues *constants) {
    protect_constants(constants->open_start, constants->open_end, PROT_READ);
    constants->open_start = constants->open_end = NULL;
}

void close_constants(ConstantValues *constants) {
    if (__builtin_expect(constants->open_start != NULL, 0)) close_open_constants(constants);
}

// The end of the values of a machine.
static char *get_run_end(const Machine *run) { return has_pages(run) ? get_page_start(memory.page_count) : run->next; }

// The place for the copy of a value, or NULL when the value does not lie in the memory of the run.
static RARE uint32_t *find_copy_place(const ConstantValues *constants, const char *value) {
    const char *start = value - HEADER_SIZE;
    for (int index = 0; index < 2; index++) {
        const Machine *run = constants->regions[index];
        if (run && start >= run->region && start < get_run_end(run))
            return constants->places + (index * MEMORY_LIMIT + (start - run->region)) / 8;
    }
    return NULL;
}

static char *allocate_constant(char **table, ConstantValues *constants, int64_t size) {
    if (size > constants->open_end - constants->next) stop(table, FAULT_MEMORY, 0, 0);
    char *copy = constants->next;
    constants->next += size;
    return copy;
}

// The copy of a value, or the value itself when it does not lie in the memory of the run. The pointers of a new copy still name values of the run.
static RARE char *copy_into_constant(char **table, ConstantValues *constants, char *value) {
    uint32_t *place = find_copy_place(constants, value);
    if (!place) return value;
    if (!*place) {
        int64_t size = get_value_size(table, value);
        char *copy = allocate_constant(table, constants, size) + HEADER_SIZE;
        memcpy(copy - HEADER_SIZE, value - HEADER_SIZE, size);
        // The address that C has is that of the first value.
        clear_c_address_bit(copy);
        *place = (copy - constants->memory) / 8;
    }
    return constants->memory + (int64_t)*place * 8;
}

// Copies what a copy points to. An array gets a block with its elements alone, which is the next copy with pointers.
static void copy_kept_parts(char **table, ConstantValues *constants, int64_t slot, char *copy) {
    int32_t type = get_type(copy);
    const TypeDescription *description = find_description(table, type < 0 ? -type : type, copy);
    char *data = copy;
    int64_t count = 1;
    if (type < 0) {
        data = copy + ELEMENTS_START - HEADER_SIZE;
        count = *(const int64_t *)copy;
    } else if (description->kind == DESCRIPTION_ARRAY) {
        Array *array = (Array *)copy;
        if (!find_copy_place(constants, array->elements - 8)) return;
        int64_t size = array->count * description->size;
        int64_t *block = (int64_t *)allocate_constant(table, constants, round_size(ELEMENTS_START + size));
        block[0] = -(int64_t)type;
        memcpy(block + 2, array->elements, size);
        array->elements = (char *)(block + 2);
        set_room(array, array->count);
        return;
    } else if (description->kind == DESCRIPTION_TUPLE) {
        TuplePart part = {.tuple = (const Tuple *)copy};
        for (char **place; (place = find_next_pointer(table, &part));) *place = copy_into_constant(table, constants, *place);
        return;
    } else if (description->kind == DESCRIPTION_TEXT) {
        return;
    } else if (description->kind == DESCRIPTION_TASK && !((const Task *)copy)->is_ended) {
        stop(table, FAULT_CONSTANT, slot, CONSTANT_HAS_TASK);
    }
    for (int64_t element = 0; element < count; element++)
        for (int64_t index = 0; index < description->place_count; index++) {
            char **place = (char **)(data + element * description->size + description->places[index]);
            *place = copy_into_constant(table, constants, *place);
        }
}

static void clear_copy_places(const ConstantValues *constants) { madvise((void *)constants->places, constants->place_size, MADV_DONTNEED); }

static char *copy_constant(char **table, ConstantValues *constants, int64_t slot, char *value) {
    if (!constants->memory) constants->memory = constants->end = map_memory(constants->size, PROT_READ, MAP_PRIVATE | MAP_NORESERVE);
    clear_copy_places(constants);
    ConstantEntry *entry = (ConstantEntry *)constants->end;
    // The copies need no more memory than the values of the run.
    int64_t size = sizeof *entry, rest = constants->memory + constants->size - constants->end;
    for (int index = 0; index < 2; index++)
        if (constants->regions[index]) size += get_run_end(constants->regions[index]) - constants->regions[index]->region;
    constants->next = constants->end;
    constants->open_start = round_down_to_system_page(constants->end);
    constants->open_end = constants->end + (size < rest ? size : rest);
    protect_constants(constants->open_start, constants->open_end, PROT_READ | PROT_WRITE);
    allocate_constant(table, constants, sizeof *entry);
    char *copy = copy_into_constant(table, constants, value);
    for (char *part = (char *)(entry + 1) + HEADER_SIZE; part < constants->next; part += get_value_size(table, part)) copy_kept_parts(table, constants, slot, part);
    *entry = (ConstantEntry){slot, constants->next};
    constants->end = constants->next;
    close_constants(constants);
    clear_copy_places(constants);
    return copy;
}

// The end of the computation of a constant. Another task can have ended the same computation before, and then its value stays.
static RARE char *keep_constant(char **table, int64_t slot, char *value) {
    Machine *run = get_machine(table);
    ConstantValues *constants = run->constant_values;
    const ConstantRecord *record = run->active_constants;
    char **entry = get_constant_list(table) + slot;
    if (!is_constant_value(*entry)) {
        char *copy = copy_constant(table, constants, slot, value);
        // The time limit can stop the run here. A value without an entry must not stay.
        __atomic_signal_fence(__ATOMIC_SEQ_CST);
        change_constant_entries(constants, slot, *entry, false, copy);
    }
    run->active_constants = record->outer;
    // Both traced runs need the same places in the outer region, and only one of them can have computed the constant there.
    if (run == constants->regions[0] && constants->regions[1]) {
        memset(record->next, 0, run->next - record->next);
        run->next = record->next;
    }
    return *entry;
}

// The slot of the constant that has the value at an address, or 0.
RARE int64_t find_constant_slot(const ConstantValues *constants, const char *address) {
    if (address < constants->memory || address >= constants->end) return 0;
    const ConstantEntry *entry = (const ConstantEntry *)constants->memory;
    while (address >= entry->end) entry = (const ConstantEntry *)entry->end;
    return entry->slot;
}

// Writes the flags of a value that lies in the memory of the constants: `objectid` gives an object its number at the first ask, and this is no change of the constant.
static RARE void write_constant_flags(ConstantValues *constants, char *value, uint32_t flags) {
    uint32_t *place = get_flags(value);
    if (value >= constants->memory && value < constants->next) {
        constants->open_start = round_down_to_system_page((const char *)place);
        constants->open_end = constants->open_start + SYSTEM_PAGE;
        protect_constants(constants->open_start, constants->open_end, PROT_READ | PROT_WRITE);
    }
    *place = flags;
    close_constants(constants);
}

// Forgets each value, so that the next run computes it again.
void clear_constants(ConstantValues *constants) {
    for (const char *entry = constants->memory; entry < constants->end; entry = ((const ConstantEntry *)entry)->end)
        change_constant_entries(constants, ((const ConstantEntry *)entry)->slot, NULL, true, NULL);
    close_constants(constants);
    if (constants->next == constants->memory) return;
    madvise(constants->memory, constants->next - constants->memory, MADV_DONTNEED);
    constants->end = constants->next = constants->memory;
}

bool has_constant_value(int64_t slot) { return main_constant_values.tables[0] && is_constant_value(get_constant_list(main_constant_values.tables[0])[slot]); }

// Forgets the value of one constant, so that the next use computes it again.
void forget_constant_value(int64_t slot) {
    if (has_constant_value(slot)) get_constant_list(main_constant_values.tables[0])[slot] = NULL;
}

// Writes the fault of a write into a constant, or gives false when no constant lies at the address. `instruction` wrote, and `stack` is the stack pointer there. The
// function of the machine that wrote was called last, so its caller is known too.
RARE bool write_constant_fault(const Program *program, const char *address, const char *instruction, const char *const *stack) {
    int64_t slot = find_constant_slot(machine.constant_values, address);
    if (!slot) return false;
    thrown_calls.count = 0;
    if (is_program_code(program, instruction)) add_calls(&thrown_calls, instruction, false, stack, NULL);
    else list_thrown_calls(NULL);
    write_fault(program->table, FAULT_CONSTANT, slot, CONSTANT_IS_WRITTEN);
    return true;
}
