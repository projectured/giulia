# Small programs that put a closure of the method, alone or in a pair, a tuple, a struct, a list or a dictionary, into each kind of place of `PlacePrograms.jl`. Each program calls the closure that the place gives back.
# `PlacePrograms.jl` must be there first. The programs need `CLOSURE_START` before them.

const CLOSURE_START = """
    struct Box{T}
        value::T
    end
    struct Call
        make::Function
    end
    function Base.convert(::Type{Call}, make::Function)
        return Call(make)
    end
    function call_inside(value)::String
        if value isa Function
            return string("called ", value())
        elseif value isa Pair
            return string(call_inside(value.first), " => ", call_inside(value.second))
        elseif value isa Tuple{Any,Any}
            return string("(", call_inside(value[1]), ", ", call_inside(value[2]), ")")
        elseif value isa Box
            return string("Box(", call_inside(value.value), ")")
        elseif value isa Call
            return string("Call(", call_inside(value.make), ")")
        elseif value isa Vector
            text = "["
            for item in value
                text = string(text, call_inside(item), ";")
            end
            return string(text, "]")
        elseif value isa Dict
            text = "{"
            for (key, item) in value
                text = string(text, call_inside(key), ": ", call_inside(item), ";")
            end
            return string(text, "}")
        end
        return string(value)
    end
    """

# A type of a place, its first value, a value with a closure, and another one. `mode` is an argument of the method, which the closure takes from it.
const CLOSURE_TYPES = [("Function", "hide", "() -> mode + 1", "1"), ("Any", "0", "\"a\" => (() -> mode + 1)", "() -> mode"), ("Union{Nothing,Function}", "nothing", "() -> mode + 1", "1"), ("Call", "Call(hide)", "() -> mode + 1", "1"),
    ("Pair{String,Function}", "\"\" => hide", "\"a\" => (() -> mode + 1)", "\"a\" => mode"), ("Pair{String,Any}", "\"\" => 0", "\"a\" => (() -> mode + 1)", "1 => (() -> mode)"), ("Pair{Function,String}", "hide => \"\"", "(() -> mode + 1) => \"a\"", "\"a\" => (() -> mode)"),
    ("Pair{Any,Any}", "1 => 2", "\"a\" => (() -> mode + 1)", "(\"a\", () -> mode)"), ("Pair", "1 => 2", "\"a\" => (() -> mode + 1)", "() -> mode"), ("Pair{Float64,Function}", "1.0 => hide", "mode => (() -> mode + 1)", "\"a\" => (() -> mode)"),
    ("Pair{String,Call}", "\"\" => Call(hide)", "\"a\" => (() -> mode + 1)", "\"a\" => mode"), ("Pair{String,Pair{String,Function}}", "\"\" => (\"\" => hide)", "\"a\" => (\"b\" => (() -> mode + 1))", "\"a\" => (() -> mode)"),
    ("Pair{String,Vector{Function}}", "\"\" => Function[]", "\"a\" => [() -> mode + 1]", "\"a\" => [mode]"), ("Union{Nothing,Pair{String,Function}}", "nothing", "\"a\" => (() -> mode + 1)", "\"a\" => mode"), ("Union{String,Pair{String,Any}}", "\"\"", "\"a\" => (() -> mode + 1)", "() -> mode"),
    ("Tuple{String,Function}", "(\"\", hide)", "(\"a\", () -> mode + 1)", "(\"a\", mode)"), ("Tuple{Float64,Function}", "(1.0, hide)", "(mode, () -> mode + 1)", "(() -> mode, 1)"), ("Tuple{Function,Function}", "(hide, hide)", "(() -> mode + 1, () -> mode + 2)", "(() -> mode, 1)"),
    ("Tuple{String,Call}", "(\"\", Call(hide))", "(\"a\", () -> mode + 1)", "(\"a\", mode)"), ("Tuple{Int,Pair{String,Function}}", "(1, \"\" => hide)", "(mode, \"a\" => (() -> mode + 1))", "(mode, () -> mode)"),
    ("Box{Function}", "Box{Function}(hide)", "Box{Function}(() -> mode + 1)", "Box(() -> mode)"), ("Box", "Box(1)", "Box(() -> mode + 1)", "() -> mode"), ("Vector{Function}", "Function[]", "[() -> mode + 1, () -> mode + 2]", "[mode]"), ("Vector{Any}", "Any[]", "[() -> mode + 1]", "() -> mode"),
    ("Vector{Pair{String,Function}}", "Pair{String,Function}[]", "[\"a\" => (() -> mode + 1)]", "[\"a\" => mode]"), ("Vector{Call}", "Call[]", "[() -> mode + 1]", "[mode]"), ("Dict{String,Function}", "Dict{String,Function}()", "Dict(\"a\" => (() -> mode + 1))", "Dict(\"a\" => mode)"),
    ("Pair{String,Int}", "\"\" => 0", "\"a\" => mode", "\"a\" => (() -> mode)"), ("Tuple{String,Int}", "(\"\", 0)", "(\"a\", mode)", "(\"a\", () -> mode)")]

const CLOSURE_SOURCES = ["exact" => "V", "other" => "W", "any" => "hide(V)", "any other" => "hide(W)", "parameter" => "PARAMETER V", "parameter any" => "PARAMETER hide(V)", "variable some" => "VARIABLE 1", "element" => "Any[V][1]", "element exact" => "[V][1]", "part" => "(V, 1)[1]"]

"All programs: the name and the text of each one. `place_N(mode)` gives the text of what the closures give, and whether the value has the type of the place."
function list_closure_programs()
    programs = Pair{String,String}[]
    for (type, first_value, value, other) in CLOSURE_TYPES, place in PLACES, source in CLOSURE_SOURCES
        number = length(programs) + 1
        text = make_place_program(number, (type, "($first_value)", "($value)", "($other)"), place, source)
        text = replace(text, "function place_$number(mode::Int)" => "function value_$number(mode::Int)") * "function place_$number(mode::Int)\n value = value_$number(mode)\n return string(value isa $type, \" \", call_inside(value))\nend\n"
        push!(programs, "$type | $(first(place)) | $(first(source))" => text)
    end
    return programs
end
