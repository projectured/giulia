# gen320.jl <seed> <count> <file>: methods with a type parameter for tuples with names, beside an open method, called in the run
using Random
const HEAD = """
abstract type Shape end

struct Circle <: Shape
    size::Int
end

struct Box{T}
    value::T
end

function hide(value)::Any
    return value
end

"""
include_string(Main, HEAD)
seed, count, file = parse(Int, ARGS[1]), parse(Int, ARGS[2]), ARGS[3]
Random.seed!(seed)
# A part: the written type of the maker, and a value.
const PARTS = [("Int", "1"), ("Any", "1"), ("Any", "\"a\""), ("Real", "2"), ("Real", "2.5"), ("Union{Int,Nothing}", "1"), ("Union{Int,Nothing}", "nothing"), ("Shape", "Circle(1)"), ("String", "\"b\""),
               ("Box{Int}", "Box(1)"), ("Box", "Box(1)"), ("Box", "Box(\"c\")"), ("Any", "Box(1)"), ("Vector{Int}", "[1]"), ("Any", "nothing")]
const PATTERNS = ["T", "T", "Any", "Int", "Real", "Shape", "Box{T}", "Vector{T}", "Union{T,Nothing}", "Box", "Union{Int,Nothing}", "Number"]
const LIMITS = ["T", "T", "T<:Number", "T<:Real", "T<:Shape"]
function make_part(depth)
    if depth > 0 && rand() < 0.25
        inner = [make_part(0) for _ in 1:rand(1:2)]
        return rand(Bool) ? ("@NamedTuple{" * join(["$(n)::$(p[1])" for (n, p) in zip("cd", inner)], ", ") * "}", "(" * join(["$n = $(p[2])" for (n, p) in zip("cd", inner)], ", ") * ",)") :
                            ("Tuple{" * join(first.(inner), ",") * "}", "(" * join(last.(inner), ", ") * ",)")
    end
    return rand(PARTS)
end
function make_pattern(depth, names)
    parts = map(collect(names)) do _
        r = rand()
        depth > 0 && r < 0.15 && return make_pattern(0, rand(["c", "cd"]))
        depth > 0 && r < 0.25 && return "Tuple{" * join([rand(PATTERNS) for _ in 1:rand(1:2)], ",") * "}"
        return rand(PATTERNS)
    end
    text = "@NamedTuple{" * join(["$n::$p" for (n, p) in zip(names, parts)], ", ") * "}"
    return text
end
function wrap(text)
    r = rand()
    r < 0.12 && return "Union{Nothing,$text}"
    r < 0.2 && return "Tuple{Int,$text}"
    r < 0.26 && return "Vector{$text}"
    r < 0.32 && return "Union{Int,$text,String}"
    return text
end
out = open(file, "w"); print(out, HEAD, "\n%%START\n")
made = 0
while made < count
    definitions = String[]
    n = rand((1, 1, 1, 2))
    signatures = Set{String}()
    shape = rand(["a", "ab", "ab"])
    for k in 1:n
        pattern = wrap(make_pattern(1, shape))
        limit = contains(pattern, r"\bT\b") ? " where {$(rand(LIMITS))}" : ""
        pattern in signatures && continue
        push!(signatures, pattern)
        push!(definitions, "function pick(y::$(rand(["Int", "Int", "Integer", "Any"])), x::$pattern)::Int$limit\n    return $k\nend\n\n")
    end
    rand() < 0.8 && push!(definitions, "function pick(y, x)::Int\n    return 50\nend\n\n")
    makers, calls = String[], String[]
    for k in 1:8
        names = rand() < 0.8 ? shape : rand(["a", "ab", "ba", "abc"])
        parts = [make_part(1) for _ in names]
        type = "@NamedTuple{" * join(["$n::$(p[1])" for (n, p) in zip(names, parts)], ", ") * "}"
        value = "(" * join(["$n = $(p[2])" for (n, p) in zip(names, parts)], ", ") * ",)"
        r = rand()
        r < 0.1 && ((type, value) = ("Tuple{Int,$type}", "(1, $value)"))
        0.1 < r < 0.18 && ((type, value) = ("Vector{$type}", "$type[$value]"))
        0.18 < r < 0.3 && (type = "Union{Nothing,$type}")
        # The return of a maker with a written type gives the open part.
        push!(makers, "function make_$k()::$type\n    return $value\nend\n\n")
        push!(calls, rand(["pick(hide(1), make_$k())", "pick(hide(1), make_$k())", "pick(hide(\"s\"), make_$k())", "pick(1, make_$k())", "pick(hide(1), hide(make_$k()))"]))
    end
    space = Module()
    text = join(definitions) * join(makers)
    answers = String[]
    try
        include_string(space, HEAD * text)
    catch
        continue
    end
    for call in calls
        result = try
            string(Base.invokelatest(Core.eval, space, Meta.parse(call)))
        catch error
            message = Base.invokelatest(sprint, showerror, error)
            contains(message, "is ambiguous") ? "ambiguous" : error isa MethodError ? "none" : "throws"
        end
        push!(answers, result)
    end
    tests = join(["function test_$k()::Bool\n    return $call == $(answer in ("ambiguous", "none", "throws") ? 99 : answer)\nend\n\n" for (k, (call, answer)) in enumerate(zip(calls, answers))])
    print(out, text, tests, "%%EXPECT\n", join(["$k $answer $call\n" for (k, (call, answer)) in enumerate(zip(calls, answers))]), "%%END\n")
    global made += 1
end
close(out)
