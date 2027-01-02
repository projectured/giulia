# The call of a type that only the run knows with a list of values and with keywords, such as `type(values...)` and `type(; options...)`: it has the results and the exceptions of stock Julia.

load_helpers("CallComparison", "LibraryCalls", "CalledTypePrograms")

const LIST_CALLERS = PLAIN_STRUCTS * """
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
