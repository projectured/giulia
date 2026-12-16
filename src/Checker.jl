# Finds the type of each expression and the result type of each function. An error belongs to the
# definition that holds it. A definition that needs another one with an error is blocked by it: it
# has no error of its own, and it can not run.

"""
A set of definitions, each in its slot.
"""
struct Program
    definitions::Dict{String,Definition}
end

"""
Make a program from definitions, or from a text.
"""
make_program(definitions::Vector{Definition}) =
    Program(Dict{String,Definition}(get_slot(definition) => definition for definition in definitions))
make_program(text::String) = make_program(read_definitions(text))

abstract type Check end

struct StructCheck <: Check
    errors::Vector{CodeError}
    blocked_by::Union{String,Nothing}
end

"""
What the checker knows about a function. `result_type` is `nothing` when the function has an error
or is blocked. `expression_types` holds the type of each expression by its index, and
`called_slots` the slot that each call expression calls.
"""
struct FunctionCheck <: Check
    result_type::Union{String,Nothing}
    expression_types::Vector{Union{String,Nothing}}
    called_slots::Dict{Int,String}
    errors::Vector{CodeError}
    blocked_by::Union{String,Nothing}
end

"""
Whether a definition has no error and needs no definition with an error for its types.
"""
is_valid(check::Check) = isempty(check.errors) && check.blocked_by === nothing

"""
The check of a function that must wait, because it calls `slot` and the result type of `slot` is
not known yet.
"""
struct PendingCheck
    slot::String
    line::Int
    errors::Vector{CodeError}
end

"The first definition that gives a function no answer. `is_unknown` tells that its check is missing."
struct Obstacle
    slot::String
    line::Int
    is_unknown::Bool
end

mutable struct FunctionChecker
    const program::Program
    const checks::Dict{String,Check}
    const definition::FunctionDefinition
    const variable_types::Dict{String,Union{String,Nothing}}
    const expression_types::Vector{Union{String,Nothing}}
    const called_slots::Dict{Int,String}
    const errors::Vector{CodeError}
    result_type::Union{String,Nothing}
    obstacle::Union{Obstacle,Nothing}
end

"""
Check each definition of a program. The answer for a definition does not depend on the order.
"""
function check_program(program::Program)
    checks = Dict{String,Check}()
    for slot in keys(program.definitions)
        check_slot!(checks, program, slot)
    end
    return checks
end

# A function that calls an unchecked function waits for it on a stack. A function that calls one
# that already waits closes a circle. A function waits only for its first call without an answer,
# so it is on at most one circle, whatever the order of the checks is. `order` gets each function
# with an answer, after the functions that gave a result type for it.
function check_slot!(checks::Dict{String,Check}, program::Program, slot::String, order::Vector{String} = String[])
    definition = program.definitions[slot]
    definition isa StructDefinition && return check_struct!(checks, program, definition)
    haskey(checks, slot) && return checks[slot]
    slots, pending, positions = [slot], PendingCheck[], Dict(slot => 1)
    while !isempty(slots)
        outcome = check_function(program, checks, program.definitions[last(slots)])
        if outcome isa FunctionCheck
            checks[last(slots)] = outcome
            push!(order, last(slots))
            delete!(positions, pop!(slots))
            isempty(pending) || pop!(pending)
        elseif !haskey(positions, outcome.slot)
            push!(slots, outcome.slot)
            push!(pending, outcome)
            positions[outcome.slot] = length(slots)
        else
            push!(pending, outcome)
            first_position = positions[outcome.slot]
            circle = slots[first_position:end]
            for (offset, member) in enumerate(circle)
                waiting = pending[first_position+offset-1]
                error = CodeError(waiting.line, describe_circle(circshift(circle, 1 - offset)))
                checks[member] = FunctionCheck(nothing, [], Dict(), sort!([waiting.errors; error]; by = error -> error.line), nothing)
                delete!(positions, member)
            end
            resize!(slots, first_position - 1)
            resize!(pending, max(first_position - 2, 0))
        end
    end
    return checks[slot]
end

function describe_circle(circle::Vector{String})
    length(circle) == 1 && return "$(circle[1]) calls itself and has no written result type"
    others = join(circle[2:end], ", ")
    return "$(circle[1]) calls itself through $others, and none of them has a written result type"
end

function check_struct!(checks::Dict{String,Check}, program::Program, definition::StructDefinition)
    haskey(checks, definition.name) && return checks[definition.name]::StructCheck
    errors = CodeError[]
    blocked_by = nothing
    if holds_struct(program, definition, definition.name)
        push!(errors, CodeError(definition.line, "$(definition.name) holds itself"))
    else
        for field in definition.fields
            field.type in BUILTIN_TYPES && continue
            field_definition = get(program.definitions, field.type, nothing)
            if field_definition === nothing
                push!(errors, CodeError(field.line, "there is no type $(field.type)"))
            elseif blocked_by === nothing && !is_valid(check_struct!(checks, program, field_definition))
                blocked_by = field.type
            end
        end
    end
    return checks[definition.name] = StructCheck(errors, blocked_by)
end

"Whether a value of a struct holds a value of the struct `name`, directly or through other structs."
function holds_struct(program::Program, definition::StructDefinition, name::String, visited = Set{String}())
    for field in definition.fields
        field.type == name && return true
        field.type in visited && continue
        push!(visited, field.type)
        field_definition = get(program.definitions, field.type, nothing)
        field_definition === nothing || holds_struct(program, field_definition, name, visited) && return true
    end
    return false
end

"""
Check one function. It reads only the definition, the structs, the signatures of the other
functions, and the result types in `checks`. Return a `PendingCheck` when a result type that it
needs is not in `checks` yet.
"""
function check_function(program::Program, checks::Dict{String,Check}, definition::FunctionDefinition)
    types = Vector{Union{String,Nothing}}(nothing, definition.expression_count)
    checker = FunctionChecker(program, checks, definition, Dict(), types, Dict(), CodeError[], nothing, nothing)
    if haskey(program.definitions, definition.name)
        add_error!(checker, definition.line, "$(definition.name) is also the name of a struct")
    end
    for argument in definition.arguments
        checker.variable_types[argument.name] = find_type!(checker, argument.type, argument.line)
    end
    if definition.result_type !== nothing
        checker.result_type = find_type!(checker, definition.result_type, definition.line)
    end
    check_block!(checker, definition.body)
    if is_test(definition) && !(checker.result_type in (nothing, "Bool"))
        add_error!(checker, definition.line, "a test gives a Bool, $(get_slot(definition)) gives $(checker.result_type)")
    end
    obstacle = checker.obstacle
    if obstacle !== nothing && obstacle.is_unknown
        return PendingCheck(obstacle.slot, obstacle.line, checker.errors)
    end
    is_usable = isempty(checker.errors) && obstacle === nothing
    return FunctionCheck(is_usable ? checker.result_type : nothing, types, checker.called_slots, checker.errors,
                         obstacle === nothing ? nothing : obstacle.slot)
end

add_error!(checker::FunctionChecker, line::Int, message::String) = push!(checker.errors, CodeError(line, message))

function set_obstacle!(checker::FunctionChecker, slot::String, line::Int; is_unknown::Bool = false)
    if checker.obstacle === nothing
        checker.obstacle = Obstacle(slot, line, is_unknown)
    end
    return nothing
end

"The type with a name, or `nothing` when no value of it can exist."
function find_type!(checker::FunctionChecker, name::String, line::Int)
    name in BUILTIN_TYPES && return name
    definition = get(checker.program.definitions, name, nothing)
    if definition === nothing
        add_error!(checker, line, "there is no type $name")
        return nothing
    end
    is_valid(check_struct!(checker.checks, checker.program, definition)) && return name
    return set_obstacle!(checker, name, line)
end

check_block!(checker::FunctionChecker, block::Vector{Statement}) =
    foreach(statement -> check_statement!(checker, statement), block)

function check_statement!(checker::FunctionChecker, statement::AssignmentStatement)
    type = check_expression!(checker, statement.value)
    type === nothing && return
    known_type = get(checker.variable_types, statement.name, nothing)
    if known_type === nothing
        checker.variable_types[statement.name] = type
    elseif type != known_type
        add_error!(checker, statement.line, "$(statement.name) is $known_type, $(describe(checker, statement.value)) gives $type")
    end
end

function check_statement!(checker::FunctionChecker, statement::IfStatement)
    check_type!(checker, statement.condition, "Bool", "`if`")
    check_block!(checker, statement.then_block)
    check_block!(checker, statement.else_block)
end

function check_statement!(checker::FunctionChecker, statement::ReturnStatement)
    type = check_expression!(checker, statement.value)
    if checker.result_type === nothing && checker.definition.result_type === nothing
        checker.result_type = type
    elseif !(type in (nothing, checker.result_type)) && checker.result_type !== nothing
        add_error!(checker, statement.line, "the result of $(get_slot(checker.definition)) is $(checker.result_type), $(describe(checker, statement.value)) gives $type")
    end
end

"Check that an expression has a type. `user` names what needs the value."
function check_type!(checker::FunctionChecker, expression::Expression, type::String, user::String)
    found = check_expression!(checker, expression)
    found in (nothing, type) || add_error!(checker, expression.line, "$user needs $type, $(describe(checker, expression)) gives $found")
end

describe(checker::FunctionChecker, expression::Expression) = "the value"
describe(checker::FunctionChecker, expression::VariableExpression) = expression.name
describe(checker::FunctionChecker, expression::CallExpression) = get(checker.called_slots, expression.index, expression.name)

# The type of an expression is `nothing` after an error in it, so one error gives one message.
check_expression!(checker::FunctionChecker, expression::Expression) =
    checker.expression_types[expression.index] = find_expression_type!(checker, expression)

find_expression_type!(checker::FunctionChecker, expression::LiteralExpression) = expression.value isa Bool ? "Bool" : "Int"

find_expression_type!(checker::FunctionChecker, expression::VariableExpression) =
    get(checker.variable_types, expression.name, nothing)

function find_expression_type!(checker::FunctionChecker, expression::OperationExpression)
    operator = expression.operator
    if operator != "=="
        check_type!(checker, expression.left, "Int", "`$operator`")
        check_type!(checker, expression.right, "Int", "`$operator`")
        return operator == "<" ? "Bool" : "Int"
    end
    left = check_expression!(checker, expression.left)
    right = check_expression!(checker, expression.right)
    if left !== nothing && right !== nothing && !(left == right && left in BUILTIN_TYPES)
        add_error!(checker, expression.line, "`==` needs two Int or two Bool, it gets $left and $right")
    end
    return "Bool"
end

function find_expression_type!(checker::FunctionChecker, expression::FieldExpression)
    type = check_expression!(checker, expression.object)
    type === nothing && return nothing
    if !(type in BUILTIN_TYPES)
        for field in checker.program.definitions[type].fields
            field.name == expression.field && return field.type
        end
    end
    add_error!(checker, expression.line, "$type has no field $(expression.field)")
    return nothing
end

function find_expression_type!(checker::FunctionChecker, expression::CallExpression)
    definition = get(checker.program.definitions, expression.name, nothing)
    definition === nothing || return check_construction!(checker, expression, definition)
    types = [check_expression!(checker, argument) for argument in expression.arguments]
    any(isnothing, types) && return nothing
    slot = make_slot(expression.name, types)
    callee = get(checker.program.definitions, slot, nothing)
    if callee === nothing
        add_error!(checker, expression.line, describe_missing_function(checker.program, expression.name, slot))
        return nothing
    end
    checker.called_slots[expression.index] = slot
    return find_result_type!(checker, callee, slot, expression.line)
end

function check_construction!(checker::FunctionChecker, expression::CallExpression, definition::StructDefinition)
    name = definition.name
    type = find_type!(checker, name, expression.line)
    if length(expression.arguments) != length(definition.fields)
        foreach(argument -> check_expression!(checker, argument), expression.arguments)
        add_error!(checker, expression.line, "$name has $(length(definition.fields)) fields, it gets $(length(expression.arguments)) values")
        return nothing
    end
    for (field, argument) in zip(definition.fields, expression.arguments)
        check_type!(checker, argument, field.type, "field $(field.name)")
    end
    return type
end

# After its first obstacle, a function asks for no other result type.
function find_result_type!(checker::FunctionChecker, callee::FunctionDefinition, slot::String, line::Int)
    checker.obstacle === nothing || return nothing
    if callee.result_type !== nothing
        is_known = callee.result_type in BUILTIN_TYPES || haskey(checker.program.definitions, callee.result_type)
        return is_known ? find_type!(checker, callee.result_type, line) : set_obstacle!(checker, slot, line)
    end
    check = get(checker.checks, slot, nothing)
    check === nothing && return set_obstacle!(checker, slot, line; is_unknown = true)
    return check.result_type === nothing ? set_obstacle!(checker, slot, line) : check.result_type
end

function describe_missing_function(program::Program, name::String, slot::String)
    slots = sort!([other for (other, definition) in program.definitions if definition isa FunctionDefinition && definition.name == name])
    isempty(slots) && return "there is no function or struct $name"
    return "there is no $slot; $name exists as $(join(slots, ", "))"
end
