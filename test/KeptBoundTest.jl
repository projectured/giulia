# After each random edit of a program and of the compiler itself, each answer that the compiler keeps is the one of a new computation. This file has the ends of a run, the sets of a function, its code, and
# the depth and the bytes of a call, and `KeptAnswerTest.jl` has the other facts.

load_helpers("QuestionComparison")

# Four small rounds, with other seeds than those of `KeptAnswerTest.jl`.
@testset "a kept answer about the bounds of a run is the one of a new computation" begin
    counts = map(+, (compare_questions(MersenneTwister(seed), 9; largest_memory = 3 * 2^28) for seed in (7511, 7514, 7515, 7516))...)
    @test counts.different == 0
    # The fact "ends" has a yes, an unknown, and a yes that comes from the measures of a cycle of calls or from the measure of a loop.
    @test counts.ended >= 20 && counts.not_ended >= 20 && counts.declared_ends >= counts.loop_ends + 10 && counts.loop_ends >= 5
    # Some functions keep their set and others break it, and the rule says so as the facts do. The code of a function with exact types selects no
    # method and puts no value into a box, and each step that the compiler finds in the function itself is in its code.
    @test counts.kept >= 20 && counts.broken >= 20 && counts.exact >= 100 && counts.open_steps >= 20
    # Some functions have a step that can break the condition of a struct, and the edits also change the condition.
    @test counts.can_break >= 20
    # Some functions have a call that selects its method, and the call has facts of the set of the called function.
    @test counts.selected >= 10
    # The compiler knows the depth of the calls of some functions with a call, also by a declared depth, and not that of others.
    @test counts.known_depths >= 20 && counts.declared_depths >= 5 && counts.unknown_depths >= 20
    # The same for the bytes that a call makes.
    @test counts.known_bytes >= 20 && counts.declared_bytes >= 5 && counts.unknown_bytes >= 20
end
