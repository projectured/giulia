// What the print of a value in Giulia, `ismutable` and `isbits` ask about a value of an open type. `Machine.c` holds this file, and `compiler/LanguagePrint.gl` has the print. The
// functions read the type of the value in its description, as `Print.c` does for an answer to an agent. They write no text but that of a plain value.

// The questions of `describe_value`. `compiler/LanguagePrint.gl` has the same numbers, and `compiler/LlvmOperation.gl` those of the last two.
enum ValueQuestion {
    ASK_FORM = 1,                       // an `enum ValueForm`
    ASK_PART_COUNT,                     // the fields of a struct that a print shows, or the parts of a tuple
    ASK_IS_ASSIGNED,                    // whether an array or a struct has a value at the index
    ASK_IS_PRINTABLE,                   // whether a print shows the character with the code point `index`; the value counts for nothing
    ASK_IS_IMPLICIT,                    // whether an array does not show the type of its elements
    ASK_IS_INSTANCE,                    // whether the type whose description is at the address `index` is that of the tuple, or above it
    ASK_HAS_IDENTITY,                   // `ismutable(value)`
    ASK_IS_BITS,                        // `isbits(value)`
    ASK_KNOWS_ITEMS,                    // whether the type whose description is at the address `index` is one above that of the list, and says the type of its items
    ASK_SIZE                            // the size of a `Matrix` in the dimension `index`, or the number of its dimensions at 0, which is 0 for each other value
};
enum ValueForm {
    FORM_PLAIN = 1,                     // `shown(value)` is its whole print
    FORM_FUNCTION,                      // `type_name(value)` is its whole print
    FORM_STRUCT,
    FORM_PLAIN_STRUCT,                  // each field is a plain value, a text or a symbol, whose print is the same in each place
    FORM_ARRAY,
    FORM_TUPLE,
    FORM_NAMED_TUPLE,
    FORM_TYPED_NAMED_TUPLE,             // a part has an open type, so the type of the tuple stands before the parts
    FORM_POINTER,
    FORM_VAL,
    FORM_LIST                           // a struct below `AbstractVector`, whose items the methods of the program give
};

// Whether the print of a field is the same in each place. A `Bool` and a `Float32` show their type only where it is not known.
static bool is_plain_field(int64_t kind) {
    return kind <= VALUE_TEXT ? kind != VALUE_BOOL : (kind >= VALUE_INT8 && kind <= VALUE_FLOAT64) || kind == VALUE_CHAR || kind == VALUE_SYMBOL || kind == VALUE_NOTHING;
}

static bool has_plain_fields(char **table, const JuliaPart *part) {
    for (int64_t index = 0; index < part->count; index++)
        if (!is_plain_field(find_julia_part((const TypeDescription *)table[part->fields[2 * index + 1]])->kind)) return false;
    return true;
}

// The form of a tuple with names. Its type stands before the parts when the program wrote an open type for one of them.
static enum ValueForm get_named_tuple_form(char **table, const Tuple *tuple) {
    TuplePart part = {.tuple = tuple};
    find_next_part(table, &part);       // the names
    while (find_next_part(table, &part))
        if (find_julia_part(part.description)->kind == VALUE_OPEN) return FORM_TYPED_NAMED_TUPLE;
    return FORM_NAMED_TUPLE;
}

// Whether a struct is a list: it is below `AbstractArray{T,1}`.
static bool is_own_list(char **table, const TypeDescription *description) {
    const BracesPart *braces = find_array_braces(table, description);
    return braces && !braces->parts[1].is_limit && braces->parts[1].type == PART_VALUE_NUMBER_START + 1;
}

// Whether a type that is known around a list says the type of its items, so that the list does not show it. `AbstractVector` leaves this type open.
static bool knows_items(char **table, const TypeDescription *known, const TypeDescription *list) {
    int64_t item = find_item_type(table, known);
    return item && !has_open_part(known) && item == find_item_type(table, list) && is_subtype(table, find_julia_part(list)->type, find_julia_part(known)->type);
}

static enum ValueForm get_value_form(char **table, const TypeDescription *description, const char *value) {
    const JuliaPart *part = find_julia_part(description);
    if (description->kind == DESCRIPTION_MISSING) return FORM_PLAIN;
    switch ((enum ValueKind)part->kind) {
    case VALUE_ARRAY: return FORM_ARRAY;
    case VALUE_STRUCT: case VALUE_PRIMITIVE: case VALUE_MUTABLE_STRUCT:
        if (is_own_list(table, description)) return FORM_LIST;
        return has_plain_fields(table, part) ? FORM_PLAIN_STRUCT : FORM_STRUCT;
    case VALUE_FUNCTION: return FORM_FUNCTION;
    case VALUE_POINTER: return FORM_POINTER;
    case VALUE_VAL: return FORM_VAL;
    case VALUE_OPEN_TUPLE: return has_part_names(part) ? get_named_tuple_form(table, (const Tuple *)value) : FORM_TUPLE;
    default: return FORM_PLAIN;
    }
}

// Whether the place of an element of an array or of a field has a value: no address in it is 0, as in `is_undefined` of `Print.c`.
static bool is_assigned(char **table, int64_t type, const char *place) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    switch ((enum ValueKind)part->kind) {
    case VALUE_TEXT: case VALUE_SYMBOL: case VALUE_ARRAY: case VALUE_MUTABLE_STRUCT: case VALUE_DATA_TYPE: case VALUE_OPEN: case VALUE_OPEN_TUPLE: case VALUE_VAL:
        return *(char *const *)place != NULL;
    case VALUE_STRUCT: case VALUE_PRIMITIVE: case VALUE_FUNCTION: case VALUE_TUPLE: case VALUE_NAMED_TUPLE:
        for (int64_t index = 0; index < part->count; index++)
            if (!is_assigned(table, part->fields[2 * index + 1], place + part->fields[2 * index])) return false;
        return true;
    default: return true;
    }
}

// A type such as `Tuple{Vararg{Bool}}` can have such an instance too.
static bool is_tuple_instance(char **table, const TypeDescription *description, const char *value) {
    const JuliaPart *type = find_julia_part(description);
    return (description->kind == DESCRIPTION_REPEATED || is_inline_tuple_kind(type->kind)) && can_hold_value(table, type->type, value);
}

// `ismutable` of Julia for a value of a type. An array with a size can change in Julia, and it is a struct here, whose fields never change.
static bool has_identity(const TypeDescription *description) {
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_MUTABLE_STRUCT) return !part->seed;
    if (count_dimensions(description)) return true;
    return part->kind == VALUE_TEXT || part->kind == VALUE_ARRAY || part->kind == VALUE_SYMBOL || (part->kind == VALUE_DATA_TYPE && !part->count);
}

// Whether a type is `Val` or that of a tuple with such a part. A field of a struct with this type can hold each `Val`, so Julia has a pointer there.
static bool holds_val(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    mark_type(table, type);
    if (part->kind != VALUE_TUPLE && part->kind != VALUE_NAMED_TUPLE) return part->kind == VALUE_VAL;
    for (int64_t index = 0; index < part->count; index++)
        if (holds_val(table, part->fields[2 * index + 1])) return true;
    return false;
}

// Whether each value of a type is only bits, as `is_bits_type` of the compiler says.
static bool is_bits_type(char **table, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    mark_type(table, type);
    // In Julia, the type of `Union{}` is a struct without fields.
    if (is_type_of_empty_union(part)) return true;
    // The places of the pointers also have those of a field that no print shows.
    if (description->place_count || is_address_kind(part->kind) || part->kind == VALUE_SYMBOL || part->kind == VALUE_DATA_TYPE || part->kind == VALUE_OPEN) return false;
    if (!has_inline_parts(part->kind)) return true;
    for (int64_t index = 0; index < part->count; index++)
        if ((part->kind == VALUE_STRUCT && holds_val(table, part->fields[2 * index + 1])) || !is_bits_type(table, part->fields[2 * index + 1])) return false;
    return true;
}

static bool is_bits_value(char **table, const char *value);

// Whether the parts of a value have in Julia the types of their values, and not the types that the program wrote: a tuple and the variables of a closure.
static bool has_value_types(const JuliaPart *part) {
    return part->kind == VALUE_FUNCTION || part->kind == VALUE_TUPLE || (part->kind == VALUE_NAMED_TUPLE && has_parts_limit(part));
}

// Whether the type of a value in Julia names the type of a value in a part of an open type.
static bool names_value_types(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind == VALUE_OPEN || part->kind == VALUE_OPEN_TUPLE) return true;
    for (int64_t index = 0; has_value_types(part) && index < part->count; index++)
        if (names_value_types(table, part->fields[2 * index + 1])) return true;
    return false;
}

// Whether a type is that of a closure with a variable of an open type, or has such a type in it, as `has_open_variable` of the compiler says.
static bool has_open_variable(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    mark_type(table, type);
    if (part->kind == VALUE_FUNCTION && names_value_types(table, type)) return true;
    for (int64_t index = 0; has_inline_parts(part->kind) && index < part->count; index++)
        if (has_open_variable(table, part->fields[2 * index + 1])) return true;
    return false;
}

// `isbits` of the value in a place with a type. A part of a tuple and a variable of a closure have in Julia the type of their value, also in a place of an open type.
// The program wrote the type of each other field, and of a tuple in it, but not the type of a closure, which such a field has from a type parameter.
static bool is_bits_part(char **table, int64_t type, const char *place, bool is_written) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind == VALUE_OPEN || part->kind == VALUE_OPEN_TUPLE) return !is_written && is_bits_value(table, *(const char *const *)place);
    bool counts_values = part->kind == VALUE_FUNCTION || (!is_written && has_value_types(part));
    if (!counts_values && !has_open_variable(table, type)) return is_bits_type(table, type);
    mark_type(table, type);
    for (int64_t index = 0; index < part->count; index++)
        if (!is_bits_part(table, part->fields[2 * index + 1], place + part->fields[2 * index], !counts_values)) return false;
    return true;
}

// `isbits` of a value of an open type.
static bool is_bits_value(char **table, const char *value) {
    check_stack();
    int64_t type = get_type(value);
    if (!is_tuple(table, value)) return is_bits_part(table, type, value, false);
    TuplePart part = {.tuple = (const Tuple *)value};
    bool has_names = has_part_names(find_julia_part((const TypeDescription *)table[type]));
    if (has_names) find_next_part(table, &part);
    // A part with names has an open type only when the program wrote this type.
    while (find_next_part(table, &part))
        if (find_julia_part(part.description)->kind == VALUE_OPEN || !is_bits_part(table, part.type, part.value, false)) return false;
    return true;
}

static int64_t describe_value(char **table, int64_t question, const char *value, int64_t index) {
    if (question == ASK_IS_PRINTABLE) return is_printable((uint32_t)index);
    int64_t type = get_type(value);
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    mark_type(table, type);
    switch ((enum ValueQuestion)question) {
    case ASK_FORM: return get_value_form(table, description, value);
    case ASK_PART_COUNT: return part->kind == VALUE_OPEN_TUPLE ? count_shown_parts(table, (const Tuple *)value) : part->count;
    case ASK_IS_ASSIGNED:
        if (part->kind != VALUE_ARRAY) return is_assigned(table, part->fields[2 * index - 1], value + part->fields[2 * index - 2]);
        return is_assigned(table, part->count, ((const Array *)value)->elements + (index - 1) * description->size);
    case ASK_IS_IMPLICIT: return is_implicit_type(table, find_item_type(table, description), record_type_name);
    case ASK_IS_INSTANCE: return is_tuple_instance(table, (const TypeDescription *)index, value);
    case ASK_HAS_IDENTITY: return has_identity(description);
    case ASK_IS_BITS: return is_bits_value(table, value);
    case ASK_KNOWS_ITEMS: return knows_items(table, (const TypeDescription *)index, description);
    case ASK_SIZE: return index == 0 ? count_dimensions(description) : get_array_size(part, value)[index - 1];
    default: fail("the code asks an unknown question about a value");
    }
}

static int64_t make_type_value(char **table, int64_t type, int64_t type_type);

// The type of a type parameter as a value, from its word in the list of the types of a general code. `type_type` is the number of `Type`.
static char *read_type_parameter(char **table, int64_t type, int64_t type_type) {
    if (!type) stop_match(table, "a type parameter that the call leaves without a type");
    if (type > 0 && is_any_tuple(table, type)) stop_match(table, "a type parameter as a type, when its value is a tuple in the place of an open type,");
    return (char *)make_type_value(table, llabs(type), type_type);
}

// The field of a struct at a place, from 1 on, as a value of an open type. For a `Val` it is the value in its braces. A general code puts the word of a type parameter into a `Val`, and
// `index` is then the number of `Type`, for a type parameter that can also be a type.
static char *read_part(char **table, char *value, int64_t index) {
    const TypeDescription *description = (const TypeDescription *)table[get_type(value)];
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_VAL) {
        int64_t key = *(const int64_t *)value, held = get_val_word(key);
        if (!is_part_value(key)) return read_type_parameter(table, key, index);
        return make_open_value(table, part->fields[get_val_kind(key) - VAL_SYMBOL], (const char *)&held);
    }
    if (description->kind == DESCRIPTION_WEAK) check_same_result(table, "show");
    return make_open_value(table, part->fields[2 * index - 1], value + part->fields[2 * index - 2]);
}

// The type of the elements of an array type or of a list, or that of the part of a tuple type at a place, from 1 on. At the place -1 stands the type itself, or for a union its
// only type beside `Nothing` and `Missing`.
static const TypeDescription *get_part_type(char **table, const TypeDescription *type, int64_t index) {
    const JuliaPart *part = find_julia_part(type);
    mark_type(table, part->type);
    if (index < 0) {
        int64_t needed = find_needed_type(table, part->type);
        return needed ? (const TypeDescription *)table[needed] : type;
    }
    if (type->kind == DESCRIPTION_REPEATED) return (const TypeDescription *)table[get_repeated_type(type, index)];
    return (const TypeDescription *)table[index == 0 ? find_item_type(table, type) : part->fields[2 * index - 1]];
}

// ------------------------------------------------------------------------------------------------------------------ the parts of a text

static Text *copy_to_text(char **table, int64_t text_type, const char *bytes, int64_t size) {
    Text *text = (Text *)make_object(table, text_type, sizeof *text + size + 1);
    text->count = size;
    memcpy(text->bytes, bytes, size);
    text->bytes[size] = 0;
    return text;
}

// Makes a part a text: the name of a type.
static void name_part(char **table, TextPart *part, int64_t type) {
    Text *const *names = get_machine(table)->names;
    if (!names || !names[type]) fail("a text needs a type that has no name in the program");
    record_type_name(table, type);
    *part = (TextPart){PART_TEXT, (int64_t)names[type]};
}

static void record_tuple_names(char **table, const Tuple *tuple) {
    TuplePart part = {.tuple = tuple};
    while (find_next_part(table, &part)) {
        if (part.description->kind == DESCRIPTION_TUPLE) record_tuple_names(table, *(const Tuple *const *)part.value);
        else record_type_name(table, part.type);
    }
}

// The name of a slot, or for `-n` the names of the block `methods f(T)` with the slot number `n`. It goes into the record of a test.
static const Text *read_slot_name(char **table, int64_t number) {
    const Machine *machine = get_machine(table);
    int64_t slot = number < 0 ? -number : number;
    Text *const *names = number < 0 ? machine->field_names : machine->names;
    if (!names || !names[slot]) fail("a text needs a method or a type that has no name in the program");
    record_slot_name(table, slot, names[slot]);
    return names[slot];
}

// Puts the names in the place of the marks of `add_name_mark`. The result lives until the next call.
static RARE const MethodText *open_method_text(char **table, const char *marked) {
    static LARGE_TABLE(opened) MethodText opened;
    static const char START[] = "typeof(";
    opened.size = 0;
    // The last mark of a text that was too long can have no end.
    for (const char *mark, *after; (mark = strchr(marked, 1)) && (after = strchr(mark, 2)); marked = after + 1) {
        add_method_text(&opened, "%.*s", (int)(mark - marked), marked);
        int form = mark[1] - '0';
        int64_t number = mark[2] == '-' ? -read_count(mark + 3) : read_count(mark + 2);
        const char *name = read_slot_name(table, number)->bytes;
        int size = (int)strlen(name);
        if (form == NAME_CALLED && strncmp(name, START, sizeof START - 1) == 0) {
            add_method_text(&opened, "%.*s", size - (int)sizeof START, name + sizeof START - 1);
        } else if (form == NAME_CALLED) {
            add_method_text(&opened, "(::%s)", name);
        } else {
            if (form >= NAME_FUNCTION) name = find_selection_name(name, form - NAME_FUNCTION, &size);
            add_method_text(&opened, "%.*s", size, name);
        }
    }
    add_method_text(&opened, "%s", marked);
    return &opened;
}

// Makes a part a text: the name of a method in a list of calls, or the text of a `MethodError`.
static void name_call_part(char **table, TextPart *part, int64_t text_type) {
    if (part->kind == PART_CALL) {
        *part = (TextPart){PART_TEXT, (int64_t)read_slot_name(table, part->word)};
        return;
    }
    const MethodText *opened = open_method_text(table, ((const Text *)part->word)->bytes);
    *part = (TextPart){PART_TEXT, (int64_t)copy_to_text(table, text_type, opened->bytes, (int64_t)opened->size)};
}

// Makes a part a text: the name of a function, which is a part of the name `typeof(width)` of its type. The function `:` is `Colon()` in a text, as in Julia.
static RARE void name_function_part(char **table, TextPart *part, int64_t text_type, int64_t type) {
    static const char START[] = "typeof(";
    name_part(table, part, type);
    const Text *name = (const Text *)part->word;
    if (strncmp(name->bytes, START, sizeof START - 1) == 0)
        part->word = (int64_t)copy_to_text(table, text_type, name->bytes + sizeof START - 1, name->count - (int64_t)sizeof START);
    else if (strcmp(name->bytes, "Colon") == 0) part->word = (int64_t)copy_to_text(table, text_type, "Colon()", 7);
}

// Makes a part a text: the name of the type of a value of an open type, or the name of a function.
static void name_value_part(char **table, TextPart *part, int64_t text_type) {
    const char *value = (const char *)part->word;
    int64_t type = get_type(value);
    if (is_tuple(table, value)) {
        char *name = make_type_name(table, value);
        record_tuple_names(table, (const Tuple *)value);
        *part = (TextPart){PART_TEXT, (int64_t)copy_to_text(table, text_type, name, (int64_t)strlen(name))};
        free(name);
        return;
    }
    if (find_julia_part((const TypeDescription *)table[type])->kind == VALUE_FUNCTION) name_function_part(table, part, text_type, type);
    else name_part(table, part, type);
}

// Makes a part a text: the name of the part of a tuple with names at a place, as a print writes it.
static void name_tuple_part(char **table, TextPart *part, int64_t text_type) {
    TuplePart names = {.tuple = (const Tuple *)part->word};
    find_next_part(table, &names);
    const char *name = (*(const Text *const *)names.value)->bytes;
    for (int64_t index = part->kind / PART_PLACE_UNIT; index > 1; index--) name = strchr(name, ',') + 1;
    size_t size;
    char *shown = make_part_name_text(name, strcspn(name, ","), &size);
    *part = (TextPart){PART_TEXT, (int64_t)copy_to_text(table, text_type, shown, (int64_t)size)};
    free(shown);
}

// Changes a part that is no plain value: a name becomes a text, and a plain value of an open type becomes one of its type. `text_type` is the number of the
// type `String`, or 0 in a print to the output, whose parts are no names of tuples and no functions.
static void open_part(char **table, TextPart *part, int64_t text_type) {
    if (part->kind == PART_TYPE) name_part(table, part, find_julia_part((const TypeDescription *)part->word)->type);
    else if (part->kind == PART_VALUE_TYPE) name_value_part(table, part, text_type);
    else if (part->kind == PART_FUNCTION) name_function_part(table, part, text_type, find_julia_part((const TypeDescription *)part->word)->type);
    else if (part->kind == PART_CALL || part->kind == PART_CALL_TEXT) name_call_part(table, part, text_type);
    else if (part->kind >= PART_PLACE_UNIT) name_tuple_part(table, part, text_type);
    else if (part->kind == PART_PRINTED_VALUE) *part = make_printed_part(table, (const char *)part->word);
    else *part = make_shown_part(table, (const char *)part->word);
}
