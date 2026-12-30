# Small programs for each kind of place with a type: a field, an element of an array, a key and a value of a dictionary, a result, a scoped value, a keyword and a part of a tuple. Each place gets each kind of value:
# one that fits, one that does not fit, and one that only the run knows. `PlacesWithType.jl` uses them. A question about all 8,400 programs needs parts of 500, because its memory grows.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

const PLACE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl", "function.gl", "text.gl", "character.gl",
                                                    "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl"]), "\n") * "\n" * TEXT_FUNCTIONS

const PLACE_START = """
    abstract type Shape end
    struct Dot <: Shape
        x::Int
    end
    struct Line <: Shape
        size::Int
    end
    function hide(value::Any)::Any
        return value
    end
    function make_shape(is_dot::Bool)::Shape
        if is_dot
            return Dot(1)
        end
        return Line(2)
    end
    """

# A type of a place, its first value, a value that fits, and one that does not fit or that Julia changes.
const PLACE_TYPES = [("Int", "0", "2", "2.0"), ("Float64", "0.0", "1.5", "2"), ("String", "\"\"", "\"a\"", "1"), ("Bool", "false", "true", "1"), ("Symbol", ":b", ":a", "1"), ("Any", "0", "1", "\"a\""),
    ("Vector{String}", "String[]", "[\"a\"]", "Any[\"a\"]"), ("Vector{Any}", "Any[]", "Any[1]", "[1]"), ("Vector{Float64}", "Float64[]", "[1.5]", "[1]"), ("Vector", "Any[]", "[1]", "1"), ("Vector{Dot}", "Dot[]", "[Dot(1)]", "Any[Dot(1)]"),
    ("Dict{Int,Any}", "Dict{Int,Any}()", "Dict{Int,Any}(1 => 2)", "Dict(1 => 2)"), ("Dict{String,Int}", "Dict{String,Int}()", "Dict(\"a\" => 2)", "1"), ("Set{Int}", "Set{Int}()", "Set([1])", "1"),
    ("Pair{String,Any}", "Pair{String,Any}(\"\", 0)", "Pair{String,Any}(\"a\", 1)", "(\"a\" => 1)"), ("Union{Nothing,Int}", "nothing", "3", "3.0"), ("Union{Nothing,Vector{String}}", "nothing", "[\"a\"]", "1"),
    ("Union{Int,String}", "0", "\"a\"", "nothing"), ("Shape", "Dot(0)", "Dot(1)", "1"), ("Dot", "Dot(0)", "Dot(1)", "Line(1)"), ("Union{Nothing,Shape}", "nothing", "Line(1)", "1"),
    ("Tuple{Int,Any}", "(0, 0)", "(1, 2)", "(1.0, 2)"), ("Tuple{Int,Int}", "(0, 0)", "(1, 2)", "(1, 2.0)"), ("Tuple{Dot,Tuple{Int,Int}}", "(Dot(0), (0, 0))", "(Dot(1), (1, 2))", "1"), ("Tuple", "()", "(1, 2)", "1"),
    ("@NamedTuple{a::Int,b::Any}", "(a = 0, b = 0)", "(a = 1, b = 2)", "1"), ("Function", "hide", "make_shape", "1"), ("Type", "Int", "Dot", "1")]

# How the value comes to its place. `V` is a value that fits, `W` is the other one, and `N` is the number of the program.
const PLACE_SOURCES = ["exact" => "V", "any" => "hide(V)", "any other" => "hide(W)", "any nothing" => "hide(nothing)", "maybe some" => "maybe_N(1)", "maybe nothing" => "maybe_N(0)", "one of two" => "choose_N(1)", "the other of two" => "choose_N(0)",
    "variable some" => "VARIABLE 1", "variable nothing" => "VARIABLE 0", "parameter" => "PARAMETER V", "parameter any" => "PARAMETER hide(V)", "element" => "Any[V][1]", "element exact" => "[V][1]", "part" => "(hide(V), 1)[1]"]

# The body of the function for a place of the type `T` that gets `VALUE`.
const PLACES = ["field" => "return Holder_N(VALUE).place", "field with a parameter" => "return Case_N{T}(VALUE).place", "field that changes" => "holder = Holder_N(FIRST)\nholder.place = VALUE\nreturn holder.place", "element of a list" => "return T[VALUE][1]",
    "element that changes" => "items = T[FIRST]\nitems[1] = VALUE\nreturn items[1]", "push" => "items = T[]\npush!(items, VALUE)\nreturn items[1]", "dictionary value" => "entries = Dict{Int,T}()\nentries[1] = VALUE\nreturn entries[1]",
    "dictionary key" => "entries = Dict{T,Int}()\nentries[VALUE] = 1\nreturn first(keys(entries))", "dictionary pair" => "return Dict{Int,T}(1 => VALUE)[1]", "value with a type" => "return (VALUE)::T", "result" => "return give_N(VALUE)", "scoped value" => "return with(SCOPED_N => VALUE) do\n return SCOPED_N[]\nend", "keyword" => "return take_N(; place = VALUE)", "inner constructor" => "return Inner_N(VALUE).place",
    "two elements" => "names = String[\"\"]\nitems = T[FIRST]\nnames[1], items[1] = \"a\", VALUE\nreturn items[1]", "two fields" => "holder = Holder_N(FIRST)\nholder.count, holder.place = 1, VALUE\nreturn holder.place", "two parts of a value" => "items = T[FIRST]\ncounts = [0]\npair = (1, VALUE)\ncounts[1], items[1] = pair\nreturn items[1]", "tuple result" => "return pair_N(VALUE)[2]", "tuple field" => "return Double_N((1, VALUE)).pair[2]", "tuple element" => "return Tuple{Int,T}[(1, VALUE)][1][2]"]

"The definitions of one program and its call."
function make_place_program(number, (type, first_value, value, other), (place_name, place), (source_name, source))
    before, given, parameter = "", replace(source, "V" => value, "W" => other), ""
    if startswith(source, "VARIABLE")
        before = "given = nothing\nif mode == $(source[end])\n given = $value\nend\n"
        given = "given"
    elseif startswith(source, "PARAMETER ")
        parameter = replace(chopprefix(source, "PARAMETER "), "V" => value)
        given = "given"
    end
    fill(text) = replace(replace(text, "FIRST" => first_value, "VALUE" => given, r"\bT\b" => type), r"_N\b" => "_$number")
    body = before * fill(place)
    definitions = """
        mutable struct Holder_$number
            place::$type
            count::Int
            function Holder_$number(place)
                return new(place, 0)
            end
        end
        struct Case_$number{T}
            place::T
        end
        struct Inner_$number
            place::$type
            function Inner_$number(place)
                return new(place)
            end
        end
        struct Double_$number
            pair::Tuple{Int,$type}
        end
        """
    used(name) = occursin("$(name)_$number", body)
    text = ""
    for definition in split(definitions, r"(?<=^end)\n"m; keepempty = false)
        name = match(r"struct (\w+?)_\d", definition)
        name !== nothing && used(name[1]) && (text *= definition * "\n")
    end
    used("maybe") && (text *= "function maybe_$number(count::Int)::Union{Nothing,$(find_static_type(value))}\n if count == 1\n  return $value\n end\n return nothing\nend\n")
    used("choose") && (text *= "function choose_$number(count::Int)\n if count == 1\n  return $value\n end\n return $other\nend\n")
    used("give") && (text *= "function give_$number(value)::$type\n return value\nend\n")
    used("pair") && (text *= "function pair_$number(value)::Tuple{Int,$type}\n return (1, value)\nend\n")
    used("take") && (text *= "function take_$number(; place::$type = $first_value)\n return place\nend\n")
    # The first value of a scoped value is a number, a text, `true` or `nothing`.
    scoped_type = occursin(r"^[\w.\"]+$", first_value) && !(first_value in ("hide", "Int")) ? type : "Union{Nothing,$type}"
    used("SCOPED") && (text *= "const SCOPED_$number = ScopedValue{$scoped_type}($(scoped_type == type ? first_value : "nothing"))\n")
    if parameter == ""
        text *= "function place_$number(mode::Int)\n$body\nend\n"
    else
        text *= "function inner_$number(given::P) where {P}\n$body\nend\nfunction place_$number(mode::Int)\n return inner_$number($parameter)\nend\n"
    end
    return text
end

find_static_type(value) = startswith(value, "\"") ? "String" : startswith(value, ":") ? "Symbol" : value in ("true", "false") ? "Bool" : startswith(value, "[\"") ? "Vector{String}" : startswith(value, "Any[") ? "Vector{Any}" : value == "[1]" ? "Vector{Int}" :
    value == "[1.5]" ? "Vector{Float64}" : value == "[Dot(1)]" ? "Vector{Dot}" : startswith(value, "Dict{Int,Any}") ? "Dict{Int,Any}" : startswith(value, "Dict(\"") ? "Dict{String,Int}" : startswith(value, "Set") ? "Set{Int}" :
    startswith(value, "Pair{String,Any}") ? "Pair{String,Any}" : value == "Dot(1)" ? "Dot" : value == "Line(1)" ? "Line" : value == "(Dot(1), (1, 2))" ? "Tuple{Dot,Tuple{Int,Int}}" : startswith(value, "(a =") ? "@NamedTuple{a::Int,b::Int}" :
    startswith(value, "(") ? "Tuple{Int,Int}" : value == "make_shape" ? "Function" : value == "Dot" ? "Type" : occursin(".", value) ? "Float64" : "Int"

"All programs: the name and the text of each one."
function list_place_programs()
    programs = Pair{String,String}[]
    for type in PLACE_TYPES, place in PLACES, source in PLACE_SOURCES
        push!(programs, "$(type[1]) | $(first(place)) | $(first(source))" => make_place_program(length(programs) + 1, type, place, source))
    end
    return programs
end

"The first error of each program that has one, from one question about all programs together."
function find_place_errors(programs; start = PLACE_LIBRARY * PLACE_START)
    errors = Dict{Int,String}()
    for (slot, line, message) in find_errors(ask_about(start * join(last.(programs))))
        found = collect(eachmatch(r"_(\d+)\b", slot))
        isempty(found) && continue
        get!(errors, parse(Int, found[1][1]), "$slot, line $line: $message")
    end
    return errors
end
