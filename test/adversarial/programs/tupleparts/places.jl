# places.jl <seed> <count> <file>: a tuple with parts that only the run knows goes into a place with a type: a variable, a field, an element, a result, a keyword, a check, a block with two values. Each line of the file is
# a function in JSON with the text that stock Julia gives.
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
function tuple_type()
    r = rand(R)
    r < 0.5 && return string("Tuple{", pick(PARTS...), ",", pick(PARTS...), "}")
    r < 0.62 && return string("Tuple{Vararg{", pick(PARTS...), "}}")
    r < 0.72 && return string("Tuple{", pick(PARTS...), ",Vararg{", pick(PARTS...), "}}")
    r < 0.78 && return "Tuple"
    r < 0.92 && return string("@NamedTuple{a::", pick(PARTS...), ",b::", pick(PARTS...), "}")
    r < 0.95 && return "NamedTuple"
    return string("Tuple{Tuple{", pick(PARTS...), ",Int},", pick(PARTS...), "}")
end
function place_type()
    r = rand(R)
    r < 0.25 && return tuple_type()
    r < 0.6 && return string("Union{Nothing,", tuple_type(), "}")
    r < 0.75 && return string("Union{Int,", tuple_type(), "}")
    r < 0.85 && return string("Union{Nothing,Int,", tuple_type(), "}")
    return string("Union{", tuple_type(), ",", tuple_type(), "}")
end
part() = (v = pick(VALUES...); rand(R) < 0.5 ? string("hide(", v, ")") : v)
function make_value(type)
    named = contains(type, "NamedTuple") && rand(R) < 0.9
    r = rand(R)
    named && return string("(a = ", part(), ", b = ", part(), ")")
    contains(type, "Tuple{Tuple") && r < 0.8 && return string("((", part(), ", ", part(), "), ", part(), ")")
    r < 0.75 && return string("(", part(), ", ", part(), ")")
    r < 0.82 && return string("(", part(), ",)")
    r < 0.9 && return string("(", part(), ", ", part(), ", ", part(), ")")
    r < 0.94 && return "()"
    return part()
end
# The definitions before the function, the lines of its body, and the value to show.
function write_place(k, type, value, other)
    r = rand(1:13)
    r == 1 && return ("", "place::$type = $value", "place")
    r == 2 && return ("struct Row$k\n    place::$type\nend\n", "", "Row$k($value).place")
    r == 3 && return ("mutable struct Pen$k\n    place::$type\nend\n", "pen = Pen$k($other)\n        pen.place = $value", "pen.place")
    r == 4 && return ("function make_$k(flag::Bool)::$type\n    if flag\n        return $value\n    end\n    return $other\nend\n", "", "make_$k(true)")
    r == 5 && return ("", "list = $type[$other, $value]", "list[2]")
    r == 6 && return ("", "list = $type[$other]\n        push!(list, $value)", "list[2]")
    r == 7 && return ("", "list = $type[$other]\n        list[1] = $value", "list[1]")
    r == 8 && return ("function take_$k(; place::$type = $other)::String\n    return show_value(place)\nend\n", "", "take_$k(; place = $value)")
    r == 9 && return ("", "", "$value::$type")
    r == 10 && return ("function take_$k(place::$type)::String\n    return show_value(place)\nend\n", "", "take_$k($value)")
    r == 11 && return ("", "place = hide(true) === true ? $value : $other", "place isa $type ? place : \"no\"")
    r == 12 && return ("", "place::$type = $other\n        for index in 1:2\n            place = index == 2 ? $value : place\n        end", "place")
    return ("function take_$k(place::$type, count::Int)::String\n    if count == 0\n        return show_value(place)\n    end\n    return take_$k($value, count - 1)\nend\n", "", "take_$k($other, 1)")
end
json(text) = string("\"", escape_string(text), "\"")
Random.seed!(parse(Int, ARGS[1]))
open(ARGS[3], "w") do io
    println(io, "{\"head\":", json(HEAD), "}")
    for k in 1:parse(Int, ARGS[2])
        type = place_type(); value = make_value(type); space = Module(); include_string(space, HEAD)
        other = ""
        for _ in 1:60       # the first value must fit
            other = replace(make_value(type), "hide" => ""); fits = try Core.eval(space, Meta.parse("$other isa $type")) catch; false end
            fits && break
            other = startswith(type, "Union{Nothing") ? "nothing" : ""
            other == "nothing" && break
        end
        other == "" && continue
        before, body, shown = write_place(k, type, value, other)
        if contains(shown * body, " ? ")     # no `? :` as a value: the same with `if`
            before = string(before, "function choose_$k(flag, first, second)\n    if flag\n        return first\n    end\n    return second\nend\n")
            body = replace(body, "hide(true) === true ? $value : $other" => "$other\n        if hide(true) === true\n            place = $value\n        end", "place = index == 2 ? $value : place" => "if index == 2\n                place = $value\n            end")
            shown = replace(shown, "place isa $type ? place : \"no\"" => "choose_$k(place isa $type, place, \"no\")")
        end
        text = string(before, "function ask_$k()::String\n    try\n        ", body == "" ? "" : string(body, "\n        "), "return show_value(", shown, ")\n    catch exception\n        return \"error\"\n    end\nend\n")
        result = try include_string(space, text); Base.invokelatest(() -> Base.invokelatest(getglobal(space, Symbol("ask_$k")))) catch e; string("THROWS ", e) end
        println(io, "{\"k\":", k, ",\"text\":", json(text), ",\"result\":", json(replace(result, r"Main\.(var\"[^\"]*\"|anonymous)\." => "")), "}")
    end
end
