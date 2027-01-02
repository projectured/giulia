# `...` takes each value that a `for` loop takes, such as a list from a rule without brackets, a `Set` or a struct with an own `iterate`, and `Tuple(items)` is `(items...,)`. Stock Julia runs the
# same calls. The forms are those of the source of ProjecturEd.

load_helpers("LibraryCalls")

const LIST_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl")
const JULIA_LOOPS = "using Base.Iterators: take, drop, flatten, countfrom\n"

const LIST_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    function gather(rest...)
        return string(length(rest), rest)
    end
    function choose(a::Int, b::Int)
        return string("two numbers ", a - b)
    end
    function choose(a::String, rest...)
        return string("a text ", rest)
    end
    function choose(rest...)
        return string("others ", rest)
    end
    function draw(first, rest...; size = 1)
        return string(first, rest, size)
    end
    struct Color
        red::Float64
        green::Float64
        blue::Float64
        alpha::Float64
    end
    struct Work
        name::String
        parts::Vector{Any}
        others::Vector{Any}
        last::Any
    end
    struct Countdown
        from::Int
    end
    # Julia calls `length` for `Tuple(items)`, and Giulia does not need it.
    function Base.length(items::Countdown)
        return items.from
    end
    function Base.iterate(items::Countdown)
        return iterate(items, items.from)
    end
    function Base.iterate(items::Countdown, state::Int)
        if state < 1
            return nothing
        end
        return (state, state - 1)
    end
    function note!(visits::Vector{Any}, value)
        push!(visits, value)
        return value
    end
    function fail_at(value::Int)::Int
        if value == 2
            throw(ArgumentError("2 is wrong"))
        end
        return value
    end
    # A method whose code each type has for itself.
    function list_parts(items::A)::Any where {A}
        return (0, items...)
    end
    function name_parts(first, second)
        return string(first, "/", second, " ")
    end

    # The items of a generator over such a value, in variables and in a list. The last one has too few items.
    function join_generator_parts(value)
        items = open_value(value)
        text = ""
        first, second = (item for item in items)
        text *= name_parts(first, second)
        first, second = (string(item, 1) for item in items)
        text *= name_parts(first, second)
        first, second = (item for item in items if item !== 2)
        text *= name_parts(first, second)
        first, second = ((item, other) for item in items for other in 1:2)
        text *= name_parts(first, second)
        list = Any[0, 0]
        generator = (item for item in items)
        for round in 1:2
            list[2], list[1] = generator
        end
        text *= name_parts(list[1], list[2])
        try
            first, second, third, fourth, fifth = generator
        catch exception
            text *= string(typeof(exception), " ")
        end
        return text
    end

    # `merge` of a tuple with names and a list of pairs. Its last value wins for a name that it has two times.
    function join_merges()
        names = (a = 1, b = "x")
        text = string(merge(names, [:b => 2, :c => 3, :b => 4]), merge(names, Dict(:b => 2)), merge(names, (name => string(name) for name in (:b, :c))), merge(names, Any[:d => nothing, (:a, 5)]))
        for others in ([:b => 2, :c => 3, :b => 4], Dict(:b => 2), (name => string(name) for name in (:b, :c)), Any[:d => nothing, (:a, 5)], Pair{Symbol,Int}[])
            text *= string(merge(open_value(names), open_value(others)))
        end
        return text
    end

    struct Pack{K,V}
        keys::Vector{K}
        values::Vector{V}

        function Pack{K,V}() where {K,V}
            return new{K,V}(K[], V[])
        end
    end

    function Pack{K,V}(pairs::Pair...) where {K,V}
        pack = Pack{K,V}()
        for (key, value) in pairs
            push!(pack.keys, key)
            push!(pack.values, value)
        end
        return pack
    end

    pack_list(items) = Pack{Symbol,Any}(items...)

    Pack(pairs::Pair...) = Pack{Any,Any}(pairs...)

    struct Tray{T}
        cells::Vector{T}

        function Tray{T}(items...) where {T}
            cells = T[]
            for item in items
                push!(cells, item)
            end
            return new{T}(cells)
        end
    end

    function Tray{T}(first::String, others::T...) where {T}
        return Tray{T}(length(others), length(first), 100)
    end

    describe_pack(pack::Pack) = string(typeof(pack), " ", pack.keys, " ", pack.values, "; ")

    function join_braces()
        list = Any[Pack(), Pack(:a => 1), Pack(:a => 1, "b" => 2.5, 3 => nothing)]
        text = string([describe_pack(pack) for pack in list]..., describe_pack(Pack([:a => 1, :b => 2]...)), describe_pack(pack_list([:a => 1, :b => "c"])), describe_pack(pack_list(Any[:a => 1])), describe_pack(Pack{Symbol,Int}([:a => 1]...)))
        for items in Any[[1, 2, 3], Int[], ["a"], Any[1, "b"], Any["a", 2], (4, 5)]
            text *= string(Tray{Any}(items...).cells, " ")
            try
                text *= string(Tray{Int}(items...).cells, " ")
            catch exception
                text *= string(typeof(exception), " ")
            end
        end
        return text
    end
    """

const LIST_SOURCES = ["(x + 1 for x in numbers)", "(x for x in numbers if x > 1)", "((x, y) for x in numbers for y in 1:x)", "take(numbers, 2)", "flatten([numbers, [9]])", "Set([7])", "Dict(1 => \"a\")", "keys(Dict(1 => \"a\"))", "values(Dict(1 => \"a\"))",
                      "Countdown(3)", "open_value(x for x in numbers)", "open_value(Countdown(2))"]
const LIST_BODIES = [
    ["return string($call)" for source in LIST_SOURCES for call in ("gather($source...)", "Tuple($(startswith(source, "(") ? source[2:end-1] : source))")];
    ["return $call" for call in (
        "string((0, (x for x in numbers)...), ((x for x in numbers)..., 0), (1, take(numbers, 1)..., Countdown(2)..., \"a\"))",
        "choose((x for x in (5, 3))...)", "choose((x for x in (5, 3, 1))...)", "choose(\"a\", (x for x in numbers)...)", "choose((string(x) for x in numbers)...)", "choose((x for x in numbers if x > 9)...)",
        "draw(0, (x for x in numbers)...; size = 3)", "string(Color((x / 2 for x in (1, 2, 3))..., 1.0))", "string(Work(\"a\", (Any[] for index in 1:2)..., nothing).last)",
        "string(Any[(x * 2 for x in numbers)..., \"#\"], Any[numbers..., (x for x in numbers if x != 2)..., Set([4])...])", "string([0, (x for x in numbers)...], [Countdown(3)...])", "string(Pair{Symbol,Int}[:a => 1, (name => 2 for name in (:b, :c) if name !== :c)...])",
        "string(Tuple(round(Int, x / 2) for x in [3.0, 5.0]), Tuple((x, string(x)) for x in numbers), Tuple(string(name) => value for (name, value) in Dict(:a => 1)))",
        "string(Tuple(numbers), Tuple((1, \"a\")), Tuple(\"aé\"), Tuple(1 => 2), Tuple(5), Tuple((a = 1, b = 2)), Tuple(open_value(numbers)), Tuple(Int[]))",
        "string(typeof(Tuple(x for x in numbers)), typeof(Tuple(\"a\" for x in numbers)), Tuple(x for x in numbers) == (1, 2, 3))", "string(list_parts(take(numbers, 2)), list_parts(Countdown(2)), list_parts(numbers))",
        "gather((x for x in Any[1, nothing, \"a\"])...)", "gather((fail_at(x) for x in numbers)...)",
        # The loop and the call give the items in one order.
        "string(Tuple(Set(numbers)) == Tuple([x for x in Set(numbers)]), Tuple(Dict(x => 1 for x in numbers)) == Tuple([x for x in Dict(x => 1 for x in numbers)]))")];
    # All values come before the first item of a rule, as in Julia.
    # A list of pairs behind the `;` gives keywords and the parts of a tuple with names. The last value of a name wins, at the place of the first one.
    ["return $call" for call in (
        "draw(0; (name => 3 for name in (:size,))...)", "draw(0; Dict(:size => 4)...)", "draw(0, numbers...; [(:size, \"a\")]...)", "draw(0; ((:size => numbers,)...,)...)", "draw(0; Pair{Symbol,Int}[]...)",
        "draw(0; open_value([:size => 5])...)", "draw(0; open_value((size = 6,))...)", "draw(0; open_value(name => 7 for name in (:size,))...)", "draw(0; size = 8, (name => 9 for name in (:size,))...)",
        "string((; a = 1, (name => 2 for name in (:a, :b))..., c = 3), (; (name => string(name) for name in (:x, :y, :x))...), (; take([:a => 1, :b => 2], 1)..., (b = 3,)...))",
        "string((; [:a => 1, :b => 2.5, :a => \"last\"]...), typeof((; (:a => 1, :b => nothing)...)), (; Any[]...))",
        "draw(0; [\"size\" => 1]...)", "draw(0; [1]...)", "draw(0; [:size => 1, 2 => 3]...)")];
    ["visits = Any[]\ntext = gather((note!(visits, x) for x in (note!(visits, \"list\"), 1))..., note!(visits, \"last\"))\nreturn string(visits, text)",
    "try\n    return gather(open_value(nothing)...)\ncatch exception\n    return string(exception isa MethodError)\nend",
    # The items of a generator in variables, `merge` with a list of pairs, and a constructor whose braces give the type parameters of the method.
    "return string(join_generator_parts((1, 3)), join_generator_parts([3, 2, 5]), join_generator_parts(\"abc\"))", "return join_merges()", "return join_braces()"]]

@testset "each value that a loop takes can stand before the three dots" begin
    bodies = ["numbers = [1, 2, 3]\n$body" for body in LIST_BODIES]
    @test compare_bodies(LIST_LIBRARY, LIST_FUNCTIONS, bodies; julia_head = JULIA_LOOPS) == []
end

const TUPLE_CALL_ERROR = "`Tuple` needs one value whose elements it takes, as in `Tuple(items)`; write a tuple of some values as `(a, b)`"
const LIST_NEEDS = "needs a tuple, a pair, an array, a text, a character, a number or a value with an `iterate`"
const LIST_ERRORS = ["return Tuple(nothing)" => "`Tuple` $LIST_NEEDS, nothing gives Nothing", "return gather(:a...)" => "`...` $LIST_NEEDS, the value gives Symbol", "return Tuple(Color(1.0, 1.0, 1.0, 1.0))" => "`Tuple` $LIST_NEEDS, Color gives Color",
                     "return Tuple(1, 2)" => TUPLE_CALL_ERROR, "return Tuple()" => TUPLE_CALL_ERROR]

@testset "the errors of a value without items, and a list without an end" begin
    found = [body => first(string(try last.(find_errors(ask_about("$LIST_LIBRARY\n$(LIST_FUNCTIONS)function run_error()\n    $body\nend\n"))) catch exception exception.msg end), 400) for (body, _) in LIST_ERRORS]
    @test [body => text for ((body, text), (_, expected)) in zip(found, LIST_ERRORS) if !occursin(expected, text)] == []
    # Julia fills the memory. Here the limit of the run stops it.
    program = compile_program("$LIST_LIBRARY\n$(LIST_FUNCTIONS)function run_endless(text::String)\n    return gather(countfrom()...)\nend\n"; starts = RUN_FUNCTIONS)
    @test has_reached_limit(only(run_calls(program, ["run_endless" => ""]; time_limit = 1.0)))
end
