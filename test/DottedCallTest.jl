# The calls with a dot, such as `f.(items)` and `a .+ b`. The compiler puts one loop around all calls with a dot that stand in each other (`compiler/DottedCall.gl`), and the library gives the elements and
# the shape of the result (`library/dotted.gl`). Each result is compared with the one of stock Julia: its type, its items and their types.

using Random: MersenneTwister
load_helpers("CallComparison", "InstanceRequest", "InstanceUse", "DottedCalls")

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
    compiled = compile_program(DOTTED_LIBRARY * program; starts = RUN_FUNCTIONS)
    found = find_differences(compiled, program, ["run_$index" => "ab" for index in eachindex(calls)]; time_limit = 60.0)
    free_program!(compiled.questions)
    return [(calls[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found]
end

# The calls that end a request. The request keeps the value of its last statement, and a call with a dot is a row of steps with values of their own: some have the layout of the result, and some another one.
const DOTTED_REQUESTS = ["UInt8.((1, 2))", "UInt8.([1, 2])", "(1, 2) .+ 1", "string.((1, 2))", "twice.([1.5, 2.5])", ".-[1, 2]", "twice.(3)", "UInt8.((1, 300))", ".~2(3)", "2 .+ .~2(3)^2", ".-2(3)", "abs.((-1, 2))", "sqrt.((4.0, -1.0))", "abs.((-1, 2)) .+ 1",
                         "root = sqrt.((4.0, -1.0))", "items = [1, 2]\nitems .= items .+ 5", "abs.((-1, 2)) .+ (1, 2, 3)", "items",
                         # The other forms whose value the compiler makes with hidden steps.
                         "fetch(@async string(\$(1 + 1)))", "count = 3\nfetch(@async string(\$count, count))", "NTuple{2,UInt8}([1, 2, 3])", "NTuple{2,UInt8}([1, 300])",
                         # The operators whose sign is a letter.
                         "[0x01, 0x00] .⊻ 0x36", "[7, 8] .÷ 2", "[1, 2] .⊼ 3", "[1, 2] .⊽ [4, 8]", "Int.([1.0, 2.0] .≈ 1.0)", "Int.([1, 2] .∈ Ref([2, 3]))", "bytes = [1, 2]\nbytes .⊻= 3", "5 ⊻ 3 + 1", "5 ⊼ 3", "5 ⊽ 3", "1.0 ≈ 1.5", "2 ∈ [1, 2]", "2 ∉ [1, 2]",
                         "Int.([1, 4] .∉ Ref([1, 2]))", "Int.([1.0, NaN] .≈ [1.0, NaN])", "1 ∈ [1, 2] == true", "3 ∉ [1, 2] == true", "1 ≈ 1.0 < 2", "reduce(⊻, [1, 2, 4])", "filter(∈([1, 2]), [2, 3])", "filter(∉([1, 2]), [2, 3])"]

"The requests whose value is another one in stock Julia, with both. A request whose last step throws leaves no value of an earlier step behind, and no variable."
function find_request_differences()
    compiled = compile_program(DOTTED_LIBRARY * DOTTED_PROGRAM; starts = RUN_FUNCTIONS)
    program_module = define_in_julia(DOTTED_PROGRAM)
    instance = start_instance(compiled)
    found = []
    for request in DOTTED_REQUESTS
        expected = try
            (Giulia.passed, repr(Core.eval(program_module, Meta.parseall(request))))
        catch exception
            (Giulia.stopped, String[])
        end
        answer = evaluate!(instance, request)
        result = answer isa InstanceAnswer ? (answer.outcome, answer.outcome == Giulia.stopped ? answer.changed : answer.text) : answer
        result == expected || push!(found, (request, expected, result))
    end
    stop_instance(instance)
    free_program!(compiled.questions)
    return found
end

@testset "a call with a dot of values with known types is that of stock Julia" begin
    @test find_dotted_differences(MersenneTwister(1); is_open = false) == []
    @test find_request_differences() == []
end

@testset "a call with a dot of values whose types only the run knows is that of stock Julia" begin
    @test find_dotted_differences(MersenneTwister(2); is_open = true) == []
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
