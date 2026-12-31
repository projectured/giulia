# The functions of the library for each collection whose items a loop computes, such as `take(items, 2)` and a rule without brackets. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const COMPUTED_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")

const COMPUTED_BODIES = [
    # The functions for each collection whose items a loop computes.
    "return string(collect(take([1, 2, 3], 2)), sum(drop([1, 2.5, 3], 1)), first(flatten([[4], [5]])), last(flatten([[4], [5, 6]])), collect(flatten([1, 2.5])), collect(flatten(3)), unique(flatten([[1, 2], [1]])), join(take(\"aéb\", 2), \"-\"))",
    "return string(any(isodd, drop([1, 2], 1)), count(isodd, take(countfrom(), 5)), isempty(drop([1], 1)), 3 in flatten([[1], [3]]), maximum(length, partition([1, 2, 3], 2)), foldl(-, take(countfrom(2), 3)))",
    "items = enumerate([\"a\", \"b\"])\nreturn string(items, collect(items), length(items), first(items), last(items), items.itr, eltype(items), map(((place, item),) -> string(place, item), items), Dict(items)[2])",
    "items = enumerate(Union{Nothing,Int}[1, nothing])\nreturn string(typeof(collect(items)), collect(enumerate(x for x in 1:4 if x > 2)), sum(first, enumerate(\"aéb\")), [place for (place, _) in items])",
    # `map` over a list, a rule, a text, a number, and over more than one list.
    "return string(map(x -> x + 1, [1, 2]), map(x -> x > 1 ? 0.5 : x, 1:2), map(length, [\"a\", \"bc\"]), map(x -> (x, 1), take(\"abc\", 2)), map(uppercase, \"aé\"), map(x -> x + 1, 4), map(x -> x + 1, (a = 1, b = 2)))",
    "return string(map((x, y) -> x * y, [1, 2], [3, 4, 5]), map((x, y, z) -> string(x, y, z), 1:3, \"ab\", (:c, 2.5)), map((x, y) -> x + y, (1, 2), (3, 4)), map((x, y, z) -> x + y + z, (1,), (2,), (3,)))",
    "return string(map(x -> x, Set([1])))", "return string(map(x -> x, Dict(1 => 2)))", "return string(map(x -> 1, \"ab\"))",
    # The type of the items comes from the collection behind the loop, and it gives the sum of no items.
    "return string(eltype(take([1, 2], 1)), eltype(drop([2.5], 1)), eltype(flatten([[\"a\"]])), eltype(countfrom(1)), eltype(typeof(take(drop([true], 0), 1))), eltype(flatten(Any[1])), eltype(open_value(take([1], 1))))",
    "return string(eltype(x for x in [1] if x > 1), eltype(x for x in [1]), sum(take(Int[], 2)), sum(flatten([Float64[]])), sum(x for x in drop([UInt8(3)], 1) if x > 1), mapreduce(abs, +, take([1, -2, 3], 2)))",
    "return string(isempty((1, 2)), isempty(()), isempty(5), isempty('a'), isempty((a = 1,)), isempty(x for x in (1, 2.5)), isempty(x for x in (1, 2.5) if x > 3), isempty(x for x in 3), isempty(open_value(())))",
    # The type that a collection says for its items gives the type of a dictionary, of a set and of `unique`. A rule without brackets says no type, so its values give it.
    "return string(typeof(Dict(zip(Any[1], [\"a\"]))), typeof(Dict(zip(Any[], Any[]))), typeof(Dict(zip(Int[], Any[]))), typeof(Dict(zip([1, 2], Union{Int,Nothing}[1, nothing]))), Dict(zip(\"ab\", 1:2))['b'])",
    "items = Dict(zip(Any[1, 2], [\"a\", 5]))\nitems[\"x\"] = 1\nreturn string(length(items), typeof(items))",
    "return string(typeof(Dict(enumerate(Any[1, \"a\"]))), typeof(Dict(zip(1:2, (1, \"a\")))), typeof(Dict(zip(zip([1], [2]), [3]))), typeof(Dict(open_value(zip(Any[1], [2])))), length(Dict(zip([1, 1, 2], \"abc\"))))",
    "return string(typeof(Set(zip(Any[1], [2]))), typeof(Set(enumerate([1, 2]))), typeof(unique(zip(Any[1, 1], [2, 2]))), typeof(Set(open_value(zip(Any[1], [2])))), length(unique(zip(Any[1, 1], [2, 2]))))",
    "return string(typeof(Dict(x => 1 for x in Any[1, 2])), typeof(Dict(x => 2 for x in Any[1, 2.5])), typeof(Dict((x, 2) for x in Int[])), typeof(Dict(x for x in zip(Any[1], [2]))), typeof(Set(x for x in Any[1, 2] if x > 0)))"]

const COMPUTED_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    """

@testset "the functions for a collection whose items a loop computes" begin
    @test compare_bodies(COMPUTED_LIBRARY, COMPUTED_FUNCTIONS, COMPUTED_BODIES; julia_head = "using Base.Iterators: take, drop, flatten, countfrom, partition\n") == []
end
