# Compares calls of random functions whose methods can take each number of values, as `f(a::Int, rest::T...) where {T}`, with stock Julia. The values stand in the
# call, in lists whose count the compiler knows, and in lists whose count only the run knows. A method gives its number.

using Random

load_helpers("LanguageRun", "LanguageText")

const LIST_DEFINITIONS = TEXT_FUNCTIONS * """
    function hide(value)::Any
        return value
    end
    function pass_all(items...)
        return items
    end
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Ring <: Shape
        size::Int
    end
    """
const LIST_TYPES = ["Int", "Int", "String", "Any", "Any", "Shape", "Box", "Union{Int,String}", "Union{Int,Nothing}", "Integer", "Vector{Int}", "Vector", "Tuple{Int,Int}"]
const LIST_PARAMETER_TYPES = ["T", "Vector{T}", "T", "Union{T,Nothing}"]
const LIST_CALL_VALUES = ["1", "2", "\"a\"", "Box(1)", "Ring(2)", "nothing", "[1]", "[\"b\"]", "1.5"]
names_parameter(type) = contains(type, r"\bT\b")

"Up to `count` methods of a function. The language refuses `f(a::T, b::T, rest::Vector{T}...)`, where a call without `rest` has no value of the type `Vector{T}`."
function make_list_methods(random, name, count)
    methods, seen = String[], Set{String}()
    for _ in 1:count
        has_parameter = rand(random) < 0.2
        types = [rand(random, has_parameter && rand(random) < 0.6 ? LIST_PARAMETER_TYPES : LIST_TYPES) for _ in 1:rand(random, 0:3)]
        repeats = !isempty(types) && rand(random) < 0.7
        repeats && last(types) == "Vector{T}" && Base.count(names_parameter, types) > 2 && !("Vector{T}" in types[1:end-1]) && continue
        # A type parameter that stands only one time, and not in the part that repeats, takes each type, so `f(a::T) where {T}` is `f(a::Any)`.
        is_free = Base.count(names_parameter, types) == 1 && !(repeats && names_parameter(last(types)))
        key = join((is_free && names_parameter(type) ? (type == "Vector{T}" ? "Vector" : "Any") : type for type in types), ",") * (repeats ? "..." : "")
        key in seen && continue
        push!(seen, key)
        arguments = join(("a$place::$type" for (place, type) in enumerate(types)), ", ") * (repeats ? "..." : "")
        push!(methods, "function $name($arguments)$(any(names_parameter, types) ? " where {T}" : "")\n return \"$(length(methods) + 1)\"\nend\n")
    end
    return methods
end

hide_some(random, value) = rand(random) < 0.3 ? "hide($value)" : value

"Some values as a list with `...` behind it: a tuple, also one that the compiler does not know, an array, or what a function gets."
function make_value_list(random)
    values = rand(random, LIST_CALL_VALUES, rand(random, 0:4))
    rand(random) < 0.4 && !isempty(values) && fill!(values, first(values))
    tuple = "($(join((hide_some(random, value) for value in values), ", "))$(length(values) == 1 ? "," : ""))"
    lists = [tuple, tuple, "hide($tuple)", "Any[$tuple...]", "Any[$(join(values, ", "))]", "pass_all($(join(values, ", ")))"]
    allequal(values) && push!(lists, isempty(values) ? "Int[]" : first(values) == "nothing" ? "Nothing[nothing]" : "[$(join(values, ", "))]")
    return rand(random, lists) * "..."
end

make_list_call(random, name) = "$name($(join((rand(random) < 0.5 ? make_value_list(random) : hide_some(random, rand(random, LIST_CALL_VALUES)) for _ in 1:rand(random, 0:3)), ", ")))"

"""
The calls of `count` random functions that select another method than stock Julia, in the code or in the run. Where Julia needs a union or a type parameter to find its
winner, the language refuses the call. It also refuses a list whose count only the run knows for a method with a type parameter, and a call that would select by the types in a tuple.
"""
function compare_list_calls(random, count)
    functions = Dict("f$index" => make_list_methods(random, "f$index", rand(random, 2:4)) for index in 1:count)
    calls = unique(make_list_call(random, "f$index") for index in 1:count for _ in 1:10)
    get_function(index) = functions[match(r"^f\d+", calls[index]).match]
    write_run(index) = "function run_$index(text::String)::String\n try\n  return $(calls[index])\n catch exception\n  if exception isa MethodError\n   return \"no method\"\n  end\n" *
                       "  return \"another\"\n end\nend\n"
    write_program(indexes) = LIST_DEFINITIONS * join(join(functions["f$index"]) for index in 1:count) * join(write_run(index) for index in indexes)
    refused = Dict{Int,String}()
    differences = String[]
    for (slot, _, message) in find_errors(ask_about(write_program(eachindex(calls))))
        found = match(r"^run_(\d+)\(", slot)
        found === nothing ? push!(differences, "$slot: $message") : (refused[parse(Int, found[1])] = message)
    end
    expected = define_in_julia(write_program(eachindex(calls)))
    counts = Dict("no method" => 0, "no winner" => 0, "not yet" => 0)
    show_difference(index, found) = push!(differences, "$(join(get_function(index)))$(calls[index]): Julia gives $(run_in_julia(expected, "run_$index", "")[2]), and Giulia $found")
    for (index, message) in refused
        kind = contains(message, "there is no ") ? "no method" : contains(message, "accepts fewer types") ? "no winner" :
               contains(message, r"not in the language yet|a call selects no method by the types in a tuple yet") ? "not yet" : ""
        if kind == "" || kind == "no method" && run_in_julia(expected, "run_$index", "")[2] != "no method"
            show_difference(index, message)
        else
            counts[kind] += 1
        end
    end
    kept = filter(index -> !haskey(refused, index), eachindex(calls))
    # Without its refused definitions, a program with an error has no code.
    isempty(differences) || return (; report_list_differences(differences)..., compared = 0)
    for ((name, _), _, result) in find_differences(write_program(kept), ["run_$index" => "" for index in kept])
        index = parse(Int, chopprefix(name, "run_"))
        contains(result.text, "Julia can prefer one of them") ? (counts["no winner"] += 1) : show_difference(index, result.text)
    end
    return (; report_list_differences(differences)..., compared = length(kept), no_method = counts["no method"], no_winner = counts["no winner"], not_yet = counts["not yet"])
end

function report_list_differences(differences)
    foreach(println, differences)
    return (; different = length(differences))
end
