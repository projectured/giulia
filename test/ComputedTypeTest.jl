# `new{typeof(a), T}(a, b)`: a constructor computes the types of a struct from its values, as each document of an editor does. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const COMPUTED_TYPES = """
    abstract type AbstractCell{T} end
    mutable struct Cell{T} <: AbstractCell{T}
        value::T
    end
    struct Constant{T} <: AbstractCell{T}
        value::T
    end
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    struct Pair2{A,B}
        first::A
        second::B
        function Pair2(first, second)
            return new{typeof(first), typeof(second)}(first, second)
        end
    end
    struct Document{A<:AbstractCell,B<:AbstractCell}
        name::A
        size::B
        function Document(name, size)
            if name isa Cell{Any} && size isa Cell{Any}
                return new{Cell{Any},Cell{Any}}(name, size)
            end
            wrapped_name = wrap(name)
            wrapped_size = wrap(size)
            return new{typeof(wrapped_name), typeof(wrapped_size)}(wrapped_name, wrapped_size)
        end
    end
    function wrap(value)
        if value isa AbstractCell
            return value
        end
        return Cell{Any}(value)
    end
    struct Held{T,C}
        value::T
        cell::C
        values::Vector{T}
        function Held(value::T, cell) where {T}
            return new{T, typeof(cell)}(value, cell, [value])
        end
        function Held(value::Int, cell, count::Int)
            return new{Any, typeof(cell)}(value, cell, Any[value, count])
        end
    end
    mutable struct Link{A}
        value::A
        next::Union{Nothing,Link}
        function Link(value)
            return new{typeof(value)}(value)
        end
        function Link(value, next::Link)
            return new{typeof(value)}(value, next)
        end
    end
    struct Named{A<:Item,B}
        item::A
        other::B
        count::Int
        function Named(item::Item, other::B) where {B}
            return new{typeof(item), Vector{B}}(item, [other], 1)
        end
        function Named(item, count)
            return new{typeof(item), Nothing}(item, nothing, count)
        end
    end
    struct Wide{A,B,C,D,E,F,G,H,I,J,K}
        a::A
        b::B
        c::C
        d::D
        e::E
        f::F
        g::G
        h::H
        i::I
        j::J
        k::K
        function Wide(a, b, c, d)
            e = a
            f = b
            g = c
            h = d
            i = 1
            return new{typeof(a), typeof(b), typeof(c), typeof(d), typeof(e), typeof(f), typeof(g), typeof(h), typeof(i), String, Vector{Int}}(a, b, c, d, e, f, g, h, i, "x", [1])
        end
    end
    function hide(value::Any)::Any
        return value
    end
    function show_type(value)::String
        return string(typeof(value))
    end
    function show_pair(first, second)::String
        pair = Pair2(first, second)
        return string(show_type(pair), " ", pair.first === first, " ", pair.second === second, " ", pair isa Pair2{Int,String}, " ", pair isa Pair2{Int})
    end
    function show_nested(first, second)::String
        return show_type(Pair2(Pair2(first, second), Pair2([1], Pair2(second, 1))))
    end
    function show_document(name, size)::String
        document = Document(name, size)
        return string(show_type(document), " ", show_type(document.name.value), " ", show_type(document.size.value))
    end
    function show_held(value, cell)::String
        held = Held(value, cell)
        return string(show_type(held), " ", show_type(held.values), " ", show_type(Held(3, cell, 4)))
    end
    function show_link(first, second)::String
        link = Link(first, Link(second))
        link.value = first
        return string(show_type(link), " ", show_type(link.next))
    end
    function show_empty(first, second)::String
        link = Link(first)
        return string(show_type(link), " ", isdefined(link, :next))
    end
    function show_named(first, second)::String
        return string(show_type(Named(first, second)), " ", show_type(Named(first, 3)))
    end
    # The braces of a call hold the type of a value too, and not only those of `new`.
    function show_called(first, second)::String
        cell = Cell{typeof(first)}(first)
        return string(show_type(cell), " ", cell.value === first, " ", show_type(Constant{typeof(second)}(second)))
    end
    function show_wide(first, second)::String
        wide = Wide(first, second, second, first)
        return string(show_type(wide), " ", wide.a === first, " ", wide.b === second, " ", wide.i, " ", wide.j, " ", length(wide.k))
    end
    function describe(pair::Pair2{Int,B}) where {B}
        return string("Int and ", B === String)
    end
    function describe(pair::Pair2{A,A}) where {A}
        return "two of one type"
    end
    function describe(pair::Pair2{Int,Int})
        return "two of Int"
    end
    function describe(pair::Pair2)
        return "another pair"
    end
    function show_selected(first, second)::String
        return describe(Pair2(first, second))
    end
    function show_many(first, second)::String
        text = ""
        for count in 1:3
            pair = Pair2(first, count)
            other = Pair2(count, second)
            text = string(text, show_type(pair), show_type(other), show_type(Pair2(pair, other)))
        end
        return text
    end
    """
const COMPUTED_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Label(1)", "Tag(\"a\")", "[1]", "Any[1, \"x\"]", "Item[Label(1)]", "Cell{Int}(1)", "Cell{Any}(1)",
                         "Constant{String}(\"x\")", "Pair2(1, \"x\")", "Link(1)"]
const COMPUTED_FUNCTIONS = ["show_pair", "show_nested", "show_document", "show_held", "show_link", "show_empty", "show_called", "show_wide", "show_selected", "show_many"]

@testset "`new` computes the types of a struct from its values" begin
    pairs = [(value, other) for value in COMPUTED_VALUES for (place, other) in enumerate(COMPUTED_VALUES) if value == other || place % 5 == length(value) % 5]
    calls = ["$name($hide($value), $hide($other))" for name in COMPUTED_FUNCTIONS for (value, other) in pairs for hide in ("", "hide")]
    append!(calls, ["show_named($hide($value), $hide($other))" for value in ("Label(1)", "Tag(\"a\")") for other in COMPUTED_VALUES for hide in ("", "hide")])
    @test find_call_differences(COMPUTED_TYPES, calls) == []
end

"A struct with `count` fields, whose constructor puts each value into a cell, as a document of an editor does, and two calls of it."
function make_wide_program(count)
    names = ["field$index" for index in 1:count]
    definitions = """
        abstract type AbstractCell end
        mutable struct Cell{T} <: AbstractCell
            value::T
        end
        struct Wide{$(join(("T$index<:AbstractCell" for index in 1:count), ","))}
            $(join(("$name::T$index" for (index, name) in enumerate(names)), "\n"))
            function Wide($(join((isodd(index) ? name : "$name::Any" for (index, name) in enumerate(names)), ", ")))
                $(join(("cell_of_$name = wrap($name)" for name in names), "\n"))
                return new{$(join(("typeof(cell_of_$name)" for name in names), ", "))}($(join(("cell_of_$name" for name in names), ", ")))
            end
        end
        function wrap(value::AbstractCell)
            return value
        end
        function wrap(value)
            return Cell(value)
        end
        function hide(value::Any)::Any
            return value
        end
        function show_wide(wide)
            return string(typeof(wide), wide.field1.value, wide.field$count.value)
        end
        """
    values = [("\"a$index\"", "$index", "Cell{Any}($index)")[mod1(index, 3)] for index in 1:count]
    return definitions, ["show_wide(Wide($(join(values, ", "))))", "show_wide(Wide($(join(("hide($value)" for value in values), ", "))))"]
end

# The largest document of the editor has 33 fields.
@testset "`new` computes the types of a struct with many fields" begin
    definitions, calls = make_wide_program(40)
    @test find_call_differences(definitions, calls) == []
    text, runs = make_call_program(definitions, calls)
    @test all(result -> startswith(result.text, "Wide{Cell{String}, Cell{Int64}, Cell{Any}, Cell{String}, "), run_calls(compile_program(text), runs))
end

"""
A program that makes 576 types of one struct in the order of random numbers, each one about 10 times. The run process keeps its last types in 256 places with two types each, so a type often finds one or two others of
this struct at its place. `count_right_types` counts the values whose parts have the types of the values that the constructor took.
"""
const MANY_TYPES = """
    struct Both{A,B}
        first::A
        second::B
        function Both(first, second)
            return new{typeof(first), typeof(second)}(first, second)
        end
    end
    function count_right_types(start::Int)::String
        parts = Any[1, 2.5, "x", nothing, true, 'a', :name, UInt8(7), Int8(-7), UInt16(7), Int16(-7), UInt32(7), Int32(-7), UInt64(7), Float32(2.5), [1], [2.5], ["x"], [true], ['a'], Any[1], [UInt8(7)], [Int8(-7)], [:name]]
        number = start
        count = 0
        for turn in 1:6000
            number = rem(number * 48271, 2147483647)
            first = parts[rem(number, 24) + 1]
            second = parts[rem(div(number, 24), 24) + 1]
            both = Both(first, second)
            if typeof(both.first) === typeof(first) && typeof(both.second) === typeof(second)
                count = count + 1
            end
        end
        return string(count)
    end
    """

@testset "a type that the run made is found again only for the same types" begin
    @test find_call_differences(MANY_TYPES, ["count_right_types($start)" for start in 1:3]) == []
end

# Each `Link{T}` needs the type `Link{Pack{T}}` for its field, so the work on it has no end in the run process. The stack of stock Julia gets full there too, and Julia then gives the length 0 with a
# warning.
const ENDLESS_TYPE = """
    struct Pack{T}
        value::T
    end
    struct Link{T}
        value::T
        next::Union{Nothing,Link{Pack{T}}}
    end
    function hide(value::Any)::Any
        return value
    end
    function count_links(value::T)::Int where {T}
        return length(Link{T}[])
    end
    make_sum(first::T) where {T} = second -> first + second
    function describe(value::Any)::String
        try
            return string(count_links(value)::Int)
        catch exception
            return string(exception)
        end
    end
    """

@testset "a full stack in the work on a new type leaves no half made type for the next call" begin
    # With a closure in its braces, the work on a new type also looks for this closure in each type below it.
    values = ["hide('a')", "hide(make_sum(1))"]
    text, runs = make_call_program(ENDLESS_TYPE, ["string(describe($value), \" \", describe($value))" for value in values])
    @test [result.text for result in run_calls(compile_program(text), runs)] == ["StackOverflowError() StackOverflowError()" for _ in values]
end

@testset "a wrong type in the braces of `new` is an error" begin
    form = "write each type in the braces of `new` as a type or as `typeof` of a variable, as in `new{T, typeof(value)}(value)`"
    limited_box = "struct Box{T<:Item}\n value::T\n function Box(value)\n return new{typeof(value)}(value)\n end\nend"
    make_text(call) = "struct Box{T}\n value::T\n function Box(value)\n return $call\n end\nend"
    for (call, message) in ("new{typeof(1)}(value)" => form, "new{typeof(value, value)}(value)" => form, "new{string(value)}(value)" => form,
                            "new{typeof(value)}(value; size = 1)" => "`new` takes no keyword")
        reading = CompilerInJulia.read_definitions(make_text(call), CompilerInJulia.make_names())
        @test (call, [last(split(text, "`: "; limit = 2)) for text in unique(reading.error_messages)]) == (call, [message])
    end
    @test unique(last.(find_errors(ask_about(make_text("new{typeof(value),Int}(value)"))))) == ["Box takes 1 type in its braces, and not 2"]
    # Without a variable of the name, `typeof(other)` is the type of a function.
    @test unique(last.(find_errors(ask_about(make_text("new{typeof(other)}(value)"))))) == ["there is no function other"]
    # For a type that only the run knows, the run looks at the limit.
    text = "abstract type Item end\nstruct Label <: Item\n size::Int\nend\n$limited_box\nfunction run(value)\n return string(typeof(Box(value)))\nend\nfunction hide(value::Any)::Any\n return value\nend\n"
    @test find_call_differences(text, ["run(Label(1))", "run(hide(Label(1)))", "run(hide(1))"]) == []
    @test unique(last.(find_errors(ask_about(replace(text, "Box(value)\n" => "Box(value::Int)\n"))))) == ["T of Box takes only a type below Item, and not Int"]
end

# The exact code for `String` has no method for an addition, so a value of the call stops the run, after the values before it.
@testset "a stop inside a call of `new` with computed types" begin
    text = """
        struct Row{A,B}
            first::A
            second::B
            function Row(first, values::Vector{T}, notes::Vector{Int}) where {T}
                return new{typeof(first), T}(note!(first, notes), values[1] + 1)
            end
        end
        function note!(value, notes::Vector{Int})
            push!(notes, 1)
            return value
        end
        function hide(value::Any)::Any
            return value
        end
        function run(first, values)::String
            notes = Int[]
            try
                return string(typeof(Row(first, values, notes)), " after ", length(notes))
            catch exception
                return string("an exception after ", length(notes), exception isa MethodError)
            end
        end
        """
    @test find_call_differences(text, ["run($first, $values)" for first in ("1", "hide(1)", "\"x\"", "hide(\"x\")") for values in ("[1]", "[\"a\"]", "Any[1]", "Any[\"a\"]", "[2.5]", "Int[]")]) == []
end

const LIMITED_TYPES = """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Keep{T<:Shape}
        shape::T
    end
    mutable struct Pages{T<:Shape,S<:Vector{T}}
        shape::T
        list::S
    end
    struct Holder{T}
        value::T
    end
    abstract type AbstractPart{T<:Shape} end
    struct Part{T} <: AbstractPart{Circle}
        value::T
    end
    struct Counted{N<:Shape}
        value::Int
    end
    struct Album{L<:Vector{<:Shape}}
        list::L
    end
    struct Own{T<:Shape}
        shape::Any
        function Own(value)
            return new{typeof(value)}(value)
        end
    end
    function hide(value)::Any
        return value
    end
    function find_type(value)
        return typeof(hide(value))
    end
    function keep(shape::T) where {T}
        return Keep{T}(shape)
    end
    function keep_list(shape::T) where {T}
        return Album{Vector{T}}([shape])
    end
    function keep_all(shape::T) where {T}
        return Keep{T}[]
    end
    function hold(shape::T) where {T}
        return Holder{Keep{T}}
    end
    function is_kept(value, shape::T) where {T}
        return value isa Keep{T}
    end
    function fill_pages(shape::T, item::S) where {T,S}
        return Pages{T,Vector{S}}(shape, [item])
    end
    function show_error(make)
        try
            return string("a value ", make())
        catch exception
            if exception isa TypeError
                io = IOBuffer()
                showerror(io, exception)
                return string(String(Base.take!(io)), "; ", repr(exception.func), " ", repr(exception.context))
            end
            return "another exception"
        end
    end
    """

"Calls that make a type in braces, which only the run knows. Most of them have a type outside of the limit of its type parameter."
const LIMITED_CALLS = ["Keep{find_type(1)}(1)", "Keep{find_type(1)}", "Keep{find_type(Circle(1))}(Circle(1))", "Keep{find_type(\"a\")}(Circle(1))", "Keep{find_type([1])}([1])", "Keep{find_type((1, 'a'))}((1, 'a'))",
                       "Keep{find_type((size = 1,))}", "Keep{find_type(Int)}", "Keep{find_type(nothing)}", "Keep{find_type(hide)}", "Keep{hide(Union{Int,String})}", "Keep{hide(Union{})}", "Keep{hide(Shape)}", "Keep{hide(Any)}",
                       "Keep{hide(Vector)}", "Pages{find_type(1),find_type([1])}", "Pages{find_type(Circle(1)),find_type([1])}", "Pages{find_type(Circle(1)),find_type(1)}", "Pages{find_type(Circle(1)),find_type([Circle(1)])}",
                       "Holder{Keep{find_type(1)}}", "Vector{Keep{find_type(1)}}", "Vector{Keep{find_type(1)}}()", "Tuple{Int,Keep{find_type(1)}}", "Union{Nothing,Keep{find_type(1)}}",
                       "AbstractPart{find_type(1)}", "Keep{Holder{find_type(1)}}", "Keep{Keep{find_type(Circle(1))}}", "Own(hide(1))", "Own(hide(Circle(1)))", "Own([hide(1)])", "keep(hide(1))", "keep(hide(Circle(1)))", "keep_list(hide(1))", "keep_list(hide((1, 'a')))", "keep_list(hide([2.5]))",
                       "keep_list(hide(2.5))", "keep_list(hide(Circle(1)))", "keep_all(hide(1))", "length(keep_all(hide(Circle(1))))", "hold(hide(1))", "hold(hide(Circle(1)))", "is_kept(hide(1), hide(2))", "is_kept(hide(Keep(Circle(1))), hide(Circle(2)))",
                       "fill_pages(hide(Circle(1)), hide(2))", "fill_pages(hide(Circle(1)), hide(Circle(2)))", "fill_pages(hide(1), hide(2))", "fill_pages(hide(\"a\"), hide(Circle(2)))", "Counted{hide(Circle)}(1)", "Counted{hide(3)}(1)", "Counted{hide(true)}(1)"]

@testset "a type outside of the limit of its type parameter throws the TypeError of Julia" begin
    @test find_call_differences(LIMITED_TYPES, ["show_error(() -> $call)" for call in LIMITED_CALLS]) == []
    # The reason of a run that no `catch` stops, also when a `catch` throws the exception again.
    text, runs = make_call_program(LIMITED_TYPES * "function run_open(text::String)\n return string(keep_list(hide(1)))\nend\nfunction run_again(text::String)\n try\n  return run_open(text)\n catch exception\n  rethrow()\n end\nend\n", String[])
    for result in run_calls(compile_program(text), ["run_open" => "a", "run_again" => "a"])
        @test (result.outcome, result.text) == (Giulia.stopped, "the braces of Album have Vector{Int64}, and the limit there is L<:(Vector{<:Shape})")
    end
end

@testset "a program that throws such an exception again and again makes no more types" begin
    # A run can make 65,536 types.
    text = LIMITED_TYPES * """
        function run(text::String)
            count = 0
            for _ in 1:70000
                try
                    keep_list(hide((1, 'a')))
                catch exception
                    count += exception isa TypeError
                end
            end
            return string(count, " ", show_error(() -> keep_list(hide((1, 'a')))), " ", typeof(keep(hide(Circle(1)))))
        end
        """
    result = only(run_calls(compile_program(text), ["run" => "a"]; time_limit = 60.0))
    @test result.text == "70000 TypeError: in Album, in L, expected L<:(Vector{<:Shape}), got Type{Vector{Tuple{Int64, Char}}}; :Album \"L\" Keep{Circle}"
end

@testset "the facts of a general method with `$make` have the TypeError of such a type" for make in ("Keep{T}", "Holder{Keep{T}}", "Keep{T}[]", "shape isa Keep{T}", "Keep{T}(shape)")
    text = LIMITED_TYPES * "function make(shape::T) where {T}\n return $make\nend\nfunction make_shape(shape::T) where {T<:Shape}\n return $make\nend\n"
    list_thrown(slot) = Compiler.read_summary(get_answer(ask_about(text), Compiler.ASK_SUMMARY, slot)).thrown
    @test "TypeError" in list_thrown("make(Any) where {*}") && !("TypeError" in list_thrown("make_shape(Shape) where {*}"))
end
