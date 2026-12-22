# Compares the new reader with the parser of Julia.

load_helpers("LanguageComparison", "LanguageText")

@testset "the reader agrees with the parser of Julia" begin
    definitions = read_compiler_definitions()
    @test length(definitions) > 400
    @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    closures = String.(split(CLOSURE_PROGRAM, "\n\n"))
    @test compare_readers(closures) == (; accepted = length(closures), rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["function wrap end", "function wrap # a comment\nend", "function wrap\n\nend"]) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["function wrap; end", "function end", "function wrap return 1 end"]).different == 0
    # Julia takes `return 1 else` in one line, and no `break else`.
    jumps = ["function f(a::Bool)\n while a\n  if a\n   $jump else a = a\n  end\n end\nend" for jump in ("break", "continue", "break;", "return", "a = a", "break\n")]
    @test [compare_readers([text]).accepted for text in jumps] == [0, 0, 1, 1, 1, 1]
    # A number directly before `true` is a product, and not a condition with a statement after it.
    @test compare_readers(["function f(a::Int)\n if a == $value || f(a)\n end\nend" for value in ("0true", "0 true", "0;true")]) == (; accepted = 2, rejected = 0, stricter = 1, different = 0)
    result = compare_readers(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 400
    @test result.rejected > 3000
    result = compare_random_texts(MersenneTwister(11), 1000)
    @test result.different == 0
    @test result.accepted > 500
    @test result.rejected > 2000
end
