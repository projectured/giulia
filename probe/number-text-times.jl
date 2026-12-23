# The time of `parse` and `tryparse` beside stock Julia, and of 1,048,575 lines that an executable prints:
#
#   julia --project probe/number-text-times.jl
#
# One program in the language measures itself in Giulia and in stock Julia. A line has the best time of one call from about 200 ms of calls, and the last
# column is Giulia against Julia. The texts come from arrays of 64 random texts, so that no compiler can move a call out of its loop.

include("../test/Setup.jl")
load_helpers("LibraryComparison", "NewServerUse")

# A run process searches its memory at each place when the tests ask for it. A measure must not have this.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

# Each row: the call, its result as a number that goes into the sum, and the text of the values.
const CALLS = [("parse(Int, text)", "number", "string(state)"), ("parse(Int, text)", "number", "string(rem(state >>> 1, 1000))"),
               ("tryparse(Int, text)", "Int(number === nothing)", "string(state)"), ("tryparse(Int, text)", "Int(number === nothing)", "string(state, \"x\")"),
               ("parse(Float64, text)", "Int(number > 0.0)", "string(Float64(rem(state >>> 1, 100000)) / 1000.0)"),
               ("parse(Float64, text)", "Int(number > 0.0)", "string(Float64(state) / 1000003.0)")]

const CLOCK = """
    const CLOCK_LIBRARY = "libc.so.6"

    function read_clock()
        time = [0, 0]
        ccall((:clock_gettime, CLOCK_LIBRARY), Cint, (Cint, Ptr{Int}), Int32(1), time)
        return time[1] * 1000000000 + time[2]
    end
    """

"A function of the language that measures one call. Its result is the time of a call in picoseconds, and the sum of all results."
make_timer(number, (call, result, source)) = """
    function time_$number(unused::String)::String
        texts = String[]
        state = 88172645463325252
        for index in 1:64
            state = xor(state, state << 13)
            state = xor(state, state >>> 7)
            state = xor(state, state << 17)
            push!(texts, $source)
        end
        best = $(typemax(Int))
        sum = 0
        finish = read_clock() + 200000000
        while read_clock() < finish
            start = read_clock()
            for turn in 1:50
                for index in 1:64
                    text = texts[index]
                    number = $call
                    sum = sum + $result
                end
            end
            time = read_clock() - start
            if time < best
                best = time
            end
        end
        return string(div(best * 1000, 3200), " ", sum)
    end
    """

const PROGRAM_TEXT = CLOCK * "\n" * join((make_timer(number, row) for (number, row) in enumerate(CALLS)), "\n")
const PROGRAM = compile_program(PROGRAM_TEXT)
const JULIA_MODULE = define_in_julia(PROGRAM_TEXT)

read_time(answer) = parse(Int, first(split(answer))) / 1000

println("| Call | Texts | Julia, ns | Giulia, ns | Giulia against Julia |\n|---|---|---|---|---|")
for (number, (call, _, source)) in enumerate(CALLS)
    in_julia = Base.invokelatest(() -> getglobal(JULIA_MODULE, Symbol("time_$number")))
    base = read_time(Base.invokelatest(in_julia, ""))
    answer = only(run_calls(PROGRAM, ["time_$number" => ""]))
    answer.outcome == Giulia.passed || error("$call ends with $(answer.text)")
    given = read_time(answer.text)
    println("| `$call` | `$source` | ", join(round.((base, given, given / base); digits = 2), " | "), " |")
end

# The towers of Hanoi with 20 disks print 1,048,575 lines.
mktempdir() do folder
    with_new_server(folder) do send
        text = read(joinpath(@__DIR__, "..", "test", "HanoiProgram.gl"), String)
        first(send("set", "main"; input = text)) == 0 || error("the program of the towers was refused")
        path, source = joinpath(folder, "hanoi"), joinpath(folder, "hanoi.jl")
        first(send("build", "main", "solve_hanoi(Vector{String})", path)) == 0 || error("the build of the towers failed")
        write(source, text * "solve_hanoi(ARGS)\n")
        measure(command) = minimum(@elapsed(run(pipeline(command; stdout = devnull))) for _ in 1:5)
        println("1,048,575 lines to /dev/null, the best of 5 runs: the executable $(round(measure(`$path 20`); digits = 2)) s, ",
                "Julia with its start $(round(measure(`$(Base.julia_cmd()) --startup-file=no $source 20`); digits = 2)) s")
    end
end
