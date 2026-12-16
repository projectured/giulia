# Runs the random comparisons of the tests with much more work, in many processes. Each round has a random program of its own,
# which comes from its seed. The exit code is 1 when a comparison found a difference.
#
#   julia --project test/run-long-comparisons.jl <kind> <rounds> [<first seed>] [<processes>]
#
#   proof     100 edits in a round: the server, an empty store and stock Julia give the same outcome of each test
#   programs  50 edits in a round: a program that runs has the states of Julia, while another agent deletes old code
#   agents    16 agents at the same time, with 10 edits each: each one gets the answers that it gets alone
#   collect   300 commands in a round: a server that deletes gives the answers of a server that keeps all
#
# `--project=bridge` does this with the compiler that is written in its own language.

push!(LOAD_PATH, "@stdlib")

using Giulia
using Giulia: Changes, CodeError, FunctionCheck, FunctionDefinition, MergeException, ReadException, StoreException,
              StructDefinition, check_slot!, find_ancestors, find_reached_slots, get_program_number, get_slot_number!,
              make_signature_input
using Random: MersenneTwister, shuffle
using Test

remove_test_set(expression) = Meta.isexpr(expression, :macrocall) && expression.args[1] == Symbol("@testset") ? nothing : expression

const COMPARISONS = Dict(
    "proof" => random -> compare_three_systems(random, 100),
    "programs" => random -> compare_runs(random, 1, 50),
    "agents" => random -> compare_agents(random, 16, 10),
    "collect" => random -> compare_with_twin(random, 300))

function run_rounds(kind, seeds)
    for seed in seeds
        counts = COMPARISONS[kind](MersenneTwister(seed))
        println(join([seed; ["$name=$count" for (name, count) in pairs(counts)]], ' '))
        flush(stdout)
    end
end

# Julia never frees the modules that a round makes, so a process ends after some rounds.
const ROUNDS_OF_A_PROCESS = 5

"Start the processes, and add what they counted. Return whether each round ended and found no difference."
function run_comparison(kind, seeds, process_count)
    counts, round_count = Dict{String,Int}(), 0
    julia = `$(Base.julia_cmd()) --startup-file=no --threads=2 --project=$(Base.active_project()) $(@__FILE__)`
    asyncmap(Iterators.partition(seeds, ROUNDS_OF_A_PROCESS); ntasks = process_count) do some_seeds
        for line in eachline(ignorestatus(`$julia --seeds $kind $(join(some_seeds, ','))`))
            seed, values... = split(line, ' ')
            round_count += 1
            for (name, count) in split.(values, '=')
                counts[name] = get(counts, name, 0) + parse(Int, count)
                name in ("different", "faults") && count != "0" && println("a difference in the round with the seed $seed")
            end
        end
    end
    println(kind, ": ", round_count, " rounds of ", length(seeds), "; ", join(("$name $(counts[name])" for name in sort!(collect(keys(counts)))), ", "))
    return round_count == length(seeds) && get(counts, "different", 0) == get(counts, "faults", 0) == 0
end

if first(ARGS, 1) == ["--seeds"]
    include(remove_test_set, "Example.jl")
    for file in ("JuliaComparison", "MachineCode", "RandomProgram", "CheckerTest", "MutationTest", "StoreTest", "TestRunTest", "ServerTest",
                 "ProofTest", "ProgramRunTest", "CollectTest", "ManyAgentsTest")
        include(remove_test_set, file * ".jl")
    end
    run_rounds(ARGS[2], parse.(Int, split(ARGS[3], ',')))
else
    kind, numbers = ARGS[1], parse.(Int, ARGS[2:end])
    round_count, first_seed, process_count = [numbers; [1000, Sys.CPU_THREADS ÷ 2][length(numbers):end]]
    time = @elapsed is_equal = run_comparison(kind, first_seed:first_seed+round_count-1, process_count)
    println("in ", round(time; digits = 1), " s")
    exit(is_equal ? 0 : 1)
end
