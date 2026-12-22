# The probe of step 1 of the plan `the-tests-stay-short-and-github-does-the-heavy-work.md`. It answers two questions:
#
# 1. Which unit counts the cost of a test file with the same number in each run, alone and beside other work: the instructions in user mode, or
#    the processor time?
# 2. How much test work is there today: the cost and the time of each test file, of all of them, and of a round of each random comparison?
#
#   julia --project probe/test-cost-spread.jl together <runs>   all test files in 8 processes, as `runtests.jl` runs them
#   julia --project probe/test-cost-spread.jl beside <runs>     the same, while all test files run again and again in 3 processes more
#   julia --project probe/test-cost-spread.jl alone <runs>      each test file alone, one after the other
#   julia --project probe/test-cost-spread.jl sorted <runs>     all test files in 8 processes, the file with the longest measured time first
#   julia --project probe/test-cost-spread.jl comparisons       each kind of random comparison, with 4 and with 8 rounds in 4 processes
#   julia --project probe/test-cost-spread.jl report            the tables for the plan
#
# A trial names some test files after the count of runs, for example `together 1 NamesTest RequestTest`.
#
# `perf stat` counts a test file with each process that the file starts and that ends before it. Each run adds a line for each file, and a
# line for the whole run, to the file `test-cost-spread.tsv` of the current folder. A line also has the cores of the machine that were busy while
# the file or the run ran, with the work of other sessions.

include(joinpath(dirname(@__DIR__), "test", "Workers.jl"))
include(joinpath(dirname(@__DIR__), "test", "TestFiles.jl"))

const PROJECT = dirname(@__DIR__)
const VALUES_PATH = abspath("test-cost-spread.tsv")
const COLUMNS = ["mode", "run", "name", "seconds", "instructions", "processor_ms", "busy_cores", "fault"]
# A file gets more time than `runtests.jl` gives it, so that a slow run still gives its counts.
const TIME_LIMIT, MEMORY_LIMIT = 180, 3 * 2^30
const LOAD_PROCESSES = 3
const COMPARISON_PROCESSES = 4
const KINDS = [found[1] for found in eachmatch(r"^    \"(\w+)\" => \(\""m, read(joinpath(PROJECT, "test", "run-comparisons.jl"), String))]

"""
A command that runs `command` under `perf stat`. It writes into `path` the instructions in user mode and the processor time of the command and of
each process that the command starts and that ends before it.
"""
make_counted_command(command::Cmd, path) =
    Cmd(`perf stat --no-big-num -x , -o $path -e instructions:u,task-clock -- $(command.exec)`; env = command.env, dir = command.dir)

"The instructions in user mode and the processor time in ms that `perf stat` wrote into `path`. A value that it did not write is `missing`."
function read_counts(path)
    counts = Dict{String,Float64}()
    for line in (isfile(path) ? readlines(path) : String[])
        fields = split(line, ',')
        length(fields) >= 3 || continue
        value = tryparse(Float64, fields[1])
        value === nothing || (counts[fields[3]] = value)
    end
    return (; instructions = round_count(get(counts, "instructions:u", missing)), processor_ms = round_count(get(counts, "task-clock", missing)))
end

round_count(value) = value === missing ? missing : round(Int, value)

"The ticks in which the processors of the machine were busy, and the ticks of all of them, from the first line of `/proc/stat`."
function read_processor_ticks()
    ticks = parse.(Int, split(readline("/proc/stat"))[2:9])
    return (; busy = sum(ticks) - ticks[4] - ticks[5], all = sum(ticks))
end

"How many cores of the machine were busy between two reads of `read_processor_ticks`, on average."
compute_busy_cores(before, after) = round(Sys.CPU_THREADS * (after.busy - before.busy) / max(1, after.all - before.all); digits = 1)

"Add lines to the file of the values."
function write_values(lines)
    is_new = !isfile(VALUES_PATH)
    open(VALUES_PATH, "a") do file
        is_new && println(file, join(COLUMNS, '\t'))
        foreach(line -> println(file, join(line, '\t')), lines)
    end
end

"Run the test files `names` in `process_count` processes at the same time, each one under `perf stat`. Write a line for each file and one for the run."
function run_counted_files(mode, run_name, names, process_count)
    folder = mktempdir()
    jobs = map(names) do name
        job = make_test_job(name, joinpath(folder, "$name.report"))
        return Job(name, make_counted_command(job.command, joinpath(folder, "$name.counts")))
    end
    start, ticks = time(), read_processor_ticks()
    lines = asyncmap(jobs; ntasks = process_count) do job
        file_ticks = read_processor_ticks()
        result = run_job(job; time_limit = TIME_LIMIT, memory_limit = MEMORY_LIMIT)
        counts = read_counts(joinpath(folder, "$(job.name).counts"))
        line = Any[mode, run_name, job.name, round(result.time; digits = 2), counts.instructions, counts.processor_ms,
                   compute_busy_cores(file_ticks, read_processor_ticks()), result.fault]
        println(join(line, '\t'))
        return line
    end
    busy_cores = compute_busy_cores(ticks, read_processor_ticks())
    whole = Any[mode, run_name, "all", round(time() - start; digits = 2), sum(line -> line[5], lines), sum(line -> line[6], lines), busy_cores,
                count(line -> !isempty(line[8]), lines)]
    println(join(whole, '\t'))
    write_values([lines; [whole]])
end

"""
The test files `names`, the file with the longest median time in 8 processes first. The times come from the runs `together` and `beside` in the
file of the values. A file without such a time goes last.
"""
function sort_by_measured_time(names)
    values = filter(value -> value.mode in ("together", "beside") && value.fault == "", read_values())
    measured_time(name) = (times = [value.seconds for value in values if value.name == name]; isempty(times) ? 0.0 : compute_median(times))
    return sort(names; by = measured_time, rev = true)
end

"Run all test files again and again in `LOAD_PROCESSES` processes, until `stop_load` ends this work."
function start_load()
    is_done, current = Ref(false), Ref{Any}(nothing)
    command = `$(make_julia_command(PROJECT)) $(joinpath(PROJECT, "test", "runtests.jl")) --processes $LOAD_PROCESSES`
    task = @async while !is_done[]
        current[] = run(pipeline(ignorestatus(command); stdout = devnull, stderr = devnull); wait = false)
        wait(current[])
    end
    return (; is_done, current, task)
end

"End the work of `start_load`. The processes of the test files see the end of their input, and end their groups."
function stop_load((; is_done, current, task))
    is_done[] = true
    current[] === nothing || kill(current[])
    wait(task)
end

"Run each kind of random comparison with 4 and with 8 rounds. The difference of the two runs is the cost of one round in each process."
function run_comparisons()
    folder = mktempdir()
    for kind in KINDS, rounds in (COMPARISON_PROCESSES, 2 * COMPARISON_PROCESSES)
        counts_path = joinpath(folder, "$kind-$rounds.counts")
        command = `$(make_julia_command(PROJECT)) $(joinpath(PROJECT, "test", "run-comparisons.jl")) $kind $rounds --processes $COMPARISON_PROCESSES`
        ticks = read_processor_ticks()
        result = run_job(Job("$kind $rounds", make_counted_command(command, counts_path)); time_limit = 1800, memory_limit = 8 * 2^30)
        counts = read_counts(counts_path)
        line = Any["comparisons", rounds, kind, round(result.time; digits = 2), counts.instructions, counts.processor_ms,
                   compute_busy_cores(ticks, read_processor_ticks()), result.fault]
        println(join(line, '\t'))
        write_values([line])
    end
end

compute_median(values) = (sorted = sort(values); count = length(sorted); isodd(count) ? sorted[(count+1)÷2] : (sorted[count÷2] + sorted[count÷2+1]) / 2)

"The range of the values, as a share of their median, in percent."
compute_range(values) = length(values) < 2 ? missing : round(100 * (maximum(values) - minimum(values)) / compute_median(values); digits = 2)

format_number(number::Real; digits = 1) = replace(string(round(number; digits)), r"(?<=\d)(?=(\d{3})+(\.|$))" => ",")
format_number(::Missing; options...) = "–"

"The lines of the file of the values, with numbers in place of texts."
function read_values()
    rows = [split(line, '\t') for line in readlines(VALUES_PATH)[2:end]]
    to_number(text) = something(tryparse(Float64, text), missing)
    return [(; mode = row[1], run = row[2], name = row[3], seconds = to_number(row[4]), instructions = to_number(row[5]),
             processor_ms = to_number(row[6]), busy_cores = to_number(row[7]), fault = row[8]) for row in rows]
end

"Print the tables for the plan."
function show_report()
    values = read_values()
    runs = filter(value -> value.name == "all", values)
    # The cores of a run, and the cores of the other work on the machine.
    own_cores(run) = run.processor_ms / 1000 / run.seconds
    println("## The runs of all files\n")
    println("| Mode | Run | Time s | Instructions G | Processor s | Own cores | Other cores | Files that did not pass |\n|---|---|---|---|---|---|---|---|")
    for run in runs
        println("| $(run.mode) | $(run.run) | $(format_number(run.seconds)) | $(format_number(run.instructions / 1e9)) | ",
                "$(format_number(run.processor_ms / 1000)) | $(format_number(own_cores(run))) | $(format_number(run.busy_cores - own_cores(run))) | ",
                "$(run.fault) |")
    end
    println("\n## The range of the sum of all files, in percent of its median\n")
    println("| Runs | Count | Instructions | Processor time | Time |\n|---|---|---|---|---|")
    for (label, modes) in (("together", ["together"]), ("beside", ["beside"]), ("alone", ["alone"]), ("sorted", ["sorted"]),
                           ("all modes", ["together", "beside", "alone", "sorted"]))
        chosen = filter(run -> run.mode in modes, runs)
        isempty(chosen) && continue
        println("| $label | $(length(chosen)) | $(compute_range(getfield.(chosen, :instructions))) | $(compute_range(getfield.(chosen, :processor_ms))) | ",
                "$(compute_range(getfield.(chosen, :seconds))) |")
    end
    files = filter(value -> value.mode in ("together", "beside", "alone") && value.name in TEST_FILES && value.fault == "", values)
    println("\n## Each file that passed: the median, and the range in percent of the median\n")
    println("| File | Time alone s | Time in 8 processes s | Instructions G | Range alone | Range in 8 | Range beside | Range of all | ",
            "Processor s | Range alone | Range in 8 | Range beside | Range of all |\n|", "---|"^13)
    ranges = Dict(:instructions => Float64[], :processor_ms => Float64[])
    total = compute_median(getfield.(any(run -> run.mode == "together", runs) ? filter(run -> run.mode == "together", runs) : runs, :instructions))
    for name in TEST_FILES
        of_file = filter(value -> value.name == name, files)
        isempty(of_file) && continue
        select(mode, field) = getfield.(filter(value -> value.mode == mode, of_file), field)
        cells = String[]
        for field in (:instructions, :processor_ms)
            push!(cells, format_number(compute_median(getfield.(of_file, field)) / (field == :instructions ? 1e9 : 1000); digits = 2))
            for mode in ("alone", "together", "beside")
                push!(cells, string(isempty(select(mode, field)) ? "–" : compute_range(select(mode, field))))
            end
            all_range = compute_range(getfield.(of_file, field))
            push!(cells, string(all_range))
            # The range of a file counts for the choice of the unit when the file has at least 1 % of all instructions.
            all_range === missing || compute_median(getfield.(of_file, :instructions)) < total / 100 || push!(ranges[field], all_range)
        end
        alone, together = select("alone", :seconds), select("together", :seconds)
        println("| $name | $(isempty(alone) ? "–" : format_number(compute_median(alone))) | ",
                "$(isempty(together) ? "–" : format_number(compute_median(together))) | ", join(cells, " | "), " |")
    end
    println("\nThe largest range of a file with at least 1 % of the instructions: instructions $(maximum(ranges[:instructions]; init = 0.0)) %, ",
            "processor time $(maximum(ranges[:processor_ms]; init = 0.0)) %")
    for mode in ("together", "sorted")
        chosen = filter(run -> run.mode == mode, runs)
        isempty(chosen) && continue
        quiet = argmin(run -> run.busy_cores - own_cores(run), chosen)
        println("\nThe run `$mode` of all files in 8 processes with the least other work: $(quiet.run), $(format_number(quiet.seconds)) s, ",
                "$(format_number(quiet.busy_cores - own_cores(quiet))) other cores. With the median sum of the instructions, 60 s are ",
                "$(format_number(total * 60 / quiet.seconds / 1e9)) G instructions, and the median processor time gives ",
                "$(format_number(compute_median(getfield.(chosen, :processor_ms)) * 60 / quiet.seconds / 1000)) processor s.")
    end
    builds = filter(value -> value.name == "build", values)
    isempty(builds) || println("\nThe builds of the package before a run: ", join(format_number.(getfield.(builds, :seconds)), ", "), " s")
    comparisons = filter(value -> value.mode == "comparisons", values)
    isempty(comparisons) && return
    println("\n## The random comparisons, in $COMPARISON_PROCESSES processes\n")
    println("| Kind | $COMPARISON_PROCESSES rounds s | $(2 * COMPARISON_PROCESSES) rounds s | A round in a process s | Processor s of a round | Faults |\n|---|---|---|---|---|---|")
    for kind in KINDS
        small = findlast(value -> value.name == kind && value.run == string(COMPARISON_PROCESSES), comparisons)
        large = findlast(value -> value.name == kind && value.run == string(2 * COMPARISON_PROCESSES), comparisons)
        (small === nothing || large === nothing) && continue
        small, large = comparisons[small], comparisons[large]
        println("| $kind | $(format_number(small.seconds)) | $(format_number(large.seconds)) | $(format_number(large.seconds - small.seconds)) | ",
                "$(format_number((large.processor_ms - small.processor_ms) / 1000 / COMPARISON_PROCESSES)) | ",
                "$(join(filter(!isempty, [small.fault, large.fault]), "; ")) |")
    end
end

const MODE = get(ARGS, 1, "")
const RUN_COUNT = parse(Int, get(ARGS, 2, "1"))
# A trial names some test files after the count.
const NAMES = length(ARGS) > 2 ? ARGS[3:end] : TEST_FILES

if MODE in ("together", "beside", "alone", "sorted")
    write_values([Any[MODE, "", "build", round(@elapsed(build_package()); digits = 2), missing, missing, missing, ""]])
    names = MODE == "sorted" ? sort_by_measured_time(NAMES) : NAMES
    MODE == "sorted" && println("the order: ", join(names, ", "))
    for _ in 1:RUN_COUNT
        load = MODE == "beside" ? start_load() : nothing
        # The test files of the load start after the build of their command.
        load === nothing || sleep(15)
        run_counted_files(MODE, "$MODE-$(round(Int, time()))", names, MODE == "alone" ? 1 : PROCESS_LIMIT)
        load === nothing || stop_load(load)
    end
elseif MODE == "comparisons"
    run_comparisons()
elseif MODE == "report"
    show_report()
else
    println(stderr, "say together, beside or alone with a count of runs, or comparisons, or report")
    exit(2)
end
