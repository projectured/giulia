# Fault 59, on main c15bc21c too. A person stops the first start of a server in a clone with Ctrl-C, or the computer ends it, in its first seconds. Then this store never starts
# again: "the program has no make_state()", "the server can not run: the server of the clone can not be made".
#
# The cause: set_branch_from_files! in server/Seed.gl makes the branch `server` with an empty program in one write, and an edit fills it in a later write. A process that ends
# between the two leaves the empty branch, and make_server_of_clone takes each branch `server` as a complete one. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/FirstStartOfClone.jl

load_helpers("CloneUse", "NewServerUse")

@testset "a server that ends in its first start starts again on the same store" begin
    mktempdir() do folder
        clone = joinpath(folder, "clone")
        program = make_clone(clone, joinpath(ROOT_FOLDER, "seed"))
        store = joinpath(clone, "store")
        for (signal, seconds) in ((Base.SIGINT, 1.0), (Base.SIGKILL, 2.0))
            process = open(pipeline(`$program start $store`; stderr = devnull))
            sleep(seconds)
            kill(process, signal)
            wait(process)
            # A copy of the server can hold the lock of the store for a short time.
            errors = ""
            for _ in 1:120
                errors = with_clone_server((_, _) -> nothing, clone)
                contains(errors, "another server has this store open") || break
                sleep(0.5)
            end
            @test errors == ""
            rm(store; recursive = true, force = true)
        end
    end
end
