# Makes random programs that are correct. Each function calls only functions before it, and a new method fits no call before it, so each call
# ends. The methods of a name are apart or nested, so Julia and the language select the same method.

load_helpers("RandomOperation")

"The parts of a list of types, split at each comma outside of braces."
function split_top_level(text)
    parts, depth, start = String[], 0, 1
    for (index, character) in pairs(text)
        depth += (character == '{') - (character == '}')
        if character == ',' && depth == 0
            push!(parts, text[start:prevind(text, index)])
            start = nextind(text, index)
        end
    end
    isempty(strip(text)) || push!(parts, text[start:end])
    return parts
end

"The members of a union."
get_members(type) = String.(strip.(split_top_level(type[7:end-1])))

struct RandomFunction
    name::String
    argument_types::Vector{String}
    result_type::String
end

list_method_types(callee::RandomFunction) = [callee.argument_types]

mutable struct ProgramGenerator
    const random::MersenneTwister
    const structs::Vector{Pair{String,Vector{Pair{String,String}}}}  # each struct with the names and the types of its fields
    const functions::Vector{RandomFunction}
    call_count::Int                                           # the calls that the function can still hold
    const has_operations::Bool                                # whether the program has own methods of the operators
    const planned::Vector{Tuple{String,Vector{String}}}       # the own methods that come after the function: the name and the types
    const supertypes::Dict{String,String}                     # the abstract type above a struct, for each struct that has one
    const helpers::Set{String}                                # the open types that have a function `as_<type>`
    const can_add_helpers::Bool                               # whether an expression can use a function `as_<type>` that the program does not have yet
    const has_open_fields::Bool                               # whether an expression can find a field by its name, which can throw a `FieldError`
    const calls::Vector{RandomFunction}                       # the calls so far, with the types of their values
    method::RandomFunction                                    # the method whose body the generator writes
end

function ProgramGenerator(random, structs, functions, call_count; has_operations = false, planned = [], supertypes = Dict{String,String}(),
                          helpers = Set{String}(), can_add_helpers = false, has_open_fields = false)
    return ProgramGenerator(random, structs, functions, call_count, has_operations, planned, supertypes, helpers, can_add_helpers, has_open_fields, RandomFunction[],
                            RandomFunction("", [], ""))
end

# The functions of the language that get own methods, with the numbers of their arguments. The first argument is always a struct. For `::`, it is the called value.
const OPERATION_FUNCTIONS = ["length" => 1, "getindex" => 1, "getindex" => 2, "getindex" => 3, "isless" => 2, "isless" => 2, "isless" => 2, "isequal" => 2, "div" => 2, "copy" => 1, "Int" => 1,
                             "::" => 1, "::" => 2, "::" => 2, "::" => 3]
write_method_head(name, arguments) = write_method_head(name, ["show"; first.(OPERATION_FUNCTIONS)], arguments)
takes_own_methods(name) = is_operator_name(name) || name == "show" || any(==(name) ∘ first, OPERATION_FUNCTIONS)

choose_type(generator) = rand(generator.random) < 0.7 || isempty(generator.structs) ?
                         rand(generator.random, ("Int", "Int", "Bool")) : first(rand(generator.random, generator.structs))

list_abstract_types(generator) = sort!(unique(collect(values(generator.supertypes))))

"""
An open type for an argument, a result or a variable: an abstract type that has a struct, `Any`, or a union of two types. A union with `Nothing` takes
`nothing`.
"""
function choose_open_type(generator)
    random = generator.random
    abstract_types = list_abstract_types(generator)
    choice = rand(random)
    !isempty(abstract_types) && choice < 0.4 && return rand(random, abstract_types)
    choice < 0.55 && return "Any"
    return choose_union(generator, first.(generator.structs))
end

"A union of two types, with structs of a list. A field gets only structs before its own, so a value never holds itself."
function choose_union(generator, struct_names)
    random = generator.random
    types = ["Int"; "Bool"; struct_names]
    first_type = rand(random) < 0.3 ? "Nothing" : rand(random, types)
    return write_union(first_type, rand(random, filter(!=(first_type), types)))
end

write_union(types...) = "Union{$(join(sort!(collect(types)), ", "))}"
list_union_types(type) = split(type[7:end-1], r", ?")
"Whether a type is open: `Any`, a union, or an abstract type, which is each type that is no struct and no type of the language."
is_open_type(generator, type) = !(type in ("Int", "Bool", "Nothing")) && findfirst(==(type) ∘ first, generator.structs) === nothing

"""
The exact types of a type. An abstract type and `Any` also have a mark for the types that a later struct can have, so a union of all structs below an
abstract type accepts fewer types than the abstract type, as in Julia.
"""
function list_members(generator, type)
    struct_names = first.(generator.structs)
    type == "Any" && return Set(["Int"; "Bool"; "Nothing"; "other"; struct_names; list_abstract_types(generator) .* " other"])
    startswith(type, "Union{") && return union((list_members(generator, member) for member in list_union_types(type))...)
    type in values(generator.supertypes) && return Set([[name for (name, other) in generator.supertypes if other == type]; "$type other"])
    return Set([type])
end

list_exact_members(generator, type) = sort!(filter(member -> !endswith(member, "other"), collect(list_members(generator, type))))

"""
Whether a function can get a method with these types of arguments. Each pair of methods of the name must be apart or nested, so the methods that a list
of values fits have a winner, also for values of open types. And the method must fit no call that a function before it makes: such a call would select
it, so a function could reach itself.
"""
function can_add_method(generator, name, argument_types)
    members = [list_members(generator, type) for type in argument_types]
    meets(types) = do_types_meet(generator, argument_types, types)
    any(call -> call.name == name && meets(call.argument_types), generator.calls) && return false
    is_below(sets, others) = all(issubset(set, other) for (set, other) in zip(sets, others))
    for other in generator.functions
        other.name == name && meets(other.argument_types) || continue
        other_members = [list_members(generator, type) for type in other.argument_types]
        members != other_members && (is_below(members, other_members) || is_below(other_members, members)) || return false
    end
    return true
end

"Whether a list of values can fit two lists of types."
function do_types_meet(generator, types, other_types)
    length(types) == length(other_types) || return false
    return all(!isempty(intersect(list_members(generator, type), list_members(generator, other))) for (type, other) in zip(types, other_types))
end

"""
Whether the body of a method can call another method. A call of a method of the same name can select the method itself when the types of the two
can meet, so it could reach itself.
"""
can_call(generator, callee) =
    !(callee.name == generator.method.name && do_types_meet(generator, callee.argument_types, generator.method.argument_types))

"""
A random program as a text. Functions with one name differ in the types of their arguments, and they have one result type. With `open_types`, a
program has abstract types, and arguments, fields, results and variables of open types. `condition_chance` is the chance that a function gets a condition,
and then a condition more. `operation_chance` is the chance that a function is an own method of an operator or of a function of the language, whose
arguments have exact types. `print_chance` is the chance that a struct has an own `show`, and with it a program has functions that read the text of a value. With
`has_open_fields`, a program finds fields by their names in values of open types, so a call can throw a `FieldError`.
"""
function make_random_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:10), open_types = true, condition_chance = 0.0, operation_chance = 0.0,
                             print_chance = 0.0, has_open_fields = false)
    generator = ProgramGenerator(random, [], [], 0; can_add_helpers = open_types, has_operations = operation_chance > 0, has_open_fields)
    parts = String[]
    for index in 1:struct_count
        struct_names = first.(generator.structs)
        fields = ["x$position" => open_types && rand(random) < 0.15 ? choose_union(generator, struct_names) : choose_type(generator)
                  for position in 1:rand(random, 0:5)]
        open_types && rand(random) < 0.5 && (generator.supertypes["S$index"] = "T$(rand(random, 1:2))")
        push!(generator.structs, "S$index" => fields)
        push!(parts, write_struct("S$index", fields; supertype = get(generator.supertypes, "S$index", "Any")))
    end
    append!(parts, ("abstract type $type end\n" for type in list_abstract_types(generator)))
    # Without a chance, the generator draws no number, so the programs of the other comparisons stay the same.
    operations = operation_chance > 0 && struct_count > 0 ? Dict(index => make_operation(generator) for index in 1:function_count if rand(random) < operation_chance) : Dict{Int,RandomFunction}()
    append!(generator.planned, sort!([(name, argument_types) for (; name, argument_types) in values(operations) if is_comparison_name(name)]))
    for index in 1:function_count
        if haskey(operations, index)
            (; name, argument_types, result_type) = operations[index]
            can_add_method(generator, name, argument_types) || continue
        else
            name = "f$(rand(random, 1:5))"
            argument_types = [open_types && rand(random) < 0.25 ? choose_open_type(generator) : choose_type(generator) for _ in 1:rand(random, 0:4)]
            can_add_method(generator, name, argument_types) || continue
            same_name = findfirst(other -> other.name == name, generator.functions)
            result_type = same_name !== nothing ? generator.functions[same_name].result_type :
                          open_types && rand(random) < 0.15 ? choose_open_type(generator) : choose_type(generator)
        end
        push!(parts, make_function(generator, name, argument_types, result_type; condition_chance))
        push!(generator.functions, RandomFunction(name, argument_types, result_type))
        filter!(!=((name, argument_types)), generator.planned)
    end
    # Without a chance, the generator draws no number here either.
    print_chance > 0 && struct_count > 0 && append!(parts, make_print_functions(generator, print_chance))
    # A function `as_<type>` gives a value the open type. An argument of an open type has one too, so a test can call the function with a value of it.
    for function_type in generator.functions, type in function_type.argument_types
        is_open_type(generator, type) && push!(generator.helpers, type)
    end
    append!(parts, (write_helper(type) for type in sort!(collect(generator.helpers))))
    return join(shuffle(random, parts), "\n")
end

# A number from each byte of a text, so another name, another number or another order of the parts gives another result.
const READ_TEXT = """
    function read_text(text::String)
        number = 0
        for index in 1:ncodeunits(text)
            number = 31 * number + Int(codeunit(text, index))
        end
        return number
    end
    """

"""
Own methods of `show` for some structs, and functions that give a number from the text of a value, also of one with an open type. The functions before them do not call
them, so each print ends.
"""
function make_print_functions(generator, print_chance)
    random = generator.random
    parts = [READ_TEXT]
    for (name, fields) in generator.structs
        rand(random) < print_chance || continue
        generator.call_count = 1
        generator.method = RandomFunction("show", ["IO", name], "Nothing")
        make_part() = isempty(fields) || rand(random) < 0.4 ? make_expression(generator, Dict("a2" => name), rand(random, ("Int", "Bool")), 2) : "a2.$(first(rand(random, fields)))"
        push!(parts, "function Base.show(a1::IO, a2::$name)\n    print(a1, \"$(lowercase(name)) \", $(make_part()), ' ')\n    show(a1, $(make_part()))\nend\n")
        push!(generator.functions, generator.method)
    end
    for index in 1:rand(random, 1:3)
        type = generator.can_add_helpers && rand(random) < 0.5 ? choose_open_type(generator) : first(rand(random, generator.structs))
        push!(parts, "function p$index(a1::$type)\n    return read_text($(rand(random, ("repr(a1)", "string(a1)", "\"<\$a1>\""))))\nend\n")
        push!(generator.functions, RandomFunction("p$index", [type], "Int"))
    end
    return parts
end

"The head of an own method of an operator or of a function of the language. A struct is at one place or more."
function make_operation(generator::ProgramGenerator)
    random = generator.random
    name, count = rand(random, rand(random) < 0.5 ? OPERATORS : OPERATION_FUNCTIONS)
    struct_name() = first(rand(random, generator.structs))
    argument_types = [rand(random) < 0.5 ? choose_type(generator) : struct_name() for _ in 1:count]
    # Most often, the two values of a comparison have the same type.
    is_comparison_name(name) && rand(random) < 0.6 && fill!(argument_types, struct_name())
    is_operator_name(name) && any(type -> any(==(type) ∘ first, generator.structs), argument_types) || (argument_types[1] = struct_name())
    return RandomFunction(name, argument_types, is_comparison_name(name) ? "Bool" : choose_type(generator))
end

write_struct(name, fields; supertype = "Any") =
    "struct $name$(supertype == "Any" ? "" : " <: $supertype")\n$(join("    $field::$type\n" for (field, type) in fields))end\n"

"The name of the function that gives a value an open type: `as_T1`, `as_Any`, `as_Union_Nothing_S2`."
name_helper(type) = "as_" * strip(replace(type, r"\W+" => "_"), '_')
write_helper(type) = "function $(name_helper(type))(value::$type)::$type\n    return value\nend\n"

"""
The text of a random function with a name, with the types of its arguments and with a result type. An open result type is written. With
`can_call_itself`, a call in the function can select the function, and then a run of it can have no end.
"""
function make_function(generator, name, argument_types, result_type; condition_chance = 0.0, can_call_itself = false)
    generator.call_count = 3
    generator.method = can_call_itself ? RandomFunction("", [], "") : RandomFunction(name, argument_types, result_type)
    variables = Dict("a$index" => type for (index, type) in enumerate(argument_types))
    conditions = make_conditions(generator, variables, result_type, condition_chance)
    body, _ = make_block(generator, variables, result_type, 1, true)
    written = is_open_type(generator, result_type) || rand(generator.random) < 0.2 ? "::$result_type" : ""
    arguments = join(("a$index::$type" for (index, type) in enumerate(argument_types)), ", ")
    return "function $(write_method_head(name, arguments))$written\n$(conditions)$(body)end\n"
end

"""
The conditions of a random function, as its first lines: each `requires` reads the arguments, and each `provides` reads them and the result, which it
calls `r`. A condition calls only the functions before it, and sometimes has a level, also the default one.
"""
function make_conditions(generator, variables, result_type, chance)
    random = generator.random
    lines = String[]
    # Without a chance, the generator draws no number, so the programs of the other comparisons stay the same.
    while chance > 0 && rand(random) < chance && length(lines) < 3
        kind = rand(random, ("requires", "provides"))
        known = kind == "provides" ? merge(variables, Dict("r" => result_type)) : variables
        # A condition has two to four parts, so it is true in most calls, and a program keeps tests that a condition does not end.
        condition = join((make_expression(generator, known, "Bool", 2) for _ in 1:rand(random, 2:4)), " || ")
        level = rand(random) < 0.3 ? ", $(rand(random, 1:2))" : ""
        push!(lines, kind == "requires" ? "    requires($condition$level)\n" : "    provides(r -> $condition$level)\n")
    end
    # The `requires` come first, as the printer writes them.
    return join(sort(lines; by = line -> !contains(line, "requires(")))
end

"""
The text of a block, and whether each path through it returns. `variables` holds the variables with a
value, and then those at the end of the block.
"""
function make_block(generator, variables, result_type, depth, must_return)
    random, indent = generator.random, "    "^depth
    lines = String[]
    for _ in 1:rand(random, 0:3)
        if depth < 4 && rand(random) < 0.4
            condition = make_expression(generator, variables, "Bool", 2)
            then_variables, else_variables = copy(variables), copy(variables)
            then_text, then_returns = make_block(generator, then_variables, result_type, depth + 1, rand(random) < 0.3)
            else_text, else_returns = rand(random) < 0.3 ? ("", false) :
                                      make_block(generator, else_variables, result_type, depth + 1, rand(random) < 0.3)
            push!(lines, "$(indent)if $condition\n", then_text, isempty(else_text) ? "" : "$(indent)else\n$else_text", "$(indent)end\n")
            then_returns && else_returns && return join(lines), true
            merge!(variables, then_returns ? else_variables : else_returns ? then_variables :
                              filter(((name, _),) -> haskey(else_variables, name), then_variables))
        else
            # A name tells its type, so a variable has one type on each path. A variable of an open type gets only values of this type, because
            # the language takes no union that a variable makes.
            is_open = generator.can_add_helpers && rand(random) < 0.15
            type = is_open ? choose_open_type(generator) : choose_type(generator)
            names = [name for (name, other) in variables if other == type]
            name = !isempty(names) && rand(random) < 0.4 ? rand(random, sort!(names)) : "v$(rand(random, 1:3))_$(replace(type, r"\W+" => ""))"
            value = is_open ? make_open_expression(generator, variables, type, 3; is_exact = false) : make_expression(generator, variables, type, 3)
            push!(lines, "$indent$name = $value\n")
            variables[name] = type
        end
    end
    must_return && push!(lines, "$(indent)return $(make_expression(generator, variables, result_type, 3))\n")
    return join(lines), must_return
end

"""
A call of a method of another function, with values of the types of its arguments. An argument sometimes has a wider open type, so the run selects the
method. Then the call fits also the methods of the name for the other values of this type. An operation takes only values of exact types, but a struct that is called
can be in a place of the type `Any`.
"""
function make_random_call(generator, variables, callee, depth)
    generator.call_count -= 1
    can_widen = generator.can_add_helpers && !takes_own_methods(callee.name)
    wider_types = [can_widen && rand(generator.random) < 0.1 ? choose_wider_type(generator, type) : type for type in callee.argument_types]
    can_call(generator, RandomFunction(callee.name, wider_types, "")) || (wider_types = callee.argument_types)
    push!(generator.calls, RandomFunction(callee.name, wider_types, callee.result_type))
    arguments = map(callee.argument_types, wider_types) do type, wider_type
        value = make_expression(generator, variables, type, depth - 1)
        type == wider_type && return value
        push!(generator.helpers, wider_type)
        return "$(name_helper(wider_type))($value)"
    end
    if callee.name == "::" && !is_open_type(generator, callee.result_type) && (generator.can_add_helpers || "Any" in generator.helpers) && rand(generator.random) < 0.4
        push!(generator.helpers, "Any")
        return "($(write_call("::", ["$(name_helper("Any"))($(first(arguments)))"; arguments[2:end]]))::$(callee.result_type))"
    end
    return write_call(callee.name, arguments)
end

"`Any`, or the abstract type above a struct."
choose_wider_type(generator, type) = haskey(generator.supertypes, type) && rand(generator.random) < 0.7 ? generator.supertypes[type] : "Any"

"""
The uses of a field by its name in a variable of an open type, such as `a1.x2`. Each struct that the variable can hold gives the type to the field, or it has no
such field. In the second case the run throws a `FieldError`, as it does for a value that is no struct.
"""
function list_open_fields(generator, variables, type)
    uses = String[]
    generator.has_open_fields || return uses
    for (name, open_type) in variables
        is_open_type(generator, open_type) || continue
        members, types = list_exact_members(generator, open_type), Dict{String,Set{String}}()
        for (owner, fields) in generator.structs, (field, field_type) in fields
            owner in members && push!(get!(Set{String}, types, field), field_type)
        end
        append!(uses, ("$name.$field" for (field, field_types) in types if field_types == Set([type])))
    end
    return sort!(uses)
end

function make_expression(generator, variables, type, depth)
    random = generator.random
    is_open_type(generator, type) && return make_open_expression(generator, variables, type, depth)
    type == "Nothing" && return "nothing"
    choices = Function[]
    names = sort!([name for (name, other) in variables if other == type])
    isempty(names) || push!(choices, () -> rand(random, names), () -> rand(random, names))
    fields = sort!(["$name.$field" for (name, other) in variables for (owner, owner_fields) in generator.structs if owner == other
                    for (field, field_type) in owner_fields if field_type == type])
    append!(fields, list_open_fields(generator, variables, type))
    isempty(fields) || push!(choices, () -> rand(random, fields), () -> rand(random, fields))
    if depth > 0
        functions = filter(other -> other.result_type == type && can_call(generator, other), generator.functions)
        if generator.call_count > 0 && !isempty(functions)
            call() = make_random_call(generator, variables, rand(random, functions), depth)
            push!(choices, call, call)
        end
        part(part_type) = make_expression(generator, variables, part_type, depth - 1)
        if type == "Int"
            push!(choices, () -> "($(part("Int")) $(rand(random, ("+", "-", "*"))) $(part("Int")))", () -> "$(part("Int")) * $(rand(random, 2:9)) + $(part("Int"))" |> text -> "($text)")
        elseif type == "Bool"
            push!(choices, () -> "($(part("Int")) < $(part("Int")))", () -> "($(part("Int")) == $(part("Int")))", () -> "($(part("Bool")) == $(part("Bool")))")
            if generator.has_operations && !isempty(generator.structs)
                left = first(rand(random, generator.structs))
                right = rand(random) < 0.8 ? left : choose_type(generator)
                operators = list_comparisons((_, type, other) -> type != other || !has_open_field(generator, type), generator, left, right)
                isempty(operators) || append!(choices, fill(() -> write_call(rand(random, operators), [part(left), part(right)]), 3))
            end
        end
    end
    if type == "Int"
        push!(choices, () -> string(rand(random, (0, 1, 2, 3, 100, -1, -7, typemax(Int), typemin(Int), rand(random, Int)))))
    elseif type == "Bool"
        push!(choices, () -> string(rand(random, Bool)))
    elseif isempty(choices) || rand(random) < 0.4
        struct_fields = last(generator.structs[findfirst(==(type) ∘ first, generator.structs)])
        return "$type($(join((make_expression(generator, variables, field_type, max(depth - 1, 0)) for (_, field_type) in struct_fields), ", ")))"
    end
    return rand(random, choices)()
end

"""
An expression of an open type: a variable or a call of this type, or a value of one of its exact types, also through the function `as_<type>`, which
gives the value the open type. Without `is_exact`, the value has the open type.
"""
function make_open_expression(generator, variables, type, depth; is_exact = true)
    random = generator.random
    choices = Function[]
    names = sort!([name for (name, other) in variables if other == type])
    append!(names, list_open_fields(generator, variables, type))
    isempty(names) || push!(choices, () -> rand(random, names), () -> rand(random, names))
    functions = filter(other -> other.result_type == type && can_call(generator, other), generator.functions)
    depth > 0 && generator.call_count > 0 && !isempty(functions) && push!(choices, () -> make_random_call(generator, variables, rand(random, functions), depth))
    # An abstract type that an edit left without a struct has no value, so an edit of a program can give a wrong text.
    members = list_exact_members(generator, type)
    depth > 0 || (members = find_smallest_members(generator, members))
    member_value() = make_expression(generator, variables, rand(random, members), max(depth - 1, 0))
    if !isempty(members)
        is_exact && push!(choices, member_value)
        if type in generator.helpers || generator.can_add_helpers
            push!(choices, () -> begin
                push!(generator.helpers, type)
                "$(name_helper(type))($(member_value()))"
            end)
        end
    end
    return isempty(choices) ? "nothing" : rand(random, choices)()
end

"""
The types among some exact types whose values need the fewest structs in each other. An edit can give a struct a field of a type that has the struct again, such
as `Union{S1,S2}` in `S1`, and then only some of the types give a value with an end.
"""
function find_smallest_members(generator, members)
    heights = Dict("Int" => 0, "Bool" => 0, "Nothing" => 0)
    find_height(type) = is_open_type(generator, type) ? minimum(member -> get(heights, member, typemax(Int)), list_exact_members(generator, type); init = typemax(Int)) :
                        get(heights, type, typemax(Int))
    for _ in generator.structs, (name, fields) in generator.structs
        height = maximum(field -> find_height(last(field)), fields; init = 0)
        height == typemax(Int) || haskey(heights, name) || (heights[name] = height + 1)
    end
    smallest = minimum(find_height, members; init = typemax(Int))
    return smallest == typemax(Int) ? String[] : filter(member -> find_height(member) == smallest, members)
end

"Whether a struct has a field of an open type, also in a struct in it. The language compares no two values of such a struct with `===`."
function has_open_field(generator::ProgramGenerator, type)
    position = findfirst(==(type) ∘ first, generator.structs)
    position === nothing && return false
    return any(((_, field_type),) -> is_open_type(generator, field_type) || has_open_field(generator, field_type), last(generator.structs[position]))
end

"A random value of a type of the language, as a value of Julia."
function make_random_value(random, get_type, type)
    type == "Int" && return rand(random, (-1, 0, 1, 2, 100, typemax(Int), typemin(Int), rand(random, Int)))
    type == "Bool" && return rand(random, Bool)
    julia_type = get_type(type)
    return julia_type((make_random_value(random, get_type, field_type === Int ? "Int" : string(nameof(field_type))) for field_type in fieldtypes(julia_type))...)
end
