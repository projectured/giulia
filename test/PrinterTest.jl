# The printer writes a definition as a text. The reader makes the same tree and the same notes of this text, the printer then writes the same bytes, and Julia
# reads the same program. The form of each definition is in the tests of `PrinterTest.gl`.

load_helpers("LanguageComparison", "LanguageText")

@testset "the printed texts of the compiler, of the language, and of random programs" begin
    sources = [read(joinpath(CompilerInJulia.FOLDER, file * ".gl"), String) for file in CompilerInJulia.FILES]
    @test compare_printed([CLOSURE_PROGRAM; TUPLE_PROGRAM; NAMED_TUPLE_PROGRAM; TYPE_PARAMETER_PROGRAM; LANGUAGE_PROGRAM; sources]) == (; accepted = length(sources) + 5, different = 0)
    result = compare_printed(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 1000
    # A small round. The comparison `printer` of `run-comparisons.jl` does the large rounds, with new seeds. The texts come from the source of the
    # compiler, so each change of it gives other ones: ten seeds gave 79 to 116 accepted texts.
    result = compare_random_prints(MersenneTwister(21), 16)
    @test result.different == 0
    @test result.accepted > 50
end
