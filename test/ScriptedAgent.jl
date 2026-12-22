# An agent without a model. The real agent program runs, but a server in this process takes the place of the model, and answers with the steps of a script:
# it reads what an agent reads, and puts the solution of the task into the program. So the whole way of a run has a check that costs nothing and gives the
# same result each time.

using Sockets: IPv4, accept, getsockname, listen

load_helpers("AgentRuns")

make_shell_step(command) = ("Bash", Dict("command" => command, "description" => "A step of the script"))

"The steps of a run, as the name and the input of a tool. A file that the first step writes to `/tmp` must be there for the last one."
make_script_steps(run) = [make_shell_step("echo kept > /tmp/a-file"); make_solution_steps(run); make_shell_step("cat /tmp/a-file")]

# Puts the groups of the file `changes.txt` in the place of those in `all.txt`. A text with a whole large program is too long for a step.
const CHANGE_GROUPS = raw"""
const GROUP = r"^# group (\S+)\n.*?(?=^# group |\z)"ms
const CHANGES = Dict(found[1] => found.match for found in eachmatch(GROUP, read("changes.txt", String)))
write("all.txt", replace(read("all.txt", String), GROUP => text -> get(CHANGES, match(GROUP, text)[1], text)))
"""

"The steps that solve the task of a run."
function make_solution_steps(run)
    (; task, way) = run
    task.solution isa String && return [make_shell_step("cat > answer.txt <<'END_OF_ANSWER'\n$(task.solution)END_OF_ANSWER")]
    start_files = Dict(get_start_files(task))
    changed_files = filter(((file, text),) -> text != start_files[file], task.solution)
    get_path(file) = joinpath(get_work_folder(run), file)
    if way == "tools"
        read_number = "number=\$(sed -n '1s/^# program \\([0-9]*\\).*/\\1/p' all.txt)"
        return [make_shell_step("store/giulia list main"), ("Write", Dict("file_path" => get_path("changes.txt"), "content" => join_files(changed_files))),
                ("Write", Dict("file_path" => get_path("change-groups.jl"), "content" => CHANGE_GROUPS)),
                make_shell_step("store/giulia show main > all.txt && julia change-groups.jl && $read_number\nstore/giulia set main --from \$number --whole < all.txt")]
    end
    steps = []
    for (file, text) in changed_files
        path = get_path(get_source_name(file))
        push!(steps, ("Read", Dict("file_path" => path)), ("Write", Dict("file_path" => path, "content" => text)))
    end
    return push!(steps, make_shell_step("julia run-tests.jl"))
end

"Call a function with the variables that send the agent program to the script. They hold no login, so it can reach no model."
function with_script(action, run)
    steps, server = make_script_steps(run), listen(IPv4("127.0.0.1"), 0)
    @async while isopen(server)
        connection = try accept(server) catch; break end
        @async try answer_as_model(connection, steps) finally close(connection) end
    end
    configuration = mkdir(joinpath(run.folder, "configuration"))
    try
        return action(["ANTHROPIC_BASE_URL" => "http://127.0.0.1:$(last(getsockname(server)))", "ANTHROPIC_API_KEY" => "no-key", "HOME" => configuration,
                       "CLAUDE_CONFIG_DIR" => configuration])
    finally
        close(server)
    end
end

"Answer one request. The number of the results in it says which step is next. After the last one, the answer is a text."
function answer_as_model(connection, steps)
    head = readuntil(connection, "\r\n\r\n")
    size = match(r"content-length: *(\d+)"i, head)
    body = String(read(connection, size === nothing ? 0 : parse(Int, size[1])))
    done = count("\"type\":\"tool_result\"", body)
    name, input = get(steps, done + 1, ("", "The task is done."))
    block = name == "" ? "{\"type\":\"text\",\"text\":\"\"}" : "{\"type\":\"tool_use\",\"id\":\"toolu_$done\",\"name\":\"$name\",\"input\":{}}"
    delta = name == "" ? "{\"type\":\"text_delta\",\"text\":$(write_json(input))}" : "{\"type\":\"input_json_delta\",\"partial_json\":$(write_json(write_json(input)))}"
    message = "{\"id\":\"msg_$done\",\"type\":\"message\",\"role\":\"assistant\",\"model\":\"script\",\"content\":[],\"stop_reason\":null,\"stop_sequence\":null,\"usage\":{\"input_tokens\":1,\"output_tokens\":1}}"
    events = ["message_start" => "\"message\":$message", "content_block_start" => "\"index\":0,\"content_block\":$block", "content_block_delta" => "\"index\":0,\"delta\":$delta",
              "content_block_stop" => "\"index\":0", "message_delta" => "\"delta\":{\"stop_reason\":\"$(name == "" ? "end_turn" : "tool_use")\",\"stop_sequence\":null},\"usage\":{\"output_tokens\":1}",
              "message_stop" => ""]
    text = join("event: $event\ndata: {\"type\":\"$event\"$(isempty(data) ? "" : ",")$data}\n\n" for (event, data) in events)
    write(connection, "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nContent-Length: $(sizeof(text))\r\nConnection: close\r\n\r\n", text)
end

"A text, or an object with texts, as JSON."
write_json(value::AbstractDict) = "{" * join(("$(write_json(name)):$(write_json(text))" for (name, text) in value), ",") * "}"
write_json(text::AbstractString) =
    "\"" * replace(text, "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\r" => "\\r", "\t" => "\\t") * "\""
