# The parts of the random programs of `RandomLanguageProgram.jl` that have type parameters: structs such as `P1{T,S}`, methods of one name such as `u1(a1::Vector{T}) where {T}`,
# functions that give a value of a type parameter, and methods of a type in braces.

"A struct with type parameters. Each of its types with exact parts, such as `P1{Int,S1}`, is a struct of the generator."
struct ParameterStruct
    name::String
    parameters::Vector{String}
    is_mutable::Bool
    field_types::Vector{String}
    supertypes::Vector{String}
end

is_parameter(type) = type in ("T", "S")
has_parameter(type) = occursin(r"\b[TS]\b", type)
put_types(text, names) = replace(text, r"\b[TS]\b" => name -> get(names, name, name))
get_braces_parts(type) = split_top_level(type[(findfirst('{', type) + 1):(end - 1)])
get_braces_depth(type) = maximum(cumsum([(letter == '{') - (letter == '}') for letter in type]))

"Whether a type fits a pattern such as `Vector{T}`. It adds the type of each type parameter to `names`."
function match_pattern!(names, pattern, type)
    is_parameter(pattern) && return get!(names, pattern, type) == type
    has_parameter(pattern) || return pattern == type
    if is_named_tuple(pattern)
        return is_named_tuple(type) && get_part_names(pattern) == get_part_names(type) && all(splat((part, other) -> match_pattern!(names, part, other)), zip(get_parts(pattern), get_parts(type)))
    end
    startswith(type, first(split(pattern, '{')) * "{") || return false
    parts, types = get_braces_parts(pattern), get_braces_parts(type)
    return length(parts) == length(types) && all(((part, other),) -> match_pattern!(names, part, other), zip(parts, types))
end

"""
The tuples with names whose types have the type parameter `T`, for a program that has tuples with names. A method with one of them takes only an exact type for `T`: the value
`(a = 1,)` is no `@NamedTuple{a}`, and the language refuses `@NamedTuple{a::Tuple{Any,Int}}`.
"""
list_named_patterns(generator) = any(is_named_tuple, generator.types) ? ["@NamedTuple{a::T}", "@NamedTuple{b::T,c::Int}"] : String[]
has_named_pattern(callee) = any(type -> is_named_tuple(type) && has_parameter(type), [callee.argument_types; callee.result_type])

"The struct of a type in braces, or `nothing`. The parts can be type parameters, as in the body of a method."
function make_struct_of(generator, type)
    index = findfirst(owner -> startswith(type, owner.name * "{"), generator.parameter_structs)
    index === nothing && return nothing
    (; parameters, is_mutable, field_types, supertypes) = generator.parameter_structs[index]
    names = Dict(zip(parameters, get_braces_parts(type)))
    return LanguageStruct(type, is_mutable, [put_types(field, names) for field in field_types], supertypes)
end

"""
The type of a field of a struct when the value can be each type of the struct in braces, as a value of the type `A1` with `P1{T} <: A1`: `Any` for a field of the type `T`, and "" for
another type with a type parameter, which is no type of the generator.
"""
function find_general_type(generator, owner, place)
    index = findfirst(other -> startswith(owner.name, other.name * "{"), generator.parameter_structs)
    type = index === nothing ? owner.field_types[place] : generator.parameter_structs[index].field_types[place]
    return is_parameter(type) ? "Any" : has_parameter(type) ? "" : type
end

"Add a type to the program, with each type that the description of its values needs."
function add_type!(generator, type)
    type in generator.types && return
    push!(generator.types, type)
    is_array(type) && return add_type!(generator, get_element(type))
    is_tuple(type) && return foreach(part -> add_type!(generator, part), get_parts(type))
    is_open_tuple(type) && return foreach(part -> add_type!(generator, part), vcat(read_open_tuple(type)...))
    is_union(type) && return foreach(part -> part == "Nothing" || add_type!(generator, part), get_members(type))
    owner = make_struct_of(generator, type)
    owner === nothing && return
    push!(generator.structs, owner)
    foreach(field -> add_type!(generator, field), owner.field_types)
    add_open_types!(generator, type)
end

"A struct with one or two type parameters, of which the program uses one to three exact types. Each type parameter is the type of a field."
function make_parameter_struct!(generator, name)
    parameters = choose(generator, (["T"], ["T"], ["T", "S"]))
    own_type = "$name{$(join(parameters, ","))}"
    fields = shuffle(generator.random, [parameters; [choose(generator, ("Int", "String", "T", "Vector{T}", "Vector{$own_type}")) for _ in 1:choose(generator, 0:2)]])
    supertypes = isempty(generator.abstracts) || !has_chance(generator, 0.6) ? String[] : generator.abstracts[choose(generator, sort!(collect(keys(generator.abstracts))))]
    # Julia has a method of its own for `P1{Int}(1)` below `Number`.
    length(fields) == 1 && has_own_maker(generator, supertypes) && (supertypes = String[])
    is_mutable = has_chance(generator, 0.5)
    push!(generator.parameter_structs, ParameterStruct(name, parameters, is_mutable, fields, supertypes))
    pool = filter(type -> get_braces_depth(type) <= 1 && length(type) < 30, generator.types)
    foreach(_ -> add_type!(generator, "$name{$(join((choose(generator, pool) for _ in parameters), ","))}"), 1:choose(generator, 1:3))
    head = isempty(supertypes) ? own_type : "$own_type <: $(first(supertypes))"
    return "$(is_mutable ? "mutable " : "")struct $head\n$(join("    x$place::$type\n" for (place, type) in enumerate(fields)))end\n"
end

"""
Methods of one name, each with one type parameter or none in its first argument. The last one takes each value, and for two others that take a value, one of them takes
fewer types. So the first value of a call selects the method.
"""
function make_selected_methods!(generator, name)
    limits = ["", "", "<:Real", "<:Integer", ("<:$abstract" for abstract in sort!(collect(keys(generator.abstracts))))...]
    patterns = [[("T", limit) for limit in limits[3:end]]; [("Vector{T}", limit) for limit in limits[2:end]]; ("Vector{Vector{T}}", ""); ("Int", ""); ("Vector{Int}", "");
                [(owner.name, "") for owner in generator.structs];
                [("$(owner.name){$(join(parts, ","))}", "") for owner in generator.parameter_structs for parts in unique((owner.parameters, fill("T", length(owner.parameters))))];
                [(pattern, "") for pattern in list_named_patterns(generator)]]
    patterns = [shuffle(generator.random, patterns)[1:choose(generator, 1:3)]; ("T", "")]
    result_type = choose(generator, generator.types)
    extra = [choose_exact_type(generator) for _ in 1:choose(generator, 0:2)]
    default_count = isempty(extra) || !has_chance(generator, 0.3) ? 0 : choose(generator, 1:length(extra))
    texts, methods = String[], LanguageFunction[]
    for (pattern, limit) in patterns
        parameters = !has_parameter(pattern) ? "" : occursin(r"\bS\b", pattern) ? "{T,S}" : "{T$limit}"
        push!(texts, make_function_text(generator, LanguageFunction(name, [pattern; extra], default_count, LanguageKeyword[], result_type, parameters)))
        # A method calls no other one of its name, so each call ends.
        push!(methods, pop!(generator.functions))
    end
    append!(generator.functions, methods)
    return join(texts, "\n")
end

"A function whose result has a type parameter in its type, such as `v1(a1::T, a2::Vector{T}, a3::Int)::T where {T}`."
function make_parameter_function!(generator, name)
    owned = ["$(owner.name){$(join(fill("T", length(owner.parameters)), ","))}" for owner in generator.parameter_structs]
    append!(owned, list_named_patterns(generator))
    arguments = [choose(generator, ["T", "T", "Vector{T}", owned...]) for _ in 1:choose(generator, 1:3)]
    extra = [choose_exact_type(generator) for _ in 1:choose(generator, 0:2)]
    default_count = isempty(extra) || !has_chance(generator, 0.3) ? 0 : choose(generator, 1:length(extra))
    keywords = has_chance(generator, 0.25) ? make_keywords(generator) : LanguageKeyword[]
    return make_function_text(generator, LanguageFunction(name, [arguments; extra], default_count, keywords, choose(generator, ["T", "T", "Vector{T}", owned...]), "{T}"))
end

"A method of a type in braces, such as `P1{T}(a1::T, a2::Int) where {T}`. It has another number of arguments than the default constructor."
function make_braces_method!(generator, owner)
    type = "$(owner.name){$(join(owner.parameters, ","))}"
    # As for the default constructor, Julia has a method of its own for one value below `Number`.
    counts = filter(count -> count != length(owner.field_types) && !(count == 1 && has_own_maker(generator, owner.supertypes)), 0:4)
    arguments = [choose(generator, [owner.parameters; "Vector{T}"; "Int"; choose_exact_type(generator)]) for _ in 1:choose(generator, counts)]
    return make_function_text(generator, LanguageFunction(type, arguments, 0, LanguageKeyword[], type, "{$(join(owner.parameters, ","))}"))
end

# Types of a parameter that leave a part open, and types without an open part. For each value below, the types that it fits stand one below the other, so one method wins.
const OPEN_PART_TYPES = ["Vector", "Vector{<:Real}", "Vector{<:Vector}", "Union{Nothing,Vector}", "K1", "K1{<:Real}", "K1{Vector}", "K2", "K2{Int}", "K2{<:Any,Int}", "Vector{Int}", "K1{Int}"]
const OPEN_PART_VALUES = ["[1, 2]", "[text]", "[2.5]", "Any[1]", "[[1]]", "K1{Int}(1)", "K1{String}(text)", "K1{Vector}([1])", "K2{Int,String}(1, text)", "K2{String,Int}(text, 1)", "nothing", "1"]

"""
A function with some methods of two arguments, and the run `name` that calls them. The compiler knows the type of one value of each call, and only the run knows the type of the
other one. The type of a method for the first one often leaves a part open.
"""
function make_known_calls(random, name)
    is_first = rand(random, Bool)
    put(known, other) = is_first ? [known, other] : [other, known]
    lists = unique([[["Any", "Any"]]; [put(rand(random, OPEN_PART_TYPES), rand(random, ["Any", "Any", "Int", "String"])) for _ in 1:rand(random, 2:5)]])
    methods = ["function known(a1::$(types[1]), a2::$(types[2]))\n    return $place\nend\n" for (place, types) in enumerate(lists)]
    calls = map(1:rand(random, 4:10)) do _
        values = put(rand(random, OPEN_PART_VALUES), "hide_type($(rand(random, ["5", "text", "2.5"])))")
        return "    try\n        push!(found, make_number_text(known($(join(values, ", ")))))\n    catch\n        push!(found, \"no method\")\n    end\n"
    end
    return "struct K1{T}\n    x1::T\nend\n\nstruct K2{T,S}\n    x1::T\n    x2::S\nend\n\nfunction hide_type(value)::Any\n    return value\nend\n\n" * join(methods, "\n") *
           "\nfunction $name(text::String)\n    found = String[]\n$(join(calls))    return join_texts(found, \"; \")\nend\n"
end

"The types that the body of a method with type parameters uses in addition to those of the program."
function list_body_types(generator, callee)
    callee.parameters == "" && return String[]
    owned = ["$(owner.name){$(join(fill("T", length(owner.parameters)), ","))}" for owner in generator.parameter_structs]
    has_named_pattern(callee) && append!(owned, list_named_patterns(generator))
    return [repeat(["T", "Vector{T}", owned...], 3); occursin("S", callee.parameters) ? ["S", "S", "Vector{S}"] : String[]]
end

"Whether a type is below the limit of a type parameter: `Real`, `Integer` or an abstract type of the program."
fits_limit(generator, type, limit) = limit == "Real" ? type in REAL_TYPES : limit == "Integer" ? type in NUMBER_TYPES || type == "Bool" : is_below(generator, type, limit)

"""
A function with type parameters with the types of one call in their place, or `nothing` when no call of it gives the result type `type`. With the type "", the call can
give each type. In a body, a value of the type `T` can be a value of an open type, and a call with an open value selects no method with type parameters yet. An argument
of the type `T` always has an exact type, and so has a part of the type `T` in a tuple with names.
"""
function choose_exact_callee(generator, variables, callee, type = "")
    callee.parameters == "" && return type == "" || callee.result_type == type ? callee : nothing
    names = Dict{String,String}()
    type == "" || match_pattern!(names, callee.result_type, type) || return nothing
    pool = filter(other -> !has_parameter(other) && get_braces_depth(other) <= 1 && length(other) < 40, unique(generator.types))
    exact_names = [other for (name, other) in variables if startswith(name, 'a') && is_parameter(other)]
    for name in ("T", "S")
        occursin(Regex("\\b$name\\b"), callee.parameters) || continue
        needs_exact = name in callee.argument_types || has_named_pattern(callee)
        limit = match(Regex("\\b$name<:(\\w+)"), callee.parameters)
        possible = filter(other -> (is_exact(other) || !needs_exact) && (limit === nothing || fits_limit(generator, other, limit[1])), pool)
        isempty(possible) && return nothing
        found = get!(() -> choose(generator, possible), names, name)
        needs_exact && !(is_exact(found) && (!has_parameter(found) || found in exact_names)) && return nothing
        # The types in a body do not grow with each call.
        (has_parameter(found) && !is_parameter(found) || get_braces_depth(found) > 2) && return nothing
    end
    keywords = [LanguageKeyword(keyword.name, put_types(keyword.type, names), keyword.has_default) for keyword in callee.keywords]
    argument_types = [put_types(argument, names) for argument in callee.argument_types]
    all(type -> is_exact(type) && !has_parameter(type), argument_types) && push!(generator.exact_calls, [put_types(callee.name, names); argument_types])
    return LanguageFunction(put_types(callee.name, names), argument_types, callee.default_count, keywords,
                            put_types(callee.result_type, names), "")
end

"The lines `precompile` for some of the calls of methods with type parameters, each line for another list of types."
function make_precompile_lines(random, generator)
    calls = shuffle(random, sort!(collect(generator.exact_calls)))
    return ["precompile($name, ($(join(types, ", "))$(length(types) == 1 ? "," : "")))\n" for (name, types...) in calls[1:rand(random, 0:length(calls))]]
end

"A value of a type parameter, for the end of the depth."
function make_parameter_value(generator, variables, type)
    names = sort!([name for (name, other) in variables if other == type])
    isempty(names) || return choose(generator, names)
    arrays = sort!([name for (name, other) in variables if other == "Vector{$type}"])
    return isempty(arrays) ? "$type[][1]" : "$(choose(generator, arrays))[1]"
end
