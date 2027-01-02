# Compares Giulia with stock Julia, with only the commands of `giulia`:
#
#   julia --project=comparison comparison/compare.jl                         each comparison with a few rounds
#   julia --project=comparison comparison/compare.jl reader 1000             1,000 rounds of the reader, with the seeds 1000 to 1999
#   julia --project=comparison comparison/compare.jl reader 1 --seed 1007    one of these rounds
#   julia --project=comparison comparison/compare.jl --time 2400             each comparison for its part of 2,400 s, with at least one round
#   julia --project=comparison comparison/compare.jl reader --time 300 --processes 3    the same in three processes, each one with seeds of its own
#   julia --project=comparison comparison/compare.jl reader --land --processes 3        the rounds of a land, which are the same ones in each run
#   julia --project=comparison comparison/compare.jl library --land --processes 3 --part 1/2    one half of these rounds, for a machine that shares them with another one
#
# With the option `--rounds-only`, no chosen program runs. Only the first one of the processes runs them, and only in the first part.
#
# With `--land`, a process makes the rounds that the field `land` of its kind names, so two runs of a commit test the same seeds. A `--time` is then only a second limit: when it ends
# first, the output says how many rounds ran, and this is no difference. A land does not look for new seeds. The night does.
#
#   kind       what it compares
#   names      the names that no function can have, and the order of the operators
#   reader     chosen texts, and 11,000 random texts in each round: the reader and the parser of Julia accept the same ones, and give the same tree
#   printer    the texts of the compiler and chosen texts, and in each round 60 random programs and 1,260 other layouts: the printed text gives the same tree and the
#              same comments again, also to the parser of Julia
#   language   the tests of the language, which stock Julia runs too; and in each round, 20 random programs of the whole language and 20 programs of objects: each call
#              gives the result of stock Julia, in an executable or in an instance; the compiler selects the method that `which` of stock Julia gives; and what the
#              compiler says about a method holds in the run of stock Julia
#              Then come 60 random assignments, whose objects, indexes and values note the order in which they run
#   tests      the programs of the tests in Giulia, which `test/program-groups` names: stock Julia runs their tests, and each one ends as the test in Giulia says
#   library    each character, and in each round 1,250 calls of each function of the folder `library` and 10 random programs that call them: Giulia, stock Julia with
#              the same code, and the functions of stock Julia give the same results; and 25 random bodies that give collections and texts of many types to such functions
#   types      chosen programs, and in each round 4,000 random changes of a program: for each one that the compiler accepts, stock Julia finds the same types
#   code       chosen programs with large structs and with structs without data, and in each round 20 random programs: each function gives the values of stock Julia, in
#              an executable and in an instance
#   compiler   the source of the compiler, and in each round 20 random programs and 2,000 random changes of the compiler: the compiler as machine code and its source
#              in stock Julia read, print and check them in the same way, and make the same text for LLVM
#   commands   in each round 18 random functions that start programs, connect them, talk to them and stop them, and that talk to themselves through a port or a path: the words, the
#              results, the ends and the exceptions of stock Julia
#   julia-tests    the tests of Julia for the language: which share of the checks passes with the text that Julia has. It runs alone and only by its name, needs 20 to 45 minutes by an estimate, and
#              writes `report.md` and `record.tsv` into `build/julia-tests`, or into the folder behind `--folder`. `--only core:3153` shows one check of `core.jl`.
#              A night gives its date with `--night`, and the folder with the record of the night before with `--before`
#
# It starts a server of its own with a new store from the seed, which takes about 30 s. The exit code is 1 when a comparison found a difference, and a line for each
# round with one has the command that repeats it.

using Base: JuliaSyntax
using Base.CoreLogging: NullLogger, with_logger
using Base.ScopedValues: ScopedValue
using Random: MersenneTwister, shuffle
using Test

foreach(file -> include("$file.jl"), ("CompilerProgram", "Definition", "Giulia"))
include(joinpath(ROOT_FOLDER, "test", "KnownDifferences.jl"))

# Each kind with the file that has it, the comparison of the chosen programs, the rounds when the arguments name no count, one round, and the rounds of a land: those of the process that also runs
# the chosen programs, and those of each other process. On GitHub, they need about 250 s with three processes.
const COMPARISONS = (
    names = (; file = "NamesComparison", compare_chosen = () -> compare_names(), rounds = 0, land = (0, 0), compare = nothing),
    reader = (; file = "ReaderComparison", compare_chosen = () -> compare_chosen_readers(), rounds = 8, land = (14, 14), compare = random -> compare_random_texts(random, 1000)),
    printer = (; file = "PrinterComparison", compare_chosen = () -> compare_chosen_prints(), rounds = 2, land = (5, 6), compare = random -> compare_random_prints(random, 60)),
    language = (; file = "LanguageComparison", compare_chosen = () -> compare_chosen_programs(), rounds = 2, land = (1, 3), compare = random -> compare_language_round(random)),
    tests = (; file = "TestsComparison", compare_chosen = () -> compare_program_tests(), rounds = 0, land = (0, 0), compare = nothing),
    library = (; file = "LibraryComparison", compare_chosen = () -> compare_chosen_calls(), rounds = 1, land = (6, 6), compare = random -> compare_library_round(random, 1250, 10, 25)),
    types = (; file = "TypesComparison", compare_chosen = () -> compare_chosen_types(), rounds = 4, land = (38, 38), compare = random -> compare_random_types(random, 4000)),
    code = (; file = "CodeComparison", compare_chosen = () -> compare_chosen_code(), rounds = 2, land = (14, 14), compare = random -> compare_random_code(random, 20)),
    compiler = (; file = "CompilerComparison", compare_chosen = () -> compare_chosen_compilers(), rounds = 1, land = (7, 8), compare = random -> compare_compilers(random, 20)),
    commands = (; file = "CommandsComparison", compare_chosen = () -> nothing, rounds = 2, land = (4, 4), compare = random -> compare_random_commands(random, 1)),
    var"julia-tests" = (; file = "JuliaTestsComparison", compare_chosen = () -> compare_julia_tests(TESTS_FOLDER, ONLY_TEST; night = NIGHT_OF_TESTS, before = TESTS_BEFORE, time_limit = TIME_LIMIT), rounds = 0, land = (0, 0), compare = nothing))
const KINDS = map(string, keys(COMPARISONS))
"The kinds that run when the arguments name none. The tests of Julia give a number and no yes or no."
const DEFAULT_KINDS = filter(!=("julia-tests"), KINDS)

"Take an option and its value out of the arguments. Without the option, the value is `default`."
function take_option!(arguments, name, default, read_value = text -> parse(Int, text))
    place = findfirst(==(name), arguments)
    place === nothing && return default
    return read_value(last(splice!(arguments, place:(place + 1))))
end

const NO_CHOSEN_PROGRAMS, ROUNDS_OF_A_LAND = "--rounds-only", "--land"
const REST_ARGUMENTS = filter(!in((NO_CHOSEN_PROGRAMS, ROUNDS_OF_A_LAND)), ARGS)
const TESTS_FOLDER = abspath(take_option!(REST_ARGUMENTS, "--folder", joinpath(ROOT_FOLDER, "build", "julia-tests"), String))
const ONLY_TEST = take_option!(REST_ARGUMENTS, "--only", nothing, String)
# The part of the rounds of a land that this command makes, such as "1/2", or `nothing` for all of them.
const PART = take_option!(REST_ARGUMENTS, "--part", nothing, String)
const NIGHT_OF_TESTS, TESTS_BEFORE = take_option!(REST_ARGUMENTS, "--night", nothing, String), take_option!(REST_ARGUMENTS, "--before", nothing, abspath)

"The kinds, the count of the rounds or `nothing`, the first seed, the seconds for each kind or `nothing`, and the number of processes."
function read_arguments(arguments)
    seed, time_limit, process_count = take_option!(arguments, "--seed", 1000), take_option!(arguments, "--time", nothing), take_option!(arguments, "--processes", 1)
    kinds = filter(in(KINDS), arguments)
    counts = tryparse.(Int, filter(!in(KINDS), arguments))
    length(counts) <= (time_limit === nothing && !(ROUNDS_OF_A_LAND in ARGS)) && !(nothing in counts) ||
        error("say kinds of $(join(KINDS, ", ")), --seed with a number, and a count of rounds, --time with seconds or --land")
    PART === nothing || ROUNDS_OF_A_LAND in ARGS || error("only the rounds of a land have parts, so say --land with --part")
    isempty(kinds) && (kinds = collect(DEFAULT_KINDS))
    return kinds, isempty(counts) ? nothing : only(counts), seed, time_limit === nothing ? nothing : time_limit / length(kinds), process_count
end

const CHOSEN_KINDS, ROUND_COUNT, FIRST_SEED, TIME_LIMIT, PROCESS_COUNT = read_arguments(REST_ARGUMENTS)

# The seeds of a process start so many after those of the process before it. A night has 10,000 seeds.
const SEEDS_OF_A_PROCESS = 3000

"Run the comparison in some processes at the same time, each one with a server and seeds of its own. Print the output of each one, and return whether all passed."
function run_processes()
    arguments = copy(ARGS)
    foreach(name -> take_option!(arguments, name, 0), ("--seed", "--processes"))
    make_command(number) = `$(Base.julia_cmd()) --startup-file=no --project=$(Base.active_project()) $(@__FILE__) $arguments --seed $(FIRST_SEED + (number - 1) * SEEDS_OF_A_PROCESS)
                            $(number == 1 ? [] : [NO_CHOSEN_PROGRAMS])`
    outputs = [tempname() for _ in 1:PROCESS_COUNT]
    processes = map(enumerate(outputs)) do (number, output)
        open(file -> run(pipeline(ignorestatus(make_command(number)); stdout = file, stderr = file); wait = false), output, "w")
    end
    for (process, output) in zip(processes, outputs)
        wait(process)
        println(read(output, String))
    end
    return all(success, processes)
end

PROCESS_COUNT == 1 || exit(run_processes() ? 0 : 1)

# The tests of Julia ask no question to the compiler, so they need no build of it. They are also no test of the memory, whose settings make a server slow.
if CHOSEN_KINDS == ["julia-tests"]
    foreach(name -> delete!(ENV, name), MEMORY_SETTINGS)
elseif "julia-tests" in CHOSEN_KINDS
    error("`julia-tests` runs alone, because its server has other settings")
else
    include("Compiler.jl")
end

"What a round counted, and all that it printed. It prints this too."
function run_round(compare, seed)
    path, file = mktemp()
    counts = redirect_stdout(file) do
        try
            # The parser of Julia prints a long message about each of its own errors.
            with_logger(() -> compare(MersenneTwister(seed)), NullLogger())
        catch exception
            showerror(stdout, exception, catch_backtrace())
            println()
            (; different = 1)
        end
    end
    close(file)
    text = read(path, String)
    print(text)
    return counts, text
end

"""
Run the rounds of a comparison, each one with a seed of its own, and print what they counted. A round that ends with an error found a difference, as one that counted some.
A round whose causes are all in `test/known-differences.tsv` passes, and it has a line with the causes.
A new round starts until `end_time`, and the first one always runs. `seeds` has the seed of each round, or it is `nothing` when only the time ends them.
"""
function compare_rounds(kind, compare, seeds, end_time)
    made, known_differences = 0, read_known_differences()
    for seed in something(seeds, Iterators.countfrom(FIRST_SEED))
        made == 0 || time() < end_time || break
        counts, text = run_round(compare, seed)
        println("$kind, seed $seed: ", join(("$name $number" for (name, number) in pairs(counts)), ", "))
        causes = find_known_causes(known_differences, kind, text, counts.different)
        if isempty(causes)
            counts.different == 0 || println("repeat: julia --project=comparison comparison/compare.jl $kind 1 --seed $seed")
            @test counts.different == 0
        else
            show_known_causes(kind, seed, causes)
        end
        made += 1
    end
    rounds = "rounds$(PART === nothing ? "" : " of the part $PART") from seed $FIRST_SEED"
    if seeds === nothing || made == length(seeds)
        println("$kind: $made $rounds")
    else
        # GitHub shows a line with this mark at the top of the page of a run.
        mark = get(ENV, "GITHUB_ACTIONS", "") == "true" ? "::warning::" : ""
        println("$(mark)$kind: only $made of $(length(seeds)) $rounds, because the time of $(round(Int, TIME_LIMIT)) s ended. ",
                "This is no difference, but these seeds did not run: $(join(seeds[(made + 1):end], ", ")).")
    end
end

"The seeds of the rounds of this process for a kind, or `nothing` when only the time ends them."
function list_seeds((; rounds, land))
    TIME_LIMIT === nothing || ROUNDS_OF_A_LAND in ARGS || return nothing
    seeds = range(FIRST_SEED; length = !(ROUNDS_OF_A_LAND in ARGS) ? something(ROUND_COUNT, rounds) : land[NO_CHOSEN_PROGRAMS in ARGS ? 2 : 1])
    return PART === nothing ? seeds : select_part(seeds, PART)
end

PART === nothing || load_test_definitions("Workers", "read_part", "select_part")

@testset "Giulia and stock Julia" begin
    @testset "$kind" for kind in CHOSEN_KINDS
        (; file, compare_chosen, compare) = COMPARISONS[Symbol(kind)]
        end_time = time() + something(TIME_LIMIT, Inf)
        include_comparison(file)
        NO_CHOSEN_PROGRAMS in ARGS || !startswith(something(PART, "1/1"), "1/") || Base.invokelatest(with_logger, compare_chosen, NullLogger())
        compare === nothing || Base.invokelatest(compare_rounds, kind, compare, list_seeds(COMPARISONS[Symbol(kind)]), end_time)
    end
end
