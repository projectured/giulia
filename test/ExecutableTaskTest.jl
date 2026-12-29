# Executables with tasks, clocks, random numbers and files. A test has a clock and random numbers of its own, and an executable has those of the system.

load_helpers("ExecutableTaskComparison")

const TASK_MODES = TASK_LIBRARY * """
    struct NoFile <: Exception
        name::String
    end
    function Base.showerror(io::IO, exception::NoFile)
        print(io, "there is no file ", exception.name)
    end
    function fail_with(name::String)
        throw(NoFile(name))
    end
    function show_failure(action::Function)
        try
            wait(schedule(Task(action)))
        catch exception
            output = IOBuffer()
            showerror(output, exception)
            println(String(Base.take!(output)))
            return exception
        end
        return nothing
    end

    function main(arguments::Vector{String})::Int
        mode = arguments[1]
        if mode == "clock"
            start = time_ns()
            sleep(0.05)
            if time_ns() - start < 50000000
                return 1
            end
        elseif mode == "random"
            print(rand(1:1000000000000))
        elseif mode == "failed"
            wait(@async error("no file"))
        elseif mode == "shown"
            show_failure(() -> error("no file"))
            show_failure(() -> fail_with("a"))
            show_failure(() -> wait(@async fail_with("b")))
            throw(show_failure(() -> fail_with("c")))
        elseif mode == "lost"
            @async error("no file")
            sleep(0.01)
            return 3
        elseif mode == "open"
            @async sleep(3600)
            return 4
        elseif mode == "stuck"
            take!(Channel(1))
        end
        return 0
    end
    """

@testset "executables with tasks and files" begin
    @testset "an executable has the clock and the random numbers of the system, and ends with the reason of a task that failed" begin
        mktempdir() do folder
            with_new_server(folder) do send
                path = build_program(send, folder, "modes", TASK_MODES, "main")
                @test path != ""
                path == "" && return
                @test run_executable(path, "clock") == (0, "", "")
                numbers = [run_executable(path, "random") for _ in 1:3]
                @test all(found -> found[1] == 0 && found[3] == "", numbers) && allunique(numbers)
                code, output, errors = run_executable(path, "failed")
                @test (code, output) == (1, "") && startswith(errors, "modes: no file\n")
                # The text of a failed task has no list of its calls, because a file has no names. The line at the end still has their places.
                code, output, errors = run_executable(path, "shown")
                start = "TaskFailedException\n\n    nested task error: "
                @test (code, output) == (1, "$(start)no file\n$(start)there is no file a\n$(start)$(replace(start, "\n" => "\n    "))there is no file b\n$(start)there is no file c\n")
                @test startswith(errors, "modes: ") && contains(errors, "no file c\n")
                answer = send("explain-fault", path; input = errors)
                @test contains(answer[2], "{\"method\": \"fail_with(String)\", \"expression\": \"throw(NoFile(name))\"}")
                # The function `main` can end before its tasks, and a failure that nobody waits for ends no run, as in Julia.
                @test run_executable(path, "lost") == (3, "", "")
                @test (@elapsed @test run_executable(path, "open") == (4, "", "")) < 60
                code, output, errors = run_executable(path, "stuck")
                @test (code, output) == (1, "") && startswith(errors, "modes: each task waits for another one\n")
            end
        end
    end

    @testset "a file of a random program with tasks, and of random calls for files, writes what stock Julia gives" begin
        counts = compare_executable_parts(MersenneTwister(7), 2, 3)
        @test counts == (; task_calls = 16, file_calls = 300, different = 0)
    end
end
