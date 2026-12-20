# Makes random programs that are correct. Each function calls only functions before it, so each call
# ends.

struct RandomFunction
    name::String
    argument_types::Vector{String}
    result_type::String
end

mutable struct ProgramGenerator
    const random::MersenneTwister
    const structs::Vector{Pair{String,Vector{Pair{String,String}}}}  # each struct with the names and the types of its fields
    const functions::Vector{RandomFunction}
    call_count::Int                                           # the calls that the function can still hold
end

choose_type(generator) = rand(generator.random) < 0.7 || isempty(generator.structs) ?
                         rand(generator.random, ("Int", "Int", "Bool")) : first(rand(generator.random, generator.structs))

"""
A random program as a text. Functions with one name differ in the types of their arguments. `condition_chance` is the chance that a function gets
a condition, and then a condition more.
"""
function make_random_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:10), condition_chance = 0.0)
    generator = ProgramGenerator(random, [], [], 0)
    parts = String[]
    for index in 1:struct_count
        fields = ["x$position" => choose_type(generator) for position in 1:rand(random, 0:5)]
        push!(generator.structs, "S$index" => fields)
        push!(parts, write_struct("S$index", fields))
    end
    for _ in 1:function_count
        name, argument_types = "f$(rand(random, 1:5))", [choose_type(generator) for _ in 1:rand(random, 0:4)]
        any(other -> other.name == name && other.argument_types == argument_types, generator.functions) && continue
        result_type = choose_type(generator)
        push!(parts, make_function(generator, name, argument_types, result_type; condition_chance))
        push!(generator.functions, RandomFunction(name, argument_types, result_type))
    end
    return join(shuffle(random, parts), "\n")
end

write_struct(name, fields) = "struct $name\n$(join("    $field::$type\n" for (field, type) in fields))end\n"

"The text of a random function with a name, with the types of its arguments and with a result type."
function make_function(generator, name, argument_types, result_type; condition_chance = 0.0)
    generator.call_count = 3
    variables = Dict("a$index" => type for (index, type) in enumerate(argument_types))
    conditions = make_conditions(generator, variables, result_type, condition_chance)
    body, _ = make_block(generator, variables, result_type, 1, true)
    written = rand(generator.random) < 0.2 ? "::$result_type" : ""
    arguments = join(("a$index::$type" for (index, type) in enumerate(argument_types)), ", ")
    return "function $name($arguments)$written\n$(conditions)$(body)end\n"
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
            # A name tells its type, so a variable has one type on each path.
            type = choose_type(generator)
            names = [name for (name, other) in variables if other == type]
            name = !isempty(names) && rand(random) < 0.4 ? rand(random, sort!(names)) : "v$(rand(random, 1:3))_$type"
            push!(lines, "$indent$name = $(make_expression(generator, variables, type, 3))\n")
            variables[name] = type
        end
    end
    must_return && push!(lines, "$(indent)return $(make_expression(generator, variables, result_type, 3))\n")
    return join(lines), must_return
end

function make_expression(generator, variables, type, depth)
    random = generator.random
    choices = Function[]
    names = sort!([name for (name, other) in variables if other == type])
    isempty(names) || push!(choices, () -> rand(random, names), () -> rand(random, names))
    fields = sort!(["$name.$field" for (name, other) in variables for (owner, owner_fields) in generator.structs if owner == other
                    for (field, field_type) in owner_fields if field_type == type])
    isempty(fields) || push!(choices, () -> rand(random, fields), () -> rand(random, fields))
    if depth > 0
        functions = filter(other -> other.result_type == type, generator.functions)
        if generator.call_count > 0 && !isempty(functions)
            call() = begin
                generator.call_count -= 1
                callee = rand(random, functions)
                "$(callee.name)($(join((make_expression(generator, variables, argument, depth - 1) for argument in callee.argument_types), ", ")))"
            end
            push!(choices, call, call)
        end
        part(part_type) = make_expression(generator, variables, part_type, depth - 1)
        if type == "Int"
            push!(choices, () -> "($(part("Int")) $(rand(random, ("+", "-", "*"))) $(part("Int")))", () -> "$(part("Int")) * $(rand(random, 2:9)) + $(part("Int"))" |> text -> "($text)")
        elseif type == "Bool"
            push!(choices, () -> "($(part("Int")) < $(part("Int")))", () -> "($(part("Int")) == $(part("Int")))", () -> "($(part("Bool")) == $(part("Bool")))")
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

"A random value of a type of the language, as a value of Julia."
function make_random_value(random, get_type, type)
    type == "Int" && return rand(random, (-1, 0, 1, 2, 100, typemax(Int), typemin(Int), rand(random, Int)))
    type == "Bool" && return rand(random, Bool)
    julia_type = get_type(type)
    return julia_type((make_random_value(random, get_type, field_type === Int ? "Int" : string(nameof(field_type))) for field_type in fieldtypes(julia_type))...)
end
