# Small programs for the type that the check knows of a value against the type of its place. Both types come from one list, also with tuples, pairs, lists and dictionaries that have an open part. The value has both types
# when a value of the list has them. `PlacePrograms.jl` must be there first, because it has `PLACE_START`.

abstract type Shape end
struct Dot <: Shape
    x::Int
end
struct Line <: Shape
    size::Int
end
make_shape(is_dot) = is_dot ? Dot(1) : Line(2)

const VALUE_TYPES = ["Int", "Any", "Shape", "Union{Nothing,Int}", "Union{Int,String}", "Vector", "Vector{Int}", "Vector{Any}", "Union{Nothing,Vector{Int}}", "Union{Int,Vector{Int}}", "AbstractVector", "Dict", "Dict{Int,Any}", "Pair", "Pair{Int,Int}",
    "Pair{Int,Any}", "Union{Nothing,Pair}", "Tuple", "Tuple{Int,Int}", "Tuple{Any,Int}", "Tuple{Shape,Int}", "Tuple{Dot,Int}", "Tuple{Pair,Tuple{Int,Int}}", "Tuple{Pair{Int,Int},Tuple{Int,Int}}", "Tuple{Vector,Int}", "Tuple{Union{Nothing,Int},Int}",
    "Union{Nothing,Tuple{Pair,Tuple{Int,Int}}}", "Tuple{Int,Vararg{Int}}"]

# Types that leave a parameter open, or that have others below them.
const OPEN_TYPES = ["AbstractDict", "Vector{<:Integer}", "AbstractVector{Int}", "AbstractVector{<:Real}", "Set", "AbstractSet", "Function", "Type", "AbstractString", "Integer", "NamedTuple", "Union{Nothing,AbstractVector}", "Pair{<:Any,Int}", "Dict{Int,<:Any}", "UnitRange{Int}"]

const TYPED_VALUES = ["1", "nothing", "\"a\"", "Dot(1)", "[1]", "Any[1]", "1:2", "Dict{Int,Any}(1 => 2)", "(1 => 2)", "Pair{Int,Any}(1, 2)", "(1, 2)", "(Dot(1), 2)", "((1 => 2), (3, 4))", "([1], 2)", "(nothing, 2)", "()", "Set([1])", "make_shape", "Dot", "(a = 1,)"]

const TYPED_PLACES = ["result" => "return give_N(get_N(mode))", "result of a parameter" => "return take_N(T, get_N(mode))", "field" => "return Holder_N(get_N(mode)).place", "field that changes" => "holder = Holder_N(FIRST)\nholder.place = get_N(mode)\nreturn holder.place",
    "field with a parameter" => "return Case_N{T}(get_N(mode)).place", "push" => "items = T[]\npush!(items, get_N(mode))\nreturn items[1]", "dictionary value" => "entries = Dict{Int,T}()\nentries[1] = get_N(mode)\nreturn entries[1]", "keyword" => "return name_N(; place = get_N(mode))",
    "two elements" => "items = T[]\npush!(items, FIRST)\ncounts = [0]\nitems[1], counts[1] = get_N(mode), 1\nreturn items[1]", "part of a result" => "return pair_N(get_N(mode))[2]"]

"The programs as pairs of a name and a text. The call of the program `number` is `place_number(1)`."
function list_type_programs()
    programs = Pair{String,String}[]
    values = [text => Core.eval(@__MODULE__, Meta.parse(text)) for text in TYPED_VALUES]
    find_type(text) = Core.eval(@__MODULE__, Meta.parse(text))
    all_types = [VALUE_TYPES; OPEN_TYPES]
    pairs = [vec([(given, type) for type in VALUE_TYPES, given in VALUE_TYPES]); [(given, type) for given in all_types for type in all_types if given in OPEN_TYPES || type in OPEN_TYPES]]
    for (given, type) in pairs, (place_name, place) in TYPED_PLACES
        given_type, place_type = find_type(given), find_type(type)
        index = something(findfirst(entry -> last(entry) isa given_type && last(entry) isa place_type, values), findfirst(entry -> last(entry) isa given_type, values))
        first_value = first(values[findfirst(entry -> last(entry) isa place_type, values)])
        number = length(programs) + 1
        body = replace(place, "FIRST" => first_value, r"\bT\b" => type)
        text = "function get_N(mode::Int)::$given\n return $(first(values[index]))\nend\n"
        occursin("give_N", body) && (text *= "function give_N(value)::$type\n return value\nend\n")
        occursin("take_N", body) && (text *= "function take_N(::Type{T}, value)::T where {T}\n return value\nend\n")
        occursin("name_N", body) && (text *= "function name_N(; place::$type = $first_value)\n return place\nend\n")
        occursin("pair_N", body) && (text *= "function pair_N(value)::Tuple{Int,$type}\n return (1, value)\nend\n")
        occursin("Holder_N", body) && (text *= "mutable struct Holder_N\n place::$type\nend\n")
        occursin("Case_N", body) && (text *= "struct Case_N{T}\n place::T\nend\n")
        text *= "function place_N(mode::Int)\n$body\nend\n"
        push!(programs, "$given | $type | $place_name" => replace(text, r"_N\b" => "_$number"))
    end
    return programs
end
