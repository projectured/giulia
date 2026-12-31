# The calls with a dot, such as `f.(items)` and `a .+ b`. The compiler puts one loop around all calls with a dot that stand in each other (`compiler/DottedCall.gl`), and the library gives the elements and
# the shape of the result (`library/dotted.gl`). Each result is compared with the one of stock Julia: its type, its items and their types.

using Random: MersenneTwister
load_helpers("CallComparison", "Example", "InstanceUse", "LanguageRun", "LanguageText", "GeneratorUse")

const DOTTED_LIBRARY = string(GENERATOR_LIBRARY, "\n", join(map(read_library_group, ["flags.gl", "substring.gl", "search.gl", "matrix.gl", "dotted.gl"]), "\n"), "\n")

const DOTTED_PROGRAM = TEXT_FUNCTIONS * """
    @noinline function hide(value)::Any
        return value
    end
    function make_grid(height::Int, width::Int)::Matrix{Int}
        grid = Matrix{Int}(undef, height, width)
        for place in 1:height * width
            grid[place] = 10 * place
        end
        return grid
    end
    function make_floats(height::Int, width::Int)::Matrix{Float64}
        grid = Matrix{Float64}(undef, height, width)
        for place in 1:height * width
            grid[place] = 0.0
        end
        return grid
    end
    twice(value::V) where {V} = 2 * value
    half(value::V) where {V} = value > 2 ? value / 2 : value
    describe(value::Number) = string(typeof(value), " 1, ", typeof(value), " ", value)
    function describe(items)
        texts = [string(typeof(items), " ", length(items))]
        for item in items
            push!(texts, string(typeof(item), " ", item))
        end
        return join_texts(texts, ", ")
    end
    function describe_try(call)
        try
            return describe(call())
        catch exception
            return string(typeof(exception))
        end
    end
    """

# The values of the calls: lists, tuples, matrices and numbers whose shapes fit in most pairs.
const DOTTED_VALUES = ["[1, 2, 3]", "[2.5, 1.0, -3.0]", "Int[]", "[7]", "Any[1, 2.5, 3]", "[true, false, true]", "(1, 2, 3)", "(4.5, 2, 1)", "(6,)", "5", "2.5", "true", "collect(1:3)", "Ref(3)", "make_grid(3, 2)", "make_grid(1, 2)",
                       "Float32[1, 2, 3]", "UInt8[1, 2, 3]", "[1, 2]"]

"The text of a random call with a dot. `parts` gets the values, which the text names."
function draw_dotted_call(random, depth, parts; is_open = false)
    if depth == 0 || rand(random) < 0.25
        # Of an empty list with an open type, no element says which type the elements of the result have.
        push!(parts, rand(random, is_open ? filter(!=("Int[]"), DOTTED_VALUES) : DOTTED_VALUES))
        return "part$(length(parts))"
    end
    draw() = draw_dotted_call(random, depth - 1, parts; is_open)
    form = rand(random, 1:9)
    form == 1 && return "twice.($(draw()))"
    form == 2 && return "half.($(draw()))"
    form == 3 && return "max.($(draw()), $(draw()))"
    form == 4 && return "($(draw()) $(rand(random, [".==", ".<", ".!="])) $(draw()))"
    form == 5 && return "ifelse.($(draw()) .> 1, $(draw()), 0)"
    form == 6 && return ".-($(draw()))"
    form == 7 && return "($(draw()) .+ $(rand(random, ["1", "0.5", "(1, 2, 3)", "[1, 2, 3]"])))"
    return "($(draw()) $(rand(random, [".+", ".-", ".*"])) $(draw()))"
end

const DOTTED_CALL_COUNT = parse(Int, get(ENV, "DOTTED_CALLS", "50"))

"The text of a program for stock Julia, where it gives its methods to the functions of `Base`."
write_for_julia(program) = replace(program, r"^broadcastable\("m => "Base.broadcastable(")

# The lists that get the elements of a random call: their elements can take each number.
const DOTTED_TARGETS = ["Any[0, 0, 0]", "[0.0, 0.0, 0.0]", "[0.5]", "Float64[]", "view([0.0, 1.0, 2.0, 3.0], 2:4)", "make_floats(3, 2)", "make_floats(1, 2)"]

"The random calls whose result is another one in stock Julia, with the results of both."
function find_dotted_differences(random; is_open)
    calls = map(1:DOTTED_CALL_COUNT) do index
        parts = String[]
        text = draw_dotted_call(random, 1 + index % 3, parts; is_open)
        if index % 4 == 0
            # A write into a list, which the result then shows.
            target = rand(random, DOTTED_TARGETS)
            push!(parts, target)
            text = "collect(part$(length(parts)) $(rand(random, [".=", ".=", ".+="])) $text)"
        end
        return isempty(parts) ? ("twice.(3)", parts) : (startswith(text, "part") ? "twice.($text)" : text, parts)
    end
    functions = map(enumerate(calls)) do (index, (text, parts))
        lines = [is_open ? "    part$place = hide($part)\n" : "    part$place = $part\n" for (place, part) in enumerate(parts)]
        "function run_$index(text::String)\n$(join(lines))    return describe_try(() -> $text)\nend\n"
    end
    program = DOTTED_PROGRAM * join(functions)
    @test find_errors(ask_about(DOTTED_LIBRARY * program)) == []
    found = find_differences(compile_program(DOTTED_LIBRARY * program), program, ["run_$index" => "ab" for index in eachindex(calls)]; time_limit = 60.0)
    return [(calls[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found]
end

@testset "a call with a dot of values with known types is that of stock Julia" begin
    @test find_dotted_differences(MersenneTwister(1); is_open = false) == []
end

@testset "a call with a dot of values whose types only the run knows is that of stock Julia" begin
    @test find_dotted_differences(MersenneTwister(2); is_open = true) == []
end

# The places of a call with a dot in a program, the order of the calls, own types and the ranges.
const DOTTED_USES = """
    struct Point
        x::Int
        y::Int
    end
    broadcastable(point::Point) = Ref(point)
    Base.:+(first::Point, second::Point) = Point(first.x + second.x, first.y + second.y)
    show_point(point::Point) = string("(", point.x, ",", point.y, ")")
    move(point::Point, step; scale = 1) = point.x + step * scale
    function note!(seen::Vector{String}, name::String, value)
        push!(seen, name)
        return value
    end
    function note_item!(seen::Vector{String}, item)
        push!(seen, string(item))
        return nothing
    end
    function run_order(text::String)
        seen = String[]
        items = note!(seen, "a", [1, 2])
        total = note!(seen, "b", [5, 6]) .+ note!(seen, "c", 10) .* note!(seen, "d", items)
        note_item!.(Ref(seen), items)
        length(items) == 2 && note_item!.(Ref(seen), [7])
        result = note_item!.(Ref(seen), [8, 9])
        return string(describe(total), describe(seen), describe(result))
    end
    function run_points(text::String)
        points = [Point(1, 2), Point(3, 4)]
        parts = [describe(show_point.(points .+ Point(1, 1))), show_point(Point(1, 1) .+ Point(2, 2)), describe(getfield.(points, :x)), describe(show_point.(Point.([1, 2], 3)))]
        append!(parts, [describe(move.(points, [1, 2])), describe(move.(points[1], (1, 2); scale = 10)), string(move.(points[1], 4))])
        return join_texts(parts, "; ")
    end
    function run_texts(text::String)
        texts = split(text, 'b')
        parts = [describe(string.(texts)), describe("-" .* texts), describe(string.(texts, "x", [1, 2])), describe(length.(texts)), describe(texts .== "a"), describe([:a, :b] .=> [1, 2]), describe("x" .=> (1, 2))]
        append!(parts, [describe([1, nothing] .== nothing), describe(in.([1, 5], Ref([1, 2]))), describe(isa.([1, 2], Int)), describe(typeof.((1, 2.5, text))), describe(Float64.([1, 2])), describe(round.(Int, [1.4, 2.6]))])
        return join_texts(parts, "; ")
    end
    function run_places(text::String)
        rows = [[1, 2], [3, 4]]
        parts = [describe(sum.(rows)), describe(map(row -> row .+ 1, rows)), describe([row .* 2 for row in rows]), describe(length.(rows) .+ first.(rows)), describe((a -> a .^ 2)([1, 2])), describe([[1] .+ 1; [2] .* 2])]
        total = 0
        for item in [1, 2, 3] .* 2
            total += item
        end
        while any([total] .> 5)
            total -= 5
        end
        push!(parts, string(total, all([1, 2] .< 3) ? "small" : "large"))
        return join_texts(parts, "; ")
    end
    function run_ranges(text::String)
        count = length(text)
        parts = [describe((1:count) .+ 1), describe(1 .+ (1:count)), describe((1:count) .- 1), describe(10 .- (1:count)), describe(.-(1:count)), describe((1:2:7) .+ count), describe((1:count) .* (1:count)), describe(twice.(1:count))]
        append!(parts, [describe((1:count) .+ 1 .- 2), describe(hide(1:count) .+ 1), describe(((1:count) .+ 1) .^ 2), describe((1:0) .+ 1), describe((1:count) .== 2)])
        return join_texts(parts, "; ")
    end
    mutable struct Page
        lines::Vector{Int}
        steps::Int
    end
    function count_step!(page::Page, item)
        page.steps += 1
        return item + page.steps
    end
    function stop_at_three(item)
        item == 3 && error("three")
        return 10 * item
    end
    function run_writes(text::String)
        items = collect(1:length(text))
        first = items
        items .= 7
        parts = [string(items === first), describe(items .= [2, 3, 4, 5][1:length(items)])]
        items .+= 1.0
        items[2:end] .-= 1
        items[1:2] .= (8, 9)
        items[end] *= 2
        floats = [1.0, 2.0, 3.0]
        append!(parts, [describe(items), describe(floats .= half.(floats .+ 2) .* 2), describe(floats .= 1:3), describe(floats .= (1:3) .+ 1), describe(collect(floats[1:2] .= twice.([4, 5])))])
        page = Page([1, 2, 3], 0)
        page.lines .= count_step!.(Ref(page), [10, 20, 30])
        page.lines[count_step!(page, 0) - 2:end] .*= 2
        append!(parts, [string(page.steps), describe(page.lines), describe((page.lines .= [5]) .+ 1)])
        flags = [1, 2, 3] .> 1
        flags .= .!flags
        append!(parts, [describe(flags), describe(flags .= [true, true, false])])
        hidden = hide([1, 2])
        hidden .= hide([3, 4]) .* 2
        append!(parts, [describe(hidden), describe(hidden .+= hide(1))])
        return join_texts(parts, "; ")
    end
    # A part of a matrix, and values that lie in the list that gets them.
    function run_shared(text::String)
        grid = make_grid(3, 3)
        grid[2:3, 2:end] .= make_grid(1, 2)
        parts = [describe(grid), describe(collect(grid[:, 1] .= [7, 8, 9])), describe(collect(grid[2, :] .+= 1)), describe(grid .= [1, 2, 3] .+ 0), describe(grid .-= grid[1:1, :]), describe(grid .= 5)]
        items = [1, 2, 3, 4]
        items[2:4] .= view(items, 1:3)
        push!(parts, describe(items))
        items[1:3] .= view(items, 2:4) .+ 1
        push!(parts, describe(items))
        view(items, [4, 3, 2, 1]) .= items
        push!(parts, describe(items))
        items .= items[[2, 1, 4, 3]]
        view(items, [3, 1, 2, 4]) .= items .+ 1
        push!(parts, describe(items))
        return join_texts(parts, "; ")
    end
    function run_unfinished_write(text::String)
        items = [0, 0, 0, 0]
        failed = describe_try(() -> items .= stop_at_three.([1, 2, 3, 4]))
        parts = [failed, describe(items)]
        for call in (() -> items .= [1, 2], () -> items .= [1, 2] .+ [1, 2, 3], () -> items[1:2] .= (1, 2, 3), () -> make_grid(2, 2) .= [1, 2, 3], () -> items .= twice.([1, 2, 3]), () -> items .= 1.5, () -> items[2:9] .= 0)
            try
                push!(parts, describe(call()))
            catch exception
                push!(parts, sprint(showerror, exception))
            end
        end
        push!(parts, describe(items))
        return join_texts(parts, "; ")
    end
    function run_errors(text::String)
        parts = String[]
        for call in (() -> [1, 2] .+ [1, 2, 3], () -> [1, 2] .+ (1, 2, 3), () -> make_grid(2, 2) .+ [1, 2, 3], () -> string.(Dict(1 => 2)), () -> string.((a = 1,)))
            try
                push!(parts, describe(call()))
            catch exception
                push!(parts, sprint(showerror, exception))
            end
        end
        return join_texts(parts, "; ")
    end
    """

@testset "a call with a dot stands in each place of a value, and an own type has its method of broadcastable" begin
    calls = [name => text for name in ("run_order", "run_points", "run_texts", "run_places", "run_ranges", "run_errors", "run_writes", "run_shared", "run_unfinished_write") for text in ("abc", "xbyz")]
    for is_direct in (false, true)
        program = compile_program(DOTTED_LIBRARY * DOTTED_PROGRAM * DOTTED_USES; is_direct)
        @test find_differences(program, write_for_julia(DOTTED_PROGRAM * DOTTED_USES), calls) == []
    end
end

@testset "the compiler knows the type of the result" begin
    program = ask_about("$DOTTED_LIBRARY\n" * """
        function add_lists(first::Vector{Int}, second::Vector{Int})
            return first .+ second
        end
        function add_floats(items::Vector{Int}, step::Float64)
            return items .+ step .* 2
        end
        function add_rows(grid::Matrix{Int}, rows::Vector{Float64})
            return grid .* rows
        end
        function add_parts(parts::Tuple{Int,Int}, step::Int)
            return parts .+ step
        end
        function add_numbers(first::Int, second::Float64)
            return first .+ second
        end
        function move_range(count::Int)
            return (1:count) .+ 1 .- 2
        end
        function count_letters(texts::Vector{String})
            return length.(texts)
        end
        function compare_items(items::Vector{Int})
            return items .== 1
        end
        function write_items(items::Vector{Float64}, others::Vector{Int})
            return items .= others .+ 1
        end
        function write_part(items::Vector{Int})
            return items[2:3] .= 0
        end
        """)
    @test find_errors(program) == []
    types = ["add_lists(Vector{Int}, Vector{Int})" => "Vector{Int}", "add_floats(Vector{Int}, Float64)" => "Vector{Float64}", "add_rows(Matrix{Int}, Vector{Float64})" => "Matrix{Float64}",
             "add_parts(Tuple{Int,Int}, Int)" => "Tuple{Int,Int}", "add_numbers(Int, Float64)" => "Float64", "move_range(Int)" => "UnitRange{Int}", "count_letters(Vector{String})" => "Vector{Int}",
             "compare_items(Vector{Int})" => "BitVector", "write_items(Vector{Float64}, Vector{Int})" => "Vector{Float64}", "write_part(Vector{Int})" => "SubArray{Int,Vector{Int},UnitRange{Int}}"]
    @test [slot => string(get_answer(program, Compiler.ASK_RESULT_TYPE, slot)) for (slot, _) in types] == types
end

@testset "a range that the language has not yet stops the run with its reason" begin
    program = compile_program("$DOTTED_LIBRARY\nfunction run_range(text::String)\n return string((1:length(text)) .* 2)\nend\nfunction run_sum(text::String)\n return string((1:2) .+ 0.5)\nend\n")
    for result in run_calls(program, ["run_range" => "abc", "run_sum" => "abc"])
        @test result.outcome == Giulia.stopped
        @test contains(result.text, "write `collect(range)` in the place of a range")
    end
end

print_dotted(value) = Compiler.print_definitions(read_text("function f(a, b)\n return $value\nend\n"))

@testset "a call with a dot keeps its form in the print" begin
    for value in ("f.(a)", "a .+ b", ".-a", "(a .+ b) .* 2", "f.(a .+ 1; key = b)", "a.f.(b)", "(x -> x + 1).(a)", ".!(a .== b)", "a .=> b", "f.(a)[1]", "[f.(a); b]", "2 .^ a", "a .- (b .- 1)", "f.()")
        @test print_dotted(value) == "function f(a, b)\n    return $value\nend\n"
    end
    long = "combine_the_first_values.(a, b) .+ combine_the_second_values.(a, b) .+ combine_the_third_values.(a, b) .+ combine_the_fourth_values.(a, b) .+ combine_the_fifth_values.(a, b)"
    printed = print_dotted(long)
    @test all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
    @test print_dotted(match(r"return ((?s:.*))\nend", printed)[1]) == printed
end
