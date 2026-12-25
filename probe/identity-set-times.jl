# The time of one `push!` or `in` of the `IdSet` of the library, beside the one of stock Julia, with keys of an exact type and with keys whose type only the run
# knows. The probe of the design is `identity-set.jl`. Run it on a quiet machine, in the folder of the repository, with the server of the tests in `build/`:
#
#   julia --project --threads auto server/build.jl
#   julia --startup-file=no probe/identity-set-times.jl <folder for the store>
#
# One round puts 10,000 objects into a new set and asks for each one. An executable measures its rounds itself. In a test, the time is the difference of two
# commands, one with 100 rounds more than the other. Each number is the least of 6. The memory of a set is the difference of the largest memory of two runs,
# with 1,000,000 objects and with a set of them too. It has the arrays that each growth left behind, until the next search of the memory.
include(joinpath(dirname(@__DIR__), "test", "InstanceUse.jl"))        # read_json_answer

const PROGRAM = """
abstract type Thing end

mutable struct Node <: Thing
    value::Int
end

function make_nodes(nodes::Vector{T})::Vector{T} where {T}
    for value in 1:10000
        push!(nodes, Node(value))
    end
    return nodes
end

function run_rounds(nodes::Vector{T}, rounds::Int)::Int where {T}
    found = 0
    for round in 1:rounds
        set = IdSet{T}()
        for node in nodes
            push!(set, node)
        end
        for node in nodes
            if node in set
                found = found + 1
            end
        end
    end
    return found
end
"""
const MAIN = """
function measure(nodes::Vector{T})::Int where {T}
    least = 1000000000000
    for turn in 1:6
        start = time_ns()
        found = run_rounds(nodes, 20)
        seconds = Int(time_ns() - start)
        if found == 200000 && seconds < least
            least = seconds
        end
    end
    return least ÷ 400000
end

function count_kept(count::Int, has_set::Bool)::Int
    nodes = Thing[]
    for value in 1:count
        push!(nodes, Node(value))
    end
    set = IdSet{Thing}()
    if has_set
        for node in nodes
            push!(set, node)
        end
    end
    return length(nodes) + length(set)
end

function main(arguments::Vector{String})::Int
    if length(arguments) == 1
        println(count_kept(1000000, arguments[1] == "set"))
        return 0
    end
    println(measure(make_nodes(Node[])), " ", measure(make_nodes(Thing[])))
    return 0
end
"""
"A test with a number of rounds. The number of the turn makes each test a new one, so that it runs."
write_test(kind, rounds, turn) = "function test_rounds()\n    return run_rounds(make_nodes($kind[]), $rounds) + $turn == $(10000 * rounds + turn)\nend\n"

function run_probe(send, folder)
    space = Module(:Times)
    Base.include_string(space, PROGRAM * MAIN)
    print("ns in stock Julia, with an exact type and with an open type: ")
    Base.invokelatest(Base.invokelatest(getglobal, space, :main), String[])
    make_branch(name, text) = (number = send("branch", name, "library")["program"]; send("set", name, "--from", string(number), "--all"; input = text))
    answer = make_branch("times", PROGRAM * MAIN)
    isempty(answer["errors"]) || error(string(answer["errors"]))
    path = joinpath(folder, "identity-set-times")
    haskey(send("build", "times", "main(Vector{String})", path), "size") || error("no executable")
    print("ns in an executable of Giulia: ", read(`$path`, String))
    function measure_memory(command)
        largest = map(("none", "set")) do argument
            minimum(1:3) do _
                errors = IOBuffer()
                read(pipeline(`/usr/bin/time -f %M $command $argument`; stderr = errors), String)
                parse(Int, last(split(String(take!(errors)))))
            end
        end
        return round(1024 * (largest[2] - largest[1]) / 1e6; digits = 1)
    end
    source = joinpath(folder, "identity-set-times.jl")
    write(source, PROGRAM * MAIN * "main(ARGS)\n")
    in_julia, in_giulia = measure_memory(`$(Base.julia_cmd()) --startup-file=no $source`), measure_memory(`$path`)
    println("bytes for each key of a set with 1,000,000 keys: stock Julia ", in_julia, ", an executable of Giulia ", in_giulia)
    times = map(("Node", "Thing")) do kind
        seconds = map((1, 101)) do rounds
            minimum(1:6) do turn
                seconds = @elapsed answer = make_branch("times-$kind-$rounds-$turn", PROGRAM * write_test(kind, rounds, turn))
                answer["tests"]["passed"] == 1 || error(string(answer))
                seconds
            end
        end
        round(Int, 1e9 * (seconds[2] - seconds[1]) / 2e6)
    end
    println("ns in a test of Giulia: ", join(times, " "))
end

function with_server(action, folder)
    root = dirname(@__DIR__); store = joinpath(folder, "store"); mkpath(folder)
    isdir(store) && error("the folder $folder has a store; give a new folder")
    server = open(Cmd(`$(joinpath(root, "build", "giulia")) start $store`; dir = root))
    try
        startswith(readline(server), "The server is ready.") || error("the server did not start")
        function send(arguments...; input = "")
            output = IOBuffer()
            process = run(pipeline(ignorestatus(`$(joinpath(store, "giulia")) $(collect(String, arguments))`); stdin = IOBuffer(input), stdout = output))
            return read_json_answer((process.exitcode, String(take!(output))))
        end
        send("load", joinpath(root, "library"), "library")
        return action(send, folder)
    finally
        kill(server); wait(server)
    end
end

with_server(run_probe, only(ARGS))
