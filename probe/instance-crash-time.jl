# The probe of step 3 of the plan `the-tests-stay-short-and-github-does-the-heavy-work.md` about a crash in an instance: how long the answer takes, with
# and without a backup, before and after a deep recursion that fills the stack.
#
#   julia --project test/runtests.jl probe/instance-crash-time.jl
#
# The runner shows the output of a file only when it does not pass, so this file always ends with an error.

load_helpers("InstanceUse", "NewServerUse")

const CRASH_PROGRAM = """
    const LIBC = "libc.so.6"
    function go_deep(depth::Int)::Int
        if depth == 0
            return 1
        end
        return 0 - go_deep(depth - 1)
    end
    function crash()
        return ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
    end
    """

@testset "the time of a crash" begin
    mktempdir() do folder
        server = start_new_server(folder; seed = 1)
        send(arguments...; input = "") = send_command(folder, arguments...; input)
        send("set", "main"; input = CRASH_PROGRAM), send("start", "main", "a"), send("start", "main", "b", "--no-backup")
        for (name, code) in ("a" => "crash()", "a" => "go_deep(100000000)", "a" => "crash()", "b" => "go_deep(100000000)", "b" => "crash()")
            answer = nothing
            time = @elapsed answer = try send("evaluate", name, code) catch exception; sprint(showerror, exception) end
            println(stderr, "CRASH-TIME $name $code: $(round(time; digits = 2)) s, ", first(string(answer), 160))
        end
        kill(server, Base.SIGKILL)
        wait(server)
    end
    error("this file always shows its output")
end
