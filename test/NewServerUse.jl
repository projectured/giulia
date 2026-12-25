# The server that is written in the language, and its commands.

using Giulia: build_server, run_query!

load_helpers("NamedProgram", "ServerUse")

"""
The server, which each process of the tests uses. The commands of the tests and of the comparisons give its path in `GIULIA_TEST_SERVER`. Without the path, the first use builds the
server, and the build keeps the machine code of the functions that did not change.
"""
const get_server_program = OncePerProcess{String}() do
    haskey(ENV, "GIULIA_TEST_SERVER") && return ENV["GIULIA_TEST_SERVER"]
    path = build_server(joinpath(dirname(@__DIR__), "build"))
    # The build leaves about 3 GB in this process. Julia does not count them, so only a full collection is sure to give them back before the work that follows.
    GC.gc()
    return path
end

"""
Start the server of a folder. Return its process when it is ready. With a seed, each edit gives the same numbers to its new things in each run. `settings` are
those of the compiler. With others than before, the server checks each program again. `search_each` is the count of new values between two searches for free
memory, in the server and in its run processes. `server` is the path of the server, and `errors` gets what it prints about its own faults.
"""
function start_new_server(folder; seed = 0, settings = get(ENV, "GIULIA_SETTINGS", ""), search_each = get(ENV, "GIULIA_SEARCH_EACH", nothing),
                          server = get_server_program(), errors = stderr)
    process = open(pipeline(addenv(`$server start $folder`, "GIULIA_SEED" => string(seed), "GIULIA_SETTINGS" => settings, "GIULIA_SEARCH_EACH" => search_each); stderr = errors))
    startswith(with_time_limit(() -> readline(process), process), "The server is ready.") || error("the server did not start")
    return process
end

"Call a function with a function that sends a command to the server of a folder. The options are those of `start_new_server`."
function with_new_server(action, folder; options...)
    process = start_new_server(folder; options...)
    try
        action((arguments...; options...) -> send_command(folder, arguments...; options...))
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"The rows of a query on the store of a server in the language, or no rows for a command that writes."
function run_store_query(folder, query, values...)
    database = Giulia.open_database(joinpath(folder, "store.sqlite"))
    try
        # The processes of the server can hold a lock of the store.
        run_query!(database, "PRAGMA busy_timeout = 60000")
        return run_query!(database, query, values...)
    finally
        Giulia.close_database!(database)
    end
end

"""
The parts that things got with a program: the long number of the thing, the part, and its version, or `nothing` when the thing lost it. The first program of a line can
also have rows with the versions of its parent, which are not here.
"""
read_new_parts(folder, number) = Set(run_store_query(folder, """
    WITH RECURSIVE pieces (line, last) AS (SELECT parents.line, parents.number FROM programs JOIN programs AS parents ON parents.number = programs.parent WHERE programs.number = ?1
        UNION ALL SELECT start_line, start FROM pieces JOIN lines USING (line) WHERE start != 0)
    SELECT (SELECT text FROM texts WHERE number = thing), part,
           CASE WHEN version = 0 THEN NULL WHEN part = ?2 THEN CAST(version AS TEXT) ELSE (SELECT text FROM texts WHERE number = version) END
    FROM changes AS own WHERE program = ?1 AND (line != program OR version IS NOT (SELECT version FROM changes AS old JOIN pieces ON old.line = pieces.line AND old.program <= last
        WHERE old.thing = own.thing AND old.part = own.part ORDER BY old.program DESC LIMIT 1))""", number, Giulia.PART_SHORT_NUMBER))

"The processes under a process: the number, the depth, the parent, the command line and the name of each one. A holder has the name `holder`."
function list_process_tree(process_id, depth = 1)
    found = NamedTuple{(:id, :depth, :parent, :command, :name),Tuple{Int,Int,Int,String,String}}[]
    for task in (try readdir("/proc/$process_id/task") catch; String[] end)
        for child in parse.(Int, split(try read("/proc/$process_id/task/$task/children", String) catch; "" end))
            command = replace(try read("/proc/$child/cmdline", String) catch; "" end, '\0' => ' ')
            name = strip(try read("/proc/$child/comm", String) catch; "" end)
            push!(found, (; id = child, depth, parent = process_id, command, name))
            append!(found, list_process_tree(child, depth + 1))
        end
    end
    return found
end

"Call a function with a function that sends a command for the branch `main` to both servers, checks that the answers are equal, and returns the answer."
function with_both_servers(action)
    with_server(; draw_seed = () -> UInt64(7)) do server
        with_new_server(mktempdir(); seed = 7) do send
            function ask(command, arguments...; input = "")
                expected = ask_server(server, command, "main", arguments...; input)
                code, text = send(command, "main", arguments...; input)
                @test (code == 0, hide_numbers(text)) == (expected.is_good, hide_numbers(expected.text))
                return text
            end
            action(ask)
        end
    end
end
