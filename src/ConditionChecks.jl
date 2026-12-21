# The checks of the conditions and of the declarations of a method, for a text of the language that Julia runs.

"""
The declaration `no_outside_effect` that is active in a run of stock Julia: the start of the reason of a run that breaks it, or "" when none is
active. The value holds for the calls in the method that declares, and the value of before holds again when the method ends.
"""
const ACTIVE_DECLARATION = Base.ScopedValues.ScopedValue("")

"""
Give each method of an expression the checks of its conditions, as the language runs them: each `requires` at the start, in its order, and each
`provides` when the method gives its value. The rest of the body runs as a function of its own, so that a `return` in it gives its value to the
checks. A broken condition is an `ErrorException` with the reason of the language. Julia has no safety levels, so it checks each condition at its
level, the second argument, as the language does at level 2.

The declaration `no_outside_effect` has the check of level 2 too: it is active while a method that declares it runs, and while a test runs that
does not declare `outside_effect`. A `ccall` of a function without the pure declaration is then an `ErrorException` with the reason of the
language. Each other `declares` has no check, so it goes away. Stock Julia runs a program of the language with these checks, and
`CompilerInJulia` runs the source of the compiler with them.
"""
function add_condition_checks(expression)
    expression isa Expr || return expression
    Meta.isexpr(expression, :function) && length(expression.args) == 2 && return add_method_checks(expression)
    is_c_call(expression) && return add_c_call_check(Expr(expression.head, map(add_condition_checks, expression.args)...))
    return Expr(expression.head, map(add_condition_checks, expression.args)...)
end

function add_method_checks(definition::Expr)
    head, body = definition.args
    place = findfirst(statement -> !(statement isa LineNumberNode || is_side_call(statement)), body.args)
    place = something(place, length(body.args) + 1)
    rest = Expr(:block, map(add_condition_checks, body.args[place:end])...)
    start = describe_active_declaration(head, body.args[1:place-1])
    return Expr(:function, head, add_declaration_scope(start, add_checks_of_conditions(head, body.args[1:place-1], rest)))
end

"The body of a method with the checks of the conditions in its side statements. `rest` is the body after them."
function add_checks_of_conditions(head, side_statements, rest::Expr)
    conditions = filter(is_condition_call, side_statements)
    isempty(conditions) && return Expr(:block, filter(statement -> statement isa LineNumberNode, side_statements)..., rest.args...)
    method = describe_method(head)
    checks = Any[]
    for condition in filter(condition -> condition.args[1] === :requires, conditions)
        text = sprint(Base.show_unquoted, condition.args[2])
        push!(checks, :($(condition.args[2]) || error($("the caller broke `$text` of `$method`"))))
    end
    result_conditions = filter(condition -> condition.args[1] === :provides, conditions)
    isempty(result_conditions) && return Expr(:block, checks..., rest.args...)
    result = gensym(:result)
    push!(checks, :($result = (() -> $rest)()))
    for condition in result_conditions
        argument = condition.args[2]
        if Meta.isexpr(argument, :->)
            name, test = argument.args[1], last(filter(part -> !(part isa LineNumberNode), argument.args[2].args))
            # The value names a type as the language does, without the module of the program.
            reason = Expr(:string, "`$method` broke its `$(sprint(Base.show_unquoted, test))`, with $name = ",
                          :(repr($name; context = (:limit => true, :module => @__MODULE__))))
            push!(checks, :(let $name = $result; $test || error($reason) end))
        else
            push!(checks, :($argument || error($("`$method` broke its `$(sprint(Base.show_unquoted, argument))`"))))
        end
    end
    push!(checks, :(return $result))
    return Expr(:block, checks...)
end

is_condition_call(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides)
is_side_call(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides, :declares)

"""
The start of the reason of a run that breaks the declaration `no_outside_effect` of a method, as the language writes it, or "" when the run
does not check the declaration: the method declares `outside_effect`, or it declares nothing about the fact and is no test. A test has no
argument, and its name starts with `test_`.
"""
function describe_active_declaration(head, side_statements)
    words = [statement.args[2] for statement in side_statements if Meta.isexpr(statement, :call) && statement.args[1] === :declares]
    :outside_effect in words && return ""
    method = describe_method(head)
    :no_outside_effect in words && return "`$method` declares `no_outside_effect`, and its run called the C function"
    call = Meta.isexpr(head, :(::)) ? head.args[1] : head
    is_test = Meta.isexpr(call, :call) && length(call.args) == 1 && startswith(string(call.args[1]), "test_")
    is_test || return ""
    return "the test `$method` has no effect outside of the program unless it declares `outside_effect`, and its run called the C function"
end

"""
The body of a method in which its declaration is active. `start` is the start of the reason, or "" for a method without a declaration that the
run checks.
"""
function add_declaration_scope(start::String, body::Expr)
    isempty(start) && return body
    value = :($(GlobalRef(@__MODULE__, :ACTIVE_DECLARATION)) => $start)
    return Expr(:block, Expr(:macrocall, GlobalRef(Base.ScopedValues, Symbol("@with")), nothing, value, body))
end

"Whether an expression is a call of a C function as the language writes it: `ccall((:name, LIBRARY), Result, (Type,), value)`."
function is_c_call(expression)
    Meta.isexpr(expression, :call) && length(expression.args) >= 2 && expression.args[1] === :ccall || return false
    target = expression.args[2]
    return Meta.isexpr(target, :tuple) && length(target.args) == 2 && target.args[1] isa QuoteNode && target.args[2] isa Symbol
end

"""
A call of a C function behind its check: a function without the pure declaration, `const LIBRARY_name_is_pure = true`, breaks the declaration
that is active.
"""
function add_c_call_check(call::Expr)
    name, library = call.args[2].args[1].value, call.args[2].args[2]
    constant = Symbol(library, :_, name, :_is_pure)
    is_pure = Expr(:&&, Expr(:isdefined, constant), :($constant === true))
    return Expr(:block, :($is_pure || $(GlobalRef(@__MODULE__, :check_active_declaration))($(string(name)))), call)
end

"End the run when a declaration `no_outside_effect` is active, with the reason of the language. `function_name` is the C function that the run calls."
function check_active_declaration(function_name::String)
    start = ACTIVE_DECLARATION[]
    isempty(start) || error("$start `$function_name`")
    return nothing
end

"The name of a method as the language shows it: `get_share(Int, Int)`."
function describe_method(head)
    call = Meta.isexpr(head, :(::)) ? head.args[1] : head
    types = [Meta.isexpr(argument, :(::)) ? string(last(argument.args)) : "Any" for argument in call.args[2:end]]
    return "$(call.args[1])($(join(types, ", ")))"
end
