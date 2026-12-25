// The type of a list from a rule whose elements only the run knows, such as `[x for x in items]` for a `Vector{Any}`. `Machine.c` holds this file. As `collect` of Julia, the list
// has the type of the first element, and a wider one from each element on that does not fit: `promote_typejoin` of Julia finds it. An element `nothing` makes a union, two numbers
// have the nearest type above both, two structs their nearest abstract type, `Box{Int}` and `Box{String}` have `Box`, and two tuples join part by part.

// The types of the language that a joined type can need, in the order of `write_joined_types!` of `compiler/MadeType.gl`.
enum JoinedType { JOINED_ANY, JOINED_NOTHING, JOINED_NAMED_TUPLE, JOINED_VECTOR, JOINED_ABSTRACT_VECTOR };

static int64_t join_types(char **table, int64_t type, int64_t other, const int64_t *types);

// Adds a type and the types above it, from the next one on, without `Any`. The name `Box` stands behind `Box{Int}` in a description, and it is no type above it in Julia.
static void list_types_above(char **table, int64_t type, FormTypes *list) {
    const int64_t *above = get_type_list((const TypeDescription *)table[type]);
    add_form_type(list, false, type);
    for (int64_t index = 1; index <= above[0]; index++) {
        const BracesPart *braces = find_braces_part((const TypeDescription *)table[list->items[list->count - 1].type]);
        if (!braces || braces->family != above[index]) add_form_type(list, false, above[index]);
    }
}

_Noreturn static RARE void stop_join(char **table, int64_t type, int64_t other) {
    char reason[300];
    snprintf(reason, sizeof reason, "a list from a rule with elements of the types %.90s and %.90s", name_type(table, type), name_type(table, other));
    stop_match(table, reason);
}

// Whether the types are arrays or abstract types of the arrays: `Vector{Int}`, `Vector` or `AbstractVector{Int}`.
static bool is_array_family(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    return description->kind == DESCRIPTION_ARRAY || (braces && (braces->family == FAMILY_VECTOR || braces->family == FAMILY_ABSTRACT_ARRAY));
}

// The type of the elements of such a type, or 0 when it leaves the type open.
static int64_t get_element_type(const TypeDescription *description) {
    if (description->kind == DESCRIPTION_ARRAY) return find_julia_part(description)->count;
    const BracesPart *braces = find_braces_part(description);
    return braces->parts[0].is_limit ? 0 : braces->parts[0].type;
}

// The nearest type above two different types of arrays.
static int64_t join_array_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    const BracesPart *braces = find_braces_part(description), *other_braces = find_braces_part(other_description);
    bool is_vector = !braces || braces->family == FAMILY_VECTOR, is_other_vector = !other_braces || other_braces->family == FAMILY_VECTOR;
    if (is_vector && is_other_vector) return types[JOINED_VECTOR];
    int64_t element = get_element_type(description);
    if (!element || element != get_element_type(other_description)) return types[JOINED_ABSTRACT_VECTOR];
    FormTypes parts = {0};
    add_form_type(&parts, false, element);
    add_form_type(&parts, false, PART_VALUE_NUMBER_START + 1);
    int64_t found = find_braces_type(table, FAMILY_ABSTRACT_ARRAY, 0, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// The nearest type above two different types with the same name before their braces.
static int64_t join_braces(char **table, int64_t type, int64_t other) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]), *others = find_braces_part((const TypeDescription *)table[other]);
    for (int64_t index = 0; index < braces->count; index++)
        if (!braces->parts[index].is_limit && !others->parts[index].is_limit && braces->parts[index].type == others->parts[index].type) stop_join(table, type, other);
    return braces->family;
}

// The type of all parts of a tuple type from a place on.
static int64_t join_last_parts(char **table, const TupleTypes *parts, int64_t place, const int64_t *types) {
    int64_t count = parts->count + (parts->repeated != 0), joined = 0;
    for (; place < count; place++) joined = joined ? join_types(table, joined, get_tuple_type(parts, place), types) : get_tuple_type(parts, place);
    return joined;
}

// The nearest type above two tuple types without names. When their lengths differ, the last part repeats, as `Tuple{Int,Vararg{Int}}` for `Tuple{Int}` and `Tuple{Int,Int}`.
static int64_t join_tuple_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    TupleTypes parts, others;
    read_tuple_types((const TypeDescription *)table[type], &parts);
    read_tuple_types((const TypeDescription *)table[other], &others);
    int64_t count = parts.count + (parts.repeated != 0), other_count = others.count + (others.repeated != 0);
    if (count > other_count) return join_tuple_types(table, other, type, types);
    // Here `parts` is not the longer one. Its last part can repeat, and then it has a place in each longer tuple.
    bool is_shorter = count < other_count, repeats = is_shorter || parts.repeated || others.repeated;
    int64_t joined_count = is_shorter && !parts.repeated ? count : is_shorter ? count - 1 : count;
    FormTypes joined = {0};
    for (int64_t place = 0; place < joined_count; place++) add_form_type(&joined, false, join_types(table, get_tuple_type(&parts, place), get_tuple_type(&others, place), types));
    if (is_shorter) {
        int64_t last = join_last_parts(table, &others, joined_count, types);
        if (parts.repeated) last = join_types(table, parts.repeated, last, types);
        add_form_type(&joined, false, last);
    }
    // One of the types is that of a value, and it has the type number of `Tuple`.
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]), *other_part = find_julia_part((const TypeDescription *)table[other]);
    int64_t seed = part->kind == VALUE_TUPLE ? part->seed : other_part->seed;
    if (repeats && joined.count == 1 && is_any_type(table, joined.items[0].type)) {
        free(joined.items);
        return seed;
    }
    bool is_new;
    MadeType tuple = repeats ? (MadeType){.kind = VALUE_OPEN, .is_open_tuple = true, .above = joined} : (MadeType){.kind = VALUE_TUPLE, .seed = seed, .fields = joined};
    int64_t found = find_or_add_type(table, &tuple, &is_new);
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// `typejoin` of Julia for two types that are no unions: the nearest type above both.
static int64_t join_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    check_stack();
    mark_type(table, type);
    mark_type(table, other);
    if (is_type_below(table, type, other, NULL)) return other;
    if (is_type_below(table, other, type, NULL)) return type;
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    TupleTypes parts;
    if (read_tuple_types(description, &parts) || read_tuple_types(other_description, &parts))
        return read_tuple_types(description, &parts) && read_tuple_types(other_description, &parts) ? join_tuple_types(table, type, other, types) : types[JOINED_ANY];
    if (part->kind == VALUE_NAMED_TUPLE && other_part->kind == VALUE_NAMED_TUPLE) {
        // Julia keeps the names or the types that both have, as in `NamedTuple{names, Tuple{Int}} where names`, and the language has no such type.
        bool has_equal_parts = part->count == other_part->count;
        for (int64_t index = 0; has_equal_parts && index < part->count; index++) has_equal_parts = part->fields[2 * index + 1] == other_part->fields[2 * index + 1];
        if (has_equal_parts || has_equal_names(part, other_part)) stop_join(table, type, other);
        return types[JOINED_NAMED_TUPLE];
    }
    FormTypes above = {0}, others = {0};
    list_types_above(table, type, &above);
    list_types_above(table, other, &others);
    int64_t found = 0;
    for (int64_t place = 0; !found && place < others.count; place++)
        for (int64_t index = 0; !found && index < above.count; index++) {
            int64_t first = above.items[index].type, second = others.items[place].type;
            const TypeDescription *first_description = (const TypeDescription *)table[first], *second_description = (const TypeDescription *)table[second];
            const BracesPart *braces = find_braces_part(first_description), *other_braces = find_braces_part(second_description);
            if (first == second) found = first;
            else if (is_array_family(first_description) && is_array_family(second_description)) found = join_array_types(table, first, second, types);
            else if (braces && other_braces && braces->family == other_braces->family) found = join_braces(table, first, second);
        }
    free(above.items);
    free(others.items);
    return found ? found : types[JOINED_ANY];
}

// `promote_typejoin` of Julia: `Nothing` and another type make a union, and a union keeps its `Nothing`.
static int64_t widen_element_type(char **table, int64_t type, int64_t other, const int64_t *types) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t nothing = types[JOINED_NOTHING], rest = type == nothing ? 0 : type;
    bool has_nothing = type == nothing || other == nothing;
    if (has_members(description)) {
        // The type of a list has one member beside `Nothing`.
        const int64_t *members = get_type_list(description);
        has_nothing = true;
        for (int64_t index = 1; index <= members[0]; index++)
            if (members[index] != nothing) rest = members[index];
    }
    int64_t joined = other == nothing ? rest : rest ? join_types(table, rest, other, types) : other;
    if (!has_nothing || is_any_type(table, joined)) return joined;
    FormTypes members = {0};
    add_form_type(&members, false, nothing);
    add_form_type(&members, false, joined);
    int64_t found = find_union(table, &members);
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// The list from a rule, from an array with its elements as values of the type `Any`. `type` is the type of a list without elements.
static Array *collect_rule(char **table, int64_t type, const Array *values, const int64_t *types) {
    char *const *elements = (char *const *)values->elements;
    int64_t element = 0, last_type = 0;
    for (int64_t index = 0; index < values->count; index++) {
        int64_t found = find_value_type(table, elements[index]);
        if (found == last_type) continue;
        last_type = found;
        if (ready_count < made_count) complete_new_types(table);
        if (!element) element = found;
        else if (!is_type_below(table, found, element, NULL)) element = widen_element_type(table, element, found, types);
    }
    if (element) {
        FormTypes parts = {0};
        add_form_type(&parts, false, element);
        type = find_braces_type(table, FAMILY_VECTOR, 0, &parts, false).type;
        if (ready_count < made_count) complete_new_types(table);
    } else {
        element = find_julia_part((const TypeDescription *)table[type])->count;
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    mark_type(table, type);
    Array *array = make_undefined_array(table, type, values->count, description->size, NULL);
    for (int64_t index = 0; index < values->count; index++) write_open_value(table, element, array->elements + index * description->size, elements[index]);
    return array;
}
