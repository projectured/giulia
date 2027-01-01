# The random programs with tasks, and the random calls for files, as executables: each file writes what stock Julia gives.

load_helpers("ExecutableComparison", "StreamComparison", "TaskComparison")

# The start functions write the result of the function that the comparisons `tasks` and `files` call. A list of actions has the character 0 in some paths, which no argument
# of a command line can have, so it comes from a file.
const START_TASKS = "function start_tasks(arguments::Vector{String})::Int\n    print(run(arguments[1]))\n    return 0\nend\n"
make_file_start(name) = "function start_files(arguments::Vector{String})::Int\n    print($name(read(arguments[1], String)))\n    return 0\nend\n"

"Give a new branch a program, and build its start function. Return the path of the file, or \"\" with a line that says why there is none."
function build_program(send, folder, branch, text, start)
    send("branch", branch, "main")
    code, answer = send("set", branch; input = "# group main.gl\n" * text)
    path = joinpath(folder, branch)
    code == 0 && ((code, answer) = send("build", branch, "$start(Vector{String})", path))
    code == 0 && return path
    println("The edit or the build of $branch failed: $answer\nin the program:\n$text\n")
    return ""
end

"Build a file for each of `count` random programs with tasks, and compare what it writes with stock Julia."
function compare_executable_tasks(send, folder, random, count)
    calls = different = 0
    for index in 1:count
        text = WORLD_TEXT * "\n" * join(make_task_functions(random), "\n")
        path = build_program(send, folder, "tasks-$index", TASK_LIBRARY * "\n" * text * "\n" * START_TASKS, "start_tasks")
        path == "" && (different += 1; continue)
        julia_module = define_in_julia(JULIA_TYPES * "\n" * text; is_interpreted = true)
        for argument in ("x"^size for size in 0:7)
            calls += 1
            outcome, expected, _ = run_in_julia(julia_module, "run", argument)
            found = run_executable(path, argument)
            outcome == Giulia.passed && found == (0, expected, "") && continue
            different += 1
            println("The call run($(repr(argument))) differs.\nstock Julia: $outcome $(repr(expected))\nthe file:    $found\nin the program:\n$text\n")
        end
    end
    return (; calls, different)
end

"Build a file for the calls of a comparison of files, and compare what it writes for `count` random lists with stock Julia."
function compare_executable_files(send, folder, branch, text, name, julia_module, draw, count)
    path = build_program(send, folder, branch, text * "\n" * make_file_start(name), "start_files")
    path == "" && return (; calls = 0, different = 1)
    actions_path = joinpath(folder, "actions")
    function run_in_file(actions)
        write(actions_path, actions)
        code, output, errors = run_executable(path, actions_path)
        return (code, errors) == (0, "") ? output : "the run ends: $((code, output, errors))"
    end
    run_in_julia_module(actions) = Base.invokelatest(() -> getglobal(julia_module, Symbol(name))(actions))
    calls = different = 0
    for _ in 1:count
        actions = draw()
        calls += length(actions)
        different += show_difference(actions, ("Julia", "the file"), (run_in_folder(run_in_julia_module, actions), run_in_folder(run_in_file, actions)))
    end
    return (; calls, different)
end

"Compare executables with stock Julia: `task_count` random programs with tasks, and `file_count` random lists of calls for paths and for files that stay open."
function compare_executable_parts(random, task_count, file_count)
    mktempdir() do folder
        with_new_server(folder; seed = draw_server_seed(random)) do send
            tasks = compare_executable_tasks(send, folder, random, task_count)
            files = compare_executable_files(send, folder, "files", FILE_LIBRARY * "\n" * ACTION_TEXT, "run_actions", get_file_base_module(), () -> draw_actions(random, 40), file_count)
            streams = compare_executable_files(send, folder, "streams", STREAM_LIBRARY * "\n" * ACTION_TEXT * STREAM_ACTION_TEXT, "run_stream_actions", get_stream_base_module(),
                                               () -> draw_stream_actions(random, 60), file_count)
            return (; task_calls = tasks.calls, file_calls = files.calls + streams.calls, different = tasks.different + files.different + streams.different)
        end
    end
end
