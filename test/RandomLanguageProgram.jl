# Makes random programs that use each part of the language. The programs are correct, and most of their runs end without an error.
# Each function calls only functions before it, and each loop counts its passes, so each run ends.

load_helpers("RandomOperation", "RandomProgram", "RandomTypeParameter", "RandomOpenTuple", "RandomListCall", "RandomConstant", "RandomShortForm")

const NUMBER_TYPES = ["Int", "UInt8", "Int32", "UInt32", "UInt64", "Int8", "Int16", "UInt16"]
const FLOAT_TYPES = ["Float64", "Float32"]
const REAL_TYPES = [NUMBER_TYPES; FLOAT_TYPES; "Bool"]
const ADDRESS_TYPES = ["Ptr{Nothing}", "Ptr{Int32}", "Ptr{Ptr{Float64}}"]

"The types of numbers whose sum with a number of a type has this type, without the type itself."
list_smaller_types(type) =
    filter(other -> other != type && promote_type(getglobal(Base, Symbol(other)), getglobal(Base, Symbol(type))) == getglobal(Base, Symbol(type)), REAL_TYPES)
const SMALLER_TYPES = Dict(type => list_smaller_types(type) for type in REAL_TYPES)

struct LanguageStruct
    name::String
    is_mutable::Bool
    field_types::Vector{String}
    supertypes::Vector{String}               # the abstract types above it, the nearest one first
    filled_count::Int                        # the values that its short `new` gives, or -1 for a struct without methods of its own
end

LanguageStruct(name, is_mutable, field_types, supertypes) = LanguageStruct(name, is_mutable, field_types, supertypes, -1)

struct LanguageKeyword
    name::String
    type::String
    has_default::Bool
end

struct LanguageFunction
    name::String
    argument_types::Vector{String}
    default_count::Int                       # the last arguments, which have a default value
    keywords::Vector{LanguageKeyword}
    result_type::String                      # "" for a function that gives no value
    parameters::String                       # the type parameters with their limits, such as `{T<:Real}`, or ""
end

LanguageFunction(name, argument_types, default_count, keywords, result_type) = LanguageFunction(name, argument_types, default_count, keywords, result_type, "")

mutable struct LanguageGenerator
    const random::MersenneTwister
    const structs::Vector{LanguageStruct}
    const constants::Dict{String,String}     # the type of each constant
    const functions::Vector{LanguageFunction}
    const types::Vector{String}              # the types that the program uses
    call_count::Int                          # the calls that the function can still hold
    count::Int                               # gives each variable of a loop a name of its own
    converts_result::Bool                    # whether the function has its result type written, so a number of another type in a `return` changes into it
    const abstracts::Dict{String,Vector{String}}  # each abstract type with the abstract types above it, itself first
    const language_types::Dict{String,String}     # the abstract type of the language above an abstract type of the program, for each one that has it
    const planned::Vector{Tuple{String,Vector{String}}}      # the own methods of comparisons that come after the function: the name and the types
    const parameter_structs::Vector{ParameterStruct}
    const passed_types::Vector{String}       # the types of the elements of each loop that calls `iterate`
    const exact_calls::Set{Vector{String}}   # the calls of a method with type parameters for exact types: the function and the types, for the lines `precompile`
    can_add_structs::Bool                    # whether the program can still get the structs for these loops
    const open_random::MersenneTwister       # the random numbers for the operations with open types
    open_share::Float64                      # how many values of an operation get an open type
    closed_names::Vector{String}             # the functions of the language whose calls have only values of exact types
end

LanguageGenerator(random, structs, constants, functions, types, call_count, count) =
    LanguageGenerator(random, structs, constants, functions, types, call_count, count, false, Dict{String,Vector{String}}(), Dict{String,String}(), [], [], [], Set{Vector{String}}(), true, MersenneTwister(0), 0.0, String[])

# The functions of the language that get own methods, with the numbers of their arguments. The object of the program is the first one.
const OWN_FUNCTIONS = ["length" => 1:2, "getindex" => 1:3, "getindex" => 1:3, "setindex!" => 2:4, "setindex!" => 2:4, "isless" => 2:2, "isless" => 2:2, "isless" => 2:2, "isequal" => 2:2, "isequal" => 2:2,
                       "div" => 2:2, "rem" => 2:2, "xor" => 2:2, "copy" => 1:2, "push!" => 2:3, "pop!" => 1:1, "popfirst!" => 1:1, "sqrt" => 1:1, "round" => 1:1, "codeunit" => 2:2, "ncodeunits" => 1:1,
                       "Int" => 1:1, "UInt8" => 1:1, "Float64" => 1:1, "Bool" => 1:1, "Char" => 1:1, "String" => 1:1, "Symbol" => 1:1, fill("::" => 1:3, 10)...]

write_own_head(name, arguments) = write_method_head(name, first.(OWN_FUNCTIONS), arguments)

is_array(type) = startswith(type, "Vector{")
# An open type: `Any`, an abstract type, `NamedTuple`, a tuple type such as `Tuple{Vararg{Int}}`, or a union. A value of such a type is one pointer, and a call with it selects its method when the program runs.
is_abstract(type) = occursin(r"^A\d+$", type)
is_union(type) = startswith(type, "Union{")
is_open(type) = type == "Any" || type == "NamedTuple" || is_abstract(type) || is_union(type) || is_open_tuple(type)
# A tuple type can have names of its parts, as `@NamedTuple{a::Int,b}`, where `b` has the type `Any`.
is_named_tuple(type) = startswith(type, "@NamedTuple{")
is_plain_tuple(type) = startswith(type, "Tuple{") && !is_open_tuple(type)
is_tuple(type) = is_plain_tuple(type) || is_named_tuple(type)
get_parts(type) = is_named_tuple(type) ? [contains(part, "::") ? last(split(part, "::"; limit = 2)) : "Any" for part in split_top_level(type[13:end-1])] : split_top_level(type[7:end-1])
get_part_names(type) = [first(split(part, "::"; limit = 2)) for part in split_top_level(type[13:end-1])]
# Whether each value of a type has this type. The value `(1, "a")` of `Tuple{Int,Any}` has the type `Tuple{Int,String}`, and a value of `@NamedTuple{a}` has this type.
is_exact(type) = is_named_tuple(type) || (is_tuple(type) ? all(is_exact, get_parts(type)) : !is_open(type))
has_open_part(type) = is_named_tuple(type) && any(is_open, get_parts(type))
# Whether a comparison of two values of a type compares values of open types: an open type, or an array or a tuple of one, also through more of them.
holds_open_values(type) = is_open(type) || has_parameter(type) || is_array(type) && holds_open_values(get_element(type)) || is_tuple(type) && any(holds_open_values, get_parts(type))
# The part of a name that tells a type. The text of a type with a tuple or with type parameters can be long, so its name has a number that comes from the text.
make_tag(type) = occursin(r"Tuple\{|\bP\d", type) ? "$(occursin("Tuple{", type) ? "Tuple" : "Braces")$(foldl((code, byte) -> rem(31code + byte, 1000003), codeunits(type); init = 0))" :
                 filter(isletter, type) * string(count(==('{'), type), filter(isdigit, type))
get_element(type) = type[8:end-1]
find_struct_of(generator, type) = (index = findfirst(other -> other.name == type, generator.structs); index === nothing ? make_struct_of(generator, type) : generator.structs[index])
has_chance(generator, part) = rand(generator.random) < part
choose(generator, values) = rand(generator.random, values)

"Whether Julia makes a value of a struct below some types from one number or one character by a method of its own."
has_own_maker(generator, supertypes) = !isempty(supertypes) && !(get(generator.language_types, first(supertypes), "AbstractString") == "AbstractString")

# A function that tests a value with a type that only the run knows.
const TYPE_TEST_FUNCTION = """
    function is_value_of(value, type)
        return value isa type
    end
    """

# Functions that call a type which only the run knows.
const TYPE_CALL_FUNCTIONS = """
    function make_with_type(type)
        return type()
    end

    function make_with_type(type, value)
        return type(value)
    end

    function make_with_type(type, values...)
        return type(values...)
    end
    """

# Functions that find a field with a name that only the run knows, also whether the name is a symbol. The last one describes a struct by all its fields.
const FIELD_NAME_FUNCTIONS = """
    function take_field(value, name::Symbol)
        return getfield(value, name)
    end

    function take_open_field(value, name)
        return getfield(value, name)
    end

    function has_field_value(value, name::Symbol)
        return isdefined(value, name)
    end

    function change_field!(value, name::Symbol, new_value)
        return setfield!(value, name, new_value)
    end

    function describe_fields(value, depth::Int)::String
        texts = String[]
        for name in fieldnames(typeof(value))
            push!(texts, string(name, hasfield(typeof(value), name), isdefined(value, name)))
            if isdefined(value, name)
                push!(texts, describe(getfield(value, name), depth))
            end
        end
        push!(texts, string(fieldcount(typeof(value))))
        return join_texts(texts, ", ")
    end
    """

"""
A random program as a text, without the functions of `Text.gl`, the names of its functions that get a text and give a text, and the generator, which
knows the structs, the constants and the functions of the program. The program can also call each one of `functions`, which are in another text.
With `can_write_constants`, a run can write into the value of a constant, which ends the run in the language and not in Julia.
"""
function make_language_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:8), functions = LanguageFunction[], can_write_constants = false)
    types = [NUMBER_TYPES; FLOAT_TYPES; ADDRESS_TYPES; "Vector{Ptr{Int32}}"; "Int"; "Int"; "Bool"; "Bool"; "String"; "Char"; "Symbol"; "Vector{Int}";
             "Vector{UInt8}"; "Vector{String}"; "Vector{Vector{Int32}}"; "Vector{Float64}"; "Vector{Char}"; "Vector{Symbol}"; "Any"]
    generator = LanguageGenerator(random, [], Dict(), copy(functions), types, 0, 0)
    has_parameters = has_chance(generator, 0.5)
    parts = make_abstract_types!(generator)
    has_tuples = has_chance(generator, 0.6)
    has_tuples && foreach(_ -> add_tuple_type!(generator), 1:choose(generator, 1:3))
    # In some programs the first field of each struct has a tuple type or the wider one of it, so a use by its name finds values that lie in memory in two ways.
    tuples = has_tuples && has_chance(generator, 0.4) ? list_two_layouts(choose(generator, filter(is_tuple, types))) : String[]
    append!(types, tuples)
    # These random numbers come from a generator of their own, so a program without names of parts is the same with this choice and without it.
    own_random = MersenneTwister(rand(copy(random), UInt32))
    has_names = rand(own_random) < 0.4
    has_names && foreach(_ -> add_named_tuple_type!(own_random, generator), 1:rand(own_random, 1:3))
    # The operations with open types have random numbers of their own too.
    generator = copy_with_open_types(generator, own_random)
    has_names && rand(own_random) < 0.7 && append!(types, ["NamedTuple", "NamedTuple", "Vector{NamedTuple}", "Union{Nothing,NamedTuple}"][1:rand(own_random, 1:4)])
    # The wider type can have the part `NamedTuple` in the place of a tuple with names.
    if has_names && rand(own_random) < 0.4
        tuples = ["Tuple{$(rand(own_random, filter(is_named_tuple, types))),Int}", "Tuple{NamedTuple,Int}"]
        append!(types, ["NamedTuple"; tuples])
    end
    # The tuples whose count of parts only the run knows have random numbers of their own, so each other program is the same with this choice and without it.
    tuple_random = MersenneTwister(hash(rand(copy(own_random), UInt32)) % UInt32)
    has_open_tuples = rand(tuple_random) < 0.35
    has_open_tuples && foreach(_ -> add_open_tuple_type!(tuple_random, generator), 1:rand(tuple_random, 1:3))
    # The structs whose `new` leaves fields without a value have random numbers of their own too.
    empty_random = MersenneTwister(hash(rand(copy(own_random), UInt64)) % UInt32)
    has_empty_fields = rand(empty_random) < 0.6
    for index in 1:struct_count
        name, is_mutable = "S$index", rand(random) < 0.5
        field_types = [choose(generator, types) for _ in 1:rand(random, 0:4)]
        # Two structs often have a first field of one type, so a use can find it by its name in a value of both.
        first_types = [first(owner.field_types) for owner in generator.structs if !isempty(owner.field_types)]
        isempty(field_types) || isempty(first_types) || rand(random) < 0.5 && (field_types[1] = last(first_types))
        isempty(field_types) || isempty(tuples) || (field_types[1] = choose(generator, tuples))
        rand(random) < 0.3 && push!(field_types, "Vector{$name}")
        supertypes = isempty(generator.abstracts) || !has_chance(generator, 0.6) ? String[] :
                     generator.abstracts[choose(generator, sort!(collect(keys(generator.abstracts))))]
        # Julia has a method of its own for `$name(1)` or `$name('a')`, so no value of a field `Any` wins against it.
        field_types == ["Any"] && has_own_maker(generator, supertypes) && (field_types = ["Int"])
        # Julia has methods of its own for a struct below one of its abstract types, and a method here that takes each value would meet them.
        can_be_empty = has_empty_fields && is_mutable && !isempty(field_types) && !has_own_maker(generator, supertypes)
        filled_count = can_be_empty && rand(empty_random) < 0.7 ? rand(empty_random, 0:(length(field_types) - 1)) : -1
        push!(generator.structs, LanguageStruct(name, is_mutable, field_types, supertypes, filled_count))
        push!(types, name, name, "Vector{$name}")
        add_open_types!(generator, name)
        has_tuples && has_chance(generator, 0.5) && add_tuple_type!(generator, name)
        has_names && rand(own_random) < 0.5 && add_named_tuple_type!(own_random, generator, name)
        has_open_tuples && rand(tuple_random) < 0.4 && add_open_tuple_type!(tuple_random, generator, name)
        head = isempty(supertypes) ? name : "$name <: $(first(supertypes))"
        fields = join("    $(write_typed_name(generator, "x$place", type))\n" for (place, type) in enumerate(field_types))
        methods = filled_count < 0 ? "" : make_empty_methods(generator, last(generator.structs))
        push!(parts, "$(is_mutable ? "mutable " : "")struct $head\n$(fields)$(methods)end\n")
    end
    has_parameters && append!(parts, [make_parameter_struct!(generator, "P$index") for index in 1:choose(generator, 0:2)])
    for (index, type) in enumerate(("Int", "Int", "Bool", "String", "Float64", "Char", "Symbol"))
        generator.constants["C$index"] = type
        push!(parts, "const C$index = $(make_literal(generator, type))\n")
    end
    helped_types = unique(filter(!is_exact, types))
    append!(parts, (make_open_helper(type) for type in helped_types))
    named_types = unique(filter(has_open_part, types))
    append!(parts, (make_named_helpers(type) for type in named_types))
    any(is_named_tuple, types) && push!(parts, "function take_part(options::NamedTuple, name::Symbol)\n    if isdefined(options, name) && options[name] === getfield(options, name)\n        return options[name]\n    end\n" *
                                            "    return getfield(options, name)\nend\n")
    any(owner -> !isempty(owner.field_types), generator.structs) && push!(parts, FIELD_NAME_FUNCTIONS)
    push!(parts, TYPE_TEST_FUNCTION, TYPE_CALL_FUNCTIONS)
    operation_count = isempty(generator.structs) ? 0 : choose(generator, 0:8)
    heads = shuffle(random, [fill(nothing, function_count); [make_operation(generator) for _ in 1:operation_count]])
    # Each method of an operator must give a value for a call with a value of an open type.
    closed_names = [head.name for head in heads if head !== nothing && head.result_type == ""]
    append!(generator.planned, (head.name, types) for head in heads if head !== nothing && is_comparison_name(head.name) for types in list_method_types(head))
    generator.closed_names = [closed_names; [head.name for head in heads if head !== nothing]]
    if has_parameters
        append!(parts, [make_parameter_function!(generator, "v$index") for index in 1:choose(generator, 0:2)])
        append!(parts, [make_braces_method!(generator, owner) for owner in generator.parameter_structs if has_chance(generator, 0.6)])
        append!(parts, [make_selected_methods!(generator, "u$index") for index in 1:choose(generator, 0:2)])
    end
    for index in 1:choose(generator, 0:2)
        push!(parts, make_family!(generator, "h$index"))
    end
    for (index, head) in enumerate(heads)
        generator.closed_names = [closed_names; [head.name for head in heads[index:end] if head !== nothing]]
        if head === nothing
            push!(parts, make_function(generator, "f$(choose(generator, 1:5))", index))
        elseif !has_same_types(generator, head)
            push!(parts, make_function_text(generator, head))
            filter!(((name, types),) -> name != head.name || !(types in list_method_types(head)), generator.planned)
        end
    end
    generator.closed_names = closed_names
    runs = ["run_$index" for index in 1:3]
    append!(parts, [make_run(generator, name, has_open_tuples && rand(tuple_random) < 0.6) for name in runs])
    if has_open_tuples
        push!(runs, "run_mixed_calls")
        push!(parts, make_mixed_calls(tuple_random, last(runs)))
    end
    if has_parameters
        push!(runs, "run_known_calls")
        push!(parts, make_known_calls(MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(1)) % UInt32), last(runs)))
        push!(runs, "run_line_calls")
        push!(parts, make_line_calls(MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(4)) % UInt32), last(runs), closed_names))
    end
    # The methods with any number of values have random numbers of their own, so each other program is the same with this choice and without it.
    list_random = MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(2)) % UInt32)
    if rand(list_random) < 0.35
        push!(runs, "run_list_calls")
        push!(parts, make_list_calls(list_random, last(runs)))
    end
    # The constants with a computed value have random numbers of their own too.
    constant_random = MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(3)) % UInt32)
    if rand(constant_random) < 0.35
        push!(runs, "run_constant_calls")
        push!(parts, make_constant_calls(constant_random, last(runs)))
        if can_write_constants
            push!(runs, "run_constant_write")
            push!(parts, CONSTANT_WRITE)
        end
    end
    # So do the short forms, such as `items[f(x)] += 1`.
    form_random = MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(4)) % UInt32)
    if rand(form_random) < 0.35
        push!(runs, "run_short_forms")
        push!(parts, make_short_forms(form_random, last(runs), closed_names))
    end
    # The call of a method with type parameters can bring new types.
    append!(parts, (make_open_helper(type) for type in setdiff(filter(!is_exact, types), helped_types)))
    append!(parts, (make_named_helpers(type) for type in setdiff(filter(has_open_part, types), named_types)))
    append!(parts, make_passed_struct.(generator.passed_types))
    # The lines `precompile` have random numbers of their own, so each other program is the same with this choice and without it.
    line_random = MersenneTwister(hash(rand(copy(own_random), UInt32), UInt(3)) % UInt32)
    rand(line_random) < 0.6 && append!(parts, make_precompile_lines(line_random, generator))
    generator.can_add_structs = false        # a request to an instance of the program can use only the structs that are here
    foreach(type -> is_array(type) && push!(types, get_element(type)), types)          # it also comes to the types that it adds
    return join(parts, "\n") * join(make_description(generator, type) for type in unique(filter(!is_open, types))) *
           join(make_field_description(place) for place in 1:maximum(owner -> length(owner.field_types), generator.structs; init = 0)) * make_open_descriptions(generator), runs, generator
end

"""
Whether a field of a type holds an address in Julia. Then it has no value after a `new` that gives it none, and a read of it throws. Another field has any bits in Julia
then, and 0 in the language.
"""
function has_address(generator, type)
    (type in REAL_TYPES || type in ADDRESS_TYPES || type in ("Char", "Nothing")) && return false
    is_union(type) && return any(member -> has_address(generator, member), get_members(type))
    is_tuple(type) && return any(part -> has_address(generator, part), get_parts(type))
    owner = is_open(type) || is_array(type) ? nothing : find_struct_of(generator, type)
    return owner === nothing || owner.is_mutable || any(field -> has_address(generator, field), owner.field_types)
end

"The places of the fields that the short `new` of a struct leaves without a value."
function list_empty_places(generator, owner)
    owner.filled_count < 0 && return Int[]
    return filter(place -> has_address(generator, owner.field_types[place]), (owner.filled_count + 1):length(owner.field_types))
end

"""
The two methods in the text of a struct with a short `new`: one gives a value to each field, and one gives values to the first fields only. The second one then writes each
field that would have any bits in Julia.
"""
function make_empty_methods(generator, owner)
    (; name, field_types, filled_count) = owner
    write_arguments(count) = join(("x$place" for place in 1:count), ", ")
    written = setdiff((filled_count + 1):length(field_types), list_empty_places(generator, owner))
    writes = join("        value.x$place = $(make_smallest_value(generator, Dict{String,String}(), field_types[place]))\n" for place in written)
    values, first_values = write_arguments(length(field_types)), write_arguments(filled_count)
    return "    function $name($values)\n        return new($values)\n    end\n" *
           "    function $name($first_values)\n        value = new($first_values)\n$(writes)        return value\n    end\n"
end

"The generator with operations on values of open types: in no function, in some of them, or in most of them."
function copy_with_open_types(generator, random)
    parts = map(name -> getfield(generator, name), fieldnames(LanguageGenerator)[1:end-3])
    return LanguageGenerator(parts..., MersenneTwister(rand(random, UInt32)), rand(random, (0.0, 0.0, 0.1, 0.1, 0.4)), String[])
end

# The functions that Julia calls for a comparison without an own method, and the comparison itself.
const FALLBACK_NAMES = Dict("!=" => ["!=", "=="], "isequal" => ["isequal", "=="], "<" => ["<", "isless"], ">" => [">", "<", "isless"], "<=" => ["<=", "<", "isless", "=="], ">=" => [">=", "<=", "<", "isless", "=="])

"""
Whether a call of a function of the language can have a value of an open type. Such a call can reach each method, so all methods stand before it: a method that
stands after it can call the function around the call, and then no function of the circle has a known result type.
"""
is_open_name(generator, name) = isempty(intersect(get(FALLBACK_NAMES, name, [name]), generator.closed_names))

has_open_chance(generator, share = generator.open_share) = share > 0 && rand(generator.open_random) < share

"A value whose type only the run knows, or the value itself."
open_value(generator, value) = has_open_chance(generator) ? "as_Any0($value)" : value

"""
A value for a place that needs the type `type`. Some values have a type that only the run knows, and a few of these do not fit. `make(type)` gives the text of a value of a type.
"""
function open_placed_value(generator, type, make)
    type != "Any" && has_open_chance(generator, generator.open_share / 6) && return "as_Any0($(make(rand(generator.open_random, generator.types))))"
    return open_value(generator, make(type))
end

"The count of a new array: a number, or some values of an open type, of which a few are no count."
function open_count(generator, count)
    has_open_chance(generator, generator.open_share / 4) && return "as_Any0($(rand(generator.open_random, ("true", "0x01", "Int32(2)", "1.0", "'a'", "nothing", "-1"))))"
    return open_value(generator, count)
end

"""
An operation of the language with some values, of which some have an open type. `write` gives the text for the texts of the values. The result has the type `type`, and the
run tests this. Sometimes the program calls the function as a value. A statement is a call whose result nobody uses.
"""
function write_open(write, generator, name, type, values...; is_statement = false)
    is_known = type == "Any" || is_exact(type) && !is_tuple(type)
    is_known && generator.open_share > 0 && is_open_name(generator, name) || return write(values...)
    # The compiler refuses a written exponent below 0 for a value of an open type.
    name == "^" && startswith(last(values), '-') && return write(values...)
    if has_open_chance(generator, generator.open_share / 3) && (is_operator_name(name) || name in ("length", "copy", "div", "rem", "xor", "isless", "isequal", "sqrt", "ncodeunits"))
        text = "as_Any0($name)($(join(values, ", ")))"
    else
        opened = [open_value(generator, value) for value in values]
        # `push!` of an array gives no value, so a result of an own `push!` needs a first value that is no array.
        name == "push!" && !is_statement && (opened[1] = values[1])
        opened == collect(values) && return write(values...)
        text = write(opened...)
    end
    type == "Any" && return text
    # A program can call a struct and read it with an index, and `(a)::S1(b)` has the type `S1(b)`.
    return find_struct_of(generator, type) === nothing ? "($text)::$type" : "(($text)::$type)"
end

"The operations that take one value or two values of random types."
const OPEN_NAMES = ["+", "-", "*", "/", "&", "|", "<<", ">>", ">>>", "xor", "div", "rem", "<", "<=", ">", ">=", "==", "!=", "isless", "isequal", "getindex", "codeunit",
                    "!", "sqrt", "round", "length", "copy", "ncodeunits", "Int", "UInt8", "Int32", "Float64", "Float32", "Char", "Symbol"]

"An operation on values of random types. Most often, both are numbers. Julia has no method for some of them, and for some others only Giulia has none."
function make_open_operation(generator, variables, depth)
    random = generator.open_random
    name = rand(random, filter(name -> is_open_name(generator, name), OPEN_NAMES))
    others = ["Char"; "String"; "Symbol"; filter(type -> is_array(type) && !holds_open_values(type) && find_struct_of(generator, get_element(type)) === nothing, generator.types)]
    # Two structs without an own `==` are not compared, as in `can_be_same`.
    name in ("==", "!=", "isequal") || append!(others, (owner.name for owner in generator.structs))
    filter!(type -> !contains(type, "Tuple"), others)
    make_part() = "as_Any0($(make_value(generator, variables, rand(random) < 0.7 ? rand(random, REAL_TYPES) : rand(random, others), depth - 1)))"
    count = findfirst(==(name), OPEN_NAMES) <= findfirst(==("codeunit"), OPEN_NAMES) ? 2 : 1
    return write_call(name, [make_part() for _ in 1:count])
end

"The text of a field of each struct that has the place: the function finds the field by its name."
make_field_description(place) = "function describe_x$place(value, depth::Int)::String\n    return describe(value.x$place, depth)\nend\n"

"""
The descriptions of the values without one of their own. A value of an open type has the description of its type, which the call selects when the
program runs, and `nothing` has one too. Tests with `isa` find the description of a tuple.
A tuple of another type has the descriptions of its parts, when the program has tuples of each length.
"""
function make_open_descriptions(generator)
    tests = join("    if value isa $type\n        return $(write_description(type, "value", "depth"))\n    end\n" for type in unique(filter(is_tuple, generator.types)))
    any(is_open_tuple, generator.types) && (tests *= OPEN_TUPLE_DESCRIPTION)
    has_missing = any(startswith("Union{Missing,"), generator.types)
    return "function describe(value::Nothing, depth::Int)::String\n    return \"nothing\"\nend\n" *
           (has_missing ? "const missing = Missing()\nfunction describe(value::Missing, depth::Int)::String\n    return \"missing\"\nend\n" : "") *
           "function describe(value, depth::Int)::String\n$(tests)    return \"other\"\nend\n"
end

"The read of a part of a tuple: by its place, by its name, or by a name that only the run knows. The text of the tuple and the place select the form."
function write_part(tuple, type, place)
    is_named_tuple(type) || return "$tuple[$place]"
    name, part_type, form = get_part_names(type)[place], get_parts(type)[place], mod(length(tuple) + place, 5)
    form == 1 && return "getfield($tuple, :$name)"
    form == 2 && return "(getfield($tuple, Symbol(\"$name\"))::$part_type)"
    form == 3 && return "(take_part($tuple, :$name)::$part_type)"
    return "$tuple.$name"
end

# The form in which a program reads or changes a field comes from the text of the use, such as `v1.x2`, so it takes no random number.
choose_field_form(generator, use) = mod(sum(codeunits(use)) + generator.count, 6)

"The read of a field: `v1.x2`, `getfield` with a symbol, or a name that only the run knows. Then the text says the type of the field."
function write_field_read(generator, use, type)
    owner, field = rsplit(use, '.'; limit = 2)
    form = choose_field_form(generator, use)
    form == 1 && return "getfield($owner, :$field)"
    form in (2, 3, 4) && is_exact(type) && !is_tuple(type) || return use
    return "($(form == 2 ? "getfield($owner, Symbol(\"$field\"))" : "$(form == 3 ? "take_field" : "take_open_field")($owner, :$field)")::$type)"
end

"The change of a field with a value of its type: `v1.x2 = value`, `setfield!` with a symbol, or a name that only the run knows."
function write_field_change(generator, use, value)
    owner, field = rsplit(use, '.'; limit = 2)
    form = choose_field_form(generator, use)
    form == 1 && return "setfield!($owner, :$field, $value)"
    form == 2 && return "setfield!($owner, Symbol(\"$field\"), $value)"
    form == 3 && return "change_field!($owner, :$field, $value)"
    return "$use = $value"
end

"The call that describes a value of a type."
write_description(type, value, depth) = "describe$(is_tuple(type) ? "_$(make_tag(type))" : "")($value, $depth)"

"Add a tuple type with zero to five parts, one of them a type with a name when the name is given, and sometimes an array and a union of it."
function add_tuple_type!(generator, name = nothing)
    pool = filter(type -> length(type) < 40, generator.types)
    parts = has_chance(generator, 0.15) ? fill(choose(generator, pool), choose(generator, 2:5)) : [choose(generator, pool) for _ in 1:choose(generator, (0, 1, 2, 2, 2, 3, 3, 4))]
    name === nothing || insert!(parts, choose(generator, 1:length(parts)+1), name)
    type = "Tuple{$(join(parts, ","))}"
    push!(generator.types, type, type)
    has_chance(generator, 0.5) && push!(generator.types, "Vector{$type}")
    has_chance(generator, 0.3) && push!(generator.types, "Union{Nothing,$type}")
end

"""
Add a type of a tuple whose parts have names, one of them a type with a name when the name is given, and sometimes an array and a union of it. Two types can have the same names in
another order. A part has no tuple type whose values have other types, because the language refuses it.
"""
function add_named_tuple_type!(random, generator, name = nothing)
    pool = filter(type -> length(type) < 40 && type != "NamedTuple" && !is_open_tuple(type) && (is_open(type) || is_exact(type)), generator.types)
    parts = String[rand(random, pool) for _ in 1:rand(random, (0, 1, 2, 2, 2, 3, 3, 4))]
    name === nothing || insert!(parts, rand(random, 1:length(parts)+1), name)
    names = shuffle(random, ["a", "b", "c", "d", "x1"])
    type = "@NamedTuple{$(join((part == "Any" ? names[place] : "$(names[place])::$part" for (place, part) in enumerate(parts)), ","))}"
    push!(generator.types, type, type)
    rand(random) < 0.5 && push!(generator.types, "Vector{$type}")
    rand(random) < 0.3 && push!(generator.types, "Union{Nothing,$type}")
end

write_named_parts(names, values) = isempty(names) ? "(;)" : "($(join(("$name = $value" for (name, value) in zip(names, values)), ", "))$(length(names) == 1 ? "," : ""))"

"A value of a tuple type. `(a = 1,)` has the type `@NamedTuple{a::Int}`, so a function gives a value of a type with a part of an open type."
function write_typed_tuple(type, values)
    is_named_tuple(type) || return write_tuple(values)
    return has_open_part(type) ? "new_$(make_tag(type))($(join(values, ", ")))" : write_named_parts(get_part_names(type), values)
end

"The function that gives a value of a type with a part of an open type, and one that gives the same parts in a tuple whose types only the run knows."
function make_named_helpers(type)
    names, tag = get_part_names(type), make_tag(type)
    arguments = join((part == "Any" ? name : "$name::$part" for (name, part) in zip(names, get_parts(type))), ", ")
    return "function new_$tag($arguments)::$type\n    return $(write_named_parts(names, names))\nend\n\n" *
           "function loose_$tag($(join(names, ", ")))::NamedTuple\n    return (; $(join(names, ", ")))\nend\n"
end

"A tuple type, and the one with `Any` as its first part, whose values lie in memory in another way."
list_two_layouts(type) = type == "Tuple{}" ? [type] : [type, "Tuple{$(join(["Any"; get_parts(type)[2:end]], ","))}"]

"Whether a type has each value of another one, for two tuple types with a part `Any` in one of them, for `Any`, for `NamedTuple` and for two equal types."
has_values_of(type, other) = type == other || type == "Any" || type == "NamedTuple" && is_named_tuple(other) || is_plain_tuple(type) && is_plain_tuple(other) &&
                             length(get_parts(type)) == length(get_parts(other)) && all(splat(has_values_of), zip(get_parts(type), get_parts(other)))

write_tuple(values) = length(values) == 1 ? "($(only(values)),)" : "($(join(values, ", ")))"

"Zero to two abstract types, the second one sometimes below the first one. Return their texts."
function make_abstract_types!(generator)
    texts = String[]
    for index in 1:choose(generator, 0:2)
        name, above = "A$index", index > 1 && has_chance(generator, 0.5) ? "A$(index - 1)" : ""
        generator.abstracts[name] = above == "" ? [name] : [name; generator.abstracts[above]]
        # A type of the program can stand below an abstract type of the language too.
        haskey(generator.language_types, above) && (generator.language_types[name] = generator.language_types[above])
        if above == "" && has_chance(generator, 0.3)
            above = generator.language_types[name] = choose(generator, ("Number", "Real", "Signed", "AbstractFloat", "AbstractString", "AbstractChar"))
        end
        push!(texts, "abstract type $name$(above == "" ? "" : " <: $above") end\n")
    end
    return texts
end

"Add the open types that have values of a new struct: the abstract types above it, its union with `Nothing` or `Missing`, and a union with a struct before it."
function add_open_types!(generator, name)
    for abstract in find_struct_of(generator, name).supertypes
        abstract in generator.types || push!(generator.types, abstract, "Vector{$abstract}")
    end
    has_chance(generator, 0.4) && push!(generator.types, "Union{Nothing,$name}")
    # The number of the types selects the structs that have a union with `Missing`. It takes no random number, so each program without such a struct is the same.
    mod(length(generator.types) + sum(codeunits(name)), 6) == 0 && push!(generator.types, "Union{Missing,$name}")
    others = [other.name for other in generator.structs if other.name != name]
    !isempty(others) && has_chance(generator, 0.3) && push!(generator.types, "Union{$(choose(generator, others)),$name}")
end

"A name with its type. A name of type `Any` sometimes has no type, as in the text that the printer writes."
write_typed_name(generator, name, type) = type == "Any" && has_chance(generator, 0.5) ? name : "$name::$type"

"The function of a type with values of other types that gives its value as a value of this type, so a variable of the type can hold it."
make_open_helper(type) = "function as_$(make_tag(type))(value$(type == "Any" ? "" : "::$type"))::$type\n    return value\nend\n"

"The exact types whose values a value of an open type can be. `Nothing` stands for the value `nothing`, and `Missing` for `missing`."
function list_types_below(generator, type)
    type == "Any" && return ["Nothing"; unique(filter(!is_open, generator.types))]
    is_union(type) && return get_members(type)
    type == "NamedTuple" && return unique(filter(is_named_tuple, generator.types))
    is_open_tuple(type) && return unique(filter(other -> is_plain_tuple(other) && is_below(generator, other, type), generator.types))
    return [owner.name for owner in generator.structs if type in owner.supertypes]
end

"Whether each value of a type is a value of an open type."
function is_below(generator, type, open)
    (type == open || open == "Any") && return true
    is_union(type) && return all(member -> is_below(generator, member, open), get_members(type))
    is_union(open) && return type in get_members(open)
    open == "NamedTuple" && return is_named_tuple(type)
    is_open_tuple(open) && return is_below_open_tuple(generator, type, open)
    is_open_tuple(type) && return false
    is_abstract(open) || return false
    is_abstract(type) && return open in generator.abstracts[type]
    owner = find_struct_of(generator, type)
    return owner !== nothing && open in owner.supertypes
end

"""
A function with two to four methods, which take one or two arguments of open and exact types and give one result type. A call with values of
open types selects one of them when the program runs. The methods call only the functions that give a value an open type, so a call ends
whichever method it selects, and each function after them can call them. The methods of some families have keywords, each method its own ones.
"""
function make_family!(generator, name)
    argument_count, result_type = choose(generator, 1:2), choose(generator, generator.types)
    has_keywords = has_chance(generator, 0.5)
    pool = unique(filter(type -> is_open(type) && !occursin("Tuple{", type) || find_struct_of(generator, type) !== nothing || type in ("Int", "String"), generator.types))
    lists, texts, methods = Vector{String}[], String[], LanguageFunction[]
    for _ in 1:choose(generator, 2:4)
        argument_types = [choose(generator, pool) for _ in 1:argument_count]
        argument_types in lists && continue                   # Julia keeps only the later one of two methods with the same types
        push!(lists, argument_types)
        generator.call_count = 0
        keywords = has_keywords && has_chance(generator, 0.75) ? make_keywords(generator) : LanguageKeyword[]
        method = LanguageFunction(name, argument_types, 0, keywords, result_type)
        push!(methods, method)
        generator.converts_result = true
        variables = Dict{String,String}()
        arguments = make_arguments_text(generator, method, variables)
        body, _ = make_statements(generator, variables, result_type, 1, true, false)
        push!(texts, "function $name($arguments)::$result_type\n$(body)end\n")
    end
    # A method for all other values that never comes back, so it adds nothing to the result type of a call. No call of the generator names it.
    if !any(types -> all(==("Any"), types), lists) && has_chance(generator, 0.3)
        arguments = join(("a$place" for place in 1:argument_count), ", ")
        ending = choose(generator, ["error(\"no $name for these values\")", "throw(a1)", "if a1 isa Int\n        throw(ErrorException(\"a number\"))\n    else\n        error(\"no number\")\n    end"])
        push!(texts, "function $name($arguments)\n    $ending\nend\n")
    end
    append!(generator.functions, methods)
    return join(texts, "\n")
end

"One to three keywords in a random order, of which most have a default value."
make_keywords(generator) = [LanguageKeyword("k$place", choose(generator, generator.types), has_chance(generator, 0.7))
                            for place in shuffle(generator.random, 1:3)[1:choose(generator, 1:3)]]

"""
The keywords of a call with their values, in a random order: each one without a default value and some of the others. Some values have the type
`Any`, and few of them do not fit, so the run throws a `TypeError`.
"""
function make_given_keywords(generator, variables, callee, depth)
    keywords = shuffle(generator.random, [keyword for keyword in callee.keywords if !keyword.has_default || has_chance(generator, 0.5)])
    return join(map(keywords) do keyword
        has_chance(generator, 0.75) && return "$(keyword.name) = $(make_value(generator, variables, keyword.type, depth - 1))"
        type = has_chance(generator, 0.8) ? keyword.type : "Any"
        return "$(keyword.name) = as_$(make_tag("Any"))($(make_value(generator, variables, type, depth - 1)))"
    end, ", ")
end

"""
A call of a method of a family where some values have an open type, so the program selects the method when it runs. Most of these values have
a type that the method takes. Each value for an argument of an open type has an open type too: with exact types, a call that fits two methods
without a winner is an error of the checker, and in Julia it stops when it runs.
"""
function make_selecting_call(generator, variables, method, depth)
    generator.call_count -= 1
    values = String[]
    for type in method.argument_types
        above = sort!(filter(other -> is_open(other) && is_below(generator, type, other), unique(generator.types)))
        if isempty(above) || !is_open(type) && has_chance(generator, 0.3)
            push!(values, make_value(generator, variables, type, depth - 1))
        else
            open = choose(generator, above)
            inner = has_chance(generator, 0.85) ? type : open
            push!(values, "as_$(make_tag(open))($(make_value(generator, variables, inner, depth - 1)))")
        end
    end
    given = make_given_keywords(generator, variables, method, depth)
    own_random = MersenneTwister(hash(given, hash(values)) % UInt32)
    rand(own_random) < 0.3 && return make_invoke(own_random, generator, variables, method, values, given)
    return "$(method.name)($(join(values, ", "))$(isempty(given) ? "" : "; ")$given)"
end

"""
An `invoke` of a method with some values, of which a few do not fit. The written types are those of the method, which then wins. At some places the
type of a variable with an open type stands for the written type, and then the program selects the method when it runs. The random numbers come from
a generator of the call, so the rest of the program is the same with an `invoke` and without it.
"""
function make_invoke(random, generator, variables, method, values, given)
    types = copy(method.argument_types)
    for (place, type) in enumerate(types)
        names = filter(name -> is_below(generator, variables[name], type), list_open_variables(variables))
        !isempty(names) && rand(random) < 0.5 && !any(is_union, types[1:end .!= place]) || continue
        values[place] = rand(random, names)
        types[place] = "typeof($(values[place]))"
    end
    return "invoke($(method.name), Tuple{$(join(types, ", "))}, $(join(values, ", "))$(isempty(given) ? "" : "; ")$given)"
end

"A value of an open type: a value of a type below it, sometimes through the function of the type that gives it the open type."
function make_open_value(generator, variables, type, depth)
    loose = type in ("Any", "NamedTuple") ? unique(filter(has_open_part, generator.types)) : String[]
    if !isempty(loose) && has_chance(generator, 0.2)
        named = choose(generator, loose)
        return "loose_$(make_tag(named))($(join((make_value(generator, variables, part, depth - 1) for part in get_parts(named)), ", ")))"
    end
    type == "Any" && depth > 0 && has_open_chance(generator) && return make_open_operation(generator, variables, depth)
    other = choose(generator, list_types_below(generator, type))
    # A number that can also be `nothing` comes from a text.
    is_number = other in NUMBER_TYPES || other in FLOAT_TYPES
    from_text = is_number && "Nothing" in list_types_below(generator, type) && has_chance(generator, 0.2)
    value = from_text ? "tryparse($other, $(make_number_source(generator, other, part -> make_value(generator, variables, part, depth - 1))))" :
            other in ("Nothing", "Missing") ? lowercase(other) : make_value(generator, variables, other, depth - 1)
    if depth > 0 && (type == "Any" || !is_union(type) && !is_open_tuple(type) && type != "NamedTuple") && has_open_chance(generator, generator.open_share / 3)
        value = make_mixed_value(generator, variables, type, value, depth)
    end
    return has_chance(generator, 0.3) ? "as_$(make_tag(type))($value)" : value
end

"The value of an open type from two paths, which can have two exact types: `(a ? b : c)`, and `(a && b)` or `(a || b)` in a place of each value. The type of the whole value is then that of `typejoin`."
function make_mixed_value(generator, variables, type, value, depth)
    condition = make_value(generator, variables, "Bool", depth - 1)
    type == "Any" && rand(generator.open_random) < 0.3 && return "($condition $(rand(generator.open_random, ("&&", "||"))) $value)"
    other = choose(generator, list_types_below(generator, type))
    return "($condition ? $value : $(other in ("Nothing", "Missing") ? lowercase(other) : make_value(generator, variables, other, depth - 1)))"
end

"The smallest value of an open type. The generator makes the first struct below an abstract type before the type has a value, so its fields do not hold the type."
function make_smallest_open_value(generator, variables, type)
    below = list_types_below(generator, type)
    "Nothing" in below && return "nothing"
    "Missing" in below && return "missing"
    return make_smallest_value(generator, variables, first(below))
end

"""
Whether a value of a type holds a float that `===` compares. Two floats with other bits can be equal in a run of the language and in stock Julia,
whose operations give a `NaN` other bits, so `===` compares no such values. An array and a struct that can change are compared by their place.
"""
function has_float(generator, type, seen = Set{String}())
    type in seen && return false
    push!(seen, type)
    type in FLOAT_TYPES && return true
    is_open_tuple(type) && return ((first_types, repeated) = read_open_tuple(type); any(part -> has_float(generator, part, seen), [first_types; repeated]))
    is_open(type) && return any(other -> has_float(generator, other, seen), list_types_below(generator, type))
    is_tuple(type) && return any(part -> has_float(generator, part, seen), get_parts(type))
    owner = find_struct_of(generator, type)
    return owner !== nothing && !owner.is_mutable && any(field -> has_float(generator, field, seen), owner.field_types)
end

"The test of a value with a type of the text, or with this type as a value that only the run knows. The text of the value selects the form."
write_type_test(value, type) = isodd(length(value)) ? "($value isa $type)" : "is_value_of($value, $type)"

"Questions about the types of values: `isa`, `typeof`, `===`, `x === nothing`, and `hasmethod` of a family."
function list_type_questions(generator, make_value_part)
    questions = Function[]
    owners = [owner for owner in generator.structs if !isempty(list_empty_places(generator, owner))]
    # The type of the object and the name of the field stand in the text, or only the run knows one of them.
    function ask_for_value()
        owner = choose(generator, owners)
        field, value = "x$(choose(generator, list_empty_places(generator, owner)))", make_value_part(owner.name)
        return choose(generator, ("isdefined($value, :$field)", "isdefined($value, Symbol(\"$field\"))", "has_field_value($value, :$field)"))
    end
    isempty(owners) || append!(questions, fill(ask_for_value, 3))
    open_types = sort!(unique(filter(is_open, generator.types)))
    isempty(open_types) && return questions
    # A test of a variable tells the compiler the type of the variable in the branch, so the tested value is the result of a call.
    part(type) = "as_$(make_tag(type))($(make_value_part(type)))"
    tested = sort!(unique([[owner.name for owner in generator.structs]; collect(keys(generator.abstracts)); "Int"; "String"; "Nothing";
                           any(startswith("Union{Missing,"), open_types) ? ["Missing", "Union{}"] : String[];
                           filter(type -> is_tuple(type) || is_open_tuple(type) || type == "NamedTuple", generator.types)]))
    push!(questions, () -> write_type_test(part(choose(generator, open_types)), choose(generator, tested)))
    # The type of a tuple in the place of an open type is not in the language yet.
    known = filter(type -> !is_open_tuple(type) && !any(other -> is_tuple(other) || is_open_tuple(other) || other == "NamedTuple", list_types_below(generator, type)), open_types)
    isempty(known) || push!(questions, () -> (type = choose(generator, known); below = filter(other -> !(other in ("Nothing", "Missing")) && !is_array(other), list_types_below(generator, type));
                                              isempty(below) ? "true" : "(typeof($(part(type))) === $(choose(generator, below)))"))
    with_nothing = filter(type -> "Nothing" in list_types_below(generator, type), open_types)
    isempty(with_nothing) || push!(questions, () -> "($(part(choose(generator, with_nothing))) $(choose(generator, ("===", "!=="))) nothing)")
    with_missing = filter(type -> "Missing" in list_types_below(generator, type), open_types)
    isempty(with_missing) || push!(questions, () -> "($(part(choose(generator, with_missing))) $(choose(generator, ("===", "!=="))) missing)")
    compared = filter(type -> !has_float(generator, type), open_types)
    isempty(compared) || push!(questions, () -> (type = choose(generator, compared); "($(part(type)) $(choose(generator, ("===", "!=="))) $(part(type)))"))
    # With types that the compiler knows, two methods without a winner are an error of the checker, where Julia gives `false`. So a question has
    # the types of a method, which wins, or another count of types, which no method of the family takes.
    methods = filter(method -> startswith(method.name, 'h'), generator.functions)
    if !isempty(methods)
        push!(questions, () -> (method = choose(generator, methods);
                                types = has_chance(generator, 0.7) ? method.argument_types : [choose(generator, generator.types) for _ in 1:(3 - length(method.argument_types))];
                                "hasmethod($(method.name), Tuple{$(join(types, ", "))})"))
    end
    return questions
end

"Questions about tuples whose types the compiler knows: `==`, `===`, `isa` and `typeof`."
function list_tuple_questions(generator, make_value_part)
    questions = Function[]
    types = unique(filter(is_tuple, generator.types))
    ask(form, asked) = isempty(asked) || push!(questions, () -> (type = choose(generator, asked); form(type, () -> make_value_part(type))))
    ask((_, part) -> "($(part()) $(choose(generator, ("==", "!="))) $(part()))", filter(type -> !holds_open_values(type) && can_compare(can_be_same(generator), generator, "==", type, type), types))
    ask((_, part) -> "($(part()) $(choose(generator, ("===", "!=="))) $(part()))", filter(type -> !has_parameter(type) && !has_float(generator, type), types))
    ask((type, part) -> write_type_test(part(), choose(generator, types)), types)
    # The language compares two tuples of each length with `==` when all parts have one exact type. This is a call with values of open types.
    signs = generator.open_share > 0 ? filter(sign -> is_open_name(generator, sign), ["==", "!="]) : String[]
    isempty(signs) || ask((type, part) -> "(as_$(make_tag(type))($(part())) $(choose(generator, signs)) as_$(make_tag(type))($(part())))",
        filter(type -> (part = find_only_part(type)) !== nothing && !holds_open_values(part) && can_compare(can_be_same(generator), generator, "==", part, part),
               unique(filter(is_open_tuple, generator.types))))
    ask((type, part) -> "(typeof($(part())) === $(choose(generator, filter(is_exact, types))))", filter(is_exact, types))
    return questions
end

"The variables with an open type."
list_open_variables(variables) = sort!([name for (name, type) in variables if is_open(type)])

"The variables with an exact type."
list_exact_variables(variables) = sort!([name for (name, type) in variables if !is_open(type)])

"""
A test of the type of a variable with an open type, and an assignment in the branch that reads the variable as a value of the type of the test,
as a whole or by a field. The branch does not change the variable.
"""
function make_type_test(generator, variables, depth)
    name = choose(generator, list_open_variables(variables))
    test, narrow = make_type_condition(generator, name, variables[name])
    narrow == "" && return ""
    text = make_narrow_read(generator, variables, name, narrow, depth + 1)
    text == "" && return ""
    indent = "    "^depth
    return "$(indent)if $test\n$text$(indent)end\n"
end

"""
A test that never holds, because it asks a variable with an exact type for another exact type, and the code that never runs. This code reads the
variable as a value of the other type.
"""
function make_dead_test(generator, variables, depth)
    name = choose(generator, list_exact_variables(variables))
    others = filter(!=(variables[name]), [[owner.name for owner in generator.structs]; "Int"; "String"; is_tuple(variables[name]) ? String[] : filter(is_tuple, generator.types)])
    other = choose(generator, others)
    text = make_narrow_read(generator, variables, name, other, depth + 1)
    text == "" && return ""
    indent = "    "^depth
    test = "$name isa $other"
    form = choose(generator, 1:4)
    form == 1 && return "$(indent)if !($test)\n$(indent)else\n$text$(indent)end\n"
    form == 2 && !has_parameter(variables[name]) && return "$(indent)while $test\n$text$(indent)end\n"
    form == 3 && return "$(indent)if $name === nothing || $test\n$text$(indent)end\n"
    return "$(indent)if $test && $(make_value(generator, variables, "Bool", 2))\n$text$(indent)end\n"
end

"An assignment that reads a variable as a value of a type that a test asks for, as a whole or by a field, or \"\" when its variable has another type."
function make_narrow_read(generator, variables, name, narrow, depth)
    owner = find_struct_of(generator, narrow)
    type, value = narrow, name
    if owner !== nothing && !isempty(owner.field_types) && has_chance(generator, 0.6)
        place = choose(generator, eachindex(owner.field_types))
        type, value = owner.field_types[place], "$name.x$place"
    elseif is_tuple(narrow) && !isempty(get_parts(narrow)) && has_chance(generator, 0.6)
        place = choose(generator, eachindex(get_parts(narrow)))
        type, value = get_parts(narrow)[place], write_part(name, narrow, place)
    end
    target = "v$(choose(generator, 1:2))_$(make_tag(type))"
    get(variables, target, type) == type || return ""
    is_exact(type) || (value = "as_$(make_tag(type))($value)")
    return "$("    "^depth)$target = $value\n"
end

"""
A condition that is true when a variable of an open type has a value of a narrower type, and this type: `x isa S`, or `x !== nothing` for a
union of `Nothing` and one type, and `x !== missing` for one with `Missing`. The type is "" when the open type has no other value than `nothing`.
"""
function make_type_condition(generator, name, type)
    below = list_types_below(generator, type)
    others = filter(type -> !(type in ("Nothing", "Missing")), below)
    isempty(others) && return "", ""
    length(below) == 2 && "Nothing" in below && has_chance(generator, 0.5) && return "$name !== nothing", only(others)
    length(below) == 2 && "Missing" in below && has_chance(generator, 0.5) && return "$name !== missing", only(others)
    wide_tuples = type == "Any" ? filter(is_open_tuple, generator.types) : String[]
    narrow = !isempty(wide_tuples) && has_chance(generator, 0.4) ? choose(generator, wide_tuples) : choose(generator, others)
    return "$name isa $narrow", narrow
end

"The types of the methods of a function: one for each count of the arguments with a default value that a call gives."
list_method_types(callee::LanguageFunction) = [callee.argument_types[1:end-count] for count in 0:callee.default_count]

"Whether a function has a method with the name and the types of another one. Julia keeps only the later one of the two."
has_same_types(generator, callee) =
    any(other -> other.name == callee.name && !isempty(intersect(list_method_types(other), list_method_types(callee))), generator.functions)

"""
Whether the compiler can refuse a call that leaves out an argument when `callee` gets its name from an earlier function. A default value of an open type selects among all methods of the name in the
run. So each of them must give a value, and the body of a later method can make a circle of calls without a known result type.
"""
function can_refuse_default(generator, callee)
    generator.open_share > 0 || return false
    methods = filter(other -> other.name == callee.name, generator.functions)
    return any(other -> other.default_count > 0, methods) || callee.default_count > 0 && callee.result_type != "" && any(other -> other.result_type == "", methods)
end

"""
A function, whose last arguments can have a default value, and which can have keywords. A function with the types of another one gets another name, and so does one that
the compiler can refuse with this name.
"""
function make_function(generator, name, index)
    argument_types = [choose(generator, generator.types) for _ in 1:choose(generator, 0:3)]
    default_count = !isempty(argument_types) && has_chance(generator, 0.25) ? choose(generator, 1:length(argument_types)) : 0
    keywords = has_chance(generator, 0.25) ? make_keywords(generator) : LanguageKeyword[]
    result_type = has_chance(generator, 0.15) ? "" : choose(generator, generator.types)
    callee = LanguageFunction(name, argument_types, default_count, keywords, result_type)
    # A call selects among the methods of a name when the program runs only in a family, so a function with an open argument has a name of its own.
    has_same_types(generator, callee) || can_refuse_default(generator, callee) || !all(is_exact, argument_types) || return make_function_text(generator, callee)
    return make_function_text(generator, LanguageFunction("g$index", argument_types, default_count, keywords, result_type))
end

choose_exact_type(generator) = choose(generator, filter(is_exact, generator.types))

"""
An own method of an operator or of a function of the language. A struct is at one place or more, and each argument has an exact type. The last places of an index can have a default value, and
a function with a call as `length(x)` can have default values and keywords.
"""
function make_operation(generator::LanguageGenerator)
    is_operator = has_chance(generator, 0.5)
    name, count = is_operator ? choose(generator, OPERATORS) : (((name, counts) = choose(generator, OWN_FUNCTIONS)); (name, choose(generator, counts)))
    make_struct() = choose(generator, generator.structs).name
    argument_types = [has_chance(generator, 0.7) ? choose_exact_type(generator) : make_struct() for _ in 1:count]
    # Most often, the two values of a comparison have the same type.
    is_comparison_name(name) && has_chance(generator, 0.6) && fill!(argument_types, make_struct())
    is_operator && any(type -> find_struct_of(generator, type) !== nothing, argument_types) || (argument_types[1] = make_struct())
    if is_operator && is_comparison_name(name) && rand(generator.open_random) < 0.25
        # A comparison with one value, such as `==(a)`, gives a value of any type.
        return LanguageFunction(name, [make_struct()], 0, LanguageKeyword[], choose(generator, generator.types))
    end
    is_called = !is_operator && !(name in ("getindex", "setindex!", "isless", "isequal"))
    free_count = is_called || name == "getindex" ? count - 1 : name == "setindex!" ? count - 2 : 0
    default_count = free_count > 0 && has_chance(generator, 0.25) ? choose(generator, 1:free_count) : 0
    result_type = is_comparison_name(name) ? "Bool" : name == "setindex!" || is_called && has_chance(generator, 0.15) ? "" : choose(generator, generator.types)
    # The library turns each `Real` into a `Float64`, so the conversion of a struct below `Real` gives a value of the type.
    name in REAL_TYPES && find_upper_type(generator, argument_types[1]) <: Real && (result_type = name)
    # No method of the call of a struct has a keyword here. `KeywordListComparison.jl` compares such methods.
    return LanguageFunction(name, argument_types, default_count, is_called && name != "::" && has_chance(generator, 0.2) ? make_keywords(generator) : LanguageKeyword[], result_type)
end

"The text of a new function. A default value uses the arguments and the keywords before it."
function make_function_text(generator, callee)
    (; name, result_type) = callee
    generator.call_count = 3
    variables = Dict{String,String}()
    type_count = length(generator.types)
    text = make_arguments_text(generator, callee, variables)
    append!(generator.types, list_body_types(generator, callee))
    # A function of an open type has its result written, because its values can have more than one exact type.
    generator.converts_result = result_type != "" && (!is_exact(result_type) || has_chance(generator, 0.3))
    body, _ = make_statements(generator, variables, result_type, 1, true, false)
    body = write_variable_types(body, Dict(make_tag(type) => type for type in generator.types))
    # A function that always ends with an error has no result, except a written one. A `return` in a branch can be one that never runs, so only a
    # `return` outside of each branch tells that the function has a result. No `return` runs after a branch that ends with an error and that the types
    # select, with a test such as `isa` or `===`.
    can_always_fail = !occursin(r"^    return "m, body) || occursin("error(", body) && occursin(r" isa | [=!]== ", body)
    written = generator.converts_result || result_type != "" && can_always_fail ? "::$result_type" : ""
    resize!(generator.types, type_count)
    push!(generator.functions, callee)
    return "function $(write_own_head(name, text))$written$(write_parameters(callee))\n$(body)end\n"
end

"The body of a function where some variables have their type at their first value, as `v1_Int0::Int = 5`. `types` has the type of each tag. The text chooses the variables, so it needs no random number."
function write_variable_types(body, types)
    lines = split(body, '\n')
    seen = Set{SubString{String}}()
    for (index, line) in enumerate(lines)
        found = match(r"^ *(v\d_(\w+)) = ", line)
        if found !== nothing && found[1] ∉ seen && haskey(types, found[2]) && iseven(length(line))
            lines[index] = replace(line, "$(found[1]) = " => "$(found[1])::$(types[found[2]]) = "; count = 1)
        end
        union!(seen, (name.match for name in eachmatch(r"v\d_\w+", line)))
    end
    return join(lines, '\n')
end

write_parameters(callee) = callee.parameters == "" ? "" : " where $(callee.parameters)"

"""
The text of the arguments and the keywords of a function, with a new default value for each one that has one. It adds each argument and each
keyword to the variables, because a later default value and the body can use them.
"""
function make_arguments_text(generator, callee, variables)
    arguments, keyword_texts, defaults, open_defaults = String[], String[], String[], String[]
    # The compiler knows an earlier argument or keyword with the type of its default value, so it refuses `steps[1]` in a default value when `steps::Tuple = ()`.
    # It also refuses a default value of an open type before a default value that names its argument and reads a field, so such a later value gets another text without these arguments.
    function make_default_value(type)
        known = filter(((name, type),) -> !(name in defaults && is_open_tuple(type)), variables)
        value = make_value(generator, known, type, 2)
        names_open = any(name -> occursin(Regex("\\b$name\\b"), value), open_defaults)
        names_open && occursin(r"\.x\d|\bget(field|property)\(", value) || return value
        return make_value(generator, filter(((name, _),) -> !(name in open_defaults), known), type, 2)
    end
    is_open_default(text) = occursin(r"\bas_\w+\(| \? |&&|\|\|", text)
    make_default(type) = " = $(open_placed_value(generator, type, make_default_value))"
    for (place, type) in enumerate(callee.argument_types)
        has_default = place > length(callee.argument_types) - callee.default_count
        # The call without the argument selects its method with an open value in the run, so it can reach each method of the name.
        default = !has_default ? "" : is_open_name(generator, callee.name) ? make_default(type) : " = $(make_default_value(type))"
        push!(arguments, "$(write_typed_name(generator, "a$place", type))$default")
        variables["a$place"] = type
        has_default && push!(defaults, "a$place")
        is_open_default(default) && push!(open_defaults, "a$place")
    end
    for keyword in callee.keywords
        default = keyword.has_default ? make_default(keyword.type) : ""
        push!(keyword_texts, "$(keyword.name)::$(keyword.type)$default")
        variables[keyword.name] = keyword.type
        keyword.has_default && push!(defaults, keyword.name)
        is_open_default(default) && push!(open_defaults, keyword.name)
    end
    return join(arguments, ", ") * (isempty(callee.keywords) ? "" : "; " * join(keyword_texts, ", "))
end

"""
A new text of a function of the program, with the same arguments, keywords and result type, so it has the same methods. Its default values are new.
It calls only the functions before it with other names, so no call reaches it again, also when the call selects its method when it runs.
"""
function make_new_text(generator, index)
    callee = generator.functions[index]
    functions = filter(other -> other.name != callee.name, generator.functions[1:index-1])
    planned = [(other.name, types) for other in generator.functions[index:end] if is_comparison_name(other.name) for types in list_method_types(other)]
    closed_names = [generator.closed_names; [other.name for other in generator.functions[index:end]]]
    before = LanguageGenerator(generator.random, generator.structs, generator.constants, functions, generator.types, 3, generator.count, true, generator.abstracts,
                               generator.language_types, planned, generator.parameter_structs, generator.passed_types, generator.exact_calls, false, generator.open_random, generator.open_share, closed_names)
    variables = Dict{String,String}()
    type_count = length(generator.types)
    text = make_arguments_text(before, callee, variables)
    append!(generator.types, list_body_types(generator, callee))
    body, _ = make_statements(before, variables, callee.result_type, 1, true, false)
    body = write_variable_types(body, Dict(make_tag(type) => type for type in generator.types))
    resize!(generator.types, type_count)
    generator.count = before.count
    return "function $(write_own_head(callee.name, text))$(callee.result_type == "" ? "" : "::$(callee.result_type)")$(write_parameters(callee))\n$(body)end\n"
end

"The texts of new bodies of some functions of the program, and sometimes one or two lines `precompile`."
function make_new_texts(generator, count)
    indexes = unique([rand(generator.random, eachindex(generator.functions)) for _ in 1:count])
    texts = [make_new_text(generator, index) for index in indexes]
    # The random numbers for the lines come from the texts, so the new bodies are the same with the lines and without them.
    line_random = MersenneTwister(hash(join(texts)) % UInt32)
    lines = rand(line_random) < 0.4 ? make_precompile_lines(line_random, generator) : String[]
    return [texts; lines[1:min(end, 2)]]
end

"A function that calls another one and describes its result, and also its arguments, because the call can change them. With `takes_faults`, it also describes an exception."
function make_run(generator, name, takes_faults = false)
    callee = choose_exact_callee(generator, Dict(), choose(generator, generator.functions))
    callee === nothing && return make_run(generator, name, takes_faults)
    foreach(type -> add_type!(generator, type), [callee.argument_types; filter(!=(""), [callee.result_type]); [keyword.type for keyword in callee.keywords]])
    lines, parts, variables = String[], String[], Dict{String,String}("text" => "String")
    generator.call_count = 3
    count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
    for (place, type) in enumerate(callee.argument_types[1:count])
        push!(lines, "b$place = $(make_variable_value(generator, variables, type, 3))")
        variables["b$place"] = type
        push!(parts, write_description(type, "b$place", 4))
    end
    # The keywords are variables of the same names, which `; k1` gives.
    keywords = [keyword for keyword in callee.keywords if !keyword.has_default || has_chance(generator, 0.5)]
    for keyword in keywords
        push!(lines, "$(keyword.name) = $(make_variable_value(generator, variables, keyword.type, 3))")
        variables[keyword.name] = keyword.type
        push!(parts, write_description(keyword.type, keyword.name, 4))
    end
    given = isempty(keywords) ? "" : "; " * join((keyword.name for keyword in keywords), ", ")
    values = ["b$place" for place in 1:count]
    call = has_general_call(generator, callee, values) ? write_general_call(generator, callee, values, given) : write_call(callee.name, values, given)
    push!(lines, callee.result_type == "" ? call : "result = $(write_default_call(generator, callee, count, call))")
    callee.result_type == "" || pushfirst!(parts, write_description(callee.result_type, "result", 4))
    body = "    $(join(lines, "\n    "))\n    return join_texts([$(join([parts; "text"], ", "))], \"; \")\n"
    return "function $name(text::String)\n$(takes_faults ? "    try\n$body$FAULT_DESCRIPTION" : body)end\n"
end

"A function that gives a text for a value of a type. The depth ends the way through a struct that holds itself."
function make_description(generator, type)
    start = "function $(write_description(type, "value::$type", "depth::Int"))::String\n"
    body = if type == "String"
        "return combine_texts([\"<\", value, \">\"])\n"
    elseif type == "Bool"
        "if value\nreturn \"yes\"\nend\nreturn \"no\"\n"
    elseif type == "UInt64"
        "return combine_texts([make_number_text(Int(value >>> 1)), \":\", make_number_text(Int(value & UInt64(1)))])\n"
    elseif type in NUMBER_TYPES || type in ADDRESS_TYPES
        "return make_number_text(Int(value))\n"
    elseif type == "Char"
        # A character whose bytes are no UTF-8 has no code point, so its description ends the run, as in Julia.
        "return make_number_text(Int(value))\n"
    elseif type == "Symbol"
        # The language has no text of a symbol before step 4, so a symbol is its place in a list, or "other".
        """
        symbols = [:a, :b, :ab, :ba, :size, :push!, :x1, Symbol(""), Symbol("0"), Symbol("1"), Symbol("aa")]
        for index in 1:length(symbols)
            if value === symbols[index]
                return make_number_text(index)
            end
        end
        return "other"
        """
    elseif type in FLOAT_TYPES
        # The bits of a `NaN` that an operation makes are not the same in each compiler, so each `NaN` has one text (decision 9).
        "if value != value\nreturn \"NaN\"\nend\nreturn describe(reinterpret($(type == "Float64" ? "UInt64" : "UInt32"), value), depth)\n"
    elseif is_array(type)
        """
        if depth == 0
            return "..."
        end
        texts = String[]
        for element in value
            push!(texts, $(write_description(get_element(type), "element", "depth - 1")))
        end
        return combine_texts(["[", join_texts(texts, " "), "]"])
        """
    else
        fields, name = is_tuple(type) ? (get_parts(type), "") : (find_struct_of(generator, type).field_types, type)
        get_field(place) = is_tuple(type) ? write_part("value", type, place) : "value.x$place"
        # Some parts of a struct have a description that finds the field by its name.
        empty_places = is_tuple(type) ? Int[] : list_empty_places(generator, find_struct_of(generator, type))
        describe_part(place, field) = place in empty_places ? "describe_empty_x$place(value, depth - 1)" :
                                      !is_tuple(type) && has_chance(generator, 0.3) ? "describe_x$place(value, depth - 1)" : write_description(field, get_field(place), "depth - 1")
        parts = [describe_part(place, field) for (place, field) in enumerate(fields)]
        # The description of each third struct finds its fields itself, and the one of another struct asks for its first field.
        finds_names = !is_tuple(type) && !isempty(fields) && mod(sum(codeunits(name)) + length(fields), 3) == 0
        finds_names || is_tuple(type) || isempty(fields) || !is_exact(first(fields)) || is_tuple(first(fields)) ||
            push!(parts, "string(hasfield($name, :x1), fieldtype($name, :x1) === $(first(fields)), fieldcount($name))")
        for place in (finds_names ? Int[] : empty_places)
            start = "function describe_empty_x$place(value::$type, depth::Int)::String\nif isdefined(value, :x$place)\n" *
                    "return $(write_description(fields[place], "value.x$place", "depth"))\nend\nreturn \"#undef\"\nend\n" * start
        end
        isempty(fields) ? "return \"$name()\"\n" :
            finds_names ? "if depth == 0\nreturn \"...\"\nend\nreturn combine_texts([\"$name(\", describe_fields(value, depth - 1), \")\"])\n" :
            "if depth == 0\nreturn \"...\"\nend\nreturn combine_texts([\"$name(\", join_texts([$(join(parts, ", "))], \", \"), \")\"])\n"
    end
    return start * body * "end\n"
end

"""
The text of some statements, and whether a path reaches their end. `variables` holds the variables with a value, and then those at
the end of the block.
"""
function make_statements(generator, variables, result_type, depth, must_return, is_in_loop)
    indent = "    "^depth
    lines = String[]
    for _ in 1:choose(generator, 0:(depth == 1 ? 6 : 3))
        kind = choose(generator, 1:20)
        if kind <= 4 && depth < 4
            text, continues = make_if(generator, variables, result_type, depth, is_in_loop)
            push!(lines, text)
            continues || return join(lines), false
        elseif kind <= 7 && depth < 4
            push!(lines, make_loop(generator, variables, result_type, depth))
        elseif kind == 8 && is_in_loop
            push!(lines, "$indent$(choose(generator, ("break", "continue")))\n")
            return join(lines), false
        elseif kind <= 12
            change = make_change(generator, variables)
            change == "" || push!(lines, "$indent$change\n")
        elseif kind == 13 && generator.call_count > 0 && !isempty(generator.functions)
            # An operator and brackets give a value, so they are no statement of their own. `make_change` has the other ones.
            callee = choose_exact_callee(generator, variables, choose(generator, generator.functions))
            callee === nothing || is_operator_name(callee.name) || callee.name in ("getindex", "setindex!") || push!(lines, "$indent$(make_call(generator, variables, callee, 2; is_statement = true))\n")
        elseif kind == 14 && has_chance(generator, 0.1)
            push!(lines, "$(indent)error($(make_value(generator, variables, "String", 1)))\n")
            return join(lines), false
        elseif kind == 15 && !isempty(list_exact_variables(variables)) && has_chance(generator, 0.4)
            push!(lines, make_dead_test(generator, variables, depth))
        elseif kind == 15 && !isempty(list_open_variables(variables))
            push!(lines, make_type_test(generator, variables, depth))
        elseif kind == 16 && generator.call_count > 0 && any(method -> startswith(method.name, 'h'), generator.functions)
            method = choose(generator, filter(method -> startswith(method.name, 'h'), generator.functions))
            push!(lines, "$indent$(make_selecting_call(generator, variables, method, 2))\n")
        elseif kind == 17 && any(type -> is_tuple(type) || is_open_tuple(type), generator.types)
            push!(lines, make_taken_apart!(generator, variables, depth))
        elseif kind == 18 && has_chance(generator, 0.5)
            push!(lines, "$indent$(make_print(generator, variables))\n")
        else
            # The name of a variable tells its type, so it has one type on each path.
            type = choose(generator, generator.types)
            tag = make_tag(type)
            names = sort!([name for (name, other) in variables if other == type && !startswith(name, 'i')])
            name = !isempty(names) && has_chance(generator, 0.4) ? choose(generator, names) : "v$(choose(generator, 1:2))_$tag"
            get(variables, name, type) == type || continue           # a loop has a variable with this name and another type
            push!(lines, "$indent$name = $(make_variable_value(generator, variables, type, 3))\n")
            variables[name] = type
        end
    end
    must_return || return join(lines), true
    # A guard before the last `return` of a function, which then reads the variable as a value of the type of the guard.
    if depth == 1 && !isempty(list_open_variables(variables)) && has_chance(generator, 0.3)
        name = choose(generator, list_open_variables(variables))
        test, narrow = make_type_condition(generator, name, variables[name])
        if narrow != ""
            push!(lines, "$indent$test || return$(result_type == "" ? "" : " " * make_returned_value(generator, variables, result_type, 2))\n")
            variables = merge(variables, Dict(name => narrow))
        end
    end
    push!(lines, result_type == "" ? (depth > 1 || has_chance(generator, 0.5) ? "$(indent)return\n" : "") : "$(indent)return $(make_returned_value(generator, variables, result_type, 3))\n")
    return join(lines), false
end

"A value for a `return`, which changes a number only into a written result type."
make_returned_value(generator, variables, type, depth) =
    generator.converts_result ? make_placed_value(generator, variables, type, depth) : make_value(generator, variables, type, depth)

function make_if(generator, variables, result_type, depth, is_in_loop)
    indent = "    "^depth
    lines, ends = String[], Dict{String,String}[]
    branch_count = choose(generator, 1:3)
    for index in 1:branch_count
        # The condition of an `elseif` runs only when the ones before it are false, and no condition gives a variable a value.
        push!(lines, "$indent$(index == 1 ? "if" : "elseif") $(open_value(generator, make_value(generator, variables, "Bool", 3)))\n")
        branch_variables = copy(variables)
        text, continues = make_statements(generator, branch_variables, result_type, depth + 1, has_chance(generator, 0.2), is_in_loop)
        push!(lines, text)
        continues && push!(ends, branch_variables)
    end
    if has_chance(generator, 0.5)
        branch_variables = copy(variables)
        text, continues = make_statements(generator, branch_variables, result_type, depth + 1, has_chance(generator, 0.2), is_in_loop)
        push!(lines, "$(indent)else\n", text)
        continues && push!(ends, branch_variables)
    else
        push!(ends, copy(variables))
    end
    push!(lines, "$(indent)end\n")
    isempty(ends) && return join(lines), false
    merge!(variables, Dict(name => type for (name, type) in first(ends) if all(other -> haskey(other, name), ends)))
    return join(lines), true
end

"""
A value that is taken apart into variables, elements and fields: `v1_Int0, a1[1] = value`, or with the values in the text. A place that has no
variable and no object of its type gets the name `_`.
"""
function make_taken_apart!(generator, variables, depth)
    types = filter(type -> is_open_tuple(type) || is_tuple(type) && !isempty(get_parts(type)), generator.types)
    isempty(types) && return ""
    type = choose(generator, types)
    # A tuple of each length can have too few parts, and the run then throws a `BoundsError`.
    parts = is_open_tuple(type) ? [get_open_part(type, place) for place in 1:2] : get_parts(type)
    parts = parts[1:choose(generator, 1:length(parts))]
    if !is_open_tuple(type) && has_chance(generator, 0.5)
        values = [make_variable_value(generator, variables, part, 2) for part in parts]
        value = is_named_tuple(type) ? write_named_parts(get_part_names(type)[1:length(parts)], values) : write_tuple(values)
    else
        value = make_variable_value(generator, variables, type, 3)
    end
    before = copy(variables)
    targets = map(parts) do part
        arrays = sort!([name for (name, other) in before if other == "Vector{$part}"])
        fields = sort!(["$name.x$place" for (name, other) in before for owner in (find_struct_of(generator, other),) if owner !== nothing && owner.is_mutable
                        for (place, field_type) in enumerate(owner.field_types) if field_type == part])
        !isempty(arrays) && has_chance(generator, 0.4) && return (array = choose(generator, arrays); "$array[$(make_index(generator, before, array, 1))]")
        !isempty(fields) && has_chance(generator, 0.5) && return choose(generator, fields)
        name = "v$(choose(generator, 1:2))_$(make_tag(part))"
        (get(variables, name, part) != part || has_chance(generator, 0.1)) && return "_"
        variables[name] = part
        return name
    end
    return "$("    "^depth)$(length(targets) == 1 ? "($(only(targets)),)" : join(targets, ", ")) = $value\n"
end

"A loop with at most 6 passes. The variables that get their first value in it have no value after it."
function make_loop(generator, variables, result_type, depth)
    indent = "    "^depth
    generator.count += 1
    counter = "i$(generator.count)_count"
    loop_variables = copy(variables)
    kind = choose(generator, 1:4)
    if kind == 1
        head = "while $(open_value(generator, make_value(generator, variables, "Bool", 2)))"
    elseif kind == 2
        head = "while true"
    else
        name = has_chance(generator, 0.2) && !all(has_parameter, values(variables)) ? choose(generator, sort!([name for (name, type) in variables if !has_parameter(type)])) : "i$(generator.count)"
        if kind == 3
            type = "Int"
            step = has_chance(generator, 0.4) ? "$(choose(generator, (2, 3, -1, -2, 1, make_value(generator, variables, "Int", 1)))):" : ""
            head = join_loop!(generator, loop_variables, name, "$(choose(generator, (1, 1, 1, 0, -3, 7))):$step$(choose(generator, (3, 5, make_value(generator, variables, "Int", 1))))", () -> nothing)
        elseif has_chance(generator, 0.2)
            type = "Char"
            head = join_loop!(generator, loop_variables, name, make_value(generator, variables, "String", 2), () -> nothing)
        else
            array_type = choose(generator, filter(type -> is_array(type) || is_open_tuple(type) && find_only_part(type) !== nothing, generator.types))
            type = is_open_tuple(array_type) ? find_only_part(array_type) : get_element(array_type)
            names = is_tuple(type) && has_chance(generator, 0.7) ? ["i$(generator.count)_$place" for place in eachindex(get_parts(type))] : String[]
            source = is_open_tuple(array_type) ? make_variable_value(generator, variables, array_type, 2) : pass_through_struct!(generator, make_value(generator, variables, array_type, 2), type)
            make_other() = is_open_tuple(array_type) ? nothing : (make_value(generator, variables, array_type, 1), type)
            head = isempty(names) ? join_loop!(generator, loop_variables, name, source, make_other) : "for $(write_tuple(names)) in $source"
            if !isempty(names)
                merge!(loop_variables, Dict(zip(names, get_parts(type))))
                name = ""
            end
        end
        name == "" || (loop_variables[name] = type)
    end
    body, continues = make_statements(generator, loop_variables, result_type, depth + 1, false, true)
    count = "$indent    $counter = $counter + 1\n$indent    if $counter > 6\n$indent        break\n$indent    end\n"
    return "$indent$counter = 0\n$indent$head\n$count$body$(indent)end\n"
end

"A number that the text of the values of a loop gives. It chooses the form of the loop, so a program is the same in all other parts."
choose_by_text(text, count) = rem(foldl((code, byte) -> rem(31code + byte, 1000003), codeunits(text); init = 0), count)

"The call of a type with some values, or in a fifth of the calls the same call in a function that gets the type. The text of the call chooses, so a program is the same in all other parts."
function write_type_call(type, values)
    call = "$type($(join(values, ", ")))"
    return choose_by_text(call, 5) == 0 ? "(make_with_type($(join([type; values], ", ")))::$type)" : call
end

"""
The head of a loop over some values, or in half of the loops one with `enumerate` or `zip`, which has a second variable. `make_other` gives another array with the type of its elements
for a `zip`, or `nothing`.
"""
function join_loop!(generator, loop_variables, name, source, make_other)
    form = choose_by_text(source, 4)
    second = "i$(generator.count)_second"
    if form == 1
        loop_variables[second] = "Int"
        return "for ($second, $name) in enumerate($source)"
    end
    other = form == 3 ? make_other() : nothing
    other === nothing && return "for $name in $source"
    is_open_list = has_open_chance(generator)
    loop_variables[second] = is_open_list ? "Any" : last(other)
    return "for ($name, $second) in zip($source, $(is_open_list ? "as_Any0($(first(other)))" : first(other)))"
end

"""
The array of a loop, or in a third of the loops a struct with the array whose `iterate` gives the same elements. The text of the array chooses, so a program is the same in all
other parts.
"""
function pass_through_struct!(generator, array, type)
    is_new = !(type in generator.passed_types)
    is_chosen = choose_by_text(array, 3) == 0
    (!is_chosen || has_parameter(type) || is_new && !generator.can_add_structs) && return array
    is_new && push!(generator.passed_types, type)
    return "I$(make_tag(type))($array)"
end

"""
The struct with an array of a type that a loop goes through, and its methods of `iterate`: with the index as the state, with the state of the language, or with the elements that are
left as the state.
"""
function make_passed_struct(type)
    name = "I$(make_tag(type))"
    kind = rem(length(type), 3)
    methods = kind == 0 ? """
        function Base.iterate(items::$name, state::Int = 1)
            if state > length(items.items)
                return nothing
            end
            return (items.items[state], state + 1)
        end
        """ : kind == 1 ? """
        function Base.iterate(items::$name)
            return iterate(items.items)
        end
        function Base.iterate(items::$name, state)
            return iterate(items.items, state)
        end
        """ : """
        function Base.iterate(items::$name)
            return iterate(items, $name(copy(items.items)))
        end
        function Base.iterate(items::$name, state::$name)
            if length(state.items) == 0
                return nothing
            end
            return (popfirst!(state.items), state)
        end
        """
    return "struct $name\n    items::Vector{$type}\nend\n$methods"
end

"""
The uses of a field by its name in a variable of an open type, such as `v1.x2`, each with the type of the field. Each value that the variable can hold is a struct
that has the field with this type or with a type whose values this type has, so also a variable that a test narrowed has it. For a write, each of these structs can
change, and their fields have one type.
"""
function list_open_fields(generator, variables; is_write = false)
    uses = Tuple{String,String}[]
    for (name, type) in variables
        is_abstract(type) || is_union(type) || continue
        owners = [find_struct_of(generator, member) for member in list_types_below(generator, type)]
        (isempty(owners) || any(isnothing, owners) || is_write && !all(owner -> owner.is_mutable, owners)) && continue
        for place in 1:minimum(owner -> length(owner.field_types), owners)
            field_types = unique(is_abstract(type) ? find_general_type(generator, owner, place) : owner.field_types[place] for owner in owners)
            ("" in field_types || is_write && is_abstract(type) && any(owner -> find_general_type(generator, owner, place) != owner.field_types[place], owners)) && continue
            is_write && length(field_types) > 1 && continue
            foreach(type -> all(other -> has_values_of(type, other), field_types) && push!(uses, ("$name.x$place", type)), field_types)
        end
    end
    return sort!(uses)
end

"A statement that changes an array or a struct, or an empty text when no variable holds one."
function make_change(generator, variables)
    own_methods = [(name, callee) for callee in generator.functions if callee.name == "setindex!" for (name, type) in variables if type == first(callee.argument_types)]
    if generator.call_count > 0 && !isempty(own_methods) && has_chance(generator, 0.5)
        name, callee = choose(generator, sort!(own_methods; by = first))
        generator.call_count -= 1
        count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
        return write_call(callee.name, [name; [make_value(generator, variables, type, 2) for type in callee.argument_types[2:count]]])
    end
    places = sort!([(name, type) for (name, type) in variables if is_array(type) || (other = find_struct_of(generator, type)) !== nothing && other.is_mutable && !isempty(other.field_types)])
    append!(places, list_open_fields(generator, variables; is_write = true))
    isempty(places) && return ""
    name, type = choose(generator, places)
    contains(name, '.') && return write_field_change(generator, name, make_value(generator, variables, type, 2))
    if !is_array(type)
        field_types = find_struct_of(generator, type).field_types
        place = choose(generator, eachindex(field_types))
        # A number changes into the type of the field only in an assignment.
        field_types[place] in REAL_TYPES && return "$name.x$place = $(make_placed_value(generator, variables, field_types[place], 2))"
        return write_field_change(generator, "$name.x$place", make_placed_value(generator, variables, field_types[place], 2))
    end
    kind = choose(generator, 1:6)
    open_array(action) = is_open_name(generator, action) ? open_value(generator, name) : name
    if kind <= 3
        return "push!($(open_array("push!")), $(make_placed_value(generator, variables, get_element(type), 2)))"
    elseif kind == 4
        action = choose(generator, ("pop!", "popfirst!"))
        return "if length($name) > 0\n$action($(open_array(action)))\nend"
    end
    index = make_index(generator, variables, name, 1)
    return "$(open_array("setindex!"))[$index] = $(make_placed_value(generator, variables, get_element(type), 2))"
end

"""
An index of a tuple, as for an array. A written number or a constant outside of a tuple is an error of the compiler, so such an index stands in `Int(...)`. The
index of a tuple with names is an `Int`.
"""
function make_tuple_index(generator, variables, tuple, depth)
    index = make_index(generator, variables, tuple, depth)
    return is_named_tuple(variables[tuple]) || occursin(r"^[-()\dC]+$", index) ? "Int($index)" : index
end

"An index that most often is in the array or in the text."
function make_index(generator, variables, array, depth)
    has_chance(generator, 0.1) && return make_value(generator, variables, "Int", depth)
    last = has_chance(generator, 0.5) ? "end" : "length($array)"
    has_chance(generator, 0.3) && return last
    has_chance(generator, 0.1) && return make_value(generator, variables, choose(generator, NUMBER_TYPES), depth)
    return "rem(($(make_value(generator, variables, "Int", depth))) & 65535, $last) + 1"
end

"""
Whether a call gets a value of an open type, so that the program selects the method when it runs and runs its general code. The function has a method with type parameters, where
the name of a type in braces, such as `P1{Int}`, has the parts of the call.
"""
function has_general_call(generator, callee, values)
    methods = filter(other -> first(split(other.name, '{')) == first(split(callee.name, '{')), generator.functions)
    can_select = any(other -> other.parameters != "", methods)
    has_known_result = is_exact(callee.result_type) && !is_tuple(callee.result_type) || callee.result_type in ("", "Any")
    return can_select && has_known_result && !isempty(values) && has_open_chance(generator)
end

"The text of such a call: one value or more has an open type, and the run tests the type of the result."
function write_general_call(generator, callee, values, given; is_statement = false)
    open_place = rand(generator.open_random, 1:length(values))
    call = write_call(callee.name, [place == open_place ? "as_Any0($value)" : open_value(generator, value) for (place, value) in enumerate(values)], given)
    return is_statement || callee.result_type in ("", "Any") ? call : "($call::$(callee.result_type))"
end

"""
The text of a call with the first `count` arguments as a value. A default value of an open type selects the method in the run, so the compiler knows no type of a result with a type parameter, and the
type stands behind such a call.
"""
function write_default_call(generator, callee, count, call)
    has_open_result = count < length(callee.argument_types) && any(other -> other.name == callee.name && has_parameter(other.result_type), generator.functions)
    return has_open_result ? "($call::$(callee.result_type))" : call
end

"""
A call that gives the arguments without a default value and some of the others, each keyword without a default value and some of the others,
in a random order. The keywords come after a `;` or after a `,`.
"""
function make_call(generator, variables, callee, depth; is_statement = false)
    startswith(callee.name, 'h') && return make_selecting_call(generator, variables, callee, depth)
    generator.call_count -= 1
    count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
    values = [make_value(generator, variables, argument, depth - 1) for argument in callee.argument_types[1:count]]
    # The program finds the method of a struct in a place of the type `Any` when it runs.
    if callee.name == "::" && callee.result_type != "" && is_exact(callee.result_type) && !is_tuple(callee.result_type) && has_chance(generator, 0.4)
        call = write_call("::", ["as_$(make_tag("Any"))($(first(values)))"; values[2:end]])
        return is_statement ? call : "($call::$(callee.result_type))"
    end
    given = make_given_keywords(generator, variables, callee, depth)
    if has_general_call(generator, callee, values)
        return write_general_call(generator, callee, values, isempty(given) ? "" : "; $given"; is_statement)
    end
    if isempty(given) && (is_operator_name(callee.name) || any(==(callee.name) ∘ first, OWN_FUNCTIONS)) && callee.result_type != ""
        # A statement can be a call and no value, so it has no test of the type of its result.
        return write_open((values...) -> write_call(callee.name, values), generator, callee.name, is_statement ? "Any" : callee.result_type, values...; is_statement)
    end
    separator = isempty(given) ? "" : has_chance(generator, 0.7) ? "; " : isempty(values) ? "" : ", "
    call = isempty(given) ? write_call(callee.name, values) : "$(callee.name)($(join(values, ", "))$separator$given)"
    return is_statement ? call : write_default_call(generator, callee, count, call)
end

function make_literal(generator, type)
    type == "Bool" && return string(choose(generator, (true, false)))
    type == "String" && return repr(choose(generator, ("", "a", "ab", "b", "héllo \$ \"", "line\n\t\\")))
    type == "Float64" && return choose(generator, ("0.0", "-0.0", "1.5", "-2.25", "0.1", "1.0e10", "3.0e-5", "1.7976931348623157e308", "5.0e-324", "1e3", ".5"))
    type == "Float32" && return choose(generator, ("0.0f0", "-0.0f0", "1.5f0", "-2.25f0", "0.1f0", "1.0f10", "3.0f-5", "3.4028235f38", "1.0f-45"))
    type == "Char" && return repr(choose(generator, ('a', 'b', 'z', '\n', '\t', '\\', '\'', '"', '$', 'é', '€', '😀')))
    type == "Symbol" && return repr(choose(generator, (:a, :b, :ab, :size, :push!, :x1, :other)))
    return string(choose(generator, (0, 1, 2, 3, 5, 100, -1, -7, 255, typemax(Int), typemin(Int) + 1, rand(generator.random, Int))))
end

"""
A value for a variable. A variable of a type with values of other types gets it through the function of the type, because a variable has the type of
all its values.
"""
make_variable_value(generator, variables, type, depth) =
    is_exact(type) ? make_value(generator, variables, type, depth) : "as_$(make_tag(type))($(make_value(generator, variables, type, depth)))"

"A call of `string` with a whole number and one or two of its keywords, in each order."
function write_digits(generator, part)
    keywords = ["base = $(choose(generator, (2, 8, 10, 16, 36, 62)))", "pad = $(choose(generator, (1, 8, "($(part("Int")) & 15)")))"]
    return "string($(part(choose(generator, NUMBER_TYPES))); $(join(shuffle(generator.random, keywords)[1:choose(generator, 1:2)], ", ")))"
end

"A value of a type whose values have a text in the language."
function make_text_value(generator, make_value_part)
    type = choose(generator, [NUMBER_TYPES; "Int"; "String"; "String"; "Bool"; "Char"; "Symbol"; FLOAT_TYPES; "Nothing"])
    return type == "Nothing" ? "nothing" : make_value_part(type)
end

"A text with one to three values in it, some of them in `\"\"\"…\"\"\"`. A name of a variable stands with and without parentheses, also before a letter."
function make_joined_text(generator, make_value_part)
    text = choose(generator, ("", "a", "é ", "\\\$"))
    for _ in 1:choose(generator, 1:3)
        value = make_text_value(generator, make_value_part)
        is_name = occursin(r"^[a-zA-Z_]\w*$", value) && has_chance(generator, 0.5)
        text *= is_name ? "\$" * value * choose(generator, ("", " ", ".x", "[1]", "(", "-")) : "\$($value)" * choose(generator, ("", " ", "b", "1", "!", "é", "\\n"))
    end
    # The length decides, so the other choices of the generator stay the same.
    return ncodeunits(text) % 3 == 0 ? "\"\"\"\n    $text\n      \"\"\"" : "\"$text\""
end

"A text for `parse` and `tryparse`. Most often, it has a number of the type."
function make_number_source(generator, type, make_value_part)
    has_chance(generator, 0.03) && return make_value_part("String")
    has_chance(generator, 0.03) && return "string($(make_value_part(choose(generator, [NUMBER_TYPES; FLOAT_TYPES]))))"
    has_chance(generator, 0.7) && return "string($(make_value_part(type)))"
    return repr(choose(generator, type in FLOAT_TYPES ? ("1.5", " -.5e2\n", "0x1p3", "Inf", "1e999", "1f0") : ("7", " +0012\n", "0x1f", "0b101", "127", "128", "1_0")))
end

"A call of `print` or `println` with zero to three values."
function make_print(generator, variables)
    make_value_part(type) = make_value(generator, variables, type, 2)
    values = join((make_text_value(generator, make_value_part) for _ in 1:choose(generator, 0:3)), ", ")
    return "$(choose(generator, ("print", "println")))($values)"
end

"The smallest values of a type, for the end of the depth."
function make_smallest_value(generator, variables, type)
    is_open(type) && return make_smallest_open_value(generator, variables, type)
    is_parameter(type) && return make_parameter_value(generator, variables, type)
    type in ("Int", "Bool", "String", "Float64", "Float32", "Char", "Symbol") && return make_literal(generator, type)
    type in NUMBER_TYPES && return "$type($(choose(generator, type == "Int8" ? (0, 1, 2, 7, 100, 127) : (0, 1, 2, 7, 127, 200))))"
    is_array(type) && return "$(get_element(type))[]"
    is_tuple(type) && return write_typed_tuple(type, [make_smallest_value(generator, variables, part) for part in get_parts(type)])
    type in ADDRESS_TYPES && return type == "Ptr{Nothing}" ? "C_NULL" : "$type(C_NULL)"
    (; field_types, filled_count) = find_struct_of(generator, type)
    filled_count >= 0 && has_chance(generator, 0.5) && (field_types = field_types[1:filled_count])
    return "$type($(join((make_smallest_value(generator, variables, field) for field in field_types), ", ")))"
end

"""
A list from a rule, such as `T[f(x) for x in items if test]`, sometimes with a second loop. Without the type before the `[`, each loop has a pass and there is no `if`, because Julia gives an
empty list the type that its compiler finds for the element. A loop gets a copy of an array: Julia counts the elements before the first pass, and the rule can change an array of the program.
"""
function make_list_rule(generator, variables, type, depth)
    element = get_element(type)
    is_written = !is_exact(element) || has_chance(generator, 0.6)
    rule_variables = copy(variables)
    loops = ""
    for _ in 1:choose(generator, (1, 1, 1, 2))
        generator.count += 1
        shadowed = sort!([name for (name, other) in variables if !has_parameter(other)])
        name = !isempty(shadowed) && has_chance(generator, 0.2) ? choose(generator, shadowed) : "i$(generator.count)"
        loops *= " $(make_rule_loop!(generator, rule_variables, name, is_written, depth))"
        is_written && has_chance(generator, 0.4) && (loops *= " if $(open_value(generator, make_value(generator, rule_variables, "Bool", depth)))")
    end
    return is_written ? "$element[$(make_placed_value(generator, rule_variables, element, depth))$loops]" : "[$(make_value(generator, rule_variables, element, depth))$loops]"
end

"The head of one loop of a list from a rule, whose variable it adds. The first values see the variables around it."
function make_rule_loop!(generator, rule_variables, name, can_be_empty, depth)
    kind = choose(generator, 1:4)
    if kind == 1
        last = can_be_empty ? "($(make_value(generator, rule_variables, "Int", depth)) & 3)" : string(choose(generator, 1:3))
        rule_variables[name] = "Int"
        return "for $name in 1:$last"
    elseif kind == 2
        text = "string($(can_be_empty ? "" : "\"a\", ")$(make_value(generator, rule_variables, "Char", depth)))"
        rule_variables[name] = "Char"
        return "for $name in $text"
    end
    arrays = filter(type -> is_array(type) && !has_parameter(type) && is_exact(get_element(type)), generator.types)
    isempty(arrays) && push!(arrays, "Vector{Int}")
    array_type = choose(generator, arrays)
    type = get_element(array_type)
    source = can_be_empty ? "copy($(make_value(generator, rule_variables, array_type, depth)))" : "[$(join((make_value(generator, rule_variables, type, depth) for _ in 1:choose(generator, 1:3)), ", "))]"
    if is_tuple(type) && has_chance(generator, 0.7) && !isempty(get_parts(type))
        names = ["$(name)_$place" for place in eachindex(get_parts(type))]
        merge!(rule_variables, Dict(zip(names, get_parts(type))))
        return "for $(write_tuple(names)) in $source"
    end
    rule_variables[name] = type
    return "for $name in $source"
end

"""
A value for a field, an element or a written result, which change a number into their type. Sometimes it is a number of another type, and most often
this number fits. The value can have an open type.
"""
function make_placed_value(generator, variables, type, depth)
    value = make_placed_number(generator, variables, type, depth)
    return contains(type, "Tuple") ? value : open_value(generator, value)
end

function make_placed_number(generator, variables, type, depth)
    type in REAL_TYPES && has_chance(generator, 0.25) || return make_value(generator, variables, type, depth)
    from = choose(generator, filter(!=(type), REAL_TYPES))
    value = make_value(generator, variables, from, depth)
    type == "Bool" && return has_chance(generator, 0.9) ? choose(generator, ("0", "1", "UInt8(1)", "0.0", "-0.0", "1.0f0")) : value
    (type in FLOAT_TYPES || from == "Bool" || has_chance(generator, 0.05)) && return value
    from in FLOAT_TYPES && return "$from($(make_value(generator, variables, "UInt8", depth)) & 127)"
    return "($value & $(from == "Int" ? 127 : "$from(127)"))"
end

"A value of a type, as a text in the language."
function make_value(generator, variables, type, depth)
    choices = Function[]
    part(part_type) = make_value(generator, variables, part_type, depth - 1)
    placed(part_type) = make_placed_value(generator, variables, part_type, depth - 1)
    open(write, name, values...) = write_open(write, generator, name, type, values...)
    operate(left, operator, right) = open((left, right) -> "($left $operator $right)", operator, left, right)
    apply(name, values...) = open((values...) -> "$name($(join(values, ", ")))", name, values...)
    # The rest or the quotient, with the name of the function or with its sign.
    function divide(left, right)
        name, sign = choose(generator, (("div", "÷"), ("rem", "%")))
        return open(has_chance(generator, 0.5) ? (left, right) -> "$name($left, $right)" : (left, right) -> "($left $sign $right)", name, left, right)
    end
    # Two numbers whose sum has the type: one of them has the type itself.
    function write_mixed(operators)
        left, right = shuffle(generator.random, [part(type), part(choose(generator, SMALLER_TYPES[type]))])
        return operate(left, choose(generator, operators), right)
    end
    write_index(object, index) = open((object, index) -> "$object[$index]", "getindex", object, index)
    names = sort!([name for (name, other) in variables if other == type])
    isempty(names) || append!(choices, fill(() -> choose(generator, names), 3))
    constants = sort!([name for (name, other) in generator.constants if other == type])
    isempty(constants) || push!(choices, () -> choose(generator, constants))
    fields = sort!(["$name.x$place" for (name, other) in variables for owner in (find_struct_of(generator, other),) if owner !== nothing
                    for (place, field_type) in enumerate(owner.field_types) if field_type == type])
    append!(fields, (use for (use, field_type) in list_open_fields(generator, variables) if field_type == type))
    isempty(fields) || append!(choices, fill(() -> write_field_read(generator, choose(generator, fields), type), 2))
    taken = sort!([write_part(name, other, place) for (name, other) in variables if is_tuple(other) for (place, part_type) in enumerate(get_parts(other)) if part_type == type])
    isempty(taken) || append!(choices, fill(() -> choose(generator, taken), 2))
    tuples = sort!([name for (name, other) in variables if is_tuple(other) && !isempty(get_parts(other)) && all(==(type), get_parts(other))])
    isempty(tuples) || depth == 0 || push!(choices, () -> (tuple = choose(generator, tuples); write_index(tuple, make_tuple_index(generator, variables, tuple, depth - 1))))
    append!(choices, list_open_tuple_reads(generator, variables, type, write_index, depth))
    arrays = sort!([name for (name, other) in variables if other == "Vector{$type}"])
    isempty(arrays) || depth == 0 || append!(choices, fill(() -> (array = choose(generator, arrays); write_index(array, make_index(generator, variables, array, depth - 1))), 2))
    (depth == 0 || isempty(choices) && has_chance(generator, 0.1)) && return isempty(choices) ? make_smallest_value(generator, variables, type) : choose(generator, choices)()
    functions = filter(!isnothing, [choose_exact_callee(generator, variables, callee, type) for callee in generator.functions])
    generator.call_count > 0 && !isempty(functions) && append!(choices, fill(() -> make_call(generator, variables, choose(generator, functions), depth), 3))
    selecting = filter(other -> startswith(other.name, 'h') && other.result_type == type, generator.functions)
    generator.call_count > 0 && !isempty(selecting) &&
        append!(choices, fill(() -> make_selecting_call(generator, variables, choose(generator, selecting), depth), 2))
    if type in NUMBER_TYPES
        append!(choices, fill(() -> operate(part(type), choose(generator, ("+", "-", "*", "&", "|")), part(type)), 3))
        push!(choices, () -> apply("xor", part(type), part(type)),
              () -> operate(part(type), choose(generator, ("<<", ">>", ">>>")), string(choose(generator, (0, 1, 3, 8, 40, -2, part("Int"))))),
              () -> divide(part(type), type == "Int" ? string(choose(generator, (2, 3, 10, -1))) : "$type($(choose(generator, (2, 3, 10))))"),
              () -> make_conversion(generator, type, part), () -> apply("-", part(type)), () -> "parse($type, $(make_number_source(generator, type, part)))",
              () -> operate(part(type), "^", string(choose(generator, (0, 1, 2, 3, "($(part("Int")) & 7)", "($(part("UInt16")) & 7)")))),
              () -> operate(part(type), choose(generator, ("<<", ">>", ">>>")), part(choose(generator, NUMBER_TYPES))))
        isempty(SMALLER_TYPES[type]) || append!(choices, fill(() -> write_mixed(("+", "-", "*", "&", "|")), 2))
        # The rest and the quotient have the size of the larger type and the sign of the first one.
        others = filter(other -> sizeof(getglobal(Base, Symbol(other))) <= sizeof(getglobal(Base, Symbol(type))), NUMBER_TYPES)
        push!(choices, () -> (other = choose(generator, others); divide(part(type), "$other($(choose(generator, (2, 3, 10))))")))
        has_chance(generator, 0.05) && push!(choices, () -> divide(part(type), part(type)))
    elseif type in FLOAT_TYPES
        append!(choices, fill(() -> operate(part(type), choose(generator, ("+", "-", "*", "/")), part(type)), 3))
        # An exponent from -63 to 63, because Julia computes a power with another exponent with `log` and `exp`.
        push!(choices, () -> make_literal(generator, type), () -> choose(generator, type == "Float64" ? ("Inf", "NaN") : ("Inf32", "NaN32")),
              () -> make_conversion(generator, type, part), () -> apply("-", part(type)), () -> "parse($type, $(make_number_source(generator, type, part)))", () -> apply("round", part(type)),
              () -> "round($(part(type)); digits = $(choose(generator, (0, 1, 2, 3, 6, -1, -2, "($(part("Int")) & 31)"))))",
              () -> apply("sqrt", has_chance(generator, 0.9) ? (value = part(type); "$value * $value") : part(type)),
              () -> operate(part(type), "^", string(choose(generator, (0, 1, 2, 3, -1, -2, 5, -3, "rem($(part("Int")), 64)", "($(part("UInt8")) & 63)")))),
              () -> "reinterpret($type, $(part(type == "Float64" ? "UInt64" : "UInt32")))",
              () -> divide(shuffle(generator.random, [part(type), part(choose(generator, SMALLER_TYPES[type]))])...))
        append!(choices, fill(() -> write_mixed(("+", "-", "*", "/")), 3))
        type == "Float64" && push!(choices, () -> operate(part(choose(generator, NUMBER_TYPES)), "/", part(choose(generator, NUMBER_TYPES))),
                                   () -> apply("sqrt", part(choose(generator, ("UInt8", "UInt32", "Bool")))))
    elseif type == "Char"
        # The first character of a text can have bytes that are no UTF-8. A code point from 0 to 1,114,111 is a character.
        push!(choices, () -> make_literal(generator, type), () -> apply("Char", part("UInt8")), () -> write_index("combine_texts([$(part("String")), \"z\"])", "1"),
              () -> apply("Char", "$(part("Int")) & 1048575"), () -> operate(make_literal(generator, type), "+", string(choose(generator, (1, 5, "($(part("UInt8")) & 15)")))),
              () -> operate(part(type), "-", part("Bool")))
    elseif type == "Symbol"
        push!(choices, () -> make_literal(generator, type), () -> apply("Symbol", part("String")))
    elseif type in ADDRESS_TYPES
        # Each address is `C_NULL` with a number added, so its number is the same in each run.
        push!(choices, () -> "($(part(type)) $(choose(generator, ("+", "-"))) $(part(choose(generator, NUMBER_TYPES))))", () -> "$type($(part(choose(generator, ADDRESS_TYPES))))")
    end
    if type == "Int"
        array = choose(generator, filter(is_array, generator.types))
        tuple_types = filter(type -> is_tuple(type) || is_open_tuple(type), generator.types)
        isempty(tuple_types) || push!(choices, () -> "length($(part(choose(generator, tuple_types))))")
        push!(choices, () -> make_literal(generator, type), () -> apply("length", part(array)), () -> (text = part("String"); apply(isodd(length(text)) ? "ncodeunits" : "length", text)),
              () -> apply("Int", part("Char")), () -> "Int($(part(choose(generator, ADDRESS_TYPES))))", () -> operate(part("Char"), "-", part("Char")),
              () -> operate(part("Bool"), "+", part("Bool")))
    elseif type == "Bool"
        for _ in 1:3
            push!(choices, () -> operate(part("Bool"), choose(generator, ("&&", "||", "&", "|", "==", "!=")), part("Bool")), () -> open(value -> "!$value", "!", part("Bool")),
                  () -> (number = choose(generator, [NUMBER_TYPES; FLOAT_TYPES; "Char"]); operate(part(number), choose(generator, ("<", "<=", ">", ">=", "==", "!=")), part(number))),
                  () -> ((one, other) = shuffle(generator.random, REAL_TYPES); operate(part(one), choose(generator, ("<", "<=", ">", ">=", "==", "!=", "===", "!==")), part(other))))
        end
        add_comparisons!(choices, generator, part)
        push!(choices, () -> (number = choose(generator, [NUMBER_TYPES; FLOAT_TYPES]); "(tryparse($number, $(make_number_source(generator, number, part))) $(choose(generator, ("===", "!=="))) nothing)"),
              () -> operate(part("String"), choose(generator, ("==", "!=")), part("String")), () -> "is_before($(part("String")), $(part("String")))",
              () -> operate(part("Symbol"), choose(generator, ("==", "!=", "===", "!==")), part("Symbol")),
              () -> "($(part(choose(generator, ADDRESS_TYPES))) $(choose(generator, ("==", "!="))) $(part(choose(generator, ADDRESS_TYPES))))",
              () -> (address = choose(generator, ADDRESS_TYPES); "($(part(address)) $(choose(generator, ("===", "!=="))) $(part(address)))"))
        append!(choices, list_type_questions(generator, part))
        append!(choices, list_tuple_questions(generator, part))
    elseif type == "String"
        push!(choices, () -> make_literal(generator, type), () -> "make_number_text($(part("Int")))", () -> "combine_texts([$(part("String")), $(part("String"))])",
              () -> "String(copy($(part("Vector{UInt8}"))))", () -> "string($(join((make_text_value(generator, part) for _ in 1:choose(generator, 0:3)), ", ")))",
              () -> write_digits(generator, part),
              () -> make_joined_text(generator, part), () -> make_joined_text(generator, part))
    elseif is_array(type)
        element = get_element(type)
        # Each number becomes one of the type of the elements. Most often, it fits.
        (element in NUMBER_TYPES || element in FLOAT_TYPES || element == "Bool") &&
            push!(choices, () -> "$element[$(choose(generator, (0, 1))), $(choose(generator, ("true", "1.0", "UInt8(1)", part("Bool"), part(choose(generator, NUMBER_TYPES)))))]")
        # An element without a value ends the run at its first read. Another element has any bits in Julia.
        (element in ("String", "Any") || is_array(element) || is_abstract(element) || is_open_tuple(element) || startswith(element, "Union{Nothing,")) &&
            push!(choices, () -> "Vector{$element}(undef, $(open_count(generator, choose(generator, (0, 0, 0, 1, 2)))))")
        # The language takes the type of an array literal from its values, so an array of an open type needs the type before its values.
        is_exact(element) && !has_parameter(element) && append!(choices, fill(() -> "[$(join((part(element) for _ in 1:choose(generator, 1:3)), ", "))]", 3))
        push!(choices, () -> "$element[]", () -> apply("copy", part(type)), () -> "$element[$(join((placed(element) for _ in 1:choose(generator, 1:3)), ", "))]")
        # The element type of numbers of two types is the type of their sum.
        element in REAL_TYPES && !isempty(SMALLER_TYPES[element]) &&
            push!(choices, () -> "[$(join(shuffle(generator.random, [part(element), part(choose(generator, SMALLER_TYPES[element]))]), ", "))]")
        has_parameter(type) || append!(choices, fill(() -> make_list_rule(generator, variables, type, depth - 1), 2))
    elseif is_parameter(type)
        push!(choices, () -> make_parameter_value(generator, variables, type), () -> "$type[$(part(type)), $(part(type))][$(choose(generator, (1, 2, "end")))]")
    elseif is_tuple(type)
        append!(choices, fill(() -> write_typed_tuple(type, map(part, get_parts(type))), 3))
    elseif is_open(type)
        append!(choices, fill(() -> make_open_value(generator, variables, type, depth), 3))
        is_open_tuple(type) && append!(choices, fill(() -> make_list_tuple(generator, type, part), 4))
    elseif !(type in NUMBER_TYPES || type in FLOAT_TYPES || type in ADDRESS_TYPES || type == "Char" || type == "Symbol")
        (; field_types, supertypes, filled_count) = find_struct_of(generator, type)
        filled_count >= 0 && push!(choices, () -> write_type_call(type, map(placed, field_types[1:filled_count])))
        make_field_value = length(field_types) == 1 && has_own_maker(generator, supertypes) ? part : placed
        write_call = has_own_maker(generator, supertypes) ? (type, values) -> "$type($(join(values, ", ")))" : write_type_call
        append!(choices, fill(() -> write_call(type, map(make_field_value, field_types)), 2))
    end
    return choose(generator, choices)()
end

"Add comparisons of two arrays, of two structs, of an array or a struct with another value, and the order of two values with `isless`."
function add_comparisons!(choices, generator, part)
    write_comparison(name, left, right) = write_open((left, right) -> write_call(name, [left, right]), generator, name, "Bool", left, right)
    function add(left, right)
        operators = list_comparisons(can_be_same(generator), generator, left, right)
        isempty(operators) || append!(choices, fill(() -> write_comparison(choose(generator, operators), part(left), part(right)), 2))
    end
    types = filter(type -> !holds_open_values(type), generator.types)
    array = choose(generator, filter(is_array, types))
    add(array, has_chance(generator, 0.8) ? array : choose(generator, types))
    if !isempty(generator.structs)
        type = choose(generator, generator.structs).name
        add(type, has_chance(generator, 0.8) ? type : choose(generator, types))
        add("Vector{$type}", "Vector{$type}")
    end
    push!(choices, () -> (type = choose(generator, [REAL_TYPES; "Char"]); write_comparison("isless", part(type), part(type))),
          () -> write_comparison("isless", part(choose(generator, REAL_TYPES)), part(choose(generator, REAL_TYPES))))
end

"""
Whether two values without an own `==` are the same in each system. The bits of a `NaN` are not the same in each compiler (decision 9), so two structs with a
float in them are not compared. Two arrays and two tuples compare their elements with the function `name`, `==` or `isequal`, and the elements can have an own one.
"""
function can_be_same(generator, name, type, other)
    check(part, other) = can_compare(can_be_same(generator), generator, name, part, other)
    if is_array(type) && is_array(other)
        return check(get_element(type), get_element(other))
    end
    if is_tuple(type) && is_tuple(other)
        parts, others = get_parts(type), get_parts(other)
        (is_named_tuple(type) || is_named_tuple(other)) && type != other && return false
        return length(parts) != length(others) || all(((part, other),) -> check(part, other), zip(parts, others))
    end
    find_struct_of(generator, type) === nothing && find_struct_of(generator, other) === nothing && return true
    return type != other || !has_float(generator, type)
end
can_be_same(generator) = (name, type, other) -> can_be_same(generator, name, type, other)

"""
Whether Julia compares two values only with an own method, because both are below one of its abstract types: `==` of two texts, of two characters and of two
types of numbers, `<` and `<=` of two real numbers, and `isequal` of a real number and a float. Two types of the language have the rules of `can_be_same`.
"""
function needs_own_method(generator::LanguageGenerator, name, type, other)
    find_struct_of(generator, type) === nothing && find_struct_of(generator, other) === nothing && return false
    are_below(upper) = find_upper_type(generator, type) <: upper && find_upper_type(generator, other) <: upper
    name == "==" && return are_below(AbstractString) || are_below(AbstractChar) || type != other && are_below(Number)
    name == "isequal" && return are_below(Real) && any(type -> find_upper_type(generator, type) <: AbstractFloat, (type, other))
    return name in ("<", "<=") && are_below(Real)
end

"The type of Julia that stands above an exact type: the type itself for one of the language, and `Any` for a struct below no abstract type of the language."
function find_upper_type(generator::LanguageGenerator, type)
    owner = find_struct_of(generator, type)
    name = Symbol(owner === nothing ? type : isempty(owner.supertypes) ? "Any" : get(generator.language_types, first(owner.supertypes), "Any"))
    return isdefined(Base, name) ? getfield(Base, name) : Any
end

"A change of a number into another type. Most often, the number fits."
function make_conversion(generator, type, part)
    from = choose(generator, [NUMBER_TYPES; FLOAT_TYPES; "Bool"])
    convert(value) = write_open(value -> "$type($value)", generator, type, type, value)
    (type in FLOAT_TYPES || from == "Bool") && return convert(part(from))
    from in FLOAT_TYPES && return has_chance(generator, 0.8) ? write_open(value -> "round($type, $value)", generator, "round", type, part(from)) : convert(part(from))
    (from == "Bool" || has_chance(generator, 0.05)) && return convert(part(from))
    from == "UInt8" && return convert(has_chance(generator, 0.5) ? part(from) : "codeunit(combine_texts([$(part("String")), \"z\"]), 1)")
    return convert("$(part(from)) & $(from == "Int" ? 127 : "$from(127)")")
end
