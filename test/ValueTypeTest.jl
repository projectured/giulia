# The functions `ismutable` and `isbits` ask for the type of a value. The code has the answer for a value of an exact type, and the run process finds it for a value
# of an open type. Both answers are the ones of stock Julia. `isbitstype` of the type of a value gives the answer of `isbits`.

load_helpers("LanguageRun", "LanguageText", "NewServerUse", "OpenStep")

const VALUE_TYPE_PROGRAM = TEXT_FUNCTIONS * """
    struct Plain
        x::Int
        y::Float64
    end
    struct Empty
    end
    struct Outer
        plain::Plain
        empty::Empty
        flag::Bool
    end
    struct WithText
        x::Int
        text::String
    end
    struct WithUnion
        x::Union{Nothing,Int}
    end
    struct WithOpen
        x
    end
    struct WithSymbol
        x::Symbol
    end
    struct WithType
        x::DataType
    end
    struct WithPointer
        x::Ptr{UInt8}
        y::Char
    end
    struct WithTuple
        x::Tuple{Int,Bool}
    end
    struct WithOpenTuple
        x::Tuple{Int,Any}
    end
    struct WithNames
        x::@NamedTuple{a}
    end
    struct WithNothing
        x::Nothing
    end
    struct WithFunction
        x::Function
    end
    struct WithArray
        x::Vector{Int}
    end
    mutable struct Count
        n::Int
    end
    mutable struct Blank
    end
    struct WithCount
        x::Count
    end
    struct Deep
        x::WithCount
    end
    struct Own <: Exception
        n::Int
    end
    struct Holder{T}
        x::T
    end
    struct Both{T}
        x::T
        y
    end
    struct Written{T}
        x::Tuple{Any,T}
    end
    function make_written(value::T)::Written{T} where {T}
        return Written{T}((1, value))
    end
    mutable struct Slot{T}
        x::T
    end
    @noinline function get_open(value)
        return value
    end
    @noinline function ask_open(value)::String
        return string(ismutable(value), " ", isbits(value))
    end
    @noinline function ask_same(value::T)::String where {T}
        return string(ismutable(value), " ", isbits(value))
    end
    function double(x::Int)
        return 2 * x
    end
    function make_adder(x::Int)
        return y -> x + y::Int
    end
    function make_reader(x)
        return () -> x
    end
    function make_text_reader(x::String)
        return () -> x
    end
    function make_type_reader(x::DataType)
        return () -> x
    end
    function make_pair_reader(x::Tuple{Int,Any})
        return () -> x
    end
    function make_counter()
        n = 0
        return () -> (n = n + 1)
    end
    function get_exception(kind::Int)::Any
        try
            if kind == 1
                return [1][kind + 1]
            elseif kind == 2
                return div(kind, kind - 2)
            elseif kind == 3
                throw(Own(3))
            elseif kind == 4
                return get_open(kind)::String
            elseif kind == 5
                return double(get_open("a"))
            elseif kind == 6
                return Char(kind + 1114111)
            elseif kind == 7
                return Int(String(copy(UInt8[255]))[1])
            elseif kind == 8
                return fetch(@async error("a"))
            end
            return Int(kind + 0.5)
        catch exception
            return exception
        end
    end
    """

# Each value is asked in the function that makes it, in a method with a type parameter, and in a method that knows no type of it.
const ASKED_VALUES = [
    "5", "UInt8(5)", "true", "1.5", "1.5f0", "'a'", "\"text\"", ":name", "nothing", "Int", "Plain", "Count", "Any", "Tuple{Int,Bool}", "Vector{Int}", "[1]", "Any[1]", "Plain[]", "String[]",
    "()", "(1, true)", "(1, \"a\")", "(1, :a)", "((1, 'a'), 2)", "((1, \"a\"), 2)", "(1, Int)", "(1, [2])", "(1, nothing)", "(1, Count(1))", "(1, Plain(1, 2.0))", "(get_open(1), 2)",
    "(get_open(\"a\"), 2)", "(1, (2, get_open(3)))", "(1, (2, get_open(:a)))", "(1, WithOpen(1))", "(1, double)", "(;)", "(; a = 1)", "(; a = \"a\")", "(; a = 1, b = (2, 'a'))", "(; a = get_open(1))",
    "(; a = get_open(\"a\"))", "@NamedTuple{a}[(a = 1,)][1]", "@NamedTuple{a, b::Int}[(a = 1, b = 2)][1]", "@NamedTuple{a::Int, b::Bool}[(a = 1, b = true)][1]",
    "(1, @NamedTuple{a}[(a = 1,)][1])", "make_reader(@NamedTuple{a}[(a = 1,)][1])", "WithNames((a = 1,))", "WithNames((a = 1,)).x", "Ptr{UInt8}(C_NULL)", "C_NULL",
    "Plain(1, 2.0)", "Empty()", "Outer(Plain(1, 2.0), Empty(), true)", "WithText(1, \"a\")", "WithUnion(1)", "WithUnion(nothing)", "WithOpen(1)", "WithSymbol(:a)", "WithType(Int)",
    "WithPointer(Ptr{UInt8}(C_NULL), 'a')", "WithTuple((1, true))", "WithOpenTuple((1, 2))", "WithNothing(nothing)", "WithFunction(double)", "WithArray([1])", "Count(1)", "Blank()", "WithCount(Count(1))",
    "Deep(WithCount(Count(1)))", "Own(1)", "Holder(1)", "Holder(\"a\")", "Holder(Plain(1, 2.0))", "Holder(Count(1))", "Holder((1, true))", "Holder((1, \"a\"))", "Slot(1)", "Slot(\"a\")",
    "double", "length", "+", "x -> x", "make_adder(1)", "make_reader(1)", "make_reader(\"a\")", "make_reader(Count(1))", "make_reader((1, 'a'))", "make_reader((1, \"a\"))",
    "make_text_reader(\"a\")", "make_type_reader(Int)", "make_pair_reader((1, 2))", "make_pair_reader((1, :a))", "make_counter()", "make_reader(make_adder(1))", "make_reader(make_reader(\"a\"))",
    "Holder(make_reader(1))", "Holder(make_reader(\"a\"))", "Holder(make_reader((1, 'a')))", "Holder(make_pair_reader((1, 2)))", "Holder(make_pair_reader((1, :a)))", "Holder(Holder(make_reader(1)))",
    "make_reader(Holder(make_reader(1)))", "make_reader(Holder(make_reader(\"a\")))", "(1, Holder(make_reader(1)))", "(; a = Holder(make_reader(1)))", "Holder((1, make_reader(1)))", "Holder((; a = make_reader(1)))",
    "Holder((; a = make_reader(\"a\")))", "Both(make_reader(1), 2)", "make_written(make_reader(1))", "Holder(make_adder(1))", "Holder(make_counter())", "Holder(double)", "Slot(make_reader(1))", "[make_reader(1)]",
    "WeakRef(Count(1))", "current_task()", "IOBuffer()", "IOContext(IOBuffer(), :key => 1)", "FieldError(Plain, :z)", "StringIndexError(\"é\", 2)", "DomainError(1, \"a\")", "UndefKeywordError(:a)", "StackOverflowError()", "OverflowError(\"a\")", "TypeError(:f, \"a\", Int, 1)", "Base.Condition()",
    "ErrorException(\"a\")", "ArgumentError(\"a\")", "DivideError()"]

# These values have an open type also in the function that makes them, and no method with a type parameter takes one.
const OPEN_VALUES = ["Any[Count(1)][1]", "Any[1][1]", "WithUnion(1).x", "WithUnion(nothing).x", "WithOpen(\"a\").x", "WithOpenTuple((1, :a)).x[2]", ["get_exception($kind)" for kind in 1:9]...]

"The statement that adds the answers for a value, and that of a method with a type parameter where `has_type` says it."
ask_value(value, has_type) = "push!(texts, string(ismutable($value), \" \", isbits($value), \", \", ask_open($value), $(has_type ? "\", \", ask_same($value), " : "")\"; \"))"

@testset "`ismutable` and `isbits` give the answer of Julia for each kind of value" begin
    text = "$(VALUE_TYPE_PROGRAM)function run_values(text::String)::String\ntexts = String[]\n$(join([ask_value.(ASKED_VALUES, true); ask_value.(OPEN_VALUES, false)], "\n"))\nreturn combine_texts(texts)\nend\n"
    results, expected = only(run_calls(compile_program(text), ["run_values" => ""])), run_in_julia(define_in_julia(text; is_interpreted = true), "run_values", "")
    @test results.outcome == Giulia.passed == expected[1]
    values = [ASKED_VALUES; OPEN_VALUES]
    found, right = (split(chopsuffix(answers, "; "), "; ") for answers in (results.text, expected[2]))
    @test length(found) == length(right) == length(values)
    @test [(value, answer, julia_answer) for (value, answer, julia_answer) in zip(values, found, right) if answer != julia_answer] == []
end

# `typeof` takes no tuple whose type only the run knows, and `isbitstype` takes no type with a closure in it that has a variable of an open type.
const OPEN_CLOSURES = filter(value -> occursin(r"make_(pair_)?reader\(", value) && !startswith(value, r"\(|\[|Slot"), ASKED_VALUES)
const TYPED_VALUES = filter(value -> !startswith(value, r"\(|@NamedTuple") && !endswith(value, ").x") && !(value in OPEN_CLOSURES), ASKED_VALUES)
const VALUE_BITS_PROGRAM = """
    $(VALUE_TYPE_PROGRAM)@noinline function ask_open_bits(value)::String
        return string(isbitstype(typeof(value)), " ", isbits(value))
    end
    @noinline function ask_same_bits(value::T)::String where {T}
        return string(isbitstype(T), " ", isbitstype(typeof(value)), " ", isbits(value))
    end
    """

"The statement that adds what `isbitstype` says about the type of a value, in the functions of `ask_value`."
ask_bits(value) = "push!(texts, string(isbitstype(typeof($value)), \" \", isbits($value), \", \", ask_open_bits($value), \", \", ask_same_bits($value), \"; \"))"

@testset "`isbitstype` of the type of a value gives the answer of `isbits`" begin
    text = "$(VALUE_BITS_PROGRAM)function run_values(text::String)::String\ntexts = String[]\n$(join(ask_bits.(TYPED_VALUES), "\n"))\nreturn combine_texts(texts)\nend\n"
    results, expected = only(run_calls(compile_program(text), ["run_values" => ""])), run_in_julia(define_in_julia(text; is_interpreted = true), "run_values", "")
    @test results.outcome == Giulia.passed == expected[1]
    found, right = (split(chopsuffix(answers, "; "), "; ") for answers in (results.text, expected[2]))
    @test length(found) == length(right) == length(TYPED_VALUES)
    @test [(value, answer, julia_answer) for (value, answer, julia_answer) in zip(TYPED_VALUES, found, right) if answer != julia_answer] == []
    @test all(answer -> length(unique(split(answer, r",? "))) == 1, found)
end

@testset "`isbitstype` takes no type of a closure that Julia names by the value of a variable" begin
    closure_text = VALUE_BITS_PROGRAM * join(("function run_$index(text::String)::String\nreturn ask_open_bits($value)\nend\n" for (index, value) in enumerate(OPEN_CLOSURES))) *
                   "function run_same(text::String)::String\nreturn ask_same_bits(Holder(make_reader(1)))\nend\n"
    results = run_calls(compile_program(closure_text), [["run_$index" => "" for index in eachindex(OPEN_CLOSURES)]; "run_same" => ""])
    @test [name => result.text for (name, result) in zip([OPEN_CLOSURES; "run_same"], results) if (result.outcome, result.text) != (Giulia.stopped, Compiler.OPEN_VARIABLE_FAULT)] == []
    messages = [message for value in OPEN_CLOSURES for (_, _, message) in find_errors(ask_about("$(VALUE_BITS_PROGRAM)function f()\nreturn isbitstype(typeof($value))\nend\n"))]
    @test messages == fill(Compiler.OPEN_VARIABLE_FAULT, length(OPEN_CLOSURES))
end

# The use that makes the fact "exact types" a no, for the body of a method with these arguments, or "" when the method has exact types.
const TYPE_FACTS = [
    "return ismutable(plain)" => "", "return isbits(plain)" => "", "return isbits((1, plain, 'a'))" => "", "return ismutable((1, value))" => "", "return isbits(WithOpen(1))" => "",
    "return ismutable(value)" => "ismutable", "return isbits(value)" => "isbits", "return ismutable(maybe)" => "ismutable", "return isbits(own)" => "isbits"]

"The use that makes the fact a no, and whether the machine code of the method agrees."
function find_type_use(body::String)
    slot = "f(Plain, Any, Union{Nothing,Plain}, Exception)"
    program = ask_about("$(VALUE_TYPE_PROGRAM)function f(plain::Plain, value, maybe::Union{Nothing,Plain}, own::Exception)\n$body\nend\n")
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    is_right = isempty(find_errors(program)) && check_exact_types(program, slot)[2]
    summary.values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES && return "", is_right
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
    return program.names.texts[cause.name], is_right && cause.kind == Compiler.STEP_OPEN_USE
end

@testset "only a question about a value of an open type asks the run process, and it breaks no other fact" begin
    @test [body => found for (body, use) in TYPE_FACTS for found in [find_type_use(body)] if found != (use, true)] == []
    # The checker refuses a restriction that a method breaks.
    text = "$(VALUE_TYPE_PROGRAM)function f(value)::Bool\nkeeps(no_outside_effect, reads_only, ends, same_result, throws_nothing, makes_nothing)\nreturn ismutable(value) || isbits(value)\nend\n"
    @test find_errors(ask_about(text)) == []
end

@testset "the two functions are no values, and a method of them is refused" begin
    get_messages(text) = [Compiler.show_function_types(message) for (_, _, message) in find_errors(ask_about(VALUE_TYPE_PROGRAM * text))]
    @test get_messages("function f(values::Vector{Int})\n    return map(isbits, values)\nend\n") == ["isbits is a function of the language, which is no value; write a closure that calls it, such as `value -> isbits(value)`"]
    @test_throws "`ismutable` of Julia takes no method of a program here" ask_about("$(VALUE_TYPE_PROGRAM)function Base.ismutable(value::Plain)\n    return true\nend\n")
end

@testset "an edit that makes a struct mutable runs the tests again that ask for its type" begin
    program = """
        struct Scope
            depth::Int
        end
        @noinline function get_open(value)
            return value
        end
        function test_exact()
            return !ismutable(Scope(1)) && isbits(Scope(1))
        end
        function test_open()
            return !ismutable(get_open(Scope(1))) && isbits(get_open(Scope(1)))
        end
        function test_other()
            return isbits(get_open(1))
        end
        """
    with_both_servers() do ask
        @test contains(ask("set"; input = program), "\"passed\": 3")
        answer = ask("set"; input = "mutable struct Scope\n    depth::Int\nend")
        @test contains(answer, "\"ran_count\": 2") && contains(answer, "\"test\": \"test_exact()\", \"outcome\": \"failed\"") && contains(answer, "\"test\": \"test_open()\", \"outcome\": \"failed\"")
        @test contains(ask("set"; input = "struct Scope\n    depth::Int\nend"), "\"passed\": 3")
        # A field with a text is no bits, and the struct can still not change.
        answer = ask("set"; input = "struct Scope\n    depth::Any\nend")
        @test contains(answer, "\"ran_count\": 2") && count("\"outcome\": \"failed\"", answer) == 2
    end
end
