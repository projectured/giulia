# An `invoke` whose method has type parameters that only the run knows, such as `invoke(describe, Tuple{Any}, (value, 2))` for `describe(value::T) where {T}`: the written types select the method,
# and the types of the values give the type parameters. Each call is compared with stock Julia.

load_helpers("CaseComparison", "CaseServer")

const INVOKED_METHODS = """
    function name_type(type::Any)::String
        return string(type)
    end
    function open_value(value)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    function name_first(a::T, b) where {T}
        return string(name_type(T), " first")
    end
    function name_first(a::T, b::Int) where {T}
        return string(name_type(T), " second")
    end
    function invoke_run(x, y)
        return invoke(name_first, Tuple{Any,typeof(y)}, x, y)
    end
    function invoke_known(x, y::Int)
        return invoke(name_first, Tuple{typeof(x),Any}, x, y)
    end
    function describe(value::T) where {T}
        return name_type(T)
    end
    function use(value)
        return invoke(describe, Tuple{Any}, (value, 2))
    end
    function use_open(value)
        return invoke(describe, Tuple{Any}, value)
    end
    function take_box(box::Box{T}) where {T}
        return name_type(T)
    end
    function take_box(box::Box{Int})
        return "int"
    end
    function use_box(value)
        return invoke(take_box, Tuple{Box}, value)
    end
    function keep(value::T; other = 1) where {T}
        return string(name_type(T), other)
    end
    function use_keyword(value)
        return invoke(keep, Tuple{Any}, value; other = value)
    end
    function use_exact(value::Int)
        return invoke(describe, Tuple{Any}, value)
    end
    function name_parts(pair::Tuple{T,S}) where {T, S}
        return string(name_type(T), " ", name_type(S))
    end
    function use_parts(value)
        return invoke(name_parts, Tuple{Tuple{Any,Any}}, value)
    end
    function use_first(value)
        return invoke(name_parts, Tuple{Tuple{Any,Int}}, (value, 2))
    end
    function name_two(first::T, second::S) where {T, S<:Real}
        return string(name_type(T), " ", name_type(S))
    end
    function name_two(first::Int, second::Int)
        return "two numbers"
    end
    function use_two(first, second)
        return invoke(name_two, Tuple{Any,Real}, first, second)
    end
    function name_list(first::T, list::Vector{T}) where {T}
        return name_type(T)
    end
    function use_list(first, list)
        return invoke(name_list, Tuple{Any,Vector{Any}}, first, list)
    end
    function describe(value::Real)
        return "real"
    end
    function describe(value::T) where {T<:AbstractString}
        return string("text ", name_type(T))
    end
    function use_all(values)
        text = ""
        for value in values
            text = string(text, invoke(describe, Tuple{Any}, value), ";")
        end
        return text
    end
    function use_text(value)
        return invoke(describe, Tuple{AbstractString}, value)
    end
    function make_box(value::T) where {T}
        return Box{T}(value)
    end
    function use_made(value)
        return invoke(make_box, Tuple{Any}, value)
    end
    function name_named(options::T) where {T<:NamedTuple}
        return name_type(T)
    end
    function use_named(value)
        return invoke(name_named, Tuple{NamedTuple}, value)
    end
    function count_down(value::T, count::Int)::String where {T}
        if count == 0
            return name_type(T)
        end
        return invoke(count_down, Tuple{Any,Int}, value, count - 1)
    end
    function make_empty(value::T) where {T}
        return T[]
    end
    function use_empty(value)
        return invoke(make_empty, Tuple{Any}, value)
    end
    function use_union(first, second)
        return invoke(name_two, Tuple{Union{Int,String},Real}, first, second)
    end
    function name_beside(first::T, pair::S) where {T, S}
        return string(name_type(T), " beside ", name_type(S))
    end
    function name_beside(first::Int, pair::Tuple{T,S}) where {T, S}
        return string("a number beside ", name_type(T), " ", name_type(S))
    end
    function use_beside(first, value)
        return invoke(name_beside, Tuple{typeof(first),Tuple{Any,Any}}, first, (value, 2))
    end
    """
const INVOKES = ["invoke_run(1, 2)", "invoke_run(1, 2.5)", "invoke_run(open_value(\"a\"), open_value(2))", "invoke_known(1, 2)", "invoke_known(open_value(\"a\"), 2)", "use(1)",
                 "use(open_value(1))", "use_open(1)", "use_open(open_value((1, 2)))", "use_box(Box(1))", "use_box(Box(\"a\"))", "use_box(1)", "use_keyword(1)",
                 "use_keyword(open_value(1.5))", "use_exact(1)", "use_parts((1, \"a\"))", "use_parts(open_value((1, open_value(2.5))))", "use_parts((1, 2, 3))", "use_parts(1)",
                 "use_first(1)", "use_first(\"a\")", "use_two(1, 2)", "use_two(\"a\", 2.5)", "use_two((1, \"a\"), 2)", "use_two(1, \"a\")", "use_list(1, Any[1])",
                 "use_all(Any[1, \"a\", 2.5, 1, :a, nothing, (1, 2), (1, \"b\"), Box(1), Box(\"a\"), Int, (a = 1,), (a = \"a\",), Real[1], open_value])", "use_text(\"a\")",
                 "use_text(1)", "use_made(1)", "use_made((1, \"a\"))", "use_made(open_value(Box(2)))", "use_named((a = 1, b = \"a\"))", "use_named((1, 2))",
                 "count_down(open_value(1), 3)", "count_down((1, open_value(\"a\")), 2)", "use_empty(1)", "use_empty((1, \"a\"))",
                 "string(use_open(1), use_open(\"a\"), use_open(1), use_open(\"b\"))",
                 "use_union(1, 2)", "use_union(open_value(\"a\"), 2.5)", "use_union(1.5, 2)", "use_beside(1, \"a\")", "use_beside(open_value(\"a\"), open_value(2.5))"]

@testset "the values of an `invoke` give the type parameters of its method" begin
    names = ["run_$index" for index in eachindex(INVOKES)]
    # The start function of an executable, which prints the text of each call.
    start = "function print_all(arguments::Vector{String})\n" * join("    println($name(\"a\"))\n" for name in names) * "end\n"
    text = INVOKED_METHODS * make_text_functions(["repr($call)" for call in INVOKES]) * start
    with_library_case("InvokedParameters") do send, folder
        result = compare_case(send, text, names)
        @test isempty(result.errors)
        @test [(INVOKES[parse(Int, chopprefix(name, "run_"))], expected, found) for (name, expected, found) in result.differences] == []
        path = joinpath(folder, "print_all")
        @test first(send("build", "main", "print_all(Vector{String})", path; limit = 120)) == 0
        program_module = define_in_julia(text)
        @test readlines(ignorestatus(`$path`)) == [run_in_julia(program_module, name, "a")[2] for name in names]
    end
end

# The functions with an `invoke` stay the same in each program, and the methods that it selects change. So an edit changes whether the compiler knows the method, and whether the method has
# type parameters.
const INVOKING_FUNCTIONS = """
    # group main.gl
    function name_type(type::Any)::String
        return string(type)
    end
    function hide(value)::Any
        return value
    end
    struct Box{T}
        value::T
    end
    function ask_any(value)
        return invoke(pick, Tuple{Any}, value)
    end
    function ask_box(value)
        return invoke(pick, Tuple{Box}, value)
    end
    function ask_pair(value)
        return invoke(pick, Tuple{Tuple{Any,Int}}, value)
    end
    function ask_two(first, second)
        return invoke(join_two, Tuple{Any,Int}, first, second)
    end
    function ask_type(first, second)
        return invoke(join_two, Tuple{Any,typeof(second)}, first, second)
    end
    """
const PICKED_METHODS = [
    """
    function pick(value)
        return "each"
    end
    function join_two(first, second)
        return "two"
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function join_two(first::T, second) where {T}
        return string("first ", name_type(T))
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function pick(box::Box{T}) where {T}
        return string("box ", name_type(T))
    end
    function join_two(first::T, second::S) where {T, S}
        return string("both ", name_type(T), " ", name_type(S))
    end
    function join_two(first::T, second::Int) where {T}
        return string("number ", name_type(T))
    end
    """,
    """
    function pick(value)
        return "each"
    end
    function pick(box::Box)
        return "box"
    end
    function pick(pair::Tuple{T,S}) where {T, S}
        return string("pair ", name_type(T), " ", name_type(S))
    end
    function join_two(first, second::Int)
        return "number"
    end
    function join_two(first::T, second::T) where {T}
        return string("same ", name_type(T))
    end
    """,
    """
    function pick(value::T) where {T}
        return string("each ", name_type(T))
    end
    function pick(pair::Tuple{T,Int}) where {T}
        return string("pair ", name_type(T))
    end
    function pick(pair::Tuple{Int,Int})
        return "numbers"
    end
    function join_two(first::T, second::S) where {T, S<:Real}
        return string("real ", name_type(T), " ", name_type(S))
    end
    function join_two(first::T, second) where {T<:Tuple}
        return string("tuple ", name_type(T))
    end
    """]
const PICKS = ["ask_any(1)", "ask_any(hide((1, \"a\")))", "ask_any(Box(1))", "ask_box(Box(1))", "ask_box(hide(Box(\"a\")))", "ask_box(1)", "ask_pair((1, 2))", "ask_pair(hide((\"a\", 2)))", "ask_pair((1, \"a\"))",
               "ask_two(1, 2)", "ask_two(hide(\"a\"), hide(2))", "ask_two((1, \"a\"), 2)", "ask_two(1, \"a\")", "ask_type(1, 2)", "ask_type(hide(\"a\"), hide(2))", "ask_type(hide((1, 2)), 2.5)", "ask_type(1, \"a\")"]

# Each pair of two programs comes one time, the first directly before the second.
@testset "an edit of the methods of an `invoke`" begin
    calls = make_text_functions(PICKS)
    with_case("EditedInvokes") do send, _
        for version in [1, 2, 1, 3, 1, 4, 1, 5, 2, 3, 2, 4, 2, 5, 3, 4, 3, 5, 4, 5, 1]
            result = compare_case(send, INVOKING_FUNCTIONS * PICKED_METHODS[version] * calls, ["run_$index" for index in eachindex(PICKS)]; options = ["--whole", "--all"])
            @test isempty(result.errors)
            @test [(version, PICKS[parse(Int, chopprefix(name, "run_"))], expected, found) for (name, expected, found) in result.differences] == []
        end
    end
end
