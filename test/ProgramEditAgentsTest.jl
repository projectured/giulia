# A small round of the random comparison `own-edits`: a program edits itself while other agents edit the same branch, and no edit goes away.

load_helpers("ProgramEditUse")

@testset "a program edits itself beside other agents" begin
    mktempdir() do folder
        store, path = joinpath(folder, "store"), joinpath(folder, "editor")
        build_from_prepared_store(store, path)
        @testset "no edit of another agent goes away" begin
            counts = compare_agents(MersenneTwister(1), 15, path, store; base = SERVER_BRANCH)
            @test counts["lost"] == 0 && counts["agent"] >= 15 && counts["program"] >= 15
        end
    end
end
