# Random reads, writes and views of matrices, with random sizes, places and items. Each one gives in Giulia what it gives in stock Julia.

using Random: Xoshiro

load_helpers("LanguageRun", "LanguageText", "MatrixPrograms", "MatrixComparison")

@testset "random indices, writes and views give what those of stock Julia give" begin
    @test compare_random_matrices(Xoshiro(1), 2000).different == 0
end
