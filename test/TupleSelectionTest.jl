# A call that selects its method by the types in a tuple that only the run knows, such as `iterate(skipper, state)` for `iterate(::Skipper, ::Tuple{Nothing,Any})`. The value of a tuple in the
# place of an open type has the types of its parts, and the run process compares them with the types of the methods. Each call is compared with stock Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "NewServerUse", "TypeParameterComparison")

using Random: Xoshiro

const PART_SELECTIONS = """
    struct Color
        red::Int
    end
    mutable struct Shape
        size::Any
        count::Int
    end
    struct Crate{T}
        value::T
    end
    struct Skipper
        items::Vector{Int}
    end
    struct Mark
        size::Int
    end
    function hide(value)::Any
        return value
    end
    function name_type(type)
        return string(type)
    end
    function call_one(called, value)
        return called(value)
    end
    function call_two(called, first, second)
        return called(first, second)
    end
    function walk(items)
        found = Any[]
        for item in items
            push!(found, item)
        end
        return length(found)
    end
    function Base.iterate(skipper::Skipper)
        return iterate(skipper, (0, 1))
    end
    function Base.iterate(skipper::Skipper, state::Tuple{Nothing,Any})
        return nothing
    end
    function Base.iterate(skipper::Skipper, state::Tuple)
        place = state[2]::Int
        if place == length(skipper.items)
            return skipper.items[place], (nothing, place + 1)
        end
        return skipper.items[place], (place, place + 1)
    end
    function find_kind(color::Color, state::Tuple{Nothing,Any})
        return "nothing first"
    end
    function find_kind(color::Color, state::Tuple)
        return "tuple"
    end
    function find_kind(color::Color, state)
        return "each value"
    end
    function find_kind(mark::Mark, state)
        return "a mark"
    end
    function first_type(pair::Tuple{T,Int}) where {T}
        return name_type(T)
    end
    function first_type(pair::Tuple{T,T}) where {T<:AbstractString}
        return string("two texts ", name_type(T))
    end
    function first_type(pair)
        return "other"
    end
    function known_type(value)
        return first_type((hide(value), 2))
    end
    function same(first::T, second::T) where {T}
        return "same"
    end
    function same(first, second)
        return "two"
    end
    function inner(pair::Tuple{Tuple{T,Int},String}) where {T}
        return string("inner ", name_type(T))
    end
    function inner(pair::Tuple{T,String}) where {T<:Tuple}
        return "tuple"
    end
    function inner(pair::Tuple{Any,Any})
        return "any two"
    end
    function named(options::@NamedTuple{width::T}) where {T}
        return string("width of ", name_type(T))
    end
    function named(options::@NamedTuple{width::Int})
        return "width of Int"
    end
    function named(options::NamedTuple)
        return "names"
    end
    function named(numbers::Tuple{Vararg{Int}})
        return "numbers"
    end
    function named(other)
        return "other"
    end
    function known_name(value)
        return named((width = hide(value),))
    end
    function repeat_part(values::Tuple{T,Vararg{T}}) where {T}
        return "all equal"
    end
    function repeat_part(values::Tuple)
        return "mixed"
    end
    function either(value::Union{Nothing,Tuple{Int,Int}})
        return "two numbers or nothing"
    end
    function either(value::Union{String,Tuple{String,Any}})
        return "a text"
    end
    function either(value)
        return "other"
    end
    function unclear(pair::Tuple{Int,Any})
        return "first"
    end
    function unclear(pair::Tuple{Any,Int})
        return "second"
    end
    function deep(pair::Tuple{Tuple{Int,Any},Int})
        return "first"
    end
    function deep(pair::Tuple{Tuple{Any,Int},Int})
        return "second"
    end
    function element(items::Vector{T}, value::T) where {T}
        return "element"
    end
    function element(items, value)
        return "no element"
    end
    function with_size(pair::Tuple{Int,Int}; size::Int = 1)
        return string("two ", size)
    end
    function with_size(pair::Tuple{Int,String}; size::Int = 2)
        return string("text ", size)
    end
    function rest(first::Int, others::Tuple{Int,Any}...)
        return length(others)
    end
    function rest(first::Int, others...)
        return -length(others)
    end
    function (mark::Mark)(pair::Tuple{Int,Int})
        return "marked pair"
    end
    function (mark::Mark)(pair)
        return "marked"
    end
    function (skipper::Skipper)(kind::Type{Int})
        return "a type"
    end
    function (skipper::Skipper)(pair::Tuple{T,T}) where {T}
        return "a pair"
    end
    function Crate(pair::Tuple{A,Int}) where {A}
        return Crate{String}(string("pair of ", name_type(A)))
    end
    function Base.:(==)(pair::Tuple{Color,Int}, color::Color)
        return true
    end
    function Base.:(+)(pair::Tuple{Int,Int}, color::Color)
        return "numbers + color"
    end
    function Base.:(+)(pair::Tuple{String,Int}, color::Color)
        return "text + color"
    end
    function Base.:(∘)(pair::Tuple{Int,Int}, mark::Mark)
        return "numbers ∘ mark"
    end
    function Base.setproperty!(shape::Shape, name::Symbol, size::Tuple{Int,Int})
        setfield!(shape, :count, 7)
        return size
    end
    function Base.setproperty!(shape::Shape, name::Symbol, size)
        setfield!(shape, :count, 1)
        return size
    end
    function set_size(shape, size)
        shape.size = size
        return getfield(shape, :count)
    end
    function set_name(shape, name::Symbol, size)
        setproperty!(shape, name, size)
        return getfield(shape, :count)
    end
    function place_type(kind::Type{Int}, value::Int)
        return "Int and a number"
    end
    function place_type(kind::Val{1}, value::Int)
        return "Val and a number"
    end
    function place_type(pair::Tuple{T,Vector{T}}, kind::Type{T}) where {T}
        return "the type of the parts"
    end
    function make_crate(value)
        return Crate(value)
    end
    function has_methods(value)
        return string(hasmethod(unclear, Tuple{typeof(value)}), hasmethod(repeat_part, Tuple{typeof(value)}), hasmethod(find_kind, Tuple{Color,typeof(value)}))
    end
    function invoke_either(value)
        return invoke(either, Tuple{typeof(value)}, value)
    end
    """

const PART_VALUES = ["(1, 2)", "(1, \"a\")", "(\"a\", 1)", "(\"a\", \"b\")", "(nothing, 1)", "(1.5, 2)", "()", "(1,)", "(1, 2, 3)", "(1, 2, \"a\")", "((1, 2), \"a\")", "((\"x\", 2), \"a\")", "((\"x\", \"y\"), \"a\")",
                     "((1, 2), 3)", "((1, \"a\"), 3)", "((\"a\", 1), 3)", "(a = 1,)", "(width = 1,)", "(width = \"a\",)", "(width = 1, height = 2)", "(;)", "5", "\"a\"", "nothing"]

# Each function of one value with each value, and calls with more values.
const PART_CALLS = [
    ["$name(hide($value))" for name in ("inner", "named", "repeat_part", "either", "unclear", "deep", "Mark(1)", "with_size", "has_methods", "invoke_either") for value in PART_VALUES];
    ["$name(hide(Color(1)), hide($value))" for name in ("find_kind",) for value in PART_VALUES];
    ["call_one($name, $value)" for name in ("named", "either", "unclear", "Mark(1)") for value in PART_VALUES];
    ["first_type(hide($value))" for value in PART_VALUES if !startswith(value, "((")];
    "walk(Skipper([5, 6, 7]))"; "walk(hide(Skipper([5])))"; "find_kind(hide(Mark(1)), hide((nothing, 1)))";
    "known_type(\"a\")"; "known_type(1)"; "known_name(1)"; "known_name(\"a\")";
    "same(hide((1, 2)), hide((3, 4)))"; "same(hide((1, 2)), hide((3, \"a\")))"; "same(hide((1, 2)), (3, 4))"; "same((1, 2), hide((3, 4.5)))"; "same(hide((a = 1,)), hide((a = 2,)))";
    "same(hide((a = 1,)), hide((b = 2,)))"; "same(hide((1, (2, 3))), hide((1, (2, 3))))"; "same(hide((1, (2, 3))), hide((1, (2, \"a\"))))"; "same(hide(()), hide(()))"; "same(hide((1, 2)), hide(3))";
    "call_two(same, (1, 2), (3, 4))"; "call_two(same, (1, 2), (3, \"a\"))";
    "element([(1, 2)], hide((3, 4)))"; "element([(1, 2)], hide((3, \"a\")))"; "element(hide([(1, 2)]), hide((3, 4)))"; "element(hide([(1, 2.5)]), hide((3, 4)))"; "element(Any[(1, 2)], hide((3, 4)))";
    "with_size(hide((1, 2)); size = 5)"; "with_size(hide((1, \"a\")); size = 6)"; "with_size(hide((1, 2.5)); size = 6)";
    "rest(1, hide((1, 2)), hide((2, \"a\")))"; "rest(1, hide((1, 2)), hide((\"a\", 2)))"; "rest(1)";
    "call_two(==, (Color(1), 2), Color(3))"; "call_two(==, (Color(1), \"a\"), Color(3))"; "hide((Color(1), 2)) == hide(Color(3))"; "hide((1, 2)) == hide((1, 2))"; "hide(1) == hide((1, 2))";
    "hide((1, 2)) + hide(Color(3))"; "hide((\"a\", 2)) + hide(Color(3))"; "hide((1.5, 2)) + hide(Color(3))"; "hide(1) + hide(2)"; "call_two(+, (\"a\", 2), Color(3))";
    "hash(hide((1, 2))) == hash((1, 2))"; "hide((1, 2)) ∘ hide(Mark(1))";
    "set_size(Shape(1, 2), (1, 2))"; "set_size(Shape(1, 2), (1, \"a\"))"; "set_size(Shape(1, 2), 5)"; "set_name(Shape(1, 2), :size, (1, 2))"; "set_name(Shape(1, 2), :size, (\"a\", 2))";
    "place_type(hide(Int), hide(2))"; "place_type(hide(Val(1)), hide(2))"; "place_type(hide((1, [2])), hide(Int))";
    "make_crate((1.5, 2)).value"; "make_crate((\"a\", 2)).value"; "make_crate(5).value"]

@testset "the types in a tuple select the method" begin
    text, runs = make_call_program(PART_SELECTIONS, ["string($call)" for call in PART_CALLS])
    @test find_errors(ask_about(text)) == []
    for is_direct in (false, true)
        @test [PART_CALLS[parse(Int, chopprefix(name, "run_"))] => (expected[2], result.text) for ((name, _), expected, result) in find_differences(text, runs; is_direct)] == []
    end
end

@testset "random methods with tuple types select as in stock Julia" begin
    differences, counts = compare_open_tuple_selections(Xoshiro(1), 60)
    @test differences == []
    @test counts["a call"] > 300 && counts["no winner in the run"] < counts["a call"] / 5
end

@testset "a method that surely loses by the parts of a tuple does not win in Julia" begin
    differences, sure_count, winner_count = compare_sure_losses(Xoshiro(1), 60; make_head = make_tuple_head)
    @test differences == []
    @test sure_count > 1000 && winner_count > 50
    # A type parameter with the same name can have another limit, so the last place does not decide here.
    for heads in (["(::Tuple{T,Vararg{Union{Int,String}}}) where {T<:Real}", "(::Tuple{T,Vararg{Int}}) where {T}"], ["(::T, ::Union{Int,String}...) where {T<:Real}", "(::T, ::Int...) where {T}"])
        @test first(compare_sure_losses(Xoshiro(1), 2; make_head = (random, name, _) -> name * rand(random, heads))) == []
    end
end

# The type of a tuple as a part of a tuple has no place at the start of the general code of the method.
@testset "a type parameter as a type, when its value is a tuple in a tuple" begin
    # `S` is the union of `Int` and of the type of the inner tuple.
    program = PART_SELECTIONS * "function name_upper(pair::Tuple{S,T}) where {S,T<:S}\n    return name_type(S)\nend\n"
    text, runs = make_call_program(program, ["first_type(hide(((1, \"a\"), 2)))", "known_type((1, 2))", "name_upper(hide(((1, \"a\"), 3)))"])
    results = run_calls(compile_program(text), runs)
    @test all(result -> result.outcome == Giulia.stopped, results)
    @test unique(result.text for result in results) == ["a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet"]
end

const MANY_SELECTIONS = PRIVATE_MEMORY_FUNCTION * """
    function make_list(number::Int, text::String)::Tuple
        parts = ()
        rest = number
        while rest > 0
            kind = rem(rest, 4)
            if kind == 0
                parts = (parts..., rest)
            elseif kind == 1
                parts = (parts..., text)
            elseif kind == 2
                parts = (parts..., 'c')
            else
                parts = (parts..., (2.5, text))
            end
            rest = div(rest, 4)
        end
        return parts
    end
    function weigh(parts::Tuple{Int,Vararg{Any}}, other)
        return 1
    end
    function weigh(parts::Tuple{String,Vararg{Any}}, other)
        return 20
    end
    function weigh(parts::Tuple{T,Vararg{T}}, other::T) where {T}
        return 300
    end
    function weigh(parts, other)
        return 4000
    end
    function use_lists(numbers::Vector{Int}, text::String)
        total = 0
        for number in numbers[1]:numbers[2]
            value = Any[make_list(number, text)]
            other = Any['c']
            total = total + weigh(value[1], other[1])::Int
        end
        GC.gc()
        return total
    end
    function run_lists(text::String)
        use_lists([1, 100], text)
        before = read_private_memory()
        total = use_lists([101, 10100], text)
        return join_texts([make_number_text(read_private_memory() - before), make_number_text(total)], ",")
    end
    """

@testset "a selection by the types of 10,000 tuples leaves no more memory than one of 100" begin
    (lists,) = run_calls(compile_program(TEXT_FUNCTIONS * MANY_SELECTIONS), ["run_lists" => "a"])
    @test lists.outcome == Giulia.passed
    grown, total = parse.(Int, split(lists.text, ","))
    @test grown < 200
    @test total == sum(101:10100) do number
        parts = digits(number; base = 4)
        return parts[1] == 0 ? 1 : parts[1] == 1 ? 20 : all(==(2), parts) ? 300 : 4000
    end
end

# The kept result of a test has the methods that the types in a tuple could select, so the test runs again when there is a new one.
@testset "a new method for a tuple runs again only the tests whose selection it can change" begin
    program = """
        function hide(value)::Any
            return value
        end
        function weigh(parts::Tuple{Int,Any})
            return 1
        end
        function weigh(parts)
            return 0
        end
        function test_pair()
            return weigh(hide((2, 3))) == 1
        end
        function test_number()
            return weigh(hide(2)) == 0
        end
        """
    get_failed(answer) = [String(found[1]) for found in eachmatch(r"\{\"test\": \"(\w+)\(\)\", \"outcome\": \"failed\"", answer)]
    with_both_servers() do ask
        @test contains(ask("set"; input = program), "\"passed\": 2, \"problems\": []")
        answer = ask("set"; input = "function weigh(parts::Tuple{Int,Int})\n    return 2\nend\n")
        @test get_failed(answer) == ["test_pair"] && endswith(answer, "\"ran_count\": 1}}\n")
        answer = ask("set"; input = "function weigh(parts::Tuple{Int,Int})\n    return 1\nend\n")
        @test get_failed(answer) == [] && endswith(answer, "\"ran_count\": 1}}\n")
        # A method for another function changes no selection of the two tests.
        @test endswith(ask("set"; input = "function weigh_other(parts::Tuple{Int,Int})\n    return 1\nend\n"), "\"ran_count\": 0}}\n")
        @test get_failed(ask("delete", "weigh(Tuple{Int,Any})")) == []
        @test get_failed(ask("delete", "weigh(Tuple{Int,Int})")) == ["test_pair"]
    end
end

@testset "no method fits a type or a `Val` beside a method with a tuple type" begin
    calls = ["place_type(hide($first), hide($second))" for first in ("Int", "String", "Val(1)", "Val(:a)", "(1, [2])", "(1, [\"a\"])", "(a = 1,)") for second in ("Int", "String", "Val(1)", "(1, 2)")]
    append!(calls, ["hide(Skipper([1]))(hide($value))" for value in ("Int", "String", "Val(1)", "(1, 2)", "(1, \"a\")")])
    text, runs = make_call_program(PART_SELECTIONS, ["string($call)" for call in calls])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end

@testset "the new value of a property is a tuple with a part of an open type" begin
    # The compiler or only the run knows the struct, and the name stands in the text or is a value.
    writes = ["shape.size = (value, 2)", "setproperty!(shape, :size, (value, 2))", "setproperty!(shape, name, (value, 2))"]
    setters = ["function use_$index$place(shape$type, name::Symbol, value)\n    $write\n    return getfield(shape, :count)\nend\n" for (index, write) in enumerate(writes) for (place, type) in ("a" => "::Shape", "b" => "")]
    calls = ["string(use_$index$place(Shape(1, 2), :size, $value))" for index in eachindex(writes) for place in ("a", "b") for value in ("1", "\"a\"")]
    text, runs = make_call_program(PART_SELECTIONS * join(setters), calls)
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end

@testset "a type parameter ties the type of a tuple to another value" begin
    # `S` and `T` stand at one place each, and the limit of `T` names `S`. A tuple is no array, so its parts say nothing about `list::Vector{T}` alone. The first method of `find_both` can
    # take the second value only when the run knows its types, and then the first value needs them too.
    program = PART_SELECTIONS * """
        function find_place(pair::T, list::Vector{S}) where {S,T<:S}
            return "below"
        end
        function find_place(pair, list)
            return "other"
        end
        function find_part(pair::T, list::Vector{S}) where {S,T<:Tuple{S,Int}}
            return "below"
        end
        function find_part(pair, list)
            return "other"
        end
        function use_place(value)
            return string(find_place((value, 1), hide([(1, 1)])), find_place(hide((value, 1)), hide([(1, 1)])), find_place((value, 1), hide(Any[1])))
        end
        function use_part(value)
            return string(find_part((value, 1), hide([1])), find_part(hide((value, 1)), hide([1])))
        end
        function make_list(first::T, second::S) where {S,T<:S}
            return S[first]
        end
        function name_list(value)
            return string(typeof(make_list((value, 1), hide(3))), typeof(make_list(hide((value, 1)), 3)))
        end
        function find_both(first::Tuple{Int,Int}, second::Tuple{Int,String})
            return "numbers and a text"
        end
        function find_both(first, second::Tuple{Int,Int})
            return "numbers"
        end
        function find_both(first, second)
            return "other"
        end
        function find_kind(kind::Type{T}, value::Union{T,Type{T}}) where {T<:Union{Int,String}}
            return "the type"
        end
        function find_kind(kind, value)
            return "other"
        end
        function use_kind(value)
            return string(find_kind(hide(Tuple{Int,Int}), hide((value, 1))), find_kind(hide(Int), hide(value)), find_kind(hide(Tuple{Int,Int}), (value, 1)))
        end
        function use_both(value)
            return find_both((value, 1), (value, 1))
        end
        function name_kind(list::Vector{T}, kind::T) where {T}
            return "equal"
        end
        function name_kind(list, kind::Int)
            return "a number"
        end
        function count_items(items::R, first::T) where {T<:Real,R<:AbstractVector{T}}
            return "an array"
        end
        function count_items(items, first)
            return "other"
        end
        """
    text, runs = make_call_program(program, ["$name($value)" for name in ("use_place", "use_part", "name_list", "use_kind", "use_both") for value in ("1", "\"a\"", "nothing")])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
    compiler = ask_about(text)
    slot(text) = Compiler.get_number!(compiler.names, text)
    reads(call) = Compiler.selects_by_parts(compiler, slot(call), Compiler.find_possible_methods(compiler, slot(call)))
    @test reads("name_kind(Any, Any)") && !reads("name_kind(Any, Int)") && !reads("count_items(Any, Any)") && reads("find_place(Any, Any)") && reads("find_place(Any, Vector{Int})")
end

# The code tests each value before the call. So a value has the written type when this one is exact, and it can stand in the place of an open tuple type.
@testset "an `invoke` with a tuple whose types only the run knows" begin
    program = """
        function name_type(type)
            return string(type)
        end
        function hide(value)::Any
            return value
        end
        function count_all(rest::Tuple{Vararg{Int}})
            return string("count ", length(rest), rest)
        end
        function count_all(rest)
            return "other"
        end
        function find_union(pair::Union{Nothing,Tuple{Vararg{Int}}})
            return string("union ", pair)
        end
        function find_pair(pair::Union{Nothing,Tuple{Int,Int}})
            return string("pair ", pair)
        end
        function find_either(pair::Union{Tuple{Int,Int},Tuple{String,Int}})
            return string("either ", pair)
        end
        function name_first(pair::Tuple{T,Int}) where {T}
            return name_type(T)
        end
        function name_same(pair::Tuple{T,T}) where {T}
            return name_type(T)
        end
        function name_limit(pair::T) where {T<:Tuple{Int,Int}}
            return name_type(T)
        end
        function name_whole(pair::T) where {T}
            return name_type(T)
        end
        function name_second(pair::Tuple{Vararg{Int}}, second::T) where {T}
            return name_type(T)
        end
        function keep_whole(pair::T) where {T}
            return string("whole ", pair)
        end
        function name_named(pair::T) where {T}
            return name_type(T)
        end
        function ask_vararg(value)
            return string(invoke(count_all, Tuple{Tuple{Vararg{Int}}}, (value, 2)), invoke(count_all, Tuple{Tuple{Vararg{Int}}}, hide((value, 2))))
        end
        function ask_vararg_exact(value)
            return invoke(count_all, Tuple{Tuple{Int,Int}}, (value, 2))
        end
        function ask_whole(value)
            return string(invoke(count_all, Tuple{Any}, (value, 2)), invoke(keep_whole, Tuple{Any}, (value, 2)), invoke(keep_whole, Tuple{Tuple}, (value, 2)))
        end
        function ask_union(value)
            return invoke(find_union, Tuple{Union{Nothing,Tuple{Vararg{Int}}}}, (value, 2))
        end
        function ask_pair(value)
            return invoke(find_pair, Tuple{Union{Nothing,Tuple{Int,Int}}}, (value, 2))
        end
        function ask_either(value)
            return invoke(find_either, Tuple{Union{Tuple{Int,Int},Tuple{String,Int}}}, (value, 2))
        end
        function ask_first(value)
            return invoke(name_first, Tuple{Tuple{Int,Int}}, (value, 2))
        end
        function ask_same(value)
            return invoke(name_same, Tuple{Tuple{Int,Int}}, (value, 2))
        end
        function ask_limit(value)
            return invoke(name_limit, Tuple{Tuple{Int,Int}}, (value, 2))
        end
        function ask_exact(value)
            return string(invoke(name_whole, Tuple{Tuple{Int,Int}}, (value, 2)), invoke(name_whole, Tuple{Tuple{Int,Int}}, hide((value, 2))))
        end
        function ask_number(value)
            return invoke(name_whole, Tuple{Int}, value)
        end
        function ask_second(value)
            return invoke(name_second, Tuple{Tuple{Int,Int},Int}, (value, 2), value)
        end
        function ask_named(value)
            return invoke(name_named, Tuple{@NamedTuple{a::Int}}, (a = value,))
        end
        function ask_nested(value)
            return invoke(name_whole, Tuple{Tuple{Tuple{Int,Int},String}}, ((value, 2), "a"))
        end
        function ask_way_out(value)
            return string(invoke(name_whole, Tuple{Any}, (value::Int, 2)), invoke(name_first, Tuple{Tuple{Any,Int}}, (value::Int, 2)))
        end
        function ask_open(value)
            return string(invoke(name_whole, Tuple{Any}, (value, 2)), invoke(name_whole, Tuple{Tuple}, (value, 2)), invoke(name_whole, Tuple{Tuple{Any,Int}}, (value, 2)))
        end
        function ask_open_first(value)
            return invoke(name_first, Tuple{Tuple{Any,Int}}, (value, 2))
        end
        function ask_place(value)
            pair = (value, 2)::Tuple{Vararg{Int}}
            return count_all(pair)
        end
        """
    names = ("vararg", "vararg_exact", "whole", "union", "pair", "either", "first", "same", "limit", "exact", "number", "second", "named", "nested", "way_out", "open", "open_first", "place")
    text, runs = make_call_program(program, ["ask_$name($value)" for name in names for value in ("1", "\"a\"", "nothing", "(1, 2)") if (name, value) != ("open_first", "(1, 2)")])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
    # `T` is the type of a tuple inside a tuple here.
    result = last(only(find_differences(make_call_program(program, ["ask_open_first((1, 2))"])...)))
    @test result.outcome == Giulia.stopped && startswith(result.text, "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet")
end

# The code of an index gives each value the type of the slot that the run selects from, so the tuple needs no value of its own in the tree.
@testset "a tuple with a part of an open type as an index" begin
    program = """
        struct Grid
            size::Int
        end
        mutable struct Board
            last::Any
        end
        function Base.getindex(grid::Grid, key::Tuple{Int,Int})
            return "numbers"
        end
        function Base.getindex(grid::Grid, key)
            return "other"
        end
        function Base.setindex!(board::Board, value::Tuple{Int,Int}, key::Int)
            board.last = "numbers"
            return nothing
        end
        function Base.setindex!(board::Board, value, key)
            board.last = "other"
            return nothing
        end
        function Base.setindex!(board::Board, value::Int, key::Tuple{Int,Int})
            board.last = "a key of numbers"
            return nothing
        end
        function read_grid(grid, value)
            return grid[(value, 1)]
        end
        function read_known_grid(grid::Grid, value)
            return grid[(value, 1)]
        end
        function write_board(board, value)
            board[1] = (value, 1)
            return board.last
        end
        function write_known_board(board::Board, value)
            board[1] = (value, 1)
            return board.last
        end
        function write_key(board::Board, value)
            board[(value, 1)] = 3
            return board.last
        end
        """
    calls = [name * "(" * object * ", " * value * ")" for (name, object) in
             [("read_grid", "Grid(1)"), ("read_known_grid", "Grid(1)"), ("write_board", "Board(1)"), ("write_known_board", "Board(1)"), ("write_key", "Board(1)")]
             for value in ["1", "\"a\"", "1.5", "nothing"]]
    text, runs = make_call_program(program, calls)
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end

# In each of these places, the compiler knows only `Tuple{Any,Int}` for the value `(value, 1)`, and the run selects the method.
const OPEN_PART_PLACES = """
    struct Grid
        size::Int
    end
    struct Tray{T}
        content::Any
    end
    mutable struct Holder
        grid::Grid
    end
    function Tray{T}(pair::Tuple{Int,Int}) where {T}
        return Tray{T}("numbers")
    end
    function Tray{T}(pair::@NamedTuple{a::Int}) where {T}
        return Tray{T}("a number")
    end
    function make_tray(first::T, value) where {T}
        return Tray{T}((value, 1))
    end
    function (grid::Grid)(pair::Tuple{Int,Int})
        return "numbers"
    end
    function pick(pair::Tuple{Int,Int}; size::Int = 1)
        return size
    end
    function pick_two(pair::Tuple{Int,Int}, other::Tuple{Int,Int})
        return "numbers"
    end
    function pick_list(list::Tuple{Vararg{Tuple{Any,Int}}})
        return pick(list...)
    end
    function pick_with_size(list::Tuple{Vararg{Tuple{Any,Int}}})
        return pick(list...; size = 4)
    end
    function pick_elements(list::Vector{Tuple{Any,Int}})
        return pick(list...)
    end
    function pick_both(list::Tuple{Vararg{Tuple{Any,Int}}})
        return pick_two(list...)
    end
    function call_grid(list::Tuple{Vararg{Tuple{Any,Int}}})
        return Grid(1)(list...)
    end
    function Base.convert(::Type{Grid}, pair::Tuple{Int,Int})
        return Grid(7)
    end
    function Base.convert(::Type{Grid}, other::Tuple)
        return Grid(8)
    end
    function place_variable(value)
        grid::Grid = (value, 1)
        return grid.size
    end
    function place_result(value)::Grid
        return (value, 1)
    end
    function place_field(value)
        holder = Holder(Grid(1))
        holder.grid = (value, 1)
        return holder.grid.size
    end
    function place_element(value)
        grids = Grid[(value, 1)]
        push!(grids, (value, 2))
        grids[1] = (value, 3)
        return grids[1].size + 10 * grids[2].size
    end
    function use(value::Any, place::Int)
        place == 1 && return Tray{Int}((value, 1)).content
        place == 2 && return Tray{Int}((a = value,)).content
        place == 3 && return make_tray(1, value).content
        place == 4 && return pick_list(((value, 1),))
        place == 5 && return pick_with_size(((value, 1),))
        place == 6 && return pick_elements(Tuple{Any,Int}[(value, 1)])
        place == 7 && return pick_both(((value, 1), (value, 2)))
        place == 8 && return call_grid(((value, 1),))
        place == 9 && return place_variable(value)
        place == 10 && return place_result(value).size
        place == 11 && return place_field(value)
        place == 12 && return place_element(value)
        return convert(Grid, (value, 1)).size
    end
    """

@testset "each place that selects a method knows that the run has the types of the parts" begin
    text, runs = make_call_program(OPEN_PART_PLACES, ["string(use($value, $place))" for place in 1:13 for value in ("1", "\"a\"")])
    @test find_errors(ask_about(text)) == []
    @test find_differences(text, runs) == []
end
