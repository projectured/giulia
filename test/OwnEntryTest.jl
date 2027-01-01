# The loops, the reads and the copies of a dictionary and of a set of the program: a type below `AbstractDict` or `AbstractSet`. Stock Julia runs the same calls.

load_helpers("OwnCollections")

# `PlainTable` has only `length` and `iterate`, which is enough for each call without a key.
const PLAIN_TABLE = """
struct PlainTable{K,V} <: AbstractDict{K,V}
    entries::Vector{Pair{K,V}}
end

function Base.length(table::PlainTable)
    return length(table.entries)
end

function Base.iterate(table::PlainTable)
    return iterate(table.entries)
end

function Base.iterate(table::PlainTable, state)
    return iterate(table.entries, state)
end

function make_plain()
    return PlainTable(["a" => 1, "bc" => 2])
end

function show_loops(table)
    text = ""
    for key in keys(table)
        text = string(text, key, " ")
    end
    for value in values(table)
        text = string(text, value + 1, " ")
    end
    for (key, value) in pairs(table)
        text = string(text, key, value, " ")
    end
    return text
end
"""
const READ_CALLS = [
    ["$call($table)" for table in ("make_plain()", "PlainTable(Pair{String,Int}[])") for call in
        ("show_loops", "collect", "isempty", "length", "eltype", "collect(keys", "length(keys", "isempty(keys", "eltype(keys", "keys", "collect(values", "length(values", "isempty(values", "eltype(values",
         "values", "collect(pairs", "sort(collect(keys", "length(Set(keys")];
    ["$call(make_open(make_plain()))" for call in ("show_loops", "collect", "collect(keys", "collect(values", "collect(pairs")];
    ["(:a => NaN) in make_table(:a => NaN)", "first(:a => 1)", "last(:a => \"b\")", "last(make_open(:a => 2))", "2 in values(make_plain())", "3 in values(make_plain())", "issubset(keys(make_plain()), Set([\"a\", \"bc\"]))", "keys(make_plain()) == Set([\"a\", \"bc\"])", "keys(make_plain()) == Set([\"a\"])",
     "hash(keys(make_plain())) == hash(Set([\"a\", \"bc\"]))", "union(Set([\"a\"]), keys(make_plain())) == Set([\"a\", \"bc\"])", "setdiff(keys(make_plain()), [\"a\"])", "intersect(Set([\"a\", \"x\"]), keys(make_table(\"a\" => 1)))",
     "Dict(make_plain()) == Dict(\"a\" => 1, \"bc\" => 2)", "filter(entry -> entry.second > 1, make_plain())", "filter(entry -> last(entry) > 1, make_open(make_plain()))"];
    [replace(call, "%" => table) for table in ("make_table(:a => 1, :b => 2)", "make_open(make_table(:a => 1, :b => 2))") for call in
        ("haskey(%, :a)", "haskey(%, :c)", "haskey(%, 1)", ":a in keys(%)", ":c in keys(%)", "(:a => 1) in %", "(:b => 1) in %", "(:c => 1) in %",
         "%[:a]", "%[:c]", "get(%, :c, 7)")];
    [replace(call, "%" => set) for set in ("make_set(:a, :b)", "make_open(make_set(:a, :b))") for call in
        ("isempty(%)", "length(collect(%))", "typeof(collect(%))", ":a in collect(%)", "Set(%) == Set([:a, :b])", "union(%, [:c]) == Set([:a, :b, :c])", "union(%, %) isa Set{Symbol}",
         "issubset(%, Set([:a]))", "issubset(%, make_set(:b, :a))", "issubset(make_set(:a), %)")]]

"Close the brackets that a call of the list leaves open."
close_brackets(call) = call * ")"^(count(==('('), call) - count(==(')'), call))

@testset "the keys, the values and the entries of a dictionary and of a set of the program are those of stock Julia" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("iterator.gl", "joinedset.gl"), OWN_TYPES * PLAIN_TABLE, write_body.(close_brackets.(READ_CALLS)); julia_head = "import Base: get\n") == []
end
