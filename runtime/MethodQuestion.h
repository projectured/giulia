// The answers to the questions about the methods of a function that only the run knows: `applicable(f, values...)`, `hasmethod(f, Tuple{T...}, names)` with a function value or with a type that only
// the run knows, and `which(f, Tuple{T...})`. `Machine.c` holds this file. `compiler/MethodQuestion.gl` describes the block `asks typeof(f)` with the calls that a function takes, and
// `compiler/Signature.gl` the block `signature f(Any)`. A question calls no method.

// The words of an entry of the block, and what the language says about the values that no method of the program takes. `compiler/MethodQuestion.gl` has the same numbers.
enum { ENTRY_COUNT, ENTRY_METHODS, ENTRY_OTHERS, ENTRY_KEYWORDS, ENTRY_NAMES, ENTRY_SIZE };
enum { TAKES_NO_OTHER, TAKES_EACH_VALUE, TAKES_VALUE_WITH_LENGTH, TAKES_UNKNOWN_VALUES, TAKES_AFTER_ERROR };

// One place of the call in a question: the value for `applicable`, or NULL and the type for `hasmethod`. `type_type` is the type of the value `T` for a written `Type{T}`, and else 0.
typedef struct {
    const char *value;
    int64_t type, type_type;
} AskedPlace;

// The type of a value in this place. The value in a place with the type `Type{T}` is `T`, whose type is `DataType`, `UnionAll` or `Union`.
static int64_t get_place_type(const AskedPlace *place) { return place->value ? get_type(place->value) : place->type_type ? place->type_type : place->type; }

static int64_t get_place_key(char **table, const int64_t *methods, const AskedPlace *place) {
    if (place->value) return get_new_type(methods, place->value);
    return place->type_type && methods[0] & TYPES_MARK ? (int64_t)table[place->type] | TYPE_VALUE_MARK : get_place_type(place);
}

// The place of the method that wins in the list of a block `has f(T)`, counted from 1. 0 or a number below 0 when none wins. The row of the selection tells a test which methods it depends on.
static int64_t select_asked_method(char **table, int64_t slot, const char *called, const AskedPlace *places, int64_t count) {
    const int64_t *methods = find_unmarked_block(table, slot);
    if (!methods) fail("a question about the methods of a function does not have the list of these methods");
    int64_t types[count + 2], size = 0;
    const char *values[count + 2];
    if (methods[0] & CALLED_MARK) {
        values[size] = called;
        types[size++] = get_type(called);
    }
    for (int64_t index = 0; index < count; index++) {
        values[size] = places[index].value;
        types[size++] = get_place_key(table, methods, &places[index]);
    }
    if (methods[0] & MADE_MARK) {
        values[size] = NULL;
        types[size++] = find_vector_type(table, find_julia_part(*(const TypeDescription *const *)called)->type);
    }
    const Selection *row = select_row(table, slot, slot, types, size, false);
    if (row->entry != PARTS_DECIDE) return row->entry;
    if (count > 0 && !places[0].value) stop_match(table, "a `hasmethod` or a `which` for the type of a tuple");
    return select_left_method(table, slot, row->selected, types, size, values, false).entry;
}

// Whether each place fits the types in a list, which has the count of the types and then their numbers for each place. The count 0 stands for each type.
static bool fits_listed_types(char **table, const int64_t *list, const AskedPlace *places, int64_t count) {
    for (int64_t index = 0; index < count; index++) {
        int64_t type_count = *list++, type = get_place_type(&places[index]);
        mark_type(table, type);
        if (type_count && !is_accepted(table, type, list, type_count, NULL)) return false;
        list += type_count;
    }
    return true;
}

// Whether `length` of Julia takes the values of a type: a number, a character, a text, an array, a tuple, or a struct below such a type.
static bool has_language_length(char **table, int64_t type) {
    static const char *const names[] = {"Number", "Real", "Integer", "Signed", "Unsigned", "AbstractFloat", "AbstractString", "AbstractChar"};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const BracesPart *braces = find_braces_part(description);
    mark_type(table, type);
    switch (find_julia_part(description)->kind) {
    case VALUE_POINTER: case VALUE_SYMBOL: case VALUE_NOTHING: case VALUE_DATA_TYPE: case VALUE_FUNCTION: case VALUE_VAL: return false;
    case VALUE_STRUCT: case VALUE_PRIMITIVE: case VALUE_MUTABLE_STRUCT: case VALUE_OPEN: break;
    default: return true;
    }
    if (braces && (braces->family == FAMILY_VECTOR || braces->family == FAMILY_ABSTRACT_ARRAY)) return true;
    for (size_t index = 0; index < sizeof names / sizeof names[0]; index++)
        if (strcmp(name_type(table, type), names[index]) == 0) return true;
    // The list of `Any` and of `Type` has no type above them.
    if (description->kind == DESCRIPTION_UNION) return false;
    const int64_t *above = get_type_list(description);
    for (int64_t index = 1; index <= above[0]; index++)
        if (above[index] != type && has_language_length(table, above[index])) return true;
    return false;
}

// Whether the language takes a call that no method of the program takes.
static bool takes_other_places(char **table, int64_t rule, const char *called, const AskedPlace *places) {
    if (rule == TAKES_UNKNOWN_VALUES) stop_field(table, "the question whether %s takes these values is not in the language yet, because the language itself computes this call", get_type_name(table, (int64_t)called));
    if (rule == TAKES_AFTER_ERROR) stop_field(table, "a question about the methods of %s, of which one has a type that does not exist", get_type_name(table, (int64_t)called));
    return rule == TAKES_EACH_VALUE || (rule == TAKES_VALUE_WITH_LENGTH && has_language_length(table, get_place_type(&places[0])));
}

// Whether a list of names, a line for each one, has a name.
static bool names_keyword(const char *lines, int64_t size, const Text *name) {
    for (int64_t start = 0; start < size;) {
        int64_t end = start;
        while (lines[end] != '\n') end++;
        if (end - start == name->count && memcmp(lines + start, name->bytes, name->count) == 0) return true;
        start = end + 1;
    }
    return false;
}

// Whether the method at a place of a list takes keywords with the names in a tuple. `list` has for each method a -1, or the count of the bytes of its names and these bytes.
static bool takes_keyword_names(char **table, const int64_t *list, int64_t method, const Tuple *names) {
    for (int64_t index = 1; index < method; index++) list += *list < 0 ? 1 : 2 + *list / 8;
    if (*list < 0) return true;
    TuplePart part = {.tuple = names};
    while (find_next_part(table, &part))
        if (!names_keyword((const char *)(list + 1), *list, *(const Text *const *)part.value)) return false;
    return true;
}

// The tuple with the names of the keywords in a `hasmethod`, or NULL when it names none.
static const Tuple *read_keyword_names(char **table, const char *names) {
    if (find_julia_part((const TypeDescription *)table[get_type(names)])->kind == VALUE_NOTHING) return NULL;
    bool is_good = is_tuple(table, names) && !is_named_tuple(table, names);
    TuplePart part = {.tuple = (const Tuple *)names};
    while (is_good && find_next_part(table, &part)) is_good = find_julia_part(part.description)->kind == VALUE_SYMBOL;
    if (!is_good) stop_field(table, "the names of the keywords in a `hasmethod` are a tuple of symbols, as `(:width, :height)`, and this value has the type %s", get_type_name(table, (int64_t)names));
    return ((const Tuple *)names)->count ? (const Tuple *)names : NULL;
}

// Reads the types of a `hasmethod` or a `which`. A `nothing` before a type says that this type stands in a `Type{…}`.
static int64_t read_asked_types(char **table, const char *const *items, int64_t item_count, AskedPlace *places) {
    int64_t count = 0;
    bool is_inner = false;
    for (int64_t index = 0; index < item_count; index++) {
        int64_t kind = find_julia_part((const TypeDescription *)table[get_type(items[index])])->kind;
        if (kind == VALUE_NOTHING && !is_inner) {
            is_inner = true;
            continue;
        }
        if (kind != VALUE_DATA_TYPE) stop_field(table, "a value of the type %s in the `Tuple` of a `hasmethod` or a `which`, which takes types, is not in the language yet", get_type_name(table, (int64_t)items[index]));
        int64_t type = find_julia_part(*(const TypeDescription *const *)items[index])->type;
        mark_type(table, type);
        if (!is_inner && get_type_place(table, type) == 2) stop_field(table, "a `hasmethod` about a function value and a `which` take no union yet; ask for each member of %s", name_type(table, type));
        places[count++] = (AskedPlace){NULL, type, is_inner ? get_type(items[index]) : 0};
        is_inner = false;
    }
    return count;
}

// Answers a question. `asked` holds the function and the values for `applicable`, or the function, the names of keywords or `nothing`, and the types for `hasmethod`.
static bool answer_method_question(char **table, const Array *asked, bool has_types) {
    const char *const *items = (const char *const *)asked->elements;
    const char *called = items[0];
    AskedPlace places[asked->count + 1];
    int64_t count = asked->count - 1;
    const Tuple *names = has_types ? read_keyword_names(table, items[1]) : NULL;
    if (has_types) count = read_asked_types(table, items + 2, asked->count - 2, places);
    else for (int64_t index = 0; index < count; index++) places[index] = (AskedPlace){items[index + 1], 0, 0};
    mark_type(table, get_type(called));
    bool is_function = find_julia_part((const TypeDescription *)table[get_type(called)])->kind == VALUE_FUNCTION;
    const int64_t *calls = find_call_list(table, called);
    if (!calls && is_called_type(table, called))
        stop_field(table, "the question for a constructor of %s, which only the run knows, is not in the language yet", name_type(table, find_julia_part(*(const TypeDescription *const *)called)->type));
    if (!calls) return false;
    const int64_t *block = find_kept_block(table, calls[1 + 2 * calls[0]]);
    // A version without the type of the value asks a version that has it: such a block has a -1 and the table of this version.
    while (block && block[0] < 0) block = find_kept_block(table = (char **)block[1], calls[1 + 2 * calls[0]]);
    if (!block) fail("a question about the methods of a function does not have its block");
    const int64_t *entry = block + 2, *end = entry + ENTRY_SIZE * block[0];
    while (entry < end && entry[ENTRY_COUNT] != count) entry += ENTRY_SIZE;
    if (entry == end) {
        if (block[1] && count > 8) stop_field(table, "a question about a call of %s with more than 8 values is not in the language yet", get_type_name(table, (int64_t)called));
        if (is_function && has_julia_count(get_type_name(table, (int64_t)called), count)) takes_other_places(table, TAKES_UNKNOWN_VALUES, called, places);
        return false;
    }
    if (names) {
        if (entry[ENTRY_KEYWORDS] < 0) stop_field(table, "a `hasmethod` with the names of keywords for %s is not in the language yet", get_type_name(table, (int64_t)called));
        if (entry[ENTRY_OTHERS] == TAKES_AFTER_ERROR || (entry[ENTRY_OTHERS] && !entry[ENTRY_KEYWORDS])) takes_other_places(table, entry[ENTRY_OTHERS] == TAKES_AFTER_ERROR ? TAKES_AFTER_ERROR : TAKES_UNKNOWN_VALUES, called, places);
        int64_t method = entry[ENTRY_KEYWORDS] ? select_asked_method(table, entry[ENTRY_KEYWORDS], called, places, count) : 0;
        return method > 0 && takes_keyword_names(table, block + entry[ENTRY_NAMES], method, names);
    }
    int64_t methods = entry[ENTRY_METHODS];
    if (methods > 0 && select_asked_method(table, methods, called, places, count) > 0) return true;
    if (methods < 0 && entry[ENTRY_OTHERS] == TAKES_NO_OTHER) return fits_listed_types(table, block - methods, places, count);
    return takes_other_places(table, entry[ENTRY_OTHERS], called, places);
}

// The words of a block `signature f(Any)` in front of the signatures of its methods.
enum { SIGNATURE_METHODS, SIGNATURE_OF_STRUCT, SIGNATURE_LANGUAGE, SIGNATURE_NOTHING, SIGNATURE_START };

// The signature of the method that takes the types in `asked`, or the type `Nothing` when no method wins, as the address of a description. `slot` is that of the block.
static int64_t find_asked_signature(char **table, const Array *asked, int64_t slot) {
    const int64_t *block = find_unmarked_block(table, slot);
    if (!block) fail("a question about the signature of a method does not have its block");
    AskedPlace places[asked->count + 1];
    int64_t count = read_asked_types(table, (const char *const *)asked->elements, asked->count, places);
    int64_t method = block[SIGNATURE_METHODS] ? select_asked_method(table, block[SIGNATURE_METHODS], NULL, places, count) : 0;
    int64_t type = method > 0 ? block[SIGNATURE_START + method - 1] : block[SIGNATURE_NOTHING];
    if (method > 0 && !type) stop_field(table, "the signature of a method with a `Val{:name}`, or with a type parameter at two places, is not in the language yet");
    // A new method can take these types, so the result depends on the block.
    if (method <= 0) find_kept_block(table, slot);
    if (method == 0 || type < 0) {
        int64_t kind = count == 2 ? find_julia_part((const TypeDescription *)table[get_place_type(&places[1])])->kind : 0;
        if (block[SIGNATURE_OF_STRUCT] && (kind == VALUE_STRUCT || kind == VALUE_PRIMITIVE || kind == VALUE_MUTABLE_STRUCT)) type = block[SIGNATURE_OF_STRUCT];
        else if (type < 0 || block[SIGNATURE_LANGUAGE]) stop_field(table, "the signature of a method of the language itself is not in the language yet");
    }
    mark_type(table, type);
    return (int64_t)find_unmarked_block(table, type);
}
