# Which change of the compiler or of the run process makes the programs of the measure faster? It builds the programs with the server of this checkout, and
# measures the processor time, the instructions and the largest memory of a round. With the label `base` it measures stock Julia too, and each other label
# compares with the last rows of `base`. Edit the checkout, and run it again with another label. With `reuse` in place of the folder's programs,
# as `PROBE_REUSE=1`, it takes the executables that lie in the folder, for a switch that the run process reads from the environment.
#
#   julia --project probe/program-losses.jl <label> <file of the results> <folder for the executables> [<program>...]
const LABEL, RESULTS, FOLDER, NAMES = ARGS[1], ARGS[2], ARGS[3], ARGS[4:end]
const RUN_COUNT = 3
empty!(ARGS)
push!(ARGS, "exact")
include(expression -> expression == :(exit(main(ARGS))) ? nothing : expression, joinpath(dirname(@__DIR__), "test", "run-measures.jl"))

build_counter()
const CHOSEN = filter(program -> isempty(NAMES) ? !program.is_compiler : get_program_name(program) in NAMES, MEASURE_PROGRAMS)
mkpath(FOLDER)
if get(ENV, "PROBE_REUSE", "") != "1"
    paths = build_measure_programs(mktempdir(), CHOSEN)
    foreach(program -> cp(paths[program.file], joinpath(FOLDER, get_program_name(program)); force = true), CHOSEN)
end

# The rows of `base`: program => (µs of Giulia, µs of Julia, instructions of Giulia, instructions of Julia, largest kB of Giulia).
function read_base_rows()
    rows = Dict{String,NTuple{5,Float64}}()
    isfile(RESULTS) || return rows
    for line in eachline(RESULTS)
        fields = split(line, '\t')
        fields[1] == "base" && (rows[fields[2]] = Tuple(parse.(Float64, fields[[3, 4, 6, 7, 9]])))
    end
    return rows
end

# The least of the runs, in turns, because other work on the machine makes a time only longer.
function measure_round(make_commands, rounds)
    least = [Dict(count => (Inf, Inf) for count in (rounds, 2rounds)) for _ in make_commands]
    memory = zeros(length(make_commands))
    for _ in 1:RUN_COUNT, count in (rounds, 2rounds), (index, make_command) in enumerate(make_commands)
        numbers = last(count_command(make_command(count)))
        least[index][count] = min.(least[index][count], (numbers["processor_ns"] / 1000, numbers["instructions"]))
        memory[index] = numbers["largest_kB"]
    end
    return [((least[index][2rounds] .- least[index][rounds]) ./ rounds..., memory[index]) for index in eachindex(make_commands)]
end

get(ENV, "PROBE_BUILD_ONLY", "") == "1" && exit(0)
const BASE = read_base_rows()
open(RESULTS, "a") do file
    for program in CHOSEN
        name = get_program_name(program)
        rounds = max(1, program.round_count ÷ 4)
        commands = Function[count -> make_giulia_command(joinpath(FOLDER, name), program, count)]
        LABEL == "base" && push!(commands, count -> make_julia_command([(program, count)]))
        numbers = measure_round(commands, rounds)
        time, instructions, memory = numbers[1]
        julia_time, julia_instructions = LABEL == "base" ? numbers[2][1:2] : BASE[name][[2, 4]]
        base_time, base_instructions, base_memory = LABEL == "base" ? numbers[1] : BASE[name][[1, 3, 5]]
        line = join([LABEL, name, round(time; digits = 2), round(julia_time; digits = 2), round(time / julia_time; digits = 3), round(Int, instructions),
                     round(Int, julia_instructions), round(instructions / julia_instructions; digits = 3), memory, round(time / base_time; digits = 3),
                     round(instructions / base_instructions; digits = 3), round(memory / base_memory; digits = 3)], '\t')
        println(line)
        println(file, line)
        flush(file)
    end
end
