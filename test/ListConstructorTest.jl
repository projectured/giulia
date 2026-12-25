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
