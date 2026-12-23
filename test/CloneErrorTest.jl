# A clone whose server has an error does not start, and the error names the function.

load_helpers("CloneUse")

# The clone has a server of three functions, so the start checks only them. `CloneTest` starts a clone with the whole server.
@testset "a clone whose server has an error does not start" begin
    mktempdir() do folder
        clone = joinpath(folder, "clone")
        make_clone(clone, joinpath(dirname(get_server_program()), "seed"))
        write(joinpath(clone, "server", "groups"), "server/Small.gl\n")
        functions = "function make_state()\n    return 1\nend\n\nfunction advance(state::Int)\n    return state + 1\nend\n"
        write(joinpath(clone, "server", "Small.gl"), "$functions\nfunction count_usage_lines()\n    return undefined_count + 1\nend\n")
        fault = with_clone_server((store, round) -> nothing, clone)
        @test contains(fault, "the program has errors")
        @test contains(fault, "count_usage_lines()")
        @test !isfile(joinpath(clone, "store", "server", "table"))
    end
end
