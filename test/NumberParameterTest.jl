# A number as a part of a type: `Point{2,Int}` with a field `parts::NTuple{N,T}`, `Tag{3}`, and an abstract type such as `Shape{2}`. Each call is compared with stock Julia, with a
# value whose type the compiler knows and with one whose type only the run knows.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "NumberParameterComparison")

using Random: Xoshiro

const NUMBER_TYPES_PROGRAM = """
    struct Point{N,T}
        parts::NTuple{N,T}
    end
    struct Tag{K}
        value::Int
    end
    struct Mixed{N,T}
        head::T
        parts::NTuple{N,T}
    end
    mutable struct Counter{N}
        count::Int
    end
    abstract type Shape{N} end
    struct Square{T} <: Shape{2}
        side::T
    end
    struct Cube{N,T} <: Shape{N}
        sides::NTuple{N,T}
    end
    struct Two{N,M}
        first::NTuple{N,Int}
        second::NTuple{M,Int}
    end
    struct Same{N}
        first::NTuple{N,Int}
        second::NTuple{N,Int}
    end
    struct Holder{T}
        value::Union{Nothing,T}
    end
    function hide(value)::Any
        return value
    end
    function get_size(point::Point{N,T}) where {N,T}
        return N
    end
    function show_value(value::Any)
        return string(value)
    end
    function describe(point::Point{N,T}) where {N,T}
        return string(N, " ", N + 1, " ", show_value(T), " ", show_value(Point{N,T}), " ", show_value(NTuple{N,T}), " ", show_value(Val{N}()))
    end
    function name_point(point::Point{2,Int})
        return "two numbers"
    end
    function name_point(point::Point{2})
        return "two"
    end
    function name_point(point::Point{N}) where {N}
        return string("many: ", N)
    end
    function rebuild(point::Point{N,T}) where {N,T}
        return Point{N,T}(point.parts)
    end
    function collect_like(point::Point{N,T}) where {N,T}
        points = Point{N,T}[]
        push!(points, point)
        return points
    end
    function is_like(point::Point{N,T}, other) where {N,T}
        return string(other isa Point{N,T}, other isa Point{N,Int}, other isa Point{N}, typeof(other) === Point{N,T})
    end
    function add_parts(point::Point{N,Int}) where {N}
        total = 0
        for index in 1:N
            total = total + point.parts[index]
        end
        return total
    end
    function count_both(point::Point{N,Int}, other::Point{N,Int}) where {N}
        return N
    end
    function count_both(point, other)
        return -1
    end
    function get_key(tag::Tag{K}) where {K}
        return K
    end
    function name_tag(tag::Tag{3})
        return "three"
    end
    function name_tag(tag::Tag{true})
        return "true"
    end
    function name_tag(tag::Tag{Int})
        return "a type"
    end
    function name_tag(tag::Tag{K}) where {K}
        return string("another: ", K)
    end
    function copy_tag(tag::Tag{K}) where {K}
        return Tag{K}(tag.value + 1)
    end
    # The braces of this call hold a value that only the run knows.
    function raise_key(tag::Tag{K}) where {K}
        return Tag{K + 1}(tag.value)
    end
    function sort_key(tag::Tag{K}) where {K}
        if K === Int
            return "Int"
        elseif K isa Type
            return "a type"
        elseif K isa Bool
            return "a Bool"
        end
        return "a number"
    end
    function get_dimension(shape::Shape{N}) where {N}
        return N
    end
    function is_flat(shape::Shape{2})
        return true
    end
    function is_flat(shape::Shape)
        return false
    end
    function get_counts(value::Two{N,M}) where {N,M}
        return string(N, " ", M, " ", N * M)
    end
    function count_parts(parts::NTuple{N,T}) where {N,T}
        return N
    end
    function count_all(parts::NTuple{N,Any}) where {N}
        return N
    end
    function count_all(other)
        return -1
    end
    function count_rest(parts::Tuple{String,Vararg{Int,N}}) where {N}
        return N
    end
    function count_equal(first::NTuple{N,Int}, second::NTuple{N,Int}) where {N}
        return N
    end
    function make_like(point::Point{N,T}, parts::NTuple{N,T}) where {N,T}
        return Point{N,T}(parts)
    end
    function count_element_parts(items::Vector{NTuple{N,T}}) where {N,T}
        return N
    end
    function count_dimensions(items::AbstractArray{T,N}) where {T,N}
        return N
    end
    function name_failure(action::Function)
        try
            return string(action())
        catch exception
            return string(exception isa MethodError, exception isa TypeError)
        end
    end
    """

# The values that a call gets. The compiler knows the type of the text itself, and only the run knows that of `hide(...)`.
const POINT_VALUES = ["Point((1, 2))", "Point((1.5, 2.5, 3.5))", "Point((\"a\",))", "Point{0,Int}(())", "Point{0,Any}(())", "Point{2,Any}((1, \"a\"))", "Point{4,Bool}((true, false, true, false))"]
const TAG_VALUES = ["Tag{3}(1)", "Tag{4}(1)", "Tag{0}(1)", "Tag{-7}(1)", "Tag{true}(1)", "Tag{false}(1)", "Tag{Int}(1)", "Tag{Vector{Tag{3}}}(1)"]
const SHAPE_VALUES = ["Square(2)", "Square(\"a\")", "Cube((1, 2, 3))", "Cube((1, 2))", "Cube{0,Int}(())"]

const NUMBER_TYPE_CALLS = [
    [value for value in [POINT_VALUES; TAG_VALUES; SHAPE_VALUES]];
    ["typeof($value)" for value in [POINT_VALUES; TAG_VALUES; SHAPE_VALUES]];
    ["$name($value)" for name in ("get_size", "describe", "name_point", "rebuild", "collect_like") for value in POINT_VALUES];
    ["is_like($value, $other)" for value in POINT_VALUES for other in POINT_VALUES[1:3]];
    ["$name($value)" for name in ("get_key", "name_tag", "copy_tag", "sort_key") for value in TAG_VALUES];
    "raise_key(Tag{3}(1))"; "get_key(raise_key(Tag{-1}(1)))"; "name_tag(raise_key(Tag{2}(1)))";
    ["$name($value)" for name in ("get_dimension", "is_flat") for value in SHAPE_VALUES];
    ["add_parts(Point((1, 2, 3)))", "add_parts(Point{0,Int}(()))", "count_both(Point((1, 2)), Point((3, 4)))", "count_both(Point((1, 2)), Point((3,)))", "count_both(Point((1, 2)), Point((1.5, 2.5)))",
     "get_counts(Two((1,), (2, 3)))", "get_counts(Two((), (2, 3)))"]]
# The same for tuples: the count and the types of their parts.
const HIDDEN_TUPLE_CALLS = ["count_parts(hide(()))", "count_all(hide(()))", "count_all(hide((1, \"a\", 2.5)))", "count_all(hide([1]))", "count_all((hide(1), 2))", "count_parts(hide((1, 2)))", "count_parts(hide((\"a\", \"b\", \"c\")))", "count_rest(hide((\"a\",)))", "count_rest(hide((\"a\", 1, 2, 3)))",
                            "count_equal(hide((1, 2)), hide((3, 4)))", "count_equal((1, 2), hide((3, 4)))", "make_like(Point((1, 2)), hide((3, 4)))", "make_like(hide(Point((1, 2))), hide((3, 4)))",
                            "name_failure(() -> count_parts(hide((1, \"a\"))))", "name_failure(() -> count_rest(hide((1, 2))))", "name_failure(() -> count_equal(hide((1, 2)), hide((3,))))",
                            "name_failure(() -> make_like(hide(Point((1, 2))), hide((3, 4, 5))))", "name_failure(() -> make_like(hide(Point((1, 2))), hide((3.5, 4.5))))"]
const TUPLE_CALLS = ["count_parts(())", "count_all(())", "count_all((1, \"a\", 2.5))", "count_parts((1, 2))", "count_parts((\"a\", \"b\", \"c\"))", "count_rest((\"a\",))", "count_rest((\"a\", 1, 2, 3))", "count_equal((1, 2), (3, 4))",
                     "make_like(Point((1, 2)), (3, 4))", "count_element_parts([(1, 2), (3, 4)])", "count_dimensions([1, 2])", "Mixed(1, (2, 3))", "Mixed{2,Int}(1, (2, 3))", "Mixed(1.5, ())",
                     "Same((1, 2), (3, 4))", "Same{0}((), ())", "Counter{4}(3).count", "Holder(1)", "Holder{Int}(nothing)", "Point{2,Int}(hide((1, 2)))", "Point{0,Int}(hide(()))",
                     # The types in the text of the program.
                     "Point{2,Int} === typeof(Point((1, 2)))", "Tag{true} === Tag{1}", "Point{2,Int} <: Point{2}", "Point{2,Int} <: Point{<:Any,Int}", "Point{2,Int} <: Point{2,<:Real}", "Tag{3} <: Tag",
                     "Tag{3} <: Tag{<:Any}", "Square{Int} <: Shape{2}", "Square{Int} <: Shape{3}", "Cube{2,Int} <: Shape{2}", "supertype(Cube{2,Int})", "Square(2) isa Shape{2}",
                     "hide(Point((1, 2))) isa Point{2,Int}", "hide(Point((1, 2))) isa Point{3,Int}", "hide(Point((1, 2))) isa Point{2}", "hide(Tag{3}(1)) isa Tag{4}", "hide(Tag{true}(1)) isa Tag{true}",
                     "hide(Tag{true}(1)) isa Tag{1}", "Tag{3}(1) === Tag{3}(1)", "Tag{3}(1) == Tag{3}(2)",
                     # Arrays of such types.
                     "[Point((1, 2)), Point((3, 4))]", "Point[Point((1, 2)), Point((3, 4, 5))]", "[Tag{3}(1), Tag{4}(2)]", "[Tag{3}(1), Tag{Int}(2)]", "Shape[Square(2), Cube((1, 2, 3))]",
                     "hash(Point((1, 2))) == hash(Point((1, 2)))",
                     # The run stops as in Julia.
                     "name_failure(() -> Point{3,Int}(hide((1, 2))))", "name_failure(() -> get_size(hide(Tag{3}(1))))", "name_failure(() -> count_dimensions(hide(1)))"]

"The calls of a list with each value behind `hide`, for the calls with values of these types."
hide_values(calls) = [replace(call, (value => "hide($value)" for value in [POINT_VALUES; TAG_VALUES; SHAPE_VALUES])...) for call in calls]

@testset "a type with a number as a part gives the values, the methods and the prints of stock Julia" begin
    calls = ["repr($call)" for call in unique([NUMBER_TYPE_CALLS; TUPLE_CALLS; HIDDEN_TUPLE_CALLS; hide_values(NUMBER_TYPE_CALLS)])]
    @test length(calls) > 250
    @test find_call_differences(NUMBER_TYPES_PROGRAM, calls) == []
    text, runs = make_call_program(NUMBER_TYPES_PROGRAM, calls)
    for settings in ((; copy_limit = 0), (; safety_level = 2))
        @test find_differences(text, runs; settings...) == []
    end
end

# Methods of one struct with some of its type parameters in the braces, or with other known parts, which call each other. Each one is a method of its own. A call of `Grid{T,2}` never goes to a
# method of `Grid{T}` or of `Grid{T,1}`, also in the general code, where `T` is unknown.
const PARTS_PROGRAM = """
    struct Rows
        items::Vector{Float64}
    end
    struct Grid{T,N}
        items::Vector{T}
        name::String
    end
    Grid{T,2}(rows::Rows) where {T} = Grid{T,2}(T[], "two")
    Grid{T}(rows::Rows) where {T} = Grid{T,2}(rows)
    Grid{T,2}(rows::Rows, first::Int, second::Int) where {T} = Grid{T,2}(T[], string("two ", first, second))
    Grid{T}(rows::Rows, others::Tuple{Int,Int}) where {T} = Grid{T,2}(rows, others...)
    struct Board{T,N}
        items::Vector{T}
    end
    Board{T}(rows::Rows) where {T} = Board{T,3}(T[])
    Board{T,3}(rows::Rows) where {T} = Board{T}(rows)
    struct Table{T,S,B}
        items::Vector{T}
        others::Vector{S}
    end
    Table{T,S,true}(rows::Rows) where {T, S} = Table{T,S,true}(T[], S[])
    Table{T,S}(rows::Rows) where {T, S} = Table{T,S,true}(rows)
    Table{T}(rows::Rows) where {T} = Table{T,Vector{T}}(rows)
    struct Plain{T,N}
        items::Vector{T}
    end
    Plain{T}(rows::Rows) where {T} = Plain{T,2}(T[])
    make_plain(value::T, rows::Rows) where {T} = Plain{T,2}(rows)
    struct Sheet{T,N}
        items::Vector{T}
        name::String
    end
    Sheet{T,2}(rows::Rows) where {T} = Sheet{T,2}(T[], "two")
    Sheet{T,1}(rows::Rows) where {T} = Sheet{T,2}(rows)
    Sheet{T,true}(rows::Rows) where {T} = Sheet{T,true}(T[], "true")
    Sheet{T,false}(rows::Rows) where {T} = Sheet{T,true}(rows)
    struct Column{T,N}
        items::Vector{T}
        name::String
    end
    Column{Float64,N}(rows::Rows) where {N} = Column{Float64,N}(rows.items, "float")
    Column{Int,N}(rows::Rows) where {N} = Column{Float64,N}(rows)
    Column{Vector{Any},N}(rows::Rows) where {N} = Column{Vector{Any},N}([Any[1]], "any")
    Column{Vector{Int},N}(rows::Rows) where {N} = Column{Vector{Any},N}(rows)
    make_grid(value::T, rows::Rows) where {T} = Grid{T}(rows)
    hide(value::Any)::Any = value
    """
const PARTS_CALLS = [string("repr(", replace(call, "ROWS" => rows), ")") for rows in ("Rows([1.0])", "hide(Rows([1.0]))") for call in
                     ["Grid{Int}(ROWS)", "Grid{Int,2}(ROWS)", "Board{Int}(ROWS)", "Board{Int,3}(ROWS)", "Table{Int}(ROWS)", "Table{Int,Bool}(ROWS)", "Table{Int,Bool,true}(ROWS)", "make_grid(1, ROWS)",
                      "make_grid(hide(1.5), ROWS)", "make_plain(hide(1), ROWS)", "Sheet{Int,1}(ROWS)", "Sheet{Int,2}(ROWS)", "Sheet{Int,false}(ROWS)", "Column{Int,3}(ROWS)", "Column{Float64,3}(ROWS)",
                      "Column{Vector{Int},3}(ROWS)"]]
# The general code has no call with the values of a tuple yet.
append!(PARTS_CALLS, ["repr(Grid{String}(Rows([1.0]), (1, 2)))", "repr(Grid{Int}(Rows([1.0]), (3, 4)))"])

@testset "a call of a type in braces goes only to a method whose parts in the braces fit" begin
    @test find_call_differences(PARTS_PROGRAM, PARTS_CALLS) == []
    start = "struct Rows\n    items::Vector{Float64}\nend\nstruct Grid{T,N}\n    items::Vector{T}\nend\nhide(value::Any)::Any = value\n"
    for (call, methods) in ("Grid{Int}" => "Grid{T}(rows::Rows) where {T} = Grid{T}(rows)",
                            "Grid{Int}" => "Grid{T}(rows::Rows) where {T} = Grid{T,2}(rows)\nGrid{T,2}(rows::Rows) where {T} = Grid{T}(rows)",
                            "Grid{Int,1}" => "Grid{T,N}(rows::Rows) where {T, N} = Grid{T,2}(rows)")
        @test_throws "calls itself" compile_program(string(start, methods, "\nrun(text::String)::String = repr($call(hide(Rows([1.0]))))\n"))
    end
end

# A method with a value below a type parameter: the 3 of `Tag{3}` for `Tag{<:T}`. Only `Any` is above it and above a type. Stock Julia ends with a fault when such a method reads its `T`,
# so each method here gives only its name.
const LIMIT_PROGRAM = """
    struct Tag{K}
        value::Int
    end
    struct Two{A,B}
        value::Int
    end
    function hide(value::Any)
        return value
    end
    function name_one(x::Tag{<:T}, y::T) where {T}
        return "below"
    end
    function name_one(x, y)
        return "other"
    end
    function name_same(x::Tag{<:T}, y::T, z::T) where {T}
        return "below"
    end
    function name_same(x, y, z)
        return "other"
    end
    function name_equal(x::Tag{<:T}, y::Tag{T}) where {T}
        return "below"
    end
    function name_equal(x, y)
        return "other"
    end
    function name_real(x::Tag{<:T}) where {T<:Real}
        return "real"
    end
    function name_real(x)
        return "other"
    end
    function name_chain(x::Tag{S}, y::T) where {T,S<:T}
        return "below"
    end
    function name_chain(x, y)
        return "other"
    end
    function name_list(x::Tag{<:T}, y::Vector{T}) where {T}
        return "below"
    end
    function name_list(x, y)
        return "other"
    end
    function name_two(x::Two{<:T,<:T}) where {T}
        return "two"
    end
    function name_two(x)
        return "other"
    end
    function name_inner(x::Tag{<:Tag{T}}) where {T}
        return "inner"
    end
    function name_inner(x)
        return "other"
    end
    """

const LIMIT_CALLS = [
    "name_one(Tag{3}(1), 1)", "name_one(Tag{Int}(1), 1)", "name_one(Tag{Int}(1), 1.5)", "name_one(Tag{true}(1), \"a\")", "name_same(Tag{3}(1), 1, 1)",
    "name_same(Tag{3}(1), 1, 2.5)", "name_same(Tag{Int}(1), 1, 1)", "name_same(Tag{String}(1), 1, 1)", "name_equal(Tag{3}(1), Tag{4}(1))", "name_equal(Tag{3}(1), Tag{Int}(1))",
    "name_equal(Tag{3}(1), Tag{Any}(1))", "name_equal(Tag{Int}(1), Tag{3}(1))", "name_equal(Tag{Int}(1), Tag{Int}(1))", "name_equal(Tag{Int}(1), Tag{Real}(1))",
    "name_equal(Tag{true}(1), Tag{1}(1))", "name_real(Tag{3}(1))", "name_real(Tag{Int}(1))", "name_real(Tag{String}(1))", "name_chain(Tag{3}(1), 1)",
    "name_chain(Tag{Int}(1), 1)", "name_list(Tag{3}(1), [1])", "name_list(Tag{3}(1), Any[1])", "name_list(Tag{Int}(1), [1])", "name_list(Tag{Int}(1), [1.5])",
    "name_two(Two{3,4}(1))", "name_two(Two{3,Int}(1))", "name_two(Two{Int,String}(1))", "name_inner(Tag{3}(1))", "name_inner(Tag{Tag{3}}(1))", "name_inner(Tag{Tag{Int}}(1))"]

"A call with each of its values behind `hide`: `f(Tag{3}(1), [1])` is `f(hide(Tag{3}(1)), hide([1]))`."
function hide_arguments(call::String)
    expression = Meta.parse(call)
    return string(Expr(:call, expression.args[1], (:(hide($argument)) for argument in expression.args[2:end])...))
end

@testset "a value in braces selects a method with a limit as in stock Julia" begin
    @test find_call_differences(LIMIT_PROGRAM, LIMIT_CALLS) == []
    # The run stops where the type parameter stands above a value and above another type. It never takes another method.
    differences = find_call_differences(LIMIT_PROGRAM, map(hide_arguments, LIMIT_CALLS))
    @test 0 < length(differences) < 10
    @test all(difference -> contains(string(difference), "a type parameter above a value in the braces of a type and above another type or value is not in the language yet"), differences)
    # A type parameter that is the value itself has no place for it in the limit of the method.
    program = ask_about(LIMIT_PROGRAM * "function check()\n    return string(name_equal(Tag{3}(1), Tag{3}(1)), name_two(Two{3,3}(1)))\nend\n")
    @test find_errors(program) == []
    for slot in ("name_equal(Tag{<:#1}, Tag{#1}) where {3}", "name_two(Two) where {3}")
        answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
        @test answer.error_messages == ["3 is a value in braces, and no type"]
    end
end

# No field of `Tag{K}` uses `K`, so it can be a type and a number.
const QUESTION_PROGRAM = """
    abstract type Item
    end
    struct Label <: Item
        size::Int
    end
    struct Tag{K}
        value::Int
    end
    function hide(value::Any)
        return value
    end
    function ask_type(tag::Tag{K}) where {K}
        return string(nameof(K), supertype(K), isabstracttype(K), isconcretetype(K), isbitstype(K), hasfield(K, :size), get_type_without_braces(K))
    end
    function test_type(tag::Tag{K}) where {K}
        return K isa Type && isconcretetype(K) && nameof(K) === :Label
    end
    function name_key(tag::Tag{K}) where {K}
        if K isa Type
            return nameof(K)
        end
        return :value
    end
    function hold_key(tag::Tag{K}) where {K}
        name::Type = K
        find_name = () -> nameof(K)
        return string(nameof(name), find_name(), K, Any[K, 1], (K, 1))
    end
    function get_key(tag::Tag{K}) where {K}
        return K
    end
    function ask_key(tag::Tag)
        key = get_key(tag)
        return string(nameof(key), isconcretetype(key), convert(key, 1))
    end
    function test_key(tag::Tag{K}) where {K}
        return string(isabstracttype(K), isconcretetype(K), isstructtype(K), ismutabletype(K), isbitstype(K))
    end
    """

@testset "a type parameter that can be a type and a number answers the questions about a type" begin
    calls = ["string($name(hide(Tag{$type}(1))))" for name in ("ask_type", "test_type", "name_key", "hold_key", "test_key") for type in ("Int", "Label", "Item", "Any", "String")]
    append!(calls, ["string($name($call(Tag{$value}(1))))" for name in ("ask_type", "test_type", "name_key", "test_key", "ask_key") for value in ("3", "true") for call in ("", "hide")])
    append!(calls, ["ask_key($call(Tag{$type}(1)))" for type in ("Int", "Float64") for call in ("", "hide")])
    @test find_call_differences(QUESTION_PROGRAM, calls) == []
end

# Each function needs a type at the place of the `K`, and Julia throws an exception for the number 3 there.
const PLACE_PROGRAM = """
    struct Tag{K}
        value::Int
    end
    struct Box{T}
        value::T
    end
    struct Low{T<:Integer}
        value::T
    end
    function hide(value::Any)
        return value
    end
    function test_value(tag::Tag{K}) where {K}
        return tag.value::K
    end
    function make_box(tag::Tag{K}) where {K}
        return Box{K}(1)
    end
    function make_low(tag::Tag{K}) where {K}
        return Low{K}(1)
    end
    function make_list(tag::Tag{K}) where {K}
        return Vector{K}(undef, 0)
    end
    """

@testset "a number at the place of a type stops the run with a clear message" begin
    names = ("test_value", "make_box", "make_low", "make_list")
    @test find_call_differences(PLACE_PROGRAM, ["string($name($(call)(Tag{Int}(1))))" for name in names for call in ("", "hide")]) == []
    text, runs = make_call_program(PLACE_PROGRAM, ["string($name(Tag{$value}(1)))" for name in names for value in ("3", "true")])
    for result in run_calls(compile_program(text), runs)
        @test contains(result.text, "in braces, and no type") || contains(result.text, "T of Low takes only a type below Integer, and not ")
    end
    text, runs = make_call_program(PLACE_PROGRAM, ["string($name(hide(Tag{$value}(1))))" for name in names for value in ("3", "true")])
    for result in run_calls(compile_program(text), runs)
        @test contains(result.text, r"^(the value 3|a `Bool`) in braces at the place of a type is not in the language yet$")
    end
end

const NUMBER_LINES = """
    precompile(get_size, (Point{2,Int},))
    precompile(get_key, (Tag{3},))
    precompile(get_key, (Tag{true},))
    precompile(get_key, (Tag{-7},))
    precompile(get_key, (Tag{Int},))
    """

@testset "a line `precompile` takes a type with a number, and the run finds its code by the number" begin
    calls = [["string(get_key(hide($value)))" for value in TAG_VALUES]; ["string(get_size(hide($value)))" for value in POINT_VALUES]]
    text, runs = make_call_program(NUMBER_TYPES_PROGRAM * NUMBER_LINES, calls)
    program = compile_program(text)
    @test find_differences(program, text, runs) == []
    results = run_calls(program, runs)
    # The code gives its result in a box, because the call does not know its type.
    get_exact_code(result) = [replace(slot, r"^(open|boxed) " => "") for slot in result.used_slots if contains(slot, r"^((open|boxed) )?get_.*\) where \{[^*]*\}$")]
    found = Dict(call => only(codes) for (call, result) in zip(calls, results) for codes in [unique(get_exact_code(result))] if !isempty(codes))
    @test found == Dict("string(get_key(hide(Tag{3}(1))))" => "get_key(Tag) where {3}", "string(get_key(hide(Tag{true}(1))))" => "get_key(Tag) where {true}",
                        "string(get_key(hide(Tag{-7}(1))))" => "get_key(Tag) where {-7}", "string(get_key(hide(Tag{Int}(1))))" => "get_key(Tag) where {Int}",
                        "string(get_size(hide(Point((1, 2)))))" => "get_size(Point) where {2, Int}")
end

"The messages of the errors of a function with a body, behind the types of the program."
find_number_errors(definitions) = [message for (_, _, message) in find_errors(ask_about(NUMBER_TYPES_PROGRAM * definitions))]
find_body_errors(body) = find_number_errors("function check()\n    return $body\nend\n")

@testset "a wrong part of a type is an error" begin
    count_error(part) = "Point{$part,Int} has no value: the count of the parts of a tuple is $part, and no whole number from 0 to 100"
    for (body, message) in ("Point{Int,Int}((1, 2))" => count_error("Int"), "Point{true,Int}((1,))" => count_error("true"), "Point{-1,Int}((1,))" => count_error("-1"),
                            "Point{101,Int}((1,))" => count_error("101"), "Point{2,3}((1, 2))" => "Point{2,3} has no value: 3 is a value in braces, and no type",
                            "Square{3}(1)" => "Square{3} has no value: 3 is a value in braces, and no type",
                            "Point{3,Int}((1, 2))" => "field parts needs Tuple{Int,Int,Int}, the value gives Tuple{Int,Int}",
                            # Julia throws an `UndefVarError` for these calls.
                            "Point(())" => "the values give T of Point no type, so write the type in braces behind Point",
                            "Holder(nothing)" => "the values give T of Holder no type, so write the type in braces behind Holder")
        @test find_body_errors(body) == [message]
    end
    for body in ("Point((1, \"a\"))", "Same((1, 2), (1,))", "count_equal((1, 2), (1,))", "count_parts((1, \"a\"))")
        @test only(find_body_errors(body)) |> startswith("there is no ")
    end
    # No value has the type 2, and Julia finds no method for this call too.
    definition = "function use(point::Point{N}, value::N) where {N}\n    return 1\nend\nfunction check()\n    return use(Point((1, 2)), 2)\nend\n"
    @test only(find_number_errors(definition)) |> startswith("there is no use(Point{2,Int}, Int)")
end

@testset "the reader refuses a value that a type does not take" begin
    find_messages(text) = Compiler.read_definitions(text, Compiler.make_program().names).error_messages
    takes_value = "a struct and an abstract type of a program take a whole number, `true` and `false`, as in `Point{2,Int}`"
    @test only(find_messages("function f()\n    return Tag{:dark}(1)\nend\n")) |> contains(takes_value)
    @test only(find_messages("function f(x::Vector{3})\n    return 1\nend\n")) |> contains("no other type takes a value there")
    @test only(find_messages("function f(x::Tag{288230376151711744})\n    return 1\nend\n")) |> contains("a whole number in the braces of a type is from ")
    @test only(find_messages("function f(x::Tag{1.5})\n    return 1\nend\n")) |> contains("a type is `Int`, ")
    @test only(find_messages("function f(x::Tag{K}, y::Tag{K + 1}) where {K}\n    return 1\nend\n")) |> contains(": a computed part of a type, as in `Point{N + 1}`, is not in the language yet; ")
    @test find_messages("function f(x::Tag{-3}, y::Tag{true})\n    return Tag{288230376151711743}(1)\nend\n") == []
end

@testset "random structs with a number as a part make values and select methods as in stock Julia" begin
    differences, counts = compare_number_parameters(Xoshiro(1), 25)
    @test differences == []
    @test counts["calls"] > 200 && counts["limits"] + counts["stopped"] < counts["calls"] ÷ 3
end
