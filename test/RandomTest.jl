# The random numbers, compared with stock Julia for the same seed: the floats, the ranges, the elements, the numbers of a type, the arrays, and the numbers of each task.

load_helpers("Example", "LanguageRun", "LanguageText", "ServerUse")

const RANDOM_TEXT = TEXT_FUNCTIONS * """
    struct Point
        x::Int
        name::String
    end
    struct Drawn
        texts::Vector{String}
    end

    # The bits of a float say more than its text.
    function add_float!(drawn::Drawn, value::Float64)
        push!(drawn.texts, make_number_text(reinterpret(Int, value)))
    end
    function add_number!(drawn::Drawn, value::Int)
        push!(drawn.texts, make_number_text(value))
    end
    function join_drawn(drawn::Drawn)
        parts = String[]
        for text in drawn.texts
            push!(parts, text)
            push!(parts, ",")
        end
        return combine_texts(parts)
    end

    function draw_floats(text::String)
        seed = parse(Int, text)
        Random.seed!(seed)
        drawn = Drawn(String[])
        for index in 1:5
            add_float!(drawn, rand())
        end
        for count in 0:20
            for value in rand(count)
                add_float!(drawn, value)
            end
        end
        add_float!(drawn, rand())
        return join_drawn(drawn)
    end

    function draw_ranges(text::String)
        seed = parse(Int, text)
        Random.seed!(seed)
        drawn = Drawn(String[])
        for last in 1:12
            add_number!(drawn, rand(1:last))
            add_number!(drawn, rand(-last:last))
            for value in rand(seed:seed, 2)
                add_number!(drawn, value)
            end
            for value in rand(last:1000000007, 3)
                add_number!(drawn, value)
            end
        end
        add_number!(drawn, rand(-9223372036854775807 - 1:9223372036854775807))
        add_number!(drawn, rand(0:9223372036854775807))
        add_number!(drawn, rand(-4611686018427387904:4611686018427387905))
        add_float!(drawn, rand())
        return join_drawn(drawn)
    end

    function add_drawn!(drawn::Drawn, ::Type{T}, last::Int) where {T}
        for index in 1:last
            value = rand(T)
            push!(drawn.texts, string(typeof(value), " ", value))
        end
    end
    function draw_types(text::String)
        Random.seed!(parse(Int, text))
        drawn = Drawn(String[])
        for index in 1:3
            push!(drawn.texts, string(rand(UInt32), " ", rand(Bool), " ", rand(Int8), " ", rand(Float32), " ", rand(Int), " ", rand(Float64)))
        end
        add_drawn!(drawn, Bool, 9)
        add_drawn!(drawn, Int8, 5)
        add_drawn!(drawn, UInt8, 5)
        add_drawn!(drawn, Int16, 5)
        add_drawn!(drawn, UInt16, 5)
        add_drawn!(drawn, Int32, 5)
        add_drawn!(drawn, UInt32, 5)
        add_drawn!(drawn, Int, 5)
        add_drawn!(drawn, UInt64, 5)
        add_drawn!(drawn, Float32, 5)
        add_drawn!(drawn, Float64, 5)
        # A number of a type takes 64 bits of the generator, also a small one.
        add_float!(drawn, rand())
        return join_drawn(drawn)
    end

    function draw_elements(text::String)
        seed = parse(Int, text)
        Random.seed!(seed)
        drawn = Drawn(String[])
        names = ["one", "two", "three"]
        points = [Point(1, "a"), Point(2, "b"), Point(3, "c"), Point(4, "d")]
        lists = [[1, 2], [3], [4, 5, 6]]
        flags = [true, false]
        mixed = Any[1, "text", 2]
        for index in 1:4
            push!(drawn.texts, rand(names))
            point = rand(points)
            push!(drawn.texts, point.name)
            for value in rand(lists)
                add_number!(drawn, value)
            end
            if rand(flags)
                push!(drawn.texts, "yes")
            end
            value = rand(mixed)
            if value isa Int
                add_number!(drawn, value)
            end
        end
        for name in rand(names, 5)
            push!(drawn.texts, name)
        end
        for point in rand(points, 5)
            push!(drawn.texts, point.name)
            add_number!(drawn, point.x)
        end
        for list in rand(lists, 5)
            add_number!(drawn, length(list))
        end
        return join_drawn(drawn)
    end

    # Each task has its own numbers, whatever the order of the tasks is, and a new task does not change those of its maker.
    function draw_in_tasks(text::String)
        seed = parse(Int, text)
        Random.seed!(seed)
        drawn = Drawn(String[])
        add_float!(drawn, rand())
        first = @async begin
            values = rand(3)
            yield()
            inner = @async rand(1:1000)
            return values[1] + rand() + fetch(inner)::Int
        end
        second = @async rand()
        add_float!(drawn, rand())
        add_float!(drawn, fetch(second)::Float64)
        add_float!(drawn, fetch(first)::Float64)
        third = @async begin
            Random.seed!(7)
            return rand()
        end
        add_float!(drawn, fetch(third)::Float64)
        add_float!(drawn, rand())
        return join_drawn(drawn)
    end

    function draw_nothing(text::String)
        kind = parse(Int, text)
        if kind == 1
            return make_number_text(rand(2:1))
        elseif kind == 2
            return rand(String[])
        elseif kind == 3
            return make_number_text(length(rand(2:1, 0)))
        elseif kind == 4
            return make_number_text(length(rand(String[], 3)))
        elseif kind == 5
            return make_number_text(length(rand(-1)))
        elseif kind == 6
            return make_number_text(length(rand(1:6, -1)))
        elseif kind == 7
            return rand(Vector{String}(undef, 2))
        elseif kind == 8
            return make_number_text(length(rand(Vector{Point}(undef, 2), 3)))
        end
        return "no kind"
    end
    """

@testset "random numbers" begin
    seeds = [0, 1, -1, 7, 1234, 2^31, 2^32, -2^32, 2^40 + 3, typemax(Int), typemin(Int)]
    calls = [(name, string(seed)) for name in ("draw_floats", "draw_ranges", "draw_types", "draw_elements", "draw_in_tasks") for seed in seeds]
    append!(calls, [("draw_nothing", string(kind)) for kind in 1:9])
    @test find_differences(RANDOM_TEXT, calls) == []
end

@testset "the errors of a random number" begin
    ask(value) = ask_about("function f(n::Int, text::String, values::Vector{Int})\n $value\n return n\nend")
    find_message(value) = last(only(find_errors(ask(value))))
    for value in ("x = rand(1, 2, 3)", "x = rand(1:2:9)", "x = rand(values, n; count = 1)")
        @test_throws "write `rand()`, `rand(count)`" ask(value)
    end
    @test_throws "write `Random.seed!(number)`" ask("Random.seed!()")
    @test occursin("rand needs an array, ", find_message("x = rand(text)"))
    @test occursin("rand needs an array, ", find_message("x = rand(String)"))
    @test occursin("rand needs an array, ", find_message("x = rand(Bool, 3)"))
    @test occursin("a range of `rand` needs Int", find_message("x = rand(n:2.0)"))
    @test occursin("rand needs an array, ", find_message("x = rand(n, 2)"))
end

@testset "the compiler knows what a random number can do" begin
    find_messages(body) = map(last, find_errors(ask_about("function f(n::Int, values::Vector{Int})\n $body\n return n\nend")))
    changes(name) = "`$name` changes the memory of the run"
    can_differ(name) = "`$name` can give another result each time"
    for (word, body, reason) in (
        ("no_outside_effect", "x = rand()", nothing), ("no_outside_effect", "Random.seed!(n)", nothing), ("ends", "x = rand(values, n)", nothing),
        ("throws_nothing", "x = rand(UInt32)", nothing), ("makes_nothing", "x = rand(UInt32)", nothing), ("reads_only", "x = rand(UInt32)", changes("rand")),
        ("reads_only", "x = rand()", changes("rand")), ("reads_only", "Random.seed!(n)", changes("Random.seed!")), ("same_result", "x = rand(1:6)", can_differ("rand")),
        ("throws_nothing", "x = rand()", nothing), ("throws_nothing", "Random.seed!(n)", nothing), ("throws_nothing", "x = rand(1:n)", "this can throw `ArgumentError`"),
        ("throws_nothing", "x = rand(values)", "this can throw `ArgumentError`"), ("throws_nothing", "x = rand(n)", "this can throw `ArgumentError`"),
        ("makes_nothing", "x = rand()", nothing), ("makes_nothing", "x = rand(values)", nothing), ("makes_nothing", "x = rand(n)", "this makes a value of the type `Vector{Float64}`"),
        ("makes_nothing", "x = rand(1:6, n)", "this makes a value of the type `Vector{Int}`"))
        @test (word, body, find_messages("keeps($word)\n $body")) == (word, body, reason === nothing ? [] : ["`f(Int, Vector{Int})` keeps `$word`, and $reason"])
    end
    @test find_messages("requires(rand() > 0.5)\n") == ["a `requires` keeps `reads_only` of `condition`, and `rand` changes the memory of the run"]
end

@testset "a change of a drawn element changes the array that has it" begin
    program = ask_about("""
        function change_drawn!(others::Vector{Vector{Int}}, lists::Vector{Vector{Int}})
            push!(rand(lists), 1)
            return nothing
        end
        function change_one!(others::Vector{Vector{Int}}, lists::Vector{Vector{Int}})
            push!(rand(lists, 3)[2], 1)
            return nothing
        end
        function change_new!(others::Vector{Vector{Int}})
            push!(rand([[1], [2]]), 1)
            return nothing
        end
        """)
    find_changes(slot) = Compiler.read_fact_changes(get_answer(program, Compiler.ASK_READS_ONLY, slot))
    # The parts of the second argument have this bit.
    second_parts = 1 << 32
    @test find_changes("change_drawn!(Vector{Vector{Int}}, Vector{Vector{Int}})") == second_parts
    @test find_changes("change_one!(Vector{Vector{Int}}, Vector{Vector{Int}})") == second_parts
    @test find_changes("change_new!(Vector{Vector{Int}})") == 0
end

@testset "the report of a test names the call of `rand` that ended the run" begin
    program = """
        function draw_from(values::Vector{String}, last::Int)
            first = length(rand(2))
            if last == 0
                return rand(first:last)
            end
            return ncodeunits(rand(values)) + length(rand(values, first))
        end
        function test_range()
            return draw_from(["one"], 0) > 0
        end
        function test_values()
            return draw_from(String[], 1) > 0
        end
        """
    answers = with_server() do server
        ask_server(server, "set", "main"; input = program)
        [ask_server(server, "explain", "main", test).text for test in ("test_range()", "test_values()")]
    end
    for (answer, call, expression) in zip(answers, ("draw_from([\\\"one\\\"], 0)", "draw_from(String[], 1)"), ("rand(first:last)", "rand(values)"))
        @test contains(answer, "\"exception\": \"ArgumentError\"") && contains(answer, "\"call\": \"$call\", \"expression\": \"$expression\"")
    end
end
