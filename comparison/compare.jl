# Compares Giulia with stock Julia, with only the commands of `giulia`:
#
#   julia --project=comparison comparison/compare.jl                         each comparison, with 32 rounds of random texts
#   julia --project=comparison comparison/compare.jl reader 1000             1,000 rounds of the reader, with the seeds 1000 to 1999
#   julia --project=comparison comparison/compare.jl reader 1 --seed 1007    one of these rounds
#
#   kind       what it compares
#   names      the names that no function can have, and the order of the operators
#   reader     chosen texts, and 11,000 random texts in each round: the reader and the parser of Julia accept the same ones, and give the same tree
#
# It starts a server of its own with a new store from the seed, which takes about 30 s. The exit code is 1 when a comparison found a difference.

using Base: JuliaSyntax
using Base.CoreLogging: NullLogger, with_logger
using Random: MersenneTwister, shuffle
using Test

foreach(file -> include("$file.jl"), ("CompilerProgram", "TestDefinition"))

const KINDS = ("names", "reader")

"The kinds, the count of the rounds and the first seed that the arguments name."
function read_arguments(arguments)
    place = findfirst(==("--seed"), arguments)
    seed = place === nothing ? 1000 : parse(Int, arguments[place + 1])
    words = place === nothing ? arguments : deleteat!(copy(arguments), place:(place + 1))
    kinds = filter(in(KINDS), words)
    counts = tryparse.(Int, filter(!in(KINDS), words))
    length(counts) <= 1 && !(nothing in counts) || error("say kinds of $(join(KINDS, ", ")), a count of rounds, and --seed with a number")
    return isempty(kinds) ? collect(KINDS) : kinds, isempty(counts) ? 32 : only(counts), seed
end

const CHOSEN_KINDS, ROUND_COUNT, FIRST_SEED = read_arguments(ARGS)

include("Compiler.jl")

@testset "Giulia and stock Julia" begin
    if "names" in CHOSEN_KINDS
        include("NamesComparison.jl")
        compare_names()
    end
    if "reader" in CHOSEN_KINDS
        include("ReaderComparison.jl")
        compare_chosen_readers()
        @testset "random texts" begin
            for seed in FIRST_SEED:(FIRST_SEED + ROUND_COUNT - 1)
                result = compare_random_texts(MersenneTwister(seed), 1000)
                println("reader, seed $seed: ", join(("$name $count" for (name, count) in pairs(result)), ", "))
                @test result.different == 0
            end
        end
    end
end
