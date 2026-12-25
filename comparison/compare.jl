# Compares Giulia with stock Julia, with only the commands of `giulia`:
#
#   julia --project=comparison comparison/compare.jl                         each comparison with a few rounds
#   julia --project=comparison comparison/compare.jl reader 1000             1,000 rounds of the reader, with the seeds 1000 to 1999
#   julia --project=comparison comparison/compare.jl reader 1 --seed 1007    one of these rounds
#   julia --project=comparison comparison/compare.jl --time 2400             each comparison with as many rounds as end in its part of 2,400 s
#
#   kind       what it compares
#   names      the names that no function can have, and the order of the operators
#   reader     chosen texts, and 11,000 random texts in each round: the reader and the parser of Julia accept the same ones, and give the same tree
#   printer    the texts of the compiler and chosen texts, and in each round 60 random programs and 1,260 other layouts: the printed text gives the same tree and the
#              same comments again, also to the parser of Julia
#   language   the tests of the language, which stock Julia runs too; and in each round, 20 random programs of the whole language and 20 programs of objects: each call
#              gives the result of stock Julia, in an executable or in an instance; the compiler selects the method that `which` of stock Julia gives; and what the
#              compiler says about a method holds in the run of stock Julia
#   library    each character, and in each round 1,250 calls of each function of the folder `library` and 10 random programs that call them: Giulia, stock Julia with
#              the same code, and the functions of stock Julia give the same results
#   types      chosen programs, and in each round 4,000 random changes of a program: for each one that the compiler accepts, stock Julia finds the same types
#   code       chosen programs with large structs and with structs without data, and in each round 20 random programs: each function gives the values of stock Julia, in
#              an executable and in an instance
#   compiler   the source of the compiler, and in each round 20 random programs and 2,000 random changes of the compiler: the compiler as machine code and its source
#              in stock Julia read, print and check them in the same way, and make the same text for LLVM
#   julia-tests    the tests of Julia for the language: which share of the checks passes with the text that Julia has. It runs alone and only by its name, needs about 4 minutes, and
#              writes `report.md` and `record.tsv` into `build/julia-tests`, or into the folder behind `--folder`. `--only core:3153` shows one check of `core.jl`
#
# It starts a server of its own with a new store from the seed, which takes about 30 s. The exit code is 1 when a comparison found a difference, and a line for each
# round with one has the command that repeats it.

using Base: JuliaSyntax
using Base.CoreLogging: NullLogger, with_logger
using Random: MersenneTwister, shuffle
using Test

foreach(file -> include("$file.jl"), ("CompilerProgram", "Definition", "Giulia"))

# Each kind with the file that has it, the comparison of the chosen programs, the rounds when the arguments name no count, and one round.
const COMPARISONS = (
    names = (; file = "NamesComparison", compare_chosen = () -> compare_names(), rounds = 0, compare = nothing),
    reader = (; file = "ReaderComparison", compare_chosen = () -> compare_chosen_readers(), rounds = 8, compare = random -> compare_random_texts(random, 1000)),
    printer = (; file = "PrinterComparison", compare_chosen = () -> compare_chosen_prints(), rounds = 2, compare = random -> compare_random_prints(random, 60)),
    language = (; file = "LanguageComparison", compare_chosen = () -> compare_chosen_programs(), rounds = 2, compare = random -> compare_language_programs(random, 20)),
    library = (; file = "LibraryComparison", compare_chosen = () -> compare_chosen_calls(), rounds = 1, compare = random -> compare_library(random, 1250, 10)),
    types = (; file = "TypesComparison", compare_chosen = () -> compare_chosen_types(), rounds = 4, compare = random -> compare_random_types(random, 4000)),
    code = (; file = "CodeComparison", compare_chosen = () -> compare_chosen_code(), rounds = 2, compare = random -> compare_random_code(random, 20)),
    compiler = (; file = "CompilerComparison", compare_chosen = () -> compare_chosen_compilers(), rounds = 1, compare = random -> compare_compilers(random, 20)),
    var"julia-tests" = (; file = "JuliaTestsComparison", compare_chosen = () -> compare_julia_tests(TESTS_FOLDER, ONLY_TEST), rounds = 0, compare = nothing))
const KINDS = map(string, keys(COMPARISONS))
"The kinds that run when the arguments name none. The tests of Julia give a number and no yes or no."
const DEFAULT_KINDS = filter(!=("julia-tests"), KINDS)

"Take an option and its value out of the arguments. Without the option, the value is `default`."
function take_option!(arguments, name, default, read_value = text -> parse(Int, text))
    place = findfirst(==(name), arguments)
    place === nothing && return default
    return read_value(last(splice!(arguments, place:(place + 1))))
end

const REST_ARGUMENTS = copy(ARGS)
const TESTS_FOLDER = abspath(take_option!(REST_ARGUMENTS, "--folder", joinpath(ROOT_FOLDER, "build", "julia-tests"), String))
const ONLY_TEST = take_option!(REST_ARGUMENTS, "--only", nothing, String)

"The kinds, the count of the rounds or `nothing`, the first seed, and the seconds for the rounds of each kind or `nothing`."
function read_arguments(arguments)
    seed, time_limit = take_option!(arguments, "--seed", 1000), take_option!(arguments, "--time", nothing)
    kinds = filter(in(KINDS), arguments)
    counts = tryparse.(Int, filter(!in(KINDS), arguments))
    length(counts) <= (time_limit === nothing) && !(nothing in counts) || error("say kinds of $(join(KINDS, ", ")), --seed with a number, and a count of rounds or --time with seconds")
    isempty(kinds) && (kinds = collect(DEFAULT_KINDS))
    return kinds, isempty(counts) ? nothing : only(counts), seed, time_limit === nothing ? nothing : time_limit / length(kinds)
end

const CHOSEN_KINDS, ROUND_COUNT, FIRST_SEED, TIME_LIMIT = read_arguments(REST_ARGUMENTS)

# The tests of Julia ask no question to the compiler, so they need no build of it. They are also no test of the memory, whose settings make a server slow.
if CHOSEN_KINDS == ["julia-tests"]
    foreach(name -> delete!(ENV, name), MEMORY_SETTINGS)
elseif "julia-tests" in CHOSEN_KINDS
    error("`julia-tests` runs alone, because its server has other settings")
else
    include("Compiler.jl")
end

"""
Run the rounds of a comparison, each one with a seed of its own, and print what they counted. A round that ends with an error found a difference, as one that counted some.
With a time in the arguments, a new round starts until it is over, and `count` has no meaning.
"""
function compare_rounds(kind, compare, count)
    start = time()
    seed = FIRST_SEED
    while TIME_LIMIT === nothing ? seed < FIRST_SEED + count : time() - start < TIME_LIMIT
        counts = try
            # The parser of Julia prints a long message about each of its own errors.
            with_logger(() -> compare(MersenneTwister(seed)), NullLogger())
        catch exception
            showerror(stdout, exception, catch_backtrace())
            println()
            (; different = 1)
        end
        println("$kind, seed $seed: ", join(("$name $number" for (name, number) in pairs(counts)), ", "))
        counts.different == 0 || println("repeat: julia --project=comparison comparison/compare.jl $kind 1 --seed $seed")
        @test counts.different == 0
        seed += 1
    end
end

@testset "Giulia and stock Julia" begin
    @testset "$kind" for kind in CHOSEN_KINDS
        (; file, compare_chosen, rounds, compare) = COMPARISONS[Symbol(kind)]
        include_comparison(file)
        Base.invokelatest(with_logger, compare_chosen, NullLogger())
        compare === nothing || Base.invokelatest(compare_rounds, kind, compare, something(ROUND_COUNT, rounds))
    end
end
