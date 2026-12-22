# The seed: only the program of a server gives a seed. `CloneTest` starts a clone from the seed in git.

load_helpers("CloneUse")

@testset "the seed" begin
    @testset "only the program of a server gives a seed" begin
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = "function wrap(position::Int)\n    return position\nend\n")) == 0
                code, answer = send("write-seed", "main", joinpath(folder, "seed"))
                @test code == 1
                @test contains(answer, "make_state")
                @test !isdir(joinpath(folder, "seed"))
            end
        end
    end
end
