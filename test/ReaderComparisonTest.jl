# Compares the new reader with the parser of Julia.

load_helpers("LanguageComparison", "LanguageText")

@testset "the reader agrees with the parser of Julia" begin
    definitions = read_compiler_definitions()
    @test length(definitions) > 400
    @test compare_readers(definitions) == (; accepted = length(definitions), rejected = 0, stricter = 0, different = 0)
    result = compare_readers(replace(text, "|" => piece) for text in PLACES, piece in PIECES)
    @test result.different == 0
    @test result.accepted > 400
    @test result.rejected > 3000
    result = compare_random_texts(MersenneTwister(11), 1000)
    @test result.different == 0
    @test result.accepted > 500
    @test result.rejected > 2000
end
