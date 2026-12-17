# The two questions of the rule, without the type system of Julia: does a type fit a declared type, and does each call that fits one method fit another one?
#
# A description of a type has its name, its parameters, and the type above it. `fits` walks up to the name of the declared type and compares the parameters.
# A type parameter of the declared type takes the first type that it meets, and then each other place must have the same one. A type parameter on the left
# side stands for itself: it only fits itself, and what its limit fits.
# A list of the type parameters that have a type. `is_exact`: it comes from a parameter of a type, as `T` in `Vector{T}`, and not from an argument `x::T`.
struct Binding; variable::TypeVar; value::Any; is_exact::Bool; before::Any; end
find_value(variable, list) = (while list !== nothing; list.variable === variable && return list; list = list.before; end; nothing)
const FREE = Base.IdSet{TypeVar}()                                        # the type parameters of the declared type
const FIXED = Base.IdSet{TypeVar}()                                       # those of the other type
is_free(v) = v isa TypeVar && v in FREE
const ONCE = Base.IdSet{TypeVar}()                                        # those of the declared type that stand at one place only
const TypeOfType = typeof(Type{Int})                                      # the kind of `Type{Int}`, which is no `DataType` in Julia 1.14
const KINDS = Base.IdSet{Any}(Any[DataType, UnionAll, Union, typeof(Union{}), TypeOfType, Core.TypeEgal])      # the types of types
has_parameters(t) = t isa Union{DataType,TypeOfType}
struct Next; call::Any; end                                               # one type for all of them, so Julia compiles each function one time
(next::Next)(list) = next.call(list)::Bool
# Each question gets a list of bindings, and asks `next` with the longer list. So a union can try its second part.
function bind(@nospecialize(v), @nospecialize(t), is_exact::Bool, list::Union{Nothing,Binding}, next::Next)
    found = find_value(v, list)
    found === nothing || return is_exact || !found.is_exact ? is_same(t, found.value, list, next) : fits(t, found.value, list, next)
    t isa Union{Type,TypeVar} || return v.ub === Any && next(Binding(v, t, is_exact, list))
    # A type parameter that only arguments name, and two or more of them, stands for one exact type.
    is_exact || v in ONCE || isconcretetype(t) || t isa TypeVar && !is_free(t) || t isa TypeOfType || return false
    fits(t, v.ub, list, Next(after -> v.lb === Union{} ? next(Binding(v, t, is_exact, after)) : fits(v.lb, t, after, Next(last -> next(Binding(v, t, is_exact, last))))))
end
# A type parameter gets a name of its own only when it is open already, because this copies the whole type.
function open_type(d::UnionAll, variables)
    v = d.var; body = d.body
    if v in FREE || v in FIXED; v = TypeVar(v.name, v.lb, v.ub); body = d{v}; end
    push!(variables, v); variables === FREE && count_uses(v, body) < 2 && push!(ONCE, v); return body
end
count_uses(v, @nospecialize(t)) = t === v ? 1 : t isa Union ? count_uses(v, t.a) + count_uses(v, t.b) : t isa UnionAll ? count_uses(v, t.var.ub) + count_uses(v, t.body) :
    t isa Core.TypeofVararg ? 2count_uses(v, rest_type(t)) + (isdefined(t, :N) && t.N === v) : has_parameters(t) ? sum(p -> count_uses(v, p), t.parameters; init = 0) : 0
function fits(@nospecialize(t), @nospecialize(d), list::Union{Nothing,Binding}, next::Next)
    d === Any && return next(list)
    t === d && !(d isa TypeVar && is_free(d)) && return next(list)
    is_free(d) && return bind(d, t, false, list, next)
    t === Union{} && return next(list)
    t isa Union && return fits(t.a, d, list, next) && fits(t.b, d, list, next)
    t isa UnionAll && return fits(open_type(t, FIXED), d, list, next)
    d isa Union && return fits(t, d.a, list, next) || fits(t, d.b, list, next) || t isa TypeVar && fits(t.ub, d, list, next)
    t isa TypeVar && d isa UnionAll && return fits(t.ub, d, list, next)
    d isa UnionAll && return fits(t, open_type(d, FREE), list, next)
    d isa TypeVar && d.lb !== Union{} && return fits(t, d.lb, list, next)
    t isa TypeVar && return fits(t.ub, d, list, next)
    has_parameters(t) && has_parameters(d) || return false
    t isa TypeOfType && !(d isa TypeOfType) && return !(t.parameters[1] isa TypeVar) && fits(typeof(t.parameters[1]), d, list, next)
    t.name === Tuple.name && d.name === Tuple.name && return fit_lists(collect(Any, t.parameters), collect(Any, d.parameters), list, next)
    t === typeof(Union{}) && d isa TypeOfType && return is_same(Union{}, d.parameters[1], list, next)
    d isa TypeOfType && !(t isa TypeOfType) && return t in KINDS && is_free(d.parameters[1]) && d.parameters[1].ub === Any && find_value(d.parameters[1], list) === nothing && next(list)
    while t.name !== d.name; t === Any && return false; t = supertype(t); end
    return are_same(t.parameters, d.parameters, 1, list, next)
end
are_same(@nospecialize(p), @nospecialize(q), i, list::Union{Nothing,Binding}, next::Next) = length(p) == length(q) && (i > length(p) ? next(list) : is_same(p[i], q[i], list, Next(after -> are_same(p, q, i + 1, after, next))))
function is_same(@nospecialize(p), @nospecialize(q), list::Union{Nothing,Binding}, next::Next)                                        # a parameter of a type must be the same, and not only fit
    is_free(q) && return bind(q, p, true, list, next)
    p === q && return next(list)
    p isa Union{Type,TypeVar} && q isa Union{Type,TypeVar} || return false
    has_parameters(q) && has_parameters(p) && p.name === q.name && p.name !== Tuple.name && return are_same(p.parameters, q.parameters, 1, list, next)
    p isa UnionAll && has_parameters(q) && return false
    return fit_parts(p, q, list, Next(after -> fits(fill_in(q, after), p, after, next)))
end
fit_parts(@nospecialize(p), @nospecialize(q), list::Union{Nothing,Binding}, next::Next) = p isa Union ? fit_parts(p.a, q, list, Next(after -> fit_parts(p.b, q, after, next))) : fits(p, q, list, next)
fill_in(q, list) = q isa Type && Base.has_free_typevars(q) ? (while list !== nothing; q = replace_variable(q, list.variable, list.value); list = list.before; end; q) : q
replace_variable(q, v, value) = try; UnionAll(v, q){value}; catch; q; end
rest_type(p) = isdefined(p, :T) ? p.T : Any
# The arguments of two calls. The last one can stand for any number. A type parameter gets its type from the other arguments before an argument `x::T` looks at it.
function fit_lists(@nospecialize(p), @nospecialize(q), list::Union{Nothing,Binding}, next::Next)
    is_rest(x) = x isa Core.TypeofVararg
    if !isempty(q) && is_rest(q[end])
        short = length(q) - 1; length(p) >= short || return false
        any(is_rest, p[1:min(short, end)]) && return false
        rest = p[short+1:end]
        if isdefined(q[end], :N) && !(is_free(q[end].N) && q[end].N in ONCE)      # the count is a number, which can be a type parameter too
            count = !isempty(rest) && is_rest(rest[end]) ? (isdefined(rest[end], :N) && length(rest) == 1 ? rest[end].N : return false) : length(rest)
            N = q[end].N; inner = next; next = Next(after -> is_same(count, N, after, inner))
        end
        if !isempty(rest) && is_rest(rest[end]); p = Any[p; rest[end]]; rest = Any[rest; rest[end]]; end      # two arguments of the rest show if they must agree
        q = Any[q[1:short]; fill(rest_type(q[end]), length(rest))]; p = Any[is_rest(x) ? rest_type(x) : x for x in p]
    elseif any(is_rest, p)
        return false
    end
    length(p) == length(q) || return false
    order = sort(1:length(q); by = i -> is_free(q[i]))
    return fit_all(p[order], q[order], 1, list, next)
end
fit_all(@nospecialize(p), @nospecialize(q), i, list::Union{Nothing,Binding}, next::Next) = i > length(p) ? next(list) : fits(p[i], q[i], list, Next(after -> fit_all(p, q, i + 1, after, next)))
does_fit(@nospecialize(t), @nospecialize(d)) = (foreach(empty!, (FREE, FIXED, ONCE)); fits(t, d, nothing, Next(_ -> true)))
