# The profiles of steps 1 and 2 of plan/pending/a-holder-keeps-the-program-of-a-branch.md: requests as copies of the holder of probe/holder-server.patch, with perf. Each
# request has a new start of the server, so that it is a new copy of a new holder. The server must be built with frame pointers into the folder `BUILD`,
# with the patch applied: the LLVM text of each function has `"frame-pointer"="all"` in its group of attributes. With `HOLDER=""` the requests are those of the server without a holder.
#
#   BUILD=<folder> julia --project probe/holder-profile.jl <case> <samples>       the cases: save, report, list, edit, whole, chain
const PROJECT = dirname(@__DIR__)
const S = mktempdir()
mkpath(joinpath(S, "saved"))
const BUILD = ENV["BUILD"]
include(joinpath(PROJECT, "test/Example.jl"))
const COUNT = 10000 - 8
const CASE = ARGS[1]
const SAMPLES = parse(Int, ARGS[2])
const IS_HOLDER = get(ENV, "HOLDER", "main")

function run_command(folder, arguments...; input = "")
    answer = IOBuffer()
    run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(arguments))`); stdin = IOBuffer(input), stdout = answer))
    return String(take!(answer))
end
const NUMBERS = Dict{String,String}()
function edit(folder, parameters...; input = "")
    answer = run_command(folder, "set", "main", "--from", get(NUMBERS, folder, "1"), parameters...; input)
    found = match(r"^\{\"program\": (\d+)", answer)
    found === nothing && error(first(answer, 1000))
    NUMBERS[folder] = found[1]
    return answer
end
make_edit(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    else\n        return 0\n    end\nend\n"
calls(index) = join((" + work_$next(x)" for next in (2index, 2index + 1) if next <= COUNT))
const REACHING = replace(EXAMPLE, "State(wrap(state.position + state.speed), state.speed)" => "State(wrap(state.position + state.speed + 0 * work_1(1)), state.speed)") *
                 join("function work_$index(x::Int)\n    return x + $index$(calls(index))\nend\n" for index in 1:COUNT)
const CALLERS = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n" for index in 1:COUNT)

function start_server(folder, holder)
    server = open(pipeline(addenv(`$(joinpath(BUILD, "giulia")) start $folder`, "GIULIA_PROBE_HOLD" => holder); stderr))
    readline(server)
    return server
end
function stop_server(server)
    kill(server, Base.SIGKILL)
    wait(server)
end
read_rss(pid) = (found = match(r"VmRSS:\s+(\d+)", read("/proc/$pid/status", String)); found === nothing ? 0 : parse(Int, found[1]))
"The child of the server with the most memory: the holder, or the server itself without one."
function find_holder(server)
    pid = getpid(server)
    IS_HOLDER == "" && return pid
    children = parse.(Int, split(read("/proc/$pid/task/$pid/children", String)))
    return argmax(read_rss, children)
end

"The function of each offset of the code file: the sorted starts, and the name of each one."
function read_code_table()
    table = reinterpret(Int, read(joinpath(BUILD, "seed/table")))
    names = Dict{Int,String}()
    for line in eachline(joinpath(BUILD, "slots"))
        number, name = split(line, ' '; limit = 2)
        names[parse(Int, number)] = name
    end
    count = table[2]
    starts = Pair{Int,String}[]
    for index in 1:count
        slot, offset = table[8 + 2index - 1], table[8 + 2index]
        push!(starts, offset => get(names, slot, "slot $slot"))
    end
    push!(starts, table[5] => "(caller of make_state)", table[7] => "(caller of advance)")
    return sort!(starts; by = first)
end

function find_function(starts, offset)
    index = searchsortedlast(first.(starts), offset)
    return index == 0 ? "(before the first function)" : last(starts[index])
end


folder = mktempdir()
server = start_server(folder, "")
edit(folder; input = CASE in ("save", "report") ? REACHING : CALLERS)
foreach(index -> edit(folder; input = make_edit(500 + index)), 1:3)
stop_server(server)
const DATA = String[]
total = 0.0
# The case `chain`: edits one after the other with one start of the server, as copies of the holder that the edit before made. The first edit is not measured.
if CASE == "chain"
    server = start_server(folder, IS_HOLDER)
    edit(folder; input = make_edit(4000))
    sleep(0.3)
    data = joinpath(S, "perf-chain.data")
    push!(DATA, data)
    perf = run(pipeline(`perf record -F 5000 -g -p $(find_holder(server)) -o $data`; stdout = devnull, stderr = devnull); wait = false)
    sleep(1)
    total = @elapsed foreach(sample -> edit(folder; input = make_edit(4000 + sample)), 1:SAMPLES)
    sleep(0.3)
    kill(perf, Base.SIGINT)
    wait(perf)
    stop_server(server)
end
for sample in (CASE == "chain" ? (1:0) : (1:SAMPLES))
    global total
    if CASE in ("save", "report")
        server = start_server(folder, "")
        edit(folder; input = make_edit(1000 + sample))
        CASE == "report" && edit(folder; input = make_edit(-sample))
        stop_server(server)
    end
    server = start_server(folder, IS_HOLDER)
    whole = CASE == "whole" ? run_command(folder, "show", "main") : ""
    data = joinpath(S, "perf-$CASE-$sample.data")
    push!(DATA, data)
    perf = run(pipeline(`perf record -F 5000 -g -p $(find_holder(server)) -o $data`; stdout = devnull, stderr = devnull); wait = false)
    sleep(1)
    total += @elapsed begin
        if CASE == "save"
            run_command(folder, "save", "main", joinpath(S, "saved"))
        elseif CASE == "report"
            run_command(folder, "explain", "main", "test_advance()")
        elseif CASE == "list"
            run_command(folder, "list", "main", "position")
        elseif CASE == "whole"
            edit(folder, "--whole"; input = replace(whole, r"if position < \d+" => "if position < $(2000 + sample)"; count = 1))
        else
            edit(folder; input = make_edit(3000 + sample))
        end
    end
    sleep(0.3)
    kill(perf, Base.SIGINT)
    wait(perf)
    stop_server(server)
end
println("$SAMPLES requests of $CASE, holder \"$IS_HOLDER\": ", round(1000total / SAMPLES; digits = 1), " ms each")
function analyze()
    starts = read_code_table()
    describe(sym, dso) = occursin("seed/code+0x", dso) ? find_function(starts, parse(Int, match(r"\+0x([0-9a-f]+)", dso)[1]; base = 16)) :
                         occursin("kernel", dso) ? "(kernel)" : occursin("libsqlite3", dso) ? "sqlite: $(replace(sym, r"\+0x[0-9a-f]+$" => ""))" :
                         "$(basename(first(split(dso, '+'))))): $(replace(sym, r"\+0x[0-9a-f]+$" => ""))"
    selfs, inclusive, groups, forks = Dict{String,Int}(), Dict{String,Int}(), Dict{String,Int}(), Dict{String,Int}()
    sample_count = 0
    frames = String[]
    function add_sample!()
        isempty(frames) && return
        sample_count += 1
        leaf = frames[1]
        selfs[leaf] = get(selfs, leaf, 0) + 1
        group = startswith(leaf, "(kernel)") ? "kernel" : startswith(leaf, "sqlite") ? "sqlite" : occursin("): ", leaf) ? first(split(leaf, ')')) : "server code"
        groups[group] = get(groups, group, 0) + 1
        for name in unique(frames)
            inclusive[name] = get(inclusive, name, 0) + 1
        end
        place = findfirst(frame -> occursin("_Fork", frame), frames)
        if place !== nothing
            callers = filter(frame -> !occursin("): ", frame) && frame != "(kernel)", frames[place:end])
            key = join(first(callers, 3), " < ")
            forks[key] = get(forks, key, 0) + 1
        end
        empty!(frames)
    end
    for data in DATA, line in eachline(`perf script -i $data -F pid,ip,sym,dso,dsoff`)
        found = match(r"^\s+[0-9a-f]+ (.*) \((.*)\)$", line)
        if found === nothing
            add_sample!()
        else
            push!(frames, describe(found[1], found[2]))
        end
    end
    add_sample!()
    share(count) = lpad(round(100count / sample_count; digits = 1), 6) * " %"
    println("$sample_count samples; by group of the leaf:")
    foreach(((name, count),) -> println("  ", rpad(name, 40), share(count)), sort!(collect(groups); by = pair -> -last(pair)))
    println("self, the leaf frame:")
    foreach(((name, count),) -> println("  ", rpad(first(name, 90), 92), share(count)), sort!(collect(selfs); by = pair -> -last(pair))[1:min(30, length(selfs))])
    println("on the stack:")
    foreach(((name, count),) -> println("  ", rpad(first(name, 90), 92), share(count)), sort!(collect(inclusive); by = pair -> -last(pair))[1:min(70, length(inclusive))])
    println("the callers of fork:")
    foreach(((name, count),) -> println("  ", rpad(first(name, 140), 142), share(count)), sort!(collect(forks); by = pair -> -last(pair))[1:min(15, length(forks))])
end
analyze()
