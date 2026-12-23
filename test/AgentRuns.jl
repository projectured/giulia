# A run of an agent that solves a task: its folder, its sandbox, the start of the program in the form of its way of work, the agent, and the count of what
# it did. An agent sees only the text of the task and of its way, and the folder `shop` of its run. It never sees the solution.

load_helpers("AgentTasks", "InstanceUse", "NewServerUse")

# With the tools of Giulia, or with text files, git and Julia.
const WAYS = ["tools", "files"]

# The same tools of the agent program for both ways of work.
const AGENT_PROGRAM_TOOLS = "Bash,Read,Edit,Write,Glob,Grep"

struct AgentRun
    task::AgentTask
    way::String
    number::Int
    folder::String                           # a new folder with `shop`, where the agent works, and `temporary`
    prepared_folder::String                  # the folder of `prepare_task_stores`
end

get_run_name(run) = "$(run.task.name)-$(run.way)-$(run.number)"
get_work_folder(run) = joinpath(run.folder, "shop")
get_temporary_folder(run) = joinpath(run.folder, "temporary")

"The text of a way of work, or the rules in `both`. A line that starts with the name of a program in braces is only for this one."
function read_way_text(name, program)
    marks = ["{$other}" for other in PROGRAM_NAMES if other != program]
    lines = filter(line -> !any(mark -> startswith(line, mark), marks), readlines(joinpath(AGENT_TASK_FOLDER, "ways", "$name.md"); keep = true))
    return replace(join(lines), "{$program}" => "")
end

"The guide that each agent of a user gets. The way `tools` starts with it, so a comparison also tests this guide."
read_agent_guide() = read(joinpath(dirname(@__DIR__), "documentation", "guide", "agent-guide.md"), String)

"The texts about a way of work, which are the same for each task."
make_way_text(way, program) = join([(way == "tools" ? [read_agent_guide()] : String[]); read_way_text(way, program); read_way_text("both", program)], "\n")

"What the agent reads first: its way of work, the rules, and the task."
make_prompt(run) = join([make_way_text(run.way, run.task.program), run.task.text], "\n")

# The sandbox.

"""
The words of a command that runs another one in a sandbox. In it, the folder of the run is the only one that a process can change. It has the programs of the
system and Julia, and no network, no folder of a person and no process of another one. `/tmp` is the temporary folder of the run, so a file there stays for the next
command. `folders` are more folders that it can read.
"""
function make_sandbox_words(run, folders = String[])
    words = ["bwrap", "--unshare-all", "--die-with-parent", "--clearenv", "--proc", "/proc", "--dev", "/dev", "--bind", get_temporary_folder(run), "/tmp", "--ro-bind", "/usr", "/usr"]
    for path in ("/bin", "/lib", "/lib64")
        islink(path) ? append!(words, ["--symlink", readlink(path), path]) : isdir(path) && append!(words, ["--ro-bind", path, path])
    end
    # The files of the packages of Julia can be links into the folder of its sources.
    julia_folders = [dirname(Sys.BINDIR), dirname(dirname(realpath(joinpath(Sys.STDLIB, "Test"))))]
    for path in ["/etc/ld.so.cache"; "/etc/alternatives"; "/etc/passwd"; "/etc/localtime"; julia_folders; folders]
        ispath(path) && append!(words, ["--ro-bind", path, path])
    end
    append!(words, ["--bind", run.folder, run.folder])
    return append!(words, ["--setenv", "PATH", "$(Sys.BINDIR):/usr/bin:/bin", "--setenv", "HOME", "/tmp", "--setenv", "LANG", "C.UTF-8"])
end

"The program that the agent program puts before each of its shell commands. It runs them in the sandbox."
function write_sandbox_script(run)
    path = joinpath(run.folder, "sandbox")
    words = Base.shell_escape_posixly(make_sandbox_words(run)...)
    write(path, "#!/bin/bash\nexec $words --chdir \"\$PWD\" /bin/bash -c \"\$1\"\n")
    chmod(path, 0o755)
    return path
end

# The stores with the programs of the start. To store the large program takes half a minute, and to copy its store less than 0.1 s.

"The most seconds of an edit that stores a whole program."
const STORE_LIMIT = 300

"Make a store with programs, which are pairs of a branch and its files. With another store in `first_store`, a copy of it gets them."
function make_store(folder, versions, first_store = nothing)
    first_store === nothing ? mkdir(folder) : copy_store(first_store, folder)
    server = start_new_server(folder)
    try
        branches = Set(["main"])
        for (branch, files) in versions
            branch in branches || check_answer(send_command(folder, "branch", branch, "main"))
            push!(branches, branch)
            answer = read_json_answer(send_command(folder, "set", branch, "--whole"; input = join_files(files), limit = STORE_LIMIT))
            answer["code"] == 0 && isempty(answer["errors"]) || error("a program of the start has an error: $(get(answer, "errors", answer))")
        end
    finally
        helpers = [process.id for process in list_process_tree(getpid(server))]
        kill(server, Base.SIGKILL)
        wait(server)
        # A process of the server can still write into the store.
        timedwait(() -> !any(id -> isdir("/proc/$id"), helpers), 10.0) == :ok || error("the server of $folder did not end")
    end
end

"Copy the store of a server that ended, without the two files that belong to this server."
function copy_store(store, folder)
    mkdir(folder)
    foreach(name -> cp(joinpath(store, name), joinpath(folder, name)), filter(name -> !(name in ("socket", "lock")), readdir(store)))
end

get_prepared_store(folder, task) = joinpath(folder, task.name)

"""
Make a store for each task, with the programs of its start. All tasks have the same program. Most of them start with it as it is, and their stores are copies
of one that has it. A task that starts with another text gets a new store, because an old program in its history can tell more than the task does. A server
needs 2.6 GB of memory for the large program, so at most `process_count` of them run at the same time.
"""
function prepare_task_stores(folder, tasks, process_count)
    base, base_files = joinpath(folder, "base"), make_program_files(first(tasks).program)
    has_base(task) = last(first(task.versions)) == base_files
    new_stores = Any[(get_prepared_store(folder, task), task.versions) for task in tasks if !has_base(task)]
    any(has_base, tasks) && push!(new_stores, (base, [("main", base_files)]))
    asyncmap(((store, versions),) -> make_store(store, versions), new_stores; ntasks = process_count)
    asyncmap(task -> make_store(get_prepared_store(folder, task), task.versions[2:end], base), filter(has_base, tasks); ntasks = process_count)
end

# The start of a run.

"Make the folder of a run with the program of the start, and call `action` with the run. The server of a store ends after it. The folder goes away."
function with_agent_run(action, task, way, number, prepared_folder)
    mktempdir(; prefix = "agent-task-") do folder
        run = AgentRun(task, way, number, folder, prepared_folder)
        mkdir(get_work_folder(run))
        mkdir(get_temporary_folder(run))
        way == "tools" ? with_store(() -> action(run), run) : (write_repository(run); action(run))
    end
end

get_store_folder(run) = joinpath(get_work_folder(run), "store")

"Call a function with the server of a store that has the programs of the start. The code of the agent runs in processes of the server, so it has a sandbox too."
function with_store(action, run)
    copy_store(get_prepared_store(run.prepared_folder, run.task), get_store_folder(run))
    documents = joinpath(dirname(@__DIR__), "documentation")
    cp(joinpath(documents, "guide", "command-reference.md"), joinpath(get_work_folder(run), "commands.md"))
    cp(joinpath(documents, "package", "compiler", "language.md"), joinpath(get_work_folder(run), "language.md"))
    server = get_server_program()
    command = Cmd([make_sandbox_words(run, [dirname(server)]); "--chdir"; get_work_folder(run); server; "start"; get_store_folder(run)])
    process = open(pipeline(command; stderr))
    try
        startswith(readline(process), "The server is ready.") || error("the server did not start")
        return action()
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

check_answer((code, answer)) = code == 0 || error("the start of the task has an error: $answer")

# The command that runs the tests of the project of Julia.
const RUN_TESTS = raw"""
# Runs the tests of the shop: all of them, or those with the given names. The exit code is 1 when a test does not pass.
#
#   julia run-tests.jl
#   julia run-tests.jl test_is_before test_add_days

include("Shop.jl")

"What is wrong with a test, or an empty text."
function run_test(name)
    try
        value = getglobal(Main, name)()
        return value === true ? "" : "it gives $value"
    catch exception
        return sprint(showerror, exception, stacktrace(catch_backtrace())[1:min(end, 6)])
    end
end

const TESTS = isempty(ARGS) ? filter(name -> startswith(string(name), "test_"), names(Main; all = true)) : Symbol.(ARGS)
const FAULTS = [name => fault for name in TESTS for fault in [run_test(name)] if !isempty(fault)]
foreach(((name, fault),) -> println(name, " does not pass: ", fault), FAULTS)
println(length(TESTS) - length(FAULTS), " tests pass, ", length(FAULTS), " do not")
exit(isempty(FAULTS) ? 0 : 1)
"""

get_source_name(file) = joinpath("source", replace(file, ".gl" => ".jl"))

"Write the project of Julia into the folder of the agent, as a git repository with a commit for each program of the start."
function write_repository(run)
    folder = get_work_folder(run)
    run_git(arguments...) = success(pipeline(`git -C $folder $arguments`; stderr)) || error("git $(join(arguments, ' ')) failed")
    run_git("init", "--quiet", "--initial-branch", "main")
    run_git("config", "user.name", "Agent")
    run_git("config", "user.email", "agent@example.com")
    mkdir(joinpath(folder, "source"))
    write(joinpath(folder, "run-tests.jl"), RUN_TESTS)
    write(joinpath(folder, "Shop.jl"), "# The shop. The order of the files is one that Julia can load.\n\n", ("include(\"$(get_source_name(file))\")\n" for (file, _) in last(first(run.task.versions)))...)
    branches = Set{String}()
    for (branch, files) in run.task.versions
        branch in branches ? run_git("checkout", "--quiet", branch) : isempty(branches) || run_git("checkout", "--quiet", "-b", branch, "main")
        push!(branches, branch)
        foreach(((file, text),) -> write(joinpath(folder, get_source_name(file)), text), files)
        run_git("add", "--all")
        # A branch can start with the program of `main`.
        run_git("commit", "--quiet", "--allow-empty", "--message", "A change of the shop")
    end
    run_git("checkout", "--quiet", "main")
end

"The program of `main` that the agent leaves, as one text."
read_program_of_run(run) =
    run.way == "tools" ? last(send_command(get_store_folder(run), "show", "main")) : read_with_includes(joinpath(get_work_folder(run), "Shop.jl"))

function read_with_includes(path)
    isfile(path) || return ""
    return replace(read(path, String), r"^include\(\"([^\"]+)\"\)"m => found -> read_with_includes(joinpath(dirname(path), match(r"\"(.*)\"", found)[1])))
end

function read_answer_of_run(run)
    path = joinpath(get_work_folder(run), "answer.txt")
    return isfile(path) ? read(path, String) : ""
end

# The agent.

# Runs a command without an input, and stops it when the own input ends, because then nobody waits for the command any more.
const WITHOUT_INPUT = raw"""exec 3<&0; "$@" < /dev/null 3<&- & agent=$!; { cat <&3 > /dev/null; kill $agent; } & wait $agent"""

"""
The command that starts an agent for a run. It gets no setting, no instruction and no memory of the person who starts it. Its file tools reach only its folder,
and its shell commands run in the sandbox. `variables` are more variables of its environment.
"""
function make_agent_command(run, model, effort, variables = Pair{String,String}[])
    kept = [name => ENV[name] for name in ("HOME", "USER", "ANTHROPIC_API_KEY") if haskey(ENV, name)]
    environment = Dict([
        "PATH" => "$(Sys.BINDIR):/usr/local/bin:/usr/bin:/bin", "LANG" => "C.UTF-8", "TERM" => "dumb", kept...,
        "CLAUDE_CODE_SHELL_PREFIX" => write_sandbox_script(run), "CLAUDE_CODE_TMPDIR" => get_temporary_folder(run),
        "CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC" => "1", "DISABLE_AUTOUPDATER" => "1", variables...])
    command = `bash -c $WITHOUT_INPUT bash claude --print $(make_prompt(run)) --model $model --effort $effort --restricted --safe-mode --strict-mcp-config
               --tools $AGENT_PROGRAM_TOOLS --allowedTools $AGENT_PROGRAM_TOOLS --permission-prompts none
               --output-format stream-json --verbose --no-session-persistence`
    return setenv(command, environment; dir = get_work_folder(run))
end

"""
The numbers of a run. A character counts one time when the agent sends it, and one time when it reads it. `error_count` counts the requests with an error.
`model_seconds` is the time in which the model answered.
"""
struct RunNumbers
    request_count::Int
    error_count::Int
    sent::Int
    read::Int
    model_seconds::Float64
end

"Count what an agent did, from the lines that the agent program printed. Also say whether it came to its end."
function count_run(prompt, output)
    request_count, error_count, sent, read, model_seconds, has_ended = 0, 0, 0, length(prompt), 0.0, false
    for line in eachline(IOBuffer(output))
        startswith(line, "{\"") || continue
        event = first(read_json_value(line))
        kind = get(event, "type", "")
        kind == "result" && ((has_ended, model_seconds) = (get(event, "is_error", true) === false, get(event, "duration_api_ms", 0) / 1000))
        kind in ("assistant", "user") || continue
        blocks = event["message"]["content"]
        for block in (blocks isa AbstractString ? [] : blocks)
            if block["type"] == "tool_use"
                request_count += 1
                sent += count_characters_of(block["input"])
            elseif block["type"] == "tool_result"
                read += count_characters_of(get(block, "content", ""))
                error_count += get(block, "is_error", false) === true
            elseif block["type"] == "text" && kind == "assistant"
                sent += length(block["text"])
            end
        end
    end
    return RunNumbers(request_count, error_count, sent, read, model_seconds), has_ended
end

"The characters of all texts in a value of JSON."
count_characters_of(value) = value isa AbstractString ? length(value) : value isa AbstractDict ? sum(count_characters_of, values(value); init = 0) :
                             value isa AbstractVector ? sum(count_characters_of, value; init = 0) : 0
