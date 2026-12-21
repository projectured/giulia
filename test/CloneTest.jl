# The start of a clone of this commit with the seed in git, and of a second clone with the seed that the first one writes. The second clone
# compiles itself to the same bytes, `write-seed` writes the code of its store, and a new start of a store with its own server compiles nothing.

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
                code, answer = send_command(store, "write-seed", "server", written_seed)
                @test code == 0
                @test contains(answer, "\"functions\": ")
            end
            @test fault == ""

            @testset "a clone with the seed that the first one writes makes the code one time, and it is the seed" begin
                second_clone = joinpath(folder, "second-clone")
                make_clone(second_clone, written_seed)
                fault = with_clone_server(second_clone) do store, round
                    @test round == 2
                    @test isfile(joinpath(store, "server", "source"))
                    @test read_seed_files(joinpath(store, "server")) == read_seed_files(written_seed)
                    again = joinpath(folder, "again")
                    @test first(send_command(store, "write-seed", "server", again)) == 0
                    @test read_seed_files(again) == read_seed_files(written_seed)
                end
                @test fault == ""
                # The store has its own server now, so a new start compiles nothing.
                @test with_clone_server((store, round) -> (@test round == 1), second_clone) == ""
            end
        end
    end
end
