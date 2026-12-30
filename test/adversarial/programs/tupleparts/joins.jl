# joins.jl <seed> <count> <file>: a function gives one of two or three tuples, and an operation uses the result: `isa`, `::`, `==`, `===`, `isequal`, `hash`, `typeof`, `in`, a dictionary, a list, a call, a closure, a loop. Each line of
# the file is a function in JSON with the text that stock Julia gives. places.py runs the file.
using Random
const R = MersenneTwister(parse(Int, ARGS[1])); pick(items...) = rand(R, collect(items))
const HEAD = """
struct Circle
    size::Int
end
struct Box{T}
    item::T
end
function hide(value)::Any
    return value
end
function show_value(value)::String
    if value isa Tuple
        text = "("
        for part in value
            text = string(text, show_value(part), ";")
        end
        return string(text, ")")
    end
    return string(value)
end
"""
const PARTS = ["Any", "Int", "Int", "Real", "String", "Circle", "Union{Nothing,Int}", "Box", "Box{Int}"]
const VALUES = ["1", "1", "2", "\"a\"", "Circle(1)", "nothing", "Box(1)", "2.5", "true"]
const TESTS = ["Tuple{Int,Int}", "Tuple{Int,Any}", "Tuple{Union{Nothing,Int},Int}", "Tuple{Nothing,Nothing}", "Tuple{Vararg{Int}}", "Tuple{Any,Vararg{Int}}", "Tuple", "Union{Nothing,Tuple{Int,Int}}", "Tuple{Real,Real}", "Tuple{String,Int}", "Tuple{Union{Nothing,String},Any}", "Tuple{Union{Nothing,Circle},Any}", "Tuple{Int}", "Tuple{Bool,Int}"]
const PLAIN = ["1", "2", "nothing", "nothing", "\"a\"", "Circle(1)", "2.5", "true", "Box(1)", "'c'", ":a"]
function make_tuple(count, named, firsts)
    parts = [rand(R) < 0.5 ? firsts[index] : pick("nothing", "nothing", PLAIN...) for index in 1:count]
    parts = [rand(R) < 0.12 ? "hide($part)" : part for part in parts]
    named && return string("(", join([string(name, " = ", part) for (name, part) in zip(["a", "b", "c"], parts)], ", "), length(parts) == 1 ? ",)" : ")")
    return string("(", join(parts, ", "), length(parts) == 1 ? ",)" : ")")
end
function write_operation(k, value, other, count, named)
    test = named ? string("@NamedTuple{", join([string(name, "::", pick("Int", "Any", "Union{Nothing,Int}", "String", "Nothing")) for name in ["a", "b", "c"][1:count]], ","), "}") : pick(TESTS...)
    index = rand(R, 1:count)
    r = rand(1:22)
    r == 1 && return ("", "value isa $test")
    r == 2 && return ("", "show_value(value::$test)")
    r == 3 && return ("", "value == $other")
    r == 4 && return ("", "value === $other")
    r == 5 && return ("", "isequal(value, $other)")
    r == 6 && return ("", "hash(value) == hash($other)")
    r == 7 && return ("", "typeof(value) === typeof($other)")
    r == 8 && return ("", "value in [$other, $value]")
    r == 9 && return ("", "get(Dict{Any,Int}($other => 1), value, 0)")
    r == 10 && return ("function take_$k(value)::Int\n    return 1\nend\nfunction take_$k(value::$test)::Int\n    return 2\nend\n", "take_$k(value)")
    r == 11 && return ("function take_$k(value::T, other::T)::Bool where {T}\n    return true\nend\nfunction take_$k(value, other)::Bool\n    return false\nend\n", "take_$k(value, $other)")
    r == 12 && return ("", "string(value)")
    r == 13 && return ("", "value[$index] isa Int")
    r == 14 && return ("", "show_value(value[$index])")
    r == 15 && return ("", "show_value(map(part -> part === nothing, value))")
    r == 16 && return ("", "[value, $other][1] == value")
    r == 17 && return ("", "show_value(first([value]))")
    r == 18 && return ("", "count(part -> part isa Union{Nothing,Int}, value)")
    r == 19 && return ("", "show_value((value..., 1))")
    r == 20 && return ("", "show_value((value, 1)[1])")
    r == 21 && return ("function take_$k(value)::Any\n    try\n        throw(value)\n    catch exception\n        return exception\n    end\nend\n", "take_$k(value) == value")
    return ("", "typeof(value)")
end
json(text) = string("\"", escape_string(text), "\"")
Random.seed!(parse(Int, ARGS[1]))
open(ARGS[3], "w") do io
    println(io, "{\"head\":", json(HEAD), "}")
    for k in 1:parse(Int, ARGS[2])
        space = Module(); include_string(space, HEAD)
        count = pick(1, 2, 2, 2, 3); named = rand(R) < 0.2
        firsts = [pick("1", "1", PLAIN...) for _ in 1:count]
        values = [make_tuple(count, named, firsts) for _ in 1:3]
        before, shown = write_operation(k, values[1], pick(values...), count, named)
        chosen = rand(R, 1:3)
        text = string(before, "function find_$k(place::Int)\n    if place == 1\n        return ", values[1], "\n    end\n    if place == 2\n        return ", values[2], "\n    end\n    return ", values[rand(R) < 0.6 ? 1 : 3], "\nend\n",
            "function ask_$k()::String\n    try\n        value = find_$k($chosen)\n        return string(", shown, ")\n    catch exception\n        return \"error\"\n    end\nend\n")
        result = try include_string(space, text); Base.invokelatest(() -> Base.invokelatest(getglobal(space, Symbol("ask_$k")))) catch e; string("THROWS ", e) end
        println(io, "{\"k\":", k, ",\"text\":", json(text), ",\"result\":", json(replace(result, r"Main\.(var\"[^\"]*\"|anonymous)\." => "")), "}")
    end
end
