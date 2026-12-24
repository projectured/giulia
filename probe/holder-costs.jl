# The measures 3, 4 and 5 of plan/done/a-holder-keeps-the-program-of-a-branch.md, and one of its risks. A server with holders and one without get the same
# requests one after the other, so both see the same load. The server must be built first.
#
#   julia --project probe/holder-costs.jl [<folder of the build>]
#
#   3   from the connection of an agent to the first byte of the answer, for a small read and for a request that a copy of the holder refuses at once. The agent
#       waits 20 ms between two requests. The holder comes from the edit that made the whole program, or from the store
#   4   the memory that the copy of a holder for an edit has alone at the first look
#   5   the first read of a new holder, and `show main` without a holder
#   and the reads of a branch while another branch gets edits
using Sockets
using Statistics: median, quantile

const PROJECT = dirname(@__DIR__)
const BUILD = isempty(ARGS) ? joinpath(PROJECT, "build") : ARGS[1]
include(joinpath(PROJECT, "test", "Example.jl"))
const COUNT = 10000 - 8
const LARGE = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n" for index in 1:COUNT)

struct Server
    process::Base.Process
    folder::String
end

function start_server(program, holder_count)
    folder = mktempdir()
    process = open(pipeline(addenv(`$(joinpath(BUILD, "giulia")) start $folder`, "GIULIA_HOLDERS" => holder_count); stderr))
    readline(process)
    server = Server(process, folder)
    startswith(last(ask(server, "set", "main", "--from", "1"; input = program)), '0') || error("the store does not take the program")
    return server
end

function stop_server(server)
    kill(server.process, Base.SIGKILL)
    wait(server.process)
end

"Send a request without the command `giulia`. Return the milliseconds to the first byte of the answer and to its end, and the answer."
function ask(server, arguments...; input = "")
    text = join(argument * '\0' for argument in (arguments..., pwd())) * input
    start = time_ns()
    connection = Sockets.connect(joinpath(server.folder, "socket"))
    write(connection, sizeof(text), -(length(arguments) + 1), text)
    first_byte = read(connection, UInt8)
    first_time = (time_ns() - start) / 1e6
    answer = Char(first_byte) * String(read(connection))
    return first_time, (time_ns() - start) / 1e6, answer
end

function list_children(server)
    id = getpid(server.process)
    return parse.(Int, split(read("/proc/$id/task/$id/children", String)))
end
read_name(process) = strip(try read("/proc/$process/comm", String) catch; "" end)
send_signal(process, signal) = ccall(:kill, Cint, (Cint, Cint), process, signal)
show_times(times) = string(round(median(times); digits = 2), " ms (", round(quantile(times, 0.1); digits = 2), " to ", round(quantile(times, 0.9); digits = 2), ")")
read_load() = first(split(read("/proc/loadavg", String)))

"Kill the holders of a server, and wait until they are gone."
function end_holders(server)
    holders = filter(process -> read_name(process) == "holder", list_children(server))
    foreach(holder -> send_signal(holder, 9), holders)
    while !isdisjoint(holders, list_children(server))
        sleep(0.001)
    end
    sleep(0.05)
end

"The kB that the copy of a holder for an edit has alone at the first look. The copy stops during the look."
function look_at_copy(server, index)
    known = Set(list_children(server))
    edit = @async ask(server, "set", "main"; input = "function work_9999(x::Int)\n    return x - $index\nend\n")
    yield()
    while !istaskdone(edit)
        for process in list_children(server)
            process in known && continue
            send_signal(process, 19)
            text = try read("/proc/$process/smaps_rollup", String) catch; "" end
            send_signal(process, 18)
            fetch(edit)
            sizes = [parse(Int, found[1]) for found in eachmatch(r"Private_(?:Clean|Dirty):\s+(\d+)", text)]
            return isempty(sizes) ? nothing : sum(sizes)
        end
        yield()
    end
    return nothing
end

"The MB that a holder has and that no file has."
function read_holder_memory(server)
    holder = only(filter(process -> read_name(process) == "holder", list_children(server)))
    return parse(Int, match(r"Anonymous:\s+(\d+)", read("/proc/$holder/smaps_rollup", String))[1]) ÷ 1024
end

for (name, program) in (("the example", EXAMPLE), ("10,000 functions", LARGE))
    holding, plain = start_server(program, "8"), start_server(program, "0")
    println("== $name, load $(read_load())")
    for origin in ("the edit", "the store")
        origin == "the store" && end_holders(holding)
        ask(holding, "show", "main", "wrap")
        sleep(0.3)
        for (kind, request) in (("`show main wrap`", ("show", "main", "wrap")), ("a refused `delete`", ("delete", "main", "nobody")))
            times = [(sleep(0.02); (first(ask(holding, request...)), (sleep(0.02); first(ask(plain, request...))))) for _ in 1:100]
            println("3  $kind: with a holder from $origin of $(read_holder_memory(holding)) MB $(show_times(first.(times))), without $(show_times(last.(times))), more: ",
                    round(median(first.(times)) - median(last.(times)); digits = 2), " ms")
        end
    end
    looks = filter(!isnothing, [(sleep(0.02); look_at_copy(holding, index)) for index in 1:30])
    isempty(looks) || println("4  alone at the first look: median $(median(looks)) kB, $(minimum(looks)) to $(maximum(looks)) kB, $(length(looks)) looks")
    starts = map(1:10) do _
        end_holders(holding)
        small = ask(holding, "show", "main", "wrap")[2]
        end_holders(holding)
        (small, ask(holding, "show", "main")[2], ask(holding, "show", "main")[2], ask(plain, "show", "main")[2])
    end
    println("5  the first `show main wrap` of a new holder $(show_times(getindex.(starts, 1))), its first `show main` $(show_times(getindex.(starts, 2))), ",
            "the next one $(show_times(getindex.(starts, 3))); `show main` without a holder $(show_times(getindex.(starts, 4)))")
    ask(holding, "branch", "other", "main")
    ask(holding, "show", "other", "wrap")
    ask(holding, "show", "main", "wrap")
    texts = map(1:200) do index
        ask(holding, "set", "other"; input = "function work_9999(x::Int)\n    return x * $index\nend\n")
        index % 20 == 0 ? ask(holding, "show", "main", "wrap")[2] : NaN
    end
    println("   `show main wrap` after each 20 edits of another branch: ", join((round(time; digits = 1) for time in texts if !isnan(time)), ", "), " ms; the next one ",
            show_times([ask(holding, "show", "main", "wrap")[2] for _ in 1:50]))
    # The branch of the edits has a holder of its own, so the holder of `main` gets no request during them.
    foreach(index -> ask(holding, "set", "other"; input = "function work_9999(x::Int)\n    return x * $index + 1\nend\n"), 1:200)
    println("   the first one after 200 edits: $(round(ask(holding, "show", "main", "wrap")[2]; digits = 1)) ms, load $(read_load())")
    stop_server(holding), stop_server(plain)
end
