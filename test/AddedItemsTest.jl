# `append!`, `prepend!` and `pushfirst!` with the items of each collection that a loop takes: a set, a dictionary, a text, a range, a loop of the library and an own type of the program. Stock Julia runs the same
# calls with its own functions.

load_helpers("LibraryCalls")

const ADDED_ITEMS_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "codeunits.gl", "eachsplit.gl")

const ADDED_ITEMS_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    # A list of the program that is no `AbstractVector`, as the `CellVector` of ProjecturEd.
    struct OwnItems{T}
        items::Vector{T}
    end
    function Base.length(own::OwnItems{T})::Int where {T}
        return length(own.items)
    end
    function Base.iterate(own::OwnItems{T}, place::Int = 1)::Union{Nothing,Tuple{T,Int}} where {T}
        if place > length(own.items)
            return nothing
        end
        return (own.items[place], place + 1)
    end
    # The text of a call or of its exception, and the array after it.
    function describe_change(change::Function, items::Vector{T})::String where {T}
        outcome = ""
        try
            outcome = string(change(items) === items)
        catch exception
            outcome = string(typeof(exception))
        end
        return string(outcome, " ", typeof(items), " ", items)
    end
    """

const ADDED_COLLECTIONS = ["OwnItems([3, 4])", "OwnItems(Int[])", "OwnItems(Any[5, \"a\"])", "Set([7])", "Dict(1 => 2)", "keys(Dict(1 => 2))", "values(Dict(1 => 2))", "\"aé\"", "2:4", "9:-3:1",
                           "eachsplit(\"a b\")", "codeunits(\"ab\")", "(a = 1, b = 2)", "(1, 2.0)", "()", "[1, 2]", "[1.0, 2.5]", "Any[1, nothing]", "view([1, 2, 3], 2:3)", "8", "2.5", "'x'", "1 => 2", ":a"]
write_addition(call, items) = "items = $items\nresult = $call\nreturn string(result === items, \" \", typeof(items), \" \", items)"
# An item that does not fit into an array of the type `Int` throws, and the text also has the items that then stand in the array.
const ADDING_BODIES = [["return describe_change(items -> $name(items, $others), Int[1, 2, 3])" for name in ("append!", "prepend!") for others in ADDED_COLLECTIONS];
                       [write_addition("$name(items, $(replace(form, "COLLECTION" => others)))", "Any[1, \"b\"]") for name in ("append!", "prepend!") for form in ("COLLECTION", "open_value(COLLECTION)") for others in ADDED_COLLECTIONS if others != ":a"]]
const SEVERAL_CALLS = ["append!(items, [4], (5, 6))", "append!(items, Set([4]), OwnItems([5]), 6:7)", "prepend!(items, [4], (5, 6))", "prepend!(items, Set([4]), OwnItems([5]), 6:7)", "prepend!(items, [4], [5], [6], [7])",
                       "pushfirst!(items, 4, 5)", "pushfirst!(items, 4, 5, 6)", "pushfirst!(items, 4, 5, 6, 7)", "append!(items, items)", "prepend!(items, items)"]
const SEVERAL_BODIES = [
    [write_addition(call, items) for items in ("Int[1, 2, 3]", "Float64[0.5]", "Any[]") for call in SEVERAL_CALLS];
    ["return describe_change(items -> $call, Int[1, 2, 3])" for call in ("pushfirst!(items, 1, 2.5)", "pushfirst!(items, open_value(4), open_value(\"a\"))", "prepend!(items, [4], Any[\"a\"], [5])")];
    [write_addition("$name(items, $others)", items) for name in ("append!", "prepend!") for (items, others) in (("Char['a']", "\"bé\""), ("String[\"a\"]", "[\"b\"]"), ("Vector{Int}[[1]]", "OwnItems([[2], [3]])"),
        ("Union{Int,Nothing}[1]", "OwnItems(Union{Int,Nothing}[nothing, 2])"), ("Pair{Int,Int}[]", "Dict(1 => 2)"), ("Int[]", "keys(Dict(1 => 2))"))]]

# Two programs, because one program with all bodies needs more memory than a test file can have.
@testset "the items of each collection come to the end of an array, or before its first item" begin
    for bodies in (ADDING_BODIES, SEVERAL_BODIES)
        @test compare_bodies(ADDED_ITEMS_LIBRARY, ADDED_ITEMS_FUNCTIONS, bodies) == []
    end
end
