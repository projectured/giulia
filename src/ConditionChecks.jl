# The checks of the conditions and of the declarations of a method, for a text of the language that Julia runs.

"""
The exception of a broken condition in stock Julia, with the fields and the print that it has in the language: `kind` is `:requires` or
`:provides`, and `value` is what the method gave, or `nothing` when the condition does not name it. `reason` is the reason of the run, which the
language gives only at the end of a run.
"""
struct ConditionError <: Exception
    kind::Symbol
    value::Any
    reason::String
end

Base.showerror(io::IO, exception::ConditionError) = print(io, exception.reason)
Base.show(io::IO, ::Type{ConditionError}) = print(io, "ConditionError")
function Base.show(io::IO, exception::ConditionError)
    print(io, "ConditionError(")
    show(io, exception.kind)
    print(io, ", ")
    show(io, exception.value)
    print(io, ")")
end

"The exception of a broken declaration in stock Julia. In the language no `catch` takes it, so the run ends there with this reason."
struct DeclarationError <: Exception
    reason::String
end

Base.showerror(io::IO, exception::DeclarationError) = print(io, exception.reason)
Base.show(io::IO, ::Type{DeclarationError}) = print(io, "DeclarationError")

"""
The declaration `!outside_effect` or `same_result` that is active in a run of stock Julia: the start of the reason of a run that breaks it, or ""
when none is active. The value holds for the calls in the method that declares, and the value of before holds again when the method ends. A
`same_result` stays while a method that declares only `!outside_effect` runs, because it is the stronger declaration.
"""
const ACTIVE_DECLARATION = Base.ScopedValues.ScopedValue("")

"""
The declaration `!writes` or `writes` that is active in a run of stock Julia: the start of the reason of a run that changes the memory of the
run, or "" when none is active. It holds as `ACTIVE_DECLARATION` holds.
"""
const ACTIVE_WRITES_DECLARATION = Base.ScopedValues.ScopedValue("")

"""
The measure of the nearest call of each method with a measure that did not end yet, in a run of stock Julia: the name of the method and the types of its type
parameters give the measure. For a method with a depth, it is how many calls of the method can still wait, with this one. It holds as `ACTIVE_DECLARATION` holds.
"""
const ACTIVE_MEASURES = Base.ScopedValues.ScopedValue(Base.ImmutableDict{Tuple{String,Tuple},Int}())

"""
Give each method of an expression the checks of its conditions, as the language runs them: each `requires` at the start, in its order, and each
`provides` when the method gives its value. The rest of the body runs as a function of its own, so that a `return` in it gives its value to the
checks. A broken condition is a `ConditionError` with the reason of the language. Julia has no safety levels, so it checks each condition at its
level, the second argument, as the language does at level 2.

The declaration `!outside_effect` has the check of level 2 too: it is active while a method that declares it runs, and while a test runs that
does not declare `outside_effect`. A `ccall` of a function without the pure declaration is then a `DeclarationError` with the reason of the
language, and so is `unsafe_store!`. A `print` is one while the declaration of a method is active; a test can print. The declaration `same_result` has this check
too, and `objectid` of a value that can change, `unsafe_load` and `unsafe_string` are then such an exception. So is a read of the value of a `WeakRef` or of a
scoped value.

The declarations `!writes` and `writes` have the check of level 2 too. The content of each argument that the declaration keeps gets a number
before the first `requires` and after the last `provides`, and two different numbers are a `DeclarationError` with the reason of the language.
While the method runs, a call of `GC.gc`, of `fix_address!`, of `free_address!`, of `unsafe_store!`, and of `objectid` with a value that can change
is such an exception too.

The declaration `ends` has the check of level 2 too. The measure of the method is computed before its first `requires`. A measure that is not
smaller than the measure of the nearest call of the same method that did not end yet is a `DeclarationError` with the reason of the language, and
so is a measure that is less than 0. For a depth, more calls of the method than the depth that did not end yet are such an exception. The measure of a `while`
has such a check at the start of each pass, against the pass before.

The declarations `!throws` and `throws` have the check of level 2 too. An exception that leaves the body or a `provides` of the method, and whose type
the declaration does not name, is a `DeclarationError` with the reason of the language. A full stack goes by.

Each other `declares` has no check, so it goes away: stock Julia makes other values than the language, so it can not check `!makes` and `makes`. A
`keeps` and a constant with a set of restrictions go away too, because only the compiler of the language checks them. The line of a function with a set, `keeps(area,
Algorithm)`, is `function area end` in Julia.

A `catch` of the program throws a `DeclarationError` again, so the run ends with the first one. Stock Julia runs a program of the language with these
checks, and `CompilerInJulia` runs the source of the compiler with them.
"""
function add_condition_checks(expression)
    expression isa Expr || return expression
    is_restriction_set(expression) && return nothing
    is_function_set(expression) && return Expr(:function, expression.args[2])
    Meta.isexpr(expression, :function) && length(expression.args) == 2 && return add_method_checks(expression)
    Meta.isexpr(expression, :call) && expression.args[1] === :maintains && return nothing     # stock Julia has no condition of a struct
    is_c_call(expression) && return add_c_call_check(Expr(expression.head, map(add_condition_checks, expression.args)...))
    is_print_call(expression) && return Expr(:call, GlobalRef(@__MODULE__, :print_values), string(expression.args[1]), map(add_condition_checks, expression.args)...)
    is_memory_call(expression) && return add_memory_check(Expr(expression.head, map(add_condition_checks, expression.args)...))
    is_task_call(expression) && return add_task_check(Expr(expression.head, map(add_condition_checks, expression.args)...))
    is_task_start(expression) && return add_start_check(Expr(expression.head, map(add_condition_checks, expression.args)...))
    is_value_read(expression) && return :($(GlobalRef(@__MODULE__, :read_value))($(add_condition_checks(expression.args[1]))))
    is_assignment(expression) && return Expr(expression.head, add_target_checks(expression.args[1]), add_condition_checks(expression.args[2]))
    is_scoped_read(expression) && return Expr(:call, GlobalRef(@__MODULE__, :read_scoped_value), expression.args[1])
    Meta.isexpr(expression, :try) && return pass_broken_declaration(Expr(:try, map(add_condition_checks, expression.args)...))
    return Expr(expression.head, map(add_condition_checks, expression.args)...)
end

"A `try` whose `catch` throws a broken declaration again. A `try` with only a `finally` has `false` in place of the `catch`."
function pass_broken_declaration(expression::Expr)
    body, name, block = expression.args
    block === false && return expression
    (name === false || is_unused_name(name)) && (name = gensym(:exception))
    return Expr(:try, body, name, Expr(:block, :($name isa $DeclarationError && rethrow()), block.args...), expression.args[4:end]...)
end

function add_method_checks(definition::Expr)
    head, body = definition.args
    place = findfirst(statement -> !(statement isa LineNumberNode || is_side_call(statement)), body.args)
    place = something(place, length(body.args) + 1)
    method = describe_method(head)
    rest = Expr(:block, map(statement -> add_condition_checks(add_loop_checks(statement, method)), body.args[place:end])...)
    side_statements = body.args[1:place-1]
    start = describe_active_declaration(head, side_statements)
    head, checked = add_writes_check(head, side_statements, add_measure_check(head, side_statements, add_checks_of_conditions(head, side_statements, rest)))
    return Expr(:function, head, add_declaration_scope(:ACTIVE_DECLARATION, start, checked))
end

"The body of a method with the checks of the conditions in its side statements. `rest` is the body after them."
function add_checks_of_conditions(head, side_statements, rest::Expr)
    conditions = filter(is_condition_call, side_statements)
    lines = filter(statement -> statement isa LineNumberNode, side_statements)
    isempty(conditions) && return Expr(:block, lines..., add_throws_check(head, side_statements, rest).args...)
    method = describe_method(head)
    checks = Any[]
    for condition in filter(condition -> condition.args[1] === :requires, conditions)
        text = sprint(Base.show_unquoted, condition.args[2])
        push!(checks, :($(condition.args[2]) || throw($ConditionError(:requires, nothing, $("the caller broke `$text` of `$method`")))))
    end
    result_conditions = filter(condition -> condition.args[1] === :provides, conditions)
    isempty(result_conditions) && return Expr(:block, checks..., add_throws_check(head, side_statements, rest).args...)
    result = gensym(:result)
    body = Any[:($result = (() -> $rest)())]
    for condition in result_conditions
        argument = condition.args[2]
        if Meta.isexpr(argument, :->)
            name, test = argument.args[1], last(filter(part -> !(part isa LineNumberNode), argument.args[2].args))
            # The value names a type as the language does, without the module of the program.
            reason = Expr(:string, "`$method` broke its `$(sprint(Base.show_unquoted, test))`, with $name = ",
                          :(repr($name; context = (:limit => true, :module => @__MODULE__))))
            push!(body, :(let $name = $result; $test || throw($ConditionError(:provides, $name, $reason)) end))
        else
            reason = "`$method` broke its `$(sprint(Base.show_unquoted, argument))`"
            push!(body, :($argument || throw($ConditionError(:provides, nothing, $reason))))
        end
    end
    push!(body, :(return $result))
    return Expr(:block, checks..., add_throws_check(head, side_statements, Expr(:block, body...)).args...)
end

"""
The body of a method, with each `provides`, behind the check of the exceptions that leave it. A method that declares neither `!throws` nor `throws`
stays as it is.
"""
function add_throws_check(head, side_statements, body::Expr)
    fact = find_declared_fact(side_statements, "!throws", "throws")
    fact === nothing && return body
    types = unique(fact.values)
    given = isempty(types) ? "" : "($(join((replace(string(type), ", " => ",") for type in types), ", ")))"
    start = "`$(describe_method(head))` declares `$(fact.word)$given`, and its run threw"
    exception = gensym(:exception)
    check = GlobalRef(@__MODULE__, :check_thrown_type)
    return Expr(:block, Expr(:try, body, exception, Expr(:block, :($check($exception, ($(types...),), $start, @__MODULE__)), :(rethrow()))))
end

"Whether an exception of stock Julia says that a run reached a limit, such as a full stack. A declaration says nothing about it."
is_run_limit(exception) = exception isa StackOverflowError

"End the run when an exception leaves a method whose declaration does not name its type. `start` is the start of the reason of the language."
function check_thrown_type(exception, types::Tuple, start::String, program_module::Module)
    (exception isa DeclarationError || is_run_limit(exception)) && return nothing
    any(type -> exception isa type, types) && return nothing
    throw(DeclarationError("$start `$(repr(typeof(exception); context = :module => program_module))`"))
end

"""
The facts that a method declares, in their order, from its side statements: the word of each fact, such as `"!writes"` or `"throws"`, and its values. A method
can have more than one `declares`, and each one can hold more than one fact.
"""
function list_declared_facts(side_statements)
    read_fact(fact) = (word = string(fact), values = Any[])
    read_fact(fact::Expr) = fact.args[1] === :! ? (word = "!$(fact.args[2])", values = Any[]) : (word = string(fact.args[1]), values = fact.args[2:end])
    return [read_fact(fact) for statement in side_statements if Meta.isexpr(statement, :call) && statement.args[1] === :declares for fact in statement.args[2:end]]
end

"The fact with one of the words that a method declares, or `nothing`."
function find_declared_fact(side_statements, words...)
    facts = list_declared_facts(side_statements)
    place = findfirst(fact -> fact.word in words, facts)
    return place === nothing ? nothing : facts[place]
end

is_condition_call(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides)
is_side_call(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides, :declares, :keeps)

"Whether an expression is the line of a function with its set, `keeps(area, Algorithm)`. The `keeps` of a method is a side statement, which goes away before."
is_function_set(expression) = Meta.isexpr(expression, :call) && expression.args[1] === :keeps

"Whether an expression is a constant with a set of restrictions, as `const Algorithm = restrictions(ends)`."
is_restriction_set(expression) = Meta.isexpr(expression, :const) && Meta.isexpr(expression.args[1], :(=)) &&
                                 Meta.isexpr(expression.args[1].args[2], :call) && expression.args[1].args[2].args[1] === :restrictions

"""
The start of the reason of a run that breaks the declaration `same_result` or `!outside_effect` of a method, as the language writes it, or "" when
the run does not check such a declaration: the method declares `outside_effect`, or it declares nothing about the two facts and is no test. A test has
no argument, and its name starts with `test_`.
"""
function describe_active_declaration(head, side_statements)
    words = [fact.word for fact in list_declared_facts(side_statements)]
    "outside_effect" in words && return ""
    method = describe_method(head)
    "same_result" in words && return "`$method` declares `same_result`, and its run called the function"
    "!outside_effect" in words && return "`$method` declares `!outside_effect`, and its run called the function"
    call = get_head_call(head)
    is_test = Meta.isexpr(call, :call) && length(call.args) == 1 && startswith(string(call.args[1]), "test_")
    is_test || return ""
    return "$TEST_START$method` has no effect outside of the program unless it declares `outside_effect`, and its run called the function"
end

"""
The body of a method in which its declaration is active. `scope` names the value of this module that holds the declaration. `start` is the start
of the reason, or "" for a method without a declaration that the run checks.
"""
function add_declaration_scope(scope::Symbol, start::String, body::Expr)
    isempty(start) && return body
    value = :($(GlobalRef(@__MODULE__, scope)) => $(scope === :ACTIVE_DECLARATION ? :($(GlobalRef(@__MODULE__, :choose_declaration))($start)) : start))
    return Expr(:block, Expr(:macrocall, GlobalRef(Base.ScopedValues, Symbol("@with")), nothing, value, body))
end

"""
The head and the body of a method with the check of what it declares to change. `body` has the checks of the conditions. A method that declares
neither `!writes` nor `writes` stays as it is. Each argument gets a name, because the check reads each argument that the declaration keeps.
The body runs as a function of its own, so that a `return` in it gives its value to the check.
"""
function add_writes_check(head, side_statements, body::Expr)
    fact = find_declared_fact(side_statements, "!writes", "writes")
    fact === nothing && return head, body
    method = describe_method(head)
    (; word, values) = fact
    declared = filter(value -> value isa Symbol, values)
    fields = [Expr(:tuple, value.args[1], value.args[2]) for value in values if Meta.isexpr(value, :.)]
    head, arguments = name_each_argument(head)
    skipped, reached, result = gensym(:skipped), gensym(:reached), gensym(:result)
    compute = GlobalRef(@__MODULE__, :compute_content)
    starts, ends = Any[], Any[]
    for (name, shown) in arguments
        name in declared && continue
        kept, number = gensym(:kept), gensym(:number)
        reason = "`$method` declares `$word`, and its run changed $shown"
        word == "writes" && (reason *= " at a place that the declaration does not name")
        push!(starts, :($kept = $name), :($number = $compute($kept, $skipped, $reached)))
        push!(ends, :($number == 0 || $compute($kept, $skipped, $(GlobalRef(@__MODULE__, :NO_OBJECTS))) == $number || throw($DeclarationError($reason))))
    end
    checked = Expr(:block, :($skipped = ($(fields...),)),
                   :($reached = $(GlobalRef(@__MODULE__, :find_declared_objects))(($(declared...),), $skipped)), starts...,
                   :($result = (() -> $body)()), ends..., :(return $result))
    start = "`$method` declares `$word`, and its run changed the memory of the run with"
    return head, add_declaration_scope(:ACTIVE_WRITES_DECLARATION, start, checked)
end

"""
The body of a method with the check of its measure or of its depth. `body` has the checks of the conditions, which run after this check. A method
that does not declare `ends` stays as it is.
"""
function add_measure_check(head, side_statements, body::Expr)
    fact = find_declared_fact(side_statements, "ends")
    fact === nothing && return body
    value = only(fact.values)
    measures = gensym(:measures)
    types = Expr(:tuple, (:($(Expr(:isdefined, name)) ? $name : nothing) for name in list_type_parameters(head))...)
    check = :($measures = $(GlobalRef(@__MODULE__, :check_measure))($(describe_method(head)), $types, $(value.args[2])))
    if value.args[1] === :depth
        text = sprint(Base.show_unquoted, value.args[2])
        check = :($measures = $(GlobalRef(@__MODULE__, :check_depth))($(describe_method(head)), $types, $text, $(value.args[2])))
    end
    scope = :($(GlobalRef(@__MODULE__, :ACTIVE_MEASURES)) => $measures)
    return Expr(:block, check, Expr(:macrocall, GlobalRef(Base.ScopedValues, Symbol("@with")), nothing, scope, body))
end

"""
An expression of the body of a method with the check of the measure of each `while` in it. A `while` has a measure when its body starts with a
`declares`. The limit is the largest value that the next measure can have: the largest `Int` before the first pass, and then the measure of
the pass before minus 1.
"""
function add_loop_checks(expression, method::String)
    expression isa Expr || return expression
    parts = Any[add_loop_checks(part, method) for part in expression.args]
    expression.head === :while || return Expr(expression.head, parts...)
    statements = parts[2].args
    place = findfirst(statement -> !(statement isa LineNumberNode), statements)
    place !== nothing && is_side_call(statements[place]) || return Expr(:while, parts...)
    measure = only(only(list_declared_facts(statements[place:place])).values).args[2]
    limit = gensym(:limit)
    text = sprint(Base.show_unquoted, measure)
    check = :($limit = $(GlobalRef(@__MODULE__, :check_loop_measure))($method, $text, $measure, $limit))
    return Expr(:block, :($limit = typemax(Int)), Expr(:while, parts[1], Expr(:block, statements[1:place-1]..., check, statements[place+1:end]...)))
end

"The limit of the next measure of a loop. The run ends when the measure is above its limit, and when it is less than 0."
function check_loop_measure(method::String, text::String, measure::Int, limit::Int)
    start = "`$method` declares `ends` for a `while`, and its measure `$text` is"
    measure <= limit || throw(DeclarationError("$start not smaller than at the pass before"))
    measure >= 0 || throw(DeclarationError("$start less than 0"))
    return measure - 1
end

"""
The measures that are active in a call of a method with a measure. The run ends when the measure breaks the declaration `ends` of the method. `types` has the
types that the call gives to the type parameters of the method: with other types, it is another method here, as each exact code of the compiler is.
"""
function check_measure(method::String, types::Tuple, measure::Int)
    measures = ACTIVE_MEASURES[]
    outer = get(measures, (method, types), nothing)
    outer === nothing || measure < outer ||
        throw(DeclarationError("`$method` declares `ends`, and its measure is not smaller than the measure of the call of `$method` that it runs in"))
    measure >= 0 || throw(DeclarationError("`$method` declares `ends`, and its measure is less than 0"))
    return Base.ImmutableDict(measures, (method, types) => measure)
end

"""
The measures that are active in a call of a method with a depth, whose text is `text`. The run ends when no call of the method with these types of its type
parameters can wait any more.
"""
function check_depth(method::String, types::Tuple, text::String, depth::Int)
    measures = ACTIVE_MEASURES[]
    rest = get(measures, (method, types), depth + 1) - 1
    rest > 0 || throw(DeclarationError("`$method` declares `ends`, and more calls of it than its depth `$text` wait inside each other"))
    return Base.ImmutableDict(measures, (method, types) => rest)
end

"""
The head of a method in which each argument has a name that a check can read, and for each argument, in the order of the language, its name and how a
reason names it: "the argument `shapes`", or "the argument 2" for an argument without a name or with a name such as `_`.
"""
function name_each_argument(head)
    if has_call_inside(head)
        call, arguments = name_each_argument(head.args[1])
        return Expr(head.head, call, head.args[2:end]...), arguments
    end
    arguments = Tuple{Symbol,String}[]
    named = map(enumerate(head.args[2:end])) do (place, argument)
        Meta.isexpr(argument, :parameters) && return argument
        # The last argument can take each number of values, as in `shapes::Shape...`.
        is_repeated = Meta.isexpr(argument, :...)
        single = is_repeated ? argument.args[1] : argument
        if Meta.isexpr(single, :(::)) && length(single.args) == 1
            name = gensym(:argument)
            push!(arguments, (name, "the argument $place"))
            named = Expr(:(::), name, single.args[1])
            return is_repeated ? Expr(:..., named) : named
        end
        name = get_argument_name(argument)
        if is_unused_name(name)
            name = gensym(:argument)
            push!(arguments, (name, "the argument $place"))
            return replace_argument_name(argument, name)
        end
        push!(arguments, (name, "the argument `$name`"))
        return argument
    end
    for group in head.args[2:end], keyword in (Meta.isexpr(group, :parameters) ? group.args : ())
        name = get_argument_name(keyword)
        is_unused_name(name) || push!(arguments, (name, "the argument `$name`"))
    end
    return Expr(:call, head.args[1], named...), arguments
end

function get_argument_name(argument)
    (Meta.isexpr(argument, :kw) || Meta.isexpr(argument, :...)) && return get_argument_name(argument.args[1])
    Meta.isexpr(argument, :(::)) && return argument.args[1]
    return argument
end

"The argument `argument` with the name `name`. Its type, its default value and its `...` stay."
replace_argument_name(argument, name::Symbol) = argument isa Expr ? Expr(argument.head, replace_argument_name(argument.args[1], name), argument.args[2:end]...) : name

"Whether stock Julia lets no code read the name, because it has only the letter `_`."
is_unused_name(name) = name isa Symbol && all(==('_'), string(name))

"The objects of a walk that found none."
const NO_OBJECTS = IdDict{Any,Int}()

"What a value of an open type holds, when it is a struct that can not change. The walk of a content reads it when its turn comes."
struct ContentBox
    value::Any
end

"""
The walk of the content of a value, as the run process of the language makes it for a method that declares what it changes. An array and a struct
that can change is an object: it has the number of its place in the order in which the walk finds the objects. Each other value has only its
content. A search for free memory can make a weak reference empty at each moment, so only the walk of a declared argument follows a `WeakRef`.
"""
mutable struct ContentWalk
    objects::IdDict{Any,Int}
    parts::Vector{Any}                  # what the walk still reads, in the order in which it found it
    skipped::Tuple                      # pairs of a type and the name of a field that the walk does not read
    follows_weak_references::Bool
    number::UInt
end

ContentWalk(skipped::Tuple, follows_weak_references::Bool) = ContentWalk(IdDict{Any,Int}(), Any[], skipped, follows_weak_references, UInt(0))

"Whether a value is an array or a struct that can change. Julia says that a text and a type can change, but the language does not."
is_content_object(value) = value isa Union{Array,GenericMemory} || (ismutable(value) && !(value isa Union{String,Symbol,Type,Module}))

"Whether `objectid` of a value gives a number to an array or to a struct that can change: the value is one, or a struct that holds one."
function has_content_object(value)
    is_content_object(value) && return true
    value isa Union{String,Symbol,Type,Module} && return false
    return any(index -> isdefined(value, index) && has_content_object(getfield(value, index)), 1:nfields(value))
end

function mix_content!(walk::ContentWalk, bits)
    walk.number = hash(bits, walk.number)
    return nothing
end

"""
Mix a value into the number of a walk. An object gives its number in the order of the walk, and the walk reads its content later. `is_inline`
says that the place of the value has an exact type; else a struct that can not change waits for its turn, so a long chain of them needs no deep
stack.
"""
function mix_content_value!(walk::ContentWalk, value, is_inline::Bool)
    mix_content!(walk, objectid(typeof(value)))
    if is_content_object(value)
        number = get!(walk.objects, value) do
            push!(walk.parts, value)
            length(walk.objects) + 1
        end
        mix_content!(walk, number)
    elseif value isa Union{String,Symbol}
        mix_content!(walk, value)
    elseif value isa Union{Type,Module} || isprimitivetype(typeof(value))
        mix_content!(walk, objectid(value))
    elseif nfields(value) > 0
        is_inline ? read_content_fields!(walk, value) : push!(walk.parts, ContentBox(value))
    end
    return nothing
end

function read_content_fields!(walk::ContentWalk, value)
    value isa WeakRef && !walk.follows_weak_references && return nothing
    # The language has three fields of a task. The other fields of Julia lead to its scheduler, and from there to most of its memory.
    value isa Task && return foreach(name -> mix_content_value!(walk, getproperty(value, name), false), (:state, :result, :exception))
    type = typeof(value)
    for index in 1:nfields(value)
        is_skipped = any(pair -> value isa pair[1] && fieldname(type, index) === pair[2], walk.skipped)
        if is_skipped && ismutable(value)
            continue
        elseif isdefined(value, index)
            mix_content_value!(walk, getfield(value, index), isconcretetype(fieldtype(type, index)))
        else
            mix_content!(walk, 0)
        end
    end
end

"Read a value and each value that it reaches into a walk."
function walk_content!(walk::ContentWalk, value)
    empty!(walk.parts)
    mix_content_value!(walk, value, true)
    index = 0
    while index < length(walk.parts)
        index += 1
        part = walk.parts[index]
        if part isa ContentBox
            read_content_fields!(walk, part.value)
        elseif part isa Union{Array,GenericMemory}
            mix_content!(walk, length(part))
            is_inline = isconcretetype(eltype(part))
            for place in eachindex(part)
                isassigned(part, place) ? mix_content_value!(walk, part[place], is_inline) : mix_content!(walk, 0)
            end
        else
            read_content_fields!(walk, part)
        end
    end
    return walk
end

"The objects that the arguments which a declaration names reach, without the fields that it names."
function find_declared_objects(values::Tuple, skipped::Tuple)
    walk = ContentWalk(skipped, true)
    foreach(value -> walk_content!(walk, value), values)
    return walk.objects
end

"""
A number of the content of a value and of each value that it reaches, without the fields of `skipped`. The number is 0 when the value reaches
one of the objects of `declared`, and it is not 0 in each other case.
"""
function compute_content(value, skipped::Tuple, declared::IdDict{Any,Int})
    walk = walk_content!(ContentWalk(skipped, false), value)
    any(object -> haskey(declared, object), keys(walk.objects)) && return UInt(0)
    return walk.number == 0 ? UInt(1) : walk.number
end

"The name of a function of the language that changes the memory of the run or uses the memory of C, as a reason shows it, or `nothing`."
function find_memory_function(name)
    name in (:fix_address!, :free_address!, :objectid, :unsafe_load, :unsafe_store!, :unsafe_string) && return string(name)
    name == :(GC.gc) && return "GC.gc"
    return nothing
end

"Whether an expression is a call of a function that changes the memory of the run or uses the memory of C, with plain arguments."
function is_memory_call(expression)
    Meta.isexpr(expression, :call) && find_memory_function(expression.args[1]) !== nothing || return false
    return !any(argument -> argument isa Expr && argument.head in (:kw, :parameters, :...), expression.args[2:end])
end

"""
A call of a function that changes the memory of the run or uses the memory of C behind its check: the call breaks the declaration `!writes` or `writes` that is
active. `objectid` changes this memory only for a value that can change, and it then breaks an active `same_result` too. `unsafe_store!` changes the
memory of C, so it breaks the declaration `!outside_effect` too. `unsafe_load` and `unsafe_string` change nothing, and they break only `same_result`.
"""
function add_memory_check(call::Expr)
    name = find_memory_function(call.args[1])
    values = [gensym(:value) for _ in call.args[2:end]]
    check = :($(GlobalRef(@__MODULE__, :check_memory_change))($name))
    if name == "objectid" && length(values) == 1
        check = :($(GlobalRef(@__MODULE__, :has_content_object))($(only(values))) && $check)
    elseif name in ("unsafe_load", "unsafe_string")
        check = :($(GlobalRef(@__MODULE__, :check_same_result))($name))
    elseif name == "unsafe_store!"
        check = Expr(:block, :($(GlobalRef(@__MODULE__, :check_active_declaration))($name)), check)
    end
    assignments = [:($value = $argument) for (value, argument) in zip(values, call.args[2:end])]
    return Expr(:let, Expr(:block, assignments...), Expr(:block, check, Expr(:call, call.args[1], values...)))
end

"""
End the run when a declaration `!writes` or `writes` is active, and for `objectid` when a declaration `same_result` is active, with the reason of
the language. `function_name` is the function that the run calls.
"""
function check_memory_change(function_name::String)
    start = ACTIVE_WRITES_DECLARATION[]
    isempty(start) || throw(DeclarationError("$start `$function_name`"))
    function_name == "objectid" && check_same_result(function_name)
    return nothing
end

"End the run when a declaration `same_result` is active, with the reason of the language. `function_name` is the function that the run calls."
function check_same_result(function_name::String)
    start = ACTIVE_DECLARATION[]
    is_same_result(start) && throw(DeclarationError("$start `$function_name`"))
    return nothing
end

"Whether an expression is a call of a function of the tasks that changes the memory of the run. `fetch` waits as `wait` does."
is_task_call(expression) = Meta.isexpr(expression, :call) && expression.args[1] in (:schedule, :yield, :wait, :fetch, :notify)
is_task_start(expression) = Meta.isexpr(expression, :macrocall) && expression.args[1] === Symbol("@async") || Meta.isexpr(expression, :call, 2) && expression.args[1] === :Task

"""
`Task(f)` and `@async value` whose function runs without the measures of the method that makes the task: the task is no part of the recursion of this
method. An `@async` also puts the task into the line, which changes the memory of the run.
"""
function add_start_check(start::Expr)
    run_without_measures = GlobalRef(@__MODULE__, :run_without_measures)
    start.head === :call && return :(let action = $(start.args[2]); Task(() -> $run_without_measures(action)); end)
    body = Expr(:call, run_without_measures, Expr(:->, Expr(:tuple), start.args[end]))
    return Expr(:block, :($(GlobalRef(@__MODULE__, :check_memory_change))("schedule")), Expr(:macrocall, start.args[1:end-1]..., body))
end

run_without_measures(action) = Base.ScopedValues.with(action, ACTIVE_MEASURES => Base.ImmutableDict{Tuple{String,Tuple},Int}())

"A call of a function of the tasks that goes to `call_task_function`. Keywords behind a `;` stay the first part of the call."
function add_task_check(call::Expr)
    is_first(argument) = Meta.isexpr(argument, :parameters)
    values = call.args[2:end]
    return Expr(:call, GlobalRef(@__MODULE__, :call_task_function), filter(is_first, values)..., call.args[1], filter(!is_first, values)...)
end

"""
Call a function of the tasks behind its check. A method of the program, such as `Base.wait(event::Event)`, has no check. What a wait gives depends on
the other tasks, so it breaks an active `same_result` too.
"""
function call_task_function(task_function, values...; keywords...)
    if task_function in (schedule, yield, wait, fetch, notify) && (isempty(values) || values[1] isa Union{Task,Base.Condition})
        name = task_function === fetch ? "wait" : string(nameof(task_function))
        check_memory_change(name)
        name in ("wait", "yield") && is_same_result(ACTIVE_DECLARATION[]) && throw(DeclarationError("$(ACTIVE_DECLARATION[]) `$name`"))
    end
    return task_function(values...; keywords...)
end

"Whether an expression is `name[]`, which can be the read of a scoped value."
is_scoped_read(expression) = Meta.isexpr(expression, :ref, 1) && expression.args[1] isa Symbol

"The value of `name[]`. The value of a scoped value is no part of the arguments of a method, so its read breaks an active `same_result`."
function read_scoped_value(value)
    value isa Base.ScopedValues.ScopedValue && is_same_result(ACTIVE_DECLARATION[]) && throw(DeclarationError("$(ACTIVE_DECLARATION[]) `getindex(ScopedValue)`"))
    return value[]
end

"Whether an expression reads a field with the name `value`, which can be that of a `WeakRef`."
is_value_read(expression) = Meta.isexpr(expression, :., 2) && expression.args[2] == QuoteNode(:value)
is_assignment(expression) = length(expression.args) == 2 && endswith(string(expression.head), "=")

"The left side of an assignment with its checks. A field that gets a value is no read, also in a tuple of places."
function add_target_checks(target)
    is_scoped_read(target) && return target
    is_value_read(target) && return Expr(:., add_condition_checks(target.args[1]), target.args[2])
    Meta.isexpr(target, :tuple) && return Expr(:tuple, map(add_target_checks, target.args)...)
    return add_condition_checks(target)
end

"The field `value` of an object. A search for free memory can make a `WeakRef` empty, so its value breaks an active `same_result`."
function read_value(object)
    object isa WeakRef && is_same_result(ACTIVE_DECLARATION[]) && throw(DeclarationError("$(ACTIVE_DECLARATION[]) `getproperty(WeakRef, :value)`"))
    return object.value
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

"Whether an expression is a call of `print` or `println`."
is_print_call(expression) = Meta.isexpr(expression, :call) && expression.args[1] in (:print, :println)

"Print some values with the function `name`. The check comes after the values, as in the language. It ends the run when the declaration of a method is active."
function print_values(name::String, print_function, values...)
    startswith(ACTIVE_DECLARATION[], TEST_START) || check_active_declaration(name)
    return print_function(values...)
end

"The start of the reason of a test without a statement about its effect. Such a test can print."
const TEST_START = "the test `"

"""
The declaration that is active in a method, from the start of its own reason. A `same_result` that is active before stays, but for one of its own. In a test
without a statement, each declaration of a method that is active before stays, because it is the stronger one.
"""
function choose_declaration(start::String)
    active = ACTIVE_DECLARATION[]
    startswith(start, TEST_START) && return isempty(active) || startswith(active, TEST_START) ? start : active
    return is_same_result(active) && !is_same_result(start) ? active : start
end

"Whether the start of a reason is that of a method that declares `same_result`."
is_same_result(start::String) = contains(start, "` declares `same_result`, ")

"End the run when a declaration `!outside_effect` or `same_result` is active, with the reason of the language. `function_name` is the C function that the run calls."
function check_active_declaration(function_name::String)
    start = ACTIVE_DECLARATION[]
    isempty(start) || throw(DeclarationError("$start `$function_name`"))
    return nothing
end

"The call in the head of a method, without its written result type and without its type parameters, which stand after `where`."
get_head_call(head) = has_call_inside(head) ? get_head_call(head.args[1]) : head
has_call_inside(head) = Meta.isexpr(head, (:(::), :where))

"The names of the type parameters in the head of a method, such as `T` of `f(value::T) where {T<:Shape}`."
function list_type_parameters(head)
    has_call_inside(head) || return Symbol[]
    names = head.head === :where ? [parameter isa Symbol ? parameter : parameter.args[1] for parameter in head.args[2:end]] : Symbol[]
    return [names; list_type_parameters(head.args[1])]
end

"""
The name of a method as the language shows it: `get_share(Int, Int)`. The language writes no space between the types of a union. The keywords of a
method are no part of its name. A function without a name, such as `function (count::Int) … end`, has only its arguments: `(Int)`.
"""
function describe_method(head)
    call = get_head_call(head)
    name, values = Meta.isexpr(call, :call) ? (call.args[1], call.args[2:end]) : ("", call.args)
    arguments = filter(argument -> !Meta.isexpr(argument, :parameters), values)
    return "$name($(join(map(describe_argument_type, arguments), ", ")))"
end

function describe_argument_type(argument)
    Meta.isexpr(argument, :...) && return "Vararg{$(describe_argument_type(argument.args[1]))}"
    return Meta.isexpr(argument, :(::)) ? replace(string(last(argument.args)), ", " => ",") : "Any"
end
