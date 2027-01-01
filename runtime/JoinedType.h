// The nearest type above two types that only the run knows, `typejoin` of Julia, for the type of the elements of an array. `Machine.c` holds this file. Two numbers have the nearest type
// above both, two structs their nearest abstract type, `Box{Int}` and `Box{String}` have `Box`, and two tuples join part by part.

// The types of the language that a joined type can need, in the order of `write_array_types!` of `compiler/OpenOperation.gl`.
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
    snprintf(reason, sizeof reason, "an array without a written type, such as `Any[...]`, for values of the types %.90s and %.90s", name_type(table, type), name_type(table, other));
    stop_match(table, reason);
}

// Whether the types are arrays or abstract types of the arrays: `Vector{Int}`, `Vector`, `Matrix{Int}` or `AbstractVector{Int}`.
static bool is_array_family(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    return description->kind == DESCRIPTION_ARRAY || is_array_struct(description) || (braces && (braces->family == FAMILY_VECTOR || braces->family == FAMILY_ABSTRACT_ARRAY));
}

// The type of the elements of such a type, or 0 when it leaves the type open.
static int64_t get_element_type(const TypeDescription *description) {
    if (description->kind == DESCRIPTION_ARRAY) return find_julia_part(description)->count;
    const BracesPart *braces = find_braces_part(description);
    return braces->parts[0].is_limit ? 0 : braces->parts[0].type;
}

static int64_t join_braces(char **table, int64_t type, int64_t other, const int64_t *types);
static int64_t join_array_types(char **table, int64_t type, int64_t other, const int64_t *types);

// Whether a part of a type above a struct is a type parameter of the struct and no type around one: the `T` of `AbstractBox{T}`, and not the `Vector{T}` of `AbstractBox{Vector{T}}`.
static bool is_own_part(const BracesPart *own, const BracesPart *above, int64_t place) {
    for (int64_t index = 0; index < own->count; index++)
        if (own->parts[index].is_limit == above->parts[place].is_limit && own->parts[index].type == above->parts[place].type) return true;
    return false;
}

// Adds the types above the nearest type of two structs with the same name: the types that both have, and each type with braces joined with that of the other one.
static RARE void join_types_above(char **table, int64_t type, int64_t other, const int64_t *types, FormTypes *list) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    const int64_t *above = get_type_list(description), *other_above = get_type_list(other_description);
    const BracesPart *own = find_braces_part(description), *other_own = find_braces_part(other_description);
    for (int64_t index = 1; index <= above[0]; index++) {
        const TypeDescription *first = (const TypeDescription *)table[above[index]];
        const BracesPart *braces = find_braces_part(first);
        int64_t joined = above[index];
        // The name without braces also stands in the list, and it is above both.
        if (braces && braces->family != joined) joined = 0;
        for (int64_t place = 1; !joined && place <= other_above[0]; place++) {
            const TypeDescription *second = (const TypeDescription *)table[other_above[place]];
            const BracesPart *other_braces = find_braces_part(second);
            if (above[index] == other_above[place]) joined = above[index];
            if (joined || !other_braces || other_braces->family != braces->family || other_above[place] == braces->family) continue;
            for (int64_t part = 0; part < braces->count; part++) {
                bool is_equal = braces->parts[part].is_limit == other_braces->parts[part].is_limit && braces->parts[part].type == other_braces->parts[part].type;
                if (!is_equal && !(is_own_part(own, braces, part) && is_own_part(other_own, other_braces, part))) stop_join(table, type, other);
            }
            joined = is_array_family(first) ? join_array_types(table, above[index], other_above[place], types) : join_braces(table, above[index], other_above[place], types);
        }
        bool is_known = !joined;
        for (int64_t place = 0; place < list->count; place++) is_known |= list->items[place].type == joined;
        if (!is_known) add_form_type(list, false, joined);
    }
}

// Whether two types with the same name before their braces have the same type or value at a place there, and none of them is open.
static bool is_equal_part(const BracesPart *braces, const BracesPart *others, int64_t place) {
    return !braces->parts[place].is_limit && !others->parts[place].is_limit && braces->parts[place].type == others->parts[place].type;
}

// The nearest type above two different types with the same name before their braces. The parts that are equal stay, and each other part has the limit of its type parameter, as `join_type_parts` of the
// compiler does it: `Node{<:Any,Nothing}` for `Node{Int,Nothing}` and `Node{String,Nothing}`.
static RARE int64_t join_braces(char **table, int64_t type, int64_t other, const int64_t *types) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]), *others = find_braces_part((const TypeDescription *)table[other]);
    int64_t family = braces->family, equal_count = 0;
    for (int64_t index = 0; index < braces->count; index++) equal_count += is_equal_part(braces, others, index);
    if (equal_count == 0) return family;
    const TypeDescription *description = (const TypeDescription *)table[family];
    const BracesPart *limits = find_braces_part(description);
    FormTypes parts = {0};
    for (int64_t index = 0; index < braces->count; index++) {
        bool is_equal = is_equal_part(braces, others, index);
        add_form_type(&parts, !is_equal, is_equal ? braces->parts[index].type : limits ? limits->parts[index].type : types[JOINED_ANY]);
    }
    const int64_t *calls = find_kept_block(table, description->constructors);
    int64_t forms_slot = calls ? calls[2 + 2 * calls[0]] : 0;
    if (find_kept_block(table, forms_slot)) return find_braces_type(table, family, forms_slot, &parts, false).type;
    // No code of the program takes the name as a value that it calls. So the type needs no constructors, and the two types have the types above it.
    const JuliaPart *part = find_julia_part(description);
    MadeType made = {.kind = VALUE_OPEN, .family = family, .open_struct = is_open_struct(part) ? part->count : 0, .parts = parts};
    bool is_new;
    int64_t found = find_or_add_type(table, &made, &is_new);
    if (!is_new) return found;
    join_types_above(table, type, other, types, &made.above);
    made_types[found - SLOT_LIMIT - 1] = made;
    return found;
}

// The word of the number of dimensions of such a type, or 0 when it leaves the number open.
static RARE int64_t get_dimensions(const TypeDescription *description) {
    const BracesPart *braces = find_braces_part(description);
    if (!braces || braces->family == FAMILY_VECTOR) return PART_VALUE_NUMBER_START + 1;
    return braces->parts[1].is_limit ? 0 : braces->parts[1].type;
}

// The nearest type above two different types of arrays, or 0 when it is above the next types in the lists.
static RARE int64_t join_array_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    const BracesPart *braces = find_braces_part(description), *other_braces = find_braces_part(other_description);
    bool is_vector = !braces || braces->family == FAMILY_VECTOR, is_other_vector = !other_braces || other_braces->family == FAMILY_VECTOR;
    if (is_vector && is_other_vector) return types[JOINED_VECTOR];
    bool is_array = is_array_struct(description), is_other_array = is_array_struct(other_description);
    if (is_array && is_other_array) return join_braces(table, type, other, types);
    int64_t element = get_element_type(description);
    bool has_equal_elements = element && element == get_element_type(other_description);
    if (is_array || is_other_array) {
        if (!(is_array ? is_other_vector : is_vector)) return 0;
        if (has_equal_elements) stop_join(table, type, other);
        return is_array ? braces->family : other_braces->family;
    }
    if (get_dimensions(description) != PART_VALUE_NUMBER_START + 1 || get_dimensions(other_description) != PART_VALUE_NUMBER_START + 1) stop_join(table, type, other);
    if (!has_equal_elements) return types[JOINED_ABSTRACT_VECTOR];
    FormTypes parts = {0};
    add_form_type(&parts, false, element);
    add_form_type(&parts, false, PART_VALUE_NUMBER_START + 1);
    int64_t found = find_braces_type(table, FAMILY_ABSTRACT_ARRAY, 0, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    return found;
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
    check_type_stack(table);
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
            else if (braces && other_braces && braces->family == other_braces->family) found = join_braces(table, first, second, types);
        }
    free(above.items);
    free(others.items);
    if (ready_count < made_count) complete_new_types(table);
    return found ? found : types[JOINED_ANY];
}
