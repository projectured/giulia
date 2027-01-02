# A small round of the random comparison `own-edits`: the edits of a program give the versions of `giulia set`.

load_helpers("ProgramEditUse")

@testset "random edits of a program" begin
    mktempdir() do folder
        first_store, path = joinpath(folder, "first"), joinpath(folder, "editor")
        stores = [joinpath(folder, name) for name in ("store", "same", "other")]
        # The program edits the store of its build.
        build_from_prepared_store(stores[1], path)
        copy_store(stores[1], first_store)
        renew_stores() = foreach(store -> (rm(store; recursive = true, force = true); copy_store(first_store, store)), stores)
        renew_stores()

        @testset "each version is that of giulia set" begin
            faults = []
            counts, _ = compare_program_edits(MersenneTwister(1), 40, path, stores; base = SERVER_BRANCH, show_fault = (text...) -> push!(faults, string(text...)))
            @test isempty(faults)
            @test counts["versions"] > 15 && counts["refused"] > 5
            # A program does not know which functions of the compiler made an answer, so each record names the whole compiler.
            numbers = [row[1] for row in run_store_query(stores[1], "SELECT number FROM texts WHERE text = ?", "$WHOLE_COMPILER\n")]
            @test length(numbers) == 1
        end
    end
end
