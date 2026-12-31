# What the lines of a stream, a channel and the variables of the process say about their items before a loop. Stock Julia answers the same questions.

load_helpers("CollectionSizes")

@testset "a stream, a channel and the variables of the process say about their items what they say in stock Julia" begin
    @test compare_collections(PROGRAMS[4]) == []
end
