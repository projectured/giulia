# Lets agents solve the tasks of `agent-tasks/`, with the tools of Giulia and with text files, and compares the two ways of work:
#
#   julia --project test/run-agent-tasks.jl --agent solution                      without a model: a script solves each task
#   julia --project test/run-agent-tasks.jl --agent claude --runs 3               with a model
#   julia --project test/run-agent-tasks.jl --agent claude --way tools 3-find-cause
#   julia --project test/run-agent-tasks.jl --agent solution --program large      in the program of about 45 times the size
#
# WARNING: `--agent claude` starts Claude Code with the login of this account, one time for each task, way and run. It uses the limits of the account. Without
# `--agent`, the command starts nothing.
#
# `--model` and `--effort` are those of the agent. `--limit <number>` is the most seconds of a run, and `--processes <number>` says how many runs go at the
# same time. With both ways and two or more runs, the command also prints the comparison of the ways: the mean ratio of each number over the tasks, with its
# interval, and the solved runs. `--record <folder>` is where the lines of each agent, its program and its answer stay, with a row for each run in `runs.tsv`. The exit code is 1
# when an agent did not come to its end. For `--agent solution`, it is also 1 when a task is not solved.

include("Workers.jl")
include("Setup.jl")
load_helpers("AgentNumbers", "AgentRuns", "ScriptedAgent")
using Statistics: median

const OPTIONS, NAMES = read_options(ARGS, (; agent = "none", program = "shop", way = "both", runs = 1, model = "claude-opus-5-6", effort = "high", limit = 1200, processes = 4, record = "new"))
stop_command(text) = (println(stderr, text); exit(2))
OPTIONS.agent in ("claude", "solution") || stop_command("say which agent solves the tasks: `--agent claude` uses a model, and `--agent solution` is a script without a model")
OPTIONS.program in PROGRAM_NAMES || stop_command("the programs are $(join(PROGRAM_NAMES, " and "))")
OPTIONS.way in ("both", WAYS...) || stop_command("the ways of work are $(join(WAYS, ", ")) and both")
const CHOSEN_TASKS = isempty(NAMES) ? list_agent_tasks() : NAMES
issubset(CHOSEN_TASKS, list_agent_tasks()) || stop_command("the tasks are $(join(list_agent_tasks(), ", "))")
const CHOSEN_WAYS = OPTIONS.way == "both" ? WAYS : [OPTIONS.way]
const RECORD = OPTIONS.record == "new" ? mktempdir(; prefix = "agent-runs-", cleanup = false) : mkpath(abspath(OPTIONS.record))
const MEMORY_LIMIT, CHECK_LIMIT = 6 * 2^30, 120

"""
How a run ended: `solved`, `not solved`, or `no result` when the agent did not come to its end for a reason outside of the task. `start_seconds` is the time in
which the folder and the server of the run became ready. `seconds` is the time of the agent, without the start.
"""
struct RunResult
    task::String
    way::String
    outcome::String
    faults::Vector{String}
    numbers::RunNumbers
    start_seconds::Float64
    seconds::Float64
end

"The result of a run. A run that can not start or end has no result, and the others go on."
function try_task(task, way, number)
    try
        return solve_task(task, way, number)
    catch exception
        return RunResult(task.name, way, "no result", [first(sprint(showerror, exception), 500)], RunNumbers(0, 0, 0, 0, 0.0), 0.0, 0.0)
    end
end

"Let an agent solve a task, keep what it made, and check it."
function solve_task(task, way, number)
    start = time()
    with_agent_run(task, way, number, STORES) do run
        start_seconds = time() - start
        prompt = make_prompt(run)
        start_agent(variables = Pair{String,String}[]) =
            run_job(Job(get_run_name(run), make_agent_command(run, OPTIONS.model, OPTIONS.effort, variables)); time_limit = OPTIONS.limit, memory_limit = MEMORY_LIMIT)
        job = OPTIONS.agent == "claude" ? start_agent() : with_script(start_agent, run)
        folder = mkpath(joinpath(RECORD, get_run_name(run)))
        for (name, text) in ("prompt.md" => prompt, "agent.jsonl" => job.output, "program.txt" => read_program_of_run(run), "answer.txt" => read_answer_of_run(run))
            write(joinpath(folder, name), text)
        end
        numbers, has_ended = count_run(prompt, job.output)
        is_over_limit = startswith(job.fault, "over the limit")
        has_ended || is_over_limit || return RunResult(task.name, way, "no result", ["the agent stopped: $(job.fault)"], numbers, start_seconds, job.time)
        faults = [is_over_limit ? [job.fault] : String[]; check_result(run, folder)]
        # A script knows what it does, so an error shows a fault of the run and not of the agent.
        OPTIONS.agent == "solution" && numbers.error_count > 0 && push!(faults, "$(numbers.error_count) requests of the script had an error, see $folder")
        return RunResult(task.name, way, isempty(faults) ? "solved" : "not solved", faults, numbers, start_seconds, job.time)
    end
end

"The requirements that the result of a run does not hold. The check runs the program of the agent, so it has the sandbox of the run."
function check_result(run, folder)
    command = Cmd([make_sandbox_words(run, [@__DIR__, folder]); "julia"; "--startup-file=no"; joinpath(@__DIR__, "check-agent-result.jl"); run.task.program; run.task.name; folder])
    job = run_job(Job("the check", command); time_limit = CHECK_LIMIT, memory_limit = MEMORY_LIMIT)
    faults = [String(found[1]) for found in eachmatch(r"^fault: (.*)$"m, job.output)]
    endswith(rstrip(job.output), "checked") || push!(faults, "the check did not end: $(job.fault) $(last(rstrip(job.output), 300))")
    return faults
end

"The seconds in which the commands of the agent ran, and the agent program itself. It is never 0, so that it has a ratio."
get_command_seconds(result) = max(result.seconds - result.numbers.model_seconds, 0.1)

"Print a line for a run, and add its row to the record."
function show_run(result)
    (; task, way, outcome, faults, numbers, start_seconds, seconds) = result
    println(rpad(outcome, 12), rpad(task, 20), rpad(way, 7), lpad(numbers.request_count, 4), " requests, ", lpad(numbers.sent, 7), " characters sent, ", lpad(numbers.read, 7), " read, ",
            lpad(round(Int, seconds), 5), " s, ", lpad(round(Int, numbers.model_seconds), 5), " s of the model, start ", round(start_seconds; digits = 1), " s")
    foreach(fault -> println("  ", fault), faults)
    open(file -> println(file, join((task, way, outcome, numbers.request_count, numbers.error_count, numbers.sent, numbers.read, round(seconds; digits = 1), round(numbers.model_seconds; digits = 1)), '\t')), joinpath(RECORD, "runs.tsv"), "a")
end

"The table of the comparison, in the form of a document: for each task and way, the solved runs and the medians. A run without a result does not count."
function show_table(results)
    println("\n| Task | Way | Solved | Requests | With an error | Characters sent | Characters read | Seconds | Seconds of the commands |\n| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for task in [CHOSEN_TASKS; "all tasks"], way in CHOSEN_WAYS
        chosen = filter(result -> result.outcome != "no result" && result.way == way && (task == "all tasks" || result.task == task), results)
        isempty(chosen) && continue
        find_median(get_number) = round(Int, median(get_number.(chosen)))
        numbers = [find_median(result -> getfield(result.numbers, name)) for name in (:request_count, :error_count, :sent, :read)]
        println("| $task | $way | $(count(result -> result.outcome == "solved", chosen)) of $(length(chosen)) | ", join(numbers, " | "), " | $(find_median(result -> result.seconds)) | $(find_median(get_command_seconds)) |")
    end
end

"What the comparison counts of a run."
const COMPARED_NUMBERS = ["requests" => result -> result.numbers.request_count, "characters sent" => result -> result.numbers.sent, "characters read" => result -> result.numbers.read,
                          "seconds of the model" => result -> result.numbers.model_seconds, "seconds of the commands" => get_command_seconds]

"The table of the ratios of the tools to the files, over the tasks that have two or more runs with a result in both ways, and the solved runs."
function show_comparison(results)
    with_result = filter(result -> result.outcome != "no result", results)
    list_runs(task, way) = filter(result -> result.task == task && result.way == way, with_result)
    tasks = filter(task -> all(way -> length(list_runs(task, way)) > 1, WAYS), CHOSEN_TASKS)
    isempty(tasks) && return
    println("\n| Number | Tools / files | Interval of 95 % | What it says |\n| --- | --- | --- | --- |")
    for (name, get_number) in COMPARED_NUMBERS
        numbers = compare_numbers([[Float64(max(get_number(result), 0.1)) for result in list_runs(task, "tools")] for task in tasks],
                                  [[Float64(max(get_number(result), 0.1)) for result in list_runs(task, "files")] for task in tasks])
        round_ratio(value) = round(value; digits = 2)
        println("| $name | $(round_ratio(numbers.ratio)) | $(round_ratio(numbers.low)) to $(round_ratio(numbers.high)) | $(describe_interval(numbers)) |")
    end
    solved = [(count(result -> result.outcome == "solved" && result.way == way, with_result), count(result -> result.way == way, with_result)) for way in WAYS]
    chance = compute_fisher_chance(solved...)
    println("\nSolved: ", join(("$way $(first(counts)) of $(last(counts))" for (way, counts) in zip(WAYS, solved)), ", "), ". Fisher's exact test gives $(round(100 * chance; digits = 1)) %, ",
            chance < 0.05 ? "so one way is less safe." : "so no way is shown to be less safe.")
end

build_package()
get_server_program()
write(joinpath(RECORD, "runs.tsv"), "task\tway\toutcome\trequests\trequests with an error\tcharacters sent\tcharacters read\tseconds\tseconds of the model\n")
println("The record is in $RECORD. The agent is $(OPTIONS.agent == "claude" ? "$(OPTIONS.model) with the effort $(OPTIONS.effort)" : "the script of the solution").")
for way in CHOSEN_WAYS
    println("The text of the way `$way` has $(length(read_way_text(way, OPTIONS.program)) + length(read_way_text("both", OPTIONS.program))) characters.")
end
const TASKS = Dict(name => read_agent_task(name, OPTIONS.program) for name in CHOSEN_TASKS)
# The folder of the stores is on the disk and not in the memory, because those of the large program have more than 1 GB together.
const STORES = mktempdir(joinpath(dirname(@__DIR__), "build"); prefix = "agent-stores-")
"tools" in CHOSEN_WAYS && println("The stores are ready after $(round(@elapsed(prepare_task_stores(STORES, collect(values(TASKS)), min(OPTIONS.processes, 4))); digits = 1)) s.")
# The two ways of a task run at about the same time, so the load of the machine is the same for both.
const RUNS = [(name, way, number) for way in CHOSEN_WAYS, name in CHOSEN_TASKS, number in 1:OPTIONS.runs]
const RESULTS = asyncmap(vec(RUNS); ntasks = OPTIONS.processes) do (name, way, number)
    result = Base.invokelatest(try_task, TASKS[name], way, number)
    show_run(result)
    return result
end
show_table(RESULTS)
show_comparison(RESULTS)
exit(any(result -> result.outcome == "no result" || OPTIONS.agent == "solution" && result.outcome != "solved", RESULTS) ? 1 : 0)
