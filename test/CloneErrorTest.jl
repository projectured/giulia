# A clone whose server has an error does not start, and the error names the function.

load_helpers("CloneUse")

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
