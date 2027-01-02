# After each random edit of a program and of the compiler itself, each answer that the compiler keeps is the one of a new computation. This file has the facts about the effects and
# the values of a function. `KeptCycleTest.jl` has the cycles of calls, and `KeptBoundTest.jl` has the ends of a run, the sets and the code.

load_helpers("QuestionComparison")

# Three small rounds. The comparison `questions` of `run-comparisons.jl` does the large rounds, with new seeds.
@testset "a kept answer of the compiler is the one of a new computation" begin
    # One round has few of some cases, so the counts of all rounds together say that each case is there. The kept answers of a longer round need too much memory.
    # The seeds are the first three from 7601, in the order of their numbers, whose counts together are at least 1.4 times each limit. A change of the random programs can need other ones.
    counts = map(+, (compare_questions(MersenneTwister(seed), 9; largest_memory = 3 * 2^28) for seed in (7604, 7607, 7615))...)
    @test counts.different == 0
    # The edits give the two facts each value, also a yes and a no that come from a declaration.
    @test counts.changes >= 10 && counts.effects >= 30 && counts.unknown >= 30 && counts.functions >= counts.unknown + 500
    @test counts.declared_yes >= 8 && counts.declared_no >= 5
    # Some functions print and have no other effect outside of the program.
    @test counts.prints >= 10
    # The fact "reads only" has the fields that a function can change, and a yes and a no that come from `!writes` and from `writes`.
    @test counts.field_changes >= 10 && counts.declared_reads >= 5 && counts.declared_writes >= 5
    # The fact "the same result each time" has a no without an effect outside of the program, and a yes that comes from `same_result`.
    @test counts.other_results >= counts.effects + 10 && counts.declared_same >= 2 && counts.unordered == 0
    # The fact "throws nothing" has a yes, and a yes and a no that come from `!throws` and from `throws`.
    @test counts.throw_nothing >= 100 && counts.declared_nothing >= 10 && counts.declared_throws >= 10
    # The fact "makes nothing" has a yes, a no, and a yes that comes from `!makes`. The fact "keeps nothing" has a yes and a no.
    @test counts.make_nothing >= 100 && counts.make_values >= 30 && counts.declared_makes >= 10
    @test counts.keep_nothing >= 100 && counts.keep_objects >= 20
end
