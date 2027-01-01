// What a program asks about a type that only the run knows: `nameof(T)`, `supertype(T)`, `promote_type(S, T)`, `S <: T`, `isabstracttype(T)`, `isconcretetype(T)`, `isstructtype(T)`,
// `ismutabletype(T)`, `isbitstype(T)` and `value isa T`. And the arrays of types that `subtypes(T)` and `list_argument_types(f, place)` give. `Machine.c` holds this file, and `compiler/TypeQuestion.gl` has the same answers for a type that the compiler knows. The functions read the
// description of the type. They mark each type that they read, so a kept result of a test goes when the type gets another description.

// `compiler/TypeQuestion.gl` has the same numbers.
enum TypeQuestion { TYPE_QUESTION_NAME = 1, TYPE_QUESTION_FUNCTION_NAME, TYPE_QUESTION_SUPERTYPE, TYPE_QUESTION_BELOW, TYPE_QUESTION_ABSTRACT, TYPE_QUESTION_CONCRETE,
                    TYPE_QUESTION_STRUCT, TYPE_QUESTION_MUTABLE, TYPE_QUESTION_VALUE, TYPE_QUESTION_BITS, TYPE_QUESTION_DATA_TYPE, TYPE_QUESTION_HOLDS,
                    TYPE_QUESTION_WITHOUT_BRACES, TYPE_QUESTION_NUMBER, TYPE_QUESTION_NEEDED, TYPE_QUESTION_OF_VALUE, TYPE_QUESTION_SELECTED, TYPE_QUESTION_SAME,
                    TYPE_QUESTION_SAME_OF_VALUES, TYPE_QUESTION_VECTOR, TYPE_QUESTION_BRACES, TYPE_QUESTION_PROMOTED,
                    TYPE_QUESTION_APPLICABLE, TYPE_QUESTION_HAS_METHOD, TYPE_QUESTION_SIGNATURE, TYPE_QUESTION_OPEN_TUPLE };

// The list behind the places of a description: a count, and then the types above the type, the members of a union, or the types of the parts of a `Tuple` that repeats one.
static const int64_t *get_type_list(const TypeDescription *description) { return description->places + description->place_count; }

// A type as a value of the type `Type`: the address of its description in a box, whose type is `DataType`, `UnionAll`, `Union` or `Core.TypeofBottom`. The description of `Type` names
// them, in this order.
static int64_t make_type_value(char **table, int64_t type, int64_t type_type) {
    check_type_value(table, type);
    const int64_t *types = get_type_list((const TypeDescription *)table[type_type]) + 1;
    return (int64_t)make_word(table, types[get_type_place(table, type)], (int64_t)table[type]);
}

// Whether a type is the name of others without their braces, such as `Box` for `Box{Int}`. Such a name is above each of them, and Julia has it as no supertype.
static bool is_type_family(char **table, int64_t type) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]);
    return braces && braces->family == type;
}

// The name of a type with braces, such as `Box` for `Box{Int}`, or 0. It is `FAMILY_ABSTRACT_ARRAY` for each abstract type of the arrays.
static int64_t find_type_family(char **table, int64_t type) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]);
    return braces && braces->family != type ? braces->family : 0;
}

// Whether a value can have a type itself.
static bool is_concrete_type(char **table, int64_t type) {
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    mark_type(table, type);
    if (part->kind == VALUE_OPEN || part->kind == VALUE_OPEN_TUPLE || part->kind == VALUE_VAL) return false;
    if (part->kind != VALUE_TUPLE) return true;
    check_type_stack(table);
    for (int64_t index = 0; index < part->count; index++)
        if (!is_concrete_type(table, part->fields[2 * index + 1])) return false;
    return true;
}

// Julia has a vector in the place of the value of a `catch_backtrace()`. No type of a program has this name.
static void refuse_backtrace(char **table, int64_t type, const char *question) {
    if (strcmp(name_type(table, type), "Base.Backtrace") == 0)
        stop_field(table, "`%s` takes no type of a `catch_backtrace()`, because it is another one in Julia", question);
}

// Whether a type stands for arrays with different elements, such as `Vector`.
static bool is_open_array(char **table, int64_t type) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]);
    return braces && braces->family == 0;
}

// The address of the description of the type right above a type.
static int64_t find_supertype(char **table, int64_t type, int64_t any_type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    const int64_t *supertypes = get_type_list(description);
    const char *missing = part->kind == VALUE_ARRAY || is_open_array(table, type) ? "a `DenseVector`" : is_array_struct(description) ? "a `DenseArray`" : part->kind == VALUE_POINTER ? "a `Ref`" : NULL;
    // An `IOContext` can change only in this language, and it is the only one of them with a type above it.
    if (part->kind == VALUE_MUTABLE_STRUCT && part->seed && supertypes[0]) missing = "`Base.AbstractPipe`";
    if (missing)
        stop_field(table, "`supertype` takes no %s, because the type above it in Julia is %s, which is no value in the language", name_type(table, type), missing);
    refuse_backtrace(table, type, "supertype");
    // `Core.AnyType` is the last one in the list of `Type`, and in the lists of the types whose values are types, behind `Type`. Julia gives it for each of them.
    if (part->kind == VALUE_DATA_TYPE || is_type_of_types(table, type)) return (int64_t)table[supertypes[supertypes[0]]];
    if (is_union_description(description)) stop_field(table, "`supertype` takes no union, as in Julia");
    // The first type of the list for `Pair{Int}` is its name `Pair`.
    int64_t first = 1 + (supertypes[0] && supertypes[1] == find_type_family(table, type));
    // Two types that leave a type parameter open are the same in Julia only when their type parameters have the same names.
    if (is_type_of_many(table, type) && supertypes[0] >= first && is_type_of_many(table, supertypes[first]))
        stop_field(table, "`supertype` takes no %s, because the type above it in Julia is %s with the type parameters of %s, which is no value in the language", name_type(table, type),
                   name_type(table, supertypes[first]), name_type(table, type));
    if (is_open_struct(part) && supertypes[0] >= first) return (int64_t)table[supertypes[first]];
    bool has_supertypes = description->kind != DESCRIPTION_UNION && description->kind != DESCRIPTION_REPEATED && description->kind != DESCRIPTION_TUPLE &&
                          part->kind != VALUE_NAMED_TUPLE;
    for (int64_t place = 1; has_supertypes && place <= supertypes[0]; place++)
        if (!is_type_family(table, supertypes[place])) return (int64_t)table[supertypes[place]];
    return (int64_t)table[any_type];
}

// The address of the description of the name of a type with braces, such as `Box` for `Box{Int}`. A type without braces is its own answer.
static int64_t find_type_without_braces(char **table, int64_t type, int64_t array_type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_ARRAY || is_open_array(table, type)) return (int64_t)table[array_type];
    refuse_backtrace(table, type, "get_type_without_braces");
    if (is_union_description(description)) stop_field(table, "`get_type_without_braces` takes no union, as in Julia");
    // The number of `Tuple` or `NamedTuple` is the start for `objectid` of a tuple, and these two are their own answers.
    if (part->kind == VALUE_TUPLE || part->kind == VALUE_NAMED_TUPLE) return (int64_t)table[part->seed];
    if (part->kind == VALUE_OPEN_TUPLE && description->kind != DESCRIPTION_REPEATED) return (int64_t)table[type];
    const int64_t family = find_type_family(table, type);
    if (is_type_of_types(table, type) || part->kind == VALUE_POINTER || part->kind == VALUE_VAL || description->kind == DESCRIPTION_REPEATED || family == FAMILY_ABSTRACT_ARRAY)
        stop_field(table, "`get_type_without_braces` takes no %s yet", name_type(table, type));
    return (int64_t)table[family ? family : type];
}

static RARE int64_t find_name_symbol(char **table, const char *name, int64_t count) {
    _Alignas(Text) char room[sizeof(Text) + count + 1];
    Text *text = (Text *)room;
    text->count = count;
    memcpy(text->bytes, name, count);
    return (int64_t)find_symbol(table, text);
}

// The name that a type has now. It goes into the record of a test, so the test runs again after a new name.
static const char *read_type_name(char **table, int64_t type) {
    if (!*name_type(table, type)) fail("the process does not have the name of a type");
    return name_type(table, type);
}

// `nameof(f)` for the type of a function: the name in `typeof(f)`. And `nameof(typeof(f))`, which has a `#` before this name, as in Julia. Both are `:Colon` for the function `:`. The type of a closure has a made name with numbers in Julia,
// which can change with each session. Here it is `#closure 2 of make_page` for `closure 2 of make_page(Int)`, and `#closure 1 of (::Label)` for a closure of the method of a value.
static RARE int64_t find_function_name(char **table, int64_t type, bool is_type) {
    static const char START[] = "typeof(", METHOD_START[] = " of ";
    const char *name = read_type_name(table, type);
    size_t size;
    if (strncmp(name, START, sizeof START - 1) == 0) {
        name += sizeof START - 1;
        size = strlen(name) - 1;
    } else if (strcmp(name, "Colon") == 0) {
        return find_name_symbol(table, name, (int64_t)strlen(name));
    } else {
        if (!is_type) stop_field(table, "`nameof` has no name for a closure; it takes a type or a function with a definition");
        // The first byte of the method can be the parenthesis of `(::Label)(Int)`.
        const char *method = strstr(name, METHOD_START) + sizeof METHOD_START;
        size = (size_t)(method - name) + strcspn(method, "({");
    }
    char text[size + 1];
    text[0] = '#';
    memcpy(text + 1, name, size);
    return find_name_symbol(table, text + !is_type, (int64_t)size + is_type);
}

// `nameof(T)`: the name without the types in the braces. Julia has other names for a few types.
static int64_t find_type_name(char **table, int64_t type) {
    static const char *const other_names[][2] = {{"IOBuffer", "GenericIOBuffer"}, {"Base.Condition", "GenericCondition"}};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_FUNCTION) return find_function_name(table, type, true);
    refuse_backtrace(table, type, "nameof");
    if (is_union_description(description)) stop_field(table, "`nameof` takes no union, as in Julia");
    if (strcmp(name_type(table, type), "Core.AnyType") == 0) return find_name_symbol(table, "AnyType", 7);
    const char *name = part->kind == VALUE_ARRAY || is_open_array(table, type) ? "Array" : part->kind == VALUE_POINTER ? "Ptr" : has_part_names(part) ? "NamedTuple" :
                       part->kind == VALUE_TUPLE || part->kind == VALUE_OPEN_TUPLE || description->kind == DESCRIPTION_REPEATED ? "Tuple" : NULL;
    if (!name) {
        int64_t family = find_type_family(table, type);
        name = family == FAMILY_ABSTRACT_ARRAY ? "AbstractArray" : read_type_name(table, family ? family : type);
        for (size_t index = 0; index < sizeof other_names / sizeof other_names[0]; index++)
            if (part->kind == VALUE_MUTABLE_STRUCT && strcmp(name, other_names[index][0]) == 0) name = other_names[index][1];
    }
    return find_name_symbol(table, name, (int64_t)strlen(name));
}

// The type that a value needs in a place of a type, as `convert` of Julia says: a union without `Nothing` and `Missing`, or the type itself. The run makes a union that the program does not have.
static int64_t find_converted_type(char **table, int64_t type) {
    int64_t needed = find_needed_type(table, type);
    if (needed || is_any_type(table, type)) return needed ? needed : type;
    const int64_t *list = get_type_list((const TypeDescription *)table[type]);
    FormTypes members = {0};
    for (int64_t index = 1; index <= list[0]; index++) {
        const TypeDescription *member = (const TypeDescription *)table[list[index]];
        if (member->kind != DESCRIPTION_MISSING && find_julia_part(member)->kind != VALUE_NOTHING) add_union_member(table, &members, list[index]);
    }
    if (members.count == list[0]) {
        free(members.items);
        return type;
    }
    needed = find_union(table, &members);
    if (ready_count < made_count) complete_new_types(table);
    return needed;
}

// The number of `Vector{T}` for a type, which the selection of a constructor of a made type gets.
static int64_t find_vector_type(char **table, int64_t type) {
    FormTypes parts = {0};
    add_form_type(&parts, false, type);
    int64_t found = find_braces_type(table, FAMILY_VECTOR, 0, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// What stands in braces for a value of an open type: the number of a type, or the word of a number or of a `Bool`.
static int64_t read_braces_value(char **table, const char *value) {
    int64_t type = get_type(value), kind = find_julia_part((const TypeDescription *)table[type])->kind;
    if (kind == VALUE_DATA_TYPE) {
        type = find_julia_part(*(const TypeDescription *const *)value)->type;
        mark_type(table, type);
        return type;
    }
    if (kind == VALUE_BOOL) return make_val_word(VAL_BOOL, *(const uint8_t *)value);
    int64_t number = kind == VALUE_INT ? *(const int64_t *)value : 0;
    if (kind != VALUE_INT || get_val_word(make_val_word(VAL_NUMBER, number)) != number)
        stop_field(table, "a value of the type %s in the braces of a type that only the run knows is not in the language yet", name_type(table, type));
    return make_val_word(VAL_NUMBER, number);
}

enum JoinedKind { JOINED_TUPLE, JOINED_OPEN_TUPLE, JOINED_UNION };

// The address of the description of `Tuple{A,B}`, of `Tuple{A,Vararg{B}}` or of `Union{A,B}` for the values in the braces. `Tuple{Vararg{Any}}` is `Tuple`, and a union with `Any` is `Any`.
static int64_t fill_joined_braces(char **table, int64_t family, const Array *values, enum JoinedKind kind) {
    FormTypes parts = {0};
    int64_t any_type = 0;
    for (int64_t index = 0; index < values->count; index++) {
        int64_t type = read_braces_value(table, ((const char *const *)values->elements)[index]);
        if (is_part_value(type)) stop_value_as_type(table, type);
        if (kind != JOINED_UNION && is_empty_union((const TypeDescription *)table[type])) stop_match(table, EMPTY_UNION_IN_TUPLE);
        if (kind != JOINED_UNION) add_form_type(&parts, false, type);
        else if (!add_union_member(table, &parts, type)) any_type = type;
    }
    if (kind == JOINED_OPEN_TUPLE && parts.count == 1 && is_any_type(table, parts.items[0].type)) any_type = family;
    int64_t type = any_type;
    bool is_new;
    if (any_type) free(parts.items);
    else if (kind == JOINED_UNION) type = find_union(table, &parts);
    else if (kind == JOINED_TUPLE) type = find_or_add_type(table, &(MadeType){.kind = VALUE_TUPLE, .seed = family, .fields = parts}, &is_new);
    else type = find_or_add_type(table, &(MadeType){.kind = VALUE_OPEN, .is_open_tuple = true, .above = parts}, &is_new);
    if (ready_count < made_count) complete_new_types(table);
    return (int64_t)table[type];
}

// The address of the description of `Box{V}` for the type `Box` and the values in the braces. The block with the calls of the type `Box` itself ends with the slot of the block `forms Box`.
static int64_t fill_braces(char **table, int64_t family, const Array *values) {
    const TypeDescription *description = (const TypeDescription *)table[family];
    const JuliaPart *part = find_julia_part(description);
    const BracesPart *braces = find_braces_part(description);
    bool is_array = braces && braces->family == FAMILY_VECTOR && part->kind != VALUE_ARRAY;
    if (values->count && description->kind == DESCRIPTION_TUPLE && part->count != 1) return fill_joined_braces(table, family, values, JOINED_TUPLE);
    if (values->count && part->kind == VALUE_DATA_TYPE && !strcmp(name_type(table, family), "Union")) return fill_joined_braces(table, family, values, JOINED_UNION);
    int64_t forms_slot = 0, count = 1;
    const int64_t *partial_calls = NULL;
    const int64_t *calls = find_kept_block(table, description->constructors);
    if (!is_array && calls) {
        forms_slot = calls[2 + 2 * calls[0]];
        if (!forms_slot) stop_field(table, "the type %s takes no types in braces, as in Julia", name_type(table, family));
        const int64_t *forms = find_kept_block(table, forms_slot);
        if (!forms) fail("a type in braces does not have the block of the type before them");
        // The kind and the slot of the calls, and then the list of the calls of a value with the slot of the questions about them.
        count = forms[4 + 2 * forms[2]];
        partial_calls = forms + 5 + 2 * forms[2];
    } else if (!is_array) {
        stop_field(table, "types in the braces of %s, when only the run knows this name, are not in the language yet", name_type(table, family));
    }
    if (values->count > count) stop_field(table, "too many parameters for type `%s`: expected %" PRId64 ", got %" PRId64, name_type(table, family), count, values->count);
    if (values->count == 0) return (int64_t)description;
    if (values->count < count && partial_calls[values->count - 1] < 0)
        stop_field(table, "%s with fewer types in its braces than it takes is not in the language yet when a limit names one of them and only the run knows them", name_type(table, family));
    FormTypes parts = {0};
    for (int64_t index = 0; index < values->count; index++) add_form_type(&parts, false, read_braces_value(table, ((const char *const *)values->elements)[index]));
    // `Grid{Int}` for a `Grid{T,C}` is the type `Grid{Int,<:Limit}`, whose name leaves out the limit. No limit behind the given types names one of them, and it can name an open one.
    if (values->count < count) {
        const int64_t *form = partial_calls + count - 1;
        for (int64_t index = 0; index < count; index++) {
            if (index < values->count) form = skip_made_form(form);
            else add_form_type(&parts, true, read_type_form(table, &form, parts.items).type);
        }
    }
    if (is_array && is_part_value(parts.items[0].type)) stop_value_as_type(table, parts.items[0].type);
    int64_t type = find_braces_type(table, is_array ? FAMILY_VECTOR : family, forms_slot, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    // The block of `Vector` ends with the slot of the calls of each array type. A code that makes only values of an array type leaves it out.
    if (is_array && calls && is_made_type(type)) ((TypeDescription *)table[type])->constructors = (int32_t)calls[2 + 2 * calls[0]];
    return (int64_t)table[type];
}

static bool answer_method_question(char **table, const Array *asked, bool has_types);
static int64_t find_asked_signature(char **table, const Array *asked, int64_t slot);
// `promote_type` of two types (`PromotedType.h`).
static int64_t promote_types(char **table, int64_t type, int64_t other, const int64_t *types);

// `asked` and `other` are the addresses of two descriptions. `other` is the right side of `<:`, `Any` for `supertype`, `Vector` for the type without its braces, `Type` for the type as a value, and NULL for each other question.
// For `value isa T`, `asked` is `T`, and `other` is a value of an open type. For a question about a method, `asked` is an array (`MethodQuestion.h`).
static int64_t ask_type(char **table, int64_t question, const char *asked, const char *other) {
    // These six ask about values, and not about a type.
    if (question == TYPE_QUESTION_OF_VALUE) return find_exact_type(table, asked);
    if (question == TYPE_QUESTION_SAME_OF_VALUES) return have_same_type(table, asked, other);
    if (question == TYPE_QUESTION_APPLICABLE || question == TYPE_QUESTION_HAS_METHOD) return answer_method_question(table, (const Array *)asked, question == TYPE_QUESTION_HAS_METHOD);
    if (question == TYPE_QUESTION_SIGNATURE) return find_asked_signature(table, (const Array *)asked, (int64_t)other);
    if (question == TYPE_QUESTION_SELECTED) return (int64_t)complete_selected_types(table, (const int64_t *)asked, (const char *const *)other);
    const TypeDescription *description = (const TypeDescription *)asked;
    const JuliaPart *part = find_julia_part(description);
    // The questions whose `other` is no description read it in their own case.
    bool has_other_type = other && question != TYPE_QUESTION_HOLDS && question != TYPE_QUESTION_BRACES && question != TYPE_QUESTION_OPEN_TUPLE && question != TYPE_QUESTION_PROMOTED;
    int64_t other_type = has_other_type ? find_julia_part((const TypeDescription *)other)->type : 0;
    mark_type(table, part->type);
    switch ((enum TypeQuestion)question) {
    case TYPE_QUESTION_NAME: return find_type_name(table, part->type);
    case TYPE_QUESTION_FUNCTION_NAME: return find_function_name(table, part->type, false);
    case TYPE_QUESTION_SUPERTYPE: return find_supertype(table, part->type, other_type);
    case TYPE_QUESTION_BELOW: return is_subtype(table, part->type, other_type);
    case TYPE_QUESTION_HOLDS: return can_hold_value(table, part->type, other);
    case TYPE_QUESTION_ABSTRACT: return (description->kind == DESCRIPTION_ABSTRACT && !is_open_struct(part) && !is_signature_description(description)) || (description->kind == DESCRIPTION_UNION && !is_union_description(description));
    case TYPE_QUESTION_CONCRETE: return is_concrete_type(table, part->type);
    case TYPE_QUESTION_STRUCT:
        // The kinds up to that of a character are those of the primitive types and that of a text, which is a struct in Julia.
        if (part->kind == VALUE_PRIMITIVE || (is_open_struct(part) && part->count == OPEN_PRIMITIVE)) return false;
        return part->kind == VALUE_TEXT || is_open_struct(part) || is_signature_description(description) || (part->kind > VALUE_CHAR && description->kind != DESCRIPTION_ABSTRACT && description->kind != DESCRIPTION_UNION);
    case TYPE_QUESTION_MUTABLE: return is_open_struct(part) ? part->count == OPEN_MUTABLE_STRUCT : has_identity(description);
    case TYPE_QUESTION_VALUE: return make_type_value(table, part->type, other_type);
    case TYPE_QUESTION_BITS:
        if (has_open_variable(table, part->type)) stop_field(table, "`isbitstype` takes no type of a closure that uses a variable of an open type, because Julia has another type for each value; ask the value with `isbits`");
        return part->kind != VALUE_VAL && is_bits_type(table, part->type);
    case TYPE_QUESTION_DATA_TYPE:
        check_type_value(table, part->type);
        return (int64_t)asked;
    case TYPE_QUESTION_WITHOUT_BRACES: return find_type_without_braces(table, part->type, other_type);
    case TYPE_QUESTION_NUMBER: return part->type;
    case TYPE_QUESTION_VECTOR: return find_vector_type(table, part->type);
    case TYPE_QUESTION_BRACES: return fill_braces(table, part->type, (const Array *)other);
    case TYPE_QUESTION_OPEN_TUPLE: return fill_joined_braces(table, part->type, (const Array *)other, JOINED_OPEN_TUPLE);
    case TYPE_QUESTION_SAME: return is_same_type(table, part->type, other_type);
    case TYPE_QUESTION_PROMOTED: {
        // The address of the other type, and the types of `PromotedType.h`.
        const char *const *list = (const char *const *)other;
        return (int64_t)table[promote_types(table, part->type, find_julia_part((const TypeDescription *)list[0])->type, (const int64_t *)list[1])];
    }
    case TYPE_QUESTION_NEEDED: return (int64_t)table[find_converted_type(table, part->type)];
    default: fail("the code asks an unknown question about a type");
    }
}

// The slot of the list of the types right below an abstract type that only the run knows. `slot` is that of `below Any`, where the way along the types above it starts.
static int64_t find_list_below(char **table, int64_t slot, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (!is_any_type(table, type) && description->kind != DESCRIPTION_ABSTRACT)
        stop_field(table, "`subtypes` needs an abstract type of the program, and %s is no abstract type; test it with `isabstracttype` first", name_type(table, type));
    if (find_type_family(table, type))
        stop_field(table, "the types below %s, which only the run knows, are not in the language yet", name_type(table, type));
    const int64_t *supertypes = get_type_list(description);
    for (int64_t place = is_any_type(table, type) ? 0 : supertypes[0]; slot && place >= 0; place--) {
        int64_t above = place ? supertypes[place] : type;
        // The name of a type with braces came before it, and the list of the name has each type below the one with braces.
        if (find_type_family(table, above)) continue;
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

// The group of a member in a union of Julia: the types with one value, then the types whose values are only bits, then the other ones, and last the types that leave a type parameter open.
static int find_member_group(char **table, int64_t type) {
    if (get_type_place(table, type)) return 3;
    return has_one_value(table, type) ? 0 : is_concrete_type(table, type) && is_bits_type(table, type) ? 1 : 2;
}

// The order of two members of a union in Julia. In a group, the name of the module decides first: `Missing` is of `Base`, the other types of the language are of `Core`, and those of the program of `Main`.
// Then the names decide, where an array has the name `Array`.
static int compare_members(const void *first, const void *second) {
    int64_t types[2] = {*(const int64_t *)first, *(const int64_t *)second};
    const char *names[2];
    int groups[2], sizes[2];
    for (int index = 0; index < 2; index++) {
        const TypeDescription *description = (const TypeDescription *)named_table[types[index]];
        const JuliaPart *part = find_julia_part(description);
        int module = description->kind == DESCRIPTION_MISSING ? 0 : is_struct_kind(part->kind) || part->kind == VALUE_OPEN ? 2 : 1;
        groups[index] = 3 * find_member_group(named_table, types[index]) + module;
        names[index] = part->kind == VALUE_ARRAY ? "Array" : name_type(named_table, types[index]);
        names[index] += names[index][0] == '@';
        sizes[index] = (int)strcspn(names[index], "{");
    }
    if (groups[0] != groups[1]) return groups[0] - groups[1];
    int order = memcmp(names[0], names[1], sizes[0] < sizes[1] ? sizes[0] : sizes[1]);
    if (order != 0 || sizes[0] != sizes[1]) return order ? order : sizes[0] - sizes[1];
    return strcmp(name_type(named_table, types[0]), name_type(named_table, types[1]));
}

// `uniontypes(T)`: an array with the members of a union, or with the type itself.
static char *list_members(char **table, int64_t type, int64_t array_type, int64_t element_type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const int64_t *members = is_union_description(description) && !is_empty_union(description) ? get_type_list(description) : (const int64_t[]){1, type};
    int64_t count = members[0];
    mark_type(table, type);
    Array *array = (Array *)make_object(table, array_type, sizeof *array);
    *array = (Array){make_elements(table, array_type, count, sizeof(int64_t)), count, count};
    int64_t *types = (int64_t *)array->elements;
    memcpy(types, members + 1, count * sizeof *types);
    named_table = table;
    qsort(types, count, sizeof *types, compare_members);
    for (int64_t index = 0; index < count; index++) types[index] = make_type_value(table, types[index], element_type);
    return (char *)array;
}

// Whether Julia has type parameters for a type that the language keeps without them, or with a part that is no value of the language: the names of a tuple with names, a `Vararg`, or a `Type{Label}`.
static bool hides_parameters(char **table, int64_t type) {
    static const char *const names[] = {"IOBuffer", "IOContext", "Base.Condition", "Base.CodePointError", "Base.InvalidCharError"};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    TupleTypes parts;
    if (read_tuple_types(description, &parts)) return parts.repeated || is_signature_description(description);
    if (part->kind == VALUE_FUNCTION) return part->count > 0;
    if (part->kind == VALUE_POINTER || part->kind == VALUE_VAL || part->kind == VALUE_NAMED_TUPLE) return true;
    for (size_t index = 0; index < sizeof names / sizeof names[0]; index++)
        if (is_struct_kind(part->kind) && strcmp(name_type(table, type), names[index]) == 0) return true;
    return false;
}

// `T.parameters`: an array with the types and the values in the braces of a type, or with the types of the parts of a tuple type. Only a `DataType` has this field. `val_type` is the number of `Val`,
// whose description has the types of a symbol, a number and a `Bool`.
static char *list_parameters(char **table, int64_t type, int64_t val_type, int64_t array_type, int64_t type_type) {
    static const Text field = {10, "parameters"};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    const BracesPart *braces = find_braces_part(description);
    mark_type(table, type);
    int64_t place = get_type_place(table, type);
    if (place) stop(table, FAULT_FIELD, get_type_list((const TypeDescription *)table[type_type])[1 + place], (int64_t)find_symbol(table, &field));
    refuse_backtrace(table, type, "parameters");
    if (hides_parameters(table, type)) stop_field(table, "the field `parameters` of the type %s is not in the language yet", name_type(table, type));
    const int64_t vector[] = {part->count, PART_VALUE_NUMBER_START + 1};
    TupleTypes parts = {0};
    if (part->kind == VALUE_ARRAY) parts = (TupleTypes){2, 1, 0, vector};
    else if (braces) parts = (TupleTypes){braces->count, sizeof braces->parts[0] / sizeof(int64_t), 0, &braces->parts[0].type};
    else read_tuple_types(description, &parts);
    Array *array = (Array *)make_object(table, array_type, sizeof *array);
    *array = (Array){make_elements(table, array_type, parts.count, sizeof(char *)), parts.count, parts.count};
    char **values = (char **)array->elements;
    memset(values, 0, parts.count * sizeof *values);
    for (int64_t index = 0; index < parts.count; index++) {
        int64_t found = get_tuple_type(&parts, index), held = get_val_word(found);
        values[index] = is_part_value(found) ? make_open_value(table, find_julia_part((const TypeDescription *)table[val_type])->fields[get_val_kind(found) - VAL_SYMBOL], (const char *)&held)
                                             : (char *)make_type_value(table, found, type_type);
    }
    return (char *)array;
}

// `subtypes(T)` or `list_argument_types(f, place)`: an array with the types of a list, in the order of their names of now. `compiler/TypeQuestion.gl` describes the list.
// `asked` is the address of the description of `T` when only the run knows it, or NULL. The elements of the array have an open type when `element_type` is the number of
// `Type`. The slot 0 asks for the members of the type `asked`, and the number of `Val` below 0 for its type parameters. The slot of the list goes into the record of a test, as that of a description, and so does each name.
static char *list_types(char **table, int64_t slot, const char *asked, int64_t array_type, int64_t element_type) {
    if (!slot) return list_members(table, find_julia_part((const TypeDescription *)asked)->type, array_type, element_type);
    if (slot < 0) return list_parameters(table, find_julia_part((const TypeDescription *)asked)->type, -slot, array_type, element_type);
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
        if (types[index] < 0 && get_type_place(table, -types[index]))
            stop_field(table, "%s has the type `%s`, so an array of the type `Vector{DataType}` can not hold it", name_type(table, -types[index]),
                       is_type_of_many(table, -types[index]) ? "UnionAll" : "Union");
        if (types[index] < 0) stop_field(table, "%s is no value in the language, so no array can hold it", name_type(table, -types[index]));
        if (!types[index]) stop_field(table, "a method has a type with a type parameter at this place, which is no value in the language");
        read_type_name(table, types[index]);
    }
    named_table = table;
    qsort(types, count, sizeof *types, compare_type_names);
    for (int64_t index = 0; index < count; index++)
        types[index] = element_type ? make_type_value(table, types[index], element_type) : (int64_t)table[types[index]];
    return (char *)array;
}
