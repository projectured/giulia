# The library groups, the functions and the form of a call of the programs that add the items of a collection to an array, for `AddedItemsTest.jl`, `PrependedItemsTest.jl` and `SeveralAddedItemsTest.jl`.
# Each file has one program, because two of them need more memory than a test file can have.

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

write_addition(call, items) = "items = $items\nresult = $call\nreturn string(result === items, \" \", typeof(items), \" \", items)"

const ADDED_COLLECTIONS = ["OwnItems([3, 4])", "OwnItems(Int[])", "OwnItems(Any[5, \"a\"])", "Set([7])", "Dict(1 => 2)", "keys(Dict(1 => 2))", "values(Dict(1 => 2))", "\"aé\"", "2:4", "9:-3:1",
                           "eachsplit(\"a b\")", "codeunits(\"ab\")", "(a = 1, b = 2)", "(1, 2.0)", "()", "[1, 2]", "[1.0, 2.5]", "Any[1, nothing]", "view([1, 2, 3], 2:3)", "8", "2.5", "'x'", "1 => 2", ":a"]

# The calls of `append!` or `prepend!` with each collection. An item that does not fit into an array of the type `Int` throws, and the text also has the items that then stand in the array.
make_adding_bodies(name) =
    [["return describe_change(items -> $name(items, $others), Int[1, 2, 3])" for others in ADDED_COLLECTIONS];
     [write_addition("$name(items, $(replace(form, "COLLECTION" => others)))", "Any[1, \"b\"]") for form in ("COLLECTION", "open_value(COLLECTION)") for others in ADDED_COLLECTIONS if others != ":a"]]
