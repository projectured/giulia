# Compares the small forms with stock Julia: a loop with a step, `end` in an index, an array with the type of its elements, a new array with a
# number of elements, and a text or a character with letters by their numbers. Also the abstract types above the types of the language.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const SMALL_FORM_PROGRAM = read(joinpath(@__DIR__, "SmallFormProgram.gl"), String)
const SMALL_FORM_CALLS = [String(m[1]) => argument for m in eachmatch(r"^function (run_\w+)\(text::String\)$"m, SMALL_FORM_PROGRAM) for argument in ("", "hello", "a", "café")]

@testset "the small forms do the same as in stock Julia" begin
    for copy_limit in (Compiler.COPY_LIMIT, 0)
        @test find_differences(SMALL_FORM_PROGRAM, SMALL_FORM_CALLS; copy_limit) == []
    end
end

@testset "a search for free memory at each new value keeps an array with elements that have no value" begin
    program = compile_program(SMALL_FORM_PROGRAM)
    get_ends(results) = [(result.outcome, result.text) for result in results]
    each_value = withenv(() -> run_calls(program, SMALL_FORM_CALLS), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1")
    @test get_ends(each_value) == get_ends(run_calls(program, SMALL_FORM_CALLS))
end

# The bytes of the arrays that end get the value 255, and each new array must have only zeros. In stock Julia, its bits can be any.
const USED_MEMORY_PROGRAM = """
    function add_and_fill(count::Int)
        bytes = Vector{UInt8}(undef, count)
        sum = 0
        for index in 1:count
            sum = sum + Int(bytes[index])
            bytes[index] = UInt8(255)
        end
        return sum
    end
    function add_new_arrays(text::String)
        sum = 0
        for round in 1:8
            for count in [0, 1, 8, 100, 1056, 4096, 65536, 200000]
                sum = sum + add_and_fill(count)
            end
        end
        return "\$sum"
    end
    """

@testset "a new array of numbers has only zeros, also in memory that a search made free" begin
    program = compile_program(USED_MEMORY_PROGRAM)
    # Each value brings a search, which fills a free page with a pattern; the searches of the tests; and a process whose memory has room for one round.
    for settings in (("GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1"), (),
                     ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => nothing))
        (result,) = withenv(() -> run_calls(program, ["add_new_arrays" => ""]; memory_limit = 2^20), settings...)
        @test (result.outcome, result.text) == (Giulia.passed, "0")
    end
end

@testset "a text and a character with any letters" begin
    random = MersenneTwister(5)
    texts = [make_random_literal(random) for _ in 1:1500]
    # A text in quotes, and one that is deeper in its line, or in the middle of a statement.
    definitions = [replace(rand(random, ("function f()\n    return |\nend", "function f(a::Int)\n    if a == 1\n        g(|, a)\n    end\n    return a\nend", "const A = |")), "|" => text)
                   for text in texts]
    readers = compare_readers(definitions)
    @test readers.different == 0
    @test readers.accepted > 700
    printed = compare_printed(definitions)
    @test printed.different == 0
    @test printed.accepted == readers.accepted
    # The bytes in the program that runs.
    accepted = first(filter(text -> !startswith(text, '\'') && isempty(find_messages("const A = $text")), texts), 300)
    program = join("function run_text_$index(text::String)\n    return $text\nend\n" for (index, text) in enumerate(accepted))
    @test find_differences(program, ["run_text_$index" => "" for index in eachindex(accepted)]) == []
end
