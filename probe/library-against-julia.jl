# Do the ten functions of library-in-own-code.jl give the results of Julia, and how fast are they?
#
# Each kind of argument gets 10,000 random arguments, also arguments that give an error. Two results are equal when they have the same type
# and the same contents: a float has the same bits, a part of a text has the same place in the same text, and an error has the same type of
# exception. Two `NaN`s are equal, and a separate count shows a `NaN` with other bits: LLVM gives no rule for the bits of a `NaN` that an
# operation makes, and Julia itself gives `a + b` the bits of `a`, but `items[1] + b` the bits of `b`. Then each kind runs with 10 and with 10,000 elements beside the function of Julia. A time is the least of many rounds, in ns for
# one call. At the end, the program counts the lines of code of each section of library-in-own-code.jl.
#
# Run: julia --startup-file=no probe/library-against-julia.jl [<seed, 1>] [<arguments of each kind, 10000>] [<seconds of each time, 0.5>]
using Random
include("library-in-own-code.jl")

const SEED = parse(Int, get(ARGS, 1, "1"))
const COUNT = parse(Int, get(ARGS, 2, "10000"))
const SECONDS = parse(Float64, get(ARGS, 3, "0.5"))

# The random values

const PIECES = ["a", "b", "ab", ",", ", ", " ", "\n", "é", "€", "😀", "\xc3", "\xa9", "\xe2\x82", "\xff", "\xf0\x9f", "\xe9"]
const CHARACTERS = ['a', 'b', ',', ' ', '\n', 'é', '€', '😀', "\xc3"[1], "\xe2\x82"[1], "\xa9"[1], "\xff"[1]]
const SPECIAL_FLOATS = [0.0, -0.0, Inf, -Inf, NaN, -NaN, 1.0, -1.0, floatmin(Float64), floatmax(Float64), -floatmax(Float64),
                        nextfloat(0.0), prevfloat(-0.0), 0.1, 1.0e308, -1.0e-308]

function draw_length(random)
    choice = rand(random)
    choice < 0.70 && return rand(random, 0:40)
    choice < 0.95 && return rand(random, 41:400)
    return rand(random, 401:5000)
end

function draw_integers(random)
    scale = rand(random, 1:4)
    items = if scale == 1
        rand(random, -5:5, draw_length(random))
    elseif scale == 2
        rand(random, -1000:1000, draw_length(random))
    elseif scale == 3
        rand(random, Int, draw_length(random))
    else
        rand(random, 10^12:10^12 + 3000, draw_length(random))
    end
    for _ in 1:rand(random, 0:2)
        isempty(items) || (items[rand(random, 1:length(items))] = rand(random, (typemin(Int), typemax(Int), 0)))
    end
    return items
end

function draw_float(random)
    choice = rand(random)
    choice < 0.05 && return rand(random, SPECIAL_FLOATS)
    choice < 0.07 && return reinterpret(Float64, 0x7ff0000000000001 | rand(random, UInt64) & 0x800fffffffffffff)
    return randn(random) * 10.0^rand(random, -20:20)
end

function draw_floats(random)
    items = [draw_float(random) for _ in 1:draw_length(random)]
    if rand(random) < 0.3
        items = [rand(random, (-1.0, 1.0)) * rand(random, 1:1000) / 7 for _ in 1:length(items)]
    end
    return items
end

function draw_text(random)
    count = rand(random) < 0.9 ? rand(random, 0:30) : rand(random, 31:300)
    return join(rand(random, PIECES, count))
end

draw_texts(random) = [draw_text(random) for _ in 1:min(draw_length(random), 600)]
draw_pattern(random) = join(rand(random, PIECES, rand(random, 0:3)))

# The functions that the random arguments give to `map`, `filter` and `findfirst`. A function can give an error or a value that is no `Bool`.

square(x::Int) = x * x
divide_hundred(x::Int) = div(100, x)
is_large(x::Int) = x > 100
has_large_part(x::Int) = div(100, x) > 3
get_half(x::Int) = div(x, 2)
is_long(x::String) = ncodeunits(x) > 2
get_first_byte(x::String) = codeunit(x, 1)

const INTEGER_FUNCTIONS = (abs, square, string, divide_hundred, iseven)
const INTEGER_TESTS = (iseven, is_large, has_large_part, get_half)
const TEXT_FUNCTIONS = (ncodeunits, length, get_first_byte)
const TEXT_TESTS = (isempty, is_long)

function draw_integer_test(random, items)
    rand(random) < 0.5 || return rand(random, INTEGER_TESTS)
    return ==(isempty(items) || rand(random) < 0.3 ? rand(random, -5:5) : rand(random, items))
end

function draw_text_test(random, items)
    rand(random) < 0.5 || return rand(random, TEXT_TESTS)
    return ==(isempty(items) || rand(random) < 0.3 ? draw_text(random) : rand(random, items))
end

# The kinds of arguments. `draw` gives the arguments of one call, and `make` the arguments of one call with `size` elements for the times.

struct Kind
    name::String
    draw::Function
    make::Function
    in_julia::Function
    in_own_code::Function
    changes_argument::Bool
end

function push_all(items, values)
    for value in values
        push!(items, value)
    end
    return items
end

function push_all_own(items, values)
    for value in values
        push_item!(items, value)
    end
    return items
end

function make_text(random, size)
    return join([rand(random) < 0.15 ? "," : rand(random, ("a", "b", "é", "c")) for _ in 1:size])
end

const KINDS = [
    Kind("sum(::Vector{Int})", random -> (draw_integers(random),), (random, size) -> (rand(random, -1000:1000, size),),
         a -> sum(a[1]), a -> compute_sum(a[1]), false),
    Kind("sum(::Vector{Float64})", random -> (draw_floats(random),), (random, size) -> (randn(random, size),),
         a -> sum(a[1]), a -> compute_sum(a[1]), false),
    Kind("sort!(::Vector{Int})", random -> (draw_integers(random),), (random, size) -> (rand(random, Int, size),),
         a -> sort!(a[1]), a -> sort_items!(a[1]), true),
    Kind("sort!(::Vector{Float64})", random -> (draw_floats(random),), (random, size) -> (randn(random, size),),
         a -> sort!(a[1]), a -> sort_items!(a[1]), true),
    Kind("sort!(::Vector{String})", random -> (draw_texts(random),), (random, size) -> ([make_text(random, 8) for _ in 1:size],),
         a -> sort!(a[1]), a -> sort_items!(a[1]), true),
    Kind("map(f, ::Vector{Int})", random -> (rand(random, INTEGER_FUNCTIONS), draw_integers(random)), (random, size) -> (abs, rand(random, Int, size)),
         a -> map(a[1], a[2]), a -> map_items(a[1], a[2]), false),
    Kind("map(f, ::Vector{String})", random -> (rand(random, TEXT_FUNCTIONS), draw_texts(random)),
         (random, size) -> (ncodeunits, [make_text(random, 8) for _ in 1:size]), a -> map(a[1], a[2]), a -> map_items(a[1], a[2]), false),
    Kind("filter(f, ::Vector{Int})", random -> (rand(random, INTEGER_TESTS), draw_integers(random)), (random, size) -> (iseven, rand(random, Int, size)),
         a -> filter(a[1], a[2]), a -> filter_items(a[1], a[2]), false),
    Kind("filter(f, ::Vector{String})", random -> (rand(random, TEXT_TESTS), draw_texts(random)),
         (random, size) -> (is_long, [make_text(random, rand(random, 1:4)) for _ in 1:size]), a -> filter(a[1], a[2]), a -> filter_items(a[1], a[2]), false),
    Kind("findfirst(f, ::Vector{Int})", random -> (items = draw_integers(random); (draw_integer_test(random, items), items)),
         (random, size) -> (==(-1), rand(random, 0:1000, size)), a -> findfirst(a[1], a[2]), a -> find_first(a[1], a[2]), false),
    Kind("findfirst(f, ::Vector{String})", random -> (items = draw_texts(random); (draw_text_test(random, items), items)),
         (random, size) -> (==("x"), [make_text(random, 8) for _ in 1:size]), a -> findfirst(a[1], a[2]), a -> find_first(a[1], a[2]), false),
    Kind("findfirst(::String, ::String)", random -> (draw_pattern(random), draw_text(random)),
         (random, size) -> ("ac,", make_text(random, size)), a -> findfirst(a[1], a[2]), a -> find_first(a[1], a[2]), false),
    Kind("split(::String, ::Char)", random -> (draw_text(random), rand(random, CHARACTERS)), (random, size) -> (make_text(random, size), ','),
         a -> split(a[1], a[2]), a -> split_text(a[1], a[2]), false),
    Kind("split(::String, ::String)", random -> (draw_text(random), draw_pattern(random)), (random, size) -> (make_text(random, size), ",a"),
         a -> split(a[1], a[2]), a -> split_text(a[1], a[2]), false),
    Kind("join(::Vector{String}, ::String)", random -> (draw_texts(random), draw_pattern(random)),
         (random, size) -> ([make_text(random, 8) for _ in 1:size], ", "), a -> join(a[1], a[2]), a -> join_texts(a[1], a[2]), false),
    Kind("join(::Vector{SubString{String}}, ::String)", random -> (split(draw_text(random), rand(random, CHARACTERS)), draw_pattern(random)),
         (random, size) -> (split(make_text(random, 8 * size), ','), ", "), a -> join(a[1], a[2]), a -> join_texts(a[1], a[2]), false),
    Kind("join(::Vector{Int}, ::String)", random -> (draw_integers(random), draw_pattern(random)), (random, size) -> (rand(random, -1000:1000, size), ", "),
         a -> join(a[1], a[2]), a -> join_texts(a[1], a[2]), false),
    Kind("replace(::String, ::Pair{String,String})", random -> (draw_text(random), draw_pattern(random) => draw_pattern(random)),
         (random, size) -> (make_text(random, size), ",a" => "; "), a -> replace(a[1], a[2]), a -> replace_text(a[1], a[2]), false),
    Kind("replace(::String, ::Pair{Char,Char})", random -> (draw_text(random), rand(random, CHARACTERS) => rand(random, CHARACTERS)),
         (random, size) -> (make_text(random, size), ',' => ';'), a -> replace(a[1], a[2]), a -> replace_text(a[1], a[2]), false),
    Kind("push!(::Vector{Int}, ::Int)", random -> (draw_integers(random), draw_integers(random)), (random, size) -> (Int[], rand(random, Int, size)),
         a -> push_all(a[1], a[2]), a -> push_all_own(a[1], a[2]), true),
    Kind("push!(::Vector{String}, ::String)", random -> (draw_texts(random), draw_texts(random)),
         (random, size) -> (String[], [make_text(random, 8) for _ in 1:size]), a -> push_all(a[1], a[2]), a -> push_all_own(a[1], a[2]), true),
    Kind("string(::Int)", random -> (rand(random, draw_integers(random) ∪ [0]),), (random, size) -> (rand(random, Int),),
         a -> string(a[1]), a -> make_string(a[1]), false),
]

# The comparison

is_same(a, b) = false
is_same(a::T, b::T) where {T<:Union{Int,UInt8,Bool,Nothing}} = a === b
is_same(a::UnitRange{Int}, b::UnitRange{Int}) = first(a) == first(b) && last(a) == last(b)
const OTHER_NAN_BITS = Ref(0)

function is_same(a::Float64, b::Float64)
    reinterpret(UInt64, a) == reinterpret(UInt64, b) && return true
    a != a && b != b && (OTHER_NAN_BITS[] += 1; return true)
    return false
end
is_same(a::String, b::String) = a == b
is_same(a::SubString{String}, b::SubString{String}) = a.string === b.string && a.offset == b.offset && a.ncodeunits == b.ncodeunits
is_same(a::Vector{T}, b::Vector{T}) where {T} = length(a) == length(b) && all(index -> is_same(a[index], b[index]), eachindex(a))
is_same(a::Exception, b::Exception) = typeof(a) == typeof(b)

function run_safely(work, arguments)
    try
        return work(arguments)
    catch exception
        return exception
    end
end

function show_short(value)
    text = repr(value)
    return ncodeunits(text) > 300 ? first(text, 300) * "…" : text
end

function compare_kind(kind::Kind, number::Int)
    random = Xoshiro(SEED * 1000 + number)
    differences = 0
    errors = 0
    OTHER_NAN_BITS[] = 0
    for _ in 1:COUNT
        arguments = kind.draw(random)
        expected = run_safely(kind.in_julia, deepcopy(arguments))
        found = run_safely(kind.in_own_code, deepcopy(arguments))
        errors += expected isa Exception
        if !is_same(expected, found)
            differences += 1
            if differences <= 3
                println("  difference: ", kind.name, " of ", show_short(arguments))
                println("    Julia: ", show_short(expected))
                println("    own:   ", show_short(found))
            end
        end
    end
    return differences, errors, OTHER_NAN_BITS[]
end

# The times

const SINK = Ref{Any}(nothing)

function measure_batch(work, arguments, copies, batch::Int)
    start = time_ns()
    if copies === nothing
        for _ in 1:batch
            SINK[] = work(arguments)
        end
    else
        for index in 1:batch
            SINK[] = work(copies[index])
        end
    end
    return (time_ns() - start) / batch
end

# The two functions run in turns, so that a change of the load of the machine reaches both.
function measure_kind(kind::Kind, size::Int, random)
    arguments = kind.make(random, size)
    kind.in_julia(deepcopy(arguments))
    kind.in_own_code(deepcopy(arguments))
    start = time_ns()
    kind.in_julia(deepcopy(arguments))
    once = max(time_ns() - start, 1)
    batch = clamp(round(Int, 50_000 / once), 1, 10_000)
    best_julia = Inf
    best_own = Inf
    rounds = 0
    finish = time() + SECONDS
    while rounds < 10 || time() < finish
        copies = kind.changes_argument ? [deepcopy(arguments) for _ in 1:batch] : nothing
        best_julia = min(best_julia, measure_batch(kind.in_julia, arguments, copies, batch))
        copies = kind.changes_argument ? [deepcopy(arguments) for _ in 1:batch] : nothing
        best_own = min(best_own, measure_batch(kind.in_own_code, arguments, copies, batch))
        rounds += 1
    end
    return best_julia, best_own
end

# The lines

function count_section_lines(path)
    lines = Dict{String,Int}()
    section = ""
    for line in eachline(path)
        if startswith(line, "# Library: ")
            section = line[length("# Library: ") + 1:end]
            lines[section] = 0
        elseif section != "" && !isempty(strip(line)) && !startswith(strip(line), "#")
            lines[section] += 1
        end
    end
    return lines
end

function main()
    println("Julia ", VERSION, ", seed ", SEED, ", ", COUNT, " arguments of each kind, ", Sys.CPU_NAME)
    println("\n| Kind | Arguments | Of them an error in Julia | Differences | A `NaN` with other bits |\n|---|---|---|---|---|")
    total = 0
    for (number, kind) in enumerate(KINDS)
        differences, errors, other_bits = compare_kind(kind, number)
        total += differences
        println("| `", kind.name, "` | ", COUNT, " | ", errors, " | ", differences, " | ", other_bits, " |")
    end
    println("\nAll differences: ", total)
    println("\n| Kind | Elements | Julia, ns | Own code, ns | Own / Julia |\n|---|---|---|---|---|")
    random = Xoshiro(SEED)
    for kind in KINDS
        for size in (kind.name == "string(::Int)" ? (1,) : (10, 10_000))
            julia_time, own_time = measure_kind(kind, size, random)
            println("| `", kind.name, "` | ", size, " | ", round(julia_time; sigdigits = 3), " | ", round(own_time; sigdigits = 3), " | ",
                    round(own_time / julia_time; digits = 2), " |")
        end
    end
    lines = count_section_lines(joinpath(@__DIR__, "library-in-own-code.jl"))
    println("\n| Section | Lines of code |\n|---|---|")
    for (section, count) in sort!(collect(lines); by = first)
        println("| ", section, " | ", count, " |")
    end
end

main()
