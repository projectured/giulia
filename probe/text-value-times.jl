# The time of `string(n)` and of a text with values beside stock Julia:
#
#   julia --project probe/text-value-times.jl
#
# One program in the language measures itself in Giulia and in stock Julia. A line has the best time of one text from about 200 ms of texts, and the last
# column is Giulia against Julia. The values come from arrays of 64 random values, so that no compiler can move a text out of its loop.

include("../test/Setup.jl")
load_helpers("LibraryComparison")

# A run process searches its memory at each place when the tests ask for it. A measure must not have this.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

const TEXTS = ["string(numbers[index])", "string(small[index])", "\"\$(names[index]): \$(small[index])\"",
               "\"Move disk \$(small[index]) from \$(names[index]) to \$(names[65 - index])\"", "string(floats[index])", "string(names[index], 'a', true, :size)"]

const CLOCK = """
    const CLOCK_LIBRARY = "libc.so.6"

    function read_clock()
        time = [0, 0]
        ccall((:clock_gettime, CLOCK_LIBRARY), Cint, (Cint, Ptr{Int}), Int32(1), time)
        return time[1] * 1000000000 + time[2]
    end
    """

"A function of the language that measures one text. Its result is the time of a text in picoseconds, and the bytes of all texts, which keep each one alive."
make_timer(number, text) = """
    function time_$number(unused::String)::String
        numbers = Int[]
        small = Int[]
        floats = Float64[]
        names = String[]
        state = 88172645463325252
        for index in 1:64
            state = xor(state, state << 13)
            state = xor(state, state >>> 7)
            state = xor(state, state << 17)
            push!(numbers, state)
            push!(small, rem(state >>> 1, 1000))
            push!(floats, Float64(rem(state >>> 1, 100000)) / 1000.0)
            push!(names, string("name", rem(state >>> 1, 90)))
        end
        best = $(typemax(Int))
        sum = 0
        finish = read_clock() + 200000000
        while read_clock() < finish
            start = read_clock()
            for turn in 1:50
                for index in 1:64
                    sum = sum + ncodeunits($text)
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

const PROGRAM_TEXT = CLOCK * "\n" * join((make_timer(number, text) for (number, text) in enumerate(TEXTS)), "\n")
const PROGRAM = compile_program(PROGRAM_TEXT)
const JULIA_MODULE = define_in_julia(PROGRAM_TEXT)

read_time(answer) = parse(Int, first(split(answer))) / 1000

println("| Text | Julia, ns | Giulia, ns | Giulia against Julia |\n|---|---|---|---|")
for (number, text) in enumerate(TEXTS)
    in_julia = Base.invokelatest(() -> getglobal(JULIA_MODULE, Symbol("time_$number")))
    base = read_time(Base.invokelatest(in_julia, ""))
    answer = only(run_calls(PROGRAM, ["time_$number" => ""]))
    answer.outcome == Giulia.passed || error("$text ends with $(answer.text)")
    given = read_time(answer.text)
    println("| `$text` | ", join(round.((base, given, given / base); digits = 2), " | "), " |")
end
