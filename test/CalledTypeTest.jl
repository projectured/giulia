# The call of a type that only the run knows, such as `type(value)` where a variable holds the type `Label`: it has the results and the exceptions of the call by the name of the type, as in stock Julia.

load_helpers("CallComparison", "LibraryCalls", "TypeParameterComparison")
using Random: Xoshiro

"The calls whose text is not the one of stock Julia. An open result makes each value one that only the run knows."
compare_type_calls(definitions, calls; library = "") = find_call_differences(definitions, ["repr(open_value($call))" for call in calls]; library)

"The same calls as bodies that give the text of the exception too, also in a program that is compiled as an executable does."
compare_type_bodies(definitions, calls) = compare_bodies(CALL_LIBRARY, definitions, ["return repr(open_value($call))" for call in calls])

const TYPE_CALLERS = """
    function open_value(value)::Any
        return value
    end
    function make(type)
        return type()
    end
    function make(type, first)
        return type(first)
    end
    function make(type, first, second)
        return type(first, second)
    end
    """

const PLAIN_TYPES = TYPE_CALLERS * """
    abstract type Item end
    struct Label <: Item
        text::String
    end
    struct Size <: Item
        count::Int
    end
    struct Title <: Item
        text::String
        level::Int
        function Title(text)
            return new(text, 1)
        end
        function Title(text, level)
            return new(text, level)
        end
    end
    struct Entry <: Item
        name::String
        size::Int
    end
    function Entry(name::String)
        return Entry(name, 0)
    end
    struct Loose <: Item
        text::String
    end
    function Loose(value::Int)
        return string("no Loose: ", value)
    end
    struct Empty <: Item
    end
    mutable struct Counted
        count::Int
    end
    abstract type Shape end
    function Shape(count::Int)
        return count + 1
    end
    struct Keyed
        text::String
        size::Int
    end
    function Keyed(; text, size = 1)
        return Keyed(text, size)
    end
    function Keyed(text::Symbol; size)
        return Keyed(string(text), size)
    end
    struct Refused
        size::Int
        function Refused()
            error("no Refused")
        end
    end
    function make_keyed(type, values...; options...)
        return type(values...; options...)
    end
    function make_item(type::Type{<:Item}, value)::Item
        return type(value)
    end
    function make_same(value, other)
        return typeof(value)(other)
    end
    function make_all(types, value)
        texts = ""
        for type in types
            texts = string(texts, repr(type(value)), " ")
        end
        return texts
    end
    """

const PLAIN_CALLS = [
    "make(Label, \"a\")", "make(Size, 3)", "make(Size, 3.0)", "make(Label, 1)", "make(Size, 3.5)", "make(Label)", "make(Label, \"a\", 1)", "make(Title, \"a\")", "make(Title, \"a\", 3)", "make(Entry, \"a\")",
    "make(Entry, \"a\", 2)", "make(Entry, 1)", "make(Loose, 1)", "make(Loose, \"b\")", "make(Empty)", "make(Empty, 1)", "make(Counted, 1).count", "make(Shape, 1)", "make(Shape, \"a\")", "make(Item, \"a\")",
    "make_item(Label, \"a\")", "make_item(Size, 3.0)", "make_item(Loose, 1)", "make_same(Label(\"a\"), \"b\")", "make_same(open_value(Size(1)), 2)", "make_same(open_value(1.5), 2)",
    "make_all(Any[Label, Title], \"a\")", "make_all([Size, Int, Float64], 3)", "make((Label, 1)[1], \"a\")", "Label isa Function",
    "make(Keyed, \"a\", 2)", "make(Keyed, \"a\")", "make_keyed(Keyed; text = \"a\")", "make_keyed(Keyed, :a; size = 2)", "make_keyed(Keyed, \"a\", 3)"]

const LANGUAGE_TYPE_CALLS = [
    "make(Int, 2.0)", "make(Int, 2.5)", "make(Int, 'a')", "make(Int, \"2\")", "make(Float64, 1)", "make(Char, 97)", "make(Char, \"a\")", "make(UInt8, 300)", "make(String, \"a\")", "make(String, UInt8[97])", "make(String, 1)",
    "make(Symbol, \"a\")", "make(IOBuffer) isa IO", "make(ErrorException, \"a\")", "make(ArgumentError, \"a\")", "make(BoundsError, [1], 2)"]

@testset "a type without a type parameter as a function" begin
    @test compare_type_calls(PLAIN_TYPES, PLAIN_CALLS) == []
    @test compare_type_calls(PLAIN_TYPES, LANGUAGE_TYPE_CALLS) == []
end

@testset "the exceptions of a type as a function" begin
    # The text of a `MethodError` is shorter in Giulia, so only the other exceptions stand here.
    calls = ["make(Size, 3.5)", "make(Int, 2.5)", "make(UInt8, 300)", "make(Entry, \"a\", 2.5)", "make_item(Size, 1.5)", "make_same(Size(1), 0.5)",
             "make(Keyed)", "make(Keyed, :a)", "make_keyed(Keyed)", "make_keyed(Keyed; size = 2)", "make_keyed(Keyed, :a)", "make(Refused)"]
    @test compare_type_bodies(PLAIN_TYPES, calls) == []
end

# The constructors in a struct, beside methods with keywords. The code of `Row(Int)` for a list of keywords only throws, and that of `Sized(Int)` calls the method with its keyword.
const INNER_TYPES = TYPE_CALLERS * """
    struct Row
        x::Int
        function Row(x::Int)
            return new(x)
        end
    end
    function Row(; size = 1)
        return Row(size)
    end
    struct Loose
        value::Any
        other::Any
        function Loose(value, other)
            return new(value, other)
        end
    end
    Loose(; values...) = Loose(length(values), 2)
    struct Sized
        x::Int
        function Sized(x::Int; size = 1)
            return new(x + size)
        end
    end
    struct Joined
        x::Int
        function Joined(x::Int, y::Int = 2)
            return new(x + y)
        end
    end
    function make_keyed(type, values...; options...)
        return type(values...; options...)
    end
    function make_size(type)
        return type(size = 3)
    end
    """
const INNER_CALLS = [
    "make(Row)", "make(Row, 1)", "make(Row, \"a\")", "make(Row, 1, 2)", "make_size(Row)", "make_keyed(Row)", "make_keyed(Row, 1)", "make_keyed(Row; size = 3)", "make_keyed(Row, 1; size = 3)", "make_keyed(Row; other = 3)",
    "make(Loose)", "make(Loose, 1, \"a\")", "make_size(Loose)", "make_keyed(Loose, 1, 2; size = 3)", "make_keyed(Loose, 1)", "make(Sized, 1)", "make_size(Sized)", "make_keyed(Sized, 1; size = 3)",
    "make_keyed(Sized, open_value(1); other = 3)", "make(Joined, 1)", "make(Joined, 1, 3)", "make_keyed(Joined, 1; size = 3)", "Row(open_value(1))", "Sized(1)", "Joined(1)"]

@testset "a type with a constructor in the struct, beside a method with keywords" begin
    @test compare_type_calls(INNER_TYPES, INNER_CALLS) == []
end

@testset "an error in the only constructor for a count of values is that of the constructor" begin
    find_messages(result) = find_errors(ask_about("struct Wrong\nsize::Int\nfunction Wrong()\nreturn $result\nend\nend\nfunction give(; size)\nreturn size\nend\n$(TYPE_CALLERS)function run(text::String)\nreturn make(Wrong)\nend\n"))
    @test find_messages("new(\"a\")") == [("Wrong()", 2, "field size needs Int, the value gives String")]
    @test find_messages("new(give())") == [("Wrong()", 2, "give() needs the keyword size")]
end

const PARAMETER_TYPES = TYPE_CALLERS * """
    struct Label
        text::String
    end
    struct Size
        count::Int
    end
    struct Box{T}
        value::T
    end
    struct Two{A,B}
        first::A
        second::B
    end
    struct Held{T}
        value::T
        count::Int
    end
    function Held{T}(value) where {T}
        return Held{T}(value, 7)
    end
    function Held(value::Int)
        return Held{Int}(value, 1)
    end
    struct Kept{T}
        list::Vector{T}
        function Kept{T}(value) where {T}
            return new{T}(T[value])
        end
    end
    abstract type Holder{T} end
    struct Hold{T} <: Holder{T}
        value::T
    end
    mutable struct Slot{T} <: Holder{T}
        value::T
    end
    struct Near{T<:Real}
        value::T
    end
    function make_same(value, other)
        return typeof(value)(other)
    end
    function make_boxed(value, other)
        return typeof(Box(value))(other)
    end
    function convert_one(::Type{T}, value) where {T}
        return T(value)
    end
    function convert_all(::Type{T}, values) where {T}
        result = T[]
        for value in values
            push!(result, T(value))
        end
        return result
    end
    function convert_like(first::T, value) where {T}
        return T(value)
    end
    """

const PARAMETER_CALLS = [
    "make(Box, 1)", "make(Box{Int}, 1)", "make(Box{Float64}, 1)", "make(Box{Int}, 1.5)", "make(Box{Int}, \"a\")", "make(Two, 1, \"a\")", "make(Two{Any,Int}, 1, 2.0)", "make(Two{Any,Int}, 1)", "make(Held, 1)", "make(Held, \"a\", 2)",
    "make(Held{Int}, 3)", "make(Held{Float64}, 3)", "make(Held{Any}, 3, 4.0)", "make(Kept{Int}, 1)", "make(Kept{Int}, \"a\")", "make(Near, 1)", "make(Near, \"a\")"]

# The run makes some of these types: no function of the program names `Box{Float64}` or `Two{Int,Float64}`.
const MADE_CALLS = [
    "make(typeof(Box(1)), 2)", "make(typeof(Label(\"a\")), \"b\")", "make_boxed(1, 2.0)", "make_boxed(open_value(1), 2.0)", "make_boxed(open_value(1.5), 2)", "make_boxed(open_value(\"a\"), 2)",
    "make_boxed(open_value(Label(\"a\")), Label(\"b\"))", "make_same(open_value(Two(1, 2.5)), 1)", "make(typeof(open_value(Two(1, 2.5))), 2, 3)", "make(typeof(open_value(Held(open_value(\"a\"), 2))), \"b\")",
    "make(typeof(open_value(Held(open_value(\"a\"), 2))), 3)"]

const PARAMETER_NAME_CALLS = [
    "convert_one(Float64, open_value(1))", "convert_one(open_value(Float64), open_value(1))", "convert_one(open_value(Label), open_value(\"a\"))", "convert_one(open_value(Size), open_value(\"a\"))",
    "convert_one(open_value(Box{Int}), 2.0)", "convert_one(open_value(Box), 2.0)", "convert_all(open_value(Size), Any[1, 2.0])", "convert_all(open_value(Float64), Any[1, 2.0])",
    "convert_like(open_value(1.5), 2)", "convert_like(open_value(Label(\"a\")), \"b\")", "convert_like(open_value(Box(1)), 2.0)"]

@testset "a type with a type parameter as a function" begin
    @test compare_type_calls(PARAMETER_TYPES, PARAMETER_CALLS) == []
    @test compare_type_calls(PARAMETER_TYPES, MADE_CALLS) == []
    @test compare_type_calls(PARAMETER_TYPES, PARAMETER_NAME_CALLS) == []
end

const BRACES_CALLERS = PARAMETER_TYPES * """
    function fill_one(kind, type)
        return kind{type}
    end
    function make_filled(kind, value)
        return kind{typeof(value)}(value)
    end
    function make_known(value, type)
        return Box{type}(value)
    end
    function make_wrapped(kind, value)
        return kind{kind === Box ? Any : typeof(value)}(value)
    end
    function make_below(kind::Type{<:Holder}, value)
        return kind{typeof(value)}(value)
    end
    function make_of(::Type{K}, value) where {K<:Holder}
        return K{typeof(value)}(value)
    end
    function make_two(kind, first, second)
        return kind{typeof(first),typeof(second)}(first, second)
    end
    function make_two_list(kind, values)
        return kind{Any,Any}(values...)
    end
    function is_filled(value, kind, type)
        return value isa kind{type}
    end
    """

const BRACES_CALLS = [
    "fill_one(Box, Int)", "fill_one(Box, Any)", "fill_one(Hold, Label)", "fill_one(Box, Box)", "fill_one(Box, Box{Int})", "fill_one(Holder, Int)", "fill_one(Near, Int)",
    "fill_one(5, Int)", "fill_one(nothing, Int)", "fill_one(Box, Int) === Box{Int}", "fill_one(Hold, Int) === typeof(Hold(1))", "make_filled(Box, 1)", "make_filled(Box, \"a\")", "make_filled(Hold, Label(\"a\"))",
    "make_filled(Slot, 2.5).value", "typeof(make_filled(Hold, 1)) === Hold{Int}", "make_filled(Near, 1)", "make_known(1, Int)", "make_known(1, Any)", "make_known(1, Float64)", "make_known(1, String)",
    "make_known(1, Real)", "make_wrapped(Box, 1)", "make_wrapped(Hold, 1)", "make_below(Hold, 1)", "make_below(Slot, \"a\").value", "make_of(Hold, 1)", "make_of(open_value(Hold), open_value(1))",
    "make_of(open_value(Slot), 1).value", "make_two(Two, 1, \"a\")", "make_two_list(Two, [1, 2])", "is_filled(Box(1), Box, Int)", "is_filled(Box(1), Box, Any)", "is_filled(Hold(1), Holder, Int)",
    "is_filled(Hold(1), Holder, String)"]

@testset "a type that only the run knows, before braces" begin
    @test compare_type_calls(BRACES_CALLERS, BRACES_CALLS) == []
end

const LIST_CALLERS = PLAIN_TYPES * """
    struct Two{A,B}
        first::A
        second::B
    end
    struct Marked
        field::Symbol
        level::Int
    end
    function Marked(; field = :none, level = 0)
        return Marked(field, level)
    end
    struct Watch
        seen::Vector{Int}
    end
    function (watch::Watch)(value; level = 0)
        push!(watch.seen, value + level)
        return
    end
    function (watch::Watch)()
        return length(watch.seen)
    end
    function make_marked(type; options...)
        return type(; options...)
    end
    function make_list(type, values...)
        return type(values...)
    end
    function make_from(type, values)
        return type(values...)
    end
    function make_after(type, first, values)
        return type(first, values...)
    end
    function make_with(type, values; options...)
        return type(values...; options...)
    end
    function convert_list(::Type{T}, values) where {T}
        return T(values...)
    end
    function show_list(values...)
        return length(values)
    end
    function keep_nothing(value)
        return
    end
    function call_statement(action, values)
        action(values...)
        return 1
    end
    function draw(name, size; color = :red)
        return string(name, size, color)
    end
    """

# The pairs with a name before `...` need the pairs of the library.
const KEYWORD_CALLERS = LIST_CALLERS * """
    function make_gutter(gutter_type, field::Symbol, mark)
        return gutter_type(; (field => mark,)...)
    end
    """

const TYPE_KEYWORD_CALLS = [
    "make_marked(Marked)", "make_marked(Marked; field = :a)", "make_marked(Marked; level = 2, field = :b)", "make_marked(Marked; wrong = 2)", "make_marked(Label; wrong = 2)", "make_gutter(Marked, :field, :a)",
    "make_gutter(open_value(Marked), :level, 3)", "make_gutter(Marked, :other, :a)", "make_gutter(Watch(Int[]), :level, 2)"]

const TYPE_LIST_CALLS = [
    "make_list(Label, \"a\")", "make_list(Label)", "make_list(Label, \"a\", 1)", "make_list(Two, 1, 2.0)", "make_list(show_list)", "make_list(show_list, 1, 2, 3)", "make_from(Label, [\"a\"])", "make_from(Two, (1, 2.0))",
    "make_from(Two{Any,Any}, Any[1, 2.0])", "make_from(Two, [1])", "make_from(show_list, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12])", "make_from(value -> value, [3])", "make_from((first, second) -> first + second, [3, 4])",
    "make_from((first, second) -> first + second, [3])", "make_after(Two, 1, [2.0])", "make_after(show_list, 1, [1, 2, 3, 4, 5])", "make_with(show_list, [1, 2])", "make_with(show_list, [1, 2]; level = 1)",
    "make_with(Marked, (); level = 3)", "make_with(draw, [\"a\", 2]; color = :blue)", "make_with(draw, [\"a\", 2])", "make_with(draw, [\"a\"])", "make_with(Two, (1, 2))", "make_from(Watch([1, 2]), ())",
    "convert_list(open_value(Two), Any[1, 2.0])", "convert_list(Two, Any[1, 2.0])", "call_statement(keep_nothing, [1])", "make_from(Item, [1])", "make_from(Watch(Int[]), (1, 2, 3))"]

# A variable that a closure shares lies in a box. No program can call the type of the box, so the change of an open value into the type of the variable is never a part of the program. For a
# `Vector{<:Vertex}`, it is an error, because the own conversion needs this type as a value.
const SHARED_TYPES = TYPE_CALLERS * """
    abstract type Part end
    abstract type Cell end
    struct Plain <: Cell
        size::Int
    end
    struct Vertex{A<:Cell,B<:Cell} <: Part
        first::A
        second::B
    end
    struct Listed
        items::Vector{Any}
    end
    function Base.convert(type::Type{V}, list::Listed)::Any where {V<:AbstractVector}
        return [item for item in list.items]
    end
    function Base.convert(type::Type{T}, list::Listed)::Any where {T<:Part}
        return list.items[1]
    end
    function copy_cell(cell)
        kind = typeof(cell)
        return kind(cell.size)
    end
    function pass_list(list::Vector{<:Vertex})
        return list
    end
    function pass_part(part::Union{Nothing,Vertex{<:Cell,<:Cell}})
        return part
    end
    function share_list(items)
        found = pass_list(items)
        read(place) = found[place].second.size
        found = pass_list([Vertex(Plain(1), copy_cell(item.first)) for item in items])
        return open_value(read)(1)
    end
    function share_part(item)
        found = pass_part(nothing)
        put() = (found = pass_part(Vertex(copy_cell(item.second), item.first)); nothing)
        open_value(put)()
        return string(found.first.size, found.second.size)
    end
    """

@testset "the box of a shared variable is no type that the run can call" begin
    @test compare_type_calls(SHARED_TYPES, ["share_list([Vertex(Plain(5), Plain(6))])", "share_part(Vertex(Plain(5), Plain(6)))"]) == []
end

@testset "a type as a function with keywords and with a list" begin
    @test compare_type_calls(KEYWORD_CALLERS, TYPE_KEYWORD_CALLS; library = CALL_LIBRARY) == []
    @test compare_type_calls(LIST_CALLERS, TYPE_LIST_CALLS) == []
end

@testset "a call that Julia has and Giulia does not have ends the run, and no `catch` takes the end" begin
    lists = ["Symbol, \"a\", 1", "Symbol, :a, \"b\", 'c'", "Symbol", "Set, \"aba\"", "Set, 1", "Dict, 1"]
    ends = ["make_list($(is_hidden ? replace(list, r"^\w+" => s"open_value(\0)") : list))" for list in lists for is_hidden in (false, true)]
    append!(ends, ["make(Symbol, \"a\", 1)", "make(Set, \"aba\")", "make_from(Symbol, [\"a\", \"b\"])", "make_from(open_value(Symbol), [\"a\", \"b\"])", "make(AbstractArray{Float64}, [1, 2])", "make(open_value(AbstractArray{Float64}), [1, 2])", "make_list(AbstractArray{Any}, [1, 2])"])
    # A type of the program has the same constructors in Julia, so its call throws the `MethodError`.
    others = ["make(Label, \"a\", 1)", "make(Label, 1)", "make_list(Label, 1, 2, 3)", "make_from(open_value(Label), [1, 2])", "make(Set) isa Set", "make(Set, [1, 1]) == Set([1])", "make(Dict, 1 => 2) == Dict(1 => 2)", "make(Symbol, \"a\")"]
    # A dictionary from pairs of different types takes its entries from a rule of the library, which needs two more groups.
    for caller in ["make_list(Dict, 1 => 2, \"a\" => 4.5)", "make_list(open_value(Dict), 1 => 2, \"a\" => 4.5)", "make(open_value(Dict), 1 => 2, \"a\" => 4.5)"]
        push!(others, "$caller == Dict{Any,Any}(1 => 2, \"a\" => 4.5) && $caller isa Dict{Any,Float64}")
    end
    append!(others, ["string(typeof(make_list(Dict, 1 => 2, \"a\" => 4.5)))", "string(typeof(make(open_value(Dict), 1 => 2, 3 => 4.5)))"])
    @test compare_type_calls(LIST_CALLERS, others; library = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl")) == []
    text, runs = make_call_program(LIST_CALLERS, ["repr(open_value($call))" for call in ends])
    results = run_calls(compile_program(CALL_LIBRARY * text), runs)
    is_end(result) = result.outcome == Giulia.stopped && contains(result.text, r"^Giulia has no call of (the type .+ that only the run knows yet, and Julia has one|this type with these values yet, and Julia can have one)$")
    @test [call => result.text for (call, result) in zip(ends, results) if !is_end(result)] == []
end

@testset "random calls of types select the constructor as in stock Julia" begin
    differences, counts = compare_called_types(Xoshiro(1), 24)
    @test differences == []
    @test counts["a call"] > 120
end
