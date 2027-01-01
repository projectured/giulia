# A server for a test, its commands, and a program that runs.

using Giulia: answer_requests!, close_server!, open_server, open_socket

load_helpers("NamedProgram", "StoreUse")

"Call a function with the server of a new store, and remove the store after it. With a folder, the store is in it and stays."
with_server(action; options...) = mktempdir(folder -> with_server(action, folder; options...))
function with_server(action, folder; options...)
    cp(get_runtime_path(), joinpath(folder, "giulia"))              # the server does not build it again
    server = open_server(folder; options...)
    try
        action(server)
    finally
        close_server!(server)
    end
end

"""
Call a function, and stop a process after a number of seconds. A test that waits for an answer that never comes must end. `look` runs directly before the stop.
"""
function with_time_limit(action, process, seconds = 30; look = () -> nothing)
    limit = Timer(_ -> try look() finally kill(process, Base.SIGKILL) end, seconds)
    try
        return action()
    finally
        close(limit)
    end
end

# The text of the slot of a method, such as `isless(Color, Color)`.
const METHOD_TEXT = r"[^\s(]+\([^()]*\)"
const METHOD_LIST = Regex("(?<=the methods for these values are |exists as )$(METHOD_TEXT.pattern)(, $(METHOD_TEXT.pattern))+")

"""
A text in which the members of each union, and then the methods of a call that no method fits and the two methods of each call without a winner, have the
order of their texts. The program of a store orders them by the long numbers of the things, which a new store draws by chance.
"""
function sort_selection_names(text)
    text = replace(text, r"Union\{([^{}]*)\}" => found -> "Union{$(join(sort(strip.(split(chop(found; head = 6, tail = 1), ','))), ','))}")
    text = replace(text, METHOD_LIST => found -> join(sort([method.match for method in eachmatch(METHOD_TEXT, found)]), ", "))
    return replace(text, r"fits (.+?) and (.+?) (with|for) " => function (found)
        parts = match(r"fits (.+?) and (.+?) (with|for) ", found)
        first_method, second_method = sort([parts[1], parts[2]])
        return "fits $first_method and $second_method $(parts[3]) "
    end)
end

"""
Send a command to the server of the store in a folder. Return the exit code and the answer. An edit without the number of a program is
from the last one of its branch, and it is sent again when another agent was faster. `limit` is the most seconds of a request.
"""
function send_command(folder, arguments...; input = "", limit = 30)
    read_number(branch) = something(match(r"^# program (\d+)", last(send_request(folder, ["show", branch]))), ("0",))[1]
    while true
        code, answer = send_request(folder, add_program_number(read_number, arguments...), input, limit)
        contains(answer, "; read the program again") && !("--from" in arguments) || return code, answer
    end
end

"""
Send the arguments and the input of a command, and return the exit code and the answer. An input that is not empty is a file: a command that does not read its
input can end before a write into a pipe, and the write then fails.
"""
function send_request(folder, arguments, input = "", limit = 30)
    isempty(input) && return run_client(folder, arguments, devnull, limit)
    return mktemp() do path, file
        write(file, input)
        close(file)
        return run_client(folder, arguments, path, limit)
    end
end

"""
The threads of each process of a folder, which are the server, the processes that work for its requests, and the clients. Each thread has one line: its process and the parent of it, its
name, its state, the place in the kernel where it waits, and the time that it used, in ticks of the clock in user and in system mode. The time of a second look shows which threads work.
"""
function describe_processes(folder)
    processes = list_folder_processes(folder)
    lines = ["the load of the machine: $(strip(read("/proc/loadavg", String)))"]
    for look in 1:2, process in processes
        look == 2 && process == first(processes) && sleep(1)
        # A thread can end between two reads.
        for thread in try readdir("/proc/$process/task") catch; String[] end
            read_part(name) = try strip(read("/proc/$process/task/$thread/$name", String)) catch; "" end
            parts = split(last(split(read_part("stat"), ") ")))
            length(parts) > 12 && push!(lines, "look $look, process $process of $(parts[2]), thread $thread $(read_part("comm")): state $(parts[1]), waits in $(read_part("wchan")), time $(parts[12]) and $(parts[13])")
        end
    end
    return join(lines, '\n')
end

"The processes with a path of a folder in their command line, and the processes below them: the command line of an instance has no path."
function list_folder_processes(folder)
    parents = Dict{String,String}()
    for process in filter(name -> all(isdigit, name), readdir("/proc"))
        parents[process] = try split(last(split(read("/proc/$process/stat", String), ") ")))[2] catch; "" end
    end
    names_folder(process) = any(word -> startswith(word, folder), try split(read("/proc/$process/cmdline", String), '\0') catch; String[] end)
    belongs(process) = haskey(parents, process) && (names_folder(process) || belongs(parents[process]))
    return sort(filter(belongs, collect(keys(parents))); by = process -> parse(Int, process))
end

"Run the client of the server in a folder with a file or a stream as its input. Return the exit code and the answer."
function run_client(folder, arguments, input, limit = 30)
    answer = IOBuffer()
    client = run(pipeline(`$(joinpath(folder, "giulia")) $arguments`; stdin = input, stdout = answer); wait = false)
    is_late = false
    # The look is before the stop, because the server ends the work for a client that left.
    with_time_limit(() -> wait(client), client, limit; look = () -> (is_late = true; println(describe_processes(folder))))
    (is_late || client.termsignal != 0) && error("the command $(join(arguments, ' ')) got no answer in time")
    return client.exitcode, String(take!(answer))
end

"Start a server in a process of its own, and call a function with a function that sends a command to it."
function with_server_process(action, folder)
    runtime_path = joinpath(folder, "giulia")
    ispath(runtime_path) || cp(get_runtime_path(), runtime_path)    # the server does not build it again
    julia = `$(Base.julia_cmd()) --startup-file=no --threads=4 --project=$(Base.active_project()) -m Giulia $folder`
    process = open(pipeline(julia; stderr))
    try
        startswith(readline(process), "The server is ready.") || error("the server did not start")
        action((arguments...; options...) -> send_command(folder, arguments...; options...))
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"The texts in a list of an answer."
read_list(answer, name) = Set(match[1] for match in eachmatch(r"\"([^\"]*)\"", match(Regex("\"$name\": \\[([^]]*)\\]"), answer)[1]))

const TEST_NAMES = Dict("make_state" => "test_make_state()", "wrap" => "test_wrap()", "advance" => "test_advance()", "second_step" => "test_second_step()")
get_tests(names...) = Set(TEST_NAMES[name] for name in names)

"Call a function with a server that answers commands in this process, and with a function that sends a command to it."
function with_open_server(action, folder...; options...)
    with_server(folder...; options...) do server
        listener = open_socket(server)
        @async answer_requests!(server, listener)
        send(arguments...; input = "") = send_command(dirname(server.runtime_path), arguments...; input)
        try
            action(server, send)
        finally
            close(listener)
        end
    end
end

"""
Run the program of a branch with the command `giulia run`. Each `readline` of the process gives a line, or "" after its end. The process ends after
`seconds`, so `action` must be done before.
"""
function with_run(action, server, branch, pause = 1; seconds = 30)
    process = open(ignorestatus(`$(server.runtime_path) run $branch $pause`))
    try
        with_time_limit(() -> action(process), process, seconds)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

is_state(line) = startswith(line, "{\"step\"") && !contains(line, "fault")

"Wait until a condition holds, and return whether it holds in time."
wait_until(condition) = timedwait(condition, 10.0; pollint = 0.005) == :ok

"The text of a field in the first difference, as it stands in the answer, or `nothing`."
function read_difference(answer, name)
    found = match(Regex("\"first_difference\": \\{(?:(?!\"callers\").)*\"$name\": \"((?:[^\"\\\\]|\\\\.)*)\""), answer)
    return found === nothing ? nothing : found[1]
end

read_difference(answer) = Tuple(read_difference(answer, name) for name in ("call", "place", "before", "now"))
