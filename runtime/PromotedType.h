// The type of the elements of an array without a written type, such as `[a, b]`, when only the run knows the types of the values. `Machine.c` holds this file. It is the rule of
// `compiler/ArrayType.gl`, `promote_type` of Julia: two types of numbers, of arrays and of pairs become one type, `Nothing` makes a union, and two other types have the nearest type above
// both, as `runtime/JoinedType.h` finds it. Below it stands the rule for a list from a rule, such as `[x for x in items]`, which changes no value.

// Behind the types of the language, the code gives the types of `runtime/JoinedType.h`, and the name `Pair` with the slot of its forms, or two zeros (`write_array_types!`).
enum { TYPES_JOINED = TAKES_NEEDED_TYPE + 1, TYPE_PAIR = TYPES_JOINED + JOINED_ABSTRACT_VECTOR + 1, FORMS_PAIR };

_Noreturn static RARE void stop_promotion(char **table, int64_t type, int64_t other) {
    char reason[300];
    snprintf(reason, sizeof reason, "an array without a written type, such as `Any[...]`, for values of the types %.90s and %.90s", name_type(table, type), name_type(table, other));
    stop_match(table, reason);
}

// Whether the name before the braces of a type is one of the names in a list, which ends with NULL. Julia prints some names with their module.
static bool has_family_name(char **table, int64_t type, const char *const *names) {
    const char *text = name_type(table, type);
    if (!strncmp(text, "Base.", 5)) text += 5;
    size_t size = strcspn(text, "{");
    for (; *names; names++)
        if (strlen(*names) == size && !memcmp(text, *names, size)) return true;
    return false;
}

static const char *const pair_names[] = {"Pair", NULL};
static const char *const range_names[] = {"UnitRange", "StepRange", "OneTo", "AbstractUnitRange", "OrdinalRange", "AbstractRange", NULL};

// The type of two pairs, whose parts have a type each.
static int64_t promote_pair_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    const BracesPart *braces = find_braces_part((const TypeDescription *)table[type]), *others = find_braces_part((const TypeDescription *)table[other]);
    int64_t forms_slot = types[TYPE_PAIR] == braces->family ? types[FORMS_PAIR] : 0;
    if (!forms_slot) stop_promotion(table, type, other);
    FormTypes parts = {0};
    for (int64_t index = 0; index < braces->count; index++) add_form_type(&parts, false, promote_types(table, braces->parts[index].type, others->parts[index].type, types));
    int64_t found = find_braces_type(table, braces->family, forms_slot, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// The type of the elements for two types that are not `Nothing`.
static int64_t promote_value_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    const TypeDescription *description = (const TypeDescription *)table[type], *other_description = (const TypeDescription *)table[other];
    const JuliaPart *part = find_julia_part(description), *other_part = find_julia_part(other_description);
    if (is_number_kind(part->kind) && is_number_kind(other_part->kind)) return types[number_kinds[find_common_kind(part->kind, other_part->kind)].type];
    // Also a struct of the program below `Number`, whose own `convert` or constructor then takes the `Bool`.
    if (part->kind == VALUE_BOOL && is_type_below(table, other, types[TYPE_NUMBER], NULL)) return other;
    if (other_part->kind == VALUE_BOOL && is_type_below(table, type, types[TYPE_NUMBER], NULL)) return type;
    if (description->kind == DESCRIPTION_ARRAY && other_description->kind == DESCRIPTION_ARRAY) {
        int64_t promoted = promote_types(table, part->count, other_part->count, types);
        return promoted == part->count ? type : promoted == other_part->count ? other : types[TYPES_JOINED + JOINED_VECTOR];
    }
    const BracesPart *braces = find_braces_part(description), *others = find_braces_part(other_description);
    if (braces && others && braces->family == others->family && part->kind != VALUE_OPEN && other_part->kind != VALUE_OPEN && has_family_name(table, type, pair_names))
        return promote_pair_types(table, type, other, types);
    int64_t joined = join_types(table, type, other, types + TYPES_JOINED);
    if (!is_any_type(table, joined) && has_family_name(table, joined, range_names)) stop_promotion(table, type, other);
    return joined;
}

static bool holds_nothing(char **table, int64_t type, const int64_t *types) { return is_type_below(table, types[TYPES_JOINED + JOINED_NOTHING], type, NULL); }

// A type without `Nothing`, or 0 for `Nothing`.
static int64_t drop_nothing_type(char **table, int64_t type, const int64_t *types) {
    int64_t nothing = types[TYPES_JOINED + JOINED_NOTHING];
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (type == nothing) return 0;
    if (!has_members(description) || !holds_nothing(table, type, types)) return type;
    const int64_t *members = get_type_list(description);
    FormTypes rest = {0};
    for (int64_t index = 1; index <= members[0]; index++)
        if (members[index] != nothing) add_form_type(&rest, false, members[index]);
    int64_t found = find_union(table, &rest);
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// The same, but a union with more types gives the nearest type above them, because Julia changes no value for it.
static int64_t find_type_beside_nothing(char **table, int64_t type, const int64_t *types) {
    const int64_t *joined = types + TYPES_JOINED;
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (type == joined[JOINED_NOTHING]) return 0;
    if (!has_members(description)) return type;
    const int64_t *members = get_type_list(description);
    int64_t rest = 0;
    for (int64_t index = 1; index <= members[0]; index++)
        if (members[index] != joined[JOINED_NOTHING]) rest = rest ? join_types(table, rest, members[index], joined) : members[index];
    return rest;
}

// The union of a type and `Nothing`.
static int64_t add_nothing_type(char **table, int64_t type, const int64_t *types) {
    FormTypes members = {0};
    add_form_type(&members, false, types[TYPES_JOINED + JOINED_NOTHING]);
    const TypeDescription *description = (const TypeDescription *)table[type];
    const int64_t *parts = has_members(description) ? get_type_list(description) : NULL;
    for (int64_t index = 1; parts && index <= parts[0]; index++) add_form_type(&members, false, parts[index]);
    if (!parts) add_form_type(&members, false, type);
    int64_t found = find_union(table, &members);
    if (ready_count < made_count) complete_new_types(table);
    return found;
}

// `promote_type` of Julia.
static int64_t promote_types(char **table, int64_t type, int64_t other, const int64_t *types) {
    check_type_stack(table);
    if (ready_count < made_count) complete_new_types(table);
    mark_type(table, type);
    mark_type(table, other);
    if (is_type_below(table, type, other, NULL)) return other;
    if (is_type_below(table, other, type, NULL)) return type;
    bool has_nothing = holds_nothing(table, type, types) || holds_nothing(table, other, types);
    int64_t rest = drop_nothing_type(table, type, types), other_rest = drop_nothing_type(table, other, types);
    int64_t promoted = !rest ? other_rest : !other_rest ? rest : is_type_below(table, rest, other_rest, NULL) ? other_rest : is_type_below(table, other_rest, rest, NULL) ? rest
                     : promote_value_types(table, find_type_beside_nothing(table, type, types), find_type_beside_nothing(table, other, types), types);
    return !has_nothing || is_any_type(table, promoted) ? promoted : add_nothing_type(table, promoted, types);
}

// `promote_typejoin` of Julia, for the type of a list from a rule: the nearest type above both, and `Nothing` makes a union.
static int64_t widen_element_type(char **table, int64_t type, int64_t other, const int64_t *types) {
    bool has_nothing = holds_nothing(table, type, types) || holds_nothing(table, other, types);
    int64_t rest = find_type_beside_nothing(table, type, types), other_rest = find_type_beside_nothing(table, other, types);
    int64_t joined = !rest ? other_rest : !other_rest ? rest : join_types(table, rest, other_rest, types + TYPES_JOINED);
    return !has_nothing || is_any_type(table, joined) ? joined : add_nothing_type(table, joined, types);
}

static int64_t find_element_type(char **table, ElementTypes *found, const int64_t *types) {
    int64_t type = found->types.count ? found->types.items[0].type : found->last;
    for (int64_t index = 1; index < found->types.count; index++) type = promote_types(table, type, found->types.items[index].type, types);
    free(found->types.items);
    return type;
}
