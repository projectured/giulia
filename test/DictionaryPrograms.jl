# The library and the struct types of the small programs with a `Dict`, an `IdDict`, a `Set` or an `IdSet`.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const DICTIONARY_GROUPS = ["pair.gl", "set.gl", "joinedset.gl", "type.gl", "reference.gl", "range.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]
const DICTIONARY_LIBRARY = string(join(map(read_library_group, DICTIONARY_GROUPS), "\n"), "\n", TEXT_FUNCTIONS)

const USE_TYPES = """
    struct Place
        x::Int
    end
    struct Name
        text::String
    end
    function Base.:(==)(one::Name, other::Name)
        return lowercase(one.text) == lowercase(other.text)
    end
    function Base.hash(name::Name, seed::UInt64)::UInt64
        return hash(lowercase(name.text), seed)
    end
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    struct Bad
        x::Int
    end
    function Base.hash(value::Bad, seed::UInt64)::UInt64
        error("no hash")
    end
    struct TreeEntry
        name::String
        children::Dict{Any,TreeEntry}
    end
    mutable struct TreeFolder
        folders::IdDict{Any,TreeFolder}
        above::Union{Nothing,TreeFolder}
        shown::Set{TreeFolder}
    end
    function make_entry(depth::Int)::TreeEntry
        entry = TreeEntry(string("e", depth), Dict{Any,TreeEntry}())
        if depth > 0
            entry.children[depth] = make_entry(depth - 1)
            entry.children[string(depth)] = make_entry(depth - 1)
        end
        return entry
    end
    function count_entries(entry::TreeEntry)::Int
        count = 1
        for (key, child) in entry.children
            count = count + count_entries(child)
        end
        return count
    end
    function add_entries(key::Any, table::D)::Int where {D<:AbstractDict}
        total = 0
        for (other, value) in table
            total = total + value
        end
        for other in keys(table)
            total = total + table[other]
        end
        for value in values(table)
            total = total + value
        end
        return total
    end
    function add_items(key::Any, items::U)::Int where {U<:AbstractSet}
        total = 0
        for item in items
            total = total + item
        end
        return total
    end
    """

"A program with a function `use_1`, `use_2`, … for each body."
make_use_program(bodies) = string(USE_TYPES, "\n", join(("function use_$place(text::String)\n$body\nend\n" for (place, body) in enumerate(bodies))))
