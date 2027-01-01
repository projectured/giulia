# The lists with a type that only the run knows: `kind[a, b]` with a type in a variable, and `T[f(x) for x in items]` in a general code. Each call is compared with stock Julia.

load_helpers("CallComparison", "LibraryCalls")

"Functions that make such lists."
const TYPE_LISTS = """
    function open_value(value)::Any
        return value
    end
    abstract type Item end
    struct Label <: Item
        text::String
    end
    struct Price
        size::Float64
    end
    Base.convert(::Type{Price}, value::Int) = Price(Float64(value))
    struct Box{T}
        value::T
    end
    make_pair(kind, a, b) = kind[a, b]
    make_pair_of_type(kind::Type, a, b) = kind[a, b]
    make_pair_of_value(value, a, b) = typeof(value)[a, b]
    make_known(a::T, b) where {T} = T[a, b]
    make_single(kind, a) = kind[a]
    make_long(kind, a) = kind[a, a, a, a, a, a, a, a, a, a, a, a, a, a]
    function list_same(items::Vector{T}) where {T}
        return T[item for item in items]
    end
    function list_part(items::Vector{T}) where {T}
        return T[item for (index, item) in enumerate(items) if index != 2]
    end
    function list_double(items::Vector{T}) where {T}
        return T[index == 1 ? item : other for item in items for (index, other) in enumerate(items)]
    end
    function list_lists(items::Vector{T}) where {T}
        return (Vector{T}[T[item] for item in items], Box{T}[Box{T}(item) for item in items])
    end
    function list_in_closure(items::Vector{T}) where {T}
        action = count -> T[item for (index, item) in enumerate(items) if index <= count]
        return (action(1), action(length(items)))
    end
    function list_of_list(items::Vector{T}) where {T}
        return (T[item for item in T[other for other in items]], length(T[item for item in items]), [T[item for item in items] for index in 1:2])
    end
    function list_by_condition(items::Vector{T}, is_empty) where {T}
        values = is_empty ? T[] : T[item for item in items]
        if length(values) > 0 && length(T[item for item in items]) > 1
            push!(values, items[1])
        end
        return values
    end
    function list_changed(first::T, items) where {T}
        return T[item for item in items]
    end
    function list_in_order(items::Vector{T}, others) where {T}
        text = ""
        try
            values = T[(text = string(text, "<", other, ">"); other) for other in others]
            return (text, values)
        catch exception
            return (text, nameof(typeof(exception)))
        end
    end
    """

"A type and two elements."
const PAIRS_OF_TYPES = [
    "Int" => "1, 2", "Int" => "1.0, 2", "Int" => "1.5, 2", "Int" => "\"a\", 2", "Float64" => "1, 2", "Any" => "1, \"a\"", "Union{Int,String}" => "1, \"a\"", "Union{Nothing,Int}" => "nothing, 2",
    "Label" => "Label(\"a\"), Label(\"b\")", "Item" => "Label(\"a\"), Label(\"b\")", "Item" => "Label(\"a\"), 1", "Vector{Int}" => "[1], Int[]", "Vector{Float64}" => "[1], [2.5]", "Box{Int}" => "Box{Int}(1), Box{Int}(2)",
    "Box{Int}" => "Box{Int}(1), Box{String}(\"a\")", "Price" => "1, Price(2.5)", "Price" => "1, 2.5"]

const ELEMENT_CALLS = [
    ["make_pair($(is_open ? "open_value($kind)" : kind), $values)" for is_open in (false, true) for (kind, values) in PAIRS_OF_TYPES];
    "make_pair_of_type(Int, 1, 2)"; "make_pair_of_type(open_value(Int), 1, 2.0)"; "make_pair_of_value(open_value(1), 2, 3)"; "make_pair_of_value(open_value(1.5), 2, 3)"; "make_known(open_value(1), 2)"; "make_known(1, 2)";
    "make_known(open_value(\"a\"), \"b\")"; "make_known(open_value(\"a\"), 1)"; "make_single(open_value(Int), 1)"; "make_single(open_value(Int), 1.5)"; "make_long(open_value(Int), 1)"; "make_long(open_value(Float64), 1)";
    # A value that is no type has the index of the language.
    "make_single(open_value([7, 8]), 2)"; "make_single(open_value([7, 8]), 3)"; "make_single(open_value((7, 8)), 2)"; "make_single(open_value(\"ab\"), 2)"; "make_single(open_value(Dict(1 => 2)), 1)";
    "make_single(open_value(Label(\"a\")), 1)"]

const RULE_LISTS = ["[1, 2, 3]", "[1]", "Int[]", "[\"a\", \"b\"]", "[1.5, 2.5]", "[Label(\"a\"), Label(\"b\")]", "Any[1, \"a\"]", "[[1], Int[]]", "Union{Nothing,Int}[nothing, 2]", "[Box{Int}(1), Box{Int}(2)]"]
const RULE_CALLS = [
    ["$name(open_value($items))" for name in ("list_same", "list_part", "list_double", "list_lists", "list_of_list") for items in RULE_LISTS];
    ["$name($items)" for name in ("list_same", "list_part", "list_double", "list_lists", "list_of_list") for items in RULE_LISTS[1:3:end]];
    ["list_in_closure(open_value($items))" for items in RULE_LISTS];
    ["list_by_condition(open_value($items), open_value($is_empty))" for items in RULE_LISTS for is_empty in (false, true)];
    ["list_changed(open_value($first), open_value($items))" for first in ("1", "1.5", "\"a\"", "nothing") for items in ("[1, 2]", "[1.0, 2.0]", "[1.5]", "[\"a\"]", "Any[1, \"a\"]", "Int[]", "(1, 2.0)")];
    ["list_in_order(open_value($items), open_value($others))" for items in ("[1]", "[1.5]", "[\"a\"]") for others in ("[1, 2]", "[1.0, 2.5, 3.0]", "Any[1, \"a\", 2]")]]

"The bodies for `compare_bodies`. Julia can write a type on a line of its own in the text of a `MethodError`, and it writes the closest methods behind this text."
write_list_bodies(calls) = ["value = open_value($call)\nreturn string(repr(value), \" \", typeof(value))" for call in calls]
keep_first_line(text) = replace(replace(text, " \n  " => " "), r"(MethodError: [^\n]*)\n.*"s => s"\1")

@testset "a type that only the run knows makes a list with elements" begin
    @test compare_bodies(CALL_LIBRARY, TYPE_LISTS, write_list_bodies(ELEMENT_CALLS); forget = keep_first_line) == []
end

@testset "a general code makes a list from a rule with a type that only the run knows" begin
    @test compare_bodies(CALL_LIBRARY, TYPE_LISTS, write_list_bodies(RULE_CALLS); forget = keep_first_line) == []
end
