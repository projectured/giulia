# The functions of the library for each collection whose items a loop computes, such as `take(items, 2)` and a rule without brackets, and `intersect`, which takes two collections of different
# kinds. Stock Julia runs the same calls.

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
    "return string(isempty((1, 2)), isempty(()), isempty(5), isempty('a'), isempty((a = 1,)), isempty(x for x in (1, 2.5)), isempty(x for x in (1, 2.5) if x > 3), isempty(x for x in 3), isempty(open_value(())))"]

const COMPUTED_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    """

@testset "the functions for a collection whose items a loop computes" begin
    @test compare_bodies(COMPUTED_LIBRARY, COMPUTED_FUNCTIONS, COMPUTED_BODIES; julia_head = "using Base.Iterators: take, drop, flatten, countfrom, partition\n") == []
end

const COMMON_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    # The keys of a set have another order in Julia.
    function describe_common(items::I, others::J)::String where {I, J}
        found = intersect(items, others)
        if found isa AbstractSet
            return string("a set ", sort(collect(found)))
        end
        return string(typeof(found), " ", found)
    end
    """
const COMMON_ITEMS = ["[3, 1, 2, 3, 1]", "[5, 3, 3, 1]", "Int[]", "(1, 3, 1)", "(2, 2)", "(7,)", "Set([3, 5])", "Set(Int[])", "1:3", "2:9", "6:4"]
const COMMON_PAIRS = [
    [(items, others) for items in COMMON_ITEMS for others in COMMON_ITEMS];
    [("3:-1:1", others) for others in COMMON_ITEMS if !contains(others, ":")];
    [(items, "2:3:20") for items in COMMON_ITEMS if !contains(items, ":")];
    [("(:open, :close)", "(:close, :value)"), ("[\"a\", \"b\"]", "(\"b\",)"), ("('a', 'b')", "['b', 'c']"), ("Any[1, \"a\", nothing, 1]", "(1, 2)"), ("(1, 2)", "Any[1, \"a\", nothing, 1]"),
     ("[1, 2]", "Union{Nothing,Int}[2, nothing]"), ("[1.0, NaN, -0.0, NaN]", "[NaN, 0.0, 1.0]"), ("(0.0, 1.0)", "Set([-0.0, 1.0])"),
     ("open_value([1, 2, 3])", "open_value((3, 1))"), ("open_value(1:5)", "open_value(3:7)"), ("open_value(Set([1, 2]))", "[2]"), ("open_value((:a, :b))", "[:b]")]]

# Each pair of types has machine code of its own, and one program with all pairs needs 3,500 MB. So two programs share the pairs, and the memory of the first one is free before the second one starts.
@testset "the common items of two collections" begin
    for pairs in (COMMON_PAIRS[1:2:end], COMMON_PAIRS[2:2:end])
        GC.gc()
        @test compare_bodies(COMPUTED_LIBRARY, COMMON_FUNCTIONS, ["return describe_common($items, $others)" for (items, others) in pairs]) == []
    end
end
