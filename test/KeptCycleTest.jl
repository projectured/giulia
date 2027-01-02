# After each random edit that makes or breaks a cycle of calls, each answer that the compiler keeps is the one of a new computation. `KeptAnswerTest.jl` has the facts about the functions.

load_helpers("QuestionComparison")

# Three small rounds, with other seeds than those of the other two files. Most edits change a function of the ring, because one of the other edits seldom reaches a cycle.
@testset "a kept answer about a cycle of calls is the one of a new computation" begin
    # The seeds are the first three from 7701, in the order of their numbers, whose counts together are at least 1.4 times each limit.
    counts = map(+, (compare_questions(MersenneTwister(seed), 9; largest_memory = 3 * 2^28, ring_chance = 0.7) for seed in (7701, 7703, 7708))...)
    @test counts.different == 0
    @test counts.cycle_edits >= 10 && counts.in_cycles >= 100
    @test counts.functions >= counts.unknown + 500
end
