# The counts of a command: the instructions in user mode, the processor time and the largest memory of its processes, and the cost of a round of a program
# of the measure. The scripts of the measures use them.

using Statistics: median

const COUNTER_PATH = joinpath(dirname(@__DIR__), "build", "process-counts")

"Build the counter, the program of `measure/ProcessCounts.c`. A script does it once, before the first count."
build_counter() = run(`cc -O2 -Wall -Wextra -o $(joinpath(mkpath(dirname(COUNTER_PATH)), basename(COUNTER_PATH))) $(joinpath(dirname(@__DIR__), "measure", "ProcessCounts.c"))`)

"""
Run a command under the counter, and return what it wrote and the numbers that the counter wrote at its end. `has_fixed_addresses` gives the command fixed
addresses: with random ones, a call that selects its method when the program runs costs more in about one run of five. Without `keeps_output`, the output goes to
`/dev/null`, and the text is empty.
"""
function count_command(command::Cmd; has_fixed_addresses = false, keeps_output = true)
    path = tempname()
    options = has_fixed_addresses ? ["--fixed-addresses"] : String[]
    counted = `$COUNTER_PATH $options $path $command`
    output = keeps_output ? read(counted, String) : (run(pipeline(counted; stdout = devnull)); "")
    words = split(last(readlines(path)))
    rm(path)
    counts = Dict(words[index] => parse(Int, words[index+1]) for index in 1:2:length(words))
    counts["status"] == 0 || error("$command ended with the status $(counts["status"])")
    return output, counts
end

"What runs of one program at one count of rounds gave: the medians of the counts of the counter, and the output of each run."
struct ProgramRuns
    instructions::Float64
    processor_ns::Float64
    largest_kB::Float64
    outputs::Vector{String}
end

"Run a command of a count of rounds `run_count` times under the counter."
function count_program_runs(make_command, rounds, run_count; options...)
    outputs, counts = String[], Dict{String,Int}[]
    for _ in 1:run_count
        output, numbers = count_command(make_command(rounds); options...)
        push!(outputs, output)
        push!(counts, numbers)
    end
    get_median(name) = median([numbers[name] for numbers in counts])
    return ProgramRuns(get_median("instructions"), get_median("processor_ns"), get_median("largest_kB"), outputs)
end

"The cost of a round: that of a run with 2R rounds, less that of a run with R rounds, divided by R (P5 of the plan of the measures)."
compute_round_cost(single, double, field, rounds) = (getfield(double, field) - getfield(single, field)) / rounds
