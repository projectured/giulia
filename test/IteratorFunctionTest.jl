# The loops of the library that take their items from another collection: `take`, `drop`, `flatten`, `countfrom` and `partition`, which Julia has in the module `Base.Iterators`, and `foreach` with each
# collection. Stock Julia runs the same calls with its own functions.

load_helpers("LibraryCalls")

const LOOP_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "codeunits.gl", "eachsplit.gl")

const LOOP_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    # The first items of a collection, which can be without an end.
    function describe_loop(items::I)::String where {I}
        parts = Any[]
        for item in items
            push!(parts, item)
            if length(parts) > 9
                break
            end
        end
        return string(parts)
    end
    function describe_visits(items::I)::String where {I}
        visits = Any[]
        foreach(item -> push!(visits, item), items)
        return string(visits)
    end
    function describe_pairs(items::I, others::J)::String where {I, J}
        visits = Any[]
        foreach((item, other) -> push!(visits, (item, other)), items, others)
        return string(visits)
    end
    """

const LOOP_ITEMS = ["[1, 2, 3, 4, 5]", "Any[1, \"a\", nothing]", "(1, \"b\", 2.5)", "\"aéb\"", "Int[]", "Dict(1 => 2)", "values(Dict(1 => 2))", "Set([4])", "2:3:20", "open_value([1, 2])"]
const PARTITION_ITEMS = ["[1, 2, 3, 4, 5]", "1:5", "eachindex([1, 2, 3])", "Int[]", "[\"a\", \"b\"]", "2:2:8"]
const LOOP_CALLS = [
    ["$name($items, -1)" for name in ("take", "drop") for items in LOOP_ITEMS];
    ["flatten($items)" for items in ("[[1, 2], Int[], [3]]", "([1], \"ab\", (2.5, nothing))", "Any[[1], (2, 3), \"\"]", "Vector{Int}[]", "(values(Dict(1 => [7])), [[8], [9]])", "open_value([[1], [2]])", "[Int[], Int[]]", "\"ab\"")];
    ["countfrom()", "countfrom(5)", "countfrom(5, -2)", "take(countfrom(3), 2)", "take(drop([1, 2, 3, 4], 1), 2)", "flatten(take([[1], [2], [3]], 2))"];
    ["partition($items, 0)" for items in PARTITION_ITEMS]]
"A body that makes a loop with each count, so the program has fewer functions."
write_count_body(name, items, counts) = "result = \"\"\nfor count in $counts\n    result = string(result, describe_loop($name($items, count)), \"|\")\nend\nreturn result"
const COUNT_BODIES = [[write_count_body(name, items, "[0, 1, 2, 9]") for name in ("take", "drop") for items in LOOP_ITEMS]; [write_count_body("partition", items, "[1, 2, 5, 7]") for items in PARTITION_ITEMS]]
const VISIT_ITEMS = ["[1, 2]", "(1, \"a\")", "\"aé\"", "values(Dict(1 => \"x\"))", "keys(Dict(1 => \"x\"))", "Dict(1 => \"x\")", "Set([3])", "1:3", "open_value([1, 2])", "open_value((1, \"a\"))", "open_value(values(Dict(1 => \"x\")))", "()",
                     "codeunits(\"ab\")", "eachsplit(\"a b\")", "(a = 1, b = 2)"]
const LOOP_BODIES = [
    "entries = Dict{String,Vector{Int}}()\npush!(get!(Vector{Int}, entries, \"a\"), 1)\npush!(get!(Vector{Int}, entries, \"a\"), 2)\nreturn string(entries[\"a\"], length(entries))",
    "return string(length(partition([1, 2, 3], 2)))",
    # The functions for each collection whose items a loop computes.
    "return string(collect(take([1, 2, 3], 2)), sum(drop([1, 2.5, 3], 1)), first(flatten([[4], [5]])), last(flatten([[4], [5, 6]])), collect(flatten([1, 2.5])), collect(flatten(3)), unique(flatten([[1, 2], [1]])), join(take(\"aéb\", 2), \"-\"))",
    "return string(any(isodd, drop([1, 2], 1)), count(isodd, take(countfrom(), 5)), isempty(drop([1], 1)), 3 in flatten([[1], [3]]), maximum(length, partition([1, 2, 3], 2)), foldl(-, take(countfrom(2), 3)))",
    # The type of the items comes from the collection behind the loop, and it gives the sum of no items.
    "return string(eltype(take([1, 2], 1)), eltype(drop([2.5], 1)), eltype(flatten([[\"a\"]])), eltype(countfrom(1)), eltype(typeof(take(drop([true], 0), 1))), eltype(flatten(Any[1])), eltype(open_value(take([1], 1))))",
    "return string(eltype(x for x in [1] if x > 1), eltype(x for x in [1]), sum(take(Int[], 2)), sum(flatten([Float64[]])), sum(x for x in drop([UInt8(3)], 1) if x > 1))",
    "return string(isempty((1, 2)), isempty(()), isempty(5), isempty('a'), isempty((a = 1,)), isempty(x for x in (1, 2.5)), isempty(x for x in (1, 2.5) if x > 3), isempty(x for x in 3), isempty(open_value(())))"]

# Two programs, because one program with all bodies needs almost the largest memory of a test file.
@testset "loops over the items of another collection" begin
    loops = [["return describe_loop($call)" for call in LOOP_CALLS]; COUNT_BODIES; LOOP_BODIES]
    visits = [["return describe_visits($items)" for items in VISIT_ITEMS]; ["return describe_pairs($items, $others)" for (items, others) in zip(VISIT_ITEMS, circshift(VISIT_ITEMS, 1))]]
    for bodies in (loops, visits)
        @test compare_bodies(LOOP_LIBRARY, LOOP_FUNCTIONS, bodies; julia_head = "using Base.Iterators: take, drop, flatten, countfrom, partition\n") == []
    end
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

@testset "the common items of two collections" begin
    @test compare_bodies(LOOP_LIBRARY, COMMON_FUNCTIONS, ["return describe_common($items, $others)" for (items, others) in COMMON_PAIRS]) == []
end
