# The seed: the compiler that a clone makes from a seed compiles itself to the same bytes, and only the program of a server gives a seed.

load_helpers("CloneUse")

@testset "the seed" begin
    @testset "a clone starts from a seed, and its compiler compiles itself to the same bytes" begin
        mktempdir() do folder
            build_seed = joinpath(dirname(get_server_program()), "seed")
            clone = joinpath(folder, "clone")
            make_clone(clone, build_seed)
            second_seed = joinpath(folder, "second-seed")
            fault = with_clone_server(clone) do store, round
                # The seed of the build has another maker, so the new compiler compiled the server again, and got the same code.
                @test round == 2
                @test isfile(joinpath(store, "server", "source"))
                @test send_command(store, "branch", "x", "main") == (0, "{\"branch\": \"x\", \"program\": 1}\n")
                code, answer = send_command(store, "write-seed", "server", second_seed)
                @test code == 0
                @test contains(answer, "\"functions\": ")
                @test read_seed_files(second_seed) == read_seed_files(joinpath(store, "server"))
                again = joinpath(folder, "again")
                @test first(send_command(store, "write-seed", "server", again)) == 0
                @test read_seed_files(again) == read_seed_files(second_seed)
            end
            @test fault == ""
            # The store has its own server now, so a new start compiles nothing.
            @test with_clone_server((store, round) -> (@test round == 1), clone) == ""

            # A clone with this seed makes the code one time, and it is the seed.
            second_clone = joinpath(folder, "second-clone")
            make_clone(second_clone, second_seed)
            fault = with_clone_server(second_clone) do store, round
                @test round == 2
                @test read_seed_files(joinpath(store, "server")) == read_seed_files(second_seed)
            end
            @test fault == ""
        end
    end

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
