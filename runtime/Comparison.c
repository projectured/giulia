// Compares the memory of two runs of a test, and describes values.
//
// Both runs had the same memory before a call of a changed function. So after it, only the places that the call wrote can differ, and
// what it gave. An object outside of the changed calls lies at the same place of its region in both runs. An object in a changed call has
// a partner, which the comparison finds when it reaches the object for the first time. Then it compares all that the object holds.

#include "TracedRun.h"
#include <inttypes.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>

// Two objects that must hold the same, with their type.
typedef struct {
    char *object, *other;
    int64_t type;
} Pair;

// A way into a value: the first `number` bytes of `name`, which are the name of a field or of a part of a tuple, or the number of an element or of a part when
// `name` is NULL.
typedef struct {
    const char *name;
    int64_t number;
} Step;

enum { STEP_LIMIT = 100, VISIT_LIMIT = 1 << 20, ELEMENT_LIMIT = 8, TEXT_ROOM = 24 };

static const Side *before, *now;        // the runs that are compared
static int64_t type_limit;              // the largest number of a type
static Pair *pairs;
static int64_t pair_count, pair_room;

// The first place that differs. `object` holds it, or it is a part of the value with the name `root` when `object` is NULL.
static struct {
    const char *root;
    char *object, *other_object;
    int64_t object_type;
    Step steps[STEP_LIMIT];
    int64_t step_count;
    int64_t type, other_type;
    const char *value, *other;
    bool is_length;                     // two arrays with other numbers of elements
    char text[TEXT_ROOM], other_text[TEXT_ROOM];        // of something that is no value of the program, or ""
    const FileDifference *file;         // of the bytes of a file, or NULL
} difference;

// ---------------------------------------------------------------------------------------------------------------------------- types

// Whether a value of a type holds its fields itself. The value of another type is a number or an address.
static bool has_inner_fields(const Type *type) {
    return type->kind == TYPE_STRUCT || type->kind == TYPE_FUNCTION || type->kind == TYPE_TUPLE || type->kind == TYPE_NAMED_TUPLE;
}

static bool is_open_tuple(enum TypeKind kind) { return kind == TYPE_OPEN_TUPLE || kind == TYPE_OPEN_NAMED_TUPLE; }

static void compute_size(SideInput *input, Type *type) {
    static const int64_t SIZES[] = {[TYPE_NOTHING] = 0, [TYPE_INT] = 8, [TYPE_UINT8] = 1, [TYPE_INT32] = 4, [TYPE_UINT32] = 4, [TYPE_UINT64] = 8,
                                    [TYPE_INT8] = 1, [TYPE_INT16] = 2, [TYPE_UINT16] = 2, [TYPE_FLOAT64] = 8, [TYPE_FLOAT32] = 4, [TYPE_CHAR] = 4, [TYPE_SYMBOL] = 8,
                                    [TYPE_BOOL] = 1,
                                    [TYPE_TEXT] = 8, [TYPE_POINTER] = 8, [TYPE_ARRAY] = 8, [TYPE_MUTABLE_STRUCT] = 8, [TYPE_OPEN] = 8, [TYPE_DATA_TYPE] = 8,
                                    [TYPE_OPEN_TUPLE] = 8, [TYPE_OPEN_NAMED_TUPLE] = 8, [TYPE_VAL] = 8};
    if (type->alignment != 0) return;
    type->alignment = 1;
    int64_t offset = 0;
    for (int64_t place = 0; place < type->field_count; place++) {
        int64_t index = type->order ? type->order[place] - 1 : place;
        Type *field_type = &input->types[type->fields[index].type];
        // A struct that can change can hold itself, so its own size is not needed here.
        if (field_type->kind != TYPE_MUTABLE_STRUCT) compute_size(input, field_type);
        bool is_address = field_type->kind == TYPE_MUTABLE_STRUCT;
        int64_t size = is_address ? 8 : field_type->size, alignment = is_address ? 8 : field_type->alignment;
        offset = (offset + alignment - 1) & -alignment;
        type->fields[index].offset = offset;
        offset += size;
        if (alignment > type->alignment) type->alignment = alignment;
    }
    type->size = (offset + type->alignment - 1) & -type->alignment;
    if (!has_inner_fields(type)) {
        type->size = SIZES[type->kind];
        type->alignment = type->size ? type->size : 1;
    }
}

// Finds the size of each type and the place of each field, as LLVM does it.
void prepare_types(SideInput *input, int64_t slot_count) {
    type_limit = slot_count;
    for (int64_t number = 1; number <= slot_count; number++)
        if (input->types[number].kind) compute_size(input, &input->types[number]);
    for (int64_t slot = 1; slot <= slot_count; slot++) {
        input->signatures[slot].arguments.kind = TYPE_STRUCT;
        compute_size(input, &input->signatures[slot].arguments);
    }
}

static bool has_same_name(const Field *field, const Field *other) {
    return field->name->count == other->name->count && memcmp(field->name->bytes, other->name->bytes, field->name->count) == 0;
}

// Finds each field in the same struct of the other program. An argument of a function has the same place there.
void connect_types(SideInput *input, SideInput *other, int64_t slot_count) {
    for (int64_t number = 1; number <= slot_count; number++) {
        Type *type = &input->types[number], *other_type = &other->types[number];
        for (int64_t index = 0; index < type->field_count; index++) {
            type->fields[index].other = -1;
            for (int64_t other_index = 0; other_index < other_type->field_count; other_index++)
                if (has_same_name(&type->fields[index], &other_type->fields[other_index])) type->fields[index].other = other_index;
        }
        Type *arguments = &input->signatures[number].arguments;
        for (int64_t index = 0; index < arguments->field_count; index++) arguments->fields[index].other = index;
    }
}

// The type of the value in a place of an open type, and the place of the value as one of its type, as `runtime/Print.c` reads them: the place
// holds the address of the value, and the 8 bytes before the value start with the number of its type. A text, an array, a struct that can change and a
// tuple are this address, and the value of another type is in a box at it.
static int64_t get_open_type(const char *address) { return *(const int32_t *)(address - HEADER_SIZE); }

static int64_t read_open_value(const SideInput *input, const char *place, const char **value) {
    const char *address = *(char *const *)place;
    int64_t type = get_open_type(address);
    if (type < 1 || type > type_limit || !input->types[type].kind) fail("a value has a type that the request does not name");
    enum TypeKind kind = input->types[type].kind;
    *value = kind == TYPE_TEXT || kind == TYPE_ARRAY || kind == TYPE_MUTABLE_STRUCT || is_open_tuple(kind) ? place : address;
    return type;
}

// Whether the program did not write an element of an array or a field yet: the address in it is 0. In a struct or a tuple that lies there, each address is 0 then.
// The result of a function that gave no value is the address 0 too.
static bool is_undefined(const SideInput *input, int64_t type_number, const char *value) {
    const Type *type = &input->types[type_number];
    switch (type->kind) {
    case TYPE_TEXT: case TYPE_ARRAY: case TYPE_MUTABLE_STRUCT: case TYPE_SYMBOL: case TYPE_DATA_TYPE: case TYPE_OPEN: case TYPE_OPEN_TUPLE: case TYPE_OPEN_NAMED_TUPLE: return !*(char *const *)value;
    case TYPE_STRUCT: case TYPE_FUNCTION: case TYPE_TUPLE: case TYPE_NAMED_TUPLE:
        for (int64_t index = 0; index < type->shown_count; index++)
            if (is_undefined(input, type->fields[index].type, value + type->fields[index].offset)) return true;
        return false;
    default: return false;
    }
}

// One part in a walk over the parts of a tuple in a place of an open type, as `find_next_part` in `runtime/Machine.c` finds them.
typedef struct {
    const Tuple *tuple;
    int64_t index;                      // of the part, from 1 on
    int64_t type;
    const char *value;
    int64_t end;                        // the bytes from the start of the tuple to the end of the part
    const char *names;                  // the names of the parts after it, such as `width,height`, or NULL in a tuple without names
    Step step;                          // the way to the part
} OpenPart;

static bool find_next_open_part(const SideInput *input, OpenPart *part) {
    const Tuple *tuple = part->tuple;
    if (part->index == tuple->count) return false;
    if (part->index == 0) part->end = (int64_t)sizeof(Tuple) + tuple->count * (int64_t)sizeof(int32_t);
    part->type = tuple->types[part->index++];
    if (part->type < 1 || part->type > type_limit || !input->types[part->type].kind) fail("a value has a type that the request does not name");
    const Type *type = &input->types[part->type];
    int64_t place = (part->end + type->alignment - 1) & -type->alignment;
    part->value = (const char *)tuple + place;
    part->end = place + type->size;
    part->step = (Step){part->names, part->names ? (int64_t)strcspn(part->names, ",") : part->index};
    if (part->names) part->names += part->step.number + 1;
    return true;
}

// Starts a walk. In a tuple with names, it begins after the part with the names.
static OpenPart start_open_parts(const SideInput *input, enum TypeKind kind, const Tuple *tuple) {
    OpenPart part = {.tuple = tuple};
    if (kind == TYPE_OPEN_NAMED_TUPLE && find_next_open_part(input, &part)) part.names = (*(const Text *const *)part.value)->bytes;
    return part;
}

// The number of the type that a value of `DataType` is, which its description holds.
static int64_t read_data_type(const char *value) { return find_julia_part(*(const TypeDescription *const *)value)->type; }

// ----------------------------------------------------------------------------------------------------------------------- comparison

static bool is_inside(const Machine *machine, const char *address) { return address >= machine->region && address < machine->region + REGION_SIZE; }

static char **get_partner(const Side *side, const char *object) {
    return &side->partners[(object - side->inner_machine.machine.region) / 8];
}

// The address of the same object in the other run, or NULL when nothing outside of the changed calls reached the object.
static char *find_partner(const Side *side, const Side *other_side, char *object) {
    if (is_inside(&side->inner_machine.machine, object)) return *get_partner(side, object);
    return other_side->outer_machine.machine.region + (object - side->outer_machine.machine.region);
}

static bool set_difference(int64_t type, int64_t other_type, const char *value, const char *other) {
    difference.type = type;
    difference.other_type = other_type;
    difference.value = value;
    difference.other = other;
    difference.is_length = false;
    return false;
}

// A difference of something that is no value of the program, such as a number of tasks.
static bool set_text_difference(const char *text, const char *other) {
    snprintf(difference.text, sizeof difference.text, "%s", text);
    snprintf(difference.other_text, sizeof difference.other_text, "%s", other);
    return false;
}

static void add_step(Step step) {
    if (difference.step_count == STEP_LIMIT) fail("a struct holds too many others");
    difference.steps[difference.step_count++] = step;
}

static bool compare_texts(const Text *text, const Text *other) {
    if (text == other) return true;
    bool is_inner = is_inside(&before->inner_machine.machine, text->bytes) && is_inside(&now->inner_machine.machine, other->bytes);
    if (is_inner && *get_partner(before, (const char *)text) == (const char *)other) return true;
    if (text->count != other->count || memcmp(text->bytes, other->bytes, text->count) != 0) return false;
    // A text does not change, so the next comparison of these two needs no look at the bytes.
    if (is_inner) *get_partner(before, (const char *)text) = (char *)other;
    return true;
}

// A program of the language can see whether two names mean the same object, because a change through one name shows through the other. So an
// object has one partner.
static bool match_objects(int64_t type, char *object, char *other) {
    bool is_inner = is_inside(&before->inner_machine.machine, object);
    if (is_inner != is_inside(&now->inner_machine.machine, other)) return false;
    if (!is_inner) return find_partner(before, now, object) == other;
    char **partner = get_partner(before, object), **other_partner = get_partner(now, other);
    if (*partner || *other_partner) return *partner == other && *other_partner == object;
    *partner = other;
    *other_partner = object;
    if (pair_count == pair_room) pairs = reallocate(pairs, (pair_room = 2 * pair_room + 100) * sizeof *pairs);
    pairs[pair_count++] = (Pair){object, other, type};
    return true;
}

static bool compare_value(int64_t type_number, int64_t other_number, const char *value, const char *other);

static Step make_name_step(const Text *name) { return (Step){name->bytes, name->count}; }

static Step make_field_step(const Type *type, int64_t index) {
    return type->kind == TYPE_TUPLE ? (Step){NULL, index + 1} : make_name_step(type->fields[index].name);
}

static bool compare_field(const Type *type, const Type *other_type, int64_t index, const char *value, const char *other) {
    const Field *field = &type->fields[index];
    if (field->other < 0) return true;
    const Field *other_field = &other_type->fields[field->other];
    add_step(make_field_step(type, index));
    if (!compare_value(field->type, other_field->type, value + field->offset, other + other_field->offset)) return false;
    difference.step_count--;
    return true;
}

static bool compare_fields(const Type *type, const Type *other_type, const char *value, const char *other) {
    for (int64_t index = 0; index < type->shown_count; index++)
        if (!compare_field(type, other_type, index, value, other)) return false;
    return true;
}

static bool compare_open_parts(OpenPart part, OpenPart other_part) {
    while (find_next_open_part(before->input, &part) && find_next_open_part(now->input, &other_part)) {
        add_step(part.step);
        if (!compare_value(part.type, other_part.type, part.value, other_part.value)) return false;
        difference.step_count--;
    }
    return true;
}

static bool compare_value(int64_t type_number, int64_t other_number, const char *value, const char *other) {
    const Type *type = &before->input->types[type_number], *other_type = &now->input->types[other_number];
    bool is_same = false, is_missing = is_undefined(before->input, type_number, value), is_other_missing = is_undefined(now->input, other_number, other);
    if (is_missing || is_other_missing) {
        is_same = type_number == other_number && is_missing && is_other_missing;
    } else if (type_number == other_number && type->kind == other_type->kind) {
        switch (type->kind) {
        case TYPE_NOTHING: is_same = true; break;
        case TYPE_TEXT: is_same = compare_texts(*(Text **)value, *(Text **)other); break;
        case TYPE_STRUCT: case TYPE_FUNCTION: case TYPE_TUPLE: case TYPE_NAMED_TUPLE: return compare_fields(type, other_type, value, other);
        // Both programs have one symbol for the same names.
        case TYPE_OPEN_TUPLE: case TYPE_OPEN_NAMED_TUPLE: {
            OpenPart part = start_open_parts(before->input, type->kind, *(Tuple **)value);
            OpenPart other_part = start_open_parts(now->input, type->kind, *(Tuple **)other);
            if (part.tuple->count == other_part.tuple->count && part.names == other_part.names) return compare_open_parts(part, other_part);
            break;
        }
        case TYPE_ARRAY: is_same = match_objects(type_number, *(char **)value, *(char **)other); break;
        case TYPE_MUTABLE_STRUCT: is_same = type->field_count == 0 || match_objects(type_number, *(char **)value, *(char **)other); break;
        // Two values of an open type are the same when they have one type and the same value of this type.
        case TYPE_OPEN: {
            const char *open_value, *open_other;
            int64_t value_type = read_open_value(before->input, value, &open_value);
            int64_t other_value_type = read_open_value(now->input, other, &open_other);
            return compare_value(value_type, other_value_type, open_value, open_other);
        }
        case TYPE_DATA_TYPE: is_same = read_data_type(value) == read_data_type(other); break;
        default: is_same = memcmp(value, other, type->size) == 0;
        }
    }
    return is_same || set_difference(type_number, other_number, value, other);
}

static bool compare_element(const Type *type, const Type *other_type, const Array *array, const Array *other, int64_t index) {
    int64_t size = before->input->types[type->element].size, other_size = now->input->types[other_type->element].size;
    add_step((Step){NULL, index});
    if (!compare_value(type->element, other_type->element, array->elements + (index - 1) * size, other->elements + (index - 1) * other_size)) return false;
    difference.step_count--;
    return true;
}

// Gives an array that dropped some elements a smaller number of them. Only the growth of the array reads the number in a traced run, and it moves the array.
static void set_dropped(Array *array, int64_t dropped) {
    ((int64_t *)array->elements)[-1] = dropped > 0 ? -dropped : array->room;
}

static bool compare_lengths(int64_t type, Array *array, Array *other) {
    if (array->count != other->count) {
        set_difference(type, type, NULL, NULL);
        difference.is_length = true;
        return false;
    }
    // The room can differ when a changed function added elements and removed them again, and the number of the dropped elements when it took the first elements
    // away in another way. The rest of the program must ask for the same room at the same time in both runs, so that its memory has the same places.
    if (array->room > other->room) array->room = other->room;
    other->room = array->room;
    const int64_t dropped = get_dropped(array), other_dropped = get_dropped(other);
    if (dropped > other_dropped) set_dropped(array, other_dropped);
    if (other_dropped > dropped) set_dropped(other, dropped);
    return true;
}

static bool is_plain(const Type *type) { return type->kind >= TYPE_INT && type->kind <= TYPE_BOOL; }

static bool compare_elements(int64_t type_number, Array *array, Array *other) {
    const Type *type = &before->input->types[type_number], *other_type = &now->input->types[type_number];
    const Type *element = &before->input->types[type->element];
    int64_t count = array->count < other->count ? array->count : other->count;
    bool is_same = is_plain(element) && count > 0 && memcmp(array->elements, other->elements, count * element->size) == 0;
    for (int64_t index = 1; index <= count && !is_same; index++)
        if (!compare_element(type, other_type, array, other, index)) return false;
    return compare_lengths(type_number, array, other);
}

// Two values of an open type, or NULL for no value.
static bool compare_open_values(char *const *value, char *const *other) {
    if (!*value || !*other) return *value == *other || set_text_difference(*value ? "a value" : "no value", *other ? "a value" : "no value");
    const char *open_value, *open_other;
    int64_t type = read_open_value(before->input, (const char *)value, &open_value);
    int64_t other_type = read_open_value(now->input, (const char *)other, &open_other);
    return compare_value(type, other_type, open_value, open_other);
}

static void start_object(char *object, char *other, int64_t type) {
    difference.text[0] = difference.other_text[0] = 0;
    difference.file = NULL;
    difference.object = object;
    difference.other_object = other;
    difference.object_type = type;
    difference.step_count = 0;
}

static void start_root(const char *name) {
    start_object(NULL, NULL, 0);
    difference.root = name;
}

static bool compare_task_field(const char *name, char *const *value, char *const *other) {
    add_step((Step){name, strlen(name)});
    if (!compare_open_values(value, other)) return false;
    difference.step_count--;
    return true;
}

// The function of a task and what it gave. A program sees them when the task runs, and by `fetch`.
static bool compare_tasks(const Task *task, const Task *other) {
    return compare_task_field("code", &task->code, &other->code) && compare_task_field("result", &task->result, &other->result);
}

static bool compare_pair(Pair pair) {
    const Type *type = &before->input->types[pair.type], *other_type = &now->input->types[pair.type];
    start_object(pair.object, pair.other, pair.type);
    if (type->kind == TYPE_ARRAY) return compare_elements(pair.type, (Array *)pair.object, (Array *)pair.other);
    if (!compare_fields(type, other_type, pair.object, pair.other)) return false;
    return pair.type != get_task_type(&before->tasks) || compare_tasks((const Task *)pair.object, (const Task *)pair.other);
}

// Compares a place that the run of one side wrote.
static bool compare_write(const Side *side, const Write *write) {
    char *other = find_partner(side, side == before ? now : before, write->object);
    const Type *type = &before->input->types[write->type], *other_type = &now->input->types[write->type];
    if (!other || type->kind != other_type->kind) return true;
    char *object = side == before ? write->object : other;
    if (side == now) other = write->object;
    start_object(object, other, write->type);
    if (type->kind == TYPE_MUTABLE_STRUCT) {
        int64_t index = side == before ? write->index - 1 : other_type->fields[write->index - 1].other;
        return index < 0 || compare_field(type, other_type, index, object, other);
    }
    Array *array = (Array *)object, *other_array = (Array *)other;
    if (write->index < 0) return compare_elements(write->type, array, other_array);
    if (write->index > 0 && write->index <= array->count && write->index <= other_array->count &&
        !compare_element(type, other_type, array, other_array, write->index)) return false;
    return compare_lengths(write->type, array, other_array);
}

static bool compare_effects(const Side *side) {
    for (int64_t index = 0; index < side->write_count; index++)
        if (!compare_write(side, &side->writes[index])) return false;
    return true;
}

// ---------------------------------------------------------------------------------------------------------------------------- tasks
//
// The process holds the tasks that can run, and no program writes them. But they are a part of what a call did: which tasks go on after it, and the value
// that each of them gets as the end of its wait.

// The places that hold the tasks: that of the next task, and then those of the line.
static Task *const *get_first_place(const Side *side) { return side->next_task ? &side->next_task : &side->tasks.first; }
static Task *const *get_next_place(const Side *side, Task *const *place) { return place == &side->next_task ? &side->tasks.first : &(*place)->next; }

static int64_t count_tasks(const Side *side) {
    int64_t count = 0;
    for (Task *const *place = get_first_place(side); *place; place = get_next_place(side, place)) count++;
    return count;
}

// Two different tasks have the names of their functions in the report. The first task has none.
static bool set_task_difference(const Task *task, const Task *other) {
    if (!task->code || !other->code) return set_text_difference(task->code ? "another task" : "the test", other->code ? "another task" : "the test");
    const char *code, *other_code;
    int64_t type = read_open_value(before->input, (const char *)&task->code, &code), other_type = read_open_value(now->input, (const char *)&other->code, &other_code);
    return set_difference(type, other_type, code, other_code);
}

static bool compare_lines(void) {
    start_root("the number of the tasks that can run");
    int64_t count = count_tasks(before), other_count = count_tasks(now);
    if (count != other_count) {
        char text[TEXT_ROOM], other_text[TEXT_ROOM];
        snprintf(text, sizeof text, "%" PRId64, count);
        snprintf(other_text, sizeof other_text, "%" PRId64, other_count);
        return set_text_difference(text, other_text);
    }
    Task *const *place = get_first_place(before), *const *other_place = get_first_place(now);
    for (int64_t index = 1; index <= count; index++, place = get_next_place(before, place), other_place = get_next_place(now, other_place)) {
        Task *task = *place, *other = *other_place;
        start_root("the tasks that can run");
        add_step((Step){NULL, index});
        if (!match_objects(get_task_type(&before->tasks), (char *)task, (char *)other)) return set_task_difference(task, other);
        start_root("the values that the tasks get");
        add_step((Step){NULL, index});
        if (!compare_open_values(&task->given, &other->given)) return false;
        if (task->is_exception != other->is_exception)
            return set_text_difference(task->is_exception ? "an exception" : "a value", other->is_exception ? "an exception" : "a value");
    }
    return true;
}

// ---------------------------------------------------------------------------------------------------------------------------- files

static bool compare_files(void) {
    static FileDifference file;
    if (!find_file_difference(&before->tasks, &now->tasks, &file)) return true;
    start_root(file.path);
    if (file.state) return set_text_difference(file.state, file.other_state);
    difference.file = &file;
    return false;
}

// Whether the tasks that give way wait for the same.
static bool compare_wait_places(const Task *task, const Task *other) {
    static const char *const NAMES[] = {[WAIT_NONE] = "nothing", [WAIT_LINE] = "its next turn", [WAIT_CONDITION] = "a condition", [WAIT_TASK] = "the end of a task",
                                        [WAIT_TIME] = "a time"};
    start_root("what the call waits for");
    if (task->wait != other->wait) return set_text_difference(NAMES[task->wait], NAMES[other->wait]);
    int64_t type = task->holder ? get_open_type(task->holder) : 0;
    return !task->holder || match_objects(type, task->holder, other->holder) || set_difference(type, type, (const char *)&task->holder, (const char *)&other->holder);
}

// Compares two values, all that they hold, the places that the two runs wrote, the tasks that can run, and the files. When nothing differs, the runs have the same
// memory. When something differs, the partners that this comparison found are no partners.
static bool compare_runs(Side *side, Side *other_side, bool is_same_value) {
    bool is_same = is_same_value && compare_effects(side) && compare_effects(other_side) && compare_lines() && compare_files();
    for (int64_t index = 0; is_same && index < pair_count; index++) is_same = compare_pair(pairs[index]);
    if (is_same) {
        side->write_count = other_side->write_count = 0;
        side->young = side->inner_machine.machine.next;
        other_side->young = other_side->inner_machine.machine.next;
    } else {
        for (int64_t index = 0; index < pair_count; index++) *get_partner(before, pairs[index].object) = *get_partner(now, pairs[index].other) = NULL;
    }
    return is_same;
}

static void start_comparison(const Side *side, const Side *other_side) {
    before = side;
    now = other_side;
    pair_count = 0;
    start_root("result");
}

static char *get_scoped_value(const Side *side, int64_t slot) { return side->scoped_values.values ? side->scoped_values.values[slot] : NULL; }

// Whether each scoped value that a `with` of one side gives a value is the same in both runs. A value of a `with` and the first value count as two values.
static bool compare_scoped_values(const Side *side) {
    for (int64_t index = 0; index < side->scoped_values.change_count; index++) {
        char *value = get_scoped_value(before, side->scoped_values.changes[index].slot), *other = get_scoped_value(now, side->scoped_values.changes[index].slot);
        if (!compare_open_values(&value, &other)) return false;
    }
    return true;
}

// Whether the innermost calls of both runs start with the same arguments, the same scoped values and the same memory.
bool compare_arguments(Side *side, Side *other_side) {
    start_comparison(side, other_side);
    const Call *call = side->call, *other = other_side->call;
    bool is_same = compare_fields(&side->input->signatures[call->slot].arguments, &other_side->input->signatures[other->slot].arguments,
                                  call->arguments, other->arguments);
    return compare_runs(side, other_side, is_same && compare_scoped_values(side) && compare_scoped_values(other_side));
}

// Whether the innermost calls of both runs, which end now, gave the same.
bool compare_results(Side *side, Side *other_side) {
    start_comparison(side, other_side);
    const Call *call = side->call, *other = other_side->call;
    return compare_runs(side, other_side, compare_value(side->input->signatures[call->slot].result, other_side->input->signatures[other->slot].result,
                                                        call->result, other->result));
}

// Whether the innermost changed calls of both runs, which give way to another task, did the same until now.
bool compare_waits(Side *side, Side *other_side) {
    start_comparison(side, other_side);
    return compare_runs(side, other_side, compare_wait_places(side->tasks.current->task, other_side->tasks.current->task));
}

// --------------------------------------------------------------------------------------------------------------------- descriptions

static bool is_inner_byte(char byte) { return (byte & 0xC0) == 0x80; }          // a byte inside of a character of UTF-8

void add_bytes(Description *description, const char *bytes, int64_t count) {
    if (description->is_full) return;
    if (count > DESCRIPTION_LIMIT - description->count) {
        count = DESCRIPTION_LIMIT - description->count;
        while (count > 0 && is_inner_byte(bytes[count])) count--;
        description->is_full = true;
    }
    memcpy(description->bytes + description->count, bytes, count);
    description->count += count;
    if (description->is_full) {
        memcpy(description->bytes + description->count, "…", strlen("…"));
        description->count += strlen("…");
    }
}

__attribute__((format(printf, 2, 3))) static void add_format(Description *description, const char *format, ...) {
    char text[100];
    va_list values;
    va_start(values, format);
    int count = vsnprintf(text, sizeof text, format, values);
    va_end(values);
    add_bytes(description, text, count);
}

static void add_name(Description *description, const Text *name) { add_bytes(description, name->bytes, name->count); }

// Adds the bytes from `start` on as they stand in a literal text, as many as have room. In an array of bytes, each byte that is no
// character of ASCII has its number.
static void add_literal(Description *description, const char *bytes, int64_t count, int64_t start, int64_t room, bool is_text) {
    enum { LEAST_ROOM = 12 };
    int64_t end = count - start <= room || count - start <= LEAST_ROOM ? count : start + (room > LEAST_ROOM ? room : LEAST_ROOM);
    while (is_text && end < count && is_inner_byte(bytes[end])) end--;
    add_format(description, "%s%s\"", start > 0 ? "…" : "", is_text ? "" : "b");
    for (int64_t index = start, size = 1; index < end; index += size) {
        char byte = bytes[index];
        for (size = 1; is_text && index + size < end && is_inner_byte(bytes[index + size]);) size++;
        if (byte == '\n') add_format(description, "\\n");
        else if (byte == '"' || byte == '\\' || byte == '$') add_format(description, "\\%c", byte);
        else if ((unsigned char)byte < ' ' || byte == 127 || (byte < 0 && !is_text)) add_format(description, "\\x%02x", (unsigned char)byte);
        else add_bytes(description, bytes + index, size);
    }
    add_format(description, "\"%s", end < count ? "…" : "");
}

// A large value must not hide the values after it. So `room` says how many bytes a description has, and each part gets its share.
// A number is always complete.
static void add_value(Description *description, const SideInput *input, int64_t type_number, const char *value, int64_t room);

// The start of a list of fields or of parts, or `(…)` when the room is too small for them.
static bool start_fields(Description *description, int64_t count, int64_t room) {
    enum { LEAST_ROOM = 4 };            // of a field
    bool has_room = count == 0 || room >= LEAST_ROOM * count;
    add_format(description, has_room ? "(" : "(…)");
    return has_room;
}

// Adds `width = ` before a part of a tuple with names.
static void add_part_name(Description *description, Step step) {
    if (!step.name) return;
    add_bytes(description, step.name, step.number);
    add_format(description, " = ");
}

static void add_fields(Description *description, const SideInput *input, const Type *type, const char *value, int64_t room) {
    int64_t end = description->count + room;
    if (!start_fields(description, type->shown_count, room)) return;
    bool is_first = true;
    for (int64_t index = 0; index < type->shown_count; index++) {
        // The closure of a call is an argument without a name, and the name of the call shows it.
        if (type->fields[index].name->count == 0) continue;
        if (!is_first) add_format(description, ", ");
        is_first = false;
        if (type->kind == TYPE_NAMED_TUPLE) add_part_name(description, make_field_step(type, index));
        add_value(description, input, type->fields[index].type, value + type->fields[index].offset,
                  (end - description->count) / (type->shown_count - index));
    }
    add_format(description, (type->kind == TYPE_TUPLE || type->kind == TYPE_NAMED_TUPLE) && type->shown_count == 1 ? ",)" : ")");
}

static void add_open_tuple(Description *description, const SideInput *input, enum TypeKind kind, const Tuple *tuple, int64_t room) {
    int64_t end = description->count + room;
    OpenPart part = start_open_parts(input, kind, tuple);
    int64_t count = tuple->count - part.index;
    if (!start_fields(description, count, room)) return;
    for (int64_t rest = count; find_next_open_part(input, &part); rest--) {
        if (rest < count) add_format(description, ", ");
        add_part_name(description, part.step);
        add_value(description, input, part.type, part.value, (end - description->count) / rest);
    }
    add_format(description, count == 1 ? ",)" : ")");
}

static void add_array(Description *description, const SideInput *input, const Type *type, const Array *array, int64_t room) {
    enum { LEAST_ROOM = 5 };            // of an element after the first one
    const Type *element = &input->types[type->element];
    if (element->kind == TYPE_UINT8 && array->count > 0) {
        add_literal(description, array->elements, array->count, 0, room, false);
        return;
    }
    if (array->count == 0) add_name(description, element->name);
    add_format(description, "[");
    int64_t end = description->count + room, limit = array->count > ELEMENT_LIMIT + 1 ? ELEMENT_LIMIT : array->count, index = 0;
    for (; index < limit && end - description->count >= (index == 0 ? 1 : LEAST_ROOM); index++) {
        if (index > 0) add_format(description, ", ");
        add_value(description, input, type->element, array->elements + index * element->size, (end - description->count) / (limit - index));
    }
    if (index < array->count) add_format(description, "%s… %" PRId64 " more", index > 0 ? ", " : "", array->count - index);
    add_format(description, "]");
}

static void add_value(Description *description, const SideInput *input, int64_t type_number, const char *value, int64_t room) {
    const Type *type = &input->types[type_number];
    if (is_undefined(input, type_number, value)) {
        add_format(description, "#undef");
        return;
    }
    switch (type->kind) {
    case TYPE_NOTHING: add_format(description, "nothing"); break;
    case TYPE_INT: add_format(description, "%" PRId64, *(int64_t *)value); break;
    case TYPE_UINT8: add_format(description, "UInt8(%d)", *(unsigned char *)value); break;
    case TYPE_INT32: add_format(description, "Int32(%" PRId32 ")", *(int32_t *)value); break;
    case TYPE_UINT32: add_format(description, "UInt32(%" PRIu32 ")", *(uint32_t *)value); break;
    case TYPE_UINT64: add_format(description, "UInt64(%" PRIu64 ")", *(uint64_t *)value); break;
    case TYPE_INT8: add_format(description, "Int8(%d)", *(int8_t *)value); break;
    case TYPE_INT16: add_format(description, "Int16(%d)", *(int16_t *)value); break;
    case TYPE_UINT16: add_format(description, "UInt16(%d)", *(uint16_t *)value); break;
    case TYPE_FLOAT64: case TYPE_FLOAT32: {
        char number[40];
        double float_value = type->kind == TYPE_FLOAT64 ? *(double *)value : *(float *)value;
        number[write_float_text(number, float_value, type->kind == TYPE_FLOAT32, true, type->kind == TYPE_FLOAT32 ? 'f' : 'e', false)] = 0;
        add_format(description, "%s", number);
        break;
    }
    case TYPE_CHAR: {
        char character[24];
        uint32_t bits;
        memcpy(&bits, value, sizeof bits);
        character[write_character_text(character, bits)] = 0;
        add_format(description, "%s", character);
        break;
    }
    case TYPE_SYMBOL: {
        size_t size;
        char *symbol = make_symbol_text(*(const Text **)value, &size);
        add_format(description, "%.*s", (int)size, symbol);
        free(symbol);
        break;
    }
    case TYPE_VAL: {
        size_t size;
        char *text = make_val_text(*(const int64_t *)value, &size);
        add_format(description, "%.*s", (int)size, text);
        free(text);
        break;
    }
    case TYPE_BOOL: add_format(description, *value ? "true" : "false"); break;
    case TYPE_POINTER:
        add_name(description, type->name);
        add_format(description, "(0x%016" PRIx64 ")", *(uint64_t *)value);
        break;
    case TYPE_TEXT: add_literal(description, (*(Text **)value)->bytes, (*(Text **)value)->count, 0, room, true); break;
    case TYPE_ARRAY: add_array(description, input, type, *(Array **)value, room); break;
    case TYPE_STRUCT: case TYPE_MUTABLE_STRUCT:
        add_name(description, type->name);
        add_fields(description, input, type, type->kind == TYPE_STRUCT ? value : *(char **)value, room - type->name->count);
        break;
    case TYPE_FUNCTION: add_name(description, type->name); break;
    case TYPE_TUPLE: case TYPE_NAMED_TUPLE:
        if (type->kind == TYPE_NAMED_TUPLE && type->field_count == 0) add_format(description, "NamedTuple");
        add_fields(description, input, type, value, room);
        break;
    case TYPE_OPEN_TUPLE: case TYPE_OPEN_NAMED_TUPLE: {
        const Tuple *tuple = *(Tuple **)value;
        if (type->kind == TYPE_OPEN_NAMED_TUPLE && tuple->count == 0) add_format(description, "NamedTuple");
        add_open_tuple(description, input, type->kind, tuple, room);
        break;
    }
    case TYPE_OPEN: {
        const char *open_value;
        int64_t open_type = read_open_value(input, value, &open_value);
        add_value(description, input, open_type, open_value, room);
        break;
    }
    case TYPE_DATA_TYPE: {
        int64_t described = read_data_type(value);
        if (described < 1 || described > type_limit || !input->types[described].kind) fail("a value has a type that the request does not name");
        add_name(description, input->types[described].name);
        break;
    }
    }
}

// The value of a call. Its address is 0 when the function gave none, and an address 0 inside of a value is an element that the program did not write.
static void add_result(Description *description, const SideInput *input, int64_t type, const char *value) {
    if (input->types[type].kind == TYPE_OPEN && !*(char **)value) add_format(description, "no value");
    else add_value(description, input, type, value, VALUE_ROOM);
}

void describe_value(Description *description, const SideInput *input, int64_t type, const char *value) {
    *description = (Description){0};
    add_result(description, input, type, value);
}

void describe_arguments(Description *description, const SideInput *input, const Call *call, int64_t room) {
    *description = (Description){0};
    add_fields(description, input, &input->signatures[call->slot].arguments, call->arguments, room);
}

// A value that the search for an object looks at: its step from the value `parent`, or a name when `parent` is -1.
typedef struct {
    int64_t type;
    const char *value;
    int64_t parent;
    Step step;
} Visit;

static bool is_holder(const SideInput *input, int64_t number) {
    const Type *type = &input->types[number];
    return has_inner_fields(type) || type->kind == TYPE_ARRAY || type->kind == TYPE_MUTABLE_STRUCT || type->kind == TYPE_OPEN || is_open_tuple(type->kind);
}

// Add a value to the search, when it can hold an object. The search goes through a value of an open type with the type of the value.
static void add_visit(Visit *visits, int64_t *count, const SideInput *input, int64_t type, const char *value, int64_t parent, Step step) {
    if (!is_holder(input, type) || is_undefined(input, type, value) || *count == VISIT_LIMIT) return;
    if (input->types[type].kind == TYPE_OPEN) {
        type = read_open_value(input, value, &value);
        if (!is_holder(input, type)) return;
    }
    visits[(*count)++] = (Visit){type, value, parent, step};
}

// Adds a step to the way to a value, with a dot between two names. The closure of a call and the value in a box have no name.
static void add_way_step(Description *description, Step step) {
    if (!step.name) {
        add_format(description, "[%" PRId64 "]", step.number);
        return;
    }
    if (step.number == 0) return;
    if (description->count > 0 && description->bytes[description->count - 1] != '(') add_format(description, ".");
    add_bytes(description, step.name, step.number);
}

static void add_steps(Description *description, const Visit *visits, int64_t visit) {
    if (visits[visit].parent >= 0) add_steps(description, visits, visits[visit].parent);
    add_way_step(description, visits[visit].step);
}

// Writes the shortest way from the arguments or the result of a call to an object, when the search finds one in time. A call that gives way has no
// result yet.
static bool add_path(Description *description, const Side *side, const Call *call, const char *object) {
    const SideInput *input = side->input;
    const Signature *signature = &input->signatures[call->slot];
    size_t size = REGION_SIZE;
    Visit *visits = map_memory(VISIT_LIMIT * sizeof *visits, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    char *known[2];                     // for each 8 bytes of the two regions, whether the search saw the object there
    for (int index = 0; index < 2; index++) known[index] = map_memory(size / 8, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_NORESERVE);
    int64_t count = 0, visit = 0;
    for (int64_t index = 0; index < signature->arguments.field_count; index++) {
        const Field *field = &signature->arguments.fields[index];
        add_visit(visits, &count, input, field->type, call->arguments + field->offset, -1, make_name_step(field->name));
    }
    if (side->event == EVENT_END) add_visit(visits, &count, input, signature->result, call->result, -1, (Step){"result", strlen("result")});
    bool is_found = false;
    for (; visit < count; visit++) {
        const Type *type = &input->types[visits[visit].type];
        const char *value = visits[visit].value;
        if (is_open_tuple(type->kind)) {
            for (OpenPart part = start_open_parts(input, type->kind, *(Tuple *const *)value); find_next_open_part(input, &part);)
                add_visit(visits, &count, input, part.type, part.value, visit, part.step);
            continue;
        }
        if (!has_inner_fields(type)) {
            value = *(char **)value;
            if ((is_found = value == object)) break;
            bool is_inner = is_inside(&side->inner_machine.machine, value);
            char *is_known = &known[is_inner][(value - (is_inner ? &side->inner_machine : &side->outer_machine)->machine.region) / 8];
            if (*is_known) continue;
            *is_known = 1;
        }
        if (type->kind == TYPE_ARRAY && is_holder(input, type->element)) {
            const Array *array = (const Array *)value;
            for (int64_t index = 0; index < array->count && count < VISIT_LIMIT; index++)
                add_visit(visits, &count, input, type->element, array->elements + index * input->types[type->element].size, visit, (Step){NULL, index + 1});
        }
        for (int64_t index = 0; index < type->field_count && count < VISIT_LIMIT; index++) {
            const Field *field = &type->fields[index];
            add_visit(visits, &count, input, field->type, value + field->offset, visit, make_field_step(type, index));
        }
    }
    if (is_found) add_steps(description, visits, visit);
    munmap(visits, VISIT_LIMIT * sizeof *visits);
    for (int index = 0; index < 2; index++) munmap(known[index], size / 8);
    return is_found;
}

// Two long texts or arrays of bytes can have a long equal start. The descriptions begin a little before the first byte that differs.
static void describe_bytes(const char *bytes, int64_t count, const char *other, int64_t other_count, bool is_text, Description *place,
                           Description *old_value, Description *new_value) {
    enum { CONTEXT_SIZE = 30, PART_SIZE = 100 };
    int64_t first = 0;
    while (first < count && first < other_count && bytes[first] == other[first]) first++;
    int64_t start = first > 2 * CONTEXT_SIZE ? first - CONTEXT_SIZE : 0;
    while (is_text && start > 0 && is_inner_byte(bytes[start])) start--;
    if (first > 0) add_format(place, ", at byte %" PRId64, first + 1);
    add_literal(old_value, bytes, count, start, PART_SIZE, is_text);
    add_literal(new_value, other, other_count, start, PART_SIZE, is_text);
}

// Describes the length of an array, and the first element that the other array does not have.
static void describe_length(Description *description, const SideInput *input, const Array *array, const Array *other) {
    add_format(description, "%" PRId64, array->count);
    if (array->count <= other->count) return;
    int64_t element = input->types[difference.object_type].element;
    add_format(description, "; element %" PRId64 " is ", other->count + 1);
    add_value(description, input, element, array->elements + other->count * input->types[element].size, VALUE_ROOM);
}

static bool is_same_description(const Description *description, const Description *other) {
    return description->count == other->count && memcmp(description->bytes, other->bytes, other->count) == 0;
}

// Describes the place that the last comparison found, in the calls that end or give way now.
void describe_difference(const Side *side, Description *place, Description *old_value, Description *new_value) {
    *place = *old_value = *new_value = (Description){0};
    const Type *object_type = &side->input->types[difference.object_type];
    const Array *array = (const Array *)difference.object, *other = (const Array *)difference.other_object;
    bool is_bytes = object_type->kind == TYPE_ARRAY && side->input->types[object_type->element].kind == TYPE_UINT8;
    bool is_length = difference.is_length && !is_bytes;
    if (is_length) add_format(place, "length(");
    if (!difference.object) {
        add_bytes(place, difference.root, strlen(difference.root));
    } else if (!add_path(place, side, side->call, difference.object)) {
        add_format(place, "a ");
        add_name(place, object_type->name);
        add_format(place, " in the memory");
    }
    if (is_bytes) {
        describe_bytes(array->elements, array->count, other->elements, other->count, false, place, old_value, new_value);
        return;
    }
    if (difference.file) {
        const FileDifference *file = difference.file;
        describe_bytes(file->bytes, file->count, file->other_bytes, file->other_count, false, place, old_value, new_value);
        return;
    }
    for (int64_t index = 0; index < difference.step_count; index++) add_way_step(place, difference.steps[index]);
    if (difference.text[0]) {
        add_format(old_value, "%s", difference.text);
        add_format(new_value, "%s", difference.other_text);
        return;
    }
    if (is_length) {
        add_format(place, ")");
        describe_length(old_value, before->input, array, other);
        describe_length(new_value, now->input, other, array);
        return;
    }
    bool is_text = difference.type == difference.other_type && before->input->types[difference.type].kind == TYPE_TEXT;
    // The address of a text is 0 in an element that the program did not write.
    if (is_text && *(Text **)difference.value && *(Text **)difference.other) {
        const Text *text = *(Text **)difference.value, *other_text = *(Text **)difference.other;
        describe_bytes(text->bytes, text->count, other_text->bytes, other_text->count, true, place, old_value, new_value);
        return;
    }
    bool is_whole = !difference.object && difference.step_count == 0;
    if (is_whole) {
        add_result(old_value, before->input, difference.type, difference.value);
        add_result(new_value, now->input, difference.other_type, difference.other);
    } else {
        add_value(old_value, before->input, difference.type, difference.value, VALUE_ROOM);
        add_value(new_value, now->input, difference.other_type, difference.other, VALUE_ROOM);
    }
    // A change through one name shows through each other name of the same object. Two arrays or two parts of tuples can show the same and have two types.
    if (is_same_description(old_value, new_value)) add_format(new_value, difference.type == difference.other_type ? " in another object" : " of another type");
}
