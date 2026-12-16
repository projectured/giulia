# Makes random programs that are correct. Each function calls only functions before it, so each call
# ends.

struct RandomFunction
    name::String
    argument_types::Vector{String}
    result_type::String
end

mutable struct ProgramGenerator
    const random::MersenneTwister
    const struct_fields::Vector{Pair{String,Vector{String}}}  # each struct with the types of its fields x1, x2, ...
    const functions::Vector{RandomFunction}
    call_count::Int                                           # the calls that the function can still hold
end

choose_type(generator) = rand(generator.random) < 0.7 || isempty(generator.struct_fields) ?
                         rand(generator.random, ("Int", "Int", "Bool")) : first(rand(generator.random, generator.struct_fields))

"A random program as a text. Functions with one name differ in the types of their arguments."
function make_random_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:10))
    generator = ProgramGenerator(random, [], [], 0)
    parts = String[]
    for index in 1:struct_count
        types = [choose_type(generator) for _ in 1:rand(random, 0:5)]
        push!(generator.struct_fields, "S$index" => types)
        push!(parts, "struct S$index\n$(join("    x$position::$type\n" for (position, type) in enumerate(types)))end\n")
    end
    for _ in 1:function_count
        name, argument_types = "f$(rand(random, 1:5))", [choose_type(generator) for _ in 1:rand(random, 0:4)]
        any(other -> other.name == name && other.argument_types == argument_types, generator.functions) && continue
        result_type = choose_type(generator)
        generator.call_count = 3
        variables = Dict("a$index" => type for (index, type) in enumerate(argument_types))
        body, _ = make_block(generator, variables, result_type, 1, true)
        written = rand(random) < 0.2 ? "::$result_type" : ""
        arguments = join(("a$index::$type" for (index, type) in enumerate(argument_types)), ", ")
        push!(parts, "function $name($arguments)$written\n$(body)end\n")
        push!(generator.functions, RandomFunction(name, argument_types, result_type))
    end
    return join(shuffle(random, parts), "\n")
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
    fields = sort!(["$name.x$position" for (name, other) in variables for (owner, types) in generator.struct_fields if owner == other
                    for (position, field_type) in enumerate(types) if field_type == type])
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
        types = last(generator.struct_fields[findfirst(==(type) ∘ first, generator.struct_fields)])
        return "$type($(join((make_expression(generator, variables, field, max(depth - 1, 0)) for field in types), ", ")))"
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
