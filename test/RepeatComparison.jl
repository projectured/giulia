# Random programs with tasks, locks, channels, timers, random numbers and files, which run many times with the clock and the files of a test. The log of a program has the
# order of its tasks, each value, each time and what the files gave. It must be the same in each run, also when other work takes all processors, when the agent has
# another folder for temporary files and other rights for a new file, and when a search for free memory runs more often.

load_helpers("FileComparison", "TaskComparison")

const REPEATED_RUN_COUNT = 10

# The first task sleeps too, so that the clock goes on for the others.
const REPEATED_WORLD_TEXT = replace(WORLD_TEXT, "        yield()\n" => "        if rem(round, 2) == 0\n            sleep(0.004)\n        else\n            yield()\n        end\n") * """
    function get_path(number::Int)::String
        return joinpath(tempdir(), ["repeat-a", "repeat-b", "repeat-c", "repeat-d", "repeat-d/a", "repeat-d/b"][get_index(number, 6)])
    end
    # The result of an action with a file, or the text of its exception.
    function use_file(action::Function)
        try
            return action()
        catch exception
            if exception isa IOError
                return exception.msg
            elseif exception isa SystemError
                return exception.prefix
            end
            rethrow()
        end
    end
    """

"Run an action while other work takes all processors that this process can use."
function with_other_work(action)
    # A loop ends also when this process gets a kill.
    workers = [run(`timeout 300 sh -c "while :; do :; done"`; wait = false) for _ in 1:parse(Int, readchomp(`nproc`))]
    try
        return action()
    finally
        foreach(kill, workers)
        foreach(worker -> success(worker), workers)
    end
end

"Run an action with another folder for temporary files, other rights for a new file, and more searches for free memory."
function with_other_settings(action)
    return mktempdir() do folder
        old_mask = @ccall umask(0o077::Cuint)::Cuint
        try
            withenv(action, "TMPDIR" => folder, "GIULIA_SEARCH_EACH" => "100")
        finally
            @ccall umask(old_mask::Cuint)::Cuint
        end
    end
end

"""
Run each of `count` random programs `REPEATED_RUN_COUNT` times, half of them while other work takes all processors. Return the number of the runs, of those that differ from the first run of
their program, and of the programs that reached a limit.
"""
function compare_repeated_runs(random, count)
    calls = ["run" => "x"^size for size in 0:3]
    limited = different = 0
    for _ in 1:count
        text = join(make_task_functions(random; uses_test = true), "\n")
        program = compile_program(TASK_LIBRARY * "\n" * FILE_LIBRARY * "\n" * REPEATED_WORLD_TEXT * "\n" * text; safety_level = rand(random, 1:2))
        run_all() = run_calls(program, calls; has_test_clock = true)
        run_some(run_count) = [isodd(index) ? run_all() : with_other_settings(run_all) for index in 1:run_count]
        runs = [run_some(cld(REPEATED_RUN_COUNT, 2)); with_other_work(() -> run_some(fld(REPEATED_RUN_COUNT, 2)))]
        for (place, call) in enumerate(calls)
            results = [results_of_run[place] for results_of_run in runs]
            if any(has_reached_limit, results)
                limited += 1
                continue
            end
            others = findall(result -> (result.outcome, result.text) != (results[1].outcome, results[1].text), results)
            different += length(others)
            isempty(others) || println("The runs $others of $call differ from the first one: ", results[1], "\n", results[others[1]], "\nin the program:\n$text\n")
        end
    end
    return (; runs = count * length(calls) * REPEATED_RUN_COUNT, different, limited)
end
