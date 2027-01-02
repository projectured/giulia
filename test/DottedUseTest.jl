# The calls with a dot in each place of a program, their order, own types, ranges and the writes into a list that exists, beside stock Julia. `DottedCallTest.jl` has the random calls.

load_helpers("CallComparison", "InstanceUse", "DottedCalls")

# The places of a call with a dot in a program, the order of the calls, own types and the ranges.
const DOTTED_USES = """
    struct Point
        x::Int
        y::Int
    end
    Base.broadcastable(point::Point) = Ref(point)
    Base.:+(first::Point, second::Point) = Point(first.x + second.x, first.y + second.y)
    struct Row
        items::Vector{Int}
    end
    Base.broadcastable(row::Row) = row.items
    Base.:*(first::Row, second::Row) = Row([100, 100])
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
        append!(parts, [describe([1, nothing] .== nothing), describe(in.([1, 5], Ref([1, 2]))), describe(isa.([1, 2], Int)), describe(typeof.((1, 2.5, text))), describe(Float64.([1, 2])), describe(round.(Int, [1.4, 2.6])), describe(occursin.(r"[xc]", texts))])
        return join_texts(parts, "; ")
    end
    function run_places(text::String)
        rows = [[1, 2], [3, 4]]
        parts = [describe(sum.(rows)), describe(map(row -> row .+ 1, rows)), describe([row .* 2 for row in rows]), describe(length.(rows) .+ first.(rows)), describe((a -> a .^ 2)([1, 2])), describe([[1] .+ 1; [2] .* 2]), describe(Vector{Int}.(rows)), describe(Vector{Float64}.(rows)), describe(Vector{Any}.(rows)), describe(length.(Vector{Int}.(undef, [1, 2]))), describe(size.(Matrix{Int}.(undef, [1, 2], 3)))]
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
    # An element that is a list itself gets the values, and flags select places in a list and in a matrix.
    function run_elements(text::String)
        lists = [collect(1:length(text)), [3]]
        lists[1] .= 2
        lists[end] .+= 5
        parts = [describe(lists[1]), describe(lists[2])]
        table = Dict("a" => [1, 2])
        table["a"] .= length(text)
        push!(parts, describe(table["a"]))
        mixed = Any[[1.5, 2.5], 3]
        mixed[1] .= 0
        push!(parts, describe(mixed[1]))
        pair = (lists[1], 1)
        pair[1] .*= 3
        push!(parts, describe(lists[1]))
        grid = make_grid(2, 3)
        grid[:] .= 1:6
        grid[2:3] .= 0
        push!(parts, describe(grid))
        return join_texts(parts, "; ")
    end
    function run_flags(text::String)
        items = [1, 2, 3, 4]
        items[items .> length(text)] .= 9
        parts = [describe(items)]
        items[items .< 3] .+= 10
        push!(parts, describe(items))
        items[items .> 10] .= [7, 8]
        push!(parts, describe(items))
        items[[true, false, false, true]] = [5, 6]
        push!(parts, describe(items))
        items[items .> 90] .= 0
        push!(parts, describe(items))
        grid = make_grid(2, 3)
        grid[grid .> 3] .= 0
        append!(parts, [describe(grid), describe(collect(view(items, items .> 5))), describe(items[hide([true, false, true, false])])])
        # Flags for the rows or for the columns of a matrix.
        table = make_grid(2, 3)
        table[[true, false], 1] .= 7
        table[:, [false, true, true]] .= [1, 2]
        table[table[:, 1] .> 5, [3, 1]] .= 4
        table[[false, true], hide([true, false, true])] .= 8
        push!(parts, describe(table))
        return join_texts(parts, "; ")
    end
    function run_element_errors(text::String)
        items = [1, 2, 3]
        parts = String[]
        for call in (() -> items[1] .= 2, () -> ["a"][1] .= "b", () -> Any[nothing][1] .= 1, () -> items[4] .= 9, () -> [[1], [2]][3] .= 9, () -> [[1, 2]][1] .= [1, 2, 3], () -> items[[true, false]] .= 9,
                     () -> items[items .> 1] .= [7, 8, 9], () -> make_grid(1, 2)[1, 2] .= 5,
                     () -> make_grid(2, 2)[[true], 1] .= 0, () -> make_grid(2, 2)[2, [true, false, true]] .= 0)
            try
                push!(parts, describe(call()))
            catch exception
                push!(parts, sprint(showerror, exception))
            end
        end
        push!(parts, describe(items))
        return join_texts(parts, "; ")
    end
    function read_number(text::String)::Any
        length(text) == 3 && return 2.5
        return text
    end
    # One value is converted before the loop, also when no place gets it. The elements of a list are not.
    function run_empty_writes(text::String)
        items = [1, 2, 3]
        empty = Int[]
        texts = String[]
        mixed = Any[]
        grid = make_grid(2, 2)
        value = read_number(text)
        parts = String[]
        for call in (() -> items[2:1] .= 2.5, () -> items[Int[]] .= 2.5, () -> items[[false, false, false]] .= 2.5, () -> items[items .> 9] .= 2.5, () -> grid[1:2, 2:1] .= 2.5, () -> grid[[false, false], 1] .= 2.5,
                     () -> grid[grid .> 99] .= 2.5, () -> empty .= 2.5, () -> empty .= "a", () -> empty .= nothing, () -> items[2:1] .= "a", () -> items[2:1] .= value, () -> empty .= value, () -> empty .= Ref(2.5),
                     () -> fill!(empty, value), () -> falses(0) .= 2, () -> texts .= 1,
                     () -> items[2:1] .= [2.5], () -> items[2:1] .= [2.5][1:0], () -> items[2:1] .= (2.5,), () -> empty .= half.(5), () -> empty .= 2 .+ 0.5, () -> items[2:1] .= 2.0, () -> mixed .= 2.5,
                     () -> items[2:3] .= 2.5, () -> items[2:3] .= [4.0, 2.5])
            push!(parts, describe_try(() -> collect(call())))
        end
        lists = [Float64[], Float64[]]
        lists .= Ref([1, 2])
        push!(lists[1], 3.0)
        append!(parts, [describe(items), describe(grid), describe(lists[2]), string(lists[1] === lists[2])])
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
    function make_step(size::Int)
        return value -> value + size
    end
    function pick(value; by = nothing)
        return by === nothing ? value : by(value)
    end
    function run_single_values(text::String)
        items = [0, 0]
        parts = [describe((x -> x + 1).(3)), describe(make_step(2).(3)), describe(make_step(1).(make_step(2).(3))), describe(make_step(2).([3, 4])), describe(pick.(3; by = make_step(2))), describe(hide(make_step(2)).(3))]
        others = [describe(items .= make_step(2).(3)), describe(make_step(2).(3) .+ [1, 2]), describe_try(() -> hide(text).(==)), describe_try(() -> hide(items).(1, 2)), describe_try(() -> hide(text).())]
        return string(join_texts(parts, "; "), "; ", join_texts(others, "; "))
    end
    function run_signs(text::String)
        items = [7, 8, -9]
        count = length(text)
        parts = [describe(items .÷ 2), describe(items .% [2, 3, 4]), describe(20 .÷ (3, 4)), describe(make_grid(2, 2) .÷ 3), describe([2.5, -7.5] .% 2), describe_try(() -> items.÷count), describe_try(() -> items.%count), describe(.~items), describe(items .& .~2), describe((~).(count))]
        others = [describe(items .|> twice), describe([[1, 2], [3]] .|> length), describe(5 .|> [twice, half]), describe(([twice] .∘ [half])[1](9)), describe(items .÷= 2), describe(items .%= 3)]
        return string(join_texts(parts, "; "), "; ", join_texts(others, "; "))
    end
    function run_operators_with_other_counts(text::String)
        grid = make_grid(2, 2)
        parts = [describe((+).([1, 2], [3, 4], 5)), describe((*).(grid, grid, 2)), describe((*).(2, [3, 4], [5, 6], 7)), describe((+).(1:2, 1, 1)), describe((+).(1, 2, 3)), describe((*).(["a", "b"], text, "d"))]
        others = [describe(map(is_same -> is_same(2), (==).([1, 2]))), describe((==).(3)(3)), describe(map(length, (:).([1, 2], 4))), describe((*).(Row([1, 2]), Row([3, 4]), 2)), describe((+).([1, 2], [3, 4] .* 2, 5) .+ 1), describe(grid .= (+).(grid, [1, 2], 3)), describe((|).([1, 2], [4, 8], 16)), describe((&).([7, 6], 3, [5, 2])), describe((&).([7, 6]))]
        return string(join_texts(parts, "; "), "; ", join_texts(others, "; "))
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
    calls = [name => text for name in ("run_order", "run_points", "run_texts", "run_places", "run_ranges", "run_single_values", "run_signs", "run_operators_with_other_counts", "run_errors", "run_writes", "run_shared", "run_elements", "run_flags", "run_element_errors", "run_empty_writes", "run_unfinished_write") for text in ("abc", "xbyz")]
    for is_direct in (false, true)
        program = compile_program(DOTTED_LIBRARY * DOTTED_PROGRAM * DOTTED_USES; is_direct, starts = RUN_FUNCTIONS)
        @test find_differences(program, DOTTED_PROGRAM * DOTTED_USES, calls) == []
        free_program!(program.questions)
    end
end

@testset "a call with a dot and no list needs no library, and a wrong called value is an error" begin
    head = "struct State\n    position::Int\nend\nfunction make_state()\n    return State(1)\nend\n"
    for (call, type) in ("make_state().( == )" => "State", "make_state().(+, 1)" => "State", "make_state().()" => "State", "\"a\".(==)" => "String", "[1, 2].(1)" => "Vector{Int}")
        @test [message for (_, _, message) in find_errors(ask_about("$(head)function f()\n    return $call\nend\n"))] == ["a call needs a function, this value gives $type"]
    end
    @test find_errors(ask_about("$(head)function f()\n    return (x -> x + 1).(3)\nend\n")) == []
    # The name of a function or of a type stays in the call, and one without a meaning does too.
    for (call, message) in ("absent .- 1" => "there is no variable or constant absent", "(absent .- +position) .* 2" => "there is no variable or constant absent",
                            "make_state .+ 1" => "there is no method +(typeof(make_state), Int)", "position .+ make_state" => "there is no method +(Int, typeof(make_state))")
        @test [message for (_, _, message) in find_errors(ask_about("$DOTTED_LIBRARY\n$(head)function f(position::Int)\n    return $call\nend\n"))] == [message]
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
