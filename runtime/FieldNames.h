// The names by which the code of a program finds a field, for a program that changes while it runs. `Machine.c` includes this file.
//
// The lists `names` and `field_names` of the process have the names of the version of now. An older version can have code that still runs, such as a closure, and this code asks for a field by
// the name of its own version. So the table of each older version keeps the names of fields that are not those of now: for the slot `field X` the name of the field, and for the negative number of a
// type or of a block `forms Box` the names of its fields. Each search for a field asks for the names of the table of its caller.

typedef struct {
    int64_t place;
    const Text *text;
} FieldName;

typedef struct {
    char **table;
    FieldName *names;
    int64_t count, room;
} VersionTable;

// The tables of the older versions of a program that changed while it runs (`NewCode.h`). A value can go from a function of one version to that of another one, so each table has each type.
static struct {
    VersionTable *items;
    int64_t count, room;
} version_tables;

// The code of one version asks many times one after the other, so the search begins with the last answer.
static VersionTable *find_version_table(char **table) {
    static int64_t last;
    if (last < version_tables.count && version_tables.items[last].table == table) return &version_tables.items[last];
    for (int64_t index = version_tables.count - 1; index >= 0; index--) {
        if (version_tables.items[index].table != table) continue;
        last = index;
        return &version_tables.items[index];
    }
    return NULL;
}

static FieldName *find_version_name(const VersionTable *version, int64_t place) {
    for (int64_t index = 0; index < version->count; index++)
        if (version->names[index].place == place) return &version->names[index];
    return NULL;
}

// The name or the names at a place for the code of a table, when an older version has other ones than that of now. Or else NULL.
static __attribute__((noinline)) const Text *find_older_name(char **table, int64_t place) {
    const VersionTable *version = table == get_called_program()->table ? NULL : find_version_table(table);
    const FieldName *name = version ? find_version_name(version, place) : NULL;
    return name ? name->text : NULL;
}

// The name of the field of a slot `field X`, or NULL in a process that does not have it.
static inline const Text *get_slot_field(char **table, int64_t slot) {
    const Text *older = version_tables.count ? find_older_name(table, slot) : NULL;
    return older ? older : get_machine(table)->names[slot];
}

static int64_t get_names_place(int64_t type);

static const Text *get_field_names(char **table, int64_t type) {
    Text *const *names = get_machine(table)->field_names;
    int64_t place = get_names_place(type);
    const Text *older = version_tables.count ? find_older_name(table, -place) : NULL;
    if (older) return older;
    if (!names || !names[place]) fail("the process does not have the names of the fields");
    return names[place];
}

static void keep_version_name(VersionTable *version, int64_t place, const Text *text) {
    FieldName *name = find_version_name(version, place);
    if (!name) {
        if (version->count == version->room) {
            version->room = version->room ? 2 * version->room : 8;
            version->names = reallocate(version->names, version->room * sizeof *version->names);
        }
        name = &version->names[version->count++];
        name->place = place;
    }
    name->text = text;
}
