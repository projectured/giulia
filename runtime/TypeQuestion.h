// What a program asks about a type that only the run knows: `nameof(T)`, `supertype(T)`, `S <: T`, `isabstracttype(T)`, `isconcretetype(T)`, `isstructtype(T)` and
// `ismutabletype(T)`. And the arrays of types that `subtypes(T)` and `list_argument_types(f, place)` give. `Machine.c` holds this file, and `compiler/TypeQuestion.gl` has the same answers for a type that the compiler knows. The functions read the
// description of the type. They mark each type that they read, so a kept result of a test goes when the type gets another description.

// `compiler/TypeQuestion.gl` has the same numbers.
enum TypeQuestion { TYPE_QUESTION_NAME = 1, TYPE_QUESTION_FUNCTION_NAME, TYPE_QUESTION_SUPERTYPE, TYPE_QUESTION_BELOW, TYPE_QUESTION_ABSTRACT, TYPE_QUESTION_CONCRETE,
                    TYPE_QUESTION_STRUCT, TYPE_QUESTION_MUTABLE };

// The list behind the places of a description: a count, and then the types above the type, the members of a union, or the types of the parts of a `Tuple` that repeats one.
static const int64_t *get_type_list(const TypeDescription *description) { return description->places + description->place_count; }

static bool is_any_type(const TypeDescription *description) { return description->kind == DESCRIPTION_UNION && get_type_list(description)[1] == 0; }

// Whether a type is the name of others without their braces, such as `Box` for `Box{Int}`. Such a name is above each of them, and Julia has it as no supertype.
static bool is_type_family(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    return part->kind == VALUE_OPEN && part->seed;
}

// The name of a type with braces, such as `Box` for `Box{Int}`, or 0. It comes right after the type in the list of the types above it.
static int64_t find_type_family(char **table, const TypeDescription *description) {
    const int64_t *supertypes = get_type_list(description);
    return description->kind != DESCRIPTION_UNION && supertypes[0] && is_type_family(table, supertypes[1]) ? supertypes[1] : 0;
}

// Whether a value can have a type itself.
static bool is_concrete_type(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    mark_type(table, type);
    if (part->kind == VALUE_OPEN || part->kind == VALUE_OPEN_TUPLE) return false;
    if (part->kind == VALUE_NAMED_TUPLE) return !has_parts_limit(part);
    if (part->kind != VALUE_TUPLE) return true;
    check_stack();
    for (int64_t index = 0; index < part->count; index++)
        if (!is_concrete_type(table, part->fields[2 * index + 1])) return false;
    return true;
}

static bool is_type_below(char **table, int64_t type, int64_t other);

// The parts of a tuple type: those with a place of their own, and the type of all others in `Tuple{Int,Vararg{String}}`, or -1.
typedef struct {
    const int64_t *types;
    int64_t step, count, repeated;
} TupleTypeParts;

static TupleTypeParts list_tuple_parts(const TypeDescription *description) {
    const JuliaPart *part = find_julia_part(description);
    if (description->kind != DESCRIPTION_REPEATED) return (TupleTypeParts){part->fields + 1, 2, part->count, -1};
    const int64_t *types = get_type_list(description);
    return (TupleTypeParts){types + 1, 1, types[0] - 1, types[types[0]]};
}

// Whether each tuple with the parts of one type has those of another one.
static bool has_parts_below(char **table, TupleTypeParts parts, TupleTypeParts others) {
    if (others.repeated < 0 ? parts.repeated >= 0 || parts.count != others.count : parts.count < others.count) return false;
    for (int64_t index = 0; index < parts.count; index++)
        if (!is_type_below(table, parts.types[parts.step * index], index < others.count ? others.types[others.step * index] : others.repeated)) return false;
    return parts.repeated < 0 || is_type_below(table, parts.repeated, others.repeated);
}

// A type such as `@NamedTuple{a::Any}` is below no other type with the same names. Only the type of values that the run finds has other types below it.
static bool is_named_type_below(char **table, const JuliaPart *part, const JuliaPart *other) {
    const Text *names = get_part_names(part), *other_names = get_part_names(other);
    if (!has_parts_limit(other) || names->count != other_names->count || memcmp(names->bytes, other_names->bytes, names->count) != 0) return false;
    for (int64_t index = 0; index < part->count && !has_parts_limit(part); index++)
        if (!is_concrete_type(table, part->fields[2 * index + 1])) return false;
    return has_parts_below(table, (TupleTypeParts){part->fields + 1, 2, part->count, -1}, (TupleTypeParts){other->fields + 1, 2, other->count, -1});
}

// `S <: T`, as `is_subtype` of the compiler says it.
static bool is_type_below(char **table, int64_t type, int64_t other) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    mark_type(table, type);
    mark_type(table, other);
    if (type == other || is_any_type(other_description)) return true;
    if (is_any_type(description)) return false;
    check_stack();
    const int64_t *types = get_type_list(description), *others = get_type_list(other_description);
    if (description->kind == DESCRIPTION_UNION) {
        for (int64_t place = 1; place <= types[0]; place++)
            if (!is_type_below(table, types[place], other)) return false;
        return true;
    }
    if (other_description->kind == DESCRIPTION_UNION) {
        for (int64_t place = 1; place <= others[0]; place++)
            if (is_type_below(table, type, others[place])) return true;
        return false;
    }
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    bool is_unnamed_tuple = part->kind == VALUE_TUPLE || description->kind == DESCRIPTION_REPEATED;
    if (other_description->kind == DESCRIPTION_TUPLE) return has_part_names(other_part) ? part->kind == VALUE_NAMED_TUPLE : is_unnamed_tuple;
    if (part->kind == VALUE_NAMED_TUPLE) return other_part->kind == VALUE_NAMED_TUPLE && is_named_type_below(table, part, other_part);
    if (is_unnamed_tuple)
        return (other_part->kind == VALUE_TUPLE || other_description->kind == DESCRIPTION_REPEATED) &&
               has_parts_below(table, list_tuple_parts(description), list_tuple_parts(other_description));
    return other_description->kind == DESCRIPTION_ABSTRACT && is_accepted(table, type, &other, 1);
}

// Julia has a vector in the place of the value of a `catch_backtrace()`. No type of a program has this name.
static void refuse_backtrace(char **table, int64_t type, const char *question) {
    if (strcmp(name_type(table, type), "Base.Backtrace") == 0)
        stop_field(table, "`%s` takes no type of a `catch_backtrace()`, because it is another one in Julia", question);
}

// The address of the description of the type right above a type.
static int64_t find_supertype(char **table, int64_t type, int64_t any_type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    const int64_t *supertypes = get_type_list(description);
    const char *missing = part->kind == VALUE_ARRAY ? "a `DenseVector`" : part->kind == VALUE_POINTER ? "a `Ref`" : part->kind == VALUE_DATA_TYPE ? "a `Type`" : NULL;
    // An `IOContext` can change only in this language, and it is the only one of them with a type above it.
    if (part->kind == VALUE_MUTABLE_STRUCT && part->seed && supertypes[0]) missing = "`Base.AbstractPipe`";
    if (missing)
        stop_field(table, "`supertype` takes no %s, because the type above it in Julia is %s, which is not in the language", name_type(table, type), missing);
    refuse_backtrace(table, type, "supertype");
    if (description->kind == DESCRIPTION_UNION && !is_any_type(description)) stop_field(table, "`supertype` takes no union, as in Julia");
    bool has_supertypes = description->kind != DESCRIPTION_UNION && description->kind != DESCRIPTION_REPEATED && description->kind != DESCRIPTION_TUPLE &&
                          part->kind != VALUE_NAMED_TUPLE;
    for (int64_t place = 1; has_supertypes && place <= supertypes[0]; place++)
        if (!is_type_family(table, supertypes[place])) return (int64_t)table[supertypes[place]];
    return (int64_t)table[any_type];
}

static int64_t find_name_symbol(char **table, const char *name, int64_t count) {
    _Alignas(Text) char room[sizeof(Text) + count + 1];
    Text *text = (Text *)room;
    text->count = count;
    memcpy(text->bytes, name, count);
    return (int64_t)find_symbol(table, text);
}

// The name that a type has now. It goes into the record of a test, so the test runs again after a new name.
static const char *read_type_name(char **table, int64_t type) {
    if (!*name_type(table, type)) fail("the process does not have the name of a type");
    record_type_name(table, type);
    return name_type(table, type);
}

// `nameof(T)`: the name without the types in the braces. Julia has other names for a few types.
static int64_t find_type_name(char **table, int64_t type) {
    static const char *const other_names[][2] = {{"IOBuffer", "GenericIOBuffer"}, {"Base.Condition", "GenericCondition"}};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_FUNCTION) stop_field(table, "`nameof` takes no type of a function; write `nameof(f)` for the name of the function");
    refuse_backtrace(table, type, "nameof");
    if (description->kind == DESCRIPTION_UNION && !is_any_type(description)) stop_field(table, "`nameof` takes no union, as in Julia");
    const char *name = part->kind == VALUE_ARRAY ? "Array" : part->kind == VALUE_POINTER ? "Ptr" : has_part_names(part) ? "NamedTuple" :
                       part->kind == VALUE_TUPLE || part->kind == VALUE_OPEN_TUPLE || description->kind == DESCRIPTION_REPEATED ? "Tuple" : NULL;
    if (!name) {
        int64_t family = find_type_family(table, description);
        name = read_type_name(table, family ? family : type);
        for (size_t index = 0; index < sizeof other_names / sizeof other_names[0]; index++)
            if (part->kind == VALUE_MUTABLE_STRUCT && strcmp(name, other_names[index][0]) == 0) name = other_names[index][1];
    }
    return find_name_symbol(table, name, (int64_t)strlen(name));
}

// `nameof(f)` for the type of a function: the name in `typeof(f)`.
static int64_t find_function_name(char **table, int64_t type) {
    static const char START[] = "typeof(";
    const char *name = read_type_name(table, type);
    if (strncmp(name, START, sizeof START - 1) != 0) stop_field(table, "`nameof` has no name for a closure; it takes a type or a function with a definition");
    return find_name_symbol(table, name + sizeof START - 1, (int64_t)(strlen(name) - sizeof START));
}

// `asked` and `other` are the addresses of two descriptions. `other` is the right side of `<:`, `Any` for `supertype`, and NULL for each other question.
static int64_t ask_type(char **table, int64_t question, const char *asked, const char *other) {
    const TypeDescription *description = (const TypeDescription *)asked;
    const JuliaPart *part = find_julia_part(description);
    int64_t other_type = other ? find_julia_part((const TypeDescription *)other)->type : 0;
    mark_type(table, part->type);
    switch ((enum TypeQuestion)question) {
    case TYPE_QUESTION_NAME: return find_type_name(table, part->type);
    case TYPE_QUESTION_FUNCTION_NAME: return find_function_name(table, part->type);
    case TYPE_QUESTION_SUPERTYPE: return find_supertype(table, part->type, other_type);
    case TYPE_QUESTION_BELOW: return is_type_below(table, part->type, other_type);
    case TYPE_QUESTION_ABSTRACT: return description->kind == DESCRIPTION_ABSTRACT || is_any_type(description);
    case TYPE_QUESTION_CONCRETE: return is_concrete_type(table, part->type);
    case TYPE_QUESTION_STRUCT:
        // The kinds up to that of a character are those of the primitive types and that of a text, which is a struct in Julia.
        return part->kind == VALUE_TEXT || (part->kind > VALUE_CHAR && description->kind != DESCRIPTION_ABSTRACT && description->kind != DESCRIPTION_UNION);
    case TYPE_QUESTION_MUTABLE: return has_identity(part);
    default: fail("the code asks an unknown question about a type");
    }
}

// The slot of the list of the types right below an abstract type that only the run knows. `slot` is that of `below Any`, where the way along the types above it starts.
static int64_t find_list_below(char **table, int64_t slot, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (!is_any_type(description) && description->kind != DESCRIPTION_ABSTRACT)
        stop_field(table, "`subtypes` needs an abstract type of the program, and %s is no abstract type; test it with `isabstracttype` first", name_type(table, type));
    if (find_type_family(table, description))
        stop_field(table, "the types below %s, which only the run knows, are not in the language yet", name_type(table, type));
    const int64_t *supertypes = get_type_list(description);
    for (int64_t place = is_any_type(description) ? 0 : supertypes[0]; slot && place >= 0; place--) {
        int64_t above = place ? supertypes[place] : type;
        // The name of a type with braces came before it, and the list of the name has each type below the one with braces.
        if (find_type_family(table, (const TypeDescription *)table[above])) continue;
        const int64_t *list = (const int64_t *)table[slot];
        int64_t index = 0;
        while (index < list[0] && llabs(list[2 * index + 1]) != above) index++;
        slot = index < list[0] ? list[2 * index + 2] : 0;
    }
    if (!slot)
        stop_field(table, "`subtypes` needs an abstract type of the program, and %s is a type of the language, and Julia has other types below it", name_type(table, type));
    return slot;
}

static char **named_table;

static int compare_type_names(const void *first, const void *second) {
    return strcmp(name_type(named_table, *(const int64_t *)first), name_type(named_table, *(const int64_t *)second));
}

// `subtypes(T)` or `list_argument_types(f, place)`: an array with the types of a list, in the order of their names of now. `compiler/TypeQuestion.gl` describes the list.
// `asked` is the address of the description of `T` when only the run knows it, or NULL. The elements of the array have an open type when `element_type` is that of a type
// as a value. The slot of the list goes into the record of a test, as that of a description, and so does each name.
static char *list_types(char **table, int64_t slot, const char *asked, int64_t array_type, int64_t element_type) {
    if (asked) {
        int64_t type = find_julia_part((const TypeDescription *)asked)->type;
        mark_type(table, type);
        slot = find_list_below(table, slot, type);
    }
    mark_type(table, slot);
    const int64_t *list = (const int64_t *)table[slot], count = list[0];
    Array *array = (Array *)make_object(table, array_type, sizeof *array);
    *array = (Array){make_elements(table, array_type, count, sizeof(int64_t)), count, count};
    int64_t *types = (int64_t *)array->elements;
    for (int64_t index = 0; index < count; index++) {
        types[index] = list[2 * index + 1];
        if (types[index] < 0) stop_field(table, "%s is no value in the language, so no array can hold it", name_type(table, -types[index]));
        if (!types[index]) stop_field(table, "a method has a type with a type parameter at this place, which is no value in the language");
        read_type_name(table, types[index]);
    }
    named_table = table;
    qsort(types, count, sizeof *types, compare_type_names);
    for (int64_t index = 0; index < count; index++)
        types[index] = element_type ? (int64_t)make_word(table, element_type, (int64_t)table[types[index]]) : (int64_t)table[types[index]];
    return (char *)array;
}
