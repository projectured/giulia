# Small programs with an own method of `convert`: each kind of method, each place that changes a value into its type, and each kind of value. `PlacePrograms.jl` must be there first, because it has `PLACE_START`.

const CONVERT_START = """
    abstract type Form_N end
    struct Radius_N <: Form_N
        size::Int
    end
    struct Label_N <: Form_N
        text::String
    end
    struct Grid_N{T}
        items::Vector{T}
    end
    mutable struct Count_N
        count::Int
    end
    """

# The name, the type of the place, a value that needs the method, a value that has the type, and the methods.
const CONVERT_METHODS = [
    ("exact", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n return Radius_N(value * 2)\nend\n"),
    ("abstract source", "Radius_N", "2.5", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Real)\n if value > 2\n  return Radius_N(1)\n end\n return Radius_N(2)\nend\n"),
    ("any source", "Radius_N", "\"ab\"", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value)\n return Radius_N(5)\nend\n"),
    ("parameter of the target", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{T}, value::Int) where {T<:Form_N}\n return T(value)\nend\n"),
    ("parameter of the source", "Radius_N", "[1, 2]", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Vector{S}) where {S}\n return Radius_N(length(value))\nend\n"),
    ("throws", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n throw(ArgumentError(\"no radius\"))\nend\n"),
    ("calls another one", "Radius_N", "\"abc\"", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n return Radius_N(value * 2)\nend\nfunction Base.convert(::Type{Radius_N}, value::String)\n return convert(Radius_N, ncodeunits(value))\nend\n"),
    ("two methods that fit", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Integer)\n return Radius_N(1)\nend\nfunction Base.convert(::Type{Radius_N}, value::Int)\n return Radius_N(2)\nend\n"),
    ("two methods for more kinds", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n return Radius_N(1)\nend\nfunction Base.convert(::Type{Radius_N}, value::Symbol)\n return Radius_N(2)\nend\nfunction Base.convert(::Type{Radius_N}, value::Nothing)\n return Radius_N(3)\nend\n"),
    ("ambiguous", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{T}, value::Int) where {T<:Form_N}\n return T(1)\nend\nfunction Base.convert(::Type{Radius_N}, value::Integer)\n return Radius_N(2)\nend\n"),
    ("own struct with a parameter", "Grid_N{Int}", "[1, 2]", "Grid_N{Int}([7])", "function Base.convert(::Type{Grid_N{T}}, value::Vector{T}) where {T}\n return Grid_N{T}(value)\nend\n"),
    ("own struct with a parameter from a number", "Grid_N{Float64}", "3", "Grid_N{Float64}([7.5])", "function Base.convert(::Type{Grid_N{T}}, value::Int) where {T}\n return Grid_N{T}(T[value, 1])\nend\n"),
    ("a result of a wrong type", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n return value\nend\n"),
    ("a result that only the run knows", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Int)\n if value == 3\n  return hide(Radius_N(4))\n end\n return hide(value)\nend\n"),
    ("abstract target", "Form_N", "3", "Label_N(\"a\")", "function Base.convert(::Type{Form_N}, value::Int)\n return Radius_N(value)\nend\nfunction Base.convert(::Type{Form_N}, value::Symbol)\n return Label_N(string(value))\nend\n"),
    ("a type of the language", "Int", "Radius_N(3)", "7", "function Base.convert(::Type{Int}, value::Radius_N)\n return value.size\nend\n"),
    ("a text", "String", "Radius_N(3)", "\"a\"", "function Base.convert(::Type{String}, value::Radius_N)\n return string(\"radius \", value.size)\nend\n"),
    ("a list", "Vector{Int}", "Grid_N{Int}([1, 2])", "[7]", "function Base.convert(::Type{Vector{T}}, value::Grid_N{T}) where {T}\n return value.items\nend\n"),
    ("a tuple", "Radius_N", "(1, 2)", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Tuple{Int,Int})\n return Radius_N(value[1] + value[2])\nend\n"),
    ("counts its calls", "Radius_N", "Count_N(0)", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Count_N)\n value.count = value.count + 1\n return Radius_N(value.count)\nend\n"),
    ("a value that has the type", "Radius_N", "3", "Radius_N(7)", "function Base.convert(::Type{Radius_N}, value::Radius_N)\n return Radius_N(value.size + 1)\nend\nfunction Base.convert(::Type{Radius_N}, value::Int)\n return Radius_N(value)\nend\n")]

const CONVERT_PLACES = ["convert" => "return convert(T, VALUE)", "field" => "return Holder_N(VALUE).place", "field that changes" => "holder = Holder_N(FIRST)\nholder.place = VALUE\nreturn holder.place", "new" => "return Inner_N(VALUE).place", "field with a parameter" => "return Case_N{T}(VALUE).place",
    "field with nothing" => "return Slot_N(VALUE).place", "field with nothing that changes" => "slot = Slot_N(nothing)\nslot.place = VALUE\nreturn slot.place", "element of a list" => "return T[VALUE][1]", "element that changes" => "items = T[FIRST]\nitems[1] = VALUE\nreturn items[1]",
    "element that changes in general code" => "items = T[FIRST]\nchange_N(items, VALUE)\nreturn items[1]", "element with nothing" => "items = Union{Nothing,T}[nothing]\nitems[1] = VALUE\nreturn items[1]", "push" => "items = T[]\npush!(items, VALUE)\nreturn items[1]", "append" => "items = T[]\nappend!(items, [VALUE])\nreturn items[1]",
    "push in general code" => "items = T[]\nadd_N(items, VALUE)\nreturn items[1]", "list of a list" => "return Vector{T}[Any[VALUE]][1][1]", "dictionary value" => "entries = Dict{Int,T}()\nentries[1] = VALUE\nreturn entries[1]", "dictionary key" => "entries = Dict{T,Int}()\nentries[VALUE] = 1\nreturn collect(keys(entries))[1]",
    "dictionary pair" => "return Dict{Int,T}(1 => VALUE)[1]", "get with a new value" => "entries = Dict{Int,T}()\nreturn get!(entries, 1, VALUE)", "result" => "return give_N(VALUE)", "result of a parameter" => "return take_N(T, VALUE)", "field that changes in general code" => "holder = Holder_N(FIRST)\nmove_N(holder, VALUE)\nreturn holder.place", "keyword" => "return name_N(; place = VALUE)",
    "reference" => "place = Ref{T}(FIRST)\nplace[] = VALUE\nreturn place[]", "two elements" => "items = T[FIRST]\ncounts = [0]\nitems[1], counts[1] = VALUE, 1\nreturn items[1]", "part of a tuple" => "return Tuple{Int,T}[(1, VALUE)][1][2]", "pair" => "return Pair{Int,T}(1, VALUE).second"]

const CONVERT_SOURCES = ["value" => "V", "any" => "hide(V)", "has the type" => "hide(FIRST)", "another" => "hide(:a)", "nothing" => "hide(nothing)", "maybe" => "maybe_N(mode)", "one of two" => "choose_N(mode)"]

"The programs as pairs of a name and a text. The call of the program `number` is `place_number(1)`."
function list_convert_programs()
    programs = Pair{String,String}[]
    for (name, type, value, first_value, methods) in CONVERT_METHODS, (place_name, place) in CONVERT_PLACES, (source_name, source) in CONVERT_SOURCES
        number = length(programs) + 1
        body = replace(place, "VALUE" => source)
        body = replace(body, r"\bV\b" => value, "FIRST" => first_value, r"\bT\b" => type)
        text = CONVERT_START * methods
        value_type = startswith(value, "Radius") ? "Radius_N" : startswith(value, "Grid") ? "Grid_N{Int}" : startswith(value, "Count") ? "Count_N" : startswith(value, "[") ? "Vector{Int}" : startswith(value, "(") ? "Tuple{Int,Int}" : startswith(value, "\"") ? "String" : occursin(".", value) ? "Float64" : "Int"
        occursin("maybe_N", body) && (text *= "function maybe_N(count::Int)::Union{Nothing,$value_type}\n if count == 1\n  return $value\n end\n return nothing\nend\n")
        occursin("Holder_N", body) && (text *= "mutable struct Holder_N\n place::$type\nend\n")
        occursin("Slot_N", body) && (text *= "mutable struct Slot_N\n place::Union{Nothing,$type}\nend\n")
        occursin("Case_N", body) && (text *= "struct Case_N{T}\n place::T\nend\n")
        occursin("Inner_N", body) && (text *= "struct Inner_N\n place::$type\n function Inner_N(place)\n  return new(place)\n end\nend\n")
        occursin("add_N", body) && (text *= "function add_N(items::Vector{T}, value) where {T}\n push!(items, value)\n return items\nend\n")
        occursin("choose_N", body) && (text *= "function choose_N(count::Int)::Union{$value_type,$type}\n if count == 1\n  return $value\n end\n return $first_value\nend\n")
        occursin("change_N", body) && (text *= "function change_N(items::Vector{T}, value) where {T}\n items[1] = value\n return items\nend\n")
        occursin("move_N", body) && (text *= "function move_N(holder, value)\n holder.place = value\n return holder\nend\n")
        occursin("give_N", body) && (text *= "function give_N(value)::$type\n return value\nend\n")
        occursin("take_N", body) && (text *= "function take_N(::Type{T}, value)::T where {T}\n return value\nend\n")
        occursin("name_N", body) && (text *= "function name_N(; place::$type = $first_value)\n return place\nend\n")
        text *= "function place_N(mode::Int)\n$body\nend\n"
        push!(programs, "$name | $place_name | $source_name" => replace(text, r"_N\b" => "_$number"))
    end
    return programs
end
