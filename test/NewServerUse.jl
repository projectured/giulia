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
How often a server searches for free memory when it takes in or compiles the whole compiler: as often as that of a person, because the setting `GIULIA_SEARCH_EACH` of the
tests makes this work 15 to 20 % more expensive. With `GIULIA_SEARCH_IN_SERVER=1`, as in the run of each night, it searches as often as the servers of the other tests.
"""
get_search_of_large_server() = get(ENV, "GIULIA_SEARCH_IN_SERVER", "") == "1" ? ENV["GIULIA_SEARCH_EACH"] : nothing

"""
Start the server of a folder. Return its process when it is ready. With a seed, each edit gives the same numbers to its new things in each run. `settings` are
those of the compiler. With others than before, the server checks each program again. `search_each` is the count of new values between two searches for free
memory, in the server and in its run processes. `server` is the path of the server, and `errors` gets what it prints about its own faults. With `has_one_processor`, the
server and all its processes use one processor, so one process at a time makes machine code. An `order_seed` above 0 mixes the order in which the server finds its answers.
With `late_code`, a run of the tests waits for a function at its first call when the store has no code for more functions than this number.
"""
function start_new_server(folder; seed = 0, settings = get(ENV, "GIULIA_SETTINGS", ""), search_each = get(ENV, "GIULIA_SEARCH_EACH", nothing),
                          server = get_server_program(), errors = stderr, has_one_processor = false, order_seed = 0, late_code = get(ENV, "GIULIA_LATE_CODE", nothing))
    place = has_one_processor ? `taskset -c $(first(list_processors()))` : ``
    variables = ("GIULIA_SEED" => string(seed), "GIULIA_ORDER_SEED" => string(order_seed), "GIULIA_SETTINGS" => settings, "GIULIA_SEARCH_EACH" => search_each,
                 "GIULIA_LATE_CODE" => late_code === nothing ? nothing : string(late_code))
    process = open(pipeline(addenv(`$place $server start $folder`, variables...); stderr = errors))
    startswith(with_time_limit(() -> readline(process), process), "The server is ready.") || error("the server did not start")
    return process
end

"""
The seed of a server for a round of a random comparison. The new things of the round then have the same long numbers each time. It comes from a copy of `random`, so it changes no other random
part of the round.
"""
draw_server_seed(random) = rand(copy(random), 1:1_000_000)

"The numbers of the processors that this process can use."
function list_processors()
    words = split(only(filter(startswith("Cpus_allowed_list:"), readlines("/proc/self/status"))))[2]
    ranges = [parse.(Int, split(range, "-")) for range in split(words, ",")]
    return reduce(vcat, [collect(first(range):last(range)) for range in ranges])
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
The reads without a row in `readers`, for each record that a state names: the number of the question, and that of the answer that read it. An edit finds an answer only through these rows, so
a store with a missing row can keep the old answer after an edit. The versions of the compiler, of the kinds 3 and 8, and the possible slots of a call, of the kind 52, have no rows.
"""
function list_missing_readers(folder)
    rows = Set((read, reader) for (read, reader) in run_store_query(folder, "SELECT question, reader FROM readers"))
    records = run_store_query(folder, "SELECT DISTINCT question, reads FROM records WHERE number IN (SELECT abs(record) FROM states)")
    reads = ((Int(read), reader) for (reader, bytes) in records for read in reinterpret(Int32, Vector{UInt8}(bytes))[1:2:end] if !(read % 64 in (3, 8, 52)))
    return filter!(!in(rows), unique!(collect(reads)))
end

"""
The parts that things got with a program: the long number of the thing, the part, and its version, or `nothing` when the thing lost it. The first program of a line can
also have rows with the versions of its parent, which are not here. The number of the version of a definition is no part of its text, and `VersionModel.jl` reads it.
"""
read_new_parts(folder, number) = Set(run_store_query(folder, """
    WITH RECURSIVE pieces (line, last) AS (SELECT parents.line, parents.number FROM programs JOIN programs AS parents ON parents.number = programs.parent WHERE programs.number = ?1
        UNION ALL SELECT start_line, start FROM pieces JOIN lines USING (line) WHERE start != 0)
    SELECT (SELECT text FROM texts WHERE number = thing), part,
           CASE WHEN version = 0 THEN NULL WHEN part = ?2 THEN CAST(version AS TEXT) ELSE (SELECT text FROM texts WHERE number = version) END
    FROM changes AS own WHERE program = ?1 AND part <= ?3 AND (line != program OR version IS NOT (SELECT version FROM changes AS old JOIN pieces ON old.line = pieces.line AND old.program <= last
        WHERE old.thing = own.thing AND old.part = own.part ORDER BY old.program DESC LIMIT 1))""", number, Giulia.PART_SHORT_NUMBER, Giulia.PART_KEEPS))

"An answer without the versions of the definitions, which the server in Julia does not number, and which can differ in two stores."
remove_versions(text) = replace(text, r", \"(?:function_|type_)?version\": (?:\d+|\{[^}]*\})" => "")

"The text of an answer of a server in the language."
ask_text(send, arguments...; input = "") = remove_versions(last(send(arguments...; input)))

"Whether two servers in the language give the same text and the same numbers for the branch `main`. The numbers of the programs can differ."
has_same_main(one, other) = all(([], ["--numbers"])) do words
    show(send) = replace(ask_text(send, "show", "main", words...), r"^# program \d+" => "# program")
    return show(one) == show(other)
end

# The names of a list in an answer, and the field with the count of them when they do not fit.
const COUNTED_LISTS = ["callers" => "caller_count", "used" => "used_count", "calls" => "call_count"]

"""
Whether two answers of an edit say the same, when the versions used a part of the limit of the first one, which then has fewer entries. The shorter one of two lists must be the start of the
longer one, with an equal number of entries together with those that `left_out` counts, and the count of the names in a list can stand in its place.
"""
function is_same_in_limit(found::AbstractDict, expected::AbstractDict)
    count_names(entry, list, count) = haskey(entry, list) ? length(entry[list]) : get(entry, count, nothing)
    all(((list, count),) -> count_names(found, list, count) == count_names(expected, list, count), COUNTED_LISTS) || return false
    count_entries(list, name) = name == "open_uses" ? sum(use -> length(use["definitions"]), list; init = 0) : length(list)
    count_all(entry, name) = count_entries(get(entry, name, []), name) + get(get(entry, "left_out", Dict()), name, 0)
    return all(setdiff(union(keys(found), keys(expected)), ["left_out"; first.(COUNTED_LISTS); last.(COUNTED_LISTS)])) do name
        value, other = get(found, name, nothing), get(expected, name, nothing)
        value isa Vector || other isa Vector || return is_same_in_limit(value, other)
        # The number of the definitions in each entry of `open_uses` is a part of the number of all.
        return (name == "definitions" || count_all(found, name) == count_all(expected, name)) && is_same_in_limit(something(value, []), something(other, []))
    end
end
is_same_in_limit(found::Vector, expected::Vector) = all(((value, other),) -> is_same_in_limit(value, other), zip(found, expected))
is_same_in_limit(found, expected) = isequal(found, expected)

"The number of the last program of a branch."
find_branch_program(send, branch) = parse(Int, match(Regex("\"$branch\", \"program\": (\\d+)"), last(send("branches")))[1])

"The long number of the struct with a name that is new in a program."
read_struct_number(folder, program, name) = only(row[1] for row in read_new_parts(folder, program) if startswith(row[1], "~") && row[2] == Giulia.PART_NAME && row[3] == name)

"The number of a question in the store of the server in the language is that of its name, times this, and its kind, as `server/StoredQuestion.gl` says."
const KIND_ROOM = 64

"What the answers in a store read, as pairs of a question and its reader, like the rows of `build_readers`. `condition` chooses the records."
function list_record_reads(folder, condition = "1")
    rows = run_store_query(folder, "SELECT question, reads FROM records WHERE $condition")
    return Set((Int(read), Int(reader)) for (reader, reads) in rows for read in reinterpret(Int32, Vector{UInt8}(reads))[1:2:end])
end

"""
The answer of each question in the newest check of a program in a store of the server in the language, by the text of the name of the question and its kind. The
answer is the newest row of the question in the line of the check.
"""
read_check_answers(folder, program) = Dict(key => last(value) for (key, value) in read_numbered_answers(folder, program))

"The same, each answer with its number in the store before its text."
function read_numbered_answers(folder, program)
    check = only(only(run_store_query(folder, "SELECT MAX(number) FROM checks WHERE program = ?", program)))
    line = Int[]
    while check != 0
        push!(line, check)
        check = only(only(run_store_query(folder, "SELECT parent FROM checks WHERE number = ?", check)))
    end
    newest = Dict{Tuple{String,Int},Tuple{Int,Int,String}}()
    for (question, check, name, number, answer) in run_store_query(folder, """SELECT states.question, states.check_number, names.text, states.answer, answers.text FROM states
            JOIN texts AS names ON names.number = states.question / $KIND_ROOM LEFT JOIN texts AS answers ON answers.number = states.answer
            WHERE states.check_number IN ($(join(line, ", ")))""")
        key = (name, question % KIND_ROOM)
        haskey(newest, key) && first(newest[key]) > check && continue
        newest[key] = (check, number, something(answer, ""))
    end
    return Dict(key => (number, answer) for (key, (_, number, answer)) in newest)
end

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

"The numbers of the processes that hold the lock of SQLite for a write into the store of a folder: a lock of byte 120 of its file `store.sqlite-shm`."
function find_store_writers(folder)
    file = stat(joinpath(folder, "store.sqlite-shm")).inode
    writers = Int[]
    for line in eachline("/proc/locks")
        words = split(line)
        length(words) == 8 && words[2] == "POSIX" && words[4] == "WRITE" && words[7] == "120" &&
            parse(Int, last(split(words[6], ':'))) == file && push!(writers, parse(Int, words[5]))
    end
    return writers
end

"Stop a process with `SIGSTOP`. Return false when it ended before it could stop."
function stop_process(process_id)
    ccall(:kill, Cint, (Cint, Cint), process_id, 19)
    while true
        status = try read("/proc/$process_id/stat", String) catch; return false end
        # The file is empty when the process ends during the read.
        name_end = findlast(')', status)
        name_end === nothing && return false
        state = split(status[name_end+2:end])[1]
        state in ("T", "t") && return true
        state in ("Z", "X") && return false
    end
end

"""
Wait between two looks at the processes of the server, so that a loop sees a process that lives for less than a millisecond. The request task can send its
input. The short sleep gives the core away: on a machine with one free core, the system then wakes the loop while the process works, and a loop that keeps
the core sees nearly no short process.
"""
function pause_look()
    yield()
    Libc.systemsleep(0.00005)
end

"""
Wait for a process at a depth under the server that holds the lock of a write into the store, and send `SIGKILL` to it while it holds the lock. A process
that the loop sees with the lock can have ended its write before the signal, so the loop stops it first, and reads the locks again. Return the process, or
`nothing` when the request task ended.
"""
function kill_first_writer(folder, depth, server, request)
    while !istaskdone(request)
        writers = find_store_writers(folder)
        for process in list_process_tree(server)
            if process.depth == depth && process.id in writers && stop_process(process.id)
                if process.id in find_store_writers(folder)
                    ccall(:kill, Cint, (Cint, Cint), process.id, 9)
                    return process
                end
                ccall(:kill, Cint, (Cint, Cint), process.id, 18)                  # `SIGCONT`
            end
        end
        pause_look()
    end
    return nothing
end

"""
Call a function with a function that sends a command for the branch `main` to both servers, checks that the answers are equal but for the versions, and returns the
answer without them.
"""
function with_both_servers(action)
    with_server(; draw_seed = () -> UInt64(7)) do server
        with_new_server(mktempdir(); seed = 7) do send
            function ask(command, arguments...; input = "")
                expected = ask_server(server, command, "main", arguments...; input)
                code, answer = send(command, "main", arguments...; input)
                text = remove_versions(answer)
                @test (code == 0, hide_numbers(text)) == (expected.is_good, hide_numbers(expected.text))
                return text
            end
            action(ask)
        end
    end
end

"The error output of an executable without the numbers of the calls at its end. They are places in the machine code, so they change with it."
remove_fault_calls(errors) = replace(errors, r"(: made from program \d+ of \S+); calls.*" => s"\1")
