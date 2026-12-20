# The start of a clone of this commit: with the seed in git, and with an error in the source of its server.

load_helpers("CloneUse")

@testset "the start of a clone" begin
    # The seed in git can be older than the source. It only must compile it. A change that needs a new seed fails here.
    @testset "the seed in git starts a clone of this commit" begin
        mktempdir() do folder
            clone = joinpath(folder, "clone")
            make_clone(clone, joinpath(ROOT_FOLDER, "seed"))
            fault = with_clone_server(clone) do store, round
                @test round <= 3
                @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
            end
            @test fault == ""
        end
    end

    @testset "a clone whose server has an error does not start" begin
        mktempdir() do folder
            clone = joinpath(folder, "clone")
            make_clone(clone, joinpath(dirname(get_server_program()), "seed"))
            usage = joinpath(clone, "server", "Usage.gl")
            write(usage, read(usage, String) * "\nfunction count_usage_lines()\n    return undefined_count + 1\nend\n")
            fault = with_clone_server((store, round) -> nothing, clone)
            @test contains(fault, "the program has errors")
            @test contains(fault, "count_usage_lines()")
            @test !isfile(joinpath(clone, "store", "server", "table"))
        end
    end
end
