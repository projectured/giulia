# The start of a clone of this commit with the seed in git, and of a second clone with the seed that the first one writes.

load_helpers("CloneUse")

@testset "the start of a clone" begin
    # The seed in git can be older than the source. It only must compile it. A change that needs a new seed fails here.
    @testset "the seed in git starts a clone of this commit" begin
        mktempdir() do folder
            clone = joinpath(folder, "clone")
            make_clone(clone, joinpath(ROOT_FOLDER, "seed"))
            written_seed = joinpath(folder, "written-seed")
            fault = with_clone_server(clone) do store, round
                @test round <= 3
                @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
                @test first(send_command(store, "write-seed", "server", written_seed)) == 0
            end
            @test fault == ""

            @testset "a clone with the seed that the first one writes makes the code one time, and it is the seed" begin
                second_clone = joinpath(folder, "second-clone")
                make_clone(second_clone, written_seed)
                fault = with_clone_server(second_clone) do store, round
                    @test round == 2
                    @test read_seed_files(joinpath(store, "server")) == read_seed_files(written_seed)
                end
                @test fault == ""
            end
        end
    end
end
