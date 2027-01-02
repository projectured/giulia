// The types that only the run makes, which `Machine.c` includes. The general code of `f(value::T) where {T}` makes a `Vector{T}`, and no text of the program names a
// `Vector{Label}`. The code gives the run process the form of the type (`TypeMatch.h`), and a list with the types that the selection found for the type parameters.
//
// The run process knows the types of the program by their descriptions, so it first looks for the type among them. Else it makes a description with a type number
// above those of all slots. The description has the words that `compiler/Description.gl` writes for a type of the program, so each other part of the run process works with a
// made type as with a type of the program. The numbers, the descriptions and the names of the made types stay until the process ends. Only a run whose program never
// changes can make a type.
//
// A form for a type that the run can make has two more kinds:
//
// - TYPE_FORM_MADE: the type number of the name before the braces, or a `FAMILY_VECTOR` or `FAMILY_ABSTRACT_ARRAY`; the slot of the block `forms Box`, or 0 for these two names;
//   the number of the forms in the braces; and these forms
// - TYPE_FORM_MADE_TUPLE: the type number of `Tuple`; the number of the parts, and their forms. The last one can be a `TYPE_FORM_REPEATED` or a `TYPE_FORM_COUNTED`.
//
// The block `forms Box` says how a type with the name `Box` looks. It is a list of words of 8 bytes: the kind of a value of such a type as an `enum ValueKind`, the slot with the calls of the type itself or 0, where
// `VALUE_OPEN` is an abstract type; whether the program can call such a value; the number of the type parameters, and the form of the limit of each one, with the
// name of the type parameter as a `TYPE_FORM_SYMBOL` before a limit other than `Any`; the number of the types above the type, and their forms; the number of the fields, and the form of the type of each one; and the numbers of the fields in the order of the memory, from 1 on.
// `compiler/MadeType.gl` writes it.

enum { TYPE_FORM_MADE = TYPE_FORM_REPEATED + 1, TYPE_FORM_MADE_TUPLE };

// The type of a type parameter whose value is a tuple in the place of an open type. The value has the types of its parts, and the selection only finds `Tuple`. A code that uses
// such a type parameter as a type gives the values of its call to `complete_selected_types` first, so no form meets this number.
//
// A program can also write `Tuple` or `NamedTuple` as the type of a type parameter, as in `Box{NamedTuple}`. This is an open type as each other one. In a list with the types of
// type parameters, such a written type stands as a negative number, and the positive number of `Tuple` or `NamedTuple` is that of a value.
enum { TUPLE_IN_RUN = -1 };

// A type in braces or a type of a field. As an open type it stands for each type below it, as `Item` in `Vector{<:Item}`.
typedef struct {
    int64_t is_open, type;
} FormType;

typedef struct {
    int64_t count, room;
    FormType *items;
} FormTypes;

// What the process knows about a type that it made. It writes the description when the types of all fields have their numbers.
typedef struct {
    int64_t kind;                       // an `enum ValueKind`
    int64_t seed;                       // the first number of `objectid`: of a tuple the type number of `Tuple` or of `NamedTuple`
    int64_t family;                     // the type number of the name before the braces, `FAMILY_VECTOR` or `FAMILY_ABSTRACT_ARRAY`
    int64_t open_struct;                // an `enum OpenStruct` for a struct or an array that leaves a type parameter open, or 0
    int64_t forms_slot;                 // the slot of the block `forms Box`, or 0
    int64_t constructors;               // the slot of the block with the calls of the type itself, or 0
    const int64_t *calls;               // the list of the calls of a value in this block, or NULL
    const int64_t *limits;              // the forms of the limits of the type parameters in this block, or NULL
    const int64_t *partial_calls;       // the slot of the block with the calls of `Box{A}`, of `Box{A,B}` and so on in this block, for a type with more types in its braces, or NULL
    const JuliaPart *names;             // the part for Julia of a tuple type with the same names, or NULL
    bool has_open_part;                 // of a tuple with names, as `has_parts_limit` says
    bool is_open_tuple;                 // whether it is a type such as `Tuple{Int,Vararg{String}}`: the types of its parts are in `above`, and the last one repeats
    FormTypes parts;                    // the types in the braces
    FormTypes above;                    // the types above the type, or the members of a union
    FormTypes fields;                   // the types of the fields or of the parts, or of the elements of an array
    const int64_t *order;               // the numbers of the fields in the order of the memory in this block, or NULL for a tuple, whose parts have the order of the text
    Text *text;                         // of a type that only an exception shows, such as the `T<:Item` of a `TypeError`: its name, and it has nothing else. Or NULL
} MadeType;

static MadeType *made_types;            // the type with the number `SLOT_LIMIT + 1` has the place 0
static int64_t made_count, ready_count, made_room;      // the types from `ready_count` on have no description yet
static int64_t made_name_bytes;         // the size of the names of all made types

// The table of the known types, by what stands in their braces. A place has a type number, or 0.
static int64_t *known_types, known_room, known_count;

// Why the run makes no type, or NULL for a run whose program never changes.
static const char *made_type_refusal = "a type that no code of this run names, in a run whose program can change,";
void allow_made_types(void) { made_type_refusal = NULL; }
void refuse_made_types(const char *reason) { made_type_refusal = reason; }
static bool is_program_fixed(void) { return !made_type_refusal; }

// What makes a type the same type: words that `write_type_key` gives. The kind is one of these.
enum { KEY_BRACES = 1, KEY_UNION, KEY_TUPLE, KEY_NAMED_TUPLE, KEY_OPEN_TUPLE, KEY_SHOWN };
typedef struct {
    int64_t count, room, *words;
} TypeKey;

static void add_word(TypeKey *list, int64_t word) {
    if (list->count == list->room) {
        list->room = 2 * list->room + 16;
        list->words = reallocate(list->words, list->room * sizeof *list->words);
    }
    list->words[list->count++] = word;
}

static void add_form_type(FormTypes *list, bool is_open, int64_t type) {
    if (list->count == list->room) {
        list->room = 2 * list->room + 4;
        list->items = reallocate(list->items, list->room * sizeof *list->items);
    }
    list->items[list->count++] = (FormType){is_open, type};
}

static bool is_made_type(int64_t type) { return type > SLOT_LIMIT; }
static MadeType *get_made_type(int64_t type) { return &made_types[type - SLOT_LIMIT - 1]; }

// The place with the names of the fields of a type: a struct that the run made has those of its block `forms Box`.
static int64_t get_names_place(int64_t type) { return is_made_type(type) && get_made_type(type)->forms_slot ? get_made_type(type)->forms_slot : type; }

static bool is_shown_type(int64_t type) { return is_made_type(type) && get_made_type(type)->text; }

static bool is_union(const MadeType *type) { return type->kind == VALUE_OPEN && type->parts.count == 0 && !type->is_open_tuple && !type->text; }

// The type that the server knows for a type of the run: a made type has the name before its braces.
static int64_t get_program_type(int64_t type) { return is_made_type(type) ? get_made_type(type)->family : type; }

// Whether a slot is that of a type. The server gives each type a name. A block of methods can have names too, with a line end between two, and the slot of a field has no description.
static bool is_type_number(char **table, Text *const *names, int64_t slot) {
    const Text *name = names[slot];
    const TypeDescription *description = (const TypeDescription *)table[slot];
    return name && description && description->kind >= DESCRIPTION_STRUCT && description->kind <= DESCRIPTION_REPEATED && !memchr(name->bytes, '\n', name->count);
}

// The words of a union do not depend on the order of its members.
static void sort_words(int64_t *words, int64_t count) {
    for (int64_t index = 1; index < count; index++) {
        int64_t word = words[index], place = index;
        for (; place > 0 && words[place - 1] > word; place--) words[place] = words[place - 1];
        words[place] = word;
    }
}

static void add_text_words(TypeKey *key, const Text *text) {
    add_word(key, text->count);
    for (int64_t place = 0; place < text->count; place += 8) {
        int64_t word = 0;
        memcpy(&word, text->bytes + place, text->count - place < 8 ? text->count - place : 8);
        add_word(key, word);
    }
}

static void add_names_words(TypeKey *key, const JuliaPart *part, bool has_open_part) {
    add_word(key, has_open_part);
    add_text_words(key, get_part_names(part));
}

// Writes what makes a made type the same type.
static void write_made_key(const MadeType *type, TypeKey *key) {
    key->count = 0;
    if (type->text) {
        add_word(key, KEY_SHOWN);
        add_text_words(key, type->text);
        return;
    }
    const FormTypes *parts = type->kind == VALUE_TUPLE || type->kind == VALUE_NAMED_TUPLE || type->kind == VALUE_ARRAY ? &type->fields : &type->parts;
    if (type->is_open_tuple || is_union(type)) {
        add_word(key, type->is_open_tuple ? KEY_OPEN_TUPLE : KEY_UNION);
        for (int64_t index = 0; index < type->above.count; index++) add_word(key, type->above.items[index].type);
        if (!type->is_open_tuple) sort_words(key->words + 1, key->count - 1);
        return;
    }
    add_word(key, type->kind == VALUE_TUPLE ? KEY_TUPLE : type->kind == VALUE_NAMED_TUPLE ? KEY_NAMED_TUPLE : KEY_BRACES);
    if (type->kind == VALUE_NAMED_TUPLE) add_names_words(key, type->names, type->has_open_part);
    else if (type->kind != VALUE_TUPLE) add_word(key, type->kind == VALUE_ARRAY ? 0 : type->family);
    for (int64_t index = 0; index < parts->count; index++) {
        add_word(key, type->kind == VALUE_TUPLE || type->kind == VALUE_NAMED_TUPLE ? 0 : parts->items[index].is_open);
        add_word(key, parts->items[index].type);
    }
}

// Whether the names of the made types are too long for a kept result.
bool has_long_names(void) { return made_name_bytes > KEPT_NAME_LIMIT; }

// Adds a row for each made type to the record of a test: 0 in the place of the slot, the number of the type and the words of `write_made_key`. Each type in these words has the words of
// `write_type_words`, and a type that stands in another one has the row before it. So the server can name a made type in the rows of the selections. This is for the time after the test, when
// no fault can end the run: a record without room for a type counts as one that can not name it.
//
// The server describes each type of the record again at each request that asks whether the result still holds, and the time grows with the bytes of the names: `Two{T,T}` in itself 20
// times has names of many MB. So a run with more bytes than `KEPT_NAME_LIMIT` has no record, and the test runs again. A type that only an exception shows selects no method, so it has no row.
void record_made_types(void) {
    static TypeKey key;
    if (has_unnamed || has_long_names()) return;
    for (int64_t index = 0; index < made_count; index++) {
        if (made_types[index].text) continue;
        write_made_key(&made_types[index], &key);
        int64_t form = key.words[0], start = form == KEY_BRACES ? 2 : form == KEY_NAMED_TUPLE ? 3 + (key.words[2] + 7) / 8 : 1;
        bool has_marks = form != KEY_UNION && form != KEY_OPEN_TUPLE;
        int64_t size = 1 + start;
        for (int64_t place = start; place < key.count; place++) {
            int64_t added = has_marks && (place - start) % 2 == 0 ? 1 : write_type_words(NULL, key.words[place]);
            if (added == 0) has_unnamed = true;
            size += added;
        }
        if (selection_record[0] + 2 + size > selection_record_size - 1) has_unnamed = true;
        if (has_unnamed) return;
        int64_t *row = selection_record + 1 + selection_record[0], *word = row + 2;
        row[0] = 0;
        row[1] = size;
        *word++ = SLOT_LIMIT + 1 + index;
        memcpy(word, key.words, start * sizeof *word);
        word += start;
        for (int64_t place = start; place < key.count; place++) {
            if (has_marks && (place - start) % 2 == 0) *word++ = key.words[place];
            else word += write_type_words(word, key.words[place]);
        }
        selection_record[0] += 2 + size;
    }
}

// Writes the same for a type of the program. Returns whether it has such words: a type without braces has none.
static bool write_program_key(const TypeDescription *description, TypeKey *key) {
    key->count = 0;
    const JuliaPart *part = find_julia_part(description);
    const BracesPart *braces = find_braces_part(description);
    const int64_t *above = description->places + description->place_count;
    if (description->kind == DESCRIPTION_UNION) {
        if (!is_union_description(description)) return false;
        add_word(key, KEY_UNION);
        for (int64_t index = 1; index <= above[0]; index++) add_word(key, above[index]);
        sort_words(key->words + 1, key->count - 1);
    } else if (description->kind == DESCRIPTION_REPEATED) {
        add_word(key, KEY_OPEN_TUPLE);
        for (int64_t index = 1; index <= above[0]; index++) add_word(key, above[index]);
    } else if (description->kind == DESCRIPTION_ARRAY) {
        add_word(key, KEY_BRACES);
        add_word(key, 0);
        add_word(key, 0);
        add_word(key, part->count);
    } else if (part->kind == VALUE_TUPLE || part->kind == VALUE_NAMED_TUPLE) {
        add_word(key, part->kind == VALUE_TUPLE ? KEY_TUPLE : KEY_NAMED_TUPLE);
        if (part->kind == VALUE_NAMED_TUPLE) add_names_words(key, part, has_parts_limit(part));
        for (int64_t index = 0; index < part->count; index++) {
            add_word(key, 0);
            add_word(key, part->fields[2 * index + 1]);
        }
    } else if (braces) {
        add_word(key, KEY_BRACES);
        add_word(key, braces->family);
        for (int64_t index = 0; index < braces->count; index++) {
            add_word(key, braces->parts[index].is_limit);
            add_word(key, braces->parts[index].type);
        }
    } else {
        return false;
    }
    return true;
}

static uint64_t hash_words(const TypeKey *key) {
    uint64_t hash = key->count;
    for (int64_t index = 0; index < key->count; index++) hash = (hash ^ (uint64_t)key->words[index]) * 0x9E3779B97F4A7C15u;
    return hash ^ (hash >> 29);
}

// The place of the type with a key in the table of the known types, or the empty place for it.
static int64_t *find_known_place(char **table, const TypeKey *key) {
    static TypeKey other;
    uint64_t index = hash_words(key) & (known_room - 1);
    for (; known_types[index]; index = (index + 1) & (known_room - 1)) {
        int64_t type = known_types[index];
        if (is_made_type(type)) write_made_key(get_made_type(type), &other);
        else write_program_key((const TypeDescription *)table[type], &other);
        if (other.count == key->count && memcmp(other.words, key->words, key->count * sizeof *key->words) == 0) break;
    }
    return &known_types[index];
}

static void add_known_type(char **table, int64_t type, const TypeKey *key) {
    if (2 * (known_count + 1) > known_room) {
        int64_t *old = known_types, old_room = known_room;
        static TypeKey other;
        known_room = old_room ? 2 * old_room : 1024;
        known_types = reallocate(NULL, known_room * sizeof *known_types);
        memset(known_types, 0, known_room * sizeof *known_types);
        for (int64_t index = 0; index < old_room; index++) {
            if (!old[index]) continue;
            if (is_made_type(old[index])) write_made_key(get_made_type(old[index]), &other);
            else write_program_key((const TypeDescription *)table[old[index]], &other);
            *find_known_place(table, &other) = old[index];
        }
        free(old);
    }
    int64_t *place = find_known_place(table, key);
    if (*place) return;
    *place = type;
    known_count++;
}

// Puts the types of the program and those that the process made into the table.
static void make_known_types(char **table) {
    static TypeKey key;
    const Machine *run = get_machine(table);
    free(known_types);
    known_types = NULL;
    known_room = known_count = 0;
    for (int64_t slot = 1; slot <= run->name_count; slot++)
        if (is_type_number(table, run->names, slot) && write_program_key((const TypeDescription *)table[slot], &key)) add_known_type(table, slot, &key);
    for (int64_t index = 0; index < made_count; index++) {
        write_made_key(&made_types[index], &key);
        add_known_type(table, SLOT_LIMIT + 1 + index, &key);
    }
    if (!known_room) add_known_type(table, 0, &key);
}

static void free_made_type(MadeType *type) {
    free(type->parts.items);
    free(type->above.items);
    free(type->fields.items);
    free(type->text);
}

#ifdef CHECK_MADE_TYPES
static void check_program_type(char **table, MadeType *type, int64_t number);
#else
static void check_program_type(char **table, MadeType *type, int64_t number) {
    (void)table, (void)number;
    free_made_type(type);
}
#endif

// Gives a type its number, when the program and the process have no such type yet. The caller fills the fields of a new type.
static int64_t find_or_add_type(char **table, MadeType *type, bool *is_new) {
    static TypeKey key;
    if (!known_types) make_known_types(table);
    write_made_key(type, &key);
    int64_t found = *find_known_place(table, &key);
    *is_new = !found;
    if (found) {
        check_program_type(table, type, found);
        return found;
    }
    if (made_type_refusal) stop_match(table, made_type_refusal);
    if (made_count == MADE_TYPE_LIMIT) {
        snprintf(fault_text, sizeof fault_text, "the run made more than %d types", MADE_TYPE_LIMIT);
        stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
    }
    if (made_count == made_room) {
        made_room = 2 * made_room + 16;
        made_types = reallocate(made_types, made_room * sizeof *made_types);
    }
    made_types[made_count++] = *type;
    add_known_type(table, SLOT_LIMIT + made_count, &key);
    return SLOT_LIMIT + made_count;
}

// ---------------------------------------------------------------------------------------------------------------------- from a form to a type

static FormType read_form(char **table, const int64_t **form, const FormType *types);
static FormType read_type_form(char **table, const int64_t **form, const FormType *types);
static const int64_t *skip_made_form(const int64_t *form);
static void read_type_parts(char **table, MadeType *made, int64_t type);

#define EMPTY_UNION_IN_TUPLE "a type of a tuple with a part `Union{}`, which Julia refuses with an `ErrorException`,"

// A part in braces. `Vector{Vector{T}}` with an open `T` is `Vector{<:Vector{<:Item}}`, because a type in braces is no wider with a wider part.
static bool add_form_part(char **table, FormTypes *parts, const int64_t **form, const FormType *types) {
    bool is_limit = **form == TYPE_FORM_LIMIT;
    if (is_limit) ++*form;
    FormType part = read_form(table, form, types);
    if (is_part_value(part.type) && get_val_kind(part.type) == VAL_SYMBOL) stop_match(table, "a symbol in the braces of another type than `Val`");
    add_form_type(parts, is_limit || part.is_open, part.type);
    return part.is_open;
}

static bool is_any_type(char **table, int64_t type);

// Whether a type is `Type`, which has the description of a union, as `Any` has.
static bool is_type_of_types(char **table, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    return description->kind == DESCRIPTION_UNION && !is_union_description(description) && !is_any_type(table, type);
}

// Whether a type stands for others: `NamedTuple`, `Type`, `Val`, and a type that leaves a type parameter open, such as `Box`.
static bool is_type_of_many(char **table, int64_t type) {
    if (is_made_type(type)) {
        const FormTypes *parts = &get_made_type(type)->parts;
        for (int64_t index = 0; index < parts->count; index++)
            if (parts->items[index].is_open) return true;
        return false;
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (part->kind == VALUE_OPEN_TUPLE) return has_part_names(part);
    if (part->kind == VALUE_VAL || is_type_of_types(table, type)) return true;
    const BracesPart *braces = find_braces_part(description);
    for (int64_t index = 0; braces && index < braces->count; index++)
        if (braces->parts[index].is_limit) return true;
    return false;
}

// The place of the type of a type as a value in each list of `DataType`, `UnionAll`, `Union` and `Core.TypeofBottom`, as `get_type_of_type` of `compiler/BracesType.gl` says: a
// union has the type `Union`, `Union{}` has the type `Core.TypeofBottom`, and a type that stands for others has the type `UnionAll`.
static int64_t get_type_place(char **table, int64_t type) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    return is_empty_union(description) ? 3 : is_union_description(description) ? 2 : is_type_of_many(table, type);
}

// Why a type needs another text in a program.
static const char SHORTENED_UNION_END[] = ", where Julia leaves out a type that is below another one,";

// The first union with a member below another one in a type that stands in braces, or 0. A tuple type has its parts there, as `describe_inner_union` of
// `compiler/BracesType.gl` says.
static int64_t find_shortened_union(char **table, int64_t type) {
    check_type_stack(table);
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (is_union_description(description)) {
        const int64_t *members = description->places + description->place_count + 1;
        for (int64_t index = 0; index < members[-1]; index++)
            for (int64_t other = 0; other < members[-1]; other++)
                if (index != other && is_type_below(table, members[index], members[other], NULL)) return type;
        return 0;
    }
    const JuliaPart *part = find_julia_part(description);
    TupleTypes parts;
    int64_t found = 0;
    if (part->kind == VALUE_NAMED_TUPLE) {
        for (int64_t index = 0; !found && index < part->count; index++) found = find_shortened_union(table, part->fields[2 * index + 1]);
    } else if (read_tuple_types(description, &parts)) {
        for (int64_t place = 0; !found && place < parts.count + (parts.repeated != 0); place++) found = find_shortened_union(table, get_tuple_type(&parts, place));
    }
    return found;
}

// Ends the run when a type that becomes a value is a union with a member below another one, or a tuple type with such a part. The value in Julia is another type. A
// type that only says which values fit, as behind `isa` and in the type of a field, needs no such check, because the member changes nothing there.
static void check_type_value(char **table, int64_t type) {
    int64_t found = find_shortened_union(table, type);
    if (!found) return;
    char reason[300];
    snprintf(reason, sizeof reason, "the type %.200s%s", name_type(table, found), SHORTENED_UNION_END);
    stop_match(table, reason);
}

static bool is_any_type(char **table, int64_t type) {
    return !is_made_type(type) && is_any_description((const TypeDescription *)table[type]);
}

// Adds a type to the members of a union, each member one time. `Union{}` adds none. Returns `false` for `Any`, because a union with it is `Any`.
static bool add_union_member(char **table, FormTypes *members, int64_t type) {
    const int64_t *above = NULL;
    FormTypes made = {0};
    if (is_made_type(type)) {
        if (is_union(get_made_type(type))) made = get_made_type(type)->above;
    } else {
        const TypeDescription *description = (const TypeDescription *)table[type];
        if (is_any_type(table, type)) return false;
        if (is_union_description(description)) above = description->places + description->place_count;
    }
    for (int64_t index = 0; index < made.count; index++) add_union_member(table, members, made.items[index].type);
    for (int64_t index = 1; above && index <= above[0]; index++) add_union_member(table, members, above[index]);
    if (above || made.count) return true;
    for (int64_t index = 0; index < members->count; index++)
        if (members->items[index].type == type) return true;
    add_form_type(members, false, type);
    return true;
}

// The type with the members of a list, which this function frees.
static int64_t find_union(char **table, FormTypes *members) {
    if (members->count == 1) {
        int64_t type = members->items[0].type;
        free(members->items);
        return type;
    }
    bool is_new;
    return find_or_add_type(table, &(MadeType){.kind = VALUE_OPEN, .above = *members}, &is_new);
}

// Whether the name before the braces of a type is `Array`.
static bool is_array_family_number(char **table, int64_t family) { return family > FAMILY_VECTOR && is_array_struct((const TypeDescription *)table[family]); }

// A type with braces. A new one gets the types above it and those of its fields, which can name the type itself.
static FormType find_braces_type(char **table, int64_t family, int64_t forms_slot, FormTypes *parts, bool is_open) {
    bool leaves_open = false, is_new;
    if (is_array_family_number(table, family) && !parts->items[1].is_open && parts->items[1].type == PART_VALUE_NUMBER_START + 1) {
        // `Array{Int,1}` is `Vector{Int}`.
        family = FAMILY_VECTOR;
        parts->count = 1;
    }
    for (int64_t index = 0; index < parts->count; index++) leaves_open |= parts->items[index].is_open;
    if (family == FAMILY_ABSTRACT_ARRAY) {
        MadeType type = {.kind = VALUE_OPEN, .family = family, .parts = *parts};
        return (FormType){is_open, find_or_add_type(table, &type, &is_new)};
    }
    if (family == FAMILY_VECTOR) {
        MadeType type = {.kind = leaves_open ? VALUE_OPEN : VALUE_ARRAY, .open_struct = leaves_open ? OPEN_MUTABLE_STRUCT : 0};
        *(leaves_open ? &type.parts : &type.fields) = *parts;
        return (FormType){is_open, find_or_add_type(table, &type, &is_new)};
    }
    mark_type(table, forms_slot);
    const int64_t *word = (const int64_t *)table[forms_slot];
    int64_t kind = *word++, constructors = *word++;
    const int64_t *calls = word;
    word += 2 + 2 * calls[0];           // the slot of the questions about the calls stands behind them
    // Behind the number of the type parameters stand the slots of the calls of each type that gives only its first types, and then the limits.
    MadeType made = {.kind = leaves_open ? VALUE_OPEN : kind, .family = family, .forms_slot = forms_slot, .constructors = constructors, .calls = calls, .limits = word + word[0], .partial_calls = word + 1, .parts = *parts};
    if (leaves_open && kind != VALUE_OPEN) made.open_struct = kind == VALUE_STRUCT ? OPEN_STRUCT : kind == VALUE_PRIMITIVE ? OPEN_PRIMITIVE : OPEN_MUTABLE_STRUCT;
    int64_t type = find_or_add_type(table, &made, &is_new);
    if (!is_new) return (FormType){is_open, type};
    // The list of the made types can move while the parts get their numbers, so they go to the type at the end.
    read_type_parts(table, &made, type);
    made_types[type - SLOT_LIMIT - 1] = made;
    return (FormType){is_open, type};
}

// The name of a type parameter with a limit, which stands before the form of the limit as `TYPE_FORM_SYMBOL`, and the word after it in `form`. NULL for a type parameter that takes each type.
static const int64_t *read_limited_name(const int64_t **form) {
    const int64_t *name = *form;
    if (*name != TYPE_FORM_SYMBOL) return NULL;
    *form += 2 + name[1];
    return name;
}

// Reads the types above a type with braces and the types of its fields from the block of its name.
static void read_type_parts(char **table, MadeType *made, int64_t type) {
    const int64_t *word = made->limits;
    for (int64_t index = 0; index < made->parts.count; index++) {
        read_limited_name(&word);
        word = skip_made_form(word);
    }
    for (int64_t count = *word++; count > 0; count--) {
        FormType above = read_type_form(table, &word, made->parts.items);
        // The type `AbstractBox` with each part open is the name alone, which stands behind it in the list.
        bool is_known = above.type == type;
        for (int64_t index = 0; index < made->above.count; index++) is_known |= made->above.items[index].type == above.type;
        if (!is_known) add_form_type(&made->above, false, above.type);
    }
    if (made->kind == VALUE_OPEN) return;
    for (int64_t count = *word++; count > 0; count--) add_form_type(&made->fields, false, read_type_form(table, &word, made->parts.items).type);
    made->order = word;
}

// Ends the run for a value in braces that stands at the place of a type, such as the 3 of `Tag{3}` for the `K` of `Vector{K}`.
_Noreturn static RARE void stop_value_as_type(char **table, int64_t value) {
    int64_t word = get_val_word(value);
    char reason[100];
    if (get_val_kind(value) == VAL_NUMBER) snprintf(reason, sizeof reason, "the value %" PRId64 " in braces at the place of a type", word);
    else snprintf(reason, sizeof reason, "%s in braces at the place of a type", get_val_kind(value) == VAL_BOOL ? "a `Bool`" : "a symbol");
    stop_match(table, reason);
}

// The type of a form at a place that takes no value, and the word after the form in `form`.
static FormType read_type_form(char **table, const int64_t **form, const FormType *types) {
    FormType type = read_form(table, form, types);
    if (is_part_value(type.type)) stop_value_as_type(table, type.type);
    return type;
}

// The most parts that a count in a type can give a tuple, as `COUNTED_PART_LIMIT` of `compiler/Tuple.gl` says.
enum { COUNTED_PART_LIMIT = 100 };

// Adds the parts of `Vararg{T,N}` to those of a tuple. Returns whether the type of the parts is open.
static bool add_counted_parts(char **table, FormTypes *parts, const int64_t **form, const FormType *types) {
    int64_t count = read_form(table, form, types).type;
    if (!is_part_value(count) || get_val_kind(count) != VAL_NUMBER || get_val_word(count) < 0 || get_val_word(count) > COUNTED_PART_LIMIT)
        stop_match(table, "a tuple type such as `NTuple{N,Int}` whose count of the parts is no whole number from 0 to 100");
    FormType part = read_type_form(table, form, types);
    for (int64_t index = 0; index < get_val_word(count); index++) add_form_type(parts, false, part.type);
    return part.is_open && get_val_word(count) > 0;
}

// The type of a form, and the word after the form in `form`.
static FormType read_form(char **table, const int64_t **form, const FormType *types) {
    check_type_stack(table);
    int64_t kind = *(*form)++;
    if (kind == TYPE_FORM_KNOWN) {
        if (!is_part_value(**form)) mark_type(table, **form);
        return (FormType){false, *(*form)++};
    }
    if (kind == TYPE_FORM_PARAMETER) {
        FormType type = types[*(*form)++];
        if (!type.type) stop_match(table, "a type parameter that the call leaves without a type");
        if (type.type == TUPLE_IN_RUN) stop_match(table, "a type parameter as a type, when its value is a tuple in the place of an open type,");
        return type;
    }
    if (kind == TYPE_FORM_ADDRESS) stop_match(table, "the type of an address with a type that only the run knows");
    FormTypes parts = {0};
    bool is_open = false, is_new;
    if (kind == TYPE_FORM_MADE) {
        int64_t family = *(*form)++, forms_slot = *(*form)++;
        for (int64_t count = *(*form)++; count > 0; count--) is_open |= add_form_part(table, &parts, form, types);
        if (family <= FAMILY_VECTOR && is_part_value(parts.items[0].type)) stop_value_as_type(table, parts.items[0].type);
        return find_braces_type(table, family, forms_slot, &parts, is_open);
    }
    if (kind == TYPE_FORM_UNION) {
        int64_t any_type = 0;
        for (int64_t count = *(*form)++; count > 0; count--) {
            FormType member = read_type_form(table, form, types);
            is_open |= member.is_open;
            if (!add_union_member(table, &parts, member.type)) any_type = member.type;
        }
        if (!any_type) return (FormType){is_open, find_union(table, &parts)};
        free(parts.items);
        return (FormType){false, any_type};
    }
    MadeType tuple = {.kind = kind == TYPE_FORM_NAMED_TUPLE ? VALUE_NAMED_TUPLE : VALUE_TUPLE};
    int64_t first = *(*form)++;
    if (kind == TYPE_FORM_NAMED_TUPLE) {
        tuple.names = find_julia_part((const TypeDescription *)table[first]);
        first = tuple.names->seed;
        add_form_type(&tuple.above, false, first);
    }
    tuple.seed = first;
    for (int64_t count = *(*form)++; count > 0; count--) {
        if (**form == TYPE_FORM_COUNTED) {
            ++*form;
            is_open |= add_counted_parts(table, &tuple.fields, form, types);
            continue;
        }
        tuple.is_open_tuple = **form == TYPE_FORM_REPEATED;
        if (tuple.is_open_tuple) ++*form;
        FormType part = read_type_form(table, form, types);
        is_open |= part.is_open;
        if (!is_made_type(part.type) && is_empty_union((const TypeDescription *)table[part.type])) stop_match(table, EMPTY_UNION_IN_TUPLE);
        add_form_type(&tuple.fields, false, part.type);
    }
    if (tuple.is_open_tuple) {
        if (tuple.fields.count == 1 && is_any_type(table, tuple.fields.items[0].type)) {
            // `Tuple{Vararg{Any}}` is `Tuple`.
            free(tuple.fields.items);
            return (FormType){is_open, first};
        }
        tuple = (MadeType){.kind = VALUE_OPEN, .is_open_tuple = true, .above = tuple.fields};
    }
    tuple.has_open_part = is_open;
    return (FormType){is_open, find_or_add_type(table, &tuple, &is_new)};
}

// The word after a form, also after one of the two kinds that the run can make.
static const int64_t *skip_made_form(const int64_t *form) {
    if (*form == TYPE_FORM_LIMIT || *form == TYPE_FORM_REPEATED) return skip_made_form(form + 1);
    if (*form == TYPE_FORM_COUNTED) return skip_made_form(skip_made_form(form + 1));
    if (*form == TYPE_FORM_KNOWN || *form == TYPE_FORM_PARAMETER || *form == TYPE_FORM_ADDRESS) return skip_form(form);
    int64_t kind = *form;
    form += kind == TYPE_FORM_MADE ? 3 : kind == TYPE_FORM_UNION ? 1 : 2;
    for (int64_t count = *form++; count > 0; count--) form = skip_made_form(form);
    return form;
}

// ------------------------------------------------------------------------------------------------------------- the description of a made type

static void write_made_description(char **table, int64_t type);

// The blocks `forms Box` that have another content since a change of the program.
static LARGE_TABLE(is_changed_block) bool is_changed_block[SLOT_LIMIT + 1];

static void set_type_entry(char **table, int64_t type, char *description) {
    table[type] = description;
    for (int64_t index = 0; index < version_tables.count; index++) version_tables.items[index].table[type] = description;
    // A closure of an older version runs with the table of this version.
    if (version_tables.count) get_called_program()->table[type] = description;
}

static int64_t get_value_kind(char **table, int64_t type) {
    return is_made_type(type) ? get_made_type(type)->kind : find_julia_part((const TypeDescription *)table[type])->kind;
}

static bool lies_in_place(int64_t kind) { return kind != VALUE_OPEN && !is_address_kind(kind); }

// The bytes at whose multiples a value of a type can start in a struct. A type whose values are addresses there can have no description yet, also as a field of an inner struct.
static int64_t find_alignment(char **table, int64_t type) {
    if (!lies_in_place(get_value_kind(table, type))) return 8;
    const JuliaPart *part = find_julia_part((const TypeDescription *)table[type]);
    if (part->kind == VALUE_NOTHING) return 1;
    if (!has_inline_parts(part->kind)) return ((const TypeDescription *)table[type])->size;
    int64_t alignment = 1;
    for (int64_t index = 0; index < part->count; index++) {
        int64_t found = find_alignment(table, part->fields[2 * index + 1]);
        if (found > alignment) alignment = found;
    }
    return alignment;
}

// Adds the pointers of a value at an offset, and its other parts, as `add_places!` and `add_parts!` of the compiler do. Returns the bytes that the value has there.
static int64_t add_value_places(char **table, int64_t type, int64_t offset, TypeKey *places, TypeKey *parts) {
    int64_t kind = get_value_kind(table, type);
    if (!lies_in_place(kind)) {
        add_word(places, offset);
        return 8;
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (has_inline_parts(kind)) {
        for (int64_t index = 0; index < description->place_count; index++) add_word(places, offset + description->places[index]);
        const int64_t *identity = find_identity(description);
        for (int64_t index = 0; index < identity[1]; index++) {
            add_word(parts, offset + identity[2 + 2 * index]);
            add_word(parts, identity[3 + 2 * index]);
        }
    } else if (description->size > 0) {
        add_word(parts, offset);
        add_word(parts, kind == VALUE_DATA_TYPE ? TYPE_PART_SIZE : description->size);
    }
    return description->size;
}

// Writes the descriptions of the types whose values lie in a value of the type, because its size needs theirs.
static void write_inner_descriptions(char **table, const FormTypes *fields) {
    for (int64_t index = 0; index < fields->count; index++) {
        int64_t field = fields->items[index].type;
        if (is_made_type(field) && !table[field] && lies_in_place(get_made_type(field)->kind)) write_made_description(table, field);
    }
}

static void append_name(TypeKey *bytes, const char *text, size_t size) {
    int64_t used = bytes->count;
    if (used + (int64_t)size + 1 > bytes->room) {
        bytes->room = 2 * (used + size + 1);
        bytes->words = reallocate(bytes->words, bytes->room);
    }
    memcpy((char *)bytes->words + used, text, size);
    bytes->count += size;
}

static bool is_name_letter(char letter) {
    return (letter >= 'a' && letter <= 'z') || (letter >= 'A' && letter <= 'Z') || (letter >= '0' && letter <= '9') || letter == '_' || letter < 0;
}

static void append_compiler_name(TypeKey *bytes, const char *text, const char *end);

// The text that the compiler has for a tuple with names: `NamedTuple{:a,:b,Tuple{Int,Any}}` for `@NamedTuple{a::Int64, b}`. `place` is the first name. Returns the
// place after the brace at the end.
static const char *append_compiler_parts(TypeKey *bytes, const char *place) {
    TypeKey types = {0};
    append_name(bytes, "NamedTuple{", 11);
    while (*place != '}') {
        const char *name = place, *type = NULL;
        for (int64_t depth = 0; depth > 0 || (*place != ',' && *place != '}'); place++) {
            if (depth == 0 && !type && place[0] == ':' && place[1] == ':') type = place + 2;
            depth += (*place == '{') - (*place == '}');
        }
        append_name(bytes, ":", 1);
        append_name(bytes, name, (type ? type - 2 : place) - name);
        append_name(bytes, ",", 1);
        if (types.count > 0) append_name(&types, ",", 1);
        if (type) append_compiler_name(&types, type, place);
        else append_name(&types, "Any", 3);
        if (*place == ',') place += 2;
    }
    append_name(bytes, "Tuple{", 6);
    append_name(bytes, (const char *)types.words, types.count);
    append_name(bytes, "}}", 2);
    free(types.words);
    return place + 1;
}

// The same for the parts that Julia writes as one with their count: `NTuple{4, Int64}` and `Vararg{Int64, 4}`. The compiler writes each part. `place` is behind the first brace.
static const char *append_equal_parts(TypeKey *bytes, const char *place, bool is_whole) {
    int64_t count = is_whole ? read_count(place) : 1;
    const char *type = is_whole ? strchr(place, ' ') + 1 : place, *type_end = NULL;
    for (int64_t depth = 0; depth > 0 || *place != '}'; place++) {
        if (depth == 0 && *place == ',') type_end = place;
        depth += (*place == '{') - (*place == '}');
    }
    if (!is_whole && !type_end) append_name(bytes, "Vararg{", 7);
    if (!is_whole && type_end) count = read_count(type_end + 2);
    if (is_whole) append_name(bytes, "Tuple{", 6);
    for (int64_t index = 0; index < count; index++) {
        if (index > 0) append_name(bytes, ",", 1);
        append_compiler_name(bytes, type, is_whole || !type_end ? place : type_end);
    }
    if (is_whole || !type_end) append_name(bytes, "}", 1);
    return place + 1;
}

static bool starts_with_word(const char *place, const char *end, const char *word) {
    int64_t size = strlen(word);
    return end - place >= size && memcmp(place, word, size) == 0 && (word[size - 1] == '{' || end - place == size || !is_name_letter(place[size]));
}

// The text that the compiler has for a type, from the name that Julia prints: the compiler writes `Int` for `Int64`, and no space after a comma.
static void append_compiler_name(TypeKey *bytes, const char *text, const char *end) {
    for (const char *place = text; place < end;) {
        bool is_word = place == text || !is_name_letter(place[-1]);
        if (end - place >= 12 && memcmp(place, "@NamedTuple{", 12) == 0) {
            place = append_compiler_parts(bytes, place + 12);
        } else if (is_word && starts_with_word(place, end, "NTuple{")) {
            place = append_equal_parts(bytes, place + 7, true);
        } else if (is_word && starts_with_word(place, end, "Vararg{")) {
            place = append_equal_parts(bytes, place + 7, false);
        } else if (is_word && starts_with_word(place, end, "Vararg")) {
            append_name(bytes, "Vararg{Any}", 11);
            place += 6;
        } else if (is_word && starts_with_word(place, end, "Int64")) {
            append_name(bytes, "Int", 3);
            place += 5;
        } else {
            if (*place != ' ' || place == text || place[-1] != ',') append_name(bytes, place, 1);
            place++;
        }
    }
}

// Whether a member stands before another one in a union of the compiler: `Missing` is the first member and `Nothing` the next one, and the others have the order of their texts.
static bool is_member_before(const Text *name, const Text *other_name) {
    if (has_text(name, "Missing") || has_text(other_name, "Missing")) return !has_text(other_name, "Missing");
    if (has_text(name, "Nothing") || has_text(other_name, "Nothing")) return !has_text(other_name, "Nothing");
    TypeKey text = {0}, other = {0};
    append_compiler_name(&text, name->bytes, name->bytes + name->count);
    append_compiler_name(&other, other_name->bytes, other_name->bytes + other_name->count);
    int order = memcmp(text.words, other.words, text.count < other.count ? text.count : other.count);
    bool is_before = order < 0 || (order == 0 && text.count < other.count);
    free(text.words);
    free(other.words);
    return is_before;
}

static void append_part_names(TypeKey *bytes, Text *const *names, const FormTypes *parts, int64_t count) {
    for (int64_t index = 0; index < count; index++) {
        if (index > 0) append_name(bytes, ", ", 2);
        if (is_part_value(parts->items[index].type)) {
            int64_t value = parts->items[index].type;
            char text[32];
            if (get_val_kind(value) == VAL_BOOL) append_name(bytes, get_val_word(value) ? "true" : "false", get_val_word(value) ? 4 : 5);
            else append_name(bytes, text, snprintf(text, sizeof text, "%" PRId64, get_val_word(value)));
            continue;
        }
        const Text *name = names[parts->items[index].type];
        if (parts->items[index].is_open) append_name(bytes, "<:", 2);
        append_name(bytes, name->bytes, name->count);
    }
}

static void append_type_name(TypeKey *bytes, Text *const *names, int64_t type) { append_name(bytes, names[type]->bytes, names[type]->count); }

// The name of a tuple type without names, as `get_julia_tuple_name` of the compiler writes it: more than three equal types at the end are one type and their count.
static void append_tuple_name(TypeKey *bytes, Text *const *names, const FormTypes *parts, bool is_open_tuple) {
    int64_t count = parts->count, tail = 1;
    const FormType *types = parts->items;
    char number[32];
    while (!is_open_tuple && tail < count && types[count - tail - 1].type == types[count - 1].type) tail++;
    if (tail <= 3) tail = 1;
    snprintf(number, sizeof number, "%lld", (long long)tail);
    bool is_whole = tail > 1 && tail == count;
    append_name(bytes, is_whole ? "NTuple{" : "Tuple{", is_whole ? 7 : 6);
    for (int64_t index = 0; index < count - tail; index++) {
        append_type_name(bytes, names, types[index].type);
        append_name(bytes, ", ", 2);
    }
    if (is_whole) {
        append_name(bytes, number, strlen(number));
        append_name(bytes, ", ", 2);
        append_type_name(bytes, names, types[0].type);
    } else if (is_open_tuple && has_text(names[types[count - 1].type], "Any")) {
        append_name(bytes, "Vararg", 6);
    } else if (count > 0) {
        if (is_open_tuple || tail > 1) append_name(bytes, "Vararg{", 7);
        append_type_name(bytes, names, types[count - 1].type);
        if (tail > 1) {
            append_name(bytes, ", ", 2);
            append_name(bytes, number, strlen(number));
        }
        if (is_open_tuple || tail > 1) append_name(bytes, "}", 1);
    }
    append_name(bytes, "}", 1);
}

// The parts of a tuple with names, as Julia writes them: a part of the type `Any` has no type in the name.
static void append_named_parts(TypeKey *bytes, Text *const *names, const MadeType *type) {
    const Text *part_names = get_part_names(type->names);
    const char *name = part_names->bytes, *end = name + part_names->count;
    for (int64_t index = 0; index < type->fields.count; index++) {
        const char *next = memchr(name, ',', end - name);
        if (!next) next = end;
        if (index > 0) append_name(bytes, ", ", 2);
        append_name(bytes, name, next - name);
        const Text *part = names[type->fields.items[index].type];
        if (!has_text(part, "Any")) {
            append_name(bytes, "::", 2);
            append_name(bytes, part->bytes, part->count);
        }
        name = next + 1;
    }
}

static Text *write_made_name(char **table, const MadeType *type);
static void forget_new_types(char **table);

static void name_made_parts(char **table, const FormTypes *parts) {
    Text **names = get_machine(table)->names;
    for (int64_t index = 0; index < parts->count; index++)
        if (!is_part_value(parts->items[index].type) && !names[parts->items[index].type]) names[parts->items[index].type] = write_made_name(table, get_made_type(parts->items[index].type));
}

// Gives the members of a union the order that they have in the name and in the description.
static void sort_members(char **table, const MadeType *type) {
    if (!is_union(type)) return;
    Text **names = get_machine(table)->names;
    name_made_parts(table, &type->above);
    FormType *members = type->above.items;
    for (int64_t index = 1; index < type->above.count; index++) {
        FormType member = members[index];
        int64_t place = index;
        for (; place > 0 && is_member_before(names[member.type], names[members[place - 1].type]); place--) members[place] = members[place - 1];
        members[place] = member;
    }
}

// A type such as `Pair{T,T}` can have a name that is two times as long as that of `T`, so the names have a limit too. The parts of a new name have their names already.
static void check_name_room(char **table, const FormTypes *parts) {
    int64_t size = made_name_bytes;
    for (int64_t index = 0; index < parts->count; index++)
        if (!is_part_value(parts->items[index].type)) size += get_machine(table)->names[parts->items[index].type]->count;
    if (size <= MADE_NAME_LIMIT) return;
    forget_new_types(table);
    snprintf(fault_text, sizeof fault_text, "the run made types whose names have more than %d MB", MADE_NAME_LIMIT >> 20);
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// How many types the braces of a type have before the type parameters at the end that are open for each type of their limit. `Pair{T}` and `Pair{T,<:Item}` are one type in the run when `Item` is
// the limit in the definition.
static int64_t count_given_parts(char **table, const MadeType *type) {
    const FormType *parts = type->parts.items;
    int64_t count = type->parts.count;
    if (type->kind != VALUE_OPEN) return count;
    const BracesPart *limits = type->family > FAMILY_VECTOR ? find_braces_part((const TypeDescription *)table[type->family]) : NULL;
    while (count > 0 && parts[count - 1].is_open && (is_any_type(table, parts[count - 1].type) || (limits && limits->parts[count - 1].type == parts[count - 1].type))) count--;
    return count;
}

// The slot of the block with the calls of a made type itself, or 0. An abstract type has one when it leaves no part open, and each type when it gives only its first types, such as `Grid{Int}` for a
// `Grid{T,C}`.
static int64_t find_constructors(char **table, const MadeType *type) {
    if (type->kind != VALUE_OPEN) return type->constructors;
    int64_t given = type->partial_calls ? count_given_parts(table, type) : 0;
    for (int64_t index = 0; index < given; index++)
        if (type->parts.items[index].is_open) return 0;
    if (given == type->parts.count) return given ? type->constructors : 0;
    return given && type->partial_calls[given - 1] > 0 ? type->partial_calls[given - 1] : 0;
}

static Text *copy_name(const char *bytes, int64_t count) {
    Text *name = allocate(1, sizeof *name + count + 1);
    name->count = count;
    memcpy(name->bytes, bytes, count);
    return name;
}

// The name that `get_julia_type_name` of the compiler gives a type.
static Text *write_made_name(char **table, const MadeType *type) {
    check_type_stack(table);
    Text **names = get_machine(table)->names;
    if (type->text) {
        check_name_room(table, &type->parts);
        made_name_bytes += type->text->count;
        return copy_name(type->text->bytes, type->text->count);
    }
    sort_members(table, type);
    bool has_members = is_union(type), is_tuple = is_inline_tuple_kind(type->kind);
    const FormTypes *parts = has_members || type->is_open_tuple ? &type->above : is_tuple || type->kind == VALUE_ARRAY ? &type->fields : &type->parts;
    name_made_parts(table, parts);
    check_name_room(table, parts);
    TypeKey bytes = {0};
    if (type->kind == VALUE_NAMED_TUPLE) {
        append_name(&bytes, "@NamedTuple{", 12);
        append_named_parts(&bytes, names, type);
        append_name(&bytes, "}", 1);
    } else if (is_tuple || type->is_open_tuple) {
        append_tuple_name(&bytes, names, parts, type->is_open_tuple);
    } else {
        // As in the compiler, the type parameters at the end that are open for each type are not written, and `Box` alone has none. `Pair{T}` has this name and not that of `Pair{T,<:Item}`, because
        // only the first one is a value.
        int64_t count = has_members || type->kind != VALUE_OPEN ? parts->count : count_given_parts(table, type);
        const char *family = has_members ? "Union" : "Vector";
        bool is_array = is_array_family_number(table, type->family);
        if (type->family == FAMILY_ABSTRACT_ARRAY || is_array) {
            // `AbstractArray{Int64, 1}` is `AbstractVector{Int64}`, `AbstractArray{<:Any, 2}` is `AbstractMatrix`, and `Array{Int64, 2}` is `Matrix{Int64}`.
            int64_t dimensions = parts->items[1].is_open ? 0 : parts->items[1].type - PART_VALUE_NUMBER_START;
            if (is_array) family = dimensions == 2 ? "Matrix" : "Array";
            else family = dimensions == 1 ? "AbstractVector" : dimensions == 2 ? "AbstractMatrix" : "AbstractArray";
            if (dimensions == 1 || dimensions == 2) count = !(parts->items[0].is_open && has_text(names[parts->items[0].type], "Any"));
        }
        if (type->family > FAMILY_VECTOR && !is_array) append_type_name(&bytes, names, type->family);
        else append_name(&bytes, family, strlen(family));
        if (count > 0) {
            append_name(&bytes, "{", 1);
            append_part_names(&bytes, names, parts, count);
            append_name(&bytes, "}", 1);
        }
    }
    Text *name = copy_name((const char *)bytes.words, bytes.count);
    free(bytes.words);
    made_name_bytes += name->count;
    return name;
}

// Whether a new type has the type of a closure with a place in its braces, as its elements or as a part. A new type in it has no description yet.
static bool names_placed_closure(char **table, const MadeType *type) {
    const FormTypes *parts = type->kind == VALUE_ARRAY || is_inline_tuple_kind(type->kind) ? &type->fields : &type->parts;
    check_type_stack(table);
    for (int64_t index = 0; index < parts->count; index++) {
        int64_t part = parts->items[index].type;
        if (is_part_value(part)) continue;
        if (is_made_type(part) ? names_placed_closure(table, get_made_type(part)) : has_placed_closure((const TypeDescription *)table[part])) return true;
    }
    return false;
}

// How `===` compares two values of a new type whose fields have their descriptions.
static enum Identity find_made_identity(char **table, const MadeType *type) {
    if (!is_fixed_struct_kind(type->kind) && !is_inline_tuple_kind(type->kind)) return IDENTITY_ADDRESS;
    for (int64_t index = 0; index < type->fields.count; index++) {
        int64_t field = type->fields.items[index].type;
        if (lies_in_place(get_value_kind(table, field)) && find_identity((const TypeDescription *)table[field])[0] == IDENTITY_FIELDS) return IDENTITY_FIELDS;
    }
    return IDENTITY_CONTENTS;
}

// The words of the description of a made type, in the order of `compute_description` of the compiler.
static void write_description_words(char **table, int64_t number, const MadeType *type, TypeKey *words) {
    static TypeKey places, parts;
    sort_members(table, type);
    places.count = parts.count = words->count = 0;
    int64_t size = 0, alignment = 1, kind = DESCRIPTION_STRUCT, count = type->fields.count;
    bool has_closure = names_placed_closure(table, type);
    int64_t offsets[count > 0 ? count : 1];
    if (type->kind == VALUE_OPEN) {
        kind = type->is_open_tuple ? DESCRIPTION_REPEATED : is_union(type) ? DESCRIPTION_UNION : DESCRIPTION_ABSTRACT;
    } else if (type->kind == VALUE_ARRAY) {
        kind = DESCRIPTION_ARRAY;
        size = add_value_places(table, type->fields.items[0].type, 0, &places, &parts);
        parts.count = 0;
    } else {
        for (int64_t place = 0; place < count; place++) {
            int64_t index = type->order ? type->order[place] - 1 : place, field = type->fields.items[index].type, field_alignment = find_alignment(table, field);
            if (field_alignment > alignment) alignment = field_alignment;
            offsets[index] = (size + field_alignment - 1) / field_alignment * field_alignment;
            size = offsets[index] + add_value_places(table, field, offsets[index], &places, &parts);
        }
        size = (size + alignment - 1) / alignment * alignment;
        if (type->kind == VALUE_MUTABLE_STRUCT) parts.count = 0;
    }
    add_word(words, kind | find_constructors(table, type) << 32);
    add_word(words, size);
    add_word(words, 0);
    add_word(words, places.count);
    for (int64_t index = 0; index < places.count; index++) add_word(words, places.words[index]);
    add_word(words, type->above.count);
    for (int64_t index = 0; index < type->above.count; index++) add_word(words, type->above.items[index].type);
    add_word(words, find_made_identity(table, type));
    add_word(words, parts.count / 2);
    for (int64_t index = 0; index < parts.count; index++) add_word(words, parts.words[index]);
    add_word(words, type->kind);
    add_word(words, number);
    add_word(words, is_fixed_struct_kind(type->kind) ? (has_closure ? type->family : number) : is_inline_tuple_kind(type->kind) ? type->seed : 0);
    if (type->kind == VALUE_ARRAY) {
        add_word(words, type->fields.items[0].type);
    } else if (type->kind == VALUE_OPEN) {
        add_word(words, type->open_struct);
    } else {
        add_word(words, count);
        for (int64_t index = 0; index < count; index++) {
            add_word(words, offsets[index]);
            add_word(words, type->fields.items[index].type);
        }
    }
    if (type->kind == VALUE_NAMED_TUPLE) {
        const Text *names = get_part_names(type->names);
        add_word(words, type->names->fields[2 * type->names->count]);
        add_word(words, type->has_open_part);
        add_word(words, names->count);
        for (int64_t place = 0; place <= names->count; place += 8) {
            int64_t word = 0;
            memcpy(&word, names->bytes + place, names->count - place < 8 ? names->count - place : 8);
            add_word(words, word);
        }
    }
    if (type->kind != VALUE_OPEN && type->calls && type->calls[0] > 0 && !is_changed_block[type->forms_slot]) {
        words->words[2] = 8 * words->count;
        for (int64_t index = 0; index <= 2 * type->calls[0] + 1; index++) add_word(words, type->calls[index]);
    }
    if (type->parts.count > 0) {
        words->words[2] |= 8 * words->count << 32;
        add_word(words, type->family);
        add_word(words, type->parts.count);
        for (int64_t index = 0; index < type->parts.count; index++) {
            add_word(words, type->parts.items[index].is_open);
            add_word(words, type->parts.items[index].type);
        }
    }
    if (has_closure) words->words[2] |= (int64_t)PLACED_CLOSURE_MARK << 32;
    if (is_array_family_number(table, type->family)) words->words[2] |= (int64_t)ARRAY_MARK << 32;
}

static void write_made_description(char **table, int64_t type) {
    check_type_stack(table);
    write_inner_descriptions(table, &get_made_type(type)->fields);
    TypeKey words = {0};
    write_description_words(table, type, get_made_type(type), &words);
    set_type_entry(table, type, (char *)words.words);
}

#ifdef CHECK_MADE_TYPES
// Builds the description and the name of a type of the program too. A run stops when they are not those of the compiler.
static void check_program_type(char **table, MadeType *type, int64_t number) {
    static bool is_checked[SLOT_LIMIT + 1];
    Machine *run = get_machine(table);
    // The join of two structs (`JoinedType.h`) gives a type without limits, and it finds the types above only for a new type.
    bool is_joined = type->family > FAMILY_VECTOR && !type->limits;
    if (is_made_type(number) || is_checked[number] || is_joined) {
        free_made_type(type);
        return;
    }
    is_checked[number] = true;
    if (type->limits) read_type_parts(table, type, number);
    TypeKey words = {0};
    write_description_words(table, number, type, &words);
    const int64_t *known = (const int64_t *)table[number];
    // The first word also has the number of the slot with the calls of the type itself, and a made type has the one for all types with its name.
    int64_t kind = ((const TypeDescription *)known)->kind;
    int64_t calls_place = (words.words[2] & 0xffffffff) / 8, calls_end = calls_place ? calls_place + 2 * type->calls[0] + 1 : 0;
    char reason[500];
    for (int64_t index = 0; index < words.count; index++) {
        // The compiler names the call for the type itself, and a made type has the one for all types with its name.
        bool is_call_slot = index > calls_place && index <= calls_end && ((index - calls_place) % 2 == 0 || index == calls_end);
        if ((index == 0 ? (int32_t)words.words[0] == kind : words.words[index] == known[index]) || is_call_slot) continue;
        snprintf(reason, sizeof reason, "the type %s, whose word %lld is %lld and not the %lld of the compiler,", run->names[number]->bytes, (long long)index,
                 (long long)words.words[index], (long long)known[index]);
        stop_match(table, reason);
    }
    Text *name = write_made_name(table, type);
    if (!has_text(run->names[number], name->bytes)) {
        snprintf(reason, sizeof reason, "the type %s, which has the name %s for the run process,", run->names[number]->bytes, name->bytes);
        stop_match(table, reason);
    }
    made_name_bytes -= name->count;
    free(name);
    free(words.words);
    free_made_type(type);
}
#endif

// Finds the types that the limits of a new type name with its own types, because a limit such as `Vector{T}` can be a new type too.
static void add_limit_types(char **table, int64_t place) {
    const int64_t *form = made_types[place].limits;
    int64_t count = form ? made_types[place].parts.count : 0;
    FormType types[count > 0 ? count : 1];
    memcpy(types, made_types[place].parts.items, count * sizeof *types);
    for (int64_t index = 0; index < count; index++) {
        read_limited_name(&form);
        read_form(table, &form, types);
    }
}

// A type in the braces of a new type that is not below the limit of its type parameter.
typedef struct {
    const int64_t *name;                // the name of the type parameter: `read_limited_name`
    FormType part;
    int64_t limit;
} RefusedPart;

// Looks for the first such type. Returns whether there is one.
static bool find_refused_limit(char **table, const MadeType *type, RefusedPart *refused) {
    const int64_t *form = type->limits;
    for (int64_t index = 0; form && index < type->parts.count; index++) {
        const int64_t *name = read_limited_name(&form);
        *refused = (RefusedPart){name, type->parts.items[index], read_form(table, &form, type->parts.items).type};
        if (!is_type_below(table, refused->part.type, refused->limit, NULL)) return true;
    }
    return false;
}

// The type of a part of a new tuple with names that is neither open nor the type of a value, such as `Tuple{Any,Int}`, or 0. A tuple with names in the place of an open type
// has the number of the type of each part, and there is none for this one. So the language refuses it, as `describe_named_tuple_fault` of `compiler/NamedTuple.gl` says.
static int64_t find_refused_part(char **table, const MadeType *type) {
    if (type->kind != VALUE_NAMED_TUPLE || type->has_open_part) return 0;
    TypeMatch match = {.table = table};
    for (int64_t index = 0; index < type->fields.count; index++) {
        int64_t part = type->fields.items[index].type, kind = ((const TypeDescription *)table[part])->kind;
        bool is_open = kind == DESCRIPTION_UNION || kind == DESCRIPTION_ABSTRACT || kind == DESCRIPTION_REPEATED;
        if (!is_open && !is_exact_type(&match, part)) return part;
    }
    return 0;
}

// The first union in the braces of a new type that has a member below another one, or 0. Julia leaves out such a member, so its type is another one.
static int64_t find_shortened_braces(char **table, const MadeType *type) {
    const FormTypes *parts = type->kind == VALUE_ARRAY ? &type->fields : &type->parts;
    int64_t found = 0;
    for (int64_t index = 0; !found && index < parts->count; index++) {
        int64_t part = parts->items[index].type;
        // The number of dimensions of an `AbstractArray` is no type.
        if (!is_part_value(part)) found = find_shortened_union(table, part);
    }
    return found;
}

// Takes away the new types, because the program can not have one of them.
static void forget_new_types(char **table) {
    clear_near_rows();                  // the next new types get the same numbers
    Machine *run = get_machine(table);
    while (made_count > ready_count) {
        int64_t type = SLOT_LIMIT + made_count--;
        free(table[type]);
        if (run->names[type]) made_name_bytes -= run->names[type]->count;
        free(run->names[type]);
        set_type_entry(table, type, NULL);
        run->names[type] = NULL;
        if (run->field_names) run->field_names[type] = NULL;
        free_made_type(&made_types[made_count]);
    }
    make_known_types(table);
}

// A full stack or a missing form can end the work on new types in the middle. The program goes on when a `catch` takes the exception, and the next work must not find these types.
static void forget_unfinished_types(char **table) {
    if (__builtin_expect(ready_count < made_count, 0)) forget_new_types(table);
}

// The names of the parts of a tuple whose names only the run knows, as the part for Julia of a tuple type without a part has them. Two types with the same names share them.
typedef struct TupleNames {
    struct TupleNames *next;
    Text *fields;                       // the names as `compiler/OpenField.gl` writes those of the fields of a type: a line with a mark for each one
    JuliaPart part;
} TupleNames;

static TupleNames *find_tuple_names(const char *names, int64_t count, int64_t symbol_type) {
    static TupleNames *all_names;
    for (TupleNames *known = all_names; known; known = known->next) {
        const Text *text = get_part_names(&known->part);
        if (text->count == count && memcmp(text->bytes, names, count) == 0) return known;
    }
    Text *fields = allocate(1, sizeof *fields + 2 * count + 2);
    if (count) fields->bytes[fields->count++] = READ_FIELD_MARK;
    for (int64_t index = 0; index < count; index++) {
        fields->bytes[fields->count++] = names[index] == ',' ? '\n' : names[index];
        if (names[index] == ',') fields->bytes[fields->count++] = READ_FIELD_MARK;
    }
    // The type number of `Symbol`, a word that no made type reads, and the text with a 0 at its end.
    TupleNames *added = allocate(1, sizeof *added + 2 * sizeof(int64_t) + sizeof(Text) + count + 1);
    memset(added, 0, sizeof *added + 2 * sizeof(int64_t) + sizeof(Text) + count + 1);
    added->part.kind = VALUE_NAMED_TUPLE;
    added->part.fields[0] = symbol_type;
    Text *text = (Text *)&added->part.fields[2];
    text->count = count;
    memcpy(text->bytes, names, count);
    added->next = all_names;
    added->fields = fields;
    all_names = added;
    return added;
}

// The fields that Julia gives to an array, as `list_julia_fields` of `compiler/OpenField.gl` has them.
static Text *get_array_fields(void) {
    static const char NAMES[] = {JULIA_FIELD_MARK, 'r', 'e', 'f', '\n', JULIA_FIELD_MARK, 's', 'i', 'z', 'e', 0};
    static Text *fields;
    if (fields) return fields;
    fields = allocate(1, sizeof *fields + sizeof NAMES);
    fields->count = sizeof NAMES - 1;
    memcpy(fields->bytes, NAMES, sizeof NAMES);
    return fields;
}

// The list of the calls of a value of a made type, or NULL. It stands in the block `forms Box` of the version that the caller belongs to. A version without the struct has no such block and no such call.
static const int64_t *find_made_calls(char **table, int64_t type) {
    const int64_t *block = is_made_type(type) ? find_kept_block(table, get_made_type(type)->forms_slot) : NULL;
    return block && block[2] > 0 ? block + 2 : NULL;
}

// The names of the fields of a new type that is no struct of the program. A tuple without names has none.
static Text *find_made_fields(const MadeType *type) {
    if (type->kind == VALUE_ARRAY || type->open_struct) return get_array_fields();
    if (type->kind != VALUE_NAMED_TUPLE) return find_tuple_names("", 0, 0)->fields;
    const Text *names = get_part_names(type->names);
    return find_tuple_names(names->bytes, names->count, type->names->fields[2 * type->names->count])->fields;
}

// A change of the program gave a block `forms Box` another content. The description of each type of it loses the list of its calls, which can differ between the versions, so a call of a value goes to
// `find_made_calls`.
static void change_made_types(Program *program, int64_t forms_slot) {
    is_changed_block[forms_slot] = true;
    for (int64_t place = 0; place < ready_count; place++) {
        if (made_types[place].forms_slot == forms_slot) ((TypeDescription *)program->table[SLOT_LIMIT + 1 + place])->calls_place = 0;
    }
}

// Gives each type that the run made its name again, after a change of the program gave another name to a type of the program.
void rename_made_types(void) {
    Program *program = get_called_program();
    for (int64_t place = 0; place < made_count; place++) {
        made_name_bytes -= program->names[SLOT_LIMIT + 1 + place]->count;
        free(program->names[SLOT_LIMIT + 1 + place]);
        program->names[SLOT_LIMIT + 1 + place] = NULL;
    }
    for (int64_t place = 0; place < made_count; place++)
        if (!program->names[SLOT_LIMIT + 1 + place]) program->names[SLOT_LIMIT + 1 + place] = write_made_name(program->table, &made_types[place]);
}

static void complete_new_types(char **table);

static RARE int64_t find_name_symbol(char **table, const char *name, int64_t count) {
    _Alignas(Text) char room[sizeof(Text) + count + 1];
    Text *text = (Text *)room;
    text->count = count;
    memcpy(text->bytes, name, count);
    return (int64_t)find_symbol(table, text);
}

// The number of a type that has only a name. Equal names have one number, so an exception that a program throws again and again adds none.
static int64_t find_shown_type(char **table, Text *name) {
    bool is_new;
    int64_t type = find_or_add_type(table, &(MadeType){.kind = VALUE_OPEN, .text = name}, &is_new);
    if (is_new) complete_new_types(table);
    return type;
}

// Throws the `TypeError` of Julia for a type in braces outside of the limit of its type parameter: `func` is the name before the braces, and `context` is that of the type parameter. Julia puts a `TypeVar` into
// `expected`, and here a type with its print stands there. The new types go before the throw. So a new type in the braces is in the exception as a type with the same name.
_Noreturn static void throw_limit_error(char **table, int64_t type, const RefusedPart *refused) {
    Text *const *names = get_machine(table)->names;
    const MadeType *made = get_made_type(type);
    const int64_t name_size = refused->name[2];
    const char *name = (const char *)(refused->name + 3), *family = name_type(table, made->family), *module = strrchr(family, '.'), *limit = name_type(table, refused->limit);
    // Julia puts parentheses around a limit such as `Vector{<:Item}`.
    const bool is_open = strchr(limit, '{') && is_type_of_many(table, refused->limit);
    TypeKey bytes = {0};
    append_name(&bytes, name, name_size);
    append_name(&bytes, is_open ? "<:(" : "<:", is_open ? 3 : 2);
    append_name(&bytes, limit, strlen(limit));
    append_name(&bytes, ")", is_open);
    Text *expected = copy_name((const char *)bytes.words, bytes.count), *got = NULL;
    const int64_t part = refused->part.type;
    const bool is_lasting = is_part_value(part) || part <= SLOT_LIMIT + ready_count;
    if (is_lasting && !is_part_value(part)) mark_type(table, part);
    if (!is_lasting) got = copy_name(names[part]->bytes, names[part]->count);
    free(bytes.words);
    refused_limit.func = (const Text *)find_name_symbol(table, module ? module + 1 : family, strlen(module ? module + 1 : family));
    refused_limit.parameter = (const Text *)find_name_symbol(table, name, name_size);
    forget_new_types(table);
    refused_limit.expected = find_shown_type(table, expected);
    refused_limit.got = is_lasting ? part : find_shown_type(table, got);
    stop(table, FAULT_TYPE, 0, 0);
}

// Gives each new type its name, its description and the names of its fields.
static void complete_new_types(char **table) {
    Machine *run = get_machine(table);
    for (int64_t place = ready_count; place < made_count; place++) add_limit_types(table, place);
    for (int64_t place = ready_count; place < made_count; place++) {
        int64_t type = SLOT_LIMIT + 1 + place;
        // The name of a type and the size of a struct can need those of a newer type.
        if (!run->names[type]) run->names[type] = write_made_name(table, &made_types[place]);
        if (!table[type]) write_made_description(table, type);
        if (run->field_names && !made_types[place].forms_slot) run->field_names[type] = find_made_fields(&made_types[place]);
    }
    for (int64_t place = ready_count; place < made_count; place++) {
        RefusedPart refused_part;
        if (find_refused_limit(table, &made_types[place], &refused_part)) throw_limit_error(table, SLOT_LIMIT + 1 + place, &refused_part);
        const char *start = "a part with the type ", *end = " in the type of a tuple with names";
        int64_t refused = find_refused_part(table, &made_types[place]);
        if (!refused) {
            refused = find_shortened_braces(table, &made_types[place]);
            if (!refused) continue;
            start = "the type ";
            end = SHORTENED_UNION_END;
        }
        char reason[300];
        snprintf(reason, sizeof reason, "%s%.200s%s", start, name_type(table, refused), end);
        forget_new_types(table);
        stop_match(table, reason);
    }
    ready_count = made_count;
}

// Whether a type is `Tuple` or `NamedTuple`, which each tuple in the place of an open type has as its type.
static bool is_any_tuple(char **table, int64_t type) { return ((const TypeDescription *)table[type])->kind == DESCRIPTION_TUPLE; }

// The number of the type of a form in which `count` type parameters have some types, or a value such as the 3 of `Tag{3}`.
static int64_t read_made_type(char **table, const int64_t *form, const int64_t *types, int64_t count) {
    FormType filled[count];
    for (int64_t index = 0; index < count; index++) {
        int64_t type = types[index];
        filled[index] = (FormType){false, is_part_value(type) ? type : type < 0 ? -type : type && is_any_tuple(table, type) ? TUPLE_IN_RUN : type};
    }
    int64_t type = read_type_form(table, &form, filled).type;
    if (ready_count < made_count) complete_new_types(table);
    return type;
}

typedef struct KeptTypes {
    struct KeptTypes *next;
    const int64_t *method;              // when a type parameter stands for a tuple in the place of an open type, the word after the entry of the method, or else NULL
    int64_t count;                      // the types of the call for such a method
    const int64_t *call_types;
    int64_t types[PARAMETER_LIMIT];
} KeptTypes;

// The lowest bit in the address of such a list. A code that uses its type parameters as types tests it at its start.
enum { TUPLE_LIST_MARK = 1 };

// The place of the types of such a list, without the mark.
static const int64_t *get_kept_types(const int64_t *selected) { return (const int64_t *)((uintptr_t)selected & ~(uintptr_t)TUPLE_LIST_MARK); }

static KeptTypes *kept_types;

// The types that a selection found for the type parameters of the method that wins: 0 for one without a type. The code of the method reads the list as long as
// it runs, and a closure of the method can live longer, so the list stays until the process ends. The same types have one list, because two closures with other lists
// are not the same value for `===`. `method` is the word after the entry of the method. When a type parameter stands for a tuple in the place of an open type, or for a union with such a tuple, the list also keeps what
// `complete_selected_types` needs, and its address has the mark. `values` is that of `fits_method`.
static const int64_t *keep_selected_types(char **table, const int64_t *method, const int64_t *types, int64_t count, const char *const *values) {
    TypeSet found[PARAMETER_LIMIT] = {0};
    bool needs_parts;                   // the selection of the method found that it fits
    fits_method(table, method, types, count, values, NULL, found, &needs_parts);
    int64_t selected[PARAMETER_LIMIT] = {0};
    bool has_tuple = false;
    for (int64_t index = 0; index < method[0]; index++) {
        if (found[index].count == 1 && is_part_value(found[index].types[0])) {
            selected[index] = found[index].types[0];        // the value in the braces of a `Val`
            continue;
        }
        FormTypes members = {0};
        for (int64_t place = 0; place < found[index].count; place++) {
            int64_t type = get_member_type(found[index].types[place]);
            has_tuple |= found[index].types[place] < 0;
            bool is_known = false;
            for (int64_t other = 0; other < members.count; other++) is_known |= members.items[other].type == type;
            if (!is_known) add_form_type(&members, false, type);
        }
        // The match has the type of a tuple that is a value of the call as a negative number, and this list has the written type as a negative one.
        bool is_written_tuple = members.count == 1 && found[index].types[0] > 0 && is_any_tuple(table, members.items[0].type);
        if (members.count) selected[index] = find_union(table, &members);
        if (is_written_tuple) selected[index] = -selected[index];
    }
    if (ready_count < made_count) complete_new_types(table);
    for (const KeptTypes *kept = kept_types; kept; kept = kept->next) {
        if (memcmp(kept->types, selected, sizeof selected) != 0 || kept->method != (has_tuple ? method : NULL)) continue;
        if (!has_tuple) return kept->types;
        if (kept->count == count && memcmp(kept->call_types, types, count * sizeof *types) == 0) return (const int64_t *)((const char *)kept->types + TUPLE_LIST_MARK);
    }
    KeptTypes *kept = allocate(1, sizeof *kept);
    *kept = (KeptTypes){.next = kept_types};
    memcpy(kept->types, selected, sizeof selected);
    kept_types = kept;
    if (!has_tuple) return kept->types;
    int64_t *call_types = allocate(count, sizeof *call_types);
    memcpy(call_types, types, count * sizeof *types);
    kept->method = method;
    kept->count = count;
    kept->call_types = call_types;
    return (const int64_t *)((const char *)kept->types + TUPLE_LIST_MARK);
}

// ------------------------------------------------------------------------------------------------------------------ the values of a made type

// A type that `has_no_address` looks into, and the types around it.
typedef struct HolderType {
    int64_t type;
    const struct HolderType *next;
} HolderType;

// Whether no value of a type is or holds an address of a value in Julia, as `has_no_address` of `compiler/Checker.gl` says. A type that is also around itself, such as
// `Link{Int}` with a field `Union{Nothing,Link{Int}}`, holds the address of its inner value. A tuple without names that has a union as a part is
// behind an address, because its type is not exact.
static bool has_no_address(char **table, int64_t type, const HolderType *holders) {
    for (const HolderType *holder = holders; holder; holder = holder->next)
        if (holder->type == type) return false;
    const HolderType inner = {type, holders};
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    if (description->kind == DESCRIPTION_UNION) {
        const int64_t *members = description->places + description->place_count;
        for (int64_t index = 1; index <= members[0]; index++)
            if (members[index] == 0 || !has_no_address(table, members[index], &inner)) return false;
        return true;
    }
    if (holds_address(part) || part->kind == VALUE_SYMBOL || part->kind == VALUE_DATA_TYPE || part->kind == VALUE_VAL) return false;
    for (int64_t index = 0; has_inline_parts(part->kind) && index < part->count; index++) {
        const int64_t field = part->fields[2 * index + 1];
        const bool is_exact = part->kind != VALUE_TUPLE || ((const TypeDescription *)table[field])->kind != DESCRIPTION_UNION;
        if (!is_exact || !has_no_address(table, field, &inner)) return false;
    }
    return true;
}

// The value `missing` or `nothing` that a new element and a field without a value have, as `find_first_value_type` of `compiler/Checker.gl` says, or NULL.
static char *find_first_value(char **table, int64_t type, char *nothing) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    if (description->kind != DESCRIPTION_UNION || !has_no_address(table, type, NULL)) return NULL;
    const int64_t *members = description->places + description->place_count;
    for (int64_t index = 1; index <= members[0]; index++)
        if (((const TypeDescription *)table[members[index]])->kind == DESCRIPTION_MISSING) return make_object(table, members[index], 0);
    return is_type_below(table, get_type(nothing), type, NULL) ? nothing : NULL;
}

// Takes the values out of the elements `first` to `last` of an array, which has `count` elements then. So one function does three things: it empties an element as `_unsetindex!` of Julia, and for `resize!` it
// makes new places at the end or drops the last elements. A new place is as in `Vector{T}(undef, count)`: it has no value, or `missing` or `nothing`. As in Julia, an element that stays keeps its value when its type holds
// no address. The search for free memory reads the whole room of an array, so the place of a dropped element gets 0.
static void empty_items(char **table, char *items, int64_t first, int64_t last, int64_t count, char *nothing) {
    const Operand object = read_operand(table, items);
    Array *array = (Array *)items;
    const int64_t before = array->count, type = object.part->count, size = get_element_size(table, &object);
    const bool is_longer = count > before, is_shorter = count < before;
    const bool is_right = is_longer ? first == before + 1 && last == count : is_shorter ? count >= 0 && first == count + 1 && last == before : first >= 1 && last <= before;
    if (!is_right) fail("the library empties an element that an array does not have");
    if (size > 0 && last > MOST_ELEMENT_BYTES / size) stop(table, FAULT_ARGUMENT, ARGUMENT_COUNT, 0);
    char *value = is_longer ? find_first_value(table, type, nothing) : NULL;
    while (array->room < last) grow_array(table, array, size);
    if (is_longer || is_shorter || !has_no_address(table, type, NULL)) memset(array->elements + (first - 1) * size, 0, (last - first + 1) * size);
    for (int64_t place = first; value && place <= last; place++) write_into_value(table, type, items, array->elements + (place - 1) * size, value);
    array->count = count;
    for (int64_t place = first; place <= last && place <= count; place++) note_array_write(table, &object, place);
    if (is_shorter) note_array_write(table, &object, 0);
}

// A value of a list needs a method of `convert`. The code changes this value in the list and calls the function again.
static void *ask_for_value(char **table, int64_t index) {
    get_machine(table)->needed_value = index;
    return NULL;
}

// The field of a struct for the value at a place of a list. The variables of a closure stand in such a list in the order of their names, which `names` has.
static const int64_t *find_listed_field(const JuliaPart *part, const Text *names, int64_t index) {
    return part->fields + 2 * (names ? find_variable_place(names, index) : index);
}

// A struct of a type from the values of its first fields, which it converts as `new` of Julia does. When a field has no value, `nothing` stands behind the values.
static char *make_struct(char **table, int64_t type, char *const *values, int64_t count, const int64_t *types) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    const JuliaPart *part = find_julia_part(description);
    const Text *names = part->kind == VALUE_FUNCTION ? get_field_names(table, type) : NULL;
    if (count < 0 || count > part->count) fail("a struct gets another count of values than it has fields");
    char *converted[part->count + 1];
    mark_type(table, type);
    for (int64_t index = 0; index < count; index++) {
        converted[index] = convert_value(table, find_listed_field(part, names, index)[1], values[index], types);
        if (!converted[index]) return ask_for_value(table, index);
    }
    char *object = make_object(table, type, description->size);
    memset(object, 0, description->size);
    for (int64_t index = 0; index < part->count; index++) {
        const int64_t *field = find_listed_field(part, names, index);
        char *first_value = index < count ? NULL : find_first_value(table, field[1], values[count]);
        if (index < count) write_open_value(table, field[1], object + field[0], converted[index]);
        else if (first_value) *(char **)(object + field[0]) = first_value;
    }
    return object;
}

// An array of a type with some elements that have no value yet, or are `missing` or `nothing`.
static Array *make_array(char **table, int64_t type, int64_t count, char *nothing) {
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t element = find_julia_part(description)->count;
    mark_type(table, type);
    return make_undefined_array(table, type, count, description->size, find_first_value(table, element, nothing));
}

// The type of a value. A tuple in the place of an open type has the types of its parts, so its type is the one with these parts. A new type has no description yet.
static int64_t find_value_type(char **table, const char *value) {
    check_type_stack(table);
    int64_t type = get_type(value);
    if (!is_tuple(table, value)) return type;
    const Tuple *parts = (const Tuple *)value;
    bool has_names = is_named_tuple(table, value), is_new;
    MadeType tuple = {.kind = has_names ? VALUE_NAMED_TUPLE : VALUE_TUPLE, .seed = type};
    TuplePart part = {.tuple = parts};
    if (has_names) add_form_type(&tuple.above, false, type);
    if (has_names && !parts->count) tuple.names = &find_tuple_names("", 0, 0)->part;
    while (find_next_part(table, &part)) {
        if (has_names && part.index == 1) {
            const Text *names = *(const Text *const *)part.value;
            tuple.names = &find_tuple_names(names->bytes, names->count, part.type)->part;
        } else {
            if (find_julia_part(part.description)->kind == VALUE_VAL) stop_match(table, "the type of a tuple with a `Val` whose value only the run knows");
            bool is_open = part.description->kind == DESCRIPTION_TUPLE;
            add_form_type(&tuple.fields, false, is_open ? find_value_type(table, *(const char *const *)part.value) : part.type);
        }
    }
    return find_or_add_type(table, &tuple, &is_new);
}

// The same type with its description.
static int64_t find_exact_type(char **table, const char *value) {
    int64_t type = find_value_type(table, value);
    if (ready_count < made_count) complete_new_types(table);
    mark_type(table, type);
    return type;
}

// The types of the values of the array `[a, b]`, from the first value on. A value with the type of the value before it adds none, and the list stays empty for one type.
typedef struct {
    int64_t last;                       // the type of the last value, or 0
    FormTypes types;
} ElementTypes;

static void add_element_value(char **table, ElementTypes *found, const char *value) {
    int64_t type = find_value_type(table, value);
    if (type == found->last) return;
    if (found->last && !found->types.count) add_form_type(&found->types, false, found->last);
    if (found->last) add_form_type(&found->types, false, type);
    found->last = type;
}

// The type of the elements for these types, and `runtime/PromotedType.h` finds it. It frees the list.
static int64_t find_element_type(char **table, ElementTypes *found, const int64_t *types);

static int64_t make_vector_type(char **table, int64_t type) {
    FormTypes parts = {0};
    add_form_type(&parts, false, type);
    int64_t vector = find_braces_type(table, 0, 0, &parts, false).type;
    if (ready_count < made_count) complete_new_types(table);
    return vector;
}

static int64_t widen_element_type(char **table, int64_t type, int64_t other, const int64_t *types);

// The list from a rule, from an array with its elements as values of the type `Any`. As `collect` of Julia, it has the type of the first element, and a wider one from each element on that
// does not fit. `type` is the type of a list without elements.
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
    if (element) type = make_vector_type(table, element);
    else element = find_julia_part((const TypeDescription *)table[type])->count;
    const TypeDescription *description = (const TypeDescription *)table[type];
    mark_type(table, type);
    Array *array = make_undefined_array(table, type, values->count, description->size, NULL);
    for (int64_t index = 0; index < values->count; index++) write_open_value(table, element, array->elements + index * description->size, elements[index]);
    return array;
}

// An array of a type with some values, which it converts as `Item[a, b]` of Julia does. The type is 0 for `[a, b]`, where the values give it. For a list from a rule, the type is that
// of the list without elements as a negative number, `values` is an array with the elements, and `types` are those of `runtime/PromotedType.h`.
static Array *collect_values(char **table, int64_t type, char *const *values, int64_t count, const int64_t *types) {
    if (type < 0) return collect_rule(table, -type, (const Array *)values, types);
    if (!type) {
        ElementTypes found = {0};
        for (int64_t index = 0; index < count; index++) add_element_value(table, &found, values[index]);
        type = make_vector_type(table, find_element_type(table, &found, types));
    }
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t element = find_julia_part(description)->count;
    char *converted[count + 1];
    mark_type(table, type);
    for (int64_t index = 0; index < count; index++) {
        converted[index] = convert_value(table, element, values[index], types);
        if (!converted[index]) return ask_for_value(table, index);
    }
    Array *array = make_undefined_array(table, type, count, description->size, NULL);
    for (int64_t index = 0; index < count; index++) write_open_value(table, element, array->elements + index * description->size, converted[index]);
    return array;
}

// The part of a walk as a value of an open type.
static char *take_source_part(char **table, const SourceWalk *walk) {
    if (walk->inline_type) return make_open_value(table, walk->inline_type, walk->value);
    if (is_address_kind(find_julia_part((const TypeDescription *)table[walk->type])->kind)) return (char *)walk->value;
    return make_open_value(table, walk->type, walk->value);
}

// A part of a list in a place of a type. The code can not change a value inside of the list.
static char *convert_part(char **table, int64_t type, char *part, const int64_t *types) {
    char *converted = convert_value(table, type, part, types);
    if (converted) return converted;
    get_machine(table)->needed_type = NULL;
    char name[TYPE_NAME_ROOM];
    Operand operand = read_operand(table, part);
    write_type_name(table, name, &operand);
    snprintf(fault_text, sizeof fault_text, "a method of `convert` changes no part of a list such as `rest...` in an array yet, and a value of `%s` needs one to be `%s`; push each part into the array",
             name, name_type(table, type));
    stop(table, FAULT_LANGUAGE_LIMIT, 0, 0);
}

// An array of a type with the parts that the lists give, or with the type that these values give. The first walk reads each part, so a list without a value for an
// element throws before a value changes its type, as in Julia.
static Array *collect_list(char **table, int64_t type, int64_t empty, int64_t count, char *const *values, const int8_t *are_lists, const int64_t *types) {
    const SourceWalk start = {.sources = values, .are_lists = are_lists, .types = types, .source_count = count};
    ElementTypes found = {0};
    int64_t part_count = 0, last_type = 0;
    for (SourceWalk walk = start; find_next_source_part(table, &walk); part_count++) {
        // Two tuples of an open type can have different types.
        bool is_tuple_part = walk.inline_type || is_open_tuple_kind(find_julia_part((const TypeDescription *)table[walk.type])->kind);
        if (!type && (is_tuple_part || walk.type != last_type)) add_element_value(table, &found, take_source_part(table, &walk));
        last_type = walk.type;
    }
    if (!type) type = part_count ? make_vector_type(table, find_element_type(table, &found, types)) : empty;
    const TypeDescription *description = (const TypeDescription *)table[type];
    int64_t element = find_julia_part(description)->count;
    bool holds_objects = holds_address(find_julia_part((const TypeDescription *)table[element]));
    mark_type(table, type);
    Array *array = make_undefined_array(table, type, part_count, description->size, NULL);
    char *place = array->elements;
    for (SourceWalk walk = start; find_next_source_part(table, &walk); place += description->size) {
        if (walk.type == element && !walk.inline_type && !holds_objects) memcpy(place, walk.value, description->size);
        else write_open_value(table, element, place, convert_part(table, element, take_source_part(table, &walk), types));
    }
    return array;
}
