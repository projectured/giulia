# The part of the random programs of `RandomLanguageProgram.jl` with methods that take each number of values, and with calls and arrays
# that take the elements of a list, and with calls that take their keywords from a list.

# The types of the arguments of these methods, with the kinds of the values that they take.
const LISTED_TYPES = ["Int" => [:whole], "String" => [:text], "Union{Int,String}" => [:whole, :text], "Real" => [:whole, :float], "Vector{Int}" => [:array],
                      "Any" => [:whole, :text, :float, :array, :letter], "Any" => [:whole, :text, :float, :array, :letter]]
const LISTED_VALUES = ["1" => "Int", "20" => "Int", "text" => "String", "2.5" => "Float64", "[3, 4]" => "Vector{Int}", "'c'" => "Char"]
const LONGEST_LIST = 4

"A method: the types of its first arguments, and that of the part that repeats, or `nothing`."
struct ListedMethod
    first_types::Vector{Pair{String,Vector{Symbol}}}
    repeated::Union{Nothing,Pair{String,Vector{Symbol}}}
end

takes_count(method, count) = method.repeated === nothing ? count == length(method.first_types) : count >= length(method.first_types)
get_kinds(method, place) = last(place <= length(method.first_types) ? method.first_types[place] : method.repeated)
is_below(method::ListedMethod, other::ListedMethod) =
    all(count -> !takes_count(method, count) || takes_count(other, count) && all(place -> get_kinds(method, place) ⊆ get_kinds(other, place), 1:count), 0:LONGEST_LIST)
can_share(method, other) = any(count -> takes_count(method, count) && takes_count(other, count) && all(place -> !isdisjoint(get_kinds(method, place), get_kinds(other, place)), 1:count), 0:LONGEST_LIST)
"Whether one of two methods wins for each list that both take. Else a call is an error of the checker, and in Julia it stops when it runs."
has_winner(method, other) = !can_share(method, other) || is_below(method, other) || is_below(other, method)

function write_listed_method(method, place, has_keyword)
    arguments = ["a$index::$(first(type))" for (index, type) in enumerate(method.first_types)]
    method.repeated === nothing || push!(arguments, first(method.repeated) == "Any" ? "rest..." : "rest::$(first(method.repeated))...")
    lines = ["total = $(has_keyword ? "k" : place)"; ["total = 3 * total + weigh(a$index)" for index in eachindex(method.first_types)]]
    method.repeated === nothing || push!(lines, "for item in rest\n        total = 3 * total + weigh(item)\n    end")
    return "function gather($(join(arguments, ", "))$(has_keyword ? "; k::Int = $place" : ""))\n    $(join(lines, "\n    "))\n    return total\nend\n"
end

"Some values of a call, as values, as lists whose count the compiler knows, and as lists whose count only the run knows."
function make_listed_values(random)
    values = rand(random, LISTED_VALUES, rand(random, 0:LONGEST_LIST))
    rand(random) < 0.4 && !isempty(values) && fill!(values, first(values))
    pieces = String[]
    while !isempty(values)
        piece = [popfirst!(values) for _ in 1:rand(random, 1:length(values))]
        names, types = first.(piece), unique(last.(piece))
        form = rand(random, 1:6)
        if form == 1
            append!(pieces, names)
        elseif form == 2
            append!(pieces, ("pass_value($name)" for name in names))
        elseif form == 3
            push!(pieces, "$(write_tuple(names))...")
        elseif form == 4
            push!(pieces, "pass_value($(write_tuple(names)))...")
        else
            push!(pieces, "$(length(types) == 1 && form == 5 ? only(types) : "Any")[$(join(names, ", "))]...")
        end
    end
    rand(random) < 0.2 && insert!(pieces, rand(random, 1:length(pieces)+1), rand(random, ("()...", "Int[]...", "pass_value(())...")))
    return pieces
end

"The keyword `k` of a call: written, from a list whose names the compiler knows, or from one whose names only the run knows. An empty list is a call without keywords."
function make_listed_keyword(random, has_keyword)
    value = rand(random, ("7", "ncodeunits(text)"))
    empty = "; pass_names((;))..."
    has_keyword || return rand(random) < 0.2 ? empty : ""
    return rand(random, ("", "", "; k = $value", "; k = $value", empty, "; (k = $value,)...", "; pass_names((k = $value,))...", "; pass_names((k = 1,))..., k = $value"))
end

"A function with some methods that take each number of values, and the run `name` with calls of it."
function make_list_calls(random, name)
    methods = [ListedMethod([], last(LISTED_TYPES))]
    for _ in 1:rand(random, 1:4)
        method = ListedMethod(rand(random, LISTED_TYPES, rand(random, 0:2)), rand(random) < 0.7 ? rand(random, LISTED_TYPES) : nothing)
        all(other -> method != other && !is_below(method, other) | !is_below(other, method) && has_winner(method, other), methods) && push!(methods, method)
    end
    has_keyword = rand(random) < 0.4
    calls = map(1:rand(random, 4:8)) do _
        rand(random) < 0.2 && return "call_two(gather, $(join(first.(rand(random, LISTED_VALUES, 2)), ", ")))"
        keyword = make_listed_keyword(random, has_keyword)
        values = join(make_listed_values(random), ", ")
        # The values of some calls stand in an array with the elements of the lists.
        return "$(rand(random) < 0.25 ? "pass_on" : "gather")($(rand(random) < 0.25 ? "Any[$values]..." : values)$keyword)"
    end
    return join((write_listed_method(method, place, has_keyword) for (place, method) in enumerate(methods)), "\n") * """

        function pass_value(value)
            return value
        end

        function pass_names(names::NamedTuple)::NamedTuple
            return names
        end

        function pass_on(values...; options...)
            return gather(values...; options...)
        end

        function call_two(called, first, second)
            return called(first, second)
        end

        function weigh(value)
            if value isa Int
                return value
            elseif value isa String
                return ncodeunits(value) + 50
            elseif value isa Vector{Int}
                return length(value) + 70
            end
            return 90
        end

        function $name(text::String)
            found = String[]
        $(join(("    push!(found, make_number_text($call))" for call in calls), "\n"))
            return join_texts(found, "; ")
        end
        """
end
