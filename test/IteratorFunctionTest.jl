# The loops of the library that take their items from another collection: `take`, `drop`, `flatten`, `countfrom` and `partition`, which Julia has in the module `Base.Iterators`, and `foreach` with each
# collection. Stock Julia runs the same calls with its own functions.

load_helpers("LibraryCalls")

const LOOP_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "codeunits.gl", "eachsplit.gl")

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
const LOOP_CALLS = [
    ["take($items, $count)" for items in LOOP_ITEMS for count in (0, 1, 2, 9, -1)];
    ["drop($items, $count)" for items in LOOP_ITEMS for count in (0, 1, 9, -1)];
    ["flatten($items)" for items in ("[[1, 2], Int[], [3]]", "([1], \"ab\", (2.5, nothing))", "Any[[1], (2, 3), \"\"]", "Vector{Int}[]", "(values(Dict(1 => [7])), [[8], [9]])", "open_value([[1], [2]])", "[Int[], Int[]]", "\"ab\"")];
    ["countfrom()", "countfrom(5)", "countfrom(5, -2)", "take(countfrom(3), 2)", "take(drop([1, 2, 3, 4], 1), 2)", "flatten(take([[1], [2], [3]], 2))"];
    ["partition($items, $count)" for items in ("[1, 2, 3, 4, 5]", "1:5", "eachindex([1, 2, 3])", "Int[]", "[\"a\", \"b\"]", "2:2:8") for count in (0, 1, 2, 5, 7)]]
const VISIT_ITEMS = ["[1, 2]", "(1, \"a\")", "\"aé\"", "values(Dict(1 => \"x\"))", "keys(Dict(1 => \"x\"))", "Dict(1 => \"x\")", "Set([3])", "1:3", "open_value([1, 2])", "open_value((1, \"a\"))", "open_value(values(Dict(1 => \"x\")))", "()",
                     "codeunits(\"ab\")", "eachsplit(\"a b\")", "(a = 1, b = 2)"]
const LOOP_BODIES = [
    "entries = Dict{String,Vector{Int}}()\npush!(get!(Vector{Int}, entries, \"a\"), 1)\npush!(get!(Vector{Int}, entries, \"a\"), 2)\nreturn string(entries[\"a\"], length(entries))",
    "return string(length(partition([1, 2, 3], 2)))"]

@testset "loops over the items of another collection" begin
    bodies = [["return describe_loop($call)" for call in LOOP_CALLS]; ["return describe_visits($items)" for items in VISIT_ITEMS];
              ["return describe_pairs($items, $others)" for (items, others) in zip(VISIT_ITEMS, circshift(VISIT_ITEMS, 1))]; LOOP_BODIES]
    @test compare_bodies(LOOP_LIBRARY, LOOP_FUNCTIONS, bodies; julia_head = "using Base.Iterators: take, drop, flatten, countfrom, partition\n") == []
end
