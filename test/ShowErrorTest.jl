# The texts of the exceptions: `showerror` for each exception of the language and for those of a program, the names of the calls in a `MethodError` and in the list
# of `catch_backtrace()`, and what the group `library/output.gl` of the library does with a text and with the keys of an `IOContext`. Stock Julia runs each program
# too, with its own functions in the place of those of the library.

load_helpers("Example", "InstanceUse", "LanguageRun", "LanguageText", "LibraryCalls", "NamedProgram", "NewServerUse", "ServerUse")

const ERROR_TYPES = """
    struct Point
        x::Int
        y::String
    end

    struct Empty end

    struct OwnError <: Exception
        code::Int
    end

    function Base.showerror(io::IO, exception::OwnError)
        print(io, "own error ", exception.code)
    end

    struct ShownError <: Exception
        code::Int
    end

    function Base.show(io::IO, exception::ShownError)
        print(io, "<", exception.code, ">")
    end

    struct PlainError <: Exception
        names::Vector{String}
    end

    mutable struct Cell
        span::Int
    end

    function hide(value::Any)::Any
        return value
    end

    function add_key(; size::Int)
        return size
    end

    function write_error(exception::Any)::String
        io = IOBuffer()
        showerror(io, exception)
        return String(Base.take!(io))
    end

    function get_part(items::Vector{Int}, index::Int)
        return items[index]
    end

    function get_text_byte(text::String, index::Int)
        return Int(codeunit(text, index))
    end

    function collect_items(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return numbers
    end
    """

# Code that throws, whose whole text of `showerror` is that of Julia.
const ERROR_CODE = [
    "get_part([1, 2, 3], 5)", "get_part(Int[], 0)", "get_text_byte(\"abc\", 9)", "get_text_byte(\"\", 1)", "[Point(1, \"a\")][2].x", "hide([1.5])[3]", "(1, \"a\")[get_part([3], 1)]",
    "div(1, get_part([0], 1))", "sqrt(-1.0)", "sqrt(-1.0f0)", "pop!(Int[])", "ncodeunits(Vector{String}(undef, 2)[1])", "hide(add_key)()", "hide(3)::String", "hide(Int)::String",
    "hide(Point)::Vector{Int}", "hide(Point(1, \"a\")).span", "hide(Empty()).span", "hide([1]).span", "error(\"a text\")", "throw(ArgumentError(\"x\"))",
    "throw(DomainError(Point(1, \"a\"), \"bad\"))", "throw(DomainError([1, 2], \"bad\"))", "throw(DomainError(\"a\", \"\"))", "throw(DomainError(collect_items(30), \"many\"))",
    "throw(UndefKeywordError(:a))", "throw(StackOverflowError())", "throw(InterruptException())", "throw(DivideError())", "throw(UndefRefError())", "throw(UndefVarError(:a, :local))", "throw(UndefVarError(:a, :static_parameter))", "throw(OverflowError(\"too large\"))",
    "throw(3)", "throw(\"text\")", "throw(Point(1, \"a\"))", "throw(OwnError(3))", "throw(ShownError(4))", "throw(PlainError([\"a\"]))", "throw(nothing)",
    "throw(StringIndexError(\"aé€b\", 3))", "throw(StringIndexError(\"é\", 2))", "throw(StringIndexError(\"€x\", 2))", "throw(StringIndexError(\"€x\", 3))",
    "throw(StringIndexError(\"é\\n\", 2))", "throw(StringIndexError(\"é\\\"\", 2))", "throw(StringIndexError(\"é\\\\\", 2))", "throw(StringIndexError(\"\\\$é\\\$\", 3))",
    "throw(StringIndexError(\"é\\u85\", 2))", "throw(StringIndexError(\"abc\", 9))", "throw(StringIndexError(\"abc\", 2))", "throw(StringIndexError(\"😀a\", 4))", "Char(1114112)",
    "throw(TypeError(Symbol(\"dict key\"), \"\", Float32, 0.1))", "throw(TypeError(Symbol(\"dict key\"), \"\", Float32, \"a\"))", "throw(TypeError(Symbol(\"dict key\"), \"\", Float32, collect_items(30)))", "throw(TypeError(Symbol(\"dict key\"), \"\", Float32, Point(1, \"a\")))", "throw(TypeError(Symbol(\"dict key\"), \"\", Float32, nothing))",
    "parse(Int, \"a\")", "parse(Int8, \"300\")", "2 ^ get_part([-2], 1)", "if hide(3)\n        return 1\n    end"]

# The text of a `FieldError` has no list of the fields of the type.
const FIELD_ERRORS = Dict(
    "hide(Point(1, \"a\")).span" => "FieldError: type Point has no field `span`", "hide(Empty()).span" => "FieldError: type Empty has no field `span`",
    "hide([1]).span" => "FieldError: type Array has no field `span`")

# The first line of an `InexactError` and of a `MethodError`. Julia then says why, and it names the methods with a similar name.
const CALL_TYPES = """
    struct Adder
        size::Int
    end

    struct Point
        x::Int
        y::Any
    end

    abstract type Shape end

    struct Circle <: Shape
        size::Int
    end

    function (adder::Adder)(value::Int)
        return adder.size + value
    end

    function area(value::Int)
        return value
    end

    function area(value::String)
        return value
    end

    function two(a::Any, b::Int)
        return 1
    end

    function two(a::Int, b::Any)
        return 2
    end

    function with_key(a::Int; width::Int)
        return a + width
    end

    function hide(value::Any)::Any
        return value
    end

    function hold(value::Int)
        return value
    end

    function get_number(items::Vector{Int})
        return items[1]
    end

    function write_first_line(exception::Any)::String
        io = IOBuffer()
        showerror(io, exception)
        text = String(Base.take!(io))
        for index in 1:ncodeunits(text)
            if codeunit(text, index) == 10
                bytes = UInt8[]
                for place in 1:(index - 1)
                    push!(bytes, codeunit(text, place))
                end
                return String(copy(bytes))
            end
        end
        return text
    end
    """

const CALL_CODE = [
    "UInt8(get_number([300]))", "UInt8(get_number([-1]))", "Int8(get_number([200]))", "UInt64(get_number([-1]))", "Int32(get_number([4294967296]))", "Int8(UInt8(get_number([200])))",
    "Int(UInt64(get_number([1])) << 63)", "UInt32(Int32(get_number([-5])))", "Int16(UInt16(get_number([65000])))", "Bool[get_number([2])]", "Bool[UInt8(get_number([2]))]",
    "Int(hide(1.5)::Float64)", "Int(hide(1.5f0)::Float32)", "UInt8(hide(1.5)::Float64)", "Bool[hide(0.5)::Float64]", "Int(hide(NaN)::Float64)", "UInt8(hide(300))", "UInt8(hide(-1))",
    "Int8(hide(UInt8(255)))", "Int8(hide(200))", "UInt64(hide(-1))", "Bool[hide(2)]", "Bool[hide(UInt8(2))]", "Int(hide(1.5))", "Int(hide(1.5f0))", "UInt8(hide(1.5))",
    "Int32(hide(UInt32(4000000000)))", "round(Int, hide(1.0e30)::Float64)", "round(UInt8, hide(300.4)::Float64)", "round(Int, hide(1.0e30))", "UInt8[hide(300)]", "area(hide(1.5))",
    "area(hide(nothing))", "area(hide([1, 2]))", "area(hide(Point(1, 2)))", "area(hide(area))", "area(hide(Int))", "area(hide(:a))", "area(hide('a'))", "two(hide(1), hide(2))",
    "two(hide(\"a\"), hide(\"b\"))", "hide(area)(1.5)", "hide(area)(1.5f0)", "hide(area)(hide(true))", "hide(3)(4)", "hide(\"a\")(1)", "hide(nothing)()", "hide(Circle(1))(1)",
    "hide(Adder(1))(\"a\")", "Adder(1)(hide(\"a\"))", "hide(Adder(1))(hide(1.5))", "hold(hide(\"a\"))", "Circle(hide(\"a\"))", "Point(hide(nothing), 1)", "Int[hide(\"a\")]",
    "Int[hide(nothing)]", "String[hide(1)]", "hide(1) + hide(\"a\")", "hide(\"a\") + 1", "hide(\"a\") - hide(\"b\")", "hide(nothing) < 1", "hide(nothing) > 1", "hide(\"a\") <= hide(2)",
    "hide(\"a\") >= hide(2)", "isless(hide(:a), hide(1))", "-hide(\"a\")", "!hide(1)", "!hide(\"a\")", "sqrt(hide(\"a\"))", "div(hide(\"a\"), 2)", "hide(1) & hide(1.5)",
    "hide(1) << hide(\"a\")", "xor(hide(1), hide(\"a\"))", "hide(\"a\") ^ hide(\"b\")", "length(hide(nothing))", "length(hide(Point(1, 2)))", "push!(hide(3), 1)", "push!(hide(\"a\"), 1)",
    "hide(nothing)[1]", "hide(Point(1, 2))[1]", "copy(hide(:a))", "pop!(hide(3))", "codeunit(hide(3), 1)", "ncodeunits(hide(3))", "Int(hide(\"a\"))", "Int(hide(nothing))",
    "Float64(hide(\"a\"))", "Bool[hide(\"a\")]", "UInt8(hide([1]))", "with_key(hide(\"a\"); width = 1)", "area(hide((1, \"a\")))", "area(hide((a = 1,)))", "area(hide(io -> 1))",
    "hide(area)(1, 2)", "hide(io -> 1)()", "hide(Adder(1))(1, 2)", "nameof(hide(5))", "supertype(hide(\"a\"))", "fieldnames(hide(5))"]

# Each other text than that of Julia: a type has the name that Giulia gives it, and a tuple has no types of its parts.
const CALL_ERRORS = Dict(
    "area(hide(Int))" => "no method matching area(::DataType)", "area(hide((1, \"a\")))" => "no method matching area(::Tuple)", "area(hide((a = 1,)))" => "no method matching area(::NamedTuple)",
    "div(hide(\"a\"), 2)" => "no method matching div(::String, ::Int64)",
    "hide(io -> 1)()" => "no method matching (::closure 1 of fail_CLOSURE())()",
    "area(hide(io -> 1))" => "no method matching area(::closure 1 of fail_CLOSURE())")

# The code of a function with type parameters for one list of types. It stops at the place where Julia finds no method for the values.
const STOP_TYPES = string(CALL_TYPES, """

    function get_half(value::Float64)
        return value / 2
    end

    function measure(value::T) where {T}
        return get_half(value)
    end

    function measure_later(value::T) where {T}
        try
            area(hide(1.5))
        catch exception
            write_first_line(exception)
        end
        return get_half(value)
    end

    function compare(value::T, other::T) where {T}
        return value > other
    end

    function add(value::T, other::S) where {T,S}
        return value + other
    end

    function store_number(value::T)::Int where {T}
        return value
    end

    function make_point(value::T) where {T}
        return Point(value, 1)
    end

    function put(items::Vector{T}, value::S) where {T,S}
        push!(items, value)
        return length(items)
    end

    function read_first(value::T) where {T}
        return value[1]
    end

    function read_at(value::T, place::Any) where {T}
        return value[place]
    end

    function count_items(value::T) where {T}
        count = 0
        for item in value
            count = count + 1
        end
        return count
    end

    function call_value(value::T) where {T}
        return value("a")
    end

    const DEPTH = ScopedValue(0)

    function read_last(value::T) where {T}
        return value[end]
    end

    function read_inner_last(value::T) where {T}
        return [value][1][end]
    end

    function list_numbers(value::T) where {T}
        return length(Int[1, value])
    end

    function set_depth(value::T) where {T}
        return with(() -> DEPTH[], DEPTH => value)
    end

    function call_with_depth(value::T) where {T}
        return with(value, DEPTH => 1)
    end

    function call_type(value::T, other::S) where {T,S}
        return T(other)
    end

    struct Holder{T}
        value::T
    end

    function make_holder(value::Int)
        return Holder(value)
    end

    function call_type_alone(value::T) where {T}
        return T()
    end

    function compare_less(value::T, other::S) where {T,S}
        return value < other
    end

    function compare_at_most(value::T, other::S) where {T,S}
        return value <= other
    end

    function compare_at_least(value::T, other::S) where {T,S}
        return value >= other
    end

    function store_first(items::T, value::S) where {T,S}
        items[1] = value
        return 1
    end

    function store_last(items::T, value::S) where {T,S}
        items[end] = value
        return 1
    end

    struct Price
        value::Int
    end

    function Base.round(price::Price)
        return price.value
    end

    function round_both(value::T, other::S) where {T,S}
        return round(value, other)
    end
    """)
const STOP_CODE = [
    "measure(1)", "measure(\"a\")", "measure_later(1)", "compare(nothing, nothing)", "add(1, \"a\")", "add(\"a\", \"b\")", "store_number(\"a\")", "store_number(nothing)",
    "make_point(\"a\")", "put([1], \"a\")", "read_first(nothing)", "read_first(Point(1, 2))", "read_at(nothing, 1)", "read_at(Point(1, 2), \"a\")", "count_items(nothing)",
    "call_value(3)", "call_value(Point(1, 2))", "call_value(Adder(1))", "read_last(nothing)", "read_last(Point(1, 2))", "read_inner_last(Point(1, 2))", "list_numbers(\"a\")",
    "set_depth(\"a\")", "call_with_depth(3)", "call_with_depth(Adder(1))", "call_type([1], 2)", "call_type([\"a\"], \"a\")", "call_type(1, \"a\")", "call_type_alone(1)",
    "call_type(make_holder(1), \"a\")", "call_type([make_holder(1)], 2)", "call_type_alone(make_holder(1))",
    "compare_less(1, \"a\")", "compare_less(nothing, nothing)", "compare_less(Point(1, 2), 1)", "compare_at_most(1, \"a\")", "compare_at_most(nothing, 1)", "compare_at_least(1, \"a\")",
    "store_first(\"abc\", \"a\")", "store_first(\"abc\", 'x')", "store_first((1, \"a\"), \"a\")", "store_first(nothing, 1)", "store_first(:a, 1)", "store_first(Point(1, 2), 1)",
    "store_first(5, 1)", "store_first([1], \"a\")", "store_last(\"abc\", 'x')", "store_last((1, 2), 3)", "store_last(nothing, 1)", "store_last(:a, 1)", "round_both(Price(1), 1)",
    "round_both(Point(1, 2), 1)"]

make_statement(code) = startswith(code, r"throw|error") ? code : startswith(code, r"if|push!") ? string(code, "\n    return nothing") : string("return ", code)

"A program with one function for each code, which gives the text of its exception."
make_error_program(types, codes, write_error) = string(types, "\n", (string("function fail_", index, "()::Any\n    ", make_statement(code), "\nend\n\nfunction run_", index,
    "(text::String)\n    try\n        fail_", index, "()\n    catch exception\n        return ", write_error, "(exception)\n    end\n    return \"no error\"\nend\n\n") for (index, code) in enumerate(codes))...)

"The calls whose text is neither that of Julia nor a known other one."
function find_other_texts(types, codes, write_error, known_texts)
    differences = find_differences(make_error_program(types, codes, write_error), ["run_$index" => "" for index in eachindex(codes)]; is_interpreted = true)
    get_index(call) = parse(Int, chopprefix(call[1], "run_"))
    function is_known(call, result)
        code = codes[get_index(call)]
        return haskey(known_texts, code) && chopprefix(result.text, "MethodError: ") == replace(known_texts[code], "CLOSURE" => get_index(call))
    end
    return [(codes[get_index(call)], expected, result) for (call, expected, result) in differences if !is_known(call, result)]
end

# The functions of the library, which stock Julia has itself.
const OUTPUT_FUNCTIONS = replace(read(joinpath(dirname(@__DIR__), "library", "library", "output.gl"), String), r"[₀-₉]+" => "")
const CONTEXT_TYPES = """
    struct Point
        x::Int
        y::Any
    end

    struct Item
        name::String
        parts::Vector{Any}
    end

    function Base.show(io::IO, item::Item)
        depth = get(io, :depth, 0)::Int
        print(io, "item ", item.name, " at ", depth)
        if get(io, :compact, false) === true
            return
        end
        for part in item.parts
            print(io, " ")
            show(IOContext(io, :depth => depth + 1), part)
        end
    end

    struct OwnError <: Exception
        code::Int
    end

    function Base.showerror(io::IO, exception::OwnError)
        print(io, "own error ", exception.code, get(io, :limit, false))
    end

    function hide(value::Any)::Any
        return value
    end

    function count_up(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return numbers
    end

    function write_pair(io::IO, first, second)
        print(io, first, "=")
        show(io, second)
    end

    function write_type(io::IO)
        print(io, get(io, :typeinfo, Any), get(io, :typeinfo, nothing), get(io, :other, 3), get(io, :SHOWN_SET, 1.5))
    end

    function make_text(write_values, value)::String
        io = IOBuffer()
        write_values(io, value)
        return String(take!(io))
    end

    function write_open(text::String)::String
        io = IOBuffer()
        print(hide(io), 1, true)
        println(hide(io), hide("a"))
        print(hide(io))
        println(hide(io))
        show(hide(io), "b")
        show(hide(io), Point(1, 2))
        show(hide(io), hide(1.5f0))
        showerror(hide(io), OwnError(3))
        showerror(hide(io), hide(DivideError()))
        write(hide(io), "c")
        print(hide(3), 1)
        println(hide(4))
        println(hide(Point(1, 2)), 3, hide("d"))
        return String(take!(io))
    end

    function show_wrong(value)::String
        show(value, 1)
        return "no error"
    end

    function show_wrong_error(value)::String
        showerror(value, OwnError(1))
        return "no error"
    end

    struct Asker
        level::Int
    end

    function Base.show(io::IO, asker::Asker)
        print(io, get(io, :typeinfo, Any), get(io, :typeinfo, 1))
        if asker.level > 0
            show(io, [Asker(asker.level - 1)])
        end
    end

    # The functions below get an output without a written type, so only the run knows whether it is an `IO`.
    function write_limited(io, value)
        show(IOContext(io, :limit => true), value)
        return nothing
    end

    function write_deeper(io, value)
        inner = IOContext(io, :limit => true, :other => value, :depth => get(io, :depth, 0)::Int + 5)
        write_keys(inner)
        show(inner, value)
    end

    function write_part(io::Union{Nothing,IO}, value)
        show(IOContext(io, :limit => true), value)
        return nothing
    end

    function write_keys(io)
        print(io, "<", get(io, :limit, 0), get(io, :depth, 0), get(io, :typeinfo, 0), ">")
    end

    function change_keys(io, other)
        write_keys(IOContext(io, other))
        return nothing
    end

    function keep_keys(io)
        write_keys(IOContext(io))
        return nothing
    end

    struct ByteList <: IO
        bytes::Vector{UInt8}
    end

    function Base.write(list::ByteList, byte::UInt8)
        push!(list.bytes, byte)
        return 1
    end

    function write_to_list()::Vector{UInt8}
        list = ByteList(UInt8[])
        write_limited(list, count_up(25))
        write_limited(hide(list), "a")
        change_keys(hide(list), IOContext(IOBuffer(), :depth => 3))
        return list.bytes
    end

    function write_with_keys(text::String)::String
        io = IOBuffer()
        with_depth = IOContext(io, :depth => 4)
        write_limited(io, text)
        write_limited(hide(io), hide(count_up(25)))
        write_limited(with_depth, Item("a", Any[1]))
        write_part(hide(io)::IO, 2)
        write_keys(IOContext(hide(with_depth), :limit => false))
        write_keys(IOContext(hide(io), :typeinfo => Int, :limit => 1, :limit => 2))
        change_keys(io, with_depth)
        change_keys(IOContext(io, :limit => true), hide(with_depth))
        change_keys(with_depth, io)
        write_keys(IOContext(io, hide(with_depth)))
        write_keys(IOContext(hide(io), with_depth))
        keep_keys(io)
        keep_keys(hide(with_depth))
        return String(take!(io))
    end

    function note(notes::Vector{Int}, number::Int)
        push!(notes, number)
        return number
    end

    # The first line of the text of the exception of a call.
    function write_failure(work)::String
        io = IOBuffer()
        try
            work()
        catch exception
            text = sprint(showerror, exception)
            for index in 1:ncodeunits(text)
                byte = codeunit(text, index)
                if byte == 0x0a
                    return String(take!(io))
                end
                write(io, byte)
            end
        end
        return String(take!(io))
    end

    # Julia computes each value of the call before it looks for the method.
    function note_values(io)::String
        notes = Int[]
        try
            IOContext(io, :depth => note(notes, 1), :limit => note(notes, 2))
        catch
            push!(notes, 3)
        end
        return string(notes)
    end
    """

const CONTEXT_CODE = [
    "write_open(text)", "show_wrong(3)", "show_wrong(\"a\")", "show_wrong_error(3)", "sprint(io -> println(io))", "sprint(io -> print(io))", "sprint(io -> show(io, Item(\"a\", Any[1])))",
    "sprint(show, \"a\")", "sprint(print, \"a\")", "sprint(show, Point(1, 2.5f0))", "sprint(show, hide(Item(\"a\", Any[Item(\"b\", Any[1, true])])))", "sprint(print, Item(\"a\", Any[]))",
    "sprint(show, count_up(25))", "sprint(show, count_up(25); context = IOContext(IOBuffer(), :limit => true))",
    "sprint(show, Item(\"a\", Any[Item(\"b\", Any[])]); context = IOContext(IOBuffer(), :compact => true, :limit => true))",
    "sprint(show, Item(\"a\", Any[Item(\"b\", Any[])]); context = IOContext(IOBuffer(), :depth => 7))", "sprint(showerror, OwnError(3))",
    "sprint(showerror, OwnError(3); context = IOContext(IOBuffer(), :limit => 5))", "sprint(showerror, ErrorException(\"a\"))", "sprint(showerror, 3)",
    "sprint(showerror, hide(DivideError()))", "sprint(showerror, OwnError(3), Any[])", "sprint(write_pair, 1, \"b\")", "sprint((io, a, b, c) -> print(io, a, b, c), 1, \"b\", nothing)", "sprint(io -> print(io, 1, 2))", "sprint(write_type)",
    "sprint(write_type; context = IOContext(IOBuffer(), :typeinfo => Int, :other => [1]))", "sprint(write_type; context = IOContext(IOBuffer()))",
    "sprint(write_type; context = IOBuffer())", "sprint(write_type; context = IOContext(IOContext(IOBuffer(), :other => 1), :other => 2))",
    "sprint(write_type; context = IOContext(IOContext(IOBuffer(), :other => 1), IOBuffer()))", "repr(count_up(30); context = IOContext(IOBuffer(), :limit => true))",
    "repr(hide(count_up(30)); context = IOContext(IOBuffer(), :limit => true))", "repr(1.5f0; context = IOContext(IOBuffer(), :typeinfo => Float32))", "repr(3; context = nothing)",
    "repr(\"a\"; context = IOBuffer())", "repr([1, 2]; context = IOContext(IOBuffer(), :typeinfo => Vector{Int}))",
    "repr([true]; context = IOContext(IOBuffer(), :typeinfo => Vector{Bool}))", "repr([true]; context = IOContext(IOBuffer(), :typeinfo => Any))",
    "repr(true; context = IOContext(IOBuffer(), :typeinfo => Bool))", "repr((1, true); context = IOContext(IOBuffer(), :typeinfo => Tuple{Int,Bool}))", "make_text(show, \"a\")",
    "make_text(print, \"a\")", "string(make_text(write, \"abc\"), 1)", "make_text(hide(show), Point(1, 2))", "make_text(showerror, ArgumentError(\"b\"))", "repr(Asker(2))",
    "repr([Asker(1)])", "repr((Asker(1), 2))", "repr(Point(1, Asker(1)))", "repr(Any[Asker(0)])", "repr((a = Asker(0), b = 1))",
    "sprint(show, Asker(0); context = IOContext(IOBuffer(), :typeinfo => Asker))",
    "string(typeof(IOContext(IOBuffer(), :limit => true)) === typeof(IOContext(IOBuffer())), IOContext(IOBuffer(), :a => 1) isa IO)", "repr(show)", "string(show, showerror, write)",
    "sprint(show, [show])", "sprint(show, :a; sizehint = 5)",
    "sprint(io -> begin\n        f = show\n        f(io, \"x\")\n        f(io, Point(1, 2))\n        g = showerror\n        g(io, OwnError(1))\n        g(io, OwnError(1), Any[])\n    end)",
    "sprint(print, true)", "sprint(show, nothing)", "sprint(show, Int)", "sprint(show, 'a')", "sprint(write_limited, count_up(25))", "sprint(write_limited, hide(count_up(25)))",
    "sprint(write_limited, Item(\"a\", Any[1]); context = IOContext(IOBuffer(), :depth => 3))", "sprint(write_deeper, Item(\"a\", Any[1]); context = IOContext(IOBuffer(), :depth => 3))",
    "sprint(write_deeper, count_up(25))", "sprint(write_part, count_up(25))", "sprint(io -> show(IOContext(io, :limit => true), count_up(25)))", "string(write_to_list())", "write_with_keys(text)",
    "note_values(IOBuffer())", "note_values(5)", "write_failure(() -> write_limited(5, 1))", "write_failure(() -> write_limited(nothing, 1))", "write_failure(() -> write_limited(text, 1))",
    "write_failure(() -> write_part(nothing, 1))", "write_failure(() -> change_keys(5, IOBuffer()))", "write_failure(() -> change_keys(IOBuffer(), 5))",
    "write_failure(() -> change_keys(Point(1, 2), hide([text])))", "write_failure(() -> keep_keys(5))",
    "write_failure(() -> IOContext(hide(5), :typeinfo => Int, :depth => hide(text), :other => Any[1], :limit => nothing))",
    "write_failure(() -> IOContext(hide(show), :limit => :a, :other => (1, text)))", "write_failure(() -> IOContext(IOBuffer(), hide(nothing)))"]

const CONTEXT_PROGRAM = string(CONTEXT_TYPES, "\n", (string("function run_", index, "(text::String)\n    return ", code, "\nend\n\n") for (index, code) in enumerate(CONTEXT_CODE))...)

"The calls of the functions of the library whose results are not those of the functions of Julia. `is_direct` says whether an executable compiles the program."
function find_other_outputs(is_direct)
    calls = ["run_$index" => "" for index in eachindex(CONTEXT_CODE)]
    results = run_calls(compile_program(string(OUTPUT_FUNCTIONS, "\n", CONTEXT_PROGRAM); is_direct), calls)
    program_module = define_in_julia(string("using Base: take!\n", CONTEXT_PROGRAM); is_interpreted = true)
    return [(code, expected, result) for (call, code, result) in zip(calls, CONTEXT_CODE, results) for expected in (run_in_julia(program_module, call...),) if !is_same(expected, result)]
end

# A list of calls has the names of the methods that waited, and of more than 20 calls only the first and the last ones.
const TRACE_PROGRAM = """
    struct Adder
        size::Int
    end

    function (adder::Adder)(value::Int)
        if value > 2
            error("too large")
        end
        return adder.size + value
    end

    function call_later(work, value::Int)
        return work(value) + 1
    end

    function fall(count::Int)::Int
        if count == 0
            throw(ArgumentError("the end"))
        end
        return fall(count - 1) + 1
    end

    function with_key(a::Int; width::Int)
        return fall(a) + width
    end

    function write_trace(work)::String
        try
            work()
        catch exception
            return sprint_error(exception, catch_backtrace())
        end
        return "no error"
    end

    function sprint_error(exception::Any, backtrace::Any)::String
        io = IOBuffer()
        showerror(io, exception, backtrace)
        return String(Base.take!(io))
    end

    function climb(items::Vector{Int}, count::Int)::Int
        if count == 0
            throw(ArgumentError("the end"))
        end
        push!(items, count)
        found = climb(items, count - 1)
        push!(items, found)
        return length(items)
    end

    function run_1(text::String)
        return write_trace(() -> fall(2))
    end

    function run_2(text::String)
        return write_trace(() -> Adder(1)(3))
    end

    function run_3(text::String)
        return write_trace(() -> call_later(value -> Adder(value)(value), 5))
    end

    function run_4(text::String)
        return write_trace(() -> with_key(0; width = 2))
    end

    function run_5(text::String)
        return write_trace(() -> wait(@async fall(1)))
    end

    function run_6(text::String)
        return sprint_error(ArgumentError("a"), Any[])
    end

    function run_7(text::String)
        try
            sprint_error(ArgumentError("a"), nothing)
        catch exception
            return sprint_error(exception, Any[])
        end
        return "no error"
    end

    function run_8(text::String)
        return write_trace(() -> climb(Int[], 11))
    end

    function run_9(text::String)
        return write_trace(() -> climb(Int[], 118))
    end
    """

const CLIMB_LINE = "climb(::Vector{Int64}, ::Int64)"
const TRACES = [
    "ArgumentError: the end\nStacktrace:\n [1] fall(::Int64)\n [2] (::closure 1 of run_1(String))()\n [3] write_trace(::Any)",
    "too large\nStacktrace:\n [1] (::Adder)(::Int64)\n [2] (::closure 1 of run_2(String))()\n [3] write_trace(::Any)",
    "too large\nStacktrace:\n [1] (::Adder)(::Int64)\n [2] (::closure 2 of run_3(String))(::Any)\n [3] call_later(::Any, ::Int64)\n [4] write_trace(::Any)",
    "ArgumentError: the end\nStacktrace:\n [1] fall(::Int64)\n [2] with_key(::Int64; width::Int64)\n [3] (::closure 1 of run_4(String))()\n [4] write_trace(::Any)",
    string("TaskFailedException\nStacktrace:\n [1] (::closure 1 of run_5(String))()\n [2] write_trace(::Any)\n\n    nested task error: ArgumentError: the end\n    Stacktrace:\n",
           "     [1] fall(::Int64)\n     [2] (::closure 2 of run_5(String))()"),
    "ArgumentError: a",
    "MethodError: Cannot `convert` an object of type Nothing to an object of type Base.Backtrace",
    string("ArgumentError: the end\nStacktrace:\n", (string(lpad("[$place]", 5), " $CLIMB_LINE\n") for place in 1:12)..., " [13] (::closure 1 of run_8(String))()\n [14] write_trace(::Any)"),
    string("ArgumentError: the end\nStacktrace:\n", (string(lpad("[$place]", 6), " $CLIMB_LINE\n") for place in 1:15)..., "      ⋮\n", (" [$place] $CLIMB_LINE\n" for place in 117:119)...,
           " [120] (::closure 1 of run_9(String))()\n [121] write_trace(::Any)")]

# The `show` and `showerror` of the cells of the editor. The language has no type with a parameter, so a cell keeps the type of its value in a field.
const CELL_PROGRAM = """
    struct Computation
        computation::Function
    end

    function Base.show(io::IO, marker::Computation)
        print(io, "Computation(", marker.computation, ")")
    end

    mutable struct ReactiveCell
        value_type::Any
        value::Any
        computation::Union{Nothing,Computation}
        is_valid::Bool
    end

    function Base.show(io::IO, cell::ReactiveCell)
        kind = "computation"
        if cell.computation === nothing
            kind = "value"
        end
        if cell.value_type === Any
            print(io, "Cell(")
        else
            print(io, "ReactiveCell{", cell.value_type, "}(")
        end
        print(io, kind, ", ")
        if cell.is_valid
            show(io, cell.value)
        else
            print(io, "<invalid>")
        end
        print(io, ")")
    end

    mutable struct MutableCell
        value::Any
    end

    function Base.show(io::IO, cell::MutableCell)
        print(io, "MutableCell(")
        show(io, cell.value)
        print(io, ")")
    end

    struct UntrackedValue
        value::Any
    end

    struct UntrackedCell
        value_type::Any
        computation::Any
    end

    function Base.show(io::IO, cell::UntrackedCell)
        computation = cell.computation
        if computation isa UntrackedValue
            print(io, "UntrackedCell{", cell.value_type, "}(")
            show(io, computation.value)
            print(io, ")")
        else
            print(io, "UntrackedCell{", cell.value_type, "}(computation)")
        end
    end

    struct CellCycleException <: Exception
        cell::ReactiveCell
    end

    function Base.showerror(io::IO, exception::CellCycleException)
        kind = "Cell"
        if !(exception.cell.value_type === Any)
            kind = "ReactiveCell{\$(exception.cell.value_type)}"
        end
        print(io, "a ", kind, " read itself while it computed")
    end

    struct RecordedCellFaultException <: Exception
        exception::Any
        scope::Any
    end

    function Base.showerror(io::IO, recorded::RecordedCellFaultException)
        print(io, "a fault that a scope recorded: ")
        showerror(io, recorded.exception)
    end

    struct ForeignCellWriteException <: Exception
        task::Task
        cell_type::Any
    end

    function Base.showerror(io::IO, exception::ForeignCellWriteException)
        print(io, "ForeignCellWriteException: the task ", exception.task, " wrote a ", exception.cell_type, " that the print of an editor reads, and that task does ",
              "not own the cells. Post the write with `run_on_editor_task!`.")
    end

    function compute()
        return 3
    end

    function read_failed(exception::Any)::String
        try
            throw(exception)
        catch caught
            return sprint(showerror, caught)
        end
    end

    """
# Each code with the text that the tests of the cells need.
const CELL_TEXTS = [
    "repr(Computation(compute))" => "Computation(compute)", "repr(ReactiveCell(Any, 2, nothing, true))" => "Cell(value, 2)",
    "repr(ReactiveCell(Any, nothing, Computation(compute), false))" => "Cell(computation, <invalid>)", "repr(ReactiveCell(Int, 2, nothing, true))" => "ReactiveCell{Int64}(value, 2)",
    "repr(ReactiveCell(Int, 3, Computation(compute), true))" => "ReactiveCell{Int64}(computation, 3)", "repr(MutableCell(1))" => "MutableCell(1)",
    "repr(MutableCell(\"a\"))" => "MutableCell(\"a\")", "repr(UntrackedCell(Int, UntrackedValue(3)))" => "UntrackedCell{Int64}(3)",
    "repr(UntrackedCell(Int, compute))" => "UntrackedCell{Int64}(computation)", "read_failed(CellCycleException(ReactiveCell(Any, 1, nothing, true)))" => "a Cell read itself while it computed",
    "read_failed(CellCycleException(ReactiveCell(Int, 1, nothing, true)))" => "a ReactiveCell{Int64} read itself while it computed",
    "read_failed(RecordedCellFaultException(ErrorException(\"x\"), nothing))" => "a fault that a scope recorded: x",
    "repr(MutableCell(ReactiveCell(Any, Any[1, :a], nothing, true)); context = IOContext(IOBuffer(), :limit => true))" => "MutableCell(Cell(value, Any[1, :a]))",
    "string(endswith_text(read_failed(ForeignCellWriteException(current_task(), Int)), \"Post the write with `run_on_editor_task!`.\"))" => "true"]
const CELL_CALLS = string(replace(CELL_PROGRAM, r"(?<=\n)    " => ""), """
    function endswith_text(text::String, part::String)
        for index in 1:ncodeunits(part)
            if codeunit(text, ncodeunits(text) - ncodeunits(part) + index) != codeunit(part, index)
                return false
            end
        end
        return true
    end

    """, (string("function run_", index, "(text::String)\n    return ", code, "\nend\n\n") for (index, (code, _)) in enumerate(CELL_TEXTS))...)

# Some tests write the name of a function into the text of an exception, and some only throw it.
const CALL_PROGRAM = """
    function area(size::Int)
        return size * size
    end

    function fail(size::Int)
        error("no size")
    end

    function hide(value::Any)::Any
        return value
    end

    function test_list()
        io = IOBuffer()
        try
            fail(1)
        catch exception
            showerror(io, exception, catch_backtrace())
        end
        return length(Base.take!(io)) > 30
    end

    function test_text()
        io = IOBuffer()
        try
            fail(1)
        catch exception
            showerror(io, exception, catch_backtrace())
        end
        return String(Base.take!(io)) == "no size\\nStacktrace:\\n [1] fail(::Int64)\\n [2] test_text()"
    end

    function test_method()
        io = IOBuffer()
        try
            area(hide("a"))
        catch exception
            showerror(io, exception)
        end
        return length(Base.take!(io)) > 30
    end

    function count_area(size::T) where {T}
        return area(size)
    end

    function test_stop()
        io = IOBuffer()
        try
            count_area("a")
        catch exception
            showerror(io, exception)
        end
        return length(Base.take!(io)) > 30
    end

    function test_no_text()
        try
            area(hide("a"))
        catch exception
            return exception isa MethodError
        end
        return false
    end

    function test_no_list()
        try
            fail(1)
        catch exception
            return exception isa ErrorException
        end
        return false
    end
    """
const CALL_NAME_NOTE = string("the test gave the same in both programs when it ran again; a name in a text of the run changed: fail is now stop_work; ",
                              "a run for an explanation has an empty list of calls")

@testset "showerror" begin
    @testset "the text of each exception is that of Julia" begin
        differences = find_other_texts(ERROR_TYPES, ERROR_CODE, "write_error", FIELD_ERRORS)
        foreach(difference -> println(difference), differences)
        @test isempty(differences)
    end

    @testset "a number that does not fit and a call without a method have the first line of Julia" begin
        differences = find_other_texts(CALL_TYPES, CALL_CODE, "write_first_line", CALL_ERRORS)
        foreach(difference -> println(difference), differences)
        @test isempty(differences)
    end

    @testset "a code for one list of types that stops has the first line of Julia" begin
        differences = find_other_texts(STOP_TYPES, STOP_CODE, "write_first_line", Dict{String,String}())
        foreach(difference -> println(difference), differences)
        @test isempty(differences)
    end

    @testset "`sprint`, the keys of an `IOContext`, and `show` as a value give what Julia gives" begin
        for is_direct in (false, true)
            differences = find_other_outputs(is_direct)
            foreach(difference -> println(difference), differences)
            @test isempty(differences)
        end
    end

    @testset "a list of calls has the names of the methods" begin
        results = run_calls(compile_program(TRACE_PROGRAM), ["run_$index" => "" for index in eachindex(TRACES)])
        @test [result.text for result in results] == TRACES
    end

    @testset "the cells of the editor print as in Julia" begin
        calls = ["run_$index" => "" for index in eachindex(CELL_TEXTS)]
        @test [result.text for result in run_calls(compile_program(string(OUTPUT_FUNCTIONS, "\n", CELL_CALLS)), calls)] == last.(CELL_TEXTS)
        program_module = define_in_julia(CELL_CALLS; is_interpreted = true)
        @test [run_in_julia(program_module, call...)[2] for call in calls] == last.(CELL_TEXTS)
    end

    @testset "a new name repeats exactly the tests that wrote it into a text" begin
        with_server() do server
            run_tests() = (answer = ask_server(server, "test", "main"; input = "").text; (parse(Int, match(r"\"passed\": (\d+)", answer)[1]), read_list(answer, "ran")))
            @test set_without_tests(server, "main", CALL_PROGRAM)
            @test run_tests() == (6, Set(["test_list()", "test_text()", "test_method()", "test_stop()", "test_no_text()", "test_no_list()"]))
            ask_server(server, "rename", "main", "fail", "stop_work"; input = "")
            @test run_tests() == (5, Set(["test_list()", "test_text()"]))
            @test contains(ask_server(server, "explain", "main", "test_text()"; input = "").text, CALL_NAME_NOTE)
            ask_server(server, "rename", "main", "area", "square"; input = "")
            @test run_tests() == (5, Set(["test_method()", "test_stop()"]))
        end
    end

    @testset "the server in the language names the calls too" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = ask_json(send, arguments...; input)
                run_tests() = (answer = ask("test", "main"); (answer["passed"], Set(answer["ran"])))
                @test ask("set", "main"; input = CALL_PROGRAM)["errors"] == []
                @test first(run_tests()) == 6                    # the server ran them at the edit
                ask("rename", "main", "fail", "stop_work")
                @test run_tests() == (5, Set(["test_list()", "test_text()"]))
                @test ask("explain", "main", "test_text()")["note"] == CALL_NAME_NOTE
                ask("rename", "main", "area", "square")
                @test run_tests() == (5, Set(["test_method()", "test_stop()"]))
                # A later request writes the list that an earlier one kept.
                send("start", "main", "first")
                evaluate(code) = ask("evaluate", "first", "-"; input = code)
                evaluate("kept = Any[]\ntry\n    stop_work(1)\ncatch exception\n    push!(kept, exception)\n    push!(kept, catch_backtrace())\nend")
                evaluate("try\n    square(hide(\"a\"))\ncatch exception\n    push!(kept, exception)\nend")
                write_kept(arguments) = evaluate("io = IOBuffer()\nshowerror(io, $arguments)\nreturn String(Base.take!(io))")["value"]
                @test write_kept("kept[1], kept[2]") == repr("no size\nStacktrace:\n [1] stop_work(::Int64)")
                @test write_kept("kept[3]") == repr("MethodError: no method matching square(::String)")
                send("stop", "first")
            end
        end
    end
end

@testset "an exception keeps another one with its calls" begin
    bodies = ["""
        text = ""
        try
            error("a")
        catch exception
            kept = CapturedException(exception, catch_backtrace())
            text = string(typeof(kept.ex), first(split(sprint(showerror, kept), '\\n')), kept isa Exception)
        end
        return text""", """
        text = ""
        try
            try
                text = string([1][3])
            catch exception
                throw(CapturedException(exception, catch_backtrace()))
            end
        catch exception
            text = string(typeof(exception), exception.ex isa BoundsError)
        end
        return text"""]
    @test compare_bodies(CALL_LIBRARY * read_groups("exception.gl"), "", bodies) == []
end
