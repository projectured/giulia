// The match of a call with a method with type parameters, which `Machine.c` includes. As `compiler/TypeMatch.gl` does for the types that the compiler knows, it finds a
// type for each type parameter of the method: `f([1, 2])` gives `T` the type `Int` for `f(items::Vector{T}) where {T}`. A random comparison calls both and stock Julia.
//
// The block of `methods` has the types of such a method as forms, which `compiler/SelectionCode.gl` writes. A form is a list of words of 8 bytes: the kind of the form,
// and then for each kind:
//
// - TYPE_FORM_KNOWN: the number of a type without a type parameter, or in braces the word of a value, such as that of the 1 in `AbstractArray{T,1}`
// - TYPE_FORM_PARAMETER: the place of the type parameter, from 0 on
// - TYPE_FORM_LIMIT: a form. It stands only in braces, as `<:T` in `Vector{<:T}`.
// - TYPE_FORM_BRACES: the type number of the name before the braces, `FAMILY_VECTOR`, `FAMILY_ABSTRACT_ARRAY`, `TYPE_FAMILY` or `VAL_FAMILY`; the number of the forms in the braces; and these forms
// - TYPE_FORM_UNION: the number of the members, and their forms
// - TYPE_FORM_TUPLE: the number of the parts, and their forms
// - TYPE_FORM_REPEATED: a form. It stands only as the last part of a tuple, as `Vararg{T}`, for each part from there on.
// - TYPE_FORM_NAMED_TUPLE: the number of a type of a tuple with the same names, the number of the parts, and their forms
// - TYPE_FORM_ADDRESS: nothing more. The description of an address for C does not say the type of its target.
// - TYPE_FORM_SYMBOL: a symbol in the braces of a `Val`: the number of the words after this one, the count of its bytes, and the bytes in words
// - TYPE_FORM_COUNTED: the form of a count and the form of a type. It stands as `TYPE_FORM_REPEATED`, for `Vararg{T,N}`: the count of the parts from there on is that of the first form.

enum { TYPE_FORM_KNOWN, TYPE_FORM_PARAMETER, TYPE_FORM_LIMIT, TYPE_FORM_BRACES, TYPE_FORM_UNION, TYPE_FORM_TUPLE, TYPE_FORM_NAMED_TUPLE, TYPE_FORM_ADDRESS, TYPE_FORM_REPEATED, TYPE_FORM_SYMBOL = 11,
       TYPE_FORM_COUNTED };

// A match keeps its data in one struct, so a copy of it is one assignment. A call that needs more ends the run.
enum { PARAMETER_LIMIT = 8, MEMBER_LIMIT = 16, CHOICE_LIMIT = 16 };

// The numbers before the braces of `Type{Label}` and of `Val{:dark}`. Only a value that is a type and a `Val` have such types.
enum { TYPE_FAMILY = -1, VAL_FAMILY = -2 };

// The members of a union, or one type. A tuple in the place of an open type has its types in its value, and its type number is that of `Tuple` or of `NamedTuple`. Such a number is
// negative here, because the same number in braces is the type `Tuple` itself. A value that is a type has the number of `DataType`, `UnionAll` or `Union` and its own number (`is_type_value`).
// A `Val` has its key, which is also the value in its braces (`is_part_value`).
typedef struct {
    int64_t count;
    int64_t types[MEMBER_LIMIT];
} TypeSet;

typedef struct {
    char **table;
    TypeReads *reads;
    int64_t parameter_count;
    bool has_equal[PARAMETER_LIMIT];
    TypeSet lower[PARAMETER_LIMIT];     // for each type parameter, the type that it is or has below it; without a member when nothing says it
    TypeSet equal[PARAMETER_LIMIT];     // the type that it is, because it stands in braces, when `has_equal` says so
    bool takes_each[PARAMETER_LIMIT];   // that the call has `Val` itself for `Val{K}`, or `DataType` for `Type{T}`. It fits only when no other place says something about the type parameter.
    int64_t value_counts[PARAMETER_LIMIT];      // how many places of the group of the match have the type parameter itself as their type: `count_group_uses` of the compiler
    int64_t largest_counts[PARAMETER_LIMIT];    // the largest of these counts of the groups that the match left
    int64_t upper_count, upper_places[CHOICE_LIMIT];    // the type parameters that must be below a type, because they stand in a union in braces
    TypeSet uppers[CHOICE_LIMIT];       // and this type
    int64_t choice_place;               // how many unions the match met until now
    bool *needs_parts;                  // gets `true` when only the types in the value of a tuple say whether the method fits; NULL when the run then ends
} TypeMatch;

// The member that each union of a method takes now, and how many ways the union has. A search tries the ways one after the other.
typedef struct {
    int64_t count, taken[CHOICE_LIMIT], ways[CHOICE_LIMIT];
} TypeChoices;

static bool holds_val(char **table, int64_t type);
static bool is_type_of_types(char **table, int64_t type);
static bool is_any_type(char **table, int64_t type);

_Noreturn static RARE void stop_match(char **table, const char *reason) {
    snprintf(fault_text, sizeof fault_text, "%s is not in the language yet", reason);
    stop(table, FAULT_NOT_YET, 0, 0);
}

// The type of a value: `DataType`, `UnionAll` or `Union` for a value that is a type, and `Val` for each `Val`.
static int64_t get_stored_type(int64_t type) { return is_type_value(type) ? (type & ~TYPE_VALUE_MARK) >> 32 : is_part_value(type) ? selected_val_type : type; }

static const TypeDescription *read_member(TypeMatch *match, int64_t type) { return read_type(match->table, type < 0 ? -type : get_stored_type(type), match->reads); }

_Noreturn static RARE void stop_tuple_match(char **table) { stop_match(table, "a call that selects a method with type parameters by the types in a tuple"); }

// Gives `false` for a match that only the types in the value of a tuple decide. The caller of the match looks whether it needs the answer.
static RARE bool miss_tuple_parts(TypeMatch *match) {
    if (!match->needs_parts) stop_tuple_match(match->table);
    *match->needs_parts = true;
    return false;
}

static void add_member(TypeMatch *match, TypeSet *set, int64_t type) {
    for (int64_t index = 0; index < set->count; index++)
        if (set->types[index] == type) return;
    if (set->count == MEMBER_LIMIT) stop_match(match->table, "a type parameter for more than 16 types");
    set->types[set->count++] = type;
}

// Adds a type, a value in braces, or each member of a union. `Any` and `Type` are one type here.
static void add_type(TypeMatch *match, TypeSet *set, int64_t type) {
    if (is_part_value(type)) {
        add_member(match, set, type);
        return;
    }
    const TypeDescription *description = read_type(match->table, type, match->reads);
    const int64_t *members = description->places + description->place_count;
    if (!has_members(description)) {
        add_member(match, set, type);
        return;
    }
    for (int64_t index = 1; index <= members[0]; index++) add_member(match, set, members[index]);
}

static TypeSet make_type_set(TypeMatch *match, int64_t type) {
    TypeSet set = {0};
    add_type(match, &set, type);
    return set;
}

static bool holds_parts(const TypeDescription *description) {
    int64_t kind = find_julia_part(description)->kind;
    return description->kind == DESCRIPTION_REPEATED || kind == VALUE_TUPLE || kind == VALUE_NAMED_TUPLE || kind == VALUE_OPEN_TUPLE;
}

// Whether a type is below another one. Only the value of a tuple in the place of an open type says whether it is below a tuple type.
static bool is_member_below(TypeMatch *match, int64_t type, int64_t other) {
    if (is_part_value(other)) return type == other;
    // Without a method for a `Val`, the word is a value in the braces of another type.
    if (is_part_value(type) && !selected_val_type) return other > 0 && is_any_type(match->table, other);
    type = get_stored_type(type);
    if (type == other || type == -other) return type < 0 || other > 0;
    if (type > 0 && other > 0) return is_type_below(match->table, type, other, match->reads);
    const TypeDescription *description = read_member(match, other);
    if (type > 0) {
        return holds_parts(read_member(match, type)) && miss_tuple_parts(match);
    }
    if (description->kind == DESCRIPTION_UNION) {
        const int64_t *members = description->places + description->place_count;
        if (members[1] == 0) return true;
        for (int64_t index = 1; index <= members[0]; index++)
            if (is_member_below(match, type, members[index])) return true;
        return false;
    }
    return description->kind != DESCRIPTION_TUPLE && holds_parts(description) && miss_tuple_parts(match);
}

static bool is_set_below(TypeMatch *match, const TypeSet *set, const TypeSet *other) {
    for (int64_t index = 0; index < set->count; index++) {
        bool is_below = false;
        for (int64_t place = 0; place < other->count && !is_below; place++) is_below = is_member_below(match, set->types[index], other->types[place]);
        if (!is_below) return false;
    }
    return true;
}

static bool is_same_set(TypeMatch *match, const TypeSet *set, const TypeSet *other) { return is_set_below(match, set, other) && is_set_below(match, other, set); }

// The word after a form.
static const int64_t *skip_form(const int64_t *form) {
    switch (*form++) {
    case TYPE_FORM_KNOWN: case TYPE_FORM_PARAMETER: return form + 1;
    case TYPE_FORM_SYMBOL: return form + 1 + form[0];
    case TYPE_FORM_LIMIT: case TYPE_FORM_REPEATED: return skip_form(form);
    case TYPE_FORM_COUNTED: return skip_form(skip_form(form));
    case TYPE_FORM_ADDRESS: return form;
    case TYPE_FORM_BRACES: case TYPE_FORM_NAMED_TUPLE: form++;
    }
    int64_t count = *form++;
    for (int64_t index = 0; index < count; index++) form = skip_form(form);
    return form;
}

// The member that the next union of the match takes, from 0 on.
static int64_t choose_member(TypeMatch *match, TypeChoices *choices, int64_t ways) {
    int64_t place = match->choice_place++;
    if (place == CHOICE_LIMIT) stop_match(match->table, "a method with more than 16 unions with type parameters");
    if (place == choices->count) {
        choices->taken[place] = 0;
        choices->ways[place] = ways;
        choices->count++;
    }
    return choices->taken[place];
}

// Changes the choices of a search to the next ones. Returns whether there are some.
static bool take_next_choices(TypeChoices *choices) {
    while (choices->count > 0 && choices->taken[choices->count - 1] + 1 >= choices->ways[choices->count - 1]) choices->count--;
    if (choices->count == 0) return false;
    choices->taken[choices->count - 1]++;
    return true;
}

// The types in the braces of a type, or of the type above it with the name `family`. The description of an array has the type of its elements at another place.
typedef struct {
    int64_t count;
    struct {
        int64_t is_limit, type;
    } parts[PARAMETER_LIMIT];
} TypeParts;

static bool find_type_parts(TypeMatch *match, int64_t type, int64_t family, bool takes_above, TypeParts *found) {
    if (family == (is_type_value(type) ? TYPE_FAMILY : VAL_FAMILY) && type & TYPE_VALUE_MARK && type > 0) {
        found->count = 1;
        found->parts[0].is_limit = 0;
        found->parts[0].type = is_part_value(type) ? type : (uint32_t)type;
        return true;
    }
    const TypeDescription *description = read_member(match, type);
    if (description->kind == DESCRIPTION_REPEATED) return false;
    const BracesPart *braces = find_braces_part(description);
    if (description->kind == DESCRIPTION_ARRAY || (braces && braces->family == FAMILY_VECTOR)) {
        // `AbstractArray{Int,1}` is above `Vector{Int}`, and no description lists it.
        found->count = family == FAMILY_ABSTRACT_ARRAY ? 2 : 1;
        found->parts[0].is_limit = braces ? braces->parts[0].is_limit : 0;
        found->parts[0].type = braces ? braces->parts[0].type : find_julia_part(description)->count;
        found->parts[1].is_limit = 0;
        found->parts[1].type = PART_VALUE_NUMBER_START + 1;
        return family == FAMILY_VECTOR || (takes_above && family == FAMILY_ABSTRACT_ARRAY);
    }
    if (description->kind != DESCRIPTION_UNION && takes_above && !(braces && braces->family == family)) {
        const int64_t *above = description->places + description->place_count;
        for (int64_t index = 1; index <= above[0] && !(braces && braces->family == family); index++)
            braces = find_braces_part(read_type(match->table, above[index], match->reads));
    }
    if (!braces || braces->family != family) return false;
    if (braces->count > PARAMETER_LIMIT) stop_match(match->table, "a type with more than 8 types in its braces");
    found->count = braces->count;
    for (int64_t index = 0; index < braces->count; index++) {
        found->parts[index].is_limit = braces->parts[index].is_limit;
        found->parts[index].type = braces->parts[index].type;
    }
    return true;
}

// Ends the run for an address, because only its name says the type of its target.
static bool is_address(TypeMatch *match, int64_t type) {
    if (find_julia_part(read_member(match, type))->kind != VALUE_POINTER) return false;
    stop_match(match->table, "a call that selects a method with type parameters by the type of an address");
}

// Whether a value in the braces of a `Val` is that of a form.
static bool is_form_value(int64_t key, const int64_t *form) {
    if (!is_part_value(key) || get_val_kind(key) != VAL_SYMBOL) return false;
    const Text *symbol = (const Text *)get_val_word(key);
    return symbol->count == form[2] && memcmp(symbol->bytes, form + 3, symbol->count) == 0;
}

// Reads the types of the parts of a tuple type. Returns whether it has the names of the form.
static bool find_tuple_types(TypeMatch *match, int64_t type, const int64_t *form, TupleTypes *found) {
    const TypeDescription *description = read_type(match->table, type, match->reads);
    if (*form == TYPE_FORM_TUPLE) return read_tuple_types(description, found);
    const JuliaPart *part = find_julia_part(description);
    if (part->kind != VALUE_NAMED_TUPLE || !has_equal_names(part, find_julia_part(read_type(match->table, form[1], match->reads)))) return false;
    *found = (TupleTypes){part->count, 2, 0, part->fields + 1};
    return true;
}

static bool fit_type(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form);
static bool equal_type(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form);
static bool match_tuple(TypeMatch *match, TypeChoices *choices, int64_t type, const int64_t *form, bool is_equal);

static bool is_value_set(const TypeSet *set) { return set->count && is_part_value(set->types[0]); }

// The type of a type parameter is the union of the types that stand below it. The 3 of `Tag{3}` can stand there too, for `Tag{<:T}`.
static void add_lower_type(TypeMatch *match, int64_t place, const TypeSet *type) {
    TypeSet *lower = &match->lower[place];
    if (lower->count && (is_value_set(lower) || is_value_set(type)) && lower->types[0] != type->types[0])
        stop_match(match->table, "a type parameter above a value in the braces of a type and above another type or value");
    if (lower->count == 0 || is_set_below(match, lower, type)) {
        *lower = *type;
    } else if (!is_set_below(match, type, lower)) {
        for (int64_t index = 0; index < type->count; index++) add_member(match, lower, type->types[index]);
    }
}

// Each member of a union must fit. They are the types of one value, so they count as one.
static bool fit_each_member(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    int64_t first_counts[PARAMETER_LIMIT], counts[PARAMETER_LIMIT];
    memcpy(first_counts, match->value_counts, sizeof first_counts);
    memcpy(counts, match->value_counts, sizeof counts);
    for (int64_t index = 0; index < type->count; index++) {
        memcpy(match->value_counts, first_counts, sizeof first_counts);
        TypeSet member = {.count = 1, .types = {type->types[index]}};
        if (!fit_type(match, choices, &member, form)) return false;
        for (int64_t place = 0; place < match->parameter_count; place++)
            if (match->value_counts[place] > counts[place]) counts[place] = match->value_counts[place];
    }
    memcpy(match->value_counts, counts, sizeof counts);
    return true;
}

// The order of the members of a union is that of Julia: first those without a type parameter, and last a type parameter itself.
static bool fit_member(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    const int64_t *members[MEMBER_LIMIT], *parameter = NULL, *member = form + 2;
    int64_t count = 0;
    for (int64_t index = 0; index < form[1]; index++, member = skip_form(member)) {
        if (*member == TYPE_FORM_KNOWN) {
            if (is_member_below(match, type->types[0], member[1])) return true;
        } else if (*member == TYPE_FORM_PARAMETER) {
            parameter = member;
        } else {
            if (count == MEMBER_LIMIT - 1) stop_match(match->table, "a union with more than 16 types with type parameters");
            members[count++] = member;
        }
    }
    if (parameter && !has_open_part(read_member(match, type->types[0]))) members[count++] = parameter;
    return count > 0 && fit_type(match, choices, type, members[choose_member(match, choices, count)]);
}

// Whether a type is below a limit of the method, and keep what this says about the type parameters. The places of a type parameter in a limit are a group of their own.
static bool fit_limit(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    if (is_value_set(type)) {
        // Only `Any` and a type parameter take a value in braces, such as the 3 of `Tag{3}`.
        if (*form == TYPE_FORM_UNION) stop_match(match->table, "a call that selects a method with a type such as `Tag{<:Union{Int,T}}` by a value in the braces of a type");
        if (*form == TYPE_FORM_PARAMETER) add_lower_type(match, form[1], type);
        return *form == TYPE_FORM_PARAMETER || (*form == TYPE_FORM_KNOWN && is_any_type(match->table, form[1]));
    }
    int64_t counts[PARAMETER_LIMIT];
    memcpy(counts, match->value_counts, sizeof counts);
    memset(match->value_counts, 0, sizeof match->value_counts);
    if (!fit_type(match, choices, type, form)) return false;
    for (int64_t place = 0; place < match->parameter_count; place++)
        if (match->value_counts[place] > match->largest_counts[place]) match->largest_counts[place] = match->value_counts[place];
    memcpy(match->value_counts, counts, sizeof counts);
    return true;
}

// Whether a type stands for each value of a family: `Val` for `Val{K}`, and `DataType` or `Type` for `Type{T}`. Only a question such as `hasmethod(f, Tuple{Val,Int})` has such a type, because
// a call has the value itself.
static bool is_whole_family(TypeMatch *match, int64_t type, int64_t family) {
    if ((family != TYPE_FAMILY && family != VAL_FAMILY) || type <= 0 || type & TYPE_VALUE_MARK) return false;
    if (family == VAL_FAMILY) return type == selected_val_type;
    return find_julia_part(read_member(match, type))->kind == VALUE_DATA_TYPE || is_type_of_types(match->table, type);
}

// Whether the form in the braces of `Val{K}` or of `Type{T}` takes each value.
static bool fit_whole_family(TypeMatch *match, const int64_t *form) {
    if (*form == TYPE_FORM_LIMIT && form[1] == TYPE_FORM_PARAMETER) stop_match(match->table, "a question whether a method with `Type{<:T}` takes a type such as `DataType`");
    if (*form == TYPE_FORM_LIMIT) return form[1] == TYPE_FORM_KNOWN && is_any_type(match->table, form[2]);
    if (*form != TYPE_FORM_PARAMETER || match->has_equal[form[1]]) return false;
    match->has_equal[form[1]] = match->takes_each[form[1]] = true;
    return true;
}

// Whether each value of a type can have the type of a form, and keep what this says about the type parameters.
static bool fit_type(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    check_type_stack(match->table);
    if (*form == TYPE_FORM_PARAMETER) {
        TypeSet held = *type;
        if (held.count) held.types[0] = get_stored_type(held.types[0]);
        if (held.count && holds_val(match->table, llabs(held.types[0]))) stop_match(match->table, "a type parameter that is the type of a `Val`");
        add_lower_type(match, form[1], &held);
        match->value_counts[form[1]]++;
        return true;
    }
    if (*form == TYPE_FORM_KNOWN) {
        for (int64_t index = 0; index < type->count; index++)
            if (!is_member_below(match, type->types[index], form[1])) return false;
        return true;
    }
    if (type->count != 1) return fit_each_member(match, choices, type, form);
    if (*form == TYPE_FORM_ADDRESS) return is_address(match, type->types[0]);
    if (*form == TYPE_FORM_UNION) return fit_member(match, choices, type, form);
    if (*form == TYPE_FORM_TUPLE || *form == TYPE_FORM_NAMED_TUPLE) {
        if (type->types[0] < 0) {
            if (has_part_names(find_julia_part(read_member(match, type->types[0]))) != (*form == TYPE_FORM_NAMED_TUPLE)) return false;
            return miss_tuple_parts(match);
        }
        // `@NamedTuple{a::Int}` is `NamedTuple{(:a,),Tuple{Int}}`, so its parts stand in braces and are equal types.
        return match_tuple(match, choices, type->types[0], form, *form == TYPE_FORM_NAMED_TUPLE);
    }
    if (is_whole_family(match, type->types[0], form[1])) return fit_whole_family(match, form + 3);
    TypeParts parts;
    int64_t count = form[2];
    if (!find_type_parts(match, type->types[0], form[1], true, &parts) || parts.count < count) return false;
    form += 3;
    for (int64_t index = 0; index < count; index++, form = skip_form(form)) {
        TypeSet inner = make_type_set(match, parts.parts[index].type);
        if (*form == TYPE_FORM_LIMIT) {
            if (!fit_limit(match, choices, &inner, form + 1)) return false;
        } else if (parts.parts[index].is_limit || !equal_type(match, choices, &inner, form)) {
            return false;
        }
    }
    return true;
}

// Whether the parts of a tuple type, or the types in its braces with `is_equal`, are those of the form of a tuple.
static bool match_tuple(TypeMatch *match, TypeChoices *choices, int64_t type, const int64_t *form, bool is_equal) {
    TupleTypes parts;
    bool is_counted = false;
    if (!find_tuple_types(match, type, form, &parts)) return false;
    form += *form == TYPE_FORM_TUPLE ? 1 : 2;
    int64_t count = *form++;
    const int64_t *last = form;
    for (int64_t index = 1; index < count; index++) last = skip_form(last);
    if (count > 0 && *last == TYPE_FORM_COUNTED) {
        // `Tuple{Int,Vararg{T,N}}` gives `N` the number 2 for a tuple with three parts.
        count--;
        if (parts.count < count || (parts.repeated && is_equal)) return false;
        if (parts.repeated) stop_match(match->table, "a call that selects a method with a type such as `NTuple{N,Int}` by a tuple type whose last part repeats");
        TypeSet left = {.count = 1, .types = {PART_VALUE_NUMBER_START + parts.count - count}};
        if (!equal_type(match, choices, &left, last + 1)) return false;
        last = skip_form(last + 1) - 1;
        is_counted = true;
    }
    bool has_repeated = is_counted || (count > 0 && *last == TYPE_FORM_REPEATED);
    count -= has_repeated && !is_counted;
    if (is_counted || (has_repeated && !is_equal) ? parts.count < count : parts.count != count) return false;
    if (parts.repeated ? !has_repeated : is_equal && has_repeated && !is_counted) return false;
    // A part that repeats stands for two parts or more, so a type parameter that it gives a type two times takes only one exact type.
    int64_t compared = parts.count + (!parts.repeated ? 0 : is_equal ? 1 : 2);
    for (int64_t place = 0; place < compared; place++) {
        TypeSet inner = make_type_set(match, get_tuple_type(&parts, place));
        const int64_t *part_form = place < count ? form : last + 1;
        if (!(is_equal ? equal_type(match, choices, &inner, part_form) : fit_type(match, choices, &inner, part_form))) return false;
        if (place < count) form = skip_form(form);
    }
    return true;
}

// `Union{Nothing,Int}` gives the `T` of `Union{Nothing,T}` the type `Int`: the members with a type parameter get the members of the type that no other member has.
static bool equal_union(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    TypeSet left = *type;
    const int64_t *parameter = NULL, *member = form + 2;
    for (int64_t index = 0; index < form[1]; index++, member = skip_form(member)) {
        if (*member != TYPE_FORM_KNOWN) continue;
        TypeSet written = make_type_set(match, member[1]);
        if (!is_set_below(match, &written, type)) return false;
        int64_t kept = 0;
        for (int64_t place = 0; place < left.count; place++)
            if (!is_member_below(match, left.types[place], member[1])) left.types[kept++] = left.types[place];
        left.count = kept;
    }
    member = form + 2;
    for (int64_t index = 0; index < form[1]; index++, member = skip_form(member)) {
        if (*member == TYPE_FORM_KNOWN) continue;
        if (*member == TYPE_FORM_PARAMETER) {
            parameter = member;
            continue;
        }
        if (left.count == 0) return false;
        TypeSet taken = {.count = 1, .types = {left.types[choose_member(match, choices, left.count)]}};
        if (!equal_type(match, choices, &taken, member)) return false;
        int64_t kept = 0;
        for (int64_t place = 0; place < left.count; place++)
            if (!is_member_below(match, left.types[place], taken.types[0])) left.types[kept++] = left.types[place];
        left.count = kept;
    }
    if (!parameter) return left.count == 0;
    if (match->upper_count == CHOICE_LIMIT) stop_match(match->table, "a method with more than 16 unions with type parameters");
    match->upper_places[match->upper_count] = parameter[1];
    match->uppers[match->upper_count++] = *type;
    return left.count == 0 || fit_type(match, choices, &left, parameter);
}

// Whether the type of a limit in two braces is below the one of the method. Such a limit gives a type parameter no type, as in Julia, so the search over the members of its unions is one of its own.
static bool fits_inner_limit(const TypeMatch *match, const TypeSet *type, const int64_t *form) {
    TypeChoices choices = {0};
    while (true) {
        TypeMatch inner_match = *match;
        inner_match.choice_place = 0;
        if (fit_type(&inner_match, &choices, type, form)) return true;
        if (!take_next_choices(&choices)) return false;
    }
}

// Whether a type in braces is the one of the method at this place, and keep what this says about the type parameters.
static bool equal_type(TypeMatch *match, TypeChoices *choices, const TypeSet *type, const int64_t *form) {
    check_type_stack(match->table);
    if (*form == TYPE_FORM_PARAMETER) {
        if (match->has_equal[form[1]]) return is_same_set(match, &match->equal[form[1]], type);
        match->has_equal[form[1]] = true;
        match->equal[form[1]] = *type;
        return true;
    }
    if (*form == TYPE_FORM_KNOWN) {
        TypeSet written = make_type_set(match, form[1]);
        return is_same_set(match, type, &written);
    }
    if (type->count && is_part_value(type->types[0])) return *form == TYPE_FORM_SYMBOL && is_form_value(type->types[0], form);
    if (*form == TYPE_FORM_UNION) return equal_union(match, choices, type, form);
    if (type->count != 1 || *form == TYPE_FORM_SYMBOL) return false;
    if (*form == TYPE_FORM_ADDRESS) return is_address(match, type->types[0]);
    if (*form == TYPE_FORM_TUPLE || *form == TYPE_FORM_NAMED_TUPLE) return match_tuple(match, choices, type->types[0], form, true);
    TypeParts parts;
    int64_t count = form[2];
    if (!find_type_parts(match, type->types[0], form[1], false, &parts)) return false;
    form += 3;
    for (int64_t index = 0; index < count; index++, form = skip_form(form)) {
        TypeSet inner = make_type_set(match, parts.parts[index].type);
        if ((*form == TYPE_FORM_LIMIT) != parts.parts[index].is_limit) return false;
        if (*form == TYPE_FORM_LIMIT) {
            if (!fits_inner_limit(match, &inner, form + 1)) return false;
        } else if (!equal_type(match, choices, &inner, form)) {
            return false;
        }
    }
    for (int64_t index = count; index < parts.count; index++)
        if (!parts.parts[index].is_limit) return false;
    return true;
}

// Whether a type is the type of a value, and not one above it. No value has the type `Tuple{Any}`, because each part of a tuple has its own type.
static bool is_exact_type(TypeMatch *match, int64_t type) {
    check_type_stack(match->table);
    const TypeDescription *description = read_member(match, type);
    if (description->kind == DESCRIPTION_UNION || description->kind == DESCRIPTION_ABSTRACT || description->kind == DESCRIPTION_REPEATED || description->kind == DESCRIPTION_TUPLE) return false;
    TupleTypes parts;
    if (find_julia_part(description)->kind == VALUE_TUPLE && read_tuple_types(description, &parts))
        for (int64_t place = 0; place < parts.count; place++)
            if (!is_exact_type(match, get_tuple_type(&parts, place))) return false;
    return !has_open_part(description);
}

static bool is_exact(TypeMatch *match, const TypeSet *type) {
    if (type->count != 1) return false;
    if (type->types[0] < 0) return miss_tuple_parts(match);
    return is_exact_type(match, type->types[0]);
}

// Whether what stands below a type parameter is below its type in braces. Only `Any` and the value itself are above a value.
static bool is_lower_below(TypeMatch *match, const TypeSet *lower, const TypeSet *type) {
    if (!is_value_set(lower)) return is_set_below(match, lower, type);
    return type->count == 1 && (type->types[0] == lower->types[0] || (type->types[0] > 0 && !is_value_set(type) && is_any_type(match->table, type->types[0])));
}

// Gives a type parameter its type when no other place says something about it. Returns whether the type fits each place and the limit. The words of a type parameter in
// the block are a 1 when it stands in braces, and else a 0, and the form of its limit.
static bool close_parameter(TypeMatch *match, TypeChoices *choices, int64_t place, const int64_t *parameter) {
    TypeSet *type = &match->equal[place], *lower = &match->lower[place];
    if (match->takes_each[place]) {
        for (int64_t index = 0; index < match->upper_count; index++)
            if (match->upper_places[index] == place) return false;
        return lower->count == 0 && parameter[1] == TYPE_FORM_KNOWN && is_any_type(match->table, parameter[2]);
    }
    if (!match->has_equal[place]) *type = *lower;
    else if (lower->count && !is_lower_below(match, lower, type)) return false;
    if (type->count == 0) return true;
    if ((match->value_counts[place] > 1 || match->largest_counts[place] > 1) && !parameter[0]) {
        // The types in a tuple can decide only when the tuple is below the limit.
        if (type->count == 1 && type->types[0] < 0 && !fit_limit(match, choices, type, parameter + 1)) return false;
        if (!is_exact(match, type)) return false;
    }
    for (int64_t index = 0; index < match->upper_count; index++)
        if (match->upper_places[index] == place && !is_set_below(match, type, &match->uppers[index])) return false;
    return fit_limit(match, choices, type, parameter + 1);
}

// The word after a method in a block with forms. `method` is the word after the entry of the method.
static const int64_t *skip_method(const int64_t *method, int64_t place_count) {
    int64_t parameter_count = *method++;
    for (int64_t index = 0; index < parameter_count; index++) method = skip_form(method + 1);
    for (int64_t index = 0; index < place_count; index++) method = skip_form(method);
    return method;
}

// Whether a call with some types fits a method of a block with forms. A union of the method can fit in more than one way, so the search tries them one after the other.
// Unless it is NULL, `found` gets the type of each type parameter: the members of a union, one type, or nothing. When only the types in the value of a tuple say whether
// the method fits, `needs_parts` gets `true`. The run ends there when it is NULL.
static bool fits_method(char **table, const int64_t *method, const int64_t *types, int64_t count, TypeReads *reads, TypeSet *found, bool *needs_parts) {
    int64_t parameter_count = *method++;
    const int64_t *parameters[PARAMETER_LIMIT];
    if (parameter_count > PARAMETER_LIMIT) stop_match(table, "a call that selects a method with more than 8 type parameters in the run");
    for (int64_t index = 0; index < parameter_count; index++, method = skip_form(method + 1)) parameters[index] = method;
    TypeChoices choices = {0};
    while (true) {
        TypeMatch match = {.table = table, .reads = reads, .parameter_count = parameter_count, .needs_parts = needs_parts};
        const int64_t *form = method;
        bool fits = true;
        for (int64_t place = 0; place < count && fits; place++, form = skip_form(form)) {
            bool is_tuple = !(types[place] & TYPE_VALUE_MARK) && read_type(table, types[place], reads)->kind == DESCRIPTION_TUPLE;
            TypeSet type = {.count = 1, .types = {is_tuple ? -types[place] : types[place]}};
            fits = fit_type(&match, &choices, &type, form);
        }
        // The limit of a type parameter names only those before it, and it can give them a type.
        for (int64_t place = parameter_count - 1; place >= 0 && fits; place--) fits = close_parameter(&match, &choices, place, parameters[place]);
        if (fits && found) memcpy(found, match.equal, sizeof match.equal);
        if (fits) return true;
        if (!take_next_choices(&choices)) return false;
    }
}
