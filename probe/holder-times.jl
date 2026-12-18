# The probe of a holder, step 1 of plan/pending/a-holder-keeps-the-program-of-a-branch.md. The server of probe/holder-server.patch keeps the newest program
# of the branch `main`, with each thing and its text, when the variable `GIULIA_PROBE_HOLD` is `main` at its start. Each request then starts from this
# program. The probe measures each request of section 1 of the plan with and without it, in turns, with a program of 10,000 functions. An edit changes the
# newest program, so the server starts again before each request after an edit. Last, the command `probe-chain` makes 100 edits in one copy of a holder,
# as a holder that each edit changes, and gives its memory.
#
# Apply the patch, and build the server with `julia --project server/build.jl` first.
#
#   julia --project probe/holder-times.jl [<functions>] [<samples>]

const PROJECT = dirname(Base.active_project())
include(joinpath(PROJECT, "test", "Example.jl"))

const FUNCTION_COUNT = length(ARGS) >= 1 ? parse(Int, ARGS[1]) : 10000
const SAMPLE_COUNT = length(ARGS) >= 2 ? parse(Int, ARGS[2]) : 20

"Start a server for a folder, with a holder of `main` or without it. Return the process and the time until it is ready."
function start_server(folder, is_holder)
    command = addenv(`$(joinpath(PROJECT, "build", "giulia")) start $folder`, "GIULIA_PROBE_HOLD" => is_holder ? "main" : "")
    local process
    time = @elapsed begin
        process = open(pipeline(command; stderr))
        readline(process)
    end
    return process, time
end

function stop_server(process)
    kill(process, Base.SIGKILL)
    wait(process)
end

function with_server(action, folder, is_holder)
    process, time = start_server(folder, is_holder)
    try
        return action(time)
    finally
        stop_server(process)
    end
end

function run_command(folder, arguments...; input = "")
    answer = IOBuffer()
    run(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) $(collect(arguments))`); stdin = IOBuffer(input), stdout = answer))
    return String(take!(answer))
end

# The number of the newest program of `main` in each store. A new store has the program 1.
const PROGRAM_NUMBERS = Dict{String,String}()

function edit_program(folder, command, parameters...; input = "")
    answer = run_command(folder, command, "main", "--from", get(PROGRAM_NUMBERS, folder, "1"), parameters...; input)
    found = match(r"^\{\"program\": (\d+)", answer)
    found === nothing && error(first(answer, 1000))
    PROGRAM_NUMBERS[folder] = found[1]
    return answer
end

# Each edit gets a limit that no edit before had, so that each one changes the program.
const LIMITS = Ref(100)
next_limit() = (LIMITS[] += 1)
make_edit(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    else\n        return 0\n    end\nend\n"

"The programs of test/run-measures.jl: `advance` reaches each function, or each function reaches `wrap`."
function make_large_programs()
    count = FUNCTION_COUNT - 8
    calls(index) = join((" + work_$next(x)" for next in (2index, 2index + 1) if next <= count))
    tree = join("function work_$index(x::Int)\n    return x + $index$(calls(index))\nend\n" for index in 1:count)
    advance = "State(wrap(state.position + state.speed), state.speed)"
    reaching = replace(EXAMPLE, advance => "State(wrap(state.position + state.speed + 0 * work_1(1)), state.speed)") * tree
    callers = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n" for index in 1:count)
    return reaching, callers
end

function make_store(program)
    folder = mktempdir()
    with_server(folder, false) do _
        edit_program(folder, "set"; input = program)
    end
    return folder
end

get_median(values) = sort(values)[cld(length(values), 2)]
show_times(values) = string(round(1000get_median(values); digits = 1), " ms (", round(1000minimum(values); digits = 1), " to ",
                            round(1000maximum(values); digits = 1), ")")

function report(name, times, limit)
    held, alone = times
    println(rpad(name, 44), "holder ", rpad(show_times(held), 30), "without ", rpad(show_times(alone), 30), "limit ", limit)
    flush(stdout)
end

"Measure a request many times, with a holder and without it in turns. `prepare` runs first, with a server of its own; then a new server answers the request."
function measure_in_turns(request, folder; prepare = nothing)
    times = (Float64[], Float64[])
    for sample in 1:SAMPLE_COUNT+1, is_holder in (true, false)
        prepare === nothing || with_server(_ -> prepare(sample), folder, false)
        time = with_server(_ -> request(sample), folder, is_holder)
        sample > 1 && push!(times[is_holder ? 1 : 2], time)
    end
    return times
end

println("load of the machine: ", round(Sys.loadavg()[1]; digits = 1), " of ", Sys.CPU_THREADS, " hardware threads; $FUNCTION_COUNT functions, $SAMPLE_COUNT samples")
reaching, callers = make_large_programs()

"""
Edits of `wrap` one after the other with one start of the server. With a holder, the copy of each edit becomes the holder of the next one. Return the time of the
first edit, and the times of the others.
"""
function measure_edit_chain(folder, is_holder)
    with_server(folder, is_holder) do _
        times = [@elapsed(edit_program(folder, "set"; input = make_edit(next_limit()))) for _ in 0:SAMPLE_COUNT]
        return first(times), times[2:end]
    end
end

# The steady state of an edit: as a copy of a holder that the edit before made.
folder = make_store(callers)
chain_times = (Float64[], Float64[])
first_times = (Float64[], Float64[])
for round in 1:3, is_holder in (true, false)
    first_time, times = measure_edit_chain(folder, is_holder)
    push!(first_times[is_holder ? 1 : 2], first_time)
    append!(chain_times[is_holder ? 1 : 2], times)
end
report("the first edit of `wrap` after a start", first_times, "")
report("each other edit of `wrap`, all others reach it", chain_times, "25 ms")
get(ENV, "ONLY", "") == "edits" && exit(0)

# The queries do not change the program, so one server answers five of each.
folder = make_store(callers)
queries = [("show", "main"), ("show", "main", "wrap"), ("uses", "main", "wrap"), ("list", "main"), ("list", "main", "--in", "main.gl"), ("list", "main", "position")]
query_times = Dict(query => (Float64[], Float64[]) for query in queries)
start_times = (Float64[], Float64[])
for block in 1:cld(SAMPLE_COUNT, 5)+1, is_holder in (true, false)
    with_server(folder, is_holder) do start_time
        block > 1 && push!(start_times[is_holder ? 1 : 2], start_time)
        for query in queries, _ in 1:5
            time = @elapsed answer = run_command(folder, query...)
            occursin("\"error\"", answer) && error("$query: $(first(answer, 500))")
            block > 1 && push!(query_times[query][is_holder ? 1 : 2], time)
        end
    end
end
report("the start of the server", start_times, "the time of `show main` now")
for query in queries
    report(join(query, ' '), query_times[query], startswith(query[1], "list") ? "10 ms" : "")
end

edit_times = measure_in_turns(sample -> @elapsed(edit_program(folder, "set"; input = make_edit(next_limit()))), folder)
report("an edit of `wrap`, all others reach it", edit_times, "100 ms")

whole_times = measure_in_turns(folder) do sample
    text = run_command(folder, "show", "main")
    changed = replace(text, r"if position < \d+" => "if position < $(next_limit())"; count = 1)
    return @elapsed edit_program(folder, "set", "--whole"; input = changed)
end
report("set --whole, all others reach `wrap`", whole_times, "250 ms")

folder = make_store(reaching)
report_times = measure_in_turns(folder; prepare = sample -> (edit_program(folder, "set"; input = make_edit(next_limit()));
                                                             edit_program(folder, "set"; input = make_edit(-next_limit())))) do _
    @elapsed begin
        answer = run_command(folder, "explain", "main", "test_advance()")
        occursin("\"first_difference\": {\"call\": \"wrap(", answer) || error("a report names another call: $(first(answer, 500))")
    end
end
report("the report, `advance` reaches all", report_times, "100 ms")

files = mktempdir()
save_times = measure_in_turns(folder; prepare = sample -> edit_program(folder, "set"; input = make_edit(next_limit()))) do _
    @elapsed begin
        answer = run_command(folder, "save", "main", files)
        occursin("\"error\"", answer) && error("save: $(first(answer, 500))")
    end
end
report("save after an edit, `advance` reaches all", save_times, "50 ms")

"The sizes in kB of a part of the answer of `probe-chain`."
function read_sizes(part)
    sizes = Dict{String,Int}()
    for found in eachmatch(r"^(\w+):\s+(\d+) kB"m, part)
        sizes[found[1]] = parse(Int, found[2])
    end
    return sizes
end

for (name, program) in ("all others reach `wrap`" => callers, "`advance` reaches all" => reaching)
    chain_folder = make_store(program)
    answer = with_server(_ -> run_command(chain_folder, "probe-chain", "main", "100"), chain_folder, true)
    parts = split(answer, r"^== "m; keepempty = false)
    length(parts) == 4 || error("probe-chain: $(first(answer, 1000))")
    println("memory of a holder that 100 edits changed, $name:")
    for part in parts
        count = first(split(part, '\n'))
        sizes = read_sizes(part)
        println("   after ", lpad(count, 3), " edits: Rss ", lpad(sizes["Rss"] ÷ 1024, 5), " MB, of it anonymous ", lpad(sizes["Anonymous"] ÷ 1024, 5),
                " MB, written by this process ", lpad((sizes["Private_Dirty"]) ÷ 1024, 5), " MB")
    end
end
