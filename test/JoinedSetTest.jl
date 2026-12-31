# The type of the keys of a set that comes from a set and another collection, for `union`, `intersect`, `setdiff` and `symdiff`. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const JOINED_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "joinedset.gl", "generator.gl", "fold.gl", "missing.gl")

const JOINED_FUNCTIONS = """
    struct OwnSet{T} <: AbstractSet{T}
        items::Vector{T}
    end
    function Base.length(set::OwnSet)::Int
        return length(set.items)
    end
    function Base.iterate(set::OwnSet{T}, place::Int = 1)::Union{Nothing,Tuple{T,Int}} where {T}
        return place > length(set.items) ? nothing : (set.items[place], place + 1)
    end
    function Base.in(item::X, set::OwnSet)::Bool where {X}
        return any(other -> isequal(other, item), set.items)
    end
    function open_value(value)::Any
        return value
    end
    # The keys of a set have another order in Julia.
    function describe_set(set)::String
        return string(typeof(set), " ", join(sort([repr(item) for item in set]), " "))
    end
    """
"A pair for each kind of the second collection, and one for each kind of set with two other types."
const JOINED_PAIRS = [
    [("Set([1, 2])", items) for items in ("[2.0, 2.5]", "[\"a\", \"c\"]", "Float64[]", "(2.5, 3)", "[missing, 1]", "()", "(1, \"a\")", "\"ab\"", "2:2:6", "2 => 2.5", "(a = 2, b = 3)", "keys(Dict(2.0 => 3))", "OwnSet([2.5])")];
    [("IdSet{Int}([1, 2])", items) for items in ("[2.0, 2.5]", "[true]", "Set([2, 7])", "()")];
    [("IdSet{Tuple{Int}}([(1,)])", "[(1.5,)]")];
    [(first, "[2.5, 2.0]") for first in ("Set(Any[1, \"a\"])", "Set(Int[])", "keys(Dict(2 => 1))", "OwnSet([1, 2])", "Set(Union{Int,Nothing}[2, nothing])")]]

const JOINED_CALLS = [
    ["$name($first, $items)" for name in ("union", "intersect", "symdiff") for (first, items) in JOINED_PAIRS];
    ["$name(open_value($first), open_value($items))" for name in ("union", "intersect", "symdiff") for (first, items) in JOINED_PAIRS[1:5:end]];
    ["setdiff($first, $items)" for (first, items) in JOINED_PAIRS[1:5:end]];
    # A set that changes keeps the type of its keys.
    ["$name(Set([1, 2]), $items)" for name in ("union!", "intersect!", "setdiff!", "symdiff!") for items in ("[2.0, 3.0]", "[2.5]", "Set([2.0])", "[2, 2, 3, 3]", "()")]]

# Two lists that are equal are two keys of an `IdSet`.
const LIST_KEYS = """
    list = [5]
    other = [5]
    set = IdSet{Vector{Int}}([list, other])
    return string(length(intersect(set, [list, other])), length(union(set, [list, [5]])), length(symdiff(set, [list])), length(setdiff(set, [list])))"""

# The keys of an `IdSet` stay as they are, so a new type must be above both types. Julia finds one for each pair of types, and Giulia stops with a reason.
const UNKNOWN_JOINS = [
    "return describe_set(union(IdSet{Vector{Int}}([[1]]), [[1.5]]))" => "the nearest type above Vector{Int64} and Vector{Float64} is not in the library yet",
    "return describe_set(union(IdSet{Pair{Int,Int}}([1 => 2]), [1 => 2.5]))" => "the nearest type above Pair{Int64, Int64} and Pair{Int64, Float64} is not in the library yet"]

@testset "the type of the keys of a set from two collections" begin
    differences = compare_bodies(JOINED_LIBRARY, JOINED_FUNCTIONS, [["return describe_set($call)" for call in JOINED_CALLS]; LIST_KEYS; first.(UNKNOWN_JOINS)])
    reasons = [body => (Giulia.stopped, reason) for (body, reason) in UNKNOWN_JOINS]
    @test [body => (outcome, text) for (body, (_, outcome, text)) in differences] == [reasons; reasons]
end
