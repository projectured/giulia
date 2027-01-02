# `map(f, size)` of a tuple with names, `size[name]` with a symbol, `haskey(size, name)`, and `get` of a tuple. Each call is compared with stock Julia.

load_helpers("CallComparison", "KeptObjects", "LanguageRun", "LanguageText")

# The library for Giulia. Stock Julia has its own functions.
const MAP_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl"]), "\n")

const MAPPED = TEXT_FUNCTIONS * """
    struct Box
        size::Int
    end
    struct Adder
        step::Int
    end
    function (adder::Adder)(value)
        return value + adder.step
    end
    struct Cell
        compute::Any
    end
    struct Leaf
        text::Any
        selection::Any
        mouse_target::Any
    end
    # The same value, for a caller that does not know its type.
    function hide(value)::Any
        return value
    end
    struct Measure
        size::Int
    end
    function Measure()
        return Measure(7)
    end
    function make_five()
        return 5
    end
    function get_size(box::Box)
        return box.size
    end
    function draw(text; width = 80, height = 25)
        return string(text, width, " ", height)
    end
    # The value, whether it has two parts of the type `Int`, and the type of each part that is no tuple.
    function show_type(value)
        if !(value isa NamedTuple)
            return string(value)
        end
        types = Any[]
        for part in value
            if !(part isa Tuple) && !(part isa NamedTuple)
                push!(types, typeof(part))
            end
        end
        return string(value, value isa @NamedTuple{a::Int, b::Int}, types)
    end
    function note_part(seen, part)
        push!(seen, part)
        return part
    end
    # The parts are read in the order of the tuple.
    function list_parts()
        seen = Any[]
        map(part -> note_part(seen, part), (b = 1, a = 2))
        return seen
    end
    function check_part(seen::Vector{Int}, part::Int, limit::Int)
        if part > limit
            error("too large")
        end
        push!(seen, part)
        return seen
    end
    function count_until(limit::Int)
        seen = Int[]
        try
            map(part -> check_part(seen, part, limit), (a = 1, b = 2, c = 3))
        catch exception
            return string(seen, exception isa ErrorException)
        end
        return string(seen)
    end
    function read_part(size::T, name) where {T<:NamedTuple}
        return size[name]
    end
    function read_open_part(size::NamedTuple, name::Symbol)
        return size[name]
    end
    function has_part(size::NamedTuple, name)
        return haskey(size, name)
    end
    function add_parts(size)
        total = 0
        for name in (:a, :b)
            total = total + size[name]
        end
        return total
    end
    # Only the run knows the names of the tuple.
    function map_open(change, size::NamedTuple)
        return map(change, size)
    end
    function map_open_with(size::NamedTuple, step)
        return map(part -> string(part, step), size)
    end
    function map_open_until(size::NamedTuple, limit::Int)
        seen = Int[]
        try
            map(part -> check_part(seen, part, limit), size)
        catch exception
            return string(seen, exception isa ErrorException)
        end
        return string(seen)
    end
    # The two functions of the editor that need these forms.
    function get_computations(input, is_live::Bool)
        if is_live
            return (selection = () -> input, mouse_target = () -> string(input))
        end
        return (selection = () -> nothing, mouse_target = () -> string(input))
    end
    function make_path_cells(input, is_live::Bool)
        return map(compute -> Cell(compute), get_computations(input, is_live))
    end
    function read_path_cells(input, is_live::Bool)
        cells = make_path_cells(input, is_live)
        return string(cells.selection.compute(), " ", cells.mouse_target.compute())
    end
    function put_path_cells(node, cells::NamedTuple)
        parts = Any[]
        for name in fieldnames(typeof(node))
            if haskey(cells, name)
                push!(parts, cells[name])
            else
                push!(parts, getfield(node, name))
            end
        end
        return Leaf(parts...)
    end
    """

const MAP_CALLS = [
    "map(x -> x + 1, (a = 1, b = 2))", "map(x -> string(x), (a = 1, b = 2.5))", "map(x -> x, (;))", "map(x -> nothing, (a = 1, b = 2))", "map(x -> (x, x), (a = 1, b = \"b\"))", "map(get_size, (b = Box(1), a = Box(2)))",
    "map(x -> 2.5, (a = 1,))", "map(Adder(3), (a = 1, b = 2.5))", "map(hide(get_size), (a = Box(1),))", "map(hide(x -> x), (a = 1, b = 'b'))", "map(x -> x, (a = hide(1), b = hide(\"b\")))", "map(x -> x.size, (a = Box(1), b = hide(Box(2))))",
    "map(call -> call(), (selection = () -> 1, mouse_target = () -> \"a\"))", "map(x -> x + 1, map(x -> 2 * x, (a = 1, b = 2)))", "map(x -> x + 1, (1, 2))", "list_parts()", "map(x -> x === nothing, (a = nothing, b = 1))",
    "(; map(x -> x + 1, (a = 1, b = 2))..., b = 5)", "map(x -> x + 1, (a = 1, b = 2)).b", "read_part(map(x -> Any[x], (a = 1, b = 2)), :b)", "make_path_cells(\"input\", true).selection isa Cell", "map(first -> first, (first = 1, map = 2))",
    "map((x, step = 10) -> x + step, (a = 1, b = 2))", "map(hide((x, step = x) -> x + step), (a = 1, b = 2))"]
const OPEN_MAP_CALLS = ["map_open($change, $size)" for change in ["x -> x", "x -> string(x)", "Adder(3)", "x -> (x, 1)", "x -> nothing"] for size in ["(a = 1, b = 2)", "hide((b = 2.5, a = 1))", "(;)", "(x = 7,)", "(a = 1, b = 2, c = 3, d = 4, e = 5)"]]
append!(OPEN_MAP_CALLS, ["map_open(get_size, (b = Box(1), a = Box(2)))", "map_open_with((a = 1, b = \"b\", c = nothing), 2)", "map_open_with((;), 2)", "map_open(x -> x + 1, map_open(x -> 2 * x, (a = 1, b = 2)))",
                         "map_open(part -> map_open(x -> string(x), part), (a = (b = 1,), c = (d = 2, e = 3)))", "map_open(x -> x, (a = 1, b = 2)).b", "map_open_until((a = 1, b = 2, c = 3), 1)", "map_open_until((a = 1, b = 2, c = 3), 5)"])
# The type of the value is open, so the run selects between this method and those for other collections.
append!(OPEN_MAP_CALLS, ["map($change, hide($size))" for change in ["x -> string(x)", "Adder(3)", "hide(Adder(3))", "x -> nothing"] for size in ["(a = 1, b = 2)", "(b = 2.5, a = 1)", "(;)", "(1, 2)", "[1, 2]", "()"]])
append!(OPEN_MAP_CALLS, ["map(Any[Adder(3), (a = 1, b = 2.5)]...)", "map(Any[Adder(3), (1, 2.5)]...)", "map(hide(x -> map(Adder(x), (c = x,))), hide((a = 1, b = 2)))", "map(x -> x, hide((a = 1, b = \"b\"))).b", "map(size -> map(x -> x, size), (a = (b = 1,),))", "map(x -> x, hide((a = 1,)))"])
const PART_CALLS = [
    "(a = 1, b = 2.5)[:a]", "(a = 1, b = 2.5)[:b]", "read_part((a = 1, b = 2.5), :b)", "read_part((a = 1, b = 2), :b) + 1", "read_part((a = 1, b = 2.5), 1)", "read_part((a = 1, b = 2.5), hide(:b))", "read_part(hide((a = 1, b = 2.5)), :a)",
    "read_open_part((a = 1, b = \"b\"), :b)", "hide((a = 1, b = 2.5))[:b]", "add_parts((b = 1, a = 2))", "add_parts(hide((b = 1, a = 2.5)))", "(a = (b = 1,),)[:a][:b]"]
const KEY_CALLS = [
    "haskey((a = 1, b = 2.5), :b)", "haskey((a = 1, b = 2.5), :c)", "haskey((a = 1,), 1)", "haskey((a = 1,), 2)", "haskey((a = 1,), 0)", "haskey((;), :a)", "has_part((a = 1, bc = 2), :bc)", "has_part((a = 1, bc = 2), :b)", "has_part((a = 1, bc = 2), :c)",
    "has_part((;), :a)", "has_part((a = 1,), 1)", "has_part((a = 1,), 2)", "haskey(hide((a = 1,)), :a)", "haskey(hide((a = 1,)), hide(:b))", "haskey(hide((a = 1,)), hide(1))", "haskey(Dict(:a => 1), :a)", "haskey(hide(Dict(:a => 1)), :b)",
    "isdefined(hide((a = 1,)), :a)", "isdefined(hide((a = 1,)), :b)"]
# `get` with a default value, and with a function, a type or a closure that makes it. A type stands in the place of the function, as in the editor: `get(FontFileMeasure, options, :measure)`.
const GET_CALLS = [
    ["get($make, $options, $key)" for make in ["make_five", "Measure", "Vector{Int}", "() -> \"six\"", "hide(Measure)", "hide(make_five)"] for options in ["(measure = 3, other = 2.5)", "hide((measure = 3,))", "hide((;))"] for key in [":measure", ":other"]];
    ["get($options, $key, $default)" for options in ["(a = 1, b = \"b\")", "hide((a = 1, b = \"b\"))", "(;)"] for key in [":b", ":c", "1", "3", "0", "hide(:a)", "hide(2)"] for default in ["9", "nothing"]];
    ["get($make$items, $place$default)" for (make, default) in ["" => ", 9", "make_five, " => "", "hide(Measure), " => ""] for items in ["(4, \"b\")", "hide((4, \"b\"))", "()"] for place in ["1", "2", "3", "0", "hide(0x02)"]];
    "get((a = 1,), :b, x -> x + 1)(8)"; "get(hide((a = 1,)), hide(\"a\"), 2)"]
const EDITOR_CALLS = ["read_path_cells(5, true)", "read_path_cells(5, false)", "put_path_cells(Leaf(1, 2, 3), (selection = \"s\", mouse_target = nothing))", "put_path_cells(Leaf(1, 2, 3), (;))", "put_path_cells(Leaf(1, 2, 3), (text = 'a', other = 5))"]

"The calls whose result is not that of stock Julia."
function find_map_differences(calls)
    text, runs = make_call_program(MAPPED, calls)
    @test find_errors(ask_about(MAP_LIBRARY * text)) == []
    return [calls[parse(Int, chopprefix(call, "run_"))] => (expected, result.text) for ((call, _), expected, result) in find_differences(text, runs; known_text = MAP_LIBRARY)]
end

@testset "map, an index with a symbol and haskey of a tuple with names" begin
    @test find_map_differences([["show_type($call)" for call in [MAP_CALLS; OPEN_MAP_CALLS; PART_CALLS; KEY_CALLS]]; EDITOR_CALLS .|> call -> "string($call)"]) == []
    @test find_map_differences(["count_until(5)", "count_until(1)", "draw(\"a\"; map(x -> x + 1, (height = 1, width = 2))...)"]) == []
end

@testset "get of a tuple" begin
    @test find_map_differences(["show_type($call)" for call in GET_CALLS]) == []
end

"The errors of a method with a body, without the slot and the line."
find_body_errors(body) = [message for (_, _, message) in find_errors(ask_about("$MAP_LIBRARY$(MAPPED)function f(size::NamedTuple, name::Symbol)\n$body\nend\n"))]

@testset "the errors of these forms" begin
    for (body, expected) in ["return (a = 1, b = 2)[:c]" => "NamedTuple{:a,:b,Tuple{Int,Int}} has no field c",
                             "return (;)[name]" => "`NamedTuple()` has no part",
                             "return map((x, y) -> x, (a = 1,))" => "Closure {1, f(NamedTuple, Symbol)} takes 2 values, the call gives 1",
                             "return map((x, y, z = 1) -> x, (a = 1,))" => "Closure {1, f(NamedTuple, Symbol)} takes 2 or 3 values, the call gives 1",
                             "return map(part -> missing_name(part), (a = 1,))" => "there is no function or struct missing_name",
                             "return map(get_size, (a = 1,))" => "there is no get_size(Int); get_size exists as get_size(Box)"]
        @test (body, find_body_errors(body)) == (body, [expected])
    end
end

@testset "a program without a function `map` has the one of the language" begin
    text, runs = make_call_program(TEXT_FUNCTIONS * "function hide(value)::Any\n return value\nend\n", ["string(map(x -> x + 1, (a = 1, b = 2)))", "string(map(x -> x, (;)))", "string(map(x -> x + 1, hide((a = 1, b = 2))))"])
    @test find_differences(text, runs) == []
end

@testset "a method of the program goes before the one of the language" begin
    own = "function map(change, size::NamedTuple)\n return \"own\"\nend\nfunction map(change, text::String)\n return string(change(text), text)\nend\n"
    text, runs = make_call_program(TEXT_FUNCTIONS * "function hide(value)::Any\n return value\nend\n" * own, ["map(x -> x, (a = 1,))", "map(x -> x, hide((a = 1,)))", "map(ncodeunits, \"a\")"])
    @test find_differences(text, runs) == []
end

@testset "the facts of these forms say where their code takes memory" begin
    text, _ = make_call_program(MAPPED, ["string($call)" for call in [MAP_CALLS; PART_CALLS]])
    @test find_memory_differences(ask_about(MAP_LIBRARY * text)) == []
end
