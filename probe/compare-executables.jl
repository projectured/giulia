# Compares executables of the same programs, which `program-losses.jl` built, with each other and with stock Julia. The runs of all of them take turns, so the
# other work on the machine makes each one slower by about the same. It prints the time of a round in µs, and the ratios to Julia of the time and of the instructions.
#
#   julia --project probe/compare-executables.jl <folder with a folder for each label> <label>[,<label>...] [<program>...]
const FOLDER, LABELS, NAMES = ARGS[1], split(ARGS[2], ','), ARGS[3:end]
const RUN_COUNT = parse(Int, get(ENV, "PROBE_RUNS", "5"))
empty!(ARGS)
push!(ARGS, "exact")
include(expression -> expression == :(exit(main(ARGS))) ? nothing : expression, joinpath(dirname(@__DIR__), "test", "run-measures.jl"))
build_counter()
for program in MEASURE_PROGRAMS
    name = get_program_name(program)
    (isempty(NAMES) ? !program.is_compiler : name in NAMES) || continue
    rounds = max(1, program.round_count ÷ 4)
    # A label `direct@PROBE_SEARCH=8` runs the executable of `direct` with this variable.
    makers = Pair{String,Function}[]
    for label in LABELS
        folder, settings... = split(label, '@')
        push!(makers, label => count -> (isempty(settings) ? identity : command -> `env $settings $command`)(make_giulia_command(joinpath(FOLDER, folder, name), program, count)))
    end
    isempty(get(ENV, "PROBE_NO_JULIA", "")) && push!(makers, "julia" => count -> make_julia_command([(program, count)]))
    least = Dict((label, count) => (Inf, Inf) for (label, _) in makers, count in (rounds, 2rounds))
    memory = Dict{String,Float64}()
    for _ in 1:RUN_COUNT, count in (rounds, 2rounds), (label, make) in makers
        numbers = last(count_command(make(count)))
        least[label, count] = min.(least[label, count], (numbers["processor_ns"] / 1000, numbers["instructions"]))
        memory[label] = numbers["largest_kB"]
    end
    round_of(label) = (least[label, 2rounds] .- least[label, rounds]) ./ rounds
    julia = round_of(isempty(get(ENV, "PROBE_NO_JULIA", "")) ? "julia" : LABELS[1])
    for (label, _) in makers
        numbers = round_of(label)
        println(join([rpad(name, 14), rpad(label, 24), lpad(round(numbers[1]; digits = 2), 9), lpad(round(numbers[1] / julia[1]; digits = 3), 7),
                      lpad(round(numbers[2] / julia[2]; digits = 3), 7), lpad(round(memory[label] / 1024; digits = 1), 7)], ' '))
    end
    flush(stdout)
end
