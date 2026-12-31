# Compares the new reader with the parser of Julia for random texts, and the slots of random methods with the types of Julia. `ReaderComparisonTest.jl` has the texts that a person wrote.

load_helpers("LanguageComparison", "SlotComparison")

@testset "the reader agrees with the parser of Julia for random texts" begin
    # A small round. The kind `reader` of `comparison/compare.jl` does the large rounds, with new seeds.
    result = compare_random_texts(MersenneTwister(11), 200)
    @test result.different == 0
    @test result.accepted > 100
    @test result.rejected > 400
end

@testset "two methods with type parameters have one slot when their types are equal in Julia" begin
    result = compare_slots(MersenneTwister(11), 1500)
    @test result.joined == 0
    # One type with two slots: a type parameter that is one exact type, with a limit such as `Vector{S}`.
    @test result.split < 10
    @test result.same > 1000
end
