# The four operators whose methods only the language has, `===`, `!==`, `isa` and `<:`, as values of a program, compared with stock Julia, and the messages about them.

load_helpers("KeptObjects", "LanguageRun", "LanguageText")

const OPERATOR_VALUE_HEAD = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Dot <: Shape
        size::Int
    end
    mutable struct Cell
        value::Int
    end
    struct Holder{F}
        test::F
    end
    struct Named
        test::Function
    end
    @noinline function hide(value)
        return value
    end
    function show_error(exception)
        if exception isa MethodError
            return "MethodError"
        elseif exception isa TypeError
            return string("TypeError ", exception.expected, " ", repr(exception.got))
        end
        return "another exception"
    end
    function run(func, args, kwargs)
        return func(args...; kwargs...)
    end
    function run_list(func, args)
        return func(args...)
    end
    function run_two(func::F, first, second) where {F}
        return func(first, second)
    end
    function run_exact(func::F, first::S, second::T)::Bool where {F,S,T}
        return func(first, second)
    end
    # Each call of an operator, or its exception.
    function call_all(operator, values)
        texts = String[]
        for first in values
            for second in values
                try
                    push!(texts, repr(operator(first, second)))
                catch exception
                    push!(texts, show_error(exception))
                end
            end
        end
        return join_texts(texts, " ")
    end
    """

# The statements of a function `run_…(text::String)`, whose variable `size` is the length of the text.
const OPERATOR_VALUES = [
    "test_as_julia" => "return string(run(===, (1, 1), ()), run(===, (1, size), ()), run(!==, (text, \"ab\"), ()), run(isa, (size, Int), ()), run(<:, (Int, Real), ()))",
    "list" => "return string(run_list(===, (size, 2)), run_list(!==, Any[size, 2]), run_list(isa, (text, Union{Int,String})), run_list(<:, (Dot, Shape)))",
    "identical" => "cell = Cell(1)\nreturn call_all(===, Any[1, 1.0, size, text, \"ab\", :ab, nothing, Dot(2), Dot(size), cell, cell, Cell(1), (1, \"a\"), Int, Shape, ===, isa])",
    "different" => "cell = Cell(1)\nreturn call_all(!==, Any[1, 1.0, size, text, \"ab\", :ab, nothing, Dot(2), Dot(size), cell, cell, Cell(1), (1, \"a\"), Int, Shape])",
    "types" => "return call_all(isa, Any[1, size, text, nothing, Dot(2), Int, Any, Shape, Dot, Union{Int,String}, Vector{Int}, Vector, DataType, Function, isa])",
    "below" => "return call_all(<:, Any[Int, Real, Any, Shape, Dot, Union{Int,String}, Vector{Int}, Vector, Function, String, Tuple{Int}, Tuple{Real}])",
    "no_type" => "return call_all(<:, Any[Int, size, text, nothing])",
    "known" => "same = ===\nother = !==\nfits = isa\nbelow = <:\nreturn string(same(size, 2), other(size, 2), fits(size, Int), fits(text, Int), below(Dot, Shape), below(Shape, Dot))",
    "known_type" => "fits = isa\nvalue = hide(size)\ntype = hide(Int)\nreturn string(fits(value, Int), fits(value, String), fits(value, type), fits(1, type), fits(value, Vector{Int}))",
    "known_open" => "same = ===\nvalue = hide(size)\nreturn string(same(value, 2), same(value, value), same(value, nothing), same(2, value))",
    "parameter" => "return string(run_two(===, size, 2), run_two(!==, size, 2), run_two(isa, text, String), run_two(<:, Int, Integer), run_exact(===, size, 2), run_exact(!==, text, text), run_exact(isa, size, Int), run_exact(<:, Int, String))",
    "hidden" => "return string(hide(===)(size, 2), hide(!==)(size, 2), hide(isa)(size, String), hide(<:)(Int, Any))",
    "in_parentheses" => "return string((===)(size, 2), (!==)(size, 2), (isa)(size, Int), (<:)(Int, Any), ===(size, 2), isa(size, Int), <:(Int, Real))",
    "in_an_array" => "texts = String[]\nfor operator in [===, !==, ==, isequal]\npush!(texts, string(operator, \" \", operator(size, 2)))\nend\nreturn join_texts(texts, \" \")",
    "in_a_tuple" => "pair = (===, isa)\nreturn string(pair[1](size, 2), pair[2](size, Int), pair)",
    "field" => "return string(Holder(===).test(size, 2), Holder(isa).test(size, Int), Named(!==).test(size, 2), Named(<:).test(Int, Any))",
    "text" => "return string(===, \" \", !==, \" \", isa, \" \", <:, \" \", repr(===), \" \", repr(isa), \" \", repr(<:), \" \", repr((!==, 1)))",
    "type" => "return string(typeof(===), \" \", typeof(isa), \" \", typeof(<:), \" \", (===) isa Function, \" \", typeof(!==) <: Function)",
    "same" => "return string((===) === (===), (===) === (!==), isequal(isa, isa), hide(<:) === (<:), (==) === (===))",
    "choice" => "operator = size > 1 ? (===) : (!==)\nreturn string(operator(1, 1), operator(1, 2))",
    "keyword" => "compare = (first, second; by = ===) -> by(first, second)\nreturn string(compare(size, 2), compare(size, 2; by = !==), compare(size, 2; by = ==))",
    "closure" => "find = (operator, other) -> value -> operator(value, other)\nfits = find(isa, String)\nreturn string(fits(text), fits(size), find(===, size)(2))",
    "fails_isa" => "return string(hide(isa)(1, size))",
    "fails_below" => "return string(hide(<:)(size, Int))",
    "fails_known" => "fits = isa\nreturn string(fits(1, hide(size)))"]

make_operator_values() = OPERATOR_VALUE_HEAD * join("""
    function run_$name(text::String)
        size = ncodeunits(text)
        $(replace(statements, "\n" => "\n    "))
    end
    """ for (name, statements) in OPERATOR_VALUES)

@testset "an operator of the language as a value" begin
    text = make_operator_values()
    calls = ["run_$name" => argument for (name, _) in OPERATOR_VALUES for argument in ("", "ab")]
    for settings in ((; ), (; copy_limit = 0), (; safety_level = 2))
        @test find_differences(text, calls; settings...) == []
    end
    @test find_differences(compile_program(text; is_direct = true), text, calls) == []
end

@testset "an operator of the language as a value makes and keeps only what its summary says" begin
    text, calls = make_operator_values(), ["run_$name" => "ab" for (name, _) in OPERATOR_VALUES if !startswith(name, "fails")]
    program = ask_about(text)
    check = start_kept_check!(slot -> Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)), (slot, result) -> list_result_objects(program, slot, result))
    declared_text, _, _ = declare_made_bytes(program, text)
    @test find_differences(declared_text, calls; safety_level = 2, change = add_kept_check) == []
    @test unique(check.faults) == []
    @test find_memory_differences(program) == []
end

@testset "the messages about an operator of the language as a value" begin
    find_messages(statement) = find_errors(ask_about("function use(count::Int)\n    compare = $statement\nend\n"))
    for (statement, message) in (
            ("===\n    return compare(1)", "the operator `===` as a value takes no 1 values in the language yet"),
            ("isa\n    return compare(1, Int, 2)", "the operator `isa` as a value takes no 3 values in the language yet"),
            ("<:\n    return compare(1, 2; by = 3)", "the call of `<:` as a value takes no keyword in the language yet"))
        @test find_messages(statement) == [("use(Int)", 3, message)]
    end
    @test_throws "`===`" ask_about("function Base.:(===)(first::Int, second::Int)\n    return true\nend\n")
    @test_throws "is an operator, so it can not be a name here" ask_about("function use(isa)\n    return 1\nend\n")
end
