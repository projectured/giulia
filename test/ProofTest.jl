# The proof that a kept answer is correct. After each random edit, three systems give the outcome of each test: the
# server, which keeps code and results; a server with an empty store; and stock Julia. The compiler keeps answers too, and each of them is
# compared with a new one.

load_helpers("QuestionComparison", "StoreUse", "SystemComparison")

@testset "random edits give the outcomes of an empty store and of Julia" begin
    counts = with_store(store -> compare_three_systems(MersenneTwister(419), 27; known_store = store))
    @test counts[:different] == counts[:crashed] == 0
    # The edits must cover each case. With another generator, another seed can be necessary.
    @test all(name -> counts[name] > 0, (:no_end, :blocked, :merges, :late, :restarts, :renames, :moves))
    @test all(name -> counts[name] > 20, (:passed, :failed, :kept, :ran, :compiled, :changed))
end

# A small round. The comparison `questions` of `run-comparisons.jl` does the large rounds, with new seeds.
@testset "a kept answer of the compiler is the one of a new computation" begin
    counts = compare_questions(MersenneTwister(11), 50)
    @test counts.different == 0
    # The edits make and break cycles of calls, and they give the two facts each value, also a yes and a no that come from a declaration.
    @test counts.cycle_edits >= 10 && counts.in_cycles >= 100
    @test counts.changes >= 10 && counts.effects >= 30 && counts.unknown >= 30 && counts.functions >= counts.unknown + 500
    @test counts.declared_yes >= 8 && counts.declared_no >= 5
    # The fact "reads only" has the fields that a function can change, and a yes and a no that come from `reads_only` and from `writes`.
    @test counts.field_changes >= 10 && counts.declared_reads >= 5 && counts.declared_writes >= 5
    # The fact "the same result each time" has a no without an effect outside of the program, and a yes that comes from `same_result`.
    @test counts.other_results >= counts.effects + 10 && counts.declared_same >= 2 && counts.unordered == 0
    # The fact "ends" has a yes, an unknown, and a yes that comes from the measures of a cycle of calls or from the measure of a loop.
    @test counts.ended >= 20 && counts.not_ended >= 20 && counts.declared_ends >= counts.loop_ends + 10 && counts.loop_ends >= 5
    # The fact "throws nothing" has a yes, and a yes and a no that come from `throws_nothing` and from `throws`.
    @test counts.throw_nothing >= 100 && counts.declared_nothing >= 10 && counts.declared_throws >= 10
end
