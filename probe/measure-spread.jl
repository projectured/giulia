# The probe of step 1 of the plan `the-system-is-as-good-as-julia-and-a-guard-keeps-each-gain.md`. It answers two questions:
#
# 1. Which numbers of a run are the same in each run, alone and beside the test files? Three kinds of work run many times: the executable of
#    `measure/Fibonacci.gl`, the compiler as an executable, and a fixed list of requests to a server with 10,000 functions. For each kind, the
#    probe gives the range of the instructions in user mode, of the processor time, of the time and of the largest memory, and for the server the
#    memory that it and its holders have alone after the list.
# 2. Does the cost of a round drop the start and the compile, and does the memory of the work drop the memory of the start? `Fibonacci.gl` and
#    `BinaryTree.gl` run in Giulia and in stock Julia with 0, R, 2R and 4R rounds.
#
#   julia --project probe/measure-spread.jl [<runs, 20>] [--fixed-addresses] [--no-load]
#
# Run it in a job with 8 cores and 12 GB. The second half of the runs has the test files beside them, in 3 processes; `--no-load` leaves this half
# out. `--fixed-addresses` starts each counted process without the random addresses of Linux. The probe writes each value into the file
# `measure-spread.tsv` of the current folder.

include(joinpath(dirname(@__DIR__), "test", "Setup.jl"))
load_helpers("NewServerUse", "CompilerExecutable", "Example")

using Statistics: median

# The measures are those of a normal run, without the checks and the many searches of the memory that `Setup.jl` sets for the tests.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_SEARCH_EACH_CHECKS", "GIULIA_MOVE_ALL"))

const PROJECT = dirname(@__DIR__)
const MEASURE_FOLDER = joinpath(PROJECT, "measure")
const COUNTER = joinpath(PROJECT, "build", "process-counts")
const COUNT_ARGUMENT = findfirst(argument -> all(isdigit, argument), ARGS)
const RUN_COUNT = COUNT_ARGUMENT === nothing ? 20 : parse(Int, ARGS[COUNT_ARGUMENT])
const IS_FIXED = "--fixed-addresses" in ARGS
const HAS_LOAD = !("--no-load" in ARGS)
const FUNCTION_COUNT = 10_000
const FIBONACCI_ROUNDS = 2000
const RULE_RUNS = 5
const SIGNAL_USER = 10

# The programs of the second question: the file, the start function, and the count R of the rounds.
const ROUND_PROGRAMS = [("Fibonacci.gl", "run_fibonacci", 2000), ("BinaryTree.gl", "run_binary_tree", 100)]

build_counter() = run(`cc -O2 -Wall -Wextra -o $(mkpath(dirname(COUNTER)) * "/process-counts") $(joinpath(PROJECT, "measure", "ProcessCounts.c"))`)

make_counter_command(path) = IS_FIXED ? `$COUNTER --fixed-addresses $path` : `$COUNTER $path`

"The numbers of a line of the file of the counts, by their names."
function read_counts(line)
    words = split(line)
    return Dict{String,Int}(words[index] => parse(Int, words[index + 1]) for index in 1:2:length(words))
end

"Run a command under the counter. Return what it wrote and the counts at its end."
function count_command(command::Cmd)
    path = tempname()
    output = read(`$(make_counter_command(path)) $command`, String)
    counts = read_counts(last(readlines(path)))
    rm(path)
    counts["status"] == 0 || error("$command ended with the status $(counts["status"])")
    return output, counts
end

"Send a command to a server, and stop when it fails."
function send_checked(folder, arguments...; input = "")
    code, answer = send_command(folder, arguments...; input)
    code == 0 && !occursin("\"error\"", answer) || error("the command $(join(arguments, ' ')) failed: $(first(answer, 2000))")
    return answer
end

"Send an edit of `main`. An edit can make a test fail, so only the number of the new program shows that the edit was stored."
function send_edit(folder, text)
    answer = last(send_command(folder, "set", "main"; input = text))
    occursin(r"^\{\"program\": \d+", answer) || error("an edit was not stored: $(first(answer, 2000))")
    return answer
end

"The text of a program of the measure, with the shared parts, as the store takes it."
make_measure_text(file) = "# group Rounds.gl\n" * read(joinpath(MEASURE_FOLDER, "Rounds.gl"), String) * "\n# group $file\n" *
                          read(joinpath(MEASURE_FOLDER, file), String)

"The command that runs a program of the measure in stock Julia, with the count of its rounds."
function make_julia_command(file, start, rounds)
    code = "include(ARGS[2]); include(ARGS[3]); exit(Base.invokelatest(getfield(Main, Symbol(ARGS[1])), ARGS[4:end]))"
    return `$(Base.julia_cmd()) --startup-file=no -e $code $start $(joinpath(MEASURE_FOLDER, "Rounds.gl")) $(joinpath(MEASURE_FOLDER, file)) $rounds`
end

"Build each executable in a store of its own. Return the paths of the files, and the path of the input of the compiler."
function build_executables(folder)
    server = start_new_server(folder)
    try
        paths = Dict{String,String}()
        for (file, start, _) in ROUND_PROGRAMS
            branch = lowercase(splitext(file)[1])
            send_checked(folder, "branch", branch, "main")
            send_checked(folder, "set", branch; input = make_measure_text(file))
            paths[file] = joinpath(folder, branch)
            send_checked(folder, "build", branch, "$start(Vector{String})", paths[file])
        end
        send_checked(folder, "set", "main"; input = make_store_text())
        paths["compiler"] = joinpath(folder, "compile")
        send_checked(folder, "build", "main", START, paths["compiler"])
        paths["input"] = joinpath(folder, "compiler.gl")
        write(paths["input"], CompilerInJulia.SOURCE)
        return paths
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

"The program with the example and functions until it has `FUNCTION_COUNT`, where each other function reaches `wrap`."
make_large_program() = EXAMPLE * join("function work_$index(x::Int)\n    return $(index < 10 ? "wrap" : "work_$(index ÷ 10)")(x) + $index\nend\n"
                                       for index in 1:FUNCTION_COUNT-8)

"The edit of `wrap` with another limit."
make_edit(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    else\n        return 0\n    end\nend\n"

"Ask the counter for the counts of now, and return the line that it writes as the line `line_number` of its file."
function ask_counts(counter, path, line_number)
    ccall(:kill, Cint, (Cint, Cint), getpid(counter), SIGNAL_USER)
    for _ in 1:2000
        text = isfile(path) ? read(path, String) : ""
        if count(==('\n'), text) >= line_number
            return read_counts(split(text, '\n')[line_number])
        end
        sleep(0.005)
    end
    error("the counter wrote no line")
end

"The memory in kB that a process has alone, without the clean pages of files."
function read_dirty_size(process_id)
    summary = try read("/proc/$process_id/smaps_rollup", String) catch; return 0 end
    return parse(Int, match(r"Private_Dirty: +(\d+) kB", summary)[1])
end

"The fixed list of requests: five edits of `wrap`, which compile it and run the tests that reach it, four queries, and one run of the tests."
function send_fixed_list(folder)
    foreach(index -> send_edit(folder, make_edit(1000 + index)), 1:5)
    for query in (("show", "main", "wrap"), ("uses", "main", "wrap"), ("list", "main"), ("list", "main", "position"))
        send_checked(folder, query...)
    end
    send_command(folder, "test", "main")
end

"""
Start a server under the counter, make a store with `FUNCTION_COUNT` functions and three edits, and count the fixed list of requests. Return the
instructions, the processor time and the time of the list, and the memory that the server and its holders have alone after it.
"""
function count_requests(program)
    mktempdir() do folder
        path = joinpath(folder, "counts")
        command = addenv(`$(make_counter_command(path)) $(get_server_program()) start $folder`, "GIULIA_SEED" => "1")
        counter = open(pipeline(command; stderr))
        try
            startswith(readline(counter), "The server is ready.") || error("the server did not start")
            send_edit(folder, program)
            foreach(index -> send_edit(folder, make_edit(900 + index)), 1:3)
            before = ask_counts(counter, path, 1)
            time = @elapsed send_fixed_list(folder)
            after = ask_counts(counter, path, 2)
            alone = sum(process -> read_dirty_size(process.id), list_process_tree(getpid(counter)))
            return Dict("instructions" => after["instructions"] - before["instructions"],
                        "processor_us" => (after["processor_ns"] - before["processor_ns"]) ÷ 1000, "time_us" => round(Int, 1e6time),
                        "alone_kB" => alone)
        finally
            foreach(process -> ccall(:kill, Cint, (Cint, Cint), process.id, 9), list_process_tree(getpid(counter)))
            wait(counter)
        end
    end
end

"The numbers of an executable at its end."
get_process_numbers(counts) = Dict("instructions" => counts["instructions"], "processor_us" => counts["processor_ns"] ÷ 1000,
                                   "time_us" => counts["time_ns"] ÷ 1000, "largest_kB" => counts["largest_kB"])

const LOAD_IS_STOPPED = Ref(false)
const LOAD_PROCESS = Ref{Any}(nothing)

"Run the test files again and again in 3 processes, until `stop_load` ends them."
function start_load()
    command = `$(Base.julia_cmd()) --startup-file=no --project=$PROJECT $(joinpath(PROJECT, "test", "runtests.jl")) --processes 3`
    return @async while !LOAD_IS_STOPPED[]
        LOAD_PROCESS[] = run(pipeline(command; stdout = devnull, stderr = devnull); wait = false)
        wait(LOAD_PROCESS[])
    end
end

function stop_load(task)
    LOAD_IS_STOPPED[] = true
    process = LOAD_PROCESS[]
    if process !== nothing
        foreach(child -> ccall(:kill, Cint, (Cint, Cint), child.id, 9), list_process_tree(getpid(process)))
        kill(process, Base.SIGKILL)
    end
    wait(task)
end

const ROWS = NamedTuple{(:work, :phase, :run, :quantity, :value, :load),Tuple{String,String,Int,String,Int,Float64}}[]

function add_rows!(work, phase, run, numbers)
    load = Sys.loadavg()[1]
    for (quantity, value) in numbers
        push!(ROWS, (; work, phase, run, quantity, value, load))
    end
end

"Run each kind of work `RUN_COUNT` times. Each output must be the same as the first one."
function measure_spread(phase, paths, program, outputs)
    for run in 1:RUN_COUNT
        output, counts = count_command(`$(paths["Fibonacci.gl"]) $FIBONACCI_ROUNDS`)
        get!(outputs, "fibonacci", output) == output || error("the Fibonacci executable wrote another number")
        add_rows!("Fibonacci executable", phase, run, get_process_numbers(counts))
        output, counts = count_command(`$(paths["compiler"]) $(paths["input"])`)
        get!(outputs, "compiler", output) == output || error("the compiler wrote another text")
        add_rows!("compiler executable", phase, run, get_process_numbers(counts))
        add_rows!("server, fixed list of requests", phase, run, count_requests(program))
        println("  $phase: run $run of $RUN_COUNT, load $(round(Sys.loadavg()[1]; digits = 1))")
        flush(stdout)
    end
end

format_number(number) = replace(string(number), r"(?<=\d)(?=(\d{3})+$)" => ",")

function show_spread()
    println("\n", rpad("work", 34), rpad("phase", 9), rpad("quantity", 14), lpad("median", 17), lpad("least", 17), lpad("largest", 17),
            lpad("range, % of the median", 24), "   load")
    for work in unique(row.work for row in ROWS), phase in unique(row.phase for row in ROWS)
        rows = filter(row -> row.work == work && row.phase == phase, ROWS)
        for quantity in unique(row.quantity for row in rows)
            values = [row.value for row in rows if row.quantity == quantity]
            middle, (least, largest) = median(values), extrema(values)
            loads = extrema(row.load for row in rows)
            println(rpad(work, 34), rpad(phase, 9), rpad(quantity, 14), lpad(format_number(round(Int, middle)), 17), lpad(format_number(least), 17),
                    lpad(format_number(largest), 17), lpad(round(100 * (largest - least) / middle; digits = 4), 24), "   ",
                    round(first(loads); digits = 1), " to ", round(last(loads); digits = 1))
        end
    end
end

"""
The second question. For each program and each system, the medians of `RULE_RUNS` runs with 0, R, 2R and 4R rounds. The cost of a round from R
and 2R must equal the one from 2R and 4R, and the memory of the work must not grow with the rounds. Both systems must write the same number.
"""
function check_round_rules(paths)
    println("\n", rpad("program", 17), rpad("system", 9), rpad("quantity", 14), lpad("a round, R to 2R", 18), lpad("2R to 4R", 14), lpad("start", 16),
            "   memory of the work at R, 2R, 4R, kB")
    for (file, start, rounds) in ROUND_PROGRAMS
        counts, outputs = Dict{Tuple{String,Int},Dict{String,Int}}(), Dict{Tuple{String,Int},String}()
        for count in (0, rounds, 2rounds, 4rounds), system in ("Giulia", "Julia")
            command = system == "Giulia" ? `$(paths[file]) $count` : make_julia_command(file, start, count)
            runs = [count_command(command) for _ in 1:RULE_RUNS]
            outputs[(system, count)] = first(first(runs))
            all(run -> first(run) == first(first(runs)), runs) || error("$file wrote other numbers in $system")
            counts[(system, count)] = Dict(name => round(Int, median([last(run)[name] for run in runs])) for name in keys(last(first(runs))))
            for run in runs
                add_rows!("$file, $count rounds", system, 0, get_process_numbers(last(run)))
            end
        end
        for count in (0, rounds, 2rounds, 4rounds)
            outputs[("Giulia", count)] == outputs[("Julia", count)] || error("$file writes $(outputs[("Giulia", count)]) in Giulia and $(outputs[("Julia", count)]) in Julia")
        end
        for system in ("Giulia", "Julia"), quantity in ("instructions", "processor_ns")
            get_value(count) = counts[(system, count)][quantity]
            first_cost = (get_value(2rounds) - get_value(rounds)) / rounds
            second_cost = (get_value(4rounds) - get_value(2rounds)) / (2rounds)
            start_cost = get_value(rounds) - rounds * first_cost
            memory = [counts[(system, count)]["largest_kB"] - counts[(system, 0)]["largest_kB"] for count in (rounds, 2rounds, 4rounds)]
            println(rpad(file, 17), rpad(system, 9), rpad(quantity, 14), lpad(format_number(round(Int, first_cost)), 18),
                    lpad(format_number(round(Int, second_cost)), 14), lpad(format_number(round(Int, start_cost)), 16), "   ",
                    quantity == "instructions" ? join(format_number.(memory), ", ") : "")
        end
    end
end

function write_rows(path)
    open(path, "w") do file
        println(file, "work\tphase\trun\tquantity\tvalue\tload")
        foreach(row -> println(file, join(values(row), '\t')), ROWS)
    end
end

println("the probe of the spread: $RUN_COUNT runs, ", IS_FIXED ? "fixed addresses" : "random addresses", "; load of the machine ",
        round(Sys.loadavg()[1]; digits = 1), " of ", Sys.CPU_THREADS, " hardware threads")
build_counter()
get_server_program()
mktempdir() do folder
    # The time of one exact run: a new store, the executables, one run of each, and one count of the list of requests.
    program = make_large_program()
    outputs = Dict{String,String}()
    exact_time = @elapsed begin
        paths = build_executables(folder)
        for (file, _, rounds) in ROUND_PROGRAMS, count in (rounds, 2rounds)
            count_command(`$(paths[file]) $count`)
        end
        count_command(`$(paths["compiler"]) $(paths["input"])`)
        count_requests(program)
    end
    println("one exact run takes ", round(exact_time; digits = 1), " s")
    flush(stdout)
    measure_spread("alone", paths, program, outputs)
    if HAS_LOAD
        load = start_load()
        sleep(60)
        try
            measure_spread("beside", paths, program, outputs)
        finally
            stop_load(load)
        end
    end
    check_round_rules(paths)
    show_spread()
    write_rows(joinpath(pwd(), "measure-spread.tsv"))
end
