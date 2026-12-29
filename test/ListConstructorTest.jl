# Calls of constructors with types in braces, `Box{Int}(items...)`: constructors that take each number of values or have default values, and calls with a list. Each run is compared with
# stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const CONSTRUCTORS_START = TEXT_FUNCTIONS * """
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    """

show_calls(calls) = ["string($call)" for call in calls]

"The errors of a method `f` with one call, beside some methods."
find_body_errors(body, methods) = [message for (_, _, message) in find_errors(ask_about(CONSTRUCTORS_START * methods * "function f(x::Int)\n    return $body\nend\n"))]

"The ends of calls that stop the run, with their texts. No `catch` takes such an end."
function find_stops(methods, calls)
    text, runs = make_call_program(CONSTRUCTORS_START * methods, show_calls(calls))
    results = run_calls(compile_program(text), runs)
    @test all(result -> result.outcome == Giulia.stopped, results)
    return [result.text for result in results]
end

# In the struct and outside.
const CONSTRUCTOR_METHODS = """
    struct Frame{A, B}
        first::A
        second::B
    end
    function Frame(first)
        return Frame(first, "none")
    end
    function Frame{Int,String}(items...)
        return Frame(items...)
    end
    # In the struct, with a type parameter.
    struct Shelf{T}
        cells::Vector{T}
        function Shelf{T}(cells...) where {T}
            items = T[]
            for cell in cells
                push!(items, cell)
            end
            return new(items)
        end
    end
    # In the struct, for one type.
    struct Count{T}
        value::T
        function Count{Int}(items::Int...)
            return new{Int}(length(items))
        end
    end
    # Beside methods with a fixed count of values and with default values.
    struct Span{T}
        first::T
        count::Int
    end
    function Span{Int}(first::Int, others::Int...)
        return Span(first, 1 + length(others))
    end
    function Span{Int}(first::Int, count::Int)
        return Span(first, 100 + count)
    end
    function Span{String}(first::Int, count::Int = 7)
        return Span(string(first), count)
    end
    function Span{Float64}(; count::Int = 2)
        return Span(1.5, count)
    end
    function Span{Bool}(items...; more::Int = 5)
        return Span(length(items) > 1, length(items) + more)
    end
    function fill_shelf(value::T, other) where {T}
        return Shelf{T}(value, other)
    end
    function fill_shelf(value::T) where {T}
        return Shelf{T}(value)
    end
    function fill_type(::Type{T}, value) where {T}
        return Shelf{T}(value, value, value)
    end
    function has_shelf(value)
        return hasmethod(fill_shelf, Tuple{typeof(value)})
    end
    function make_empty(::Type{T}) where {T}
        return Shelf{T}()
    end
    function fill_frame(items...)
        return Frame{Int,String}(items...)
    end
    """

const CONSTRUCTOR_CALLS = [
    "Frame{Int,String}(1).second", "Frame{Int,String}(\"a\").first", "Frame{Int,String}()", "Frame{Int,String}(1, 2, 3)", "Frame{Int,String}(hide(1)).second",
    "Frame{Int,String}(1, hide(2)).second", "Frame{Int,Int}(1, 2).second", "Frame{Int,String}([3]...).second", "Frame{Int,String}((hide(1), 2)...).second",
    "fill_frame(1).second", "fill_frame(hide(1)).second", "fill_frame(1, 2, 3)", "fill_frame()", "Shelf{Int}().cells", "Shelf{Int}(1).cells", "Shelf{Int}(1, 2, 3).cells",
    "Shelf{String}(\"a\", \"b\").cells", "Shelf{Int}(\"a\").cells", "Shelf{Any}(1, \"a\").cells", "Shelf{Int}(hide(1), 2).cells",
    "Shelf{Int}(hide(1), hide(\"a\")).cells", "Shelf{Int}((1, 2)...).cells", "fill_shelf(1).cells", "fill_shelf(1, 2).cells", "fill_shelf(\"a\", 2).cells",
    "fill_shelf(hide(1), 2).cells", "fill_shelf(hide(\"a\"), \"b\").cells", "fill_shelf(hide(1), \"b\").cells", "fill_type(Int, 1).cells",
    "fill_type(String, \"a\").cells", "fill_type(Any, hide(1)).cells", "fill_type(typeof(hide(1)), 4).cells", "fill_type(Int, \"a\").cells", "make_empty(String).cells",
    "make_empty(typeof(hide(1))).cells", "Count{Int}().value", "Count{Int}(1).value", "Count{Int}(1, 2, 3).value", "Count{Int}(hide(1), hide(2)).value",
    "Span{Int}(1).count", "Span{Int}(1, 2).count", "Span{Int}(1, 2, 3).count", "Span{Int}(hide(1), hide(2)).count", "Span{Int}(hide(1)).count",
    "Span{Int}(hide(1), 2, hide(3)).count", "Span{String}(4).first", "Span{String}(4, 5).count", "Span{String}(hide(4)).count", "Span{String}(\"a\", 5).count",
    "Span{Float64}().count", "Span{Float64}(; count = 8).count", "Span{Bool}().count", "Span{Bool}(1, 2, 3).count", "Span{Bool}(1; more = 1).count",
    "Span{Bool}(hide(1), 2; more = hide(3)).count", "hasmethod(fill_shelf, Tuple{Int,String})", "hasmethod(fill_frame, Tuple{Int,Int,Int})", "has_shelf(hide(1))",
    "has_shelf(\"a\")"]

@testset "a constructor with types in braces that takes each number of values" begin
    @test find_call_differences(CONSTRUCTORS_START * CONSTRUCTOR_METHODS, show_calls(CONSTRUCTOR_CALLS)) == []
end

# Julia takes `Frame{Int,String}(items...)` for two values, because the constructor of the struct is a method for each `Frame{A,B}`. The language does not know this rule.
const NO_WINNER = "and none of them accepts fewer types"
const CONSTRUCTOR_ERRORS = [
    "Frame{Int,String}(1, \"a\")" => "the call Frame{Int,String}(Int, String) fits Frame{Int,String}(Vararg{Any}) and Frame{Int,String}(Int, String), $NO_WINNER; write a method for " *
                                     "Frame{Int,String}(Int, String), or make one of them narrower",
    "Count{Int}(\"a\")" => "there is no Count{Int}(String); Count{Int} exists as Count{Int}(Vararg{Int})",
    "Count{String}(1)" => "there is no Count{String}(Int); Count{String} exists as Count{Int}(Vararg{Int})",
    "Shelf{Int}([1, 2]...)" => "the call of Shelf{#1}(Vararg{Any}) with a list whose count only the run knows is not in the language yet: the method has a type parameter or an argument for " *
                               "one type"]

@testset "the errors of a call of a constructor with types in braces" begin
    @test [body => found for (body, expected) in CONSTRUCTOR_ERRORS for found in [find_body_errors(body, CONSTRUCTOR_METHODS)] if found != [expected]] == []
    # The same limit for a call whose types only the run knows.
    @test only(find_stops(CONSTRUCTOR_METHODS, ["Frame{Int,String}(hide(1), hide(\"a\"))"])) == "the call Frame{Int,String}(Any, Any) fits Frame{Int,String}(Int, String) and " *
          "Frame{Int,String}(Vararg{Any}) with the types of its values, $NO_WINNER; Julia can prefer one of them, and the language does not know which one"
end

# `Crate` has only the constructor of the struct. `Shelf` and `Tray` also have methods for some types, and `Sack` has one for each type.
const LIST_CONSTRUCTORS = """
    struct Crate{T}
        value::T
        count::Int
    end
    struct Shelf{T}
        value::T
        count::Int
    end
    function Shelf{Int}(items...)
        return Shelf(0, length(items))
    end
    function Shelf{String}(items...)
        return Shelf("none", length(items))
    end
    struct Tray{T}
        value::T
        count::Int
    end
    function Tray{Int}(items...)
        return Tray(0, length(items))
    end
    # In the struct, for each type.
    struct Sack{T}
        cells::Vector{T}
        function Sack{T}(cells...) where {T}
            items = T[]
            for cell in cells
                push!(items, cell)
            end
            return new(items)
        end
    end
    function make_plain(value::T, count) where {T}
        return Crate{T}(value, count)
    end
    function make_crate(value::T, others...) where {T}
        return Crate{T}(value, others...)
    end
    function make_of_tuple(value::T, others::Tuple{Int}) where {T}
        return Crate{T}(value, others...)
    end
    function make_of_pair(value::T, count) where {T}
        return Crate{T}((value, count)...)
    end
    function make_of_type(::Type{T}, items...) where {T}
        return Crate{T}(items...)
    end
    function make_shelf(value::T, items...) where {T}
        return Shelf{T}(value, items...)
    end
    function make_sack(value::T, items...) where {T}
        return Sack{T}(value, items...)
    end
    function make_sack_of_pair(value::T, other) where {T}
        return Sack{T}((value, other)...)
    end
    function make_by_type(::Type{C}, items...) where {C}
        return C(items...)
    end
    const IntCrate = Crate{Int}
    const TextShelf = Shelf{String}
    function make_of_list(::Type{C}, items::Vector{Int}) where {C}
        return C(items...)
    end
    function make_of_numbers(::Type{C}, items::Tuple{Int,Int}) where {C}
        return C(items...)
    end
    """

const LIST_CONSTRUCTOR_CALLS = [
    "Crate{Int}([1, 2]...).count", "Crate{Int}(hide([1, 2])...).count", "Crate{Int}(hide((1, 2))...).count", "Crate{String}(hide((\"a\", 2))...).count",
    "Crate{Int}(hide((1, 2, 3))...).count", "Crate{Int}(1, hide((2,))...).count", "Crate{Int}(hide((\"a\", 2))...).count", "Crate{Int}(hide((1.0, 2))...).value",
    "Crate{Int}(Any[1, 2]...).count", "Shelf{Int}(hide((1, 2, 3))...).value", "Shelf{String}(hide((1, 2, 3))...).value", "Shelf{Float64}(hide((1, 2, 3))...).value",
    "Shelf{Float64}(hide((1, 2))...).value", "Shelf{Float64}([1, 2]...).value", "Tray{Int}([1, 2, 3]...).count", "Tray{String}([1, 2, 3]...).count",
    "Tray{String}(hide((1, 2, 3))...).count", "Tray{String}(hide((\"a\", 2))...).value", "Tray{Int}(hide(())...).count", "Tray{String}(hide(())...).count",
    "make_plain(1, 2).count", "make_plain(hide(\"a\"), 2).count", "make_crate(1, 2).count", "make_crate(1, 2, 3).count", "make_crate(1).count",
    "make_of_tuple(1, (2,)).count", "make_of_pair(1, 2).count", "make_of_type(Int, 1, 2).count", "make_of_type(Int, 1.0, 2).value", "make_shelf(1.5, 2).value",
    "make_sack_of_pair(1, 2).cells", "make_by_type(Crate{Int}, 1, 2).count", "make_of_list(Crate{Int}, [1, 2]).count", "make_of_list(Crate{Int}, [1]).count",
    "make_of_numbers(Crate{Int}, (1, 2)).count", "make_by_type(Crate{String}, \"a\", 2).value", "make_by_type(Tray{Int}, 1, 2, 3).count",
    "make_by_type(Tray{String}, 1, 2, 3).count", "IntCrate((1, 2)...).count", "IntCrate(hide((1, 2))...).count", "IntCrate([1, 2]...).value",
    "TextShelf(hide((1, 2, 3))...).value", "TextShelf([1, 2, 3]...).count"]

@testset "a call with a list of a type in braces" begin
    @test find_call_differences(CONSTRUCTORS_START * LIST_CONSTRUCTORS, show_calls(LIST_CONSTRUCTOR_CALLS)) == []
end

@testset "a call with a list of a type that only the run knows ends the run" begin
    # The type of an open value is the one of the type parameter.
    calls = ["make_crate(hide(\"a\"), 2)", "make_crate(1, hide(2))", "make_of_tuple(hide(1), (2,))", "make_of_pair(hide(1), hide(2))", "make_shelf(hide(1), 2)", "make_sack(hide(1), 2)",
             "make_of_type(typeof(hide(1)), 1, 2)", "make_by_type(typeof(hide(1)), 1)"]
    stops = find_stops(LIST_CONSTRUCTORS, calls)
    @test [call => stop for (call, stop) in zip(calls, stops) if !contains(stop, r"^the type [TC] in a call that selects its method in the run is not in the language yet")] == []
end

const LIST_CONSTRUCTOR_ERRORS = [
    "typeof(x)" => "DataType", "x" => "Int", "Crate(1, 2)" => "Crate{Int}"]

@testset "a value that no call can call has the same error with a list" begin
    for (value, type) in LIST_CONSTRUCTOR_ERRORS, values in ("(1, 2)...", "[1, 2]...", "1")
        errors = find_body_errors("0\nend\nfunction g(x::Int)\n    value = $value\n    return value($values)", LIST_CONSTRUCTORS)
        @test (value, values, length(errors)) == (value, values, 1) && contains(only(errors), r"^a call needs a function, (the )?value gives ") && endswith(only(errors), " gives $type")
    end
    @test find_body_errors("make_of_list(Vector{Int}, [x])", LIST_CONSTRUCTORS) == [] && contains(only(find_stops(LIST_CONSTRUCTORS, ["make_of_list(Vector{Int}, [1])"])),
                                                                                               "a call of Vector{Int} as a value is not in the language yet")
end

# The type of a keyword has the type parameter, so the code for each type tests the default value too. Each struct has four fields, so no call below fits the constructor of the struct itself.
const KEYWORD_CONSTRUCTORS = """
    struct Bin{T}
        value::T
        count::Int
        third::Int
        fourth::Int
    end
    function Bin{T}(items...; more::T = 1) where {T}
        return Bin(more, length(items) + 10, 0, 0)
    end
    struct Case{T}
        value::T
        count::Int
        third::Int
        fourth::Int
    end
    function Case{T}(items::T...; key::T = 1) where {T<:Number}
        return Case(key, length(items) + 10, 0, 0)
    end
    struct Pack{T}
        value::T
        count::Int
        third::Int
        fourth::Int
    end
    function Pack{T}(first, second = 2, third = 3; list::Vector{T} = T[]) where {T}
        return Pack(first, length(list) + 10, 0, 0)
    end
    """

@testset "a keyword of a constructor has the type parameter in its type" begin
    # A method of default values of `Pack{T}` with a keyword and a value of an open type is not in the language yet.
    calls = ["$name{Int}($values$keywords).count" for (name, keyword, given, all_values) in (("Bin", "more", "2", ("1", "hide(1)", "hide(1), hide(\"s\")", "1, 2, 3", "hide(1), 2, 3", "(1, 2)...")),
                 ("Case", "key", "2", ("1", "hide(1)", "hide(1), hide(\"s\")", "1, 2, 3", "hide(1), 2, 3", "(1, 2)...")), ("Pack", "list", "[4]", ("1", "1, 2", "1, 2, 3", "(1, 2)...")))
             for values in all_values for keywords in ("", "; $keyword = $given", "; $keyword = hide($given)", "; $keyword = hide(\"s\")", "; hide((other = 2,))...")]
    more_calls = ["Pack{Int}(hide(1)).count", "Pack{Int}(hide(1), hide(\"s\")).count", "Pack{Int}(hide(1), 2, 3; list = hide([4])).count", "Bin{String}(hide(1)).count", "Bin{Float64}(hide(1)).count"]
    @test find_call_differences(CONSTRUCTORS_START * KEYWORD_CONSTRUCTORS, show_calls([calls; more_calls])) == []
end

# Methods beside the constructor that each struct has. In a method such as `make_box(::Type{V}, value) where {V}`, only the run knows the type in the braces of `Box{V}(value)`. As in Julia, the constructor
# of the struct takes the values for which no method accepts fewer types.
const OWN_CONSTRUCTORS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Computation
        number::Int
    end
    abstract type AbstractBox{T} end
    struct Box{T} <: AbstractBox{T}
        value::T
    end
    function Box{T}(::Computation) where {T}
        throw(ArgumentError("a box takes no computation"))
    end
    mutable struct Cell{T}
        value::T
        count::Int
        text::String
    end
    function Cell{T}(value::Label, count::Int, text) where {T}
        return Cell{T}(value.size, count + 100, text)
    end
    function Cell{T}(value) where {T}
        return Cell{T}(value, 1, "one")
    end
    # Methods for one type in the braces. Each method can select another one, so all have a written result type.
    struct Couple{S,T}
        first::S
        second::T
    end
    function Couple{Int,T}(first::String, second)::Couple{Int,T} where {T}
        return Couple{Int,T}(length(first), second)
    end
    function Couple{S,String}(first, second::Int)::Couple{S,String} where {S}
        return Couple{S,String}(first, string(second))
    end
    function Couple{S,T}(first::S, second::Vector{T})::Couple{S,T} where {S,T}
        return Couple{S,T}(first, second[1])
    end
    # A limit, a field without a type parameter, and a type parameter without a field.
    struct Named{T<:Number}
        name::String
        value::T
    end
    function Named{T}(name::Int, value) where {T<:Number}
        return Named{T}(string(name), value)
    end
    struct Tag{T}
        name::String
    end
    function Tag{T}(::Nothing) where {T}
        return Tag{T}("none")
    end
    # A method that takes each number of values, and one that calls `new`, so the struct has no other constructor.
    struct Many{T}
        items::Vector{T}
    end
    function Many{T}(items...) where {T}
        found = T[]
        for item in items
            push!(found, item)
        end
        return Many(found)
    end
    struct Total{T}
        value::T
    end
    function Total{T}(items...)::Total{T} where {T}
        return Total{T}(hide(length(items)))
    end
    struct Whole{T}
        items::Vector{T}
        function Whole{T}(item) where {T}
            return new{T}(T[item, item])
        end
    end
    function make_box(::Type{V}, value) where {V}
        return Box{V}(value)
    end
    function make_box_of(::V, value) where {V}
        box = Box{V}(value)
        return string(box isa Box{V}, " ", box.value, " ", typeof(box))
    end
    function make_boxes(::Type{V}, items) where {V}
        boxes = Box{V}[]
        for item in items
            push!(boxes, Box{V}(item))
        end
        return string(length(boxes), " ", typeof(boxes), " ", boxes[1].value)
    end
    function make_inner(::Type{V}, value) where {V}
        make = () -> Box{V}(value)
        return string(typeof(make()), " ", typeof(Box{Box{V}}(Box{V}(value))), " ", typeof(Box{Vector{V}}(V[value])))
    end
    function make_checked(::Type{V}, value)::Box{V} where {V}
        return Box{V}(value)
    end
    function make_cell(::Type{V}, values...) where {V}
        if length(values) == 1
            return show_cell(Cell{V}(values[1]))
        end
        return show_cell(Cell{V}(values[1], values[2], values[3]))
    end
    function show_cell(cell::Cell)
        return string(cell.value, " ", cell.count, " ", cell.text, " ", typeof(cell))
    end
    function make_couple(::Type{V}, ::Type{W}, first, second) where {V,W}
        return Couple{V,W}(first, second)
    end
    function make_half(::Type{V}, first, second) where {V}
        return string(Couple{Int,V}(first, second), " ", Couple{V,String}(second, first))
    end
    function make_named(::Type{V}, name, value) where {V<:Number}
        return Named{V}(name, value)
    end
    function make_tag(::Type{V}, name) where {V}
        return Tag{V}(name)
    end
    function make_many(::Type{V}, value) where {V}
        return Many{V}(value)
    end
    function make_two(::Type{V}, first, second) where {V}
        return Many{V}(first, second)
    end
    function make_total(::Type{V}, value) where {V}
        return string(Total{V}(value), Total{V}(value, value), Total{V}())
    end
    function make_whole(::Type{V}, value) where {V}
        return Whole{V}(value)
    end
    function show_own(value)
        return string(value, " ", typeof(value))
    end
    """

const OWN_CONSTRUCTOR_CALLS = [
    "show_own(make_box(Float64, 3))", "show_own(make_box(Any, 3))", "show_own(make_box(Any, Computation(1)))", "show_own(make_box(Computation, Computation(1)))", "show_own(make_box(Int, \"a\"))",
    "show_own(make_box(Union{Nothing,Int}, nothing))", "show_own(make_box(Item, Label(2)))", "show_own(make_box(Item, 2))", "show_own(make_box(DataType, Int))", "show_own(make_box(Symbol, :a))",
    "show_own(make_box(String, \"a\"))", "show_own(make_box(Vector{Int}, [1]))", "make_box_of(1, 2.0)", "make_box_of(\"a\", \"b\")", "make_box_of(1, 2.5)", "make_box_of(Label(1), Label(2))",
    "make_boxes(Float64, [1, 2])", "make_boxes(Any, [\"a\"])", "make_boxes(Any, Any[1, Computation(2)])", "make_inner(Int, 1.0)", "make_inner(Any, 1)", "make_inner(Any, Computation(1))",
    "show_own(make_checked(Int, 1.0))", "show_own(make_checked(Any, Computation(1)))", "make_cell(Int, 1.0)", "make_cell(Any, Label(3))", "make_cell(Int, Label(3), 4, \"b\")",
    "make_cell(String, Label(3), 4, \"b\")", "make_cell(Float64, 3, 4, \"b\")", "make_cell(Float64, 3, 4, 5)", "make_cell(Float64, 3, \"a\", \"b\")", "show_own(make_couple(Int, Float64, \"abc\", 2))",
    "show_own(make_couple(Int, Float64, 1, 2))", "show_own(make_couple(Float64, Float64, 1, 2))", "show_own(make_couple(Float64, String, 1, 2))", "show_own(make_couple(Int, Any, 1, 2))",
    "show_own(make_couple(Int, Int, 1, [5, 6]))", "show_own(make_couple(Any, Vector{Int}, 1, [5, 6]))", "show_own(make_couple(Float64, String, \"a\", 2))", "show_own(make_couple(Float64, Int, 1.5, \"a\"))",
    "make_half(Int, 1, 2)", "make_half(Float64, 1, 2)", "make_half(Any, \"abc\", 2)", "show_own(make_named(Float64, \"a\", 1))", "show_own(make_named(Int, 7, 1.0))", "show_own(make_named(Int, 7, 1.5))",
    "show_own(make_named(Int, :a, 1))", "show_own(make_tag(Int, \"a\"))", "show_own(make_tag(Int, nothing))", "show_own(make_tag(Vector{Int}, nothing))", "show_own(make_tag(Int, 1))",
    "show_own(make_many(Int, [1, 2]).items)", "show_own(make_two(Int, 1, 2.0).items)", "make_total(Float64, 3)", "make_total(Any, 3)", "make_total(String, \"a\")", "show_own(make_whole(Float64, 1).items)", "show_own(make_whole(Any, [1]).items)"]

@testset "methods beside the constructor of a struct whose type only the run knows" begin
    # With a hidden value, the run selects the method that makes the struct, so its code does not know the type in the braces.
    known = ["string(Total{Float64}(hide(3)), Total{Float64}(hide(3), hide(4)), Total{Any}(hide(\"a\")))", "string(Many{Int}(hide([1, 2])).items)"]
    hidden = [replace(call, r"(make_\w+)\(((?:[^(){},]|\{[^{}]*\}|\([^()]*\))+)," => s"\1(hide(\2),") for call in OWN_CONSTRUCTOR_CALLS]
    @test all(contains("hide("), hidden)
    @test find_call_differences(CONSTRUCTORS_START * OWN_CONSTRUCTORS, [OWN_CONSTRUCTOR_CALLS; hidden; known]) == []
end
