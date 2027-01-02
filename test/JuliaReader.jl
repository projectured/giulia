"""
Reads a text with the parser of Julia, and says which definitions of the language it holds. It knows only the syntax. The new reader
can reject more, such as a read of a variable without a value.

Both readers give their trees as texts here, such as `(function f ((x Int)) Int (return (+ x 1)))`.
"""
module JuliaReader

# The compiler as the module around this one sees it. The folder `comparison` has another module of this name.
import ..Compiler
using Base.JuliaSyntax: JuliaSyntax, @K_str, @KSet_str

"What stands before the one statement of a method without `function`."
const VALUE_MARK = "=value"

"The text holds something that is not in the language."
struct NotInLanguageException <: Exception end

reject() = throw(NotInLanguageException())
check(is_allowed) = is_allowed || reject()
join_parts(parts...) = string("(", join(parts, ' '), ")")
is_line(value) = value isa LineNumberNode
get_parts(block) = filter(!is_line, block.args)

# The names of the types of C and `UInt`, and the types that they mean in the language.
const C_TYPES = Dict(name => (type = getfield(Base, name); type === Int ? "Int" : string(type))
                     for name in (:Cint, :Cuint, :Cshort, :Cushort, :Clong, :Culong, :Clonglong, :Culonglong, :Cchar, :Cuchar, :Csize_t, :Cssize_t, :Cfloat, :Cdouble, :UInt))

"The definitions of a text, or `nothing` when the text holds anything else."
function describe_definitions(text::String; has_values = false, has_run_braces = false)
    HAS_VALUES[] = has_values
    HAS_RUN_BRACES[] = has_run_braces
    try
        definitions = map(write_long_forms ∘ remove_method_marks ∘ remove_description, collect_definitions(Meta.parseall(mark_local_functions(text))))
        check(!any(has_end_without_index, definitions))
        return map(definition -> number_kept_values(replace(describe_definition(definition; has_values), LOCAL_MARK => "")), mapreduce(split_struct, vcat, definitions; init = []))
    catch exception
        exception isa NotInLanguageException && return nothing
        # The parser of Julia stops with such errors for some wrong texts, such as `.:=`.
        exception isa Union{BoundsError,MethodError,AssertionError,ErrorException,Meta.ParseError} && return nothing
        rethrow()
    end
end

"""
A description whose kept values have their numbers in the order of the description. A reader can meet them in another order: it reads the second loop of a list from a rule before the
first one, or behind it.
"""
function number_kept_values(description)
    numbers = Dict{String,Int}()
    return replace(description, r"(?<=\(kept )\d+" => number -> string(get!(numbers, number, length(numbers) + 1)))
end

"The same for the code of a `quote`, which counts its kept values for itself. Their other name keeps them apart from those of the code around the `quote`."
number_quoted_values(description) = replace(number_kept_values(description), "(kept " => "(quoted ")

"The definitions of a text. Those with a `;` between them are a list in the list."
collect_definitions(expression) = Meta.isexpr(expression, :toplevel) ? mapreduce(collect_definitions, vcat, get_parts(expression); init = []) : [expression]

"""
A definition without the text above it. The text holds no value. Julia takes a call behind a text as a signature and does not run it, so the condition of a
struct has no text, and neither has a line with `precompile`.
"""
function remove_description(expression)
    Meta.isexpr(expression, :macrocall, 4) && expression.args[1] == GlobalRef(Core, Symbol("@doc")) || return expression
    check(expression.args[3] isa String && !Meta.isexpr(expression.args[4], :macrocall, 4) && !(Meta.isexpr(expression.args[4], :call) && expression.args[4].args[1] in (:maintains, :precompile)))
    return expression.args[4]
end

const PROPAGATE_MARK = Expr(:., :Base, QuoteNode(Symbol("@propagate_inbounds")))

"A method without the mark before it and without those at its arguments, and a struct with such methods in it. Each other definition stays."
function remove_method_marks(definition)
    if Meta.isexpr(definition, :struct, 3)
        is_mutable, head, block = definition.args
        parts = map(remove_method_marks, block.args)
        check(!any(is_marked_value, parts))
        return Expr(:struct, is_mutable, head, Expr(:block, parts...))
    elseif Meta.isexpr(definition, :global, 1)
        return Expr(:global, remove_method_marks(definition.args[1]))
    end
    is_marked = Meta.isexpr(definition, :macrocall, 3) && definition.args[1] in (Symbol("@inline"), PROPAGATE_MARK) && is_unmarked_method(definition.args[3])
    method = is_marked ? definition.args[3] : definition
    # No other mark stands before a definition at the top level or in a struct.
    check(!is_marked_value(method))
    Meta.isexpr(method, :macrocall, 3) && find_noinline_method(method) !== nothing && return Expr(:macrocall, method.args[1], method.args[2], remove_method_marks(method.args[3]))
    Meta.isexpr(method, :macro, 2) && return Expr(:macro, remove_argument_marks(method.args[1]), method.args[2])
    return is_unmarked_method(method) ? Expr(method.head, remove_argument_marks(method.args[1]), method.args[2]) : method
end

is_unmarked_method(expression) = is_short_method(expression) || Meta.isexpr(expression, :function, 2) && is_call_definition(first(split_where(expression.args[1])))

"The signature of a method without `@nospecialize` before its arguments. In the parentheses of the mark, a value of an argument that a call can leave out is an assignment."
function remove_argument_marks(signature)
    Meta.isexpr(signature, (:where, :(::))) && return Expr(signature.head, remove_argument_marks(signature.args[1]), signature.args[2:end]...)
    Meta.isexpr(signature, :call) || return signature
    arguments = map(signature.args[2:end]) do argument
        Meta.isexpr(argument, :macrocall, 3) && argument.args[1] === Symbol("@nospecialize") || return argument
        return Meta.isexpr(argument.args[3], :(=)) ? Expr(:kw, argument.args[3].args...) : argument.args[3]
    end
    return Expr(:call, signature.args[1], arguments...)
end

is_marked_value(value) = Meta.isexpr(value, :macrocall, 3) && value.args[1] in (Symbol("@inline"), Symbol("@inbounds"))

"Whether an argument of a method or of a closure starts with `@inline` or `@inbounds`. The arguments of `(x; y) -> x` are a block. A default value can start with a mark."
has_marked_argument(signature) = is_marked_value(signature) || Meta.isexpr(signature, :kw) && has_marked_argument(signature.args[1]) ||
                                 Meta.isexpr(signature, (:where, :(::), :call, :tuple, :parameters, :block)) && any(has_marked_argument, signature.args)

"The loop behind `@simd` and `@simd ivdep`. Julia takes one name and no `break` or `continue` there."
function find_simd_loop(args)
    loop = args[end]
    check(length(args) == 3 || length(args) == 4 && args[3] === :ivdep)
    check(Meta.isexpr(loop, :for, 2) && Meta.isexpr(loop.args[1], :(=), 2) && loop.args[1].args[1] isa Symbol && !has_break_or_continue(loop))
    return loop
end

has_break_or_continue(value) = Meta.isexpr(value, (:break, :continue)) || value isa Expr && value.head !== :quote && any(has_break_or_continue, value.args)

"The fields and the methods in a struct without the texts above them. Julia has such a text as a value of its own before the field."
function remove_field_descriptions(parts)
    check(all(index -> !(parts[index] isa String) || index < length(parts) && !(parts[index+1] isa String), eachindex(parts)))
    return filter(part -> !(part isa String), parts)
end

# The signs of an update such as `x += 1`, and the operator of each one.
const UPDATES = Dict(Symbol(sign, "=") => sign for sign in (:+, :-, :*, :/, ://, :\, :^, :%, :÷, :|, :&, :⊻, :<<, :>>, :>>>))

"How many variables of `keep_value` the definition has that `write_long_forms` writes."
const KEPT_COUNT = Ref(0)

"A definition with the long form of each short one, such as `x = x + 1` for `x += 1`, as the compiler has it in its tree."
write_long_forms(definition) = (KEPT_COUNT[] = 0; write_long_form(definition))

write_long_form(value) = value

"The signs that are one letter."
const LETTER_SIGNS = Dict(:≤ => :<=, :≥ => :>=, :≠ => :!=)

"The comparisons of a chain such as `a < b < c`, as `a < b && b < c`. The values get their numbers in the order of the compiler."
function write_long_chain(args)
    check(!any(operator -> startswith(string(operator), "."), args[2:2:end]))
    compare(operator, left, right) = haskey(LETTER_SIGNS, operator) ? Expr(:call, LETTER_SIGNS[operator], left, right) : operator in (:<:, :>:) ? Expr(operator, left, right) : Expr(:call, operator, left, right)
    left, middle = write_long_form(args[1]), write_long_form(args[3])
    comparisons = []
    for index in 4:2:length(args)
        right = write_long_form(args[index+1])
        first_use = keep_value(middle)
        push!(comparisons, compare(args[index-2], left, first_use))
        left, middle = get_kept_value(first_use), right
    end
    return foldr((first, rest) -> Expr(:&&, first, rest), [comparisons; compare(args[end-1], left, middle)])
end

"A loop with more than one variable as a loop in a loop, where each `break` has the count of the loops that it leaves."
function write_long_loop(heads, block)
    heads = map(write_long_form, heads)
    check(!has_made_statement(block))
    inner_block = write_long_form(count_breaks(block, length(heads)))
    return foldr((head, inner) -> Expr(:for, head, Meta.isexpr(inner, :for) ? Expr(:block, inner) : inner), heads; init = inner_block)
end

"""
Whether a statement of a loop comes from a macro, which can make a `break`. The last part of a guard is a statement, and that of an `&&` in a value is none. A struct in the
call of a macro has fields and constructors, and no statement of the loop. A list from a rule has loops of its own, and a rule without brackets has only the items of its first `for`
outside of its functions.
"""
function has_made_statement(node)
    node isa Expr && !(node.head in (:for, :while, :->, :function, :do, :quote, :struct, :comprehension, :typed_comprehension)) && !is_short_method(node) || return false
    node.head === :generator && return has_made_statement(Meta.isexpr(node.args[2], :filter) ? node.args[2].args[2] : node.args[2])
    # The parser of Julia puts the test of an `elseif` into a block.
    Meta.isexpr(node, :elseif) && Meta.isexpr(node.args[1], :block) && return any(has_made_statement, [get_parts(node.args[1]); node.args[2:end]])
    ends_with_macro(part) = is_macro_call(part) || Meta.isexpr(part, (:&&, :||)) && ends_with_macro(part.args[2])
    return node.head === :block && any(part -> Meta.isexpr(part, VALUE_HEAD) || ends_with_macro(part), node.args) || any(has_made_statement, node.args)
end

function count_breaks(node, count)
    Meta.isexpr(node, :break) && return Expr(:break, count)
    node isa Expr && !(node.head in (:for, :while, :->, :function, :do, :quote)) && !is_short_method(node) || return node
    return Expr(node.head, map(part -> count_breaks(part, count), node.args)...)
end

"The call without the dot of `f.(x)`, `a .+ b` or `.-a`, or `nothing` for another form."
function find_dotted_call(expression)
    (; head, args) = expression
    sign = string(head)
    if startswith(sign, ".") && endswith(sign, "=") && length(args) == 2 && !(head in (:.==, :.!=, :.<=, :.>=))
        # `a .+= b` has the tree of `a .= a .+ b`.
        head === :.= && return Expr(:call, :(=), args...)
        first_place, second_place = keep_place(args[1])
        return Expr(:call, :(=), first_place, Expr(:call, Symbol(sign[1:prevind(sign, end)]), second_place, args[2]))
    end
    head === :. && length(args) == 2 && Meta.isexpr(args[2], :tuple) && return Expr(:call, args[1], args[2].args...)
    head === :call && args[1] isa Symbol || return nothing
    sign = string(args[1])
    startswith(sign, ".") && sign != "." && !startswith(sign, "..") || return nothing
    called = Symbol(sign[2:end])
    # `<:(a, b)` and `&(a)` have heads of their own in the tree of Julia.
    return called === :<: || called === :& && length(args) == 2 ? Expr(called, args[2:end]...) : Expr(:call, called, args[2:end]...)
end

function write_long_form(expression::Expr)
    (; head, args) = expression
    dotted_call = find_dotted_call(expression)
    dotted_call === nothing || return Expr(:dotted, write_long_form(dotted_call))
    if head === :macrocall && is_marked_value(expression)
        check(!Meta.isexpr(args[3], (:const, :abstract, :primitive, :struct)) && !(args[3] isa Symbol) && !Meta.isexpr(args[3], VALUE_HEAD) && !is_marked_value(args[3]) && !is_async(args[3]))
        return write_long_form(args[3])
    end
    head === :macrocall && args[1] === Symbol("@simd") && return write_long_form(find_simd_loop(args))
    is_atomic_use(expression) && return write_atomic_form(expression)
    head in (:(=), keys(UPDATES)...) && check(!is_marked_value(args[1]) && !is_atomic_use(args[1]))
    (head in (:->, :function) || is_short_method(expression)) && check(!has_marked_argument(args[1]))
    # Behind a mark, `x = 1` is an assignment, and no value of a call or of a tuple. An update in the parentheses of a mark is a value there.
    # An atomic one can be a part of an operation, because a call of an operator by its name is seldom.
    is_operation = head === :call && args[1] isa Symbol && Base.isoperator(args[1])
    head in (:call, :tuple, :parameters) && check(!any(part -> is_marked_value(part) && Meta.isexpr(last(part.args), :(=)) || !is_operation && is_atomic_use(part) && Meta.isexpr(last(part.args), (:(=), keys(UPDATES)...)), args))
    head === :comparison && return write_long_chain(args)
    # `let x += 1` and `local x += 1` make no variable.
    head in (:let, :local) && check(!any(part -> Meta.isexpr(part, keys(UPDATES)), Meta.isexpr(args[1], :block) ? args[1].args : args))
    head === :for && Meta.isexpr(args[1], :block) && return write_long_loop(args[1].args, args[2])
    head === :call && length(args) == 3 && haskey(LETTER_SIGNS, args[1]) && return Expr(:call, LETTER_SIGNS[args[1]], map(write_long_form, args[2:3])...)
    head === :quote && return write_long_quote(expression)
    # In a call, a tuple or a matrix, `x = 1` gives a name to a value, and `x += 1` is a value.
    is_call = head in (:call, :tuple, :parameters, :hcat, :vcat, :row, :typed_hcat, :typed_vcat)
    is_value(part) = Meta.isexpr(part, keys(UPDATES)) || is_marked_value(part) && Meta.isexpr(last(part.args), keys(UPDATES)) || is_atomic_use(part) && Meta.isexpr(last(part.args), (:(=), keys(UPDATES)...))
    changed = map_parts(part -> is_call && is_value(part) ? Expr(:enclosed, write_long_form(part)) : write_long_form(part), expression)
    haskey(UPDATES, head) || return changed
    place, value = changed.args
    check(!Meta.isexpr(place, VALUE_HEAD))
    place isa Symbol || Meta.isexpr(place, (:ref, :.)) || return changed
    first_place, second_place = keep_place(place)
    # The object of a field runs before the value, and that of an element after it.
    new_place, old_value = Meta.isexpr(place, :.) ? (first_place, second_place) : (second_place, first_place)
    return Expr(:(=), new_place, Expr(:call, UPDATES[head], old_value, value))
end

is_atomic_use(value) = (Meta.isexpr(value, :macrocall, 3) || Meta.isexpr(value, :macrocall, 4) && value.args[3] isa QuoteNode) && value.args[1] in (Symbol("@atomic"), Symbol("@atomicswap"))

const READ_ORDERS = (:unordered, :monotonic, :acquire, :sequentially_consistent)
const WRITE_ORDERS = (:unordered, :monotonic, :release, :sequentially_consistent)
const UPDATE_ORDERS = (:monotonic, :acquire, :release, :acquire_release, :sequentially_consistent)

"""
The field, its read or its write behind an `@atomic`. `Expr(:atomic_field, field)` is a field of a struct, `Expr(:atomic, place)` is a use, whose second part is an order other than the usual
one, `Expr(:swapped, place)` is the place of an `@atomicswap`, and `Expr(:updated, place)` is the old value of an update. The new value of an update is a variable or a literal.
"""
function write_atomic_form(expression)
    use = last(expression.args)
    is_swap = expression.args[1] === Symbol("@atomicswap")
    has_order = length(expression.args) == 4
    !is_swap && !has_order && (use isa Symbol || Meta.isexpr(use, :(::), 2)) && return Expr(:atomic_field, write_long_form(use))
    is_update = Meta.isexpr(use, keys(UPDATES))
    is_write = is_update || Meta.isexpr(use, :(=))
    check(!is_swap || Meta.isexpr(use, :(=)))
    order = has_order ? expression.args[3].value : :sequentially_consistent
    check(order in (is_swap || is_update ? UPDATE_ORDERS : is_write ? WRITE_ORDERS : READ_ORDERS))
    orders = order === :sequentially_consistent ? () : (order,)
    place = is_update || Meta.isexpr(use, :(=)) ? use.args[1] : use
    check(Meta.isexpr(place, :., 2) && place.args[2] isa QuoteNode && (!is_update || use.args[2] isa Symbol && use.args[2] !== :end || is_literal(use.args[2]) || use.args[2] isa Unsigned))
    long = write_long_form(use)
    use === place && return Expr(:atomic, long, orders...)
    place, value = long.args
    is_update && (value = Expr(:call, value.args[1], Expr(:updated, value.args[2]), value.args[3]))
    return Expr(:(=), Expr(is_swap ? :swapped : :atomic, place, orders...), value)
end

"""
The parts of an expression after a change of each one, in the order of the text. In the tree of Julia, the parts behind a `;` stand before the others, and a list from a rule has its last
loop first and each `if` before its loop.
"""
function map_parts(change, expression)
    (; head, args) = expression
    if head in (:comprehension, :typed_comprehension)
        types = map(change, args[1:end-1])
        return Expr(head, types..., map_rule(change, args[end]))
    end
    head in (:generator, :flatten) && return map_rule(change, expression)
    if head === :do && Meta.isexpr(args[1], :call)
        # The closure of a `do` block is the first value of its call.
        called, closure = map(change, (args[1].args[1], args[2]))
        return Expr(:do, Expr(:call, called, change(Expr(:call, :f, args[1].args[2:end]...)).args[2:end]...), closure)
    end
    place = findfirst(part -> Meta.isexpr(part, :parameters), args)
    place === nothing && return Expr(head, map(change, args)...)
    before, after = map(change, args[1:place-1]), map(change, args[place+1:end])
    return Expr(head, before..., change(args[place]), after...)
end

function map_rule(change, rule)
    loops = []
    while Meta.isexpr(rule, :flatten)
        rule, places... = only(rule.args).args
        push!(loops, places)
    end
    push!(loops, rule.args[2:end])
    element = change(rule.args[1])
    function change_loop(loop)
        Meta.isexpr(loop, :filter) || return change(loop)
        places = map(change, loop.args[2:end])
        return Expr(:filter, change(loop.args[1]), places...)
    end
    loops = map(places -> map(change_loop, places), loops)
    return foldr((places, inner) -> Expr(:flatten, Expr(:generator, inner, places...)), loops[1:end-1]; init = Expr(:generator, element, loops[end]...))
end

"The code of a `quote` counts its kept values for itself, and the value of each `\$` belongs to the code around the `quote`, which reads the values first."
function write_long_quote(quoted)
    values = []
    take_values(part) = part isa QuoteNode && Meta.isexpr(part.value, VALUE_HEAD) ? QuoteNode(take_values(part.value)) : !(part isa Expr) ? part :
                        part.head === VALUE_HEAD ? (push!(values, write_long_form(only(part.args))); Expr(VALUE_HEAD, length(values))) : map_parts(take_values, part)
    give_values(part) = part isa QuoteNode && Meta.isexpr(part.value, VALUE_HEAD) ? QuoteNode(give_values(part.value)) : !(part isa Expr) ? part :
                        part.head === VALUE_HEAD ? Expr(VALUE_HEAD, values[only(part.args)]) : Expr(part.head, map(give_values, part.args)...)
    code = take_values(only(quoted.args))
    count = KEPT_COUNT[]
    KEPT_COUNT[] = 0
    code = write_long_form(code)
    KEPT_COUNT[] = count
    return Expr(:quote, give_values(code))
end

"The first and the second use of the place of an update such as `x[f(1)] += 1` and `x[f(1)] .+= 1`. Each of its parts runs one time."
function keep_place(place)
    place isa Symbol && return (place, place)
    if !Meta.isexpr(place, (:ref, :.))
        first_place = make_kept_value(place)
        return (first_place, get_kept_value(first_place))
    end
    # An index with an `end` reads its list one time, also when the list is a variable.
    is_list_kept = place.head === :ref && place.args[1] isa Symbol && any(has_end_inside, place.args[2:end])
    first_place = Expr(place.head, is_list_kept ? make_kept_value(place.args[1]) : keep_value(place.args[1]), map(keep_value, place.args[2:end])...)
    return (first_place, Expr(place.head, map(get_kept_value, first_place.args)...))
end

"The first use of a value that runs one time: a name, a type or a literal, or `Expr(:kept, name, value)`."
function keep_value(value)
    (value isa Symbol && !(value in (:end, :begin)) || is_literal(value) || value isa Union{Unsigned,QuoteNode} || Meta.isexpr(value, :curly)) && return value
    Meta.isexpr(value, :...) && return Expr(:..., keep_value(only(value.args)))
    return make_kept_value(value)
end

make_kept_value(value) = Expr(:kept, "kept $(KEPT_COUNT[] += 1)", value)
has_end_inside(value) = value === :end || value isa Expr && value.head !== :quote && any(has_end_inside, value.args)

"""
Whether an `end` belongs to no index. The parser of Julia takes `items[end 1]` and `items[end; 1]`, because their values can stand in an index, as in `table[items[end 1]]`. There the `end` is that of
`table`. Without an outer index, the run of Julia finds no variable `end`, so the text is not in the language.
"""
function has_end_without_index(value, is_in_index = false)
    value === :end && return !is_in_index
    value isa Expr || return false
    value.head === :ref && return has_end_without_index(value.args[1], is_in_index) || any(part -> has_end_without_index(part, true), value.args[2:end])
    return any(part -> has_end_without_index(part, is_in_index), value.args)
end

"The second use of a value, after the first one of `keep_value`."
get_kept_value(value) = Meta.isexpr(value, :kept) ? Expr(:kept, value.args[1]) : Meta.isexpr(value, :...) ? Expr(:..., get_kept_value(only(value.args))) : value

"The method that `@noinline` stands before, or `nothing` for each other expression."
function find_noinline_method(expression)
    Meta.isexpr(expression, :macrocall, 3) && expression.args[1] === Symbol("@noinline") || return nothing
    method = expression.args[3]
    return is_short_method(method) || Meta.isexpr(method, :function, 2) && is_call_definition(first(split_where(method.args[1]))) ? method : nothing
end

"Whether an expression is a method without `function`, such as `f(x::T)::T where {T} = x`."
is_short_method(expression) = Meta.isexpr(expression, :(=), 2) && is_call_definition(first(split_where(expression.args[1])))

is_method(expression) = Meta.isexpr(expression, :function) || is_short_method(expression) || find_noinline_method(expression) !== nothing

"The call in the signature of a method, such as `reset_size(raw::Raw, size)`, or `nothing` for each other expression."
function find_signature_call(part)
    method = something(find_noinline_method(part), part)
    signature = Meta.isexpr(method, (:function, :(=)), 2) ? first(split_where(method.args[1])) : nothing
    signature = Meta.isexpr(signature, :(::), 2) ? signature.args[1] : signature
    return Meta.isexpr(signature, :call) ? signature : nothing
end

calls_new(value) = value isa Expr && (value.head === :call && first(split_braces(value.args[1])) === :new || any(calls_new, value.args))

"Whether a `global` in a struct has a method behind the word, as `global reset_size(raw::Raw, size) = new(size)`."
is_global_method(part) = Meta.isexpr(part, :global, 1) && is_method(part.args[1]) && !Meta.isexpr(part.args[1], :function, 1)

"The names of functions in a `global`: `global reset_size, other`, or `global function reset_size end`."
get_global_names(part) = [Meta.isexpr(name, :function, 1) ? name.args[1] : name for name in part.args]

"""
A struct and the methods inside it as definitions of their own. Another definition stays alone. A method has the name of the struct, or that of a function in a `global`. One of the second kind
that calls `new` is the method `Raw.reset_size` here, and the struct has a `global` for its function.
"""
function split_struct(definition)
    Meta.isexpr(definition, :struct) || return [definition]
    is_mutable, head, block = definition.args
    parts = remove_field_descriptions(get_parts(block))
    name = first(split_braces(Meta.isexpr(head, :(<:)) ? head.args[1] : head))
    lines = filter(part -> Meta.isexpr(part, :global) && !is_global_method(part), parts)
    foreach(line -> check(all(called -> called isa Symbol && called !== name, get_global_names(line))), lines)
    named = mapreduce(get_global_names, vcat, lines; init = [])
    for part in filter(is_global_method, parts)
        called = something(find_signature_call(part.args[1]), Expr(:call, nothing)).args[1]
        check(called isa Symbol && called !== name)
        called in named || push!(lines, Expr(:global, Expr(:function, called)))
        push!(named, called)
    end
    methods = map(part -> is_global_method(part) ? part.args[1] : part, filter(part -> is_method(part) || is_global_method(part), parts))
    for method in methods
        call = find_signature_call(method)
        check(call !== nothing && first(split_braces(call.args[1])) in (name, named...))
        if first(split_braces(call.args[1])) !== name && calls_new(method)
            call.args[1] = Expr(:., name, QuoteNode(call.args[1]))
        end
    end
    fields = filter(part -> !is_method(part) && !Meta.isexpr(part, :global), parts)
    return [Expr(:struct, is_mutable, head, Expr(:block, fields..., lines...)); methods]
end

"The name of a definition or of a type."
describe_name(name) = (check(name isa Symbol && is_name(name)); string(name))
is_name(name) = Base.isidentifier(name) || is_value_mark(name)
describe_variable(name) = (check(!(name in (:end, :begin, :Vector, :Ptr, :Union, :Tuple, :NTuple, :Type, :Val, :Cvoid))); describe_name(name))

"The name of a struct or of an abstract type, and the type parameters in the braces behind it."
split_braces(name) = Meta.isexpr(name, :curly) ? (name.args[1], name.args[2:end]) : (name, nothing)

"The signature of a method, and the type parameters behind it, or `nothing` without a `where`. The last `where` is around the others, so it comes first."
function split_where(signature)
    parameters = nothing
    while Meta.isexpr(signature, :where)
        parameters = [something(parameters, []); signature.args[2:end]]
        signature = signature.args[1]
    end
    return signature, parameters
end

count_name(expression, name) = expression === name ? 1 : expression isa Expr ? sum(part -> count_name(part, name), expression.args; init = 0) : 0
has_count(expression, name) = expression isa Expr && (Meta.isexpr(expression, :curly, 3) && expression.args[1:2] == [:NTuple, name] || any(part -> has_count(part, name), expression.args))
remove_count(expression, name) = !(expression isa Expr) ? expression : Meta.isexpr(expression, :curly, 3) && expression.args[1:2] == [:NTuple, name] ?
                                 Expr(:curly, :Tuple, Expr(:curly, :Vararg, expression.args[3])) : Expr(expression.head, map(part -> remove_count(part, name), expression.args)...)

"The call in the head of a method, without its `where` and its result type."
get_head_call(head) = (signature = first(split_where(head)); Meta.isexpr(signature, :(::), 2) ? signature.args[1] : signature)

is_repeated_argument(part, count) = Meta.isexpr(part, :(::)) && Meta.isexpr(part.args[end], :curly, count + 2) && part.args[end].args[1] === :Vararg
names_in_braces(expression, name) = expression isa Expr && (expression.head === :curly && name in expression.args || any(part -> names_in_braces(part, name), expression.args))

"""
The two parts of a method with the argument `x::Int...` in the place of `x::Vararg{Int,N}`, or `nothing`. A body with the value `N` starts with `N = length(x)` behind its conditions.
"""
function write_counted_argument(args, name)
    Meta.isexpr(get_head_call(args[1]), :call) || return nothing
    head, body = deepcopy(args[1]), deepcopy(args[2])
    call = get_head_call(head)
    place = findfirst(part -> is_repeated_argument(part, 1) && part.args[end].args[3] === name, call.args)
    (place === nothing || count_name(head, name) != 2 || names_in_braces(body, name)) && return nothing
    argument = call.args[place]
    call.args[place] = Expr(:..., Expr(:(::), argument.args[1:(end - 1)]..., argument.args[end].args[2]))
    if count_name(body, name) > 0
        length(argument.args) == 2 || return nothing
        first_statement = something(findfirst(part -> !(part isa LineNumberNode || is_condition(part)), body.args), length(body.args) + 1)
        count_name(Expr(:block, body.args[1:(first_statement - 1)]...), name) == 0 || return nothing
        insert!(body.args, first_statement, :($name = length($(argument.args[1]))))
    end
    return [head, body]
end

"The arguments of a method with `x::Int...` in the place of `x::Vararg{Int}`, and `x::Any...` in the place of `x::Vararg`."
write_repeated_arguments(arguments) = map(arguments) do part
    is_repeated_argument(part, 0) && return Expr(:..., Expr(:(::), part.args[1:(end - 1)]..., part.args[end].args[2]))
    return Meta.isexpr(part, :(::)) && part.args[end] === :Vararg ? Expr(:..., Expr(:(::), part.args[1:(end - 1)]..., :Any)) : part
end

"""
The two parts of a method and its type parameters, without each one that only says how many parts a tuple has: `f(x::NTuple{N,Int}) where {N}` is `f(x::Tuple{Vararg{Int}})`. The count of the values
of an argument leaves the method too.
"""
function remove_counts(args)
    parameters = last(split_where(args[1]))
    parameters === nothing && return args, nothing
    left = filter(parameters) do parameter
        name = Meta.isexpr(parameter, :(<:), 2) && parameter.args[2] === :Any ? parameter.args[1] : parameter
        is_count = name isa Symbol && sum(part -> count_name(part, name), args) == 2 && any(part -> has_count(part, name), args)
        is_count && (args = map(part -> remove_count(part, name), args))
        counted = is_count || !(name isa Symbol) ? nothing : write_counted_argument(args, name)
        counted === nothing || (args = counted)
        return !is_count && counted === nothing
    end
    return args, isempty(left) && !isempty(parameters) ? nothing : left
end

"The type parameters of a definition as its last part: none, or one list."
function describe_type_parameters(parameters)
    parameters === nothing && return String[]
    check(!isempty(parameters))
    return [join_parts("where", map(describe_type_parameter, parameters)...)]
end

function describe_type_parameter(parameter)
    name, limit = Meta.isexpr(parameter, :(<:), 2) ? parameter.args : (parameter, :Any)
    return join_parts(describe_variable(name), describe_type(limit))
end

is_literal(value) = value isa Union{Int,Bool,String,Float64,Float32,Char} || is_symbol(value)

# The names of the values of the language, such as `nothing` and `Inf`. A constant with another name as its value can be a name for a type.
const LANGUAGE_VALUES = (:nothing, :Inf, :NaN, :Inf32, :NaN32, :C_NULL)

"Whether a value is `ScopedValue(value)` or `ScopedValue{T}(value)`, and whether its first value is a literal or `nothing`."
is_scoped_value(value) = Meta.isexpr(value, :call, 2) && !Meta.isexpr(value.args[2], (:kw, :parameters, :...)) &&
                         (value.args[1] === :ScopedValue && !Meta.isexpr(value.args[2], :(::)) || Meta.isexpr(value.args[1], :curly, 2) && value.args[1].args[1] === :ScopedValue)
has_literal_first_value(value) = is_scoped_value(value) && (is_literal(get_quoted_literal(value.args[2])) || value.args[2] === :nothing)
# `:(1)` is the number itself.
function get_quoted_literal(value)
    literal = value isa QuoteNode ? value.value : Meta.isexpr(value, :quote, 1) ? only(value.args) : value
    literal = literal isa QuoteNode ? literal.value : literal
    return literal isa Union{Symbol,Expr} ? value : literal
end

function describe_definition(expression; has_values = false, is_macro = false)
    check(expression isa Expr)
    method = find_noinline_method(expression)
    method === nothing || return join_parts("noinline", describe_definition(method; has_values))
    is_macro_call(expression) && return describe_macro_call(expression)
    (; head, args) = expression
    if head === :struct
        name, parameters = describe_head(args[2])
        check(args[1] || !any(part -> Meta.isexpr(part, :atomic_field), get_parts(args[3])))
        return join_parts(args[1] ? "mutable" : "struct", name..., map(describe_struct_part, get_parts(args[3]))..., parameters...)
    elseif head === :abstract
        name, parameters = describe_head(only(args))
        return join_parts("abstract", name..., parameters...)
    elseif head === :primitive
        check(args[2] isa Int && args[2] in (8, 16, 32, 64))
        name, parameters = describe_head(args[1])
        return join_parts("struct", name..., string(args[2]), parameters...)
    elseif head === :const
        check(Meta.isexpr(args[1], :(=), 2))
        name, value = args[1].args
        name, type = Meta.isexpr(name, :(::), 2) ? name.args : (name, nothing)
        # `:(1)` and `:(true)` are the literal itself.
        value isa QuoteNode && !is_symbol(value) && (value = value.value)
        Meta.isexpr(value, :quote) && only(value.args) isa Bool && (value = only(value.args))
        # `ScopedValue() do x … end` is `ScopedValue(x -> …)`.
        if Meta.isexpr(value, :do, 2) && is_scoped_value(Expr(:call, value.args[1].args..., value.args[2]))
            value = Expr(:call, value.args[1].args..., value.args[2])
        end
        # Code for a macro can give a constant an operator.
        is_type = value isa Symbol && !(value in LANGUAGE_VALUES) && !(IS_IN_CODE[] && value in VALUE_OPERATORS) || Meta.isexpr(value, (:curly, :where)) || is_condition_type(value)
        if type !== nothing || !(value isa Symbol || is_type || is_literal(value) || has_literal_first_value(value))
            list = join_parts()
            if type === nothing && is_scoped_value(value)
                # The first value of a scoped value is that of a computed constant, whose list without arguments has the name `ScopedValue`.
                list = join_parts("ScopedValue")
                type = value.args[1] === :ScopedValue ? nothing : value.args[1].args[2]
                value = value.args[2]
            end
            # These two calls have forms of their own, and a constant can not have another call of them as its value.
            check(!(Meta.isexpr(value, :call) && (value.args[1] in (:ScopedValue, :restrictions) || Meta.isexpr(value.args[1], :curly) && value.args[1].args[1] === :ScopedValue)))
            declared = join_parts("declares", join_parts("!", "outside_effect"), "same_result")
            return join_parts("const", describe_name(name), list, type === nothing ? "-" : describe_type(type), join_parts("block", declared, join_parts("return", describe_value(value))))
        end
        return join_parts("const", describe_name(name), is_type ? describe_type(value) : describe_value(value))
    elseif head === :function || is_short_method(expression)
        length(args) == 1 && return join_parts("function", describe_name(args[1]))
        check(length(args) == 2)
        args, parameters = remove_counts(args)
        signature = first(split_where(args[1]))
        signature, result_type = Meta.isexpr(signature, :(::), 2) ? signature.args : (signature, nothing)
        check(Meta.isexpr(signature, :call))
        positional, keywords = split_keywords(signature.args[2:end])
        positional = write_repeated_arguments(positional)
        first_default = findfirst(argument -> Meta.isexpr(argument, :kw), positional)
        # An argument with `...` is the last one, also behind the default values.
        repeated = findfirst(argument -> Meta.isexpr(argument, :...), positional)
        check(repeated === nothing || repeated == length(positional))
        first_default === nothing || check(all(argument -> Meta.isexpr(argument, (:kw, :...)), positional[first_default:end]))
        others = findfirst(argument -> Meta.isexpr(argument, :...), keywords)
        check(others === nothing || others == length(keywords))
        # The value of `(limit::AtLeast)(value)` is the first argument of the function `::`.
        is_value_method = Meta.isexpr(signature.args[1], :(::))
        called = is_value_method ? [describe_called_value(signature.args[1])] : []
        # A method of a type in braces, such as `function Box{T}(value) where {T}`. The type `Box{}` is `Box`.
        name, parts = is_value_method ? (nothing, nothing) : split_braces(signature.args[1])
        # `Raw.reset_size` is a method inside of the struct `Raw` that has the name of another function.
        inside = String[]
        if Meta.isexpr(name, :., 2) && name.args[1] isa Symbol && name.args[1] !== :Base
            check(calls_new(args[2]) && is_symbol(name.args[2]) && name.args[1] !== name.args[2].value)
            inside = [join_parts("inside", describe_name(name.args[1]))]
            name = name.args[2].value
        end
        check(parts === nothing || name isa Symbol && !any(part -> Meta.isexpr(part, :(<:)), parts))
        braces = parts === nothing || isempty(parts) ? String[] : [join_parts("braces", map(describe_type_part, parts)...)]
        # A line with `precompile` names a method, and no method of the program has this name.
        check(name !== :precompile || is_macro)
        function_name = is_value_method ? "::" : describe_function_name(name)
        arguments = join_parts(called..., map(describe_argument, positional)..., map(describe_keyword_argument, keywords)...)
        block = head === :function && !has_values ? describe_block(args[2]) : describe_value_block(args[2])
        return join_parts("function", function_name, arguments, result_type === nothing ? "-" : describe_type(result_type), block, braces..., inside..., describe_type_parameters(parameters)...)
    elseif head === :macro
        return describe_macro(args)
    elseif head === :call && args[1] === :maintains
        return describe_maintained_condition(args)
    elseif head === :call && args[1] === :precompile
        return describe_precompile_line(args)
    end
    reject()
end

"`precompile(peek, (Cell{Int},))`: a method of `precompile` without a body, whose arguments have no name: the function or the struct, and then each type of the list."
function describe_precompile_line(args)
    check(length(args) == 3 && Meta.isexpr(args[3], :tuple) && (args[2] isa Symbol || Meta.isexpr(args[2], :curly)))
    called = args[2] isa Symbol ? describe_value(args[2]) : describe_type(args[2])
    return join_parts("function", "precompile", join_parts(join_parts("-", called), (join_parts("-", describe_type(type)) for type in args[3].args)...), "-", "(block)")
end

"`maintains(List, list -> condition)`: a method of `maintains` with the argument `list::List`, which returns the condition. The struct can have types in braces."
function describe_maintained_condition(args)
    check(length(args) == 3 && (args[2] isa Symbol || Meta.isexpr(args[2], :curly) && args[2].args[1] isa Symbol))
    name, condition = split_named_condition(args[3])
    return join_parts("function", "maintains", join_parts(join_parts(describe_variable(name), describe_type(args[2]))), "-", join_parts("block", join_parts("return", describe_value(condition))))
end

"The name of the value and the condition in `list -> condition`. `(list,) -> condition` has one argument too."
function split_named_condition(closure)
    check(Meta.isexpr(closure, :->, 2))
    name, body = closure.args
    name = Meta.isexpr(name, :tuple, 1) ? only(name.args) : name
    check(name isa Symbol && Meta.isexpr(body, :block) && length(get_parts(body)) == 1)
    return name, only(get_parts(body))
end

"The value before the arguments of a method of its call. Its type is one struct or one abstract type of the program."
function describe_called_value(value)
    type = value.args[end]
    name = Meta.isexpr(type, :curly) ? type.args[1] : type
    check(name isa Symbol && !(name in (:Any, :Union, :Function, :Vector, :Tuple, :NTuple, :Type, :Val, :Ptr, :Int, :Bool, :String, :Nothing, :Exception)))
    return describe_argument(value)
end

"The name of a function in the definition of a method. A method of a function of the language has the name `Base.length` or `Base.:(==)`."
function describe_function_name(name)
    name isa Symbol && return describe_name(name)
    check(Meta.isexpr(name, :., 2) && name.args[1] === :Base && is_symbol(name.args[2]))
    text = string(get_sign_function(name.args[2].value))
    return Base.isidentifier(text) ? "Base.$text" : "Base.:($text)"
end

"The name of a type with its supertype, where `<: Any` says nothing, and its type parameters."
function describe_head(head)
    head, supertype = Meta.isexpr(head, :(<:), 2) ? head.args : (head, :Any)
    # The definition of a type below `Vector{T} where T` throws in Julia.
    check(!Meta.isexpr(supertype, :where))
    name, parameters = split_braces(head)
    names = supertype === :Any ? [describe_name(name)] : [describe_name(name), string("<:", describe_type(supertype))]
    return names, describe_type_parameters(parameters)
end

"The values of a call or the arguments of a definition, and the keywords after them: those after `;` and, in a call, each `name = value`."
function split_keywords(arguments)
    parameters = filter(argument -> Meta.isexpr(argument, :parameters), arguments)
    # The language takes no `;` without a keyword after it.
    check(length(parameters) <= 1 && all(argument -> !isempty(argument.args), parameters))
    positional = filter(argument -> !Meta.isexpr(argument, :parameters), arguments)
    return positional, isempty(parameters) ? Any[] : parameters[1].args
end

# The forms of a closure and of a local function. A closure without a name has the name `-` here.

is_call_definition(target) = Meta.isexpr(target, :call) || Meta.isexpr(target, :(::), 2) && Meta.isexpr(target.args[1], :call)

"`f(x) = value`, `f(x)::Type = value` and `function f(x) ... end` inside a function."
function describe_local_function(signature, block)
    signature, result_type = Meta.isexpr(signature, :(::), 2) ? signature.args : (signature, nothing)
    name = signature.args[1]
    check(name isa Symbol && !(name in OPERATORS))
    return describe_closure(describe_variable(name), signature.args[2:end], result_type, block)
end

function describe_closure(name, arguments, result_type, block)
    # The parser of Julia gives `(a; b) -> a` a block with two parts, and with more arguments a tuple with keywords.
    if length(arguments) == 1 && Meta.isexpr(arguments[1], :block)
        parts = get_parts(arguments[1])
        check(length(parts) == 2)
        arguments = [Expr(:parameters, parts[2]), parts[1]]
    end
    # The parser of Julia gives `(b = 1) -> b` an assignment and `f(b = 1) = b` a keyword.
    read_default(argument) = Meta.isexpr(argument, :(=), 2) ? Expr(:kw, argument.args...) : argument
    arguments, keywords = map(list -> map(read_default, list), split_keywords(arguments))
    others = findfirst(is_list, keywords)
    check(others === nothing || others == length(keywords))
    # An argument with `...` is the last one, also behind the default values.
    repeated = findfirst(is_list, arguments)
    check(repeated === nothing || repeated == length(arguments))
    check(all(argument -> argument isa Symbol || Meta.isexpr(argument, (:(::), :tuple, :kw, :...)), arguments))
    first_default = findfirst(argument -> Meta.isexpr(argument, :kw), arguments)
    first_default === nothing || check(all(argument -> Meta.isexpr(argument, (:kw, :...)), arguments[first_default:end]))
    return join_parts("closure", name, join_parts(map(describe_argument, arguments)..., map(describe_keyword_argument, keywords)...), result_type === nothing ? "-" : describe_type(result_type), describe_closure_block(block))
end

"""
The block of a closure. Julia has one tree for `x -> f(x)` and for `x -> begin f(x) end`, and the language has two. So both readers give a block with one
statement as that statement here, and a `return` as its value.
"""
function describe_closure_block(block)
    check(Meta.isexpr(block, :block))
    statements = get_parts(block)
    length(statements) == 1 || return describe_block(block; gives_value = true)
    statement = only(statements)
    # A `begin` block behind a mark.
    Meta.isexpr(statement, :block) && return describe_closure_block(statement)
    Meta.isexpr(statement, :return) && statement.args[1] !== nothing || return describe_last_statement(statement)
    value = only(statement.args)
    # The tree of Julia has no block for `x -> (value;)`.
    return Meta.isexpr(value, :block) ? describe_closure_block(value) : describe_value(value)
end

"""
The block of a method without `function`. Julia has one tree for `f(x) = g(x)` and for `f(x) = begin g(x) end`, and the language has two. So a block with one statement is that
statement here, as in a closure, with a mark that `describe_like` finds.
"""
describe_value_block(block) = length(get_parts(block)) == 1 ? join_parts(VALUE_MARK, describe_closure_block(block)) : describe_block(block; gives_value = true)

"""
Whether the last line of each method is its value, as in Julia. The printer writes a line `Tuple(x)` as `_ = Tuple(x)`, and as the last line both give the tuple.
"""
const HAS_VALUES = Ref(false)

"The last statement of a block that gives its value, and the one that stands where the value of a closure stands. A guard is an operation here."
function describe_last_statement(statement)
    statement isa Expr || return describe_value(statement)
    (; head, args) = statement
    head in (:&&, :||) && return join_parts(head, describe_value(args[1]), describe_last_statement(args[2]))
    head === :block && return describe_block(statement; gives_value = true)
    head in (:if, :elseif) && return describe_if(statement; gives_value = true)
    head === :try && return describe_try(args; gives_value = true)
    head === :let && return describe_let(args; gives_value = true)
    HAS_VALUES[] && head === :(=) && args[1] === :_ && Meta.isexpr(args[2], :call) && is_tuple_call(args[2].args) && return describe_value(args[2])
    return Meta.isexpr(statement, (:(=), :while, :for, :return, :break, :continue, :local)) || is_named_function(statement) || is_label_or_goto(statement) ? describe_statement(statement) : describe_value(statement)
end

"An `if`, or a `test ? value : other`, whose two parts are no blocks in the tree of Julia, and whose tree in the language is that of an `if`."
function describe_if(statement; gives_value = false)
    (; head, args) = statement
    describe_path(part) = Meta.isexpr(part, :block) ? describe_block(part; gives_value) : join_parts("block", gives_value ? describe_last_statement(part) : describe_statement(part))
    condition = head === :elseif && Meta.isexpr(args[1], :block) ? only(get_parts(args[1])) : args[1]
    return join_parts("if", describe_value(condition), describe_path(args[2]), length(args) == 2 ? "(block)" : describe_path(args[3]))
end

"A `try`. The parts are the block, the variable and the block of `catch`, and the block of `finally`. A part that is not written is `false`."
function describe_try(args; gives_value = false)
    check(length(args) in (3, 4))
    variable = args[2] === false ? "-" : describe_part_name(args[2])
    catch_block = args[3] === false ? "-" : describe_block(args[3]; gives_value)
    finally_block = length(args) == 4 && args[4] !== false ? describe_block(args[4]) : "-"
    return join_parts("try", variable, describe_block(args[1]; gives_value), catch_block, finally_block)
end

"A `let`. Its first part is one new variable, or a block with all of them."
function describe_let(args; gives_value = false)
    variables = Meta.isexpr(args[1], :block) ? get_parts(args[1]) : args[1:1]
    return join_parts("let", join_parts(map(describe_new_variable, variables)...), describe_block(args[2]; gives_value))
end

"A new variable of a `let` or of a `local`: a name, a name with a type, an assignment to a name or to a tuple of names, or a local function."
function describe_new_variable(variable)
    variable isa Symbol && return describe_variable(variable)
    Meta.isexpr(variable, :(::), 2) && return describe_argument(variable)
    is_named_function(variable) && return describe_statement(variable)
    check(Meta.isexpr(variable, :(=), 2))
    place = variable.args[1]
    check(!Meta.isexpr(place, (:ref, :.)))
    Meta.isexpr(place, :tuple) && !any(part -> Meta.isexpr(part, :(::), 2), place.args) && describe_part_names(place)
    return describe_statement(variable)
end

is_named_function(value) = Meta.isexpr(value, :function, 2) && is_call_definition(value.args[1])

"One name or more in parentheses, each for a part of a tuple. A part can be such a tuple itself."
function describe_part_names(names)
    check(!isempty(names.args) && all(name -> name isa Symbol || Meta.isexpr(name, :tuple), names.args))
    return join_parts("tuple", map(describe_part_name, names.args)...)
end

"A name with only the letter `_` stands for a part that nobody uses."
describe_part_name(name) = Meta.isexpr(name, :tuple) ? describe_part_names(name) : is_unused_name(name) ? string(name) : describe_variable(name)
is_unused_name(name) = all(==('_'), string(name))

"The names of `name, other::Type`, and the type of each one, which is `-` for a name without a type."
function split_typed_places(places)
    names = [Meta.isexpr(place, :(::), 2) ? place.args[1] : place for place in places]
    check(all(name -> name isa Symbol, names))
    check(!any(place -> Meta.isexpr(place, :(::)) && is_unused_name(place.args[1]), places))
    return names, [place isa Symbol ? "-" : describe_type(place.args[2]) for place in places]
end

"A place that an assignment gives a value."
function describe_place(place)
    check(place isa Symbol && !(place in (:Vector, :Type, :Val, :Union) || place in VALUE_OPERATORS || haskey(SIGN_FUNCTIONS, place)) || Meta.isexpr(place, :., 2) || Meta.isexpr(place, :ref))
    return describe_value(place)
end

"""
An argument is a variable, so its name is no part of a type. An argument with a default value is `(name type value)`. A tuple of names can stand in the place of the name, and then the argument is
`(- type value names)`.
"""
function describe_argument(expression)
    expression = only(write_repeated_arguments([expression]))
    whole, value = Meta.isexpr(expression, :kw, 2) ? expression.args : (expression, nothing)
    names, type = Meta.isexpr(whole, :(::), 2) ? whole.args : (whole, :Any)
    if Meta.isexpr(names, :tuple)
        value_text = Meta.isexpr(expression, :kw, 2) ? describe_value(value) : "-"
        return join_parts("-", describe_type(type), value_text, describe_part_names(names))
    end
    if Meta.isexpr(expression, :kw, 2)
        typed, value = expression.args
        check(typed isa Symbol || Meta.isexpr(typed, :(::), 2))
        describe_part_name(typed isa Symbol ? typed : typed.args[1])
        return join_parts(describe_typed_parts(typed)..., describe_value(value))
    end
    if Meta.isexpr(expression, :..., 1)
        # `cells::Cell...` is the argument `cells` with the type `Vararg{Cell}`.
        name, type = describe_typed_parts(only(expression.args))
        name == "-" || describe_part_name(name)
        return join_parts(name, string("Vararg{", type, "}"))
    end
    name = expression isa Symbol ? expression : Meta.isexpr(expression, :(::), 2) ? expression.args[1] : nothing
    name === nothing || describe_part_name(name)
    return describe_typed_name(expression)
end

"A keyword of a definition. Julia refuses a keyword without a name. `options...` takes each other keyword."
function describe_keyword_argument(expression)
    if is_list(expression)
        check(only(expression.args) isa Symbol)
        describe_part_name(only(expression.args))
        return join_parts("kw", "...", join_parts(describe_name(only(expression.args)), "NamedTuple"))
    end
    typed = Meta.isexpr(expression, :kw, 2) ? expression.args[1] : expression
    check(!Meta.isexpr(typed, :(::), 1) && !is_unused_name(Meta.isexpr(typed, :(::)) ? typed.args[1] : typed))
    return join_parts("kw", describe_argument(expression))
end

"A field with its type. Julia refuses a field without a name."
function describe_field(expression)
    Meta.isexpr(expression, :atomic_field) && return join_parts(describe_typed_parts(only(expression.args))..., "@atomic")
    check(!Meta.isexpr(expression, :(::), 1))
    return describe_typed_name(expression)
end

"A name with its type. An argument without a name has the name `-`, and a name without a type has the type `Any`."
describe_typed_name(expression) = join_parts(describe_typed_parts(expression)...)

function describe_typed_parts(expression)
    expression isa Symbol && return (expression, "Any")
    check(Meta.isexpr(expression, :(::)) && (length(expression.args) == 1 || expression.args[1] isa Symbol))
    return (length(expression.args) == 1 ? "-" : expression.args[1], describe_type(expression.args[end]))
end

"Whether an expression is a type such as `@NamedTuple{width::Int, height}`."
is_named_tuple_type(type) = Meta.isexpr(type, :macrocall, 3) && type.args[1] === Symbol("@NamedTuple") && Meta.isexpr(type.args[3], :braces)

"The names of the parts, and the tuple type of the parts. Julia refuses two equal names when it makes the type."
function describe_named_tuple_type(type)
    parts = map(describe_typed_parts, type.args[3].args)
    check(all(part -> part[1] isa Symbol, parts) && allunique(map(first, parts)))
    names = map(part -> string(":", describe_name(part[1]), ","), parts)
    return string("NamedTuple{", names..., "Tuple{", join(map(last, parts), ","), "}}")
end

is_repeated(part) = part === :Vararg || Meta.isexpr(part, :curly) && part.args[1] === :Vararg

"`Tuple{A,Vararg{B}}`, whose last part can repeat. `Vararg` is `Vararg{Any}`, `Vararg{Int,2}` is two parts, and `Tuple{Vararg{Any}}` is `Tuple`. `Vararg{Int,N}` keeps its type parameter."
function describe_tuple_type(parts)
    check(!any(is_repeated, parts[1:end-1]))
    names = mapreduce(vcat, parts; init = String[]) do part
        is_repeated(part) || return [describe_type(part)]
        part === :Vararg && return ["Vararg{Any}"]
        length(part.args) == 2 && return [string("Vararg{", describe_type(part.args[2]), "}")]
        check(length(part.args) == 3 && !any(is_repeated, part.args[2:3]))
        part.args[3] isa Symbol && return [string("Vararg{", describe_type(part.args[2]), ",", describe_name(part.args[3]), "}")]
        check(part.args[3] isa Int && 0 <= part.args[3] <= 100)
        return fill(describe_type(part.args[2]), part.args[3])
    end
    return names == ["Vararg{Any}"] ? "Tuple" : string("Tuple{", join(names, ","), "}")
end

"A type. The reader knows no variables, so `typeof(f)` is the type of a function here also when `f` is a variable."
function describe_type(type)
    is_condition_type(type) && return "Base.Condition"
    Meta.isexpr(type, :where) && return describe_type(open_where_type(type))
    Meta.isexpr(type, :call, 2) && type.args[1] === :typeof && (type.args[2] isa Symbol || is_condition_type(type.args[2])) && return string("Typeof {", describe_value(type.args[2]), "}")
    type isa Symbol && return (check(!(type in (:Ptr, :NTuple, :nothing, :Cvoid))); get(C_TYPES, type, describe_name(type)))
    is_named_tuple_type(type) && return describe_named_tuple_type(type)
    check(Meta.isexpr(type, :curly) && type.args[1] !== :NamedTuple)
    type.args[1] === :Tuple && return describe_tuple_type(type.args[2:end])
    if type.args[1] === :NTuple
        check(length(type.args) == 3 && !any(is_repeated, type.args[2:3]))
        type.args[2] isa Symbol && return describe_tuple_type([Expr(:curly, :Vararg, type.args[3], type.args[2])])
        check(type.args[2] isa Int && 0 <= type.args[2] <= 100)
        return string("Tuple{", join(fill(describe_type(type.args[3]), type.args[2]), ","), "}")
    end
    if type.args[1] === :Union
        # A union has one form: without another union in it, each type one time, and in the order of the language. The union without a type is `Union{}`.
        members = unique!(mapreduce(split_union, vcat, map(describe_type, type.args[2:end]); init = String[]))
        sort!(members; by = member -> (member != "Missing", member != "Nothing", member))
        return "Any" in members ? "Any" : length(members) == 1 ? only(members) : string("Union{", join(members, ","), "}")
    end
    check(length(type.args) > 1)
    if type.args[1] === :Ptr
        check(length(type.args) == 2)
        # `Cvoid` is another name of `Nothing`, and the language takes it only behind an address.
        return string("Ptr{", type.args[2] === :Cvoid ? "Nothing" : describe_type(type.args[2]), "}")
    end
    check(length(type.args) == 2 || !(type.args[1] in (:Vector, :Type, :Val)))
    # `Pair{Int,<:Any}` is `Pair{Int}`.
    parts = map(describe_type_part, type.args[2:end])
    while !isempty(parts) && parts[end] == "<:Any"
        pop!(parts)
    end
    return isempty(parts) ? describe_name(type.args[1]) : string(describe_name(type.args[1]), "{", join(parts, ","), "}")
end

"What stands in the braces of a type: a type, a limit such as `<:Item`, or a value such as the symbol of `Val{:dark}` and of `Val{Symbol(\"a+b\")}`."
function describe_type_part(part)
    (part isa Union{Int,Bool} || is_symbol(part)) && return describe_value(part)
    if Meta.isexpr(part, :call, 2) && part.args[1] === :Symbol && part.args[2] isa String
        check(!Base.isidentifier(part.args[2]))
        return repr(Symbol(part.args[2]))
    end
    return Meta.isexpr(part, :(<:), 1) ? "<:" * describe_type(only(part.args)) : describe_type(part)
end

# Whether the braces of a type that stands as a value can hold each value, as in `kind{f(x)}`. Only the run makes such a type. The tree of Julia does not show whether a name is a variable, so
# the caller says it.
const HAS_RUN_BRACES = Ref(false)

# A name with a small first letter, which no type of the tests has, in the description of a type.
const VARIABLE_IN_TYPE = r"(^|[{,])\p{Ll}"

"Whether only the run can know a type in braces: it holds a value, or the type of a name that can be a variable, or a name with a small first letter."
function can_be_run_type(type)
    description = find_description(describe_type, type)
    return description === nothing || occursin("Typeof {", description) || occursin(VARIABLE_IN_TYPE, description)
end

"A type in braces that stands as a value or before the values of a call."
function describe_value_type(type)
    (HAS_RUN_BRACES[] && Meta.isexpr(type, :curly)) || return describe_type(type)
    description = find_description(describe_type, type)
    # A union with a variable keeps its members as the text has them, also when it has only one.
    has_open_union = description !== nothing && count_name(type, :Union) > 0 && occursin(VARIABLE_IN_TYPE, description)
    return description === nothing || has_open_union ? string(describe_name(type.args[1]), "{", join(map(describe_run_part, type.args[2:end]), ","), "}") : description
end

function describe_run_part(part)
    Meta.isexpr(part, :curly) && return describe_value_type(part)
    description = find_description(describe_type_part, part)
    return description === nothing ? describe_value(part) : description
end

"A type with a `where` as the same type without it, or an error when the language has no such type."
function open_where_type(type)
    type, parameters = split_where(type)
    check(!isempty(parameters))
    limits = map(parameters) do parameter
        parameter isa Symbol && return parameter => :Any
        check(Meta.isexpr(parameter, :(<:), 2) && parameter.args[1] isa Symbol)
        return parameter.args[1] => parameter.args[2]
    end
    for (name, limit) in limits
        check(count_name(type, name) == 1 && !any(other -> count_name(last(other), name) > 0, limits))
    end
    return foldl(open_part, limits; init = type)
end

function open_part(type, (name, limit))
    check(Meta.isexpr(type, :curly) && !(type.args[1] in (:Union, :NTuple, :NamedTuple, :Vararg)))
    is_tuple = type.args[1] === :Tuple
    parts = map(type.args[2:end]) do part
        part === name && return is_tuple ? limit : Expr(:(<:), limit)
        count_name(part, name) == 0 && return part
        check(is_tuple)
        return open_part(part, name => limit)
    end
    return Expr(:curly, type.args[1], parts...)
end

"The description of a type, or `nothing` for another value."
find_description(describe, type) = try
    describe(type)
catch exception
    exception isa NotInLanguageException || rethrow()
    nothing
end

"The types in the text of a union, or the one type of another text. `Union{}` has none."
function split_union(text)
    text == "Union{}" && return String[]
    startswith(text, "Union{") || return [text]
    members, depth, first = String[], 0, 7
    for index in 7:lastindex(text)
        depth += text[index] == '{' ? 1 : text[index] == '}' ? -1 : 0
        if depth < 0 || depth == 0 && text[index] == ','
            push!(members, text[first:index-1])
            first = index + 1
        end
    end
    return members
end

# `x ? y : z` is an `if` without blocks in the tree of Julia. The conditions of a method are the first statements of its body.
function describe_block(block; gives_value = false)
    check(Meta.isexpr(block, :block))
    statements = get_parts(block)
    count = something(findfirst(!is_condition, statements), length(statements) + 1) - 1
    describe_part(index) = gives_value && index == length(statements) ? describe_last_statement(statements[index]) : describe_statement(statements[index])
    return join_parts("block", map(describe_condition, statements[1:count])..., map(describe_part, count+1:length(statements))...)
end

is_condition(statement) = Meta.isexpr(statement, :call) && statement.args[1] in (:requires, :provides)

"""
A `requires` or a `provides`, with the level when it is not the default: 1 for a `requires`, 2 for a `provides`. A `provides` has the name that it
gives to the result, or `-`.
"""
function describe_condition(statement)
    (; args) = statement
    check(length(args) in (2, 3))
    level = length(args) == 3 ? args[3] : nothing
    check(level === nothing || level in (1, 2))
    default_level = args[1] === :requires ? 1 : 2
    levels = level === nothing || level == default_level ? String[] : [string(level)]
    args[1] === :requires && return join_parts("requires", describe_value(args[2]), levels...)
    Meta.isexpr(args[2], :->, 2) || return join_parts("provides", "-", describe_value(args[2]), levels...)
    name, condition = split_named_condition(args[2])
    return join_parts("provides", describe_variable(name), describe_value(condition), levels...)
end

function describe_statement(statement)
    # In code for a macro, a statement can be a value that nothing uses.
    IS_IN_CODE[] && !is_statement(statement) && return describe_value(statement)
    check(statement isa Expr)
    # A `@noinline` before a local function is a mark.
    IS_IN_CODE[] || find_noinline_method(statement) === nothing || return describe_statement(find_noinline_method(statement))
    (; head, args) = statement
    if head === :(=) && is_call_definition(args[1])
        return describe_local_function(args[1], args[2])
    elseif is_named_function(statement)
        return describe_local_function(args[1], args[2])
    elseif head === :(=)
        if Meta.isexpr(args[1], :tuple)
            check(!isempty(args[1].args))
            # A tuple in the tuple has a name in each place.
            any(place -> Meta.isexpr(place, :tuple), args[1].args) && return join_parts("=", describe_part_names(args[1]), describe_value(args[2]))
            if any(place -> Meta.isexpr(place, :(::), 2), args[1].args)
                # Beside a written type, each place has a name. The types stand behind the value, as that of one variable.
                names, types = split_typed_places(args[1].args)
                return join_parts("=", join_parts("tuple", map(describe_part_name, names)...), describe_value(args[2]), join_parts(types...))
            end
            places = [place isa Symbol ? describe_part_name(place) : describe_place(place) for place in args[1].args]
            return join_parts("=", join_parts("tuple", places...), describe_value(args[2]))
        elseif Meta.isexpr(args[1], :(::), 2) && args[1].args[1] isa Symbol
            name, type = args[1].args
            check(!all(==('_'), string(name)))
            return join_parts("=", describe_variable(name), describe_value(args[2]), describe_type(type))
        end
        place = args[1] isa Symbol && is_unused_name(args[1]) ? string(args[1]) : Meta.isexpr(args[1], (:atomic, :swapped)) ? describe_value(args[1]) : describe_place(args[1])
        return join_parts("=", place, describe_value(args[2]))
    elseif head === :block
        return describe_block(statement)
    elseif head in (:if, :elseif)
        return describe_if(statement)
    elseif head === :while
        return join_parts("while", describe_value(args[1]), describe_block(args[2]))
    elseif head === :for
        check(Meta.isexpr(args[1], :(=), 2) && (args[1].args[1] isa Symbol || Meta.isexpr(args[1].args[1], :tuple)))
        name, values = args[1].args
        values = describe_value(values)
        name isa Symbol || return join_parts("for", "", values, describe_block(args[2]), describe_part_names(name))
        return join_parts("for", describe_part_name(name), values, describe_block(args[2]))
    elseif head === :return
        return args[1] === nothing ? "(return)" : join_parts("return", describe_value(args[1]))
    elseif head in (:break, :continue)
        return join_parts(head, args...)
    elseif is_label_or_goto(statement)
        return join_parts(args[1] === Symbol("@label") ? "label" : "goto", args[3])
    elseif head === :try
        return describe_try(args)
    elseif head === :let
        return describe_let(args)
    elseif head === :local
        return join_parts("local", map(describe_new_variable, args)...)
    elseif head in (:&&, :||)
        # A guard is an `if`. Its last part is a statement, and not a value that nothing uses.
        condition, guarded = args
        is_guard = ends_with_action(guarded)
        # In code for a macro, `a && b` can be a value.
        IS_IN_CODE[] && !is_guard && return describe_value(statement)
        check(is_guard)
        block = join_parts("block", describe_statement(guarded))
        return head === :&& ? join_parts("if", describe_value(condition), block, "(block)") : join_parts("if", describe_value(condition), "(block)", block)
    end
    # `f.(x)` calls `f`, and `a .+ b` is only a value. Only the program says whether an index calls a method.
    is_preserve(statement) && return describe_preserve(args, describe_statement)
    check(head in (:call, :do, :ref) || is_async(statement) || is_macro_call(statement) || head === :dotted && ends_with_action(statement))
    value = describe_value(statement)
    # A tuple that nobody uses is the value of `_`. In code for a macro, the call stays a call.
    return !IS_IN_CODE[] && head === :call && is_tuple_call(args) ? join_parts("=", "_", value) : value
end

"""
`[a b; c d]` is a call with the count of the values in each row and with all values, and `[a b]` has no counts. A `...` can stand only in a matrix with one row, and such a row has no `;` behind it.
"""
function describe_matrix(head, args)
    type = head in (:typed_hcat, :typed_vcat) ? args[1:1] : []
    parts = args[(length(type) + 1):end]
    rows = head in (:hcat, :typed_hcat) ? [parts] : [Meta.isexpr(part, :row) ? part.args : [part] for part in parts]
    values = reduce(vcat, rows; init = [])
    check(!any(value -> Meta.isexpr(value, (:parameters, :(=), :kw)), values))
    check(head in (:hcat, :typed_hcat) || length(rows) > 1 && !any(value -> Meta.isexpr(value, :...), values))
    counts = head in (:hcat, :typed_hcat) ? [] : map(length, rows)
    name = isempty(type) ? "Base._join_rows" : "Base._join_typed_rows"
    return join_parts(name, map(describe_call_value, type)..., join_parts("tuple", counts...), join_parts("tuple", map(describe_call_value, values)...))
end

"Whether a call makes a tuple: `NamedTuple()`, `NamedTuple{names}(values)` or `Tuple(items)`. A call with a list, as `Tuple(items...)`, is another form."
is_tuple_call(args) = args == [:NamedTuple] || Meta.isexpr(args[1], :curly) && args[1].args[1] === :NamedTuple ||
                      args[1] === :Tuple && !any(argument -> Meta.isexpr(argument, :...), args)

"Whether an expression is `@label name` or `@goto name`."
is_label_or_goto(value) = Meta.isexpr(value, :macrocall, 3) && value.args[1] in (Symbol("@label"), Symbol("@goto")) && value.args[3] isa Symbol

"Whether the value of a task is described now: only such a value has a `\$`, outside of the code for a macro."
const IS_IN_TASK = Ref(false)

"The description of a task, which `describe` makes."
function describe_in_task(describe)
    was_in_task = IS_IN_TASK[]
    IS_IN_TASK[] = true
    try
        return describe()
    finally
        IS_IN_TASK[] = was_in_task
    end
end

"A form that starts a task: `@async value`, `@spawn value` or `Threads.@spawn value`."
is_async(value) = Meta.isexpr(value, :macrocall) && (value.args[1] === Symbol("@async") || is_spawn(value.args[1]))
is_spawn(name) = name === Symbol("@spawn") || name == Expr(:., :Threads, QuoteNode(Symbol("@spawn")))

"The form `GC.@preserve a b value`."
is_preserve(value) = Meta.isexpr(value, :macrocall) && value.args[1] == Expr(:., :GC, QuoteNode(Symbol("@preserve")))

"A `GC.@preserve`: a block with its variables and its last part, which `describe_part` describes. Each part before the last one is a variable."
function describe_preserve(args, describe_part)
    variables = args[3:end-1]
    check(length(args) > 2 && all(variable -> variable isa Symbol, variables) && !Meta.isexpr(args[end], (:parameters, :kw, :...)))
    return join_parts("block", join_parts("GC.@preserve", map(describe_value, variables)...), describe_part(args[end]))
end

"The type `Base.Condition`, whose name in the language has the `Base.`."
is_condition_type(value) = value == :(Base.Condition)

const OPERATORS = [:+, :-, :*, :/, :^, :<, :>, :<=, :>=, :(==), :!=, :(===), :!==, :isa, :!, :&, :|, :<<, :>>, :>>>, :∘, :|>, :in, :(=>), :(:), :~]

"The operators that are a value of the language, as in `reduce(+, items)`."
const VALUE_OPERATORS = [filter(!=(:(:)), OPERATORS); :(<:)]

"The operators that take no method of a program. A call of one of them by its name takes no list."
const FIXED_OPERATORS = [:(===), :!==, :isa, :(<:)]

"The operators that are another name of a function, and `∉`, which is a function with its own name. The tree of the language has the name of the function."
const SIGN_FUNCTIONS = Dict(:÷ => :div, :% => :rem, :⊻ => :xor, :⊼ => :nand, :⊽ => :nor, :≈ => :isapprox, :∈ => :in, :∉ => :∉)
get_sign_function(name) = get(SIGN_FUNCTIONS, name, name)

# Julia reads these words after the `$` of a text as variables, and the language refuses them.
const WORDS = (:baremodule, :begin, :break, :catch, :const, :continue, :do, :else, :elseif, :end, :export, :finally, :for, :function, :global, :if, :import, :let,
               :local, :macro, :module, :quote, :return, :struct, :try, :using, :while, :in, :isa)

is_command(value) = Meta.isexpr(value, :macrocall, 3) && value.args[1] == GlobalRef(Core, Symbol("@cmd")) && value.args[3] isa String

# The text of a pattern has no byte 0 and no carriage return, which Julia keeps behind a `\`, and its flags are small letters. The text of a change has no flags.
is_pattern(value) = Meta.isexpr(value, :macrocall) && value.args[1] in (Symbol("@r_str"), Symbol("@s_str")) && all(part -> part isa String, value.args[3:end])

"A pattern such as `r\"[a-z]+\"i`, or the text of a change such as `s\"\\1\"`, with the text that the macro of Julia gets."
function describe_pattern(name, text, flags...)
    check(!occursin(r"[\0\r]", text) && all(flag -> occursin(r"^[a-z]+$", flag), flags) && (name === Symbol("@r_str") ? length(flags) < 2 : isempty(flags)))
    return join_parts(name, repr(text), map(repr, flags)...)
end

"""
The words of a command as `@cmd` of Julia takes them apart: a tuple with the texts and the values of each word. A text beside another text belongs to it.
The language has no pipe, no file and no folder of the user in a command, and Julia puts a call in the place of each.
"""
function describe_command(text)
    words = Base.shell_parse(text; special = Base.shell_special)[1]
    check(Meta.isexpr(words, :tuple))
    descriptions = map(filter(word -> !isempty(word.args), words.args)) do word
        parts = String[]
        fixed = ""
        for part in word.args
            if part isa AbstractString
                fixed *= part
            else
                check(!(part in WORDS) && part != :(expanduser("~")))
                fixed == "" || push!(parts, repr(fixed))
                push!(parts, describe_value(part))
                fixed = ""
            end
        end
        (fixed != "" || isempty(parts)) && push!(parts, repr(fixed))
        return join_parts("tuple", parts...)
    end
    return join_parts("command", descriptions...)
end

"The parts of a text in quotes with values in it: the fixed texts, and `(\$ value)` for each value. A text in the code of a text is a part without a value."
function describe_text(parts)
    all(part -> part isa String, parts) && return repr(join(parts))
    check(!any(in(WORDS), parts))
    return join_parts("text", map(part -> part isa String ? repr(part) : join_parts("\$", describe_value(part)), parts)...)
end

# `:name` is a `QuoteNode` with the symbol.
is_symbol(value) = value isa QuoteNode && value.value isa Symbol

# The forms of a macro. The parts of a macro call and the code of a `quote` can hold definitions, values that nothing uses, fields with a default value, and texts before them.
const IS_IN_CODE = Ref(false)
const MACROS_OF_JULIA = union(Set(name for owner in (Core, Base) for name in names(owner) if startswith(string(name), "@")), [Symbol("@spawn"), Symbol("@threads")])

function describe_in_code(describe, value)
    was_in_code = IS_IN_CODE[]
    IS_IN_CODE[] = true
    try
        return describe(value)
    finally
        IS_IN_CODE[] = was_in_code
    end
end

is_macro_call(value) = Meta.isexpr(value, :macrocall) && value.args[1] isa Symbol && !(value.args[1] in MACROS_OF_JULIA) && value.args[1] != Symbol("@NamedTuple")

"`macro name(argument) … end` or `macro name end`."
function describe_macro(args)
    check(!IS_IN_CODE[])
    name = args[1] isa Symbol ? args[1] : Meta.isexpr(args[1], :call) ? args[1].args[1] : reject()
    check(name isa Symbol && !(Symbol("@", name) in MACROS_OF_JULIA))
    length(args) == 1 && return join_parts("function", "@$(describe_name(name))")
    method = replace(describe_definition(Expr(:function, args...); is_macro = true), "(function $name" => "(function @$name"; count = 1)
    check(!any(argument -> Meta.isexpr(argument, :parameters), args[1].args))
    return string(chop(method), " @)")
end

function describe_macro_call(call)
    # Julia also takes a name such as `@quote` or `@+`.
    name = string(call.args[1])[2:end]
    check(Meta.parse(name; raise = false) isa Symbol && Base.isidentifier(name))
    # The tree of `x"a"`, which is not in the language, is that of `@x_str "a"`.
    check(!endswith(name, r"_(str|cmd)"))
    return join_parts(call.args[1], (describe_in_code(describe_code_part, part) for part in filter(!is_line, call.args[2:end]))...)
end

"A part of a macro call, or the code of a `quote`."
function describe_code_part(part)
    Meta.isexpr(part, :block) && return join_parts("block", (describe_code_statement(statement) for statement in get_parts(part))...)
    Meta.isexpr(part, :..., 1) && return describe_call_value(part)
    Meta.isexpr(part, (:&&, :||)) && !ends_with_statement(part) && return describe_value(part)
    return describe_code_statement(part)
end

"Whether the last part of a guard such as `a && b || c` does something, so that the guard is a statement. A number such as `0x1f` is the call `UInt8(31)` in the language."
function ends_with_action(value)
    value isa Unsigned && return true
    Meta.isexpr(value, (:&&, :||)) && return ends_with_action(value.args[2])
    Meta.isexpr(value, :call) && return !(value.args[1] in OPERATORS) || value.args[1] === :|> || any(is_list, value.args)
    Meta.isexpr(value, :dotted) && return ends_with_action(value.args[1])
    return Meta.isexpr(value, (:(=), :return, :break, :continue, :do, :ref, :block, :if, :try, :let)) || is_async(value) || is_preserve(value) || is_macro_call(value) || is_label_or_goto(value)
end

"The functions of the language whose calls give no value."
const FUNCTIONS_WITHOUT_VALUE = (:push!, :error, :throw, :rethrow, :print, :println, :show, :showerror, :unsafe_store!, :fix_address!, :free_address!, :(GC.gc))

"Whether an operation such as `a && return b` or `a && throw(b)` is a guard in each place, and no value."
ends_with_statement(value) = Meta.isexpr(value, (:&&, :||)) ? ends_with_statement(value.args[2]) : Meta.isexpr(value, (:(=), :return, :break, :continue)) || is_label_or_goto(value) || Meta.isexpr(value, :call) && value.args[1] in FUNCTIONS_WITHOUT_VALUE
is_statement(value) = Meta.isexpr(value, (:(=), :block, :if, :elseif, :while, :for, :return, :break, :continue, :try, :let, :local, :&&, :||)) || is_named_function(value) || is_label_or_goto(value)

is_definition(value) = Meta.isexpr(value, (:struct, :abstract, :primitive, :const)) || Meta.isexpr(value, :function) && !Meta.isexpr(value.args[1], (:tuple, :...)) || find_noinline_method(value) !== nothing

"""
What stands behind the name of a function that is a value, as `g` in `@n (function g(x) … end)`. In the language, a `function` with a name directly in the code for a macro is a definition of the
program, and one in parentheses is a function in another one. The tree of Julia has no parentheses, so the name gets this mark before Julia reads the text.
"""
const LOCAL_MARK = "__local"

"The text with a mark behind the name of each `function` in parentheses. It stands there alone, or as a statement of `(a; b)` or of `(begin a; b end)`."
function mark_local_functions(text)
    occursin("function", text) || return text
    ends = find_local_functions!(Int[], JuliaSyntax.parseall(JuliaSyntax.SyntaxNode, text; keep_parens = true, ignore_errors = true), false)
    bytes = codeunits(text)
    parts = [String(bytes[first+1:last]) for (first, last) in zip([0; ends], [ends; length(bytes)])]
    return join(parts, LOCAL_MARK)
end

"The last bytes of the names of these functions, in the order of the text. `is_enclosed` is whether the node is a value in parentheses, or a statement of such a block."
function find_local_functions!(ends, node, is_enclosed)
    kind = JuliaSyntax.kind(node)
    if kind == K"function" && is_enclosed
        name = first(JuliaSyntax.children(node))
        while JuliaSyntax.kind(name) in KSet"where :: call"
            name = first(JuliaSyntax.children(name))
        end
        JuliaSyntax.kind(name) == K"Identifier" && push!(ends, JuliaSyntax.last_byte(name))
    end
    # A mark such as `@inline` can stand before the function, in the parentheses or before them.
    can_hold_function = kind == K"block" || kind == K"macrocall" && endswith(JuliaSyntax.sourcetext(first(JuliaSyntax.children(node))), r"inline|inbounds")
    are_enclosed = kind == K"parens" || can_hold_function && (is_enclosed || JuliaSyntax.has_flags(node, JuliaSyntax.PARENS_FLAG))
    for child in something(JuliaSyntax.children(node), ())
        # The parentheses of `:(…)` are no part of its code.
        parts = kind == K"quote" && JuliaSyntax.kind(child) == K"parens" ? JuliaSyntax.children(child) : (child,)
        foreach(part -> find_local_functions!(ends, part, are_enclosed), parts)
    end
    return ends
end

function is_local_function(statement)
    is_named_function(statement) || return false
    name = first(split_where(statement.args[1]))
    name = Meta.isexpr(name, :(::), 2) ? name.args[1] : name
    return endswith(string(name.args[1]), LOCAL_MARK)
end

function describe_code_statement(statement)
    check(!Meta.isexpr(statement, :macro))
    return is_definition(statement) && !is_local_function(statement) ? describe_definition(remove_method_marks(statement)) : describe_statement(statement)
end

"A part of a struct: a field, which can have a default value in code for a macro, a text about the next field, or a method."
function describe_struct_part(part)
    Meta.isexpr(part, :global) && return join_parts("global", (called isa Symbol ? describe_name(called) : describe_definition(called; has_values = IS_IN_CODE[]) for called in part.args)...)
    IS_IN_CODE[] || return describe_field(part)
    # A method with a `=` and one with `function` have one description here.
    is_method(part) && return describe_definition(part; has_values = true)
    (part isa String || Meta.isexpr(part, :string)) && return describe_value(part)
    Meta.isexpr(part, :(=), 2) || return describe_field(part)
    return join_parts(describe_typed_parts(part.args[1])..., describe_value(part.args[2]))
end

# The head of a `$` in the tree of a `quote`.
const VALUE_HEAD = Symbol('$')

# A name that stands for the value of a `$` in the code of a `quote`, such as `$12`. No text of a tree has these digits directly behind a `$`.
is_value_mark(name) = occursin(r"^\$\d+$", string(name))

"The code of a `quote`. The description of each `\$` goes into the place of the name that stands for it."
function describe_quote(code)
    check(!IS_IN_QUOTE[])
    values = String[]
    code = replace_values!(values, code)
    IS_IN_QUOTE[] = true
    QUOTED_VALUES[] = values
    text = try
        describe_in_code(describe_code_part, code)
    finally
        IS_IN_QUOTE[] = false
    end
    return join_parts("quote", fill_values(number_quoted_values(text), values))
end

const IS_IN_QUOTE = Ref(false)
const QUOTED_VALUES = Ref(String[])

fill_values(text, values) = sort_union_members(replace(text, r"(?<!\\)\$(\d+)" => mark -> values[parse(Int, mark[2:end])]))

"A text with the members of each `Union{…}` in the order of their texts. In a quote, a member such as `\$a` is a mark for its value, and the marks have another order than the values."
function sort_union_members(text)
    for start in reverse(findall("Union{", text))
        places, depth = [last(start)], 0      # the `{`, each comma between two members, and the `}`
        for place in last(start)+1:ncodeunits(text)
            sign = Char(codeunit(text, place))
            depth += (sign in "{(") - (sign in "})")
            (depth < 0 || depth == 0 && sign == ',') && push!(places, place)
            depth < 0 && break
        end
        depth < 0 || continue
        members = sort!([text[nextind(text, first):prevind(text, last)] for (first, last) in zip(places, places[2:end])])
        text = string(text[1:first(places)], join(members, ","), text[last(places):end])
    end
    return text
end

"The code with a name in the place of each `\$`. A `\$` between two values is an operator."
function replace_values!(values, code)
    code isa QuoteNode && Meta.isexpr(code.value, VALUE_HEAD) && return QuoteNode(replace_values!(values, code.value))
    code isa Expr || return code
    code.head === VALUE_HEAD || return Expr(code.head, map(part -> replace_values!(values, part), code.args)...)
    value = only(code.args)
    push!(values, join_parts("\$", describe_call_value(value)))
    return Symbol("\$", length(values))
end

function describe_value(value)
    value isa Union{Int,Bool,String,Float64,Float32,Char} && return repr(value)
    # `0x1f` is `UInt8(31)`. A number that no `Int` holds is there with its bits.
    value isa Union{UInt8,UInt16,UInt32,UInt64} && return value <= typemax(Int) ? join_parts(typeof(value), Int(value)) : join_parts("reinterpret", typeof(value), reinterpret(Int, value))
    is_symbol(value) && return repr(value.value)
    # `:(1)` is the number itself.
    value isa QuoteNode && return describe_value(value.value)
    # In the tree of Julia, `end` stands only in an index.
    value === :end && return "(end)"
    value in (:Vector, :Tuple, :Type, :Val, :Union) && return describe_name(value)
    (value in VALUE_OPERATORS || haskey(SIGN_FUNCTIONS, value)) && return string(get_sign_function(value))
    # Julia refuses a read of `_` after its parser.
    value === :(:) && return ":"                                 # all places of an index, as in `matrix[:, 1]`
    value isa Symbol && return (check(!is_unused_name(value)); get(C_TYPES, value, describe_variable(value)))
    check(value isa Expr)
    (; head, args) = value
    if head in (:&&, :||)
        return join_parts(head, map(describe_value, args)...)
    elseif head === :kept
        return join_parts(args[1], map(describe_value, args[2:end])...)
    elseif head === :string
        return describe_text(args)
    elseif head === :enclosed
        return describe_last_statement(only(args))
    elseif head in (:block, :if, :try, :let, :(=)) || is_named_function(value)
        # An assignment gives its value only in parentheses, and behind `return` and `=`. The tree of Julia does not show them.
        return describe_last_statement(value)
    elseif head === :quote
        only(args) isa Bool && return describe_value(only(args))
        return describe_quote(only(args))
    elseif is_macro_call(value)
        return describe_macro_call(value)
    elseif head === :where
        return describe_value(open_where_type(value))
    elseif head === :$
        check(IS_IN_TASK[])
        return join_parts("\$", describe_value(only(args)))
    elseif head === :curly || is_named_tuple_type(value)
        return describe_value_type(value)
    elseif is_condition_type(value)
        return "Base.Condition"
    elseif head === :dotted
        # A function that the language reads by its text has no form with a dot.
        has_splat(part) = Meta.isexpr(part, :...) || Meta.isexpr(part, :parameters) && any(has_splat, part.args)
        check(Meta.isexpr(args[1], (:call, :<:)) && !any(has_splat, args[1].args))
        if args[1].args[1] === :(=)
            place, new_value = args[1].args[2:3]
            called = Meta.isexpr(place, :kept) ? place.args[2] : place
            # `[a; b]`, `[a b]` and `[a b; b a]` are calls of a function of the library too.
            is_call = Meta.isexpr(called, :call) && !(called.args[1] in OPERATORS) || Meta.isexpr(called, (:vcat, :typed_vcat, :hcat, :typed_hcat))
            check(place isa Symbol || Meta.isexpr(place, :ref) && length(place.args) > 1 || Meta.isexpr(place, :.) || is_call)
            return join_parts("dotted", join_parts("=", describe_value(place), describe_call_value(new_value)))
        end
        sign, values = args[1].args[1], args[1].args[2:end]
        # `.+(a, b, c)` gives the three elements to one call, and `a .+ b .+ c` makes two calls.
        if sign in (:+, :*) && length(values) > 2 && !any(value -> Meta.isexpr(value, (:kw, :parameters)), values)
            return join_parts("dotted", join_parts(sign, map(describe_value, values)...))
        end
        return join_parts("dotted", describe_value(args[1]))
    elseif head === :.
        check(length(args) == 2 && args[2] isa QuoteNode && args[2].value isa Symbol && is_name(args[2].value))
        return join_parts(".", describe_value(args[1]), args[2].value)
    elseif head in (:atomic, :updated, :swapped)
        # The order stands behind the object. The old value of an update has none, because its read is a part of the write.
        object, name = first(args).args
        order = ":$(length(args) == 2 ? args[2] : :sequentially_consistent)"
        check(is_name(name.value))
        return join_parts(".", describe_value(object), (head === :atomic ? [order] : head === :swapped ? [order, "@atomic"] : ["@atomic"])..., name.value)
    elseif head === :ref
        # Only the program says whether the name in `name[]` is a type or a variable.
        length(args) == 1 && (args[1] isa Symbol || Meta.isexpr(args[1], :curly) || is_condition_type(args[1]) || is_named_tuple_type(args[1])) && return join_parts("empty", describe_value_type(args[1]))
        return join_parts("index", describe_value(args[1]), map(describe_call_value, args[2:end])...)
    elseif head === :vect
        isempty(args) && return join_parts("empty", "Any")
        return join_parts("array", map(describe_call_value, args)...)
    elseif head in (:hcat, :typed_hcat) || head in (:vcat, :typed_vcat) && any(part -> Meta.isexpr(part, :row), args)
        return describe_matrix(head, args)
    elseif head in (:vcat, :typed_vcat)
        # `[a; b]` is a call of a function of the library in the tree of Giulia. `[;]` has no part.
        check(length(args) > (head === :typed_vcat) && !any(part -> Meta.isexpr(part, (:parameters, :(=), :kw)), args))
        return describe_value(Expr(:call, head, args...))
    elseif head === :comprehension
        return join_parts("rule", "-", describe_rule(only(args)), describe_joined_count(only(args))...)
    elseif head === :typed_comprehension
        return join_parts("rule", describe_type(args[1]), describe_rule(args[2]), describe_joined_count(args[2])...)
    elseif head === :flatten
        return join_parts("Base.Flatten", describe_value(only(args)))
    elseif head === :generator
        return describe_generator(value)
    elseif head === :tuple && (length(args) == 1 && Meta.isexpr(args[1], :parameters) || any(part -> Meta.isexpr(part, (:(=), :kw)), args))
        return join_parts("named", describe_named_parts(args)...)
    elseif head === :tuple
        check(!any(part -> Meta.isexpr(part, (:parameters, :(=), :kw)), args))
        return join_parts("tuple", map(describe_call_value, args)...)
    elseif head === :-> || head === :function
        check(length(args) == 2)
        signature = args[1]
        # The parser of Julia reads `function (x)::Int` too, and then Julia makes no function of it.
        check(head === :-> || Meta.isexpr(signature, :tuple))
        return describe_closure("-", Meta.isexpr(signature, :tuple) ? signature.args : [signature], nothing, args[2])
    elseif head === :do
        # The closure of a `do` block is the first value of the call.
        call, closure = args
        check(Meta.isexpr(call, :call))
        place = length(call.args) > 1 && Meta.isexpr(call.args[2], :parameters) ? 3 : 2
        return describe_value(Expr(:call, call.args[1:(place - 1)]..., closure, call.args[place:end]...))
    elseif head === :(::)
        check(length(args) == 2)
        return join_parts("::", describe_value(args[1]), describe_type(args[2]))
    elseif head === :(<:)
        # `S <: T` is no call in the tree of Julia.
        check(length(args) == 2)
        return join_parts("<:", map(describe_value, args)...)
    elseif is_command(value)
        return describe_command(args[3])
    elseif is_pattern(value)
        return describe_pattern(args[1], args[3:end]...)
    elseif head === :macrocall && args[1] === Symbol("@isdefined")
        check(length(args) == 3 && args[3] isa Symbol)
        return join_parts("isdefined", describe_value(args[3]))
    elseif is_preserve(value)
        return describe_preserve(args, describe_last_statement)
    elseif is_async(value)
        # `@async value` holds the function `() -> value`. A `@spawn` can have a pool before its value.
        has_pool = is_spawn(args[1]) && length(args) == 4 && args[3] in map(QuoteNode, (:default, :interactive, :samepool))
        check(length(args) == 3 || has_pool)
        pool = has_pool ? [describe_value(args[3])] : String[]
        body = args[end]
        code = describe_in_task(() -> describe_closure("-", [], nothing, Meta.isexpr(body, :block) ? body : Expr(:block, body)))
        return join_parts(is_spawn(args[1]) ? "@spawn" : "@async", code, pool...)
    end
    check(head === :call)
    args = [get_sign_function(args[1]); args[2:end]]
    is_condition_type(args[1]) && return describe_call("Base.Condition", args[2:end]; has_keywords = false)
    args[1] == :(GC.gc) && return join_parts("GC.gc", map(describe_value, args[2:end])...)
    args[1] in (:(Base.isempty), :(Base._wait2), :(Random.seed!)) && return describe_call(string(args[1]), args[2:end]; has_keywords = false)
    if Meta.isexpr(args[1], :curly)
        # `Ptr{T}(address)`, `Vector{T}(undef, count)`, `Val{:dark}()`, `Box{Int}(3)` and `new{T}(3)`.
        family = args[1].args[1]
        # `ScopedValue{T}(value)` is the call with a value that has a type.
        family === :ScopedValue && return describe_typed_scoped_value(args)
        if family === :Vector && !(HAS_RUN_BRACES[] && can_be_run_type(args[1]))
            check(!any(part -> Meta.isexpr(part, :(<:)), args[1].args))
            if length(args) == 3 && args[2] === :undef && !Meta.isexpr(args[3], (:kw, :parameters, :...))
                return join_parts(describe_type(args[1]), "undef", describe_value(args[3]))
            end
            return describe_call(describe_type(args[1]), args[2:end]; has_keywords = true)
        end
        family === :NamedTuple && return describe_computed_names(args)
        if family === :NTuple && length(args[1].args) == 3 && length(args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters, :...))
            # `NTuple{4,UInt8}(values)` takes the values and converts them to the type. The code for a macro keeps the call.
            IS_IN_CODE[] && return join_parts(describe_value(args[1]), describe_value(args[2]))
            return join_parts("convert", describe_value(args[1]), join_parts("NTuple", describe_value(args[1].args[3]), describe_value(args[2]), describe_value(args[1].args[2])))
        end
        # The reader takes `Ptr{T}(address = 1)` too, with one value. The check of the types refuses the keyword.
        value_count = sum(argument -> Meta.isexpr(argument, :parameters) ? length(argument.args) : 1, args[2:end]; init = 0)
        # The language refuses the call of a `Union{…}` or a `Tuple{…}`. When only the run knows the type, the run gives the error.
        is_run_type = HAS_RUN_BRACES[] && family in (:Union, :Tuple) && can_be_run_type(args[1])
        check(is_run_type || !(family in (:Union, :Tuple, :NTuple, :Type)))
        check((family !== :Ptr || value_count == 1) && (family !== :Val || length(args) == 1))
        check(family in (:Ptr, :Val) || !any(part -> Meta.isexpr(part, :(<:), 1), args[1].args))
        return describe_call(describe_value_type(args[1]), args[2:end]; has_keywords = family !== :new)
    elseif !(args[1] isa Symbol) || args[1] === :end                     # `end` is a value in an index
        check(!is_named_tuple_type(args[1]))
        return describe_call("call", args; has_keywords = true)
    end
    args[1] === :ccall && return describe_c_call(args)
    args == [:NamedTuple] && return "(named)"
    args[1] === :hasmethod && return describe_question(args)
    args[1] === :applicable && check(length(args) > 1 && !any(argument -> Meta.isexpr(argument, (:kw, :parameters, :...)), args))
    args[1] === :with && return describe_with(args)
    args[1] === :disable_sigint && check(length(args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters)))
    args[1] === :invoke && return describe_invoke(args)
    args[1] === :rand && return describe_random(args)
    # Julia reads `a ~ b` as a call with two values, for which it has no method. The elements of a list can be one value, as in `~(items...)`.
    check(args[1] !== :~ || length(args) == 2 || any(is_list, args))
    any(argument -> Meta.isexpr(argument, :...), args) && return describe_list_call(args)
    args[1] === :which && length(args) != 2 && return describe_signature_question(args)
    args[1] === :run_in_arena && check(is_arena_call(args[2:end]))
    args[1] in (:make_beside, :place_beside) && check(length(args) == 3 && !any(argument -> Meta.isexpr(argument, (:kw, :parameters)), args))
    args[1] === :search_arena && check(length(args) == 1)
    args[1] === :set_search_limit! && check(length(args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters)))
    if args[1] === :isa
        check(length(args) == 3)
        # A type that only the run knows is a value, as in `x isa typeof(y)`.
        is_written = args[3] isa Symbol || Meta.isexpr(args[3], :curly) || is_condition_type(args[3]) || is_named_tuple_type(args[3])
        return join_parts("isa", describe_value(args[2]), is_written ? describe_value_type(args[3]) : describe_value(args[3]))
    end
    args[1] === :Tuple && return describe_tuple_call(args)
    # `(<:)(a, b)` is `a <: b`.
    args[1] === :(<:) && return describe_value(Expr(:(<:), args[2:end]...))
    any(argument -> Meta.isexpr(argument, (:kw, :parameters)), args) && return describe_call(get(C_TYPES, args[1], args[1]), args[2:end]; has_keywords = !(args[1] in OPERATORS))
    values = map(describe_value, args[2:end])
    # The language has `a + b + c` as `(a + b) + c`.
    args[1] in (:+, :*, :|, :&) && length(values) > 2 && return foldl((left, right) -> join_parts(args[1], left, right), values)
    check(args[1] in OPERATORS || haskey(SIGN_FUNCTIONS, args[1]) || is_name(args[1]) && !(args[1] in (:Type, :Ptr, :Nothing, :DataType, :Any, :Union, :Tuple, :NTuple, :NamedTuple, :nothing, :Cvoid, :begin, :end)))
    return join_parts(get(C_TYPES, args[1], args[1]), values...)
end

"`NamedTuple{names}(values)`: the names, and the elements of one list. The types of the parts are not in the text."
function describe_computed_names(args)
    check(length(args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters, :...)) && length(args[1].args) == 2 && !Meta.isexpr(args[1].args[2], :(<:)))
    return join_parts("NamedTuple", describe_value(args[1].args[2]), join_parts("...", describe_value(args[2])))
end

"`Tuple(items)`: the elements of one list."
function describe_tuple_call(args)
    check(length(args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters, :...)))
    return join_parts("Tuple", join_parts("...", describe_value(args[2])))
end

"`rand()` has at most two values, and the first one can be a range without a step."
function describe_random(args)
    check(length(args) <= 3 && !any(argument -> Meta.isexpr(argument, (:kw, :parameters)), args) && !any(argument -> Meta.isexpr(argument, :call, 4) && argument.args[1] === :(:), args))
    return join_parts("rand", map(describe_value, args[2:end])...)
end

"A value of a call, of an array or of a tuple, or a list whose elements are such values."
describe_call_value(value) = Meta.isexpr(value, :..., 1) ? join_parts("...", describe_value(only(value.args))) : describe_value(value)

"`f(title, row...)`, `(+)(pair...)` or `+(pair...)`."
function describe_list_call(args)
    is_operator = args[1] in VALUE_OPERATORS && !(args[1] in FIXED_OPERATORS) || haskey(SIGN_FUNCTIONS, args[1])
    check(is_operator || is_name(args[1]) && !(args[1] in OPERATORS))
    return describe_call(get(C_TYPES, args[1], args[1]), args[2:end]; has_keywords = !is_operator)
end

"A call of a function or of a type with its values and its keywords."
function describe_call(name, arguments; has_keywords)
    positional, keywords = split_keywords(arguments)
    # In a call, `name = value` is a keyword too. The language takes the keywords after the other values.
    first_keyword = findfirst(argument -> Meta.isexpr(argument, :kw), positional)
    if first_keyword !== nothing
        check(all(argument -> Meta.isexpr(argument, :kw), positional[first_keyword:end]))
        keywords = [positional[first_keyword:end]; keywords]
        positional = positional[1:(first_keyword - 1)]
    end
    check(has_keywords || isempty(keywords))
    check(allunique(map(describe_call_keyword_name, filter(keyword -> !is_list(keyword), keywords))))
    return join_parts(name, map(describe_call_value, positional)..., map(describe_call_keyword, keywords)...)
end

"Whether a value is the elements of a list, `items...`."
is_list(value) = Meta.isexpr(value, :..., 1)

"A keyword of a call, or a list with keywords, `options...`, which has no name."
function describe_call_keyword(keyword)
    is_list(keyword) && return join_parts("kw", describe_call_value(keyword))
    return join_parts("kw", describe_call_keyword_name(keyword), describe_value(keyword isa Symbol ? keyword : keyword.args[2]))
end

function describe_typed_scoped_value(args)
    check(length(args) == 2 && length(args[1].args) == 2 && !Meta.isexpr(args[2], (:kw, :parameters)))
    return join_parts("ScopedValue", join_parts("::", describe_value(args[2]), describe_type(args[1].args[2])))
end

"Whether `run_in_arena` has one function, and no other keyword than `search_after`."
function is_arena_call(values)
    is_named(value) = Meta.isexpr(value, (:kw, :parameters))
    keywords = [keyword for value in filter(is_named, values) for keyword in (value.head === :kw ? [value] : value.args)]
    return count(!is_named, values) == 1 && all(keyword -> keyword === :search_after || Meta.isexpr(keyword, :kw, 2) && keyword.args[1] === :search_after, keywords)
end

"`with(f, NAME => value)` with one pair or more. Only a `with` has pairs."
function describe_with(args)
    check(length(args) > 2)
    pairs = map(args[3:end]) do pair
        check(Meta.isexpr(pair, :call, 3) && pair.args[1] === :(=>) && pair.args[2] isa Symbol)
        return join_parts("=>", describe_variable(pair.args[2]), describe_value(pair.args[3]))
    end
    return join_parts("with", describe_value(args[2]), pairs...)
end

"The name of a keyword of a call: `name = value`, or `name` alone after the `;`."
function describe_call_keyword_name(keyword)
    keyword isa Symbol && return describe_variable(keyword)
    check(Meta.isexpr(keyword, :kw, 2) && keyword.args[1] isa Symbol)
    # The name before a `=` is no variable, so it can be `Vector`.
    return describe_name(keyword.args[1])
end

"""
The loops of a list from a rule: the outermost one, whose innermost block adds the element. The tree of Julia has the next loop as the element of the outer one. Only the first `for` can have loops
with a `,` between them, and they stand in the order of the text.
"""
function describe_rule(rule, is_first = true)
    is_flat = Meta.isexpr(rule, :flatten)
    outer = is_flat ? only(rule.args) : rule
    check(Meta.isexpr(outer, :generator))
    heads, condition = list_rule_heads(outer)
    check(is_first || length(heads) == 1)
    check(length(heads) <= 2 || is_flat || condition !== nothing)          # an array with three dimensions
    check_joined_heads(heads)
    inner = is_flat ? describe_rule(outer.args[1], false) : join_parts("add", describe_value(outer.args[1]))
    condition === nothing || (inner = join_parts("if", describe_value(something(condition)), join_parts("block", inner), join_parts("block")))
    return foldr(describe_rule_loop, heads; init = inner)
end

"The loops of one `for` in a list, and the test behind them as a `Some`, or `nothing`."
function list_rule_heads(generator)
    heads = generator.args[2:end]
    length(heads) == 1 && Meta.isexpr(heads[1], :filter) || return heads, nothing
    return heads[1].args[2:end], Some(heads[1].args[1])
end

"How many loops of a list have a `,` between them, as the last part of its description, which has none for one loop."
function describe_joined_count(rule)
    generator = Meta.isexpr(rule, :flatten) ? only(rule.args) : rule
    count = length(list_rule_heads(generator)[1])
    return count == 1 ? [] : [string(count)]
end

"The values behind a `,` see no variable before it, and give no variable a value. No two of these loops have one variable."
function check_joined_heads(heads)
    names = Symbol[]
    for head in heads
        found = filter(name -> !is_unused_name(name), Meta.isexpr(head.args[1], :tuple) ? filter(part -> part isa Symbol, head.args[1].args) : [head.args[1]])
        check(isempty(names) || !any(name -> has_symbol(head.args[2], name), names) && !gives_variable(head.args[2]))
        check(isempty(intersect(names, found)))
        append!(names, found)
    end
end

has_symbol(value, name) = value === name || value isa Expr && any(part -> has_symbol(part, name), value.args)

"Whether a value gives a variable of the code around it a value."
function gives_variable(value)
    value isa Expr && !(value.head in (:->, :function, :do, :let, :quote)) || return false
    value.head === :comprehension && return gives_variable(last(list_rule_heads(Meta.isexpr(value.args[1], :flatten) ? only(value.args[1].args) : value.args[1])[1][1].args))
    value.head === :typed_comprehension && return gives_variable(Expr(:comprehension, value.args[2]))
    value.head in (:kw, :parameters) && return any(gives_variable, value.args)
    return value.head === :(=) && value.args[1] isa Union{Symbol,Expr} && !Meta.isexpr(value.args[1], (:call, :ref, :.)) || any(gives_variable, value.args)
end

function describe_rule_loop(head, inner)
    check(Meta.isexpr(head, :(=), 2) && (head.args[1] isa Symbol || Meta.isexpr(head.args[1], :tuple)))
    name, values = head.args
    name isa Symbol || return join_parts("for", "", describe_value(values), join_parts("block", inner), describe_part_names(name))
    return join_parts("for", describe_part_name(name), describe_value(values), join_parts("block", inner))
end

"""
A list from a rule without brackets as the calls that Julia makes from it: `Base.Generator(x -> f(x), Base.Filter(x -> test(x), items))`. When the value is the variable itself, Julia has
`identity` in the place of the closure, and the language has the name of the variable.
"""
function describe_generator(rule)
    check(length(rule.args) == 2)                                # two loops with a `,` between them make a matrix
    value, head = rule.args
    condition = nothing
    if Meta.isexpr(head, :filter)
        check(length(head.args) == 2)
        condition, head = head.args
    end
    check(Meta.isexpr(head, :(=), 2) && (head.args[1] isa Symbol || Meta.isexpr(head.args[1], :tuple)))
    name, values = head.args
    name isa Symbol ? describe_part_name(name) : describe_part_names(name)
    make_closure(value) = describe_closure("-", [name], nothing, Expr(:block, value))
    items = condition === nothing ? describe_value(values) : join_parts("Base.Filter", make_closure(condition), describe_value(values))
    return join_parts("Base.Generator", is_same_name(name, value) && !is_unused_name(name) ? describe_quoted_name(name) : make_closure(value), items)
end

"Whether two parts of a rule are one name. In a quote, each `\$` has a mark of its own here, and the compiler has one mark for `\$name` and `\$name`."
function is_same_name(name, value)
    is_value_mark(name) && is_value_mark(value) || return name === value
    texts = [QUOTED_VALUES[][parse(Int, string(mark)[2:end])] for mark in (name, value)]
    return allequal(texts) && occursin(r"^\(\$ [^() ]+\)$", texts[1])
end

describe_quoted_name(name) = is_value_mark(name) ? join_parts("symbol", name) : repr(Symbol(name))

"The parts of `(width = 3,)` or of `(; width, size.height, depth = 4, options...)`. Only behind the `;`, a variable or a field gives its name, and a list can stand."
function describe_named_parts(args)
    is_behind_sign = Meta.isexpr(args[1], :parameters)
    check(!is_behind_sign || length(args) == 1)                  # Julia refuses `(y = 1, ; z = 2)` after its parser
    parts = map(is_behind_sign ? args[1].args : args) do part
        Meta.isexpr(part, (:(=), :kw), 2) && part.args[1] isa Symbol && return (part.args[1], part.args[2])
        is_behind_sign && is_list(part) && return (nothing, part)
        check(is_behind_sign && (part isa Symbol || Meta.isexpr(part, :(.), 2) && part.args[2] isa QuoteNode && part.args[2].value isa Symbol))
        return part isa Symbol ? (part, part) : (part.args[2].value, part)
    end
    check(allunique(filter(!isnothing, map(first, parts))))
    return [name === nothing ? join_parts("kw", describe_call_value(value)) : join_parts("kw", describe_name(name), describe_value(value)) for (name, value) in parts]
end

"`hasmethod(f, Tuple{T...})` with a function, and with types that the text or the run gives. The names of keywords can stand behind the types."
function describe_question(args)
    check(3 <= length(args) <= 4 && !any(argument -> Meta.isexpr(argument, (:kw, :parameters)), args))
    return join_parts("hasmethod", describe_value(args[2]), describe_asked_types(args[3]), map(describe_value, args[4:end])...)
end

"`which(f, Tuple{T...})` with the name of a function."
function describe_signature_question(args)
    check(length(args) == 3 && args[2] isa Symbol)
    return join_parts("which", describe_variable(args[2]), describe_asked_types(args[3]))
end

"The types of a question. The tree of Julia does not show whether a name is a variable, so each part can be a type or a value that gives one."
function describe_asked_types(tuple)
    Meta.isexpr(tuple, :where) && return describe_asked_types(open_where_type(tuple))
    check(Meta.isexpr(tuple, :curly) && tuple.args[1] === :Tuple)
    return join_parts("curly", "Tuple", map(describe_asked_type, tuple.args[2:end])...)
end

function describe_asked_type(type)
    description = find_description(describe_type, type)
    description === nothing || return description
    return Meta.isexpr(type, :curly, 2) && type.args[1] === :Type ? string("Type{", describe_value(type.args[2]), "}") : describe_value(type)
end

"`invoke(f, Tuple{T...}, values...)`: the call `f(values...)`, and the types."
function describe_invoke(args)
    has_parameters = length(args) > 1 && Meta.isexpr(args[2], :parameters)
    parts = has_parameters ? [args[1]; args[3:end]] : args
    check(length(parts) >= 3)
    # The method of `hash` for each value.
    parts[2] === :hash && parts[3] in (:(Tuple{Any,UInt64}), :(Tuple{Any,UInt})) && length(parts) == 5 && !has_parameters && return describe_value(:(hash(objectid($(parts[4])), $(parts[5]))))
    types = describe_question_types(parts)
    return join_parts("invoke", describe_value(Expr(:call, parts[2], (has_parameters ? args[2:2] : [])..., parts[4:end]...)), types)
end

function describe_question_types(args)
    tuple = Meta.isexpr(args[3], :where) ? open_where_type(args[3]) : args[3]
    check(args[2] isa Symbol && Meta.isexpr(tuple, :curly) && tuple.args[1] === :Tuple)
    return join_parts("curly", "Tuple", map(describe_type, tuple.args[2:end])...)
end

function describe_c_call(args)
    if args[2] == QuoteNode(:jl_set_task_tid)
        # The choice of a thread for a task is the one C function of Julia itself.
        check(length(args) == 6 && args[3] in (:Cint, :Int32) && args[4] in (:((Any, Cint)), :((Any, Int32))))
        return join_parts("%jl_set_task_tid", describe_value(args[5]), describe_value(args[6]))
    end
    check(length(args) >= 4 && Meta.isexpr(args[2], :tuple, 2) && args[2].args[1] isa QuoteNode && args[2].args[2] isa Symbol)
    check(args[2].args[1].value isa Symbol && Meta.isexpr(args[4], :tuple))
    return join_parts("ccall", args[2].args[1].value, args[2].args[2], args[3] === :Cvoid ? "Cvoid" : describe_type(args[3]), join_parts(map(describe_type, args[4].args)...),
                      map(describe_value, args[5:end])...)
end

end

"The definitions of a text as the compiler reads them, or `nothing` when it rejects the text. `expected` are those of the parser of Julia."
function describe_definitions(text::String, expected = nothing)
    names = Compiler.make_names()
    reading = Compiler.read_definitions(text, names)
    isempty(reading.error_lines) || return nothing
    return describe_trees(names, [definition.tree for definition in reading.definitions], expected)
end

"Whether the block of a method is one value. A function in the block can have a mark of its own, and it stands in more parentheses."
function has_value_mark(text)
    occursin(JuliaReader.VALUE_MARK, text) || return false
    depth = 0
    for part in eachmatch(r"""\"(?:\\.|[^\"\\])*\"|'(?:\\.|[^'\\])+'|\(=value|[()]""", chopprefix(text, "(noinline "))
        part.match == "(=value" && depth == 1 && return true
        depth += startswith(part.match, '(') - (part.match == ")")
    end
    return false
end

"Whether a method with `@noinline` in the code for a macro is one without `function`. Such a method of the program itself starts the text."
has_short_method_in_code(text) = any(start -> start > 1 && has_value_mark(SubString(text, start)), first.(findall("(noinline (function ", text)))

"Whether the description of a method with `@noinline` in code gives the one statement of its block as a value."
const HAS_SHORT_METHODS = Ref(false)

"The trees of the compiler. Where the parser of Julia gives a method the one statement of its block as a value, the method has it here too."
function describe_trees(names, trees, expected)
    HAS_SHORT_METHODS[] = expected !== nothing && any(has_short_method_in_code, expected)
    has_value(index) = expected !== nothing && length(expected) == length(trees) && has_value_mark(expected[index])
    return [JuliaReader.number_kept_values(describe_node(names, tree; has_value = has_value(index))) for (index, tree) in enumerate(trees)]
end

function describe_node(names, node; has_value = false)
    (; kind) = node
    (Compiler.is_enclosed_assignment(node) || Compiler.is_keyword_pairs(node)) && return describe_node(names, only(node.children))
    # The reader puts the keywords of a call with a list into one tuple. The test of a list from a rule can stand in a block of its own, which the text does not have.
    children = map(Compiler.get_written_test, Compiler.open_keywords(node.children))
    is_struct = kind in (Compiler.NODE_STRUCT, Compiler.NODE_MUTABLE_STRUCT)
    name = kind in (Compiler.NODE_INTEGER, Compiler.NODE_BOOL, Compiler.NODE_CHARACTER) || node.name == 0 ? "" : names.texts[node.name]
    is_choice = Compiler.is_conditional(node)
    parts = [is_choice && index > 1 ? describe_choice(names, child, false) : Compiler.takes_value(node, index) ? describe_last_statement(names, child; has_value = is_struct) :
             describe_node(names, child; has_value = is_struct) for (index, child) in enumerate(children)]
    join_parts = JuliaReader.join_parts
    if kind == Compiler.NODE_FUNCTION && (value = find_only_block(children[3])) !== nothing && length(value.children) > 1
        parts[3] = describe_path(names, value, true)
    elseif (has_value || HAS_SHORT_METHODS[] && Compiler.has_noinline(node)) && kind == Compiler.NODE_FUNCTION && length(children[3].children) == 1
        parts[3] = join_parts(JuliaReader.VALUE_MARK, describe_closure_block(names, children[3]))
    end
    kind == Compiler.NODE_STRUCT && return join_parts("struct", name, parts...)
    kind == Compiler.NODE_MUTABLE_STRUCT && return join_parts("mutable", name, parts...)
    kind == Compiler.NODE_CONSTANT && return join_parts("const", name, parts...)
    kind == Compiler.NODE_FUNCTION && Compiler.has_noinline(node) && return join_parts("noinline", join_parts("function", Compiler.get_method_name(names, node.name), parts[1:(end - 1)]...))
    kind == Compiler.NODE_FUNCTION && return join_parts("function", Compiler.get_method_name(names, node.name), parts...)
    kind == Compiler.NODE_NOINLINE && return "@noinline"
    kind == Compiler.NODE_MACRO && return "@"
    kind == Compiler.NODE_ATOMIC && return "@atomic"
    kind == Compiler.NODE_MACRO_CALL && return join_parts(name, parts...)
    if kind == Compiler.NODE_QUOTE
        # The names of the values are `$11`, `$12` and so on, and `$210` for the tenth one.
        code = JuliaReader.number_quoted_values(replace(parts[1], r"(?<!\\)\$\d(\d+)" => s"$\1"))
        # A `$` uses its value, so a guard at the end of a block there is a value.
        values = [join_parts("\$", describe_last_statement(names, child)) for child in node.children[2:end]]
        return join_parts("quote", JuliaReader.fill_values(code, values))
    end
    kind == Compiler.NODE_FUNCTION_NAME && return join_parts("function", name)
    kind == Compiler.NODE_LIST && return name == "" ? join_parts(parts...) : join_parts(name, parts...)
    kind == Compiler.NODE_NONE && return "-"
    kind == Compiler.NODE_ABSTRACT_TYPE && return join_parts("abstract", name, parts...)
    kind == Compiler.NODE_SUPERTYPE && return "<:$name"
    kind == Compiler.NODE_TYPED_NAME && return join_parts(name == "" ? "-" : name, parts...)
    kind == Compiler.NODE_KEYWORD && return name == "" ? join_parts("kw", parts...) : join_parts("kw", name, parts...)
    kind == Compiler.NODE_BLOCK && return join_parts("block", parts...)
    kind == Compiler.NODE_ASSIGNMENT && return join_parts("=", parts...)
    kind == Compiler.NODE_IF && return join_parts("if", parts...)
    kind == Compiler.NODE_RETURN && return join_parts("return", parts...)
    kind == Compiler.NODE_INTEGER && return repr(node.name)
    kind == Compiler.NODE_FLOAT && return describe_float(name)
    kind == Compiler.NODE_CHARACTER && return repr(reinterpret(Char, UInt32(node.name)))
    kind == Compiler.NODE_SYMBOL && return JuliaReader.describe_quoted_name(name)
    kind == Compiler.NODE_FIELD_NAME && return ":" * name
    kind == Compiler.NODE_BOOL && return repr(node.name == 1)
    kind == Compiler.NODE_TEXT && return repr(name)
    kind == Compiler.NODE_COMMAND && return join_parts("command", (describe_node(names, word) for word in Compiler.read_command_words(names, name, children).words)...)
    if kind == Compiler.NODE_PATTERN
        flags = Compiler.get_pattern_flags(name)
        return join_parts("@$(first(name))_str", repr(Compiler.read_pattern_text(name)), (isempty(flags) ? () : (repr(flags),))...)
    elseif kind == Compiler.NODE_JOINED_TEXT
        # The first part and each second one after it are fixed texts, which can be empty.
        written = [isodd(index) ? part : join_parts("\$", part) for (index, part) in enumerate(parts) if part != "\"\"" || iseven(index)]
        return join_parts("text", written...)
    end
    kind == Compiler.NODE_NAME && return name
    if kind == Compiler.NODE_CALL && node.name in (Compiler.NAME_HASMETHOD, Compiler.NAME_WHICH) && length(children) > 1 && is_run_type(children[2])
        # The types of a question that the run process answers.
        parts[2] = join_parts("curly", "Tuple", (describe_asked_type(names, type) for type in children[2].children[2:end])...)
    end
    # A new array whose type the compiler knows has no `undef` in its tree. One whose type only the run knows has it as a value.
    kind == Compiler.NODE_CALL && startswith(name, "Vector{") && return join_parts(name, "undef", parts...)
    kind in (Compiler.NODE_CALL, Compiler.NODE_PAIR) && return join_parts(name, parts...)
    kind == Compiler.NODE_INVOKE && return join_parts("invoke", parts...)
    kind == Compiler.NODE_FIELD && return join_parts(".", parts..., name)
    kind == Compiler.NODE_IS_DEFINED && return join_parts("isdefined", parts...)
    kind == Compiler.NODE_DOTTED_CALL && return join_parts("dotted", parts[1])
    kind == Compiler.NODE_ARRAY && return join_parts("array", parts...)
    # The names of two functions of the library can stand behind the loops of a list with a shape.
    kind == Compiler.NODE_LIST_RULE && return join_parts("rule", parts[1:2]..., (node.name == 0 ? [] : [string(node.name)])...)
    kind == Compiler.NODE_ADD && return join_parts("add", parts...)
    kind == Compiler.NODE_EMPTY_ARRAY && return join_parts("empty", parts...)
    kind == Compiler.NODE_LAST_INDEX && return "(end)"
    kind == Compiler.NODE_INDEX && return join_parts(length(parts) == 1 && only(children).kind in (Compiler.NODE_NAME, Compiler.NODE_PARAMETERS) ? "empty" : "index", parts...)
    kind == Compiler.NODE_WHILE && return join_parts("while", parts...)
    kind == Compiler.NODE_FOR && return join_parts("for", name, parts...)
    kind == Compiler.NODE_BREAK && return join_parts("break", parts...)
    kind == Compiler.NODE_KEPT && return join_parts(name, parts...)
    kind == Compiler.NODE_CONTINUE && return "(continue)"
    kind == Compiler.NODE_LABEL && return join_parts("label", name)
    kind == Compiler.NODE_GOTO && return join_parts("goto", name)
    kind == Compiler.NODE_TRY && return join_parts("try", name == "" ? "-" : name, parts...)
    kind == Compiler.NODE_LET && return join_parts("let", parts...)
    kind == Compiler.NODE_LOCAL && return join_parts("local", parts...)
    kind == Compiler.NODE_GLOBAL && return join_parts("global", parts...)
    kind == Compiler.NODE_INSIDE && return join_parts("inside", name)
    kind == Compiler.NODE_C_CALL && return join_parts("ccall", name, parts...)
    # `kind{Int}` with a variable `kind`, or a type with a variable or a call in its braces.
    is_run_type(node) && return string(parts[1], "{", join(map(describe_run_part, children[2:end], parts[2:end]), ","), "}")
    # The tree has `Val{name}` with a variable as `typeof(Val(name))`, and `typeof(x)` of a variable as a call. The parser of Julia does not know the variables, so
    # its tree has the written type, and `JuliaReader` reads `typeof(x)` in a list of types as the type of a function.
    kind == Compiler.NODE_PARAMETERS &&
        return join_parts("curly", name, map(describe_listed_type, children, replace.(parts, r"^\(typeof \(Val ([^() ]+)\)\)$" => s"Val{\1}"))...)
    kind == Compiler.NODE_TYPE_PARAMETERS && return join_parts("where", parts...)
    kind == Compiler.NODE_BRACES && return join_parts("braces", parts...)
    kind == Compiler.NODE_CLOSURE && return join_parts("closure", name == "" ? "-" : name, parts[1], parts[2], describe_closure_block(names, children[3]))
    # `new{typeof(a), T}(a, b)` with a variable `a`.
    kind == Compiler.NODE_VALUE_CALL && children[1].kind == Compiler.NODE_PARAMETERS && children[1].name != 0 && names.texts[children[1].name] == "new" &&
        return join_parts("new{" * join(map(describe_listed_type, children[1].children, [describe_node(names, part) for part in children[1].children]), ",") * "}", parts[2:end]...)
    # A call of a variable is a call as each other one in the tree of Julia.
    if kind == Compiler.NODE_LIST_CALL && children[1].kind == Compiler.NODE_SPLAT_TUPLE
        # The reader puts the values of the call into one tuple.
        children = Compiler.open_keywords(Compiler.list_given_values(node))
        parts = [describe_last_statement(names, child) for child in children]
    end
    # The call `÷(pair...)` keeps its sign in the tree, and the function of the sign is `div`.
    kind == Compiler.NODE_LIST_CALL && name != "" && return join_parts(string(JuliaReader.get_sign_function(Symbol(name))), parts...)
    kind in (Compiler.NODE_VALUE_CALL, Compiler.NODE_LIST_CALL) &&
        return children[1].kind == Compiler.NODE_NAME || is_run_type(children[1]) ? join_parts(parts...) : join_parts("call", parts...)
    kind == Compiler.NODE_TYPED_VALUE && return join_parts("::", parts...)
    kind in (Compiler.NODE_NAMED_TUPLE, Compiler.NODE_SPLAT_NAMED_TUPLE) && return join_parts("named", parts...)
    kind in (Compiler.NODE_TUPLE, Compiler.NODE_SPLAT_TUPLE) && return join_parts(name == "" ? "tuple" : name, parts...)
    kind == Compiler.NODE_SPLAT && return join_parts("...", parts...)
    kind == Compiler.NODE_REQUIRES && return join_parts("requires", parts...)
    kind == Compiler.NODE_DECLARES && return join_parts("declares", parts...)
    # The word `!writes` of a fact is a call of `!` in the tree of Julia.
    if kind == Compiler.NODE_FACT
        word = chopprefix(name, "!")
        fact = isempty(parts) ? word : join_parts(word, parts...)
        return word == name ? fact : join_parts("!", fact)
    end
    kind == Compiler.NODE_PROVIDES && return join_parts("provides", name == "" ? "-" : name, parts...)
    error("a tree holds a node of kind $kind")
end

"A type in a list of types from its node and its description: `Typeof {x}` for `(typeof x)`. The type of a type in braces, as in `typeof(NTuple{4,Int})`, stays a call."
describe_listed_type(node, text) = node.kind == Compiler.NODE_CALL && !occursin("{", text) ? replace(text, r"^\(typeof (.*)\)$" => s"Typeof {\1}") : text

"Whether a node is a type in braces that only the run makes. It has no name, and its first child stands before the braces."
is_run_type(node) = node.kind == Compiler.NODE_PARAMETERS && node.name == 0
has_run_type(node) = is_run_type(node) || any(has_run_type, node.children)
describe_run_part(node, text) = length(node.children) == 1 && only(node.children).kind == Compiler.NODE_NAME ? describe_listed_type(node, text) : text

"A type in a question that the run process answers. `Type{type}` with a variable keeps its braces."
function describe_asked_type(names, node)
    node.kind == Compiler.NODE_PARAMETERS && node.name == Compiler.NAME_TYPE_TYPE && return string("Type{", describe_node(names, only(node.children)), "}")
    return describe_run_part(node, describe_node(names, node))
end

"The block of a closure, where one statement stands as `describe_closure_block` of `JuliaReader` gives it."
function describe_closure_block(names, block)
    length(block.children) == 1 || return describe_path(names, block, true)
    statement = only(block.children)
    # A `begin` block behind a mark.
    statement.kind == Compiler.NODE_BLOCK && return describe_closure_block(names, statement)
    statement.kind == Compiler.NODE_RETURN && length(statement.children) == 1 || return describe_last_statement(names, statement)
    value = only(statement.children)
    # The tree of Julia has no block for `x -> (value;)`.
    return value.kind == Compiler.NODE_BLOCK ? describe_closure_block(names, value) : describe_last_statement(names, value)
end

"The block `(a; b)` of a method such as `f(a) = (a; b)`, which is the block of the method in the tree of Julia, or `nothing`."
function find_only_block(block)
    length(block.children) == 1 && only(block.children).kind == Compiler.NODE_RETURN && length(only(block.children).children) == 1 || return nothing
    value = only(only(block.children).children)
    return value.first == only(block.children).first && value.kind == Compiler.NODE_BLOCK && !Compiler.is_enclosed_assignment(value) ? value : nothing
end

"A node that gives a value, as `describe_last_statement` of `JuliaReader` gives it."
function describe_last_statement(names, node; has_value = false)
    (; kind, children) = node
    join_parts = JuliaReader.join_parts
    Compiler.is_guard(node) && return join_parts(names.texts[node.name], describe_last_statement(names, children[1]), describe_last_statement(names, Compiler.get_guarded_statement(node)))
    kind == Compiler.NODE_BLOCK && !Compiler.is_enclosed_assignment(node) && return describe_path(names, node, true)
    describe_part = Compiler.is_conditional(node) ? describe_choice : describe_path
    kind == Compiler.NODE_IF && return join_parts("if", describe_last_statement(names, children[1]), describe_part(names, children[2], true), describe_part(names, children[3], true))
    kind == Compiler.NODE_TRY && return join_parts("try", node.name == 0 ? "-" : names.texts[node.name], describe_path(names, children[1], true),
                                                   children[2].kind == Compiler.NODE_BLOCK ? describe_path(names, children[2], true) : "-", describe_node(names, children[3]))
    kind == Compiler.NODE_LET && return join_parts("let", describe_node(names, children[1]), describe_path(names, children[2], true))
    return describe_node(names, node; has_value)
end

"The value of a `?`. When it is a block, the tree of Julia has only this block. A `GC.@preserve` is no such block."
function describe_choice(names, block, gives_value)
    value = only(block.children)
    return describe_path(names, value.kind == Compiler.NODE_BLOCK && !Compiler.is_preserve_block(value) ? value : block, gives_value)
end

"A block whose last statement can give its value."
function describe_path(names, block, gives_value)
    (; children) = block
    count = length(children)
    return JuliaReader.join_parts("block", (gives_value && index == count ? describe_last_statement(names, child) : describe_node(names, child) for (index, child) in enumerate(children))...)
end

"A float as the compiler reads its text, as Julia shows it."
function describe_float(text)
    bits = Compiler.read_float_bits(text, 1, ncodeunits(text))
    Compiler.is_single_float_text(text, 1, ncodeunits(text)) && return repr(reinterpret(Float32, UInt32(bits)))
    return repr(reinterpret(Float64, bits))
end
