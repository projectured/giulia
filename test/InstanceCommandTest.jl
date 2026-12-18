# The commands of the instances in the server in the language: `start`, `evaluate`, `forget`, `stop` and `instances`.

load_helpers("NewServerUse")

const INSTANCE_COMMAND_PROGRAM = """
    mutable struct Table
        rows::Vector{Int}
    end

    function make_table(count::Int)
        rows = Int[]
        for index in 1:count
            push!(rows, index)
        end
        return Table(rows)
    end

    function take_step(index::Int)
        return rem(index, 7)
    end

    function count_steps(limit::Int)
        total = 0
        for index in 1:limit
            total = total + take_step(index)
        end
        return total
    end
    """

"""
Call a function with a function that sends a command to a new server with the program of the test in `main`, the process of the server and the folder of
its store. `settings` are variables of the environment of the server.
"""
function with_instance_server(action; settings...)
    mktempdir() do folder
        server = withenv(() -> start_new_server(folder; seed = 1), (string(name) => value for (name, value) in settings)...)
        try
            send(arguments...; input = "") = send_command(folder, arguments...; input)
            @test first(send("set", "main"; input = INSTANCE_COMMAND_PROGRAM)) == 0
            action(send, server, folder)
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
end

"""
Read a value of JSON from a text, from the place `place` on: an object, a list, a text, a whole number, `true`, `false` or `null`. Return the value and the
place after it.
"""
function read_json_value(text, place = 1)
    place = something(findnext(!isspace, text, place), place)
    character = text[place]
    if character == '{' || character == '['
        is_object = character == '{'
        values = is_object ? Dict{String,Any}() : Any[]
        place = something(findnext(!isspace, text, place + 1), place + 1)
        while text[place] != (is_object ? '}' : ']')
            if is_object
                key, place = read_json_value(text, place)
                place = findnext(==(':'), text, place) + 1
                values[key], place = read_json_value(text, place)
            else
                value, place = read_json_value(text, place)
                push!(values, value)
            end
            place = something(findnext(!isspace, text, place), place)
            text[place] == ',' && (place = something(findnext(!isspace, text, place + 1), place + 1))
        end
        return values, place + 1
    elseif character == '"'
        bytes = IOBuffer()
        place += 1
        while text[place] != '"'
            if text[place] == '\\'
                escape = text[place + 1]
                if escape == 'u'
                    print(bytes, Char(parse(Int, text[place+2:place+5]; base = 16)))
                    place += 6
                else
                    print(bytes, get(Dict('n' => '\n', 't' => '\t'), escape, escape))
                    place += 2
                end
            else
                print(bytes, text[place])
                place = nextind(text, place)
            end
        end
        return String(take!(bytes)), place + 1
    end
    last = something(findnext(in(",]} \n"), text, place), ncodeunits(text) + 1)
    word = text[place:prevind(text, last)]
    return (word == "true" ? true : word == "false" ? false : word == "null" ? nothing : parse(Int, word)), last
end

"The answer of a command as JSON, with its exit code as `code`."
function read_json_answer((code, text))
    answer = first(read_json_value(text))
    answer isa AbstractDict || error("the answer is no object: $text")
    answer["code"] = code
    return answer
end

"Send a command and read its answer as JSON."
ask_json(send, arguments...; input = "") = read_json_answer(send(arguments...; input))

"The processes under the server with a command line that starts an instance."
list_instance_processes(server) = [process.id for process in list_process_tree(getpid(server)) if contains(process.command, "run-instance")]

"A code for `count_steps` that runs about two seconds, from the time of a shorter call."
function find_long_limit(send)
    limit = 1_000_000
    duration = ask_json(send, "evaluate", "a", "count_steps($limit)")["milliseconds"]
    return max(limit, round(Int, limit * 2000 / max(duration, 1)))
end

@testset "the commands of the instances" begin
    @testset "the variables stay between requests, and a request that fails changes none" begin
        with_instance_server() do send, server, folder
            answer = ask_json(send, "start", "main", "a")
            @test (answer["code"], answer["instance"], answer["branch"], answer["program"], answer["backup"]) == (0, "a", "main", 2, true)
            answer = ask_json(send, "evaluate", "a", "table = make_table(3)")
            @test (answer["code"], answer["outcome"], answer["value"], answer["type"], answer["changed"]) ==
                  (0, "passed", "Table([1, 2, 3])", "Table", ["table"])
            @test ask_json(send, "evaluate", "a", "push!(table.rows, 4)\nlength(table.rows)")["value"] == "4"
            answer = ask_json(send, "evaluate", "a", "push!(table.rows, 5)\nx = 1\nerror(\"no\")")
            @test (answer["code"], answer["outcome"], answer["reason"], answer["changed"]) == (1, "stopped", "no", [])
            answer = ask_json(send, "evaluate", "a", "x + 1")
            @test (answer["code"], answer["errors"]) == (1, [Dict("line" => 1, "message" => "there is no variable or constant x")])
            @test ask_json(send, "evaluate", "a", "-"; input = "table.rows")["value"] == "[1, 2, 3, 4]"
            @test first(send("set", "main"; input = replace(INSTANCE_COMMAND_PROGRAM, "rem(index, 7)" => "rem(index, 5)"))) == 0
            answer = ask_json(send, "evaluate", "a", "take_step(6)")
            @test (answer["value"], answer["program"], answer["newer"]["program"]) == ("6", 2, 3)
            @test "take_step(Int)" in answer["newer"]["changed"]
            answer = ask_json(send, "evaluate", "nobody", "1")
            @test (answer["code"], answer["error"]) == (1, "there is no instance nobody")
        end
    end

    @testset "forget, stop and instances" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "main", "b", "--no-backup")
            answer = ask_json(send, "start", "main", "a")
            @test (answer["code"], answer["error"]) == (1, "the instance a can not start: an instance with this name exists")
            ask_json(send, "evaluate", "a", "table = make_table(2)\ncount = 3")
            list = ask_json(send, "instances")["instances"]
            @test [entry["name"] for entry in list] == ["a", "b"]
            @test (list[1]["branch"], list[1]["program"], list[1]["variables"]) ==
                  ("main", 2, [Dict("name" => "table", "type" => "Table"), Dict("name" => "count", "type" => "Int")])
            @test list[1]["memory"] > 0 && list[1]["seconds"] >= 0 && list[1]["process"] in list_instance_processes(server)
            @test ask_json(send, "forget", "a", "count", "other")["forgotten"] == ["count"]
            @test length(ask_json(send, "instances")["instances"][1]["variables"]) == 1
            process = list[1]["process"]
            @test ask_json(send, "stop", "a") == Dict("stopped" => "a", "process" => process, "code" => 0)
            @test wait_until(() -> !isdir("/proc/$process") && !ispath(joinpath(folder, "instances", "a")))
            @test [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["b"]
            @test first(send("start", "main", "a")) == 0
        end
    end

    @testset "a second request waits for the first, and an instance of another branch does not" begin
        with_instance_server() do send, server, folder
            send("branch", "other", "main")
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "other", "b")
            limit = find_long_limit(send)
            long = @async ask_json(send, "evaluate", "a", "count_steps($limit)")
            sleep(0.5)
            @test ask_json(send, "instances")["instances"][1]["busy"] == true
            @test ask_json(send, "evaluate", "b", "1 + 1")["value"] == "2"
            @test !istaskdone(long)
            second = @async ask_json(send, "evaluate", "a", "2 + 2")
            @test fetch(long)["outcome"] == "passed"
            @test fetch(second)["value"] == "4"
            answer = ask_json(send, "delete-branch", "other")
            @test (answer["code"], answer["deleted"], answer["stopped"]) == (0, "other", ["b"])
            @test wait_until(() -> [entry["name"] for entry in ask_json(send, "instances")["instances"]] == ["a"])
        end
    end

    @testset "an agent that leaves during the code leaves the variables as they were" begin
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a")
            first_process = only(list_instance_processes(server))
            ask_json(send, "evaluate", "a", "table = make_table(2)")
            limit = find_long_limit(send)
            client = run(pipeline(`$(joinpath(folder, "giulia")) evaluate a $("push!(table.rows, 3)\ncount_steps($limit)")`; stdout = devnull); wait = false)
            sleep(0.5)
            kill(client, Base.SIGKILL)
            @test wait_until(() -> !isdir("/proc/$first_process"))
            @test ask_json(send, "evaluate", "a", "table.rows")["value"] == "[1, 2]"
        end
    end

    @testset "an instance ends after its pause and with the server" begin
        with_instance_server(; GIULIA_INSTANCE_PAUSE = "1") do send, server, folder
            ask_json(send, "start", "main", "a")
            process = only(list_instance_processes(server))
            @test wait_until(() -> !isdir("/proc/$process") && !ispath(joinpath(folder, "instances", "a")))
            @test ask_json(send, "instances")["instances"] == []
        end
        processes = Int[]
        with_instance_server() do send, server, folder
            ask_json(send, "start", "main", "a"), ask_json(send, "start", "main", "b")
            append!(processes, list_instance_processes(server))
        end
        @test length(processes) == 2
        @test wait_until(() -> !any(process -> isdir("/proc/$process"), processes))
    end
end
