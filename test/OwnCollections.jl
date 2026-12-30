# The types of a dictionary and of a set of the program, with only the methods that Julia needs for them.

load_helpers("LibraryCalls")

const OWN_TYPES = """
struct OwnTable{K,V} <: AbstractDict{K,V}
    entries::Dict{K,V}
end

function Base.length(table::OwnTable)
    return length(table.entries)
end

function Base.iterate(table::OwnTable)
    return iterate(table.entries)
end

function Base.iterate(table::OwnTable, state)
    return iterate(table.entries, state)
end

function get(table::OwnTable, key, default)
    return get(table.entries, key, default)
end

struct OwnSet{T} <: AbstractSet{T}
    items::Set{T}
end

function Base.length(set::OwnSet)
    return length(set.items)
end

function Base.iterate(set::OwnSet)
    return iterate(set.items)
end

function Base.iterate(set::OwnSet, state)
    return iterate(set.items, state)
end

function Base.in(item, set::OwnSet)
    return item in set.items
end

struct TableHolder
    table::OwnTable{Symbol,Int}
end

function make_table(entry)
    return OwnTable(Dict(entry))
end

function make_table(first, second)
    return OwnTable(Dict(first, second))
end

function make_set(item)
    return OwnSet(Set([item]))
end

function make_set(first, second)
    return OwnSet(Set([first, second]))
end

function make_open(value)
    return Any[value][1]
end
"""
