# The functions of the language that stock Julia does not have. Each module of a program gets them, so that the program runs in stock Julia too.

"""
Give a module of a program `fix_address!` and `free_address!`, with a list of its own. Julia does not move a value, so a fix only keeps the value
alive. The list lives as long as the module, and a run of the machine starts with an empty list. Only a program that does not free what it fixes
sees this difference.
"""
function add_language_functions!(julia_module::Module)
    fixed = IdDict{Any,Int}()
    function fix_address!(value)
        fixed[value] = get(fixed, value, 0) + 1
        return nothing
    end
    function free_address!(value)
        count = get(fixed, value, 0)
        count == 0 && error("`free_address!` of a value that is not fixed")
        if count == 1
            delete!(fixed, value)
        else
            fixed[value] = count - 1
        end
        return nothing
    end
    Core.eval(julia_module, :(const fix_address! = $fix_address!))
    Core.eval(julia_module, :(const free_address! = $free_address!))
    return julia_module
end

"""
Give each method of an expression the checks of its conditions, as the language runs them: each `requires` at the start, in its order, and each
`provides` when the method gives its value. The rest of the body runs as a function of its own, so that a `return` in it gives its value to the
checks. A broken condition is an `ErrorException` with the reason of the language. Stock Julia has no safety levels, so it checks each condition
at its level, the second argument, as the language does at level 2.
"""
function add_condition_checks(expression)
    expression isa Expr || return expression
    Meta.isexpr(expression, :function) && length(expression.args) == 2 && return add_method_checks(expression)
    return Expr(expression.head, map(add_condition_checks, expression.args)...)
end

function add_method_checks(definition::Expr)
    head, body = definition.args
    place = findfirst(statement -> !(statement isa LineNumberNode || is_condition_call(statement)), body.args)
    place = something(place, length(body.args) + 1)
    conditions = filter(is_condition_call, body.args[1:place-1])
    isempty(conditions) && return definition
    method = describe_method(head)
    checks = Any[]
    for condition in filter(condition -> condition.args[1] === :requires, conditions)
        text = sprint(Base.show_unquoted, condition.args[2])
        push!(checks, :($(condition.args[2]) || error($("the caller broke `$text` of `$method`"))))
    end
    result_conditions = filter(condition -> condition.args[1] === :provides, conditions)
    rest = Expr(:block, body.args[place:end]...)
    isempty(result_conditions) && return Expr(:function, head, Expr(:block, checks..., rest.args...))
    result = gensym(:result)
    push!(checks, :($result = (() -> $rest)()))
    for condition in result_conditions
        argument = condition.args[2]
        if Meta.isexpr(argument, :->)
            name, test = argument.args[1], last(filter(part -> !(part isa LineNumberNode), argument.args[2].args))
            reason = Expr(:string, "`$method` broke its `$(sprint(Base.show_unquoted, test))`, with $name = ", :(repr($name; context = :limit => true)))
            push!(checks, :(let $name = $result; $test || error($reason) end))
        else
            push!(checks, :($argument || error($("`$method` broke its `$(sprint(Base.show_unquoted, argument))`"))))
        end
    end
    push!(checks, :(return $result))
    return Expr(:function, head, Expr(:block, checks...))
end

is_condition_call(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides)

"The name of a method as the language shows it: `get_share(Int, Int)`."
function describe_method(head)
    call = Meta.isexpr(head, :(::)) ? head.args[1] : head
    types = [Meta.isexpr(argument, :(::)) ? string(last(argument.args)) : "Any" for argument in call.args[2:end]]
    return "$(call.args[1])($(join(types, ", ")))"
end
