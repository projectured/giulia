# Whether a dictionary and a set of the program, a type below `AbstractDict` or `AbstractSet`, equal other ones, and the folds, such as `maximum` and `sum`,
# of a value that has only a loop. Stock Julia runs the same calls.

load_helpers("OwnCollections")

"The three questions about two values, in both orders."
write_equality(first, second) = "a = $first; b = $second; return string(a == b, b == a, isequal(a, b), isequal(b, a), hash(a) == hash(b), hash(a, UInt64(7)) == hash(b, UInt64(7)))"
const EQUAL_PAIRS = [
    ("make_table(:a => 1, :b => 2)", "make_table(:b => 2, :a => 1)"), ("make_table(:a => 1)", "make_table(:a => 2)"), ("make_table(:a => 1)", "make_table(:b => 1)"),
    ("make_table(:a => 1)", "make_table(:a => 1, :b => 2)"), ("make_table(:a => 1, :b => 2)", "Dict(:b => 2, :a => 1)"), ("make_table(:a => 1)", "Dict(:a => 1.0)"),
    ("make_table(:a => 1)", "Dict(:a => 2)"), ("make_table(1 => 2)", "Dict(1.0 => 2.0)"), ("make_table(:a => 1)", "IdDict(:a => 1)"), ("Dict(:a => 1)", "IdDict(:a => 1)"),
    ("OwnTable(Dict{Int,Int}())", "OwnTable(Dict{String,Any}())"), ("OwnTable(Dict{Int,Int}())", "Dict{Any,Any}()"), ("make_table(:a => 0.0)", "make_table(:a => -0.0)"),
    ("make_table(:a => NaN)", "make_table(:a => NaN)"), ("make_table(:a => NaN)", "Dict(:a => NaN)"), ("make_table(NaN => 1)", "make_table(NaN => 1)"),
    ("make_table(:a => make_table(1 => 2))", "make_table(:a => make_table(1 => 2))"), ("make_table(:a => make_table(1 => 2))", "Dict(:a => Dict(1 => 2))"),
    ("make_table(:a => make_table(1 => 2))", "make_table(:a => make_table(1 => 3))"), ("make_table(:a => nothing)", "make_table(:b => nothing)"),
    ("make_open(make_table(:a => 1))", "make_open(Dict(:a => 1))"), ("make_open(make_table(:a => 1))", "make_open(:a)"), ("make_open(make_table(:a => 1))", "make_open(make_set(:a))"),
    ("make_table(:a => make_open([1]))", "make_table(:a => make_open([1.0]))"), ("(make_table(:a => 1), 1)", "(make_table(:a => 1), 1)"), ("[make_table(:a => 1)]", "[Dict(:a => 1)]"),
    ("make_table(:a => 1) => 2", "make_table(:a => 1) => 2"), ("TableHolder(make_table(:a => 1))", "TableHolder(make_table(:a => 1))"),
    ("make_set(1, 2)", "make_set(2, 1)"), ("make_set(1, 2)", "make_set(1, 3)"), ("make_set(1)", "make_set(1, 2)"), ("make_set(1, 2)", "Set([2, 1])"), ("make_set(1, 2)", "Set([2.0, 1.0])"),
    ("make_set(1, 2)", "Set([1])"), ("OwnSet(Set{Int}())", "Set{String}()"), ("make_set(NaN)", "make_set(NaN)"), ("make_set(make_set(1))", "Set([Set([1])])"),
    ("make_set(1)", "IdSet{Int}([1])"), ("make_set(1)", "[1]"), ("make_open(make_set(1, 2))", "make_open(Set([1, 2]))"), ("make_open(make_set(1))", "make_open(make_set(\"a\"))"),
    ("keys(Dict(1 => 2))", "make_set(1)")]
const EQUAL_BODIES = [
    [write_equality(first, second) for (first, second) in EQUAL_PAIRS]
    write_body.(["Dict(make_table(:a => 1) => 2)[make_table(:a => 1)]", "haskey(Dict(make_table(:a => 1) => 2), Dict(:a => 1))", "haskey(Dict{Any,Int}(make_table(:a => 1) => 2), make_table(:a => 2))",
                 "length(Set([make_table(:a => 1), make_table(:a => 1), make_table(:a => 2)]))", "make_table(:a => 1) in [make_table(:a => 1)]", "make_table(:a => 1) in Any[1, Dict(:a => 1)]",
                 "length(Set(Any[make_set(1), Set([1]), 1]))", "make_table(:a => 1) != make_table(:a => 1)", "make_set(1) != make_set(2)"])
    # The same table is equal to itself for `isequal`, also with a NaN, and not for `==`.
    "a = make_table(:a => NaN); return string(a == a, isequal(a, a))"]

@testset "a dictionary and a set of the program equal those with the same entries" begin
    @test compare_bodies(CALL_LIBRARY, OWN_TYPES, EQUAL_BODIES; julia_head = "import Base: get\nusing Base: IdSet\n") == []
end

const FOLD_TYPES = """
    # A collection that has only a loop.
    struct Shelf
        sizes::Vector{Any}
    end
    function Base.iterate(shelf::Shelf, place::Int = 1)
        if place > length(shelf.sizes)
            return nothing
        end
        return (shelf.sizes[place], place + 1)
    end
    # A list whose length has an open type.
    struct Pool <: AbstractVector{Int}
        places::Vector{Int}
        count::Any
    end
    function Base.length(pool::Pool)
        return pool.count
    end
    function Base.getindex(pool::Pool, place::Int)::Int
        return pool.places[place]
    end
    function describe_calls(calls)::String
        texts = String[]
        for call in calls
            try
                result = call()
                push!(texts, string(result, " ", typeof(result)))
            catch exception
                push!(texts, string(typeof(exception)))
            end
        end
        return join(texts, "; ")
    end
    function describe_folds(items::I)::String where {I}
        return describe_calls(Any[
            () -> maximum(items), () -> minimum(items), () -> maximum(size -> 2 * size, items), () -> minimum(size -> 2 * size, items), () -> maximum(size -> 2 * size, items; init = 7),
            () -> extrema(items), () -> extrema(size -> -size, items), () -> sum(items), () -> sum(size -> 2 * size, items), () -> sum(items; init = 1.5), () -> sum(abs, items; init = 10),
            () -> count(size -> size == 3, items), () -> any(size -> size == 3, items), () -> all(size -> size == 3, items), () -> mapreduce(size -> 2 * size, +, items), () -> mapreduce(abs, max, items),
            () -> mapreduce(abs2, -, items; init = 100), () -> reduce(-, items), () -> reduce(*, items), () -> foldl(-, items), () -> foldl(-, items; init = 1)])
    end
    function describe_flags(flags::I)::String where {I}
        return describe_calls(Any[() -> any(flags), () -> all(flags), () -> count(flags), () -> any(flag -> flag, flags), () -> all(flag -> flag, flags), () -> count(flag -> flag, flags)])
    end
    """
const FOLD_ITEMS = ["Shelf(Any[3, 5, 4])", "Shelf(Any[])", "Shelf(Any[0.1, 0.2, 0.3])", "Shelf(Any[nothing])", "Set([3])", "Set(Int[])", "values(Dict{Int,Float64}())", "()", "make_open(Shelf(Any[7, 2]))", "make_open(Set([3]))",
                    "make_open(7)", "make_open(nothing)"]
const FLAG_ITEMS = ["Shelf(Any[true, false])", "Shelf(Any[])", "Shelf(Any[1, true])", "Set([true])", "[1, 2]", "[true, true]"]
const FOLD_BODIES = [
    ["return describe_folds($items)" for items in FOLD_ITEMS]; ["return describe_flags($flags)" for flags in FLAG_ITEMS];
    ["parts = eachsplit(\"ab c\")\nreturn string(maximum(length, parts), sum(length, parts), count(==(\"c\"), parts), any(==(\"b\"), parts), all(isletter, \"ab\"), any(entry -> entry.second == 5, Dict(1 => 5)), sum(entry -> entry.first, Dict(4 => 5)))"];
    ["return string($call)" for call in ("[\"a\", \"b\", \"c\"][Pool([3, 1, 2], 2)]", "collect(Pool([3, 1], 2))", "[1, 2][Pool([2, 9], 2)[1:1]]")]]

"What stock Julia needs before the program: there, a list of an own type has its size from its length too."
const FOLD_HEAD = "import Base: get\nBase.size(items::AbstractVector) = (length(items),)\n"

@testset "the folds take each value that a loop takes" begin
    @test compare_bodies(CALL_LIBRARY * read_groups("codeunits.gl", "eachsplit.gl", "fold.gl"), OWN_TYPES * FOLD_TYPES, FOLD_BODIES; julia_head = FOLD_HEAD) == []
end
