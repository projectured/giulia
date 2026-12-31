# What the matches of a pattern, a matrix and a range of `Float64` say about their items before a loop. Stock Julia answers the same questions.

load_helpers("CollectionSizes")

@testset "a match, a matrix and a range of `Float64` say about their items what they say in stock Julia" begin
    @test compare_collections(PROGRAMS[2]) == []
    GC.gc()
    @test compare_collections(PROGRAMS[3]) == []
end
