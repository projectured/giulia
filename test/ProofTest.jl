# The proof that a kept answer is correct. After each random edit, three systems give the outcome of each test: the
# server, which keeps code and results; a server with an empty store; and stock Julia.

load_helpers("StoreUse", "SystemComparison")

@testset "random edits give the outcomes of an empty store and of Julia" begin
    counts = with_store(store -> compare_three_systems(MersenneTwister(3124), 27; known_store = store))
    @test counts[:different] == counts[:crashed] == 0
    # The edits must cover each case. With another generator, another seed can be necessary.
    @test all(name -> counts[name] > 0, (:no_end, :blocked, :merges, :late, :restarts, :renames, :moves))
    @test all(name -> counts[name] > 20, (:passed, :failed, :kept, :ran, :compiled, :changed))
end
