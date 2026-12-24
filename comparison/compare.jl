# Compares Giulia with stock Julia, with only the commands of `giulia`:
#
#   julia --project=comparison comparison/compare.jl                         each comparison with a few rounds
#   julia --project=comparison comparison/compare.jl reader 1000             1,000 rounds of the reader, with the seeds 1000 to 1999
#   julia --project=comparison comparison/compare.jl reader 1 --seed 1007    one of these rounds
#
#   kind       what it compares
#   names      the names that no function can have, and the order of the operators
#   reader     chosen texts, and 11,000 random texts in each round: the reader and the parser of Julia accept the same ones, and give the same tree
#   language   in each round, 20 random programs of the whole language and 20 programs of objects: each call gives the result of stock Julia, in an executable or in
#              an instance; the compiler selects the method that `which` of stock Julia gives; and what the compiler says about a method holds in the run of stock Julia
#
# It starts a server of its own with a new store from the seed, which takes about 30 s. The exit code is 1 when a comparison found a difference.

using Base: JuliaSyntax
using Base.CoreLogging: NullLogger, with_logger
using Random: MersenneTwister, shuffle
using Test

foreach(file -> include("$file.jl"), ("CompilerProgram", "Definition", "Giulia"))

# Each kind with its rounds when the arguments name no count. The names have nothing random.
const ROUND_COUNTS = (names = 0, reader = 8, language = 2)
const KINDS = map(string, keys(ROUND_COUNTS))

"The kinds, the count of the rounds or `nothing`, and the first seed that the arguments name."
function read_arguments(arguments)
    place = findfirst(==("--seed"), arguments)
    seed = place === nothing ? 1000 : parse(Int, arguments[place + 1])
    words = place === nothing ? arguments : deleteat!(copy(arguments), place:(place + 1))
    kinds = filter(in(KINDS), words)
    counts = tryparse.(Int, filter(!in(KINDS), words))
    length(counts) <= 1 && !(nothing in counts) || error("say kinds of $(join(KINDS, ", ")), a count of rounds, and --seed with a number")
    return isempty(kinds) ? collect(KINDS) : kinds, isempty(counts) ? nothing : only(counts), seed
end

const CHOSEN_KINDS, ROUND_COUNT, FIRST_SEED = read_arguments(ARGS)

include("Compiler.jl")

"""
Run each round of a random comparison with a seed of its own, and print what it counted. A round that ends with an error found a difference, as one that counted some.
"""
function compare_rounds(compare, kind)
    for seed in range(FIRST_SEED; length = something(ROUND_COUNT, ROUND_COUNTS[Symbol(kind)]))
        counts = try
            compare(MersenneTwister(seed))
        catch exception
            showerror(stdout, exception, catch_backtrace())
            println()
            (; different = 1)
        end
        println("$kind, seed $seed: ", join(("$name $count" for (name, count) in pairs(counts)), ", "))
        @test counts.different == 0
    end
end

@testset "Giulia and stock Julia" begin
    if "names" in CHOSEN_KINDS
        include("NamesComparison.jl")
        compare_names()
    end
    if "reader" in CHOSEN_KINDS
        include("ReaderComparison.jl")
        compare_chosen_readers()
        compare_rounds(random -> compare_random_texts(random, 1000), "reader")
    end
    if "language" in CHOSEN_KINDS
        include("LanguageComparison.jl")
        compare_rounds(random -> compare_language_programs(random, 20), "language")
    end
end
