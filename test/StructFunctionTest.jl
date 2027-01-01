# A struct that is a function: the methods of the call of a value, such as `function (limit::AtLeast)(value::Int)`, compared with stock Julia, also where a
# run ends with an error.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const STRUCT_FUNCTION_TEXT = TEXT_FUNCTIONS * """
    struct AtLeast
        bound::Int
    end
    function (limit::AtLeast)(value::Int)
        return value >= limit.bound
    end
    function (limit::AtLeast)(value::String)
        return ncodeunits(value) >= limit.bound
    end
    struct Scale <: Function
        factor::Int
    end
    function (scale::Scale)(value::Int, more::Int = scale.factor; extra::Int = 0)
        return value * scale.factor + more + extra
    end
    abstract type Shape end
    struct Circle <: Shape
        radius::Int
    end
    struct Square <: Shape
        side::Int
    end
    struct Plain <: Shape
        size::Int
    end
    function (::Shape)()
        return "a shape"
    end
    function (circle::Circle)(factor::Int)
        return make_number_text(3 * circle.radius * factor)
    end
    function (square::Square)(factor::Int)
        return make_number_text(square.side * factor)
    end
    mutable struct Counter
        count::Int
        names::Vector{String}
    end
    function (counter::Counter)()
        counter.count = counter.count + 1
        return counter.count
    end
    function (counter::Counter)(name::String)
        push!(counter.names, name)
        return name
    end
    struct Either
        size::Int
    end
    function (either::Either)(first::Int, second)
        return "first"
    end
    function (either::Either)(first, second::Int)
        return "second"
    end
    function tell(value)
        if value isa Int
            return make_number_text(value)
        elseif value isa String
            return value
        elseif value isa Bool
            if value
                return "true"
            end
            return "false"
        elseif value === nothing
            return "nothing"
        end
        return "another value"
    end
    function count_values(test, values::Vector{Int})
        count = 0
        for value in values
            if test(value)::Bool
                count = count + 1
            end
        end
        return count
    end
    function map_values(f::Function, values::Vector{Int})
        texts = String[]
        for value in values
            push!(texts, tell(f(value)))
        end
        return join_texts(texts, " ")
    end
    function run_known(text::String)
        limit = AtLeast(2)
        return join_texts([tell(limit(1)), tell(limit(2)), tell(limit(text)), tell(AtLeast(9)(10))], " ")
    end
    function run_open(text::String)
        return join_texts([tell(count_values(AtLeast(3), [1, 3, 5])), tell(count_values(x::Int -> x > 3, [1, 3, 5])), map_values(Scale(4), [1, 2])], " ")
    end
    function run_default(text::String)
        scale = Scale(ncodeunits(text))
        return join_texts([tell(scale(10)), tell(scale(10, 5))], " ")
    end
    function find_shape(text::String)::Shape
        if text == ""
            return Circle(1)
        elseif text == "a"
            return Square(2)
        end
        return Plain(3)
    end
    function run_above(text::String)
        return join_texts([find_shape(text)(), Circle(2)(), Plain(2)(), Circle(2)(5)], " ")
    end
    function run_counter(text::String)
        counter = Counter(ncodeunits(text), String[])
        first = counter()
        counter(text)
        counter("more")
        second = counter()
        return join_texts([tell(first), tell(second), join_texts(counter.names, "+"), tell(counter.count)], " ")
    end
    function run_closure(text::String)
        counter = Counter(0, String[])
        limit = AtLeast(3)
        step = () -> counter()
        test = value -> limit(value)
        step()
        step()
        return join_texts([tell(counter.count), tell(test(ncodeunits(text)))], " ")
    end
    function run_field(text::String)
        tests = Any[]
        push!(tests, AtLeast(1))
        push!(tests, Scale(2))
        push!(tests, tell)
        texts = String[]
        for test in tests
            push!(texts, tell(test isa Function))
        end
        push!(texts, tell(tests[1](3)))
        push!(texts, tell(tests[2](3)))
        push!(texts, tell(tests[2](3, 4)))
        return join_texts(texts, " ")
    end
    function fail_shape(text::String)
        return find_shape(text)(4)
    end
    function find_value(text::String)
        values = Any[]
        push!(values, AtLeast(1))
        push!(values, Scale(3))
        push!(values, Circle(1))
        push!(values, Plain(1))
        push!(values, Counter(0, String[]))
        push!(values, Either(1))
        push!(values, 5)
        push!(values, tell)
        return values[ncodeunits(text) + 1]
    end
    function fail_none(text::String)
        return tell(find_value(text)())
    end
    function fail_number(text::String)
        return tell(find_value(text)(1))
    end
    function fail_text(text::String)
        return tell(find_value(text)(text))
    end
    function fail_two(text::String)
        return tell(find_value(text)(2, 3))
    end
    function fail_mixed(text::String)
        return tell(find_value(text)(2, "x"))
    end
    function run_caught(text::String)
        try
            return tell(find_value(text)(1))
        catch exception
            if exception isa MethodError
                return "no method"
            end
            return "another error"
        end
    end
    """

const VALUE_PLACES = ["a"^count for count in 0:7]

"The calls of the functions of the program that get a text."
function make_struct_function_calls()
    names = [String(found.captures[1]) for found in eachmatch(r"^function ((?:run|fail)_\w+)\(text::String\)"m, STRUCT_FUNCTION_TEXT)]
    has_places(name) = startswith(name, "fail_") || name == "run_caught"
    return [name => argument for name in names for argument in (has_places(name) ? VALUE_PLACES : ["", "a", "abc"])]
end

@testset "a struct that is a function" begin
    calls = make_struct_function_calls()
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(STRUCT_FUNCTION_TEXT, calls; copy_limit) == []
    end
end

"The errors of a program with the function `f`, whose block is `body`."
find_call_errors(body) = [message for (_, _, message) in find_errors(ask_about("""
    abstract type Shape end
    struct Circle <: Shape
        radius::Int
    end
    struct Plain
        size::Int
    end
    struct Either
        size::Int
    end
    function (shape::Shape)(factor::Int)
        return factor
    end
    function (either::Either)(first::Int, second)
        return 1
    end
    function (either::Either)(first, second::Int)
        return 2
    end
    function f(circle::Circle, shape::Shape, plain::Plain, either::Either, mixed::Union{Circle, Nothing}, other)
        $body
    end
    """))]

# All tuples have one type number, so the run process compares the types in the tuple with those of the methods.
@testset "the call of an open struct selects a method by the types in a tuple" begin
    text = """
        struct Pair
            first::Int
        end
        struct Reader
            size::Int
        end
        struct Only
            size::Int
        end
        function (reader::Reader)(is_deep::Bool, item::Tuple{UInt16,Pair})
            return reader.size + item[2].first
        end
        function (reader::Reader)(item::Pair, other)
            return 10 * item.first
        end
        function (reader::Reader)(item::Pair, other::Union{Int,@NamedTuple{size::Int}})
            return 100 * item.first
        end
        function (reader::Reader)(item::Pair)
            return item.first
        end
        function (only::Only)(is_deep::Bool, item::Tuple{UInt16,Int})
            return item[2]
        end
        function call_open(reader, first, second)
            try
                return string(reader(first, second)::Int)
            catch exception
                if exception isa MethodError
                    return "no method"
                end
                return "another exception"
            end
        end
        function read_known(text::String)
            return string(Reader(1)(true, (UInt16(1), Pair(5))), " ", Reader(1)(Pair(2), 5), " ", Reader(1)(Pair(2), (size = 5,)))
        end
        function read_open(text::String)
            return string(call_open(Reader(1), Pair(2), 5), " ", call_open(Reader(1), Pair(2), "a"), " ", call_open(Reader(1), true, 5), " ", call_open(Only(1), true, (UInt16(1), 5)), " ",
                          call_open(Only(1), true, (1, 5)))
        end
        function read_tuple(text::String)
            return call_open(Reader(1), true, (UInt16(1), Pair(5)))
        end
        function read_named_tuple(text::String)
            return call_open(Reader(1), Pair(2), (size = 5,))
        end
        function read_other_tuple(text::String)
            return call_open(Reader(1), Pair(2), (1, 5))
        end
        """
    for is_direct in (false, true)
        @test find_differences(text, [name => "" for name in ("read_known", "read_open", "read_tuple", "read_named_tuple", "read_other_tuple")]; is_direct) == []
    end
end

# The type `Wrap` stands for each type that the run makes with this name, and a method can take only some of these types.
const MADE_CALLS = """
    struct Wrap{T}
        value::T
    end
    (wrap::Wrap{Float64})(number::Int) = string("real ", wrap.value, " ", number)
    (wrap::Wrap{Float64})(number::Int, other::Int) = string("two ", wrap.value, " ", number + other)
    struct Both{T}
        value::T
    end
    (both::Both{Float64})(number::Int) = string("real ", number)
    (both::Both)(text::String) = string("each ", text)
    struct Rest{T}
        value::T
    end
    (rest::Rest{Float64})(number::Int; size = 1) = string("real ", number, " ", size)
    (rest::Rest{Int})(all...) = string("list ", length(all))
    abstract type Shape{T} end
    struct Round{T} <: Shape{T}
        size::T
    end
    (shape::Shape{Float64})(number::Int) = string("shape ", shape.size, " ", number)
    mutable struct Cell{T}
        value::T
    end
    (cell::Cell{<:Real})(number::Int) = string("number ", cell.value, " ", number)
    struct Pair2{A,B}
        first::A
        second::B
    end
    (pair::Pair2{A,A})(number::A) where {A} = string("same ", pair.first, pair.second, number)
    (pair::Pair2{String})(number::Int) = string("text ", pair.first, number)
    hide(value)::Any = value
    make_wrap(value::Any)::Any = Wrap(value)
    make_both(value::Any)::Any = Both(value)
    make_rest(value::Any)::Any = Rest(value)
    make_round(value::Any)::Any = Round(value)
    make_cell(value::Any)::Any = Cell(value)
    make_pair(first::Any, second::Any)::Any = Pair2(first, second)
    call(value, number) = value(number)
    """

@testset "a method for one type of a struct takes a value whose type only the run made" begin
    makes = ("make_wrap", "make_both", "make_rest", "make_round", "make_cell")
    calls = [["$make(hide($value))(hide($number))" for make in makes for value in ("2.5", "1", "\"a\"") for number in ("3", "\"b\"")];
             ["applicable($make(hide($value)), hide($number))" for make in makes for value in ("2.5", "1", "\"a\"") for number in ("3", "\"b\"")];
             ["make_wrap(hide(2.5))(hide(1), 2)", "make_wrap(hide(1))(hide(1), 2)", "make_wrap(hide(2.5))()", "make_rest(hide(2.5))(hide(3); size = 2)", "make_rest(hide(1))(hide(3); size = 2)", "make_rest(hide(1))()",
              "make_rest(hide(1))(1, 2, hide(3))", "make_rest(hide(2.5))(1, 2)", "call(make_wrap(hide(2.5)), 3)", "call(Wrap(2.5), 3)", "call(Wrap(1), 3)"];
             ["make_pair(hide($first), hide($second))(hide($number))" for (first, second) in ("1" => "2", "1" => "\"b\"", "\"a\"" => "\"b\"", "\"a\"" => "2", "2.5" => "3.5") for number in ("3", "\"c\"", "4.5")]]
    @test find_call_differences(MADE_CALLS, ["string($call)" for call in calls]) == []
end

@testset "the errors of a call of a struct" begin
    for (body, message) in ("return plain(1)" => "a call needs a function, plain gives Plain",
                            "return circle(\"a\")" => "there is no ::(Circle, String); the methods for this value are ::(Shape, Int)",
                            "return circle()" => "there is no ::(Circle); the methods for this value are ::(Shape, Int)",
                            "return shape(\"a\")" => "there is no ::(Shape, String); the methods for this value are ::(Shape, Int)",
                            "return either(1, 2)" => "the call ::(Either, Int, Int) fits ::(Either, Any, Int) and ::(Either, Int, Any), and none of them accepts fewer types; " *
                                                     "write a method for ::(Either, Int, Int), or make one of them narrower")
        @test find_call_errors(body) == [message]
    end
    for body in ("return circle(1) + shape(2)", "return mixed(1)", "return other(1)", "return either(1, \"a\") + either(\"a\", 1)")
        @test find_call_errors(body) == []
    end
    # An error after the one of a function that calls itself does not depend on the questions that the compiler asked before.
    body = "again = f(circle, shape, plain, either, mixed, other)\n    shape(\"a\")\n    return again"
    @test find_call_errors(body) == ["f(Circle, Shape, Plain, Either, Union{Nothing,Circle}, Any) calls itself and has no written result type",
                                     "there is no ::(Shape, String); the methods for this value are ::(Shape, Int)"]
    # The call of a struct makes a value when its method reads a field with a tuple of an open type, as the call of a function does.
    reads(type) = [message for (_, _, message) in find_errors(ask_about("""
        abstract type Shape end
        mutable struct Box <: Shape
            part::$type
        end
        mutable struct Reader
            name::String
        end
        function (reader::Reader)(shape::Shape)
            part = shape.part
            return 1
        end
        function f(reader::Reader, box::Box)
            declares(!makes)
            return reader(box)
        end
        """))]
    @test reads("Int") == []
    @test reads("Tuple{Any,Int}") == ["::(Reader, Shape) can make a value, and the method declares `!makes`"]
    @test Compiler.show_function_types("there is no ::(Circle, String); the methods are ::(Shape), Vector{::(Box{Int}, Int)} and x::(a)") ==
          "there is no (::Circle)(String); the methods are (::Shape)(), Vector{(::Box{Int})(Int)} and x::(a)"
end

# A text of a program, such as that of an `error`, can have the start of such a type and nothing behind it.
@testset "each start of a text with a type of a function is a text for a person: $text" for (text, shown) in [
        ("a Closure {1, f(Int)} here", "a closure 1 of f(Int) here"), ("Closure {12, request aabbcc} gives nothing", "closure 12 of a request gives nothing"), ("Closure {1, value WHITE()}", "closure 1 of WHITE"),
        ("Vector{Typeof {width}}", "Vector{typeof(width)}"), ("the type NamedTuple{:width,Tuple{Int}}", "the type @NamedTuple{width::Int}"), ("there is no ::(Circle, String)", "there is no (::Circle)(String)")]
    @test Compiler.show_function_types(text) == shown
    @test all(Compiler.show_function_types(first(text, count)) isa String for count in eachindex(text))
    # A start without a comma is no type.
    @test Compiler.show_function_types("Closure {1") == "Closure {1"
end
