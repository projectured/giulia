# The seed: only the program of a server gives a seed, and a build keeps each file of it whose bytes stay the same. `CloneTest` starts a clone from
# the seed in git.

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

    @testset "a build keeps a file with the same bytes, and a process that has another one open keeps the old bytes" begin
        mktempdir() do folder
            path = joinpath(realpath(folder), "code")
            Giulia.write_file!(path, UInt8[1, 2])
            open(path) do file
                Giulia.write_file!(path, UInt8[1, 2])
                @test readlink("/proc/self/fd/$(reinterpret(Cint, fd(file)))") == path
                Giulia.write_file!(path, UInt8[3])
                @test read(file) == [1, 2] && read(path) == [3]
            end
        end
    end
end
