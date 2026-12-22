# Makes random programs that are correct. Each function calls only functions before it, so each call
# ends.

load_helpers("RandomOperation")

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
end
ProgramGenerator(random, structs, functions, call_count) = ProgramGenerator(random, structs, functions, call_count, false, [])

# The functions of the language that get own methods, with the numbers of their arguments. The first argument is always a struct.
const OPERATION_FUNCTIONS = ["length" => 1, "getindex" => 1, "getindex" => 2, "getindex" => 3, "isless" => 2, "isless" => 2, "isless" => 2, "div" => 2, "copy" => 1, "Int" => 1]
write_method_name(name) = write_method_name(name, first.(OPERATION_FUNCTIONS))
takes_own_methods(name) = is_operator_name(name) || any(==(name) ∘ first, OPERATION_FUNCTIONS)

choose_type(generator) = rand(generator.random) < 0.7 || isempty(generator.structs) ?
                         rand(generator.random, ("Int", "Int", "Bool")) : first(rand(generator.random, generator.structs))

"""
A random program as a text. Functions with one name differ in the types of their arguments. `condition_chance` is the chance that a function gets
a condition, and then a condition more. `operation_chance` is the chance that a function is an own method of an operator or of a function of the language.
"""
function make_random_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:10), condition_chance = 0.0, operation_chance = 0.0)
    generator = ProgramGenerator(random, [], [], 0, operation_chance > 0, [])
    parts = String[]
    for index in 1:struct_count
        fields = ["x$position" => choose_type(generator) for position in 1:rand(random, 0:5)]
        push!(generator.structs, "S$index" => fields)
        push!(parts, write_struct("S$index", fields))
    end
    # Without a chance, the generator draws no number, so the programs of the other comparisons stay the same.
    operations = operation_chance > 0 && struct_count > 0 ? Dict(index => make_operation(generator) for index in 1:function_count if rand(random) < operation_chance) : Dict{Int,RandomFunction}()
    append!(generator.planned, sort!([(name, argument_types) for (; name, argument_types) in values(operations) if is_comparison_name(name)]))
    for index in 1:function_count
        if haskey(operations, index)
            (; name, argument_types, result_type) = operations[index]
            any(other -> other.name == name && other.argument_types == argument_types, generator.functions) && continue
        else
            name, argument_types = "f$(rand(random, 1:5))", [choose_type(generator) for _ in 1:rand(random, 0:4)]
            any(other -> other.name == name && other.argument_types == argument_types, generator.functions) && continue
            result_type = choose_type(generator)
        end
        push!(parts, make_function(generator, name, argument_types, result_type; condition_chance))
        push!(generator.functions, RandomFunction(name, argument_types, result_type))
        filter!(!=((name, argument_types)), generator.planned)
    end
    return join(shuffle(random, parts), "\n")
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

write_struct(name, fields) = "struct $name\n$(join("    $field::$type\n" for (field, type) in fields))end\n"

"The text of a random function with a name, with the types of its arguments and with a result type."
function make_function(generator, name, argument_types, result_type; condition_chance = 0.0)
    generator.call_count = 3
    variables = Dict("a$index" => type for (index, type) in enumerate(argument_types))
    conditions = make_conditions(generator, variables, result_type, condition_chance)
    body, _ = make_block(generator, variables, result_type, 1, true)
    written = rand(generator.random) < 0.2 ? "::$result_type" : ""
    arguments = join(("a$index::$type" for (index, type) in enumerate(argument_types)), ", ")
    return "function $(write_method_name(name))($arguments)$written\n$(conditions)$(body)end\n"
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
                write_call(callee.name, [make_expression(generator, variables, argument, depth - 1) for argument in callee.argument_types])
            end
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
                operators = list_comparisons((type, other) -> true, generator, left, right)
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

"A random value of a type of the language, as a value of Julia."
function make_random_value(random, get_type, type)
    type == "Int" && return rand(random, (-1, 0, 1, 2, 100, typemax(Int), typemin(Int), rand(random, Int)))
    type == "Bool" && return rand(random, Bool)
    julia_type = get_type(type)
    return julia_type((make_random_value(random, get_type, field_type === Int ? "Int" : string(nameof(field_type))) for field_type in fieldtypes(julia_type))...)
end
