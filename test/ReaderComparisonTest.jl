# Compares the new reader with the parser of Julia.

load_helpers("LanguageComparison", "LanguageText", "SlotComparison")

@testset "the reader agrees with the parser of Julia" begin
    definitions = read_compiler_definitions()
    @test length(definitions) > 400
    @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    @testset "each form of $name" for (name, program) in ("a closure" => CLOSURE_PROGRAM, "a type parameter" => TYPE_PARAMETER_PROGRAM)
        definitions = split_definitions(program)
        @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    end
    @test compare_readers(["function wrap end", "function wrap # a comment\nend", "function wrap\n\nend"]) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test compare_readers(["function wrap; end", "function end", "function wrap return 1 end"]).different == 0
    # Julia takes `return 1 else` in one line, and no `break else`.
    jumps = ["function f(a::Bool)\n while a\n  if a\n   $jump else a = a\n  end\n end\nend" for jump in ("break", "continue", "break;", "return", "a = a", "break\n")]
    @test [compare_readers([text]).accepted for text in jumps] == [0, 0, 1, 1, 1, 1]
    # An assignment such as `*=` has no `=` after it, so `a *==(b)` is `a * ==(b)`. The language refuses the call of `==` with one value.
    signs = ("+", "-", "*", "/", "\\", "^", "%", "&", "|", "//", "<<", ">>", ">>>", "||", "&&", ":", "\$", "<", ">")
    @test compare_readers(["function f(a::Int, b::Int)\n return a $sign==(b)\nend" for sign in signs]).different == 0
    result = compare_readers(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 400
    @test result.rejected > 3000
    result = compare_random_texts(MersenneTwister(11), 500)
    @test result.different == 0
    @test result.accepted > 250
    @test result.rejected > 1000
end

@testset "two methods with type parameters have one slot when their types are equal in Julia" begin
    result = compare_slots(MersenneTwister(11), 1500)
    @test result.joined == 0
    # One type with two slots: a type parameter that is one exact type, with a limit such as `Vector{S}`.
    @test result.split < 10
    @test result.same > 1000
end
