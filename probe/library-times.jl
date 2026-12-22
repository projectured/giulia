# The time of each function of the library in Giulia beside stock Julia, with 10 and with 10,000 bytes, texts or copies. For a character,
# 10 means a letter of ASCII, and 10,000 means another one:
#
#   julia --project probe/library-times.jl
#
# One program in the language measures in three ways: in Giulia with the code of the library, in stock Julia with the same code, and in stock Julia
# with its own functions. A line has the best time of a call from about 60 ms of calls, and the last column is Giulia against the functions of Julia.
# The arguments come from lists, so that no compiler can move a call out of its loop.

include("../test/Setup.jl")
load_helpers("LibraryComparison")

# A run process searches its memory at each place when the tests ask for it. A measure must not have this.
foreach(name -> delete!(ENV, name), ("GIULIA_CHECK_MEMORY", "GIULIA_SEARCH_EACH", "GIULIA_MOVE_ALL"))

const CLOCK_FUNCTIONS = """
const CLOCK_LIBRARY = "libc.so.6"

function read_clock()
    time = [0, 0]
    ccall((:clock_gettime, CLOCK_LIBRARY), Cint, (Cint, Ptr{Int}), Int32(1), time)
    return time[1] * 1000000000 + time[2]
end

function weigh(value::Bool)
    if value
        return 1
    end
    return 0
end

function weigh(value::Int)
    return value
end

function weigh(value::Float64)
    return Int(reinterpret(UInt64, value) >>> 1)
end

function weigh(value::Char)
    return Int(value)
end

function weigh(value::String)
    return ncodeunits(value)
end
"""

"A function of the language that measures one kind of call. Its result is the time of a call in picoseconds. The sum keeps each call alive."
function make_timer(number, call)
    names = ["a$place" for place in eachindex(call.argument_types)]
    lists = join(("    $(name)s = $type[]\n" for (name, type) in zip(names, call.argument_types)))
    reads = join(("        push!($(name)s, $(READERS[type])(reader))\n" for (name, type) in zip(names, call.argument_types)))
    return """
        function time_$number(text::String)::String
            reader = ArgumentReader(text, 1)
        $(lists)    while reader.place <= ncodeunits(text)
        $(reads)    end
            best = $(typemax(Int))
            sum = 0
            batch = 1
            rounds = 0
            finish = read_clock() + 60000000
            while rounds < 5 || read_clock() < finish
                start = read_clock()
                for turn in 1:batch
                    for index in 1:length(a1s)
                        sum = xor(sum, weigh($(call.name)($(join(("$(name)s[index]" for name in names), ", ")))))
                    end
                end
                time = read_clock() - start
                if time < 200000 && rounds == 0
                    batch = batch * 2
                else
                    rounds = rounds + 1
                    best = min(best, div(time * 1000, batch * length(a1s)))
                end
            end
            bytes = UInt8[]
            write_result!(bytes, best)
            write_result!(bytes, sum)
            return String(copy(bytes))
        end
        """
end

make_text(random, count) = join(rand(random) < 0.15 ? "," : rand(random, ("a", "b", "é", "c")) for _ in 1:count)

"Arguments of one size that give each function its usual work, and no exception."
function make_arguments(random, call, size)
    types = call.argument_types
    if call.name in ("thisind", "nextind", "prevind")
        text = make_text(random, 100)
        place = rand(random, collect(eachindex(text))[5:50])
        return length(types) == 2 ? (text, place) : (text, place, 5)
    elseif call.name in ("startswith", "endswith") && types[2] == "String"
        text = make_text(random, size)
        return text, String(copy(codeunits(text)))
    elseif call.name == "occursin" && types[1] == "String"
        return "ac,;", make_text(random, size)
    elseif call.name == "join"
        return [make_text(random, 8) for _ in 1:size], (type == "Char" ? ',' : ", " for type in types[2:end])...
    elseif call.name == "repeat"
        return types[1] == "Char" ? ' ' : "ab", size
    elseif call.name in ("lpad", "rpad")
        return make_text(random, 10), size, (type == "Char" ? '0' : "ab" for type in types[3:end])...
    elseif types == ["Char"]
        return (rand(random, size == 10 ? ('a':'z') : ('é', 'ő', 'É', 'Σ', '日')),)
    elseif call.name == "clamp"
        return types[1] == "Int" ? (rand(random, -100:200), 0, 100) : (randn(random), 0.0, 1.0)
    end
    make_value(type) = type == "String" ? make_text(random, size) : type == "Char" ? ';' : type == "Int" ? rand(random, 1:1000) : 100 * randn(random)
    return Tuple(make_value(type) for type in types)
end

has_size(call) = call.name in ("startswith", "endswith", "occursin", "join", "repeat", "textwidth", "lowercase", "uppercase", "isletter", "lpad", "rpad")

const TIMER_TEXT = DRIVER_FUNCTIONS * CLOCK_FUNCTIONS * join((make_timer(number, call) for (number, call) in enumerate(LIBRARY_CALLS)), "\n")
const PROGRAM = compile_program(LIBRARY_TEXT * "\n" * TIMER_TEXT)
const OWN_MODULE, BASE_MODULE = define_in_julia(LIBRARY_TEXT * "\n" * TIMER_TEXT), define_in_julia(TIMER_TEXT)

read_time(text) = first(read_results(text)) / 1000
read_time(julia_module, number, text) = read_time(Base.invokelatest(() -> getglobal(julia_module, Symbol("time_$number"))(text)))

println("| Call | Size | Julia, ns | Julia with our code, ns | Giulia, ns | Giulia against Julia |\n|---|---|---|---|---|---|")
for (number, call) in enumerate(LIBRARY_CALLS), size in (has_size(call) ? (10, 10_000) : (10,))
    random = MersenneTwister(1)
    text = write_arguments([make_arguments(random, call, size) for _ in 1:(size > 1000 ? 4 : 64)])
    answer = only(run_calls(PROGRAM, ["time_$number" => text]))
    answer.outcome == Giulia.passed || error("$(describe_call(call)) ends with $(answer.text)")
    base, own, given = read_time(BASE_MODULE, number, text), read_time(OWN_MODULE, number, text), read_time(answer.text)
    println("| `$(describe_call(call))` | $size | ", join(round.((base, own, given, given / base); digits = 2), " | "), " |")
end
