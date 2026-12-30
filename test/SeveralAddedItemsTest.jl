# `append!`, `prepend!` and `pushfirst!` with several collections or items in one call, and with arrays of other types. Stock Julia runs the same calls with its own functions.

load_helpers("AddedItems")

const SEVERAL_CALLS = ["append!(items, [4], (5, 6))", "append!(items, Set([4]), OwnItems([5]), 6:7)", "prepend!(items, [4], (5, 6))", "prepend!(items, Set([4]), OwnItems([5]), 6:7)", "prepend!(items, [4], [5], [6], [7])",
                       "pushfirst!(items, 4, 5)", "pushfirst!(items, 4, 5, 6)", "pushfirst!(items, 4, 5, 6, 7)", "append!(items, items)", "prepend!(items, items)"]
const SEVERAL_BODIES = [
    [write_addition(call, items) for items in ("Int[1, 2, 3]", "Float64[0.5]", "Any[]") for call in SEVERAL_CALLS];
    ["return describe_change(items -> $call, Int[1, 2, 3])" for call in ("pushfirst!(items, 1, 2.5)", "pushfirst!(items, open_value(4), open_value(\"a\"))", "prepend!(items, [4], Any[\"a\"], [5])")];
    [write_addition("$name(items, $others)", items) for name in ("append!", "prepend!") for (items, others) in (("Char['a']", "\"bé\""), ("String[\"a\"]", "[\"b\"]"), ("Vector{Int}[[1]]", "OwnItems([[2], [3]])"),
        ("Union{Int,Nothing}[1]", "OwnItems(Union{Int,Nothing}[nothing, 2])"), ("Pair{Int,Int}[]", "Dict(1 => 2)"), ("Int[]", "keys(Dict(1 => 2))"))]]

@testset "the items of several collections come to the end of an array, or before its first item" begin
    @test compare_bodies(ADDED_ITEMS_LIBRARY, ADDED_ITEMS_FUNCTIONS, SEVERAL_BODIES) == []
end
