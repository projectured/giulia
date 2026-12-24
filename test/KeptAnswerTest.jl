# After each random edit of a program and of the compiler itself, each answer that the compiler keeps is the one of a new computation.

load_helpers("QuestionComparison")

# Eight small rounds. The comparison `questions` of `run-comparisons.jl` does the large rounds, with new seeds.
@testset "a kept answer of the compiler is the one of a new computation" begin
    # One round has few of some cases, so the counts of all rounds together say that each case is there. The kept answers of a longer round need too much memory.
    counts = map(+, (compare_questions(MersenneTwister(seed), 9; largest_memory = 3 * 2^28) for seed in 7509:7516)...)
    @test counts.different == 0
    # The edits make and break cycles of calls, and they give the two facts each value, also a yes and a no that come from a declaration.
    @test counts.cycle_edits >= 10 && counts.in_cycles >= 100
    @test counts.changes >= 10 && counts.effects >= 30 && counts.unknown >= 30 && counts.functions >= counts.unknown + 500
    @test counts.declared_yes >= 8 && counts.declared_no >= 5
    # Some functions print and have no other effect outside of the program.
    @test counts.prints >= 10
    # The fact "reads only" has the fields that a function can change, and a yes and a no that come from `reads_only` and from `writes`.
    @test counts.field_changes >= 10 && counts.declared_reads >= 5 && counts.declared_writes >= 5
    # The fact "the same result each time" has a no without an effect outside of the program, and a yes that comes from `same_result`.
    @test counts.other_results >= counts.effects + 10 && counts.declared_same >= 2 && counts.unordered == 0
    # The fact "ends" has a yes, an unknown, and a yes that comes from the measures of a cycle of calls or from the measure of a loop.
    @test counts.ended >= 20 && counts.not_ended >= 20 && counts.declared_ends >= counts.loop_ends + 10 && counts.loop_ends >= 5
    # The fact "throws nothing" has a yes, and a yes and a no that come from `throws_nothing` and from `throws`.
    @test counts.throw_nothing >= 100 && counts.declared_nothing >= 10 && counts.declared_throws >= 10
    # The fact "makes nothing" has a yes, a no, and a yes that comes from `makes_nothing`. The fact "keeps nothing" has a yes and a no.
    @test counts.make_nothing >= 100 && counts.make_values >= 30 && counts.declared_makes >= 10
    @test counts.keep_nothing >= 100 && counts.keep_objects >= 20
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
