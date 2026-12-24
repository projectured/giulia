# The parts of the random programs of `RandomLanguageProgram.jl` that have tuples whose count of parts only the run knows: values of `Tuple`, of `Tuple{Vararg{Int}}` and of
# `Tuple{Int,Vararg{String}}`, lists in tuples such as `(a1..., 2)`, and runs that read the fields of an exception.

"Whether only the run knows the count of the parts of the tuples of a type."
is_open_tuple(type) = type == "Tuple" || startswith(type, "Tuple{") && contains(type, "Vararg{") && startswith(last(split_top_level(type[7:end-1])), "Vararg{")

"The types of the first parts of such a type, and the type of each part after them."
function read_open_tuple(type)
    type == "Tuple" && return String[], "Any"
    parts = split_top_level(type[7:end-1])
    return parts[1:end-1], last(parts)[8:end-1]
end

write_open_tuple(first_types, repeated) = isempty(first_types) && repeated == "Any" ? "Tuple" : "Tuple{$(join([first_types; "Vararg{$repeated}"], ","))}"

"The type of the part at a place of a value of such a type."
get_open_part(type, place) = ((first_types, repeated) = read_open_tuple(type); get(first_types, place, repeated))

"The type of each part, when all have one, or `nothing`."
find_only_part(type) = ((first_types, repeated) = read_open_tuple(type); all(==(repeated), first_types) ? repeated : nothing)

"Whether a tuple type is below one whose count of parts only the run knows. Two types that this finds not to be below can be so in Julia."
function is_below_open_tuple(generator, type, open)
    open == "Tuple" && return is_plain_tuple(type) || is_open_tuple(type)
    is_plain_tuple(type) || return false
    parts = get_parts(type)
    return length(parts) >= length(first(read_open_tuple(open))) && all(((place, part),) -> is_below(generator, part, get_open_part(open, place)), enumerate(parts))
end

"""
Add a type of tuples whose count of parts only the run knows, with two tuple types below it, and sometimes an array and a union of it. With a name, each part that repeats
has this type.
"""
function add_open_tuple_type!(random, generator, name = nothing)
    pool = filter(type -> length(type) < 30, generator.types)
    first_types = String[rand(random, pool) for _ in 1:rand(random, (0, 0, 0, 0, 1, 1, 2))]
    repeated = something(name, rand(random) < 0.3 ? "Any" : rand(random, pool))
    type = write_open_tuple(first_types, repeated)
    push!(generator.types, type, type, ("Tuple{$(join([first_types; fill(repeated, count)], ","))}" for count in shuffle(random, 0:3)[1:2])...)
    rand(random) < 0.5 && push!(generator.types, "Vector{$type}")
    rand(random) < 0.3 && push!(generator.types, "Union{Nothing,$type}")
end

"A tuple with one to three lists or parts after its first parts, at least one of them a list: a tuple of the same type, an array, or each other list when a part can have each type."
function make_list_tuple(generator, type, make_value_part)
    first_types, repeated = read_open_tuple(type)
    lists = [isempty(first_types) ? type : "Vector{$repeated}", "Vector{$repeated}"]
    repeated == "Any" && append!(lists, filter(other -> is_array(other) || is_tuple(other) || is_open_tuple(other), generator.types))
    make_list() = "$(make_value_part(choose(generator, lists)))..."
    pieces = shuffle(generator.random, [make_list(); [has_chance(generator, 0.5) ? make_list() : make_value_part(repeated) for _ in 1:choose(generator, 0:2)]])
    return write_tuple([[make_value_part(part) for part in first_types]; pieces])
end

"An index of a tuple. The checker refuses a written index below 1, so a run computes the wrong index."
function make_run_index(generator, variables, name, depth)
    index = make_index(generator, variables, name, depth)
    number = tryparse(Int, index)
    return number === nothing || number > 0 ? index : "length($name) + 1"
end

"The reads of a part of a variable with such a type that give a value of a type: with a written place, and with each place when all parts have the type."
function list_open_tuple_reads(generator, variables, type, write_index, depth)
    reads = Function[]
    for (name, other) in sort!(collect(variables))
        is_open_tuple(other) || continue
        places = filter(place -> get_open_part(other, place) == type, 1:length(first(read_open_tuple(other)))+1)
        isempty(places) || push!(reads, () -> write_index(name, string(choose(generator, places))))
        find_only_part(other) == type && depth > 0 && append!(reads, fill(() -> write_index(name, make_run_index(generator, variables, name, depth - 1)), 2))
    end
    return reads
end

"The description of a tuple that has no description of its type. A call selects the description of each part."
const OPEN_TUPLE_DESCRIPTION = """
        if value isa Tuple
            if depth == 0
                return "..."
            end
            texts = String[]
            for part in value
                push!(texts, describe(part, depth - 1))
            end
            return combine_texts(["(", join_texts(texts, ", "), ")"])
        end
    """

"""
The end of a run that describes the fields of the exception of a wrong index and of a number that does not fit. The comparison finds a `MethodError` by the reason of the
run, so no `catch` takes it.
"""
const FAULT_DESCRIPTION = """
        catch exception
            if exception isa BoundsError
                return combine_texts(["index ", describe(exception.i, 4)])
            elseif exception isa InexactError
                return combine_texts(["number ", describe(exception.func, 4), describe(exception.args, 4)])
            end
            rethrow()
        end
    """
