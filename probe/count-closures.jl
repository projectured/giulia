# Counts the forms of functions as values in the source of the projectured editor: which forms of closures it has, how they use the variables
# around them, and what a call of a value looks like. It reads only the text, so it expands no macro.
# Run with the folders of the source files:
#   julia --startup-file=no <path>/count-closures.jl <folder>...
const FOLDERS = isempty(ARGS) ? error("give the folders of the source files") : ARGS
const counts = Dict{String,Int}(); const examples = Dict{String,Vector{String}}()
place = Ref(""); functions = Set{Symbol}()
function add!(key, e = nothing)
    counts[key] = get(counts, key, 0) + 1; found = get!(examples, key, String[])
    e === nothing || length(found) >= 3 || push!(found, place[] * "  " * first(replace(string(Base.remove_linenums!(deepcopy(e))), r"\s+" => " "), 110))
end
is_call(e) = e isa Expr && e.head === :call
strip_signature(s) = s isa Expr && s.head in (:where, :(::)) && !(s.head === :(::) && length(s.args) == 1) ? strip_signature(s.args[1]) : s
is_definition(e) = e isa Expr && (e.head === :function || e.head === :(=) && is_call(strip_signature(e.args[1]))) && !isempty(e.args)
function name_of(e)
    s = strip_signature(e.args[1]); is_call(s) || return nothing
    return s.args[1] isa Symbol ? s.args[1] : nothing
end
# The arguments of a closure as a list, and of a definition.
function arguments(e)
    s = strip_signature(e.args[1])
    is_call(s) && return s.args[2:end]
    return s isa Expr && s.head in (:tuple, :block) ? filter(a -> !(a isa LineNumberNode), s.args) : Any[s]
end
function argument_name(a)
    a isa Symbol && return a
    a isa Expr && a.head in (:(::), :kw, :(=), :...) && length(a.args) >= 1 && !(a.head === :(::) && length(a.args) == 1) && return argument_name(a.args[1])
    return nothing
end
names_in(a) = a isa Symbol ? [a] : a isa Expr && a.head === :tuple ? reduce(vcat, map(names_in, a.args); init = Symbol[]) : a isa Expr && a.head in (:(::), :...) && !isempty(a.args) ? names_in(a.args[1]) : Symbol[]
is_closure(e) = e isa Expr && (e.head === :-> || e.head === :function && !isempty(e.args) && !is_call(strip_signature(e.args[1])))
# The names that a body assigns, without those of the functions in it, and how many times.
function assigned!(found, e, inner::Bool)
    e isa Expr || return found
    if is_definition(e)
        n = name_of(e); n === nothing || push!(found, n); inner && assigned!(found, e.args[end], inner); return found
    elseif is_closure(e)
        inner && assigned!(found, e.args[end], inner); return found
    elseif e.head === :for
        for i in (e.args[1] isa Expr && e.args[1].head === :block ? e.args[1].args : Any[e.args[1]]); i isa Expr && append!(found, names_in(i.args[1])); end
    elseif e.head in (:(=), :+=, :-=, :*=, :|=, :&=)
        append!(found, names_in(e.args[1]))
    elseif e.head === :quote || e.head === :macrocall && e.args[1] === Symbol("@quote")
        return found
    end
    foreach(a -> assigned!(found, a, inner), e.args); return found
end
symbols!(found, e) = (e isa Symbol ? push!(found, e) : e isa Expr && e.head === :. ? symbols!(found, e.args[1]) : e isa Expr && e.head !== :quote && foreach(a -> symbols!(found, a), e.args); found)
function has_loop_above(stack) any(s -> s isa Expr && s.head in (:for, :while), stack) end

# Count what one function holds. `locals` are the variables of the functions around a place.
function count_function!(e, name)
    add!("a function"); parameters = Symbol[x for x in map(argument_name, arguments(e)) if x !== nothing]
    for a in arguments(e); a isa Expr && a.head === :parameters && append!(parameters, [x for x in map(argument_name, a.args) if x !== nothing]); end
    before = sum(get(counts, k, 0) for k in ("closure", "local function")); walk(e.args[end], union(Set(parameters), assigned!(Symbol[], e.args[end], false)), e, Any[])
    sum(get(counts, k, 0) for k in ("closure", "local function")) > before && add!("a function with a closure or a local function in it")
end
function count_closure!(e, locals, owner, stack, kind)
    as = arguments(e); plain = filter(a -> !(a isa Expr && a.head === :parameters), as); body = e.args[end]
    add!("closure: $kind", e); add!("closure or local function with $(min(length(plain), 4))$(length(plain) >= 4 ? " or more" : "") arguments")
    has_type(a) = a isa Expr && (a.head === :(::) || a.head === :kw && has_type(a.args[1]))
    isempty(plain) || add!(all(has_type, plain) ? "  each argument has a type" : any(has_type, plain) ? "  some arguments have a type" : "  no argument has a type", e)
    any(a -> a isa Expr && a.head === :..., plain) && add!("  a variable number of arguments", e); length(plain) < length(as) && add!("  keywords", e)
    any(a -> a isa Expr && a.head === :kw, plain) && add!("  default values", e); any(a -> a isa Expr && a.head === :tuple, plain) && add!("  an argument that is a tuple of names", e)
    s = e.args[1]; s isa Expr && s.head === :(::) && length(s.args) == 2 && is_call(strip_signature(s)) && add!("  a written result type", e)
    own = Set{Symbol}(x for x in map(argument_name, as) if x !== nothing); inner = Set(assigned!(Symbol[], body, false))
    used = intersect(symbols!(Set{Symbol}(), body), setdiff(locals, own))
    add!("  uses $(min(length(used), 5))$(length(used) >= 5 ? " or more" : "") variables from outside")
    changed = intersect(inner, setdiff(locals, own)); isempty(changed) || add!("  changes a variable from outside", e)
    all_assigned = assigned!(Symbol[], owner.args[end], true); outer_parameters = Set(x for x in map(argument_name, arguments(owner)) if x !== nothing)
    many = filter(v -> count(==(v), all_assigned) + (v in outer_parameters) > 1, used); isempty(many) || add!("  uses a variable from outside with two or more assignments", e)
    isempty(used) || !has_loop_above(stack) || add!("  is made in a loop")
    any(x -> x isa Expr && (x.head === :return), collect_parts(body)) && add!("  has a return")
    walk(body, union(setdiff(locals, own), own, inner), owner, Any[stack; e])
end
function collect_parts(e, found = Any[]) push!(found, e); e isa Expr && !is_closure(e) && !is_definition(e) && foreach(a -> collect_parts(a, found), e.args); return found end
function walk(e, locals, owner, stack)
    e isa Expr || return
    e.head === :quote && return
    if is_definition(e)
        n = name_of(e); add!("local function"); count_closure!(e, locals, owner, stack, e.head === :function ? "local `function name(...)`" : "local `name(...) = `")
        n === nothing || n in symbols!(Set{Symbol}(), e.args[end]) && add!("  a local function that names itself", e)
        same = n === nothing ? 0 : count(x -> is_definition(x) && name_of(x) === n, collect_all(owner.args[end])); same > 1 && add!("  a local function with two or more methods", e)
        return
    elseif is_closure(e)
        parent = isempty(stack) ? nothing : stack[end]
        add!("closure"); return count_closure!(e, locals, owner, stack, parent isa Expr && parent.head === :do ? "`do`" : e.head === :-> ? "`->`" : "`function (...)`")
    elseif e.head === :do
        add!("  the function before a `do` is $(is_call(e.args[1]) ? e.args[1].args[1] : "?")")
    elseif e.head === :(::) && length(e.args) == 2 && !(isempty(stack) ? false : stack[end] isa Expr && stack[end].head in (:(=), :local) && stack[end].args[1] === e)
        add!("a type of a value, as in `f(x)::Bool`", e)
    elseif is_call(e) && !(e.args[1] isa Symbol && Base.isoperator(e.args[1]))
        f = e.args[1]
        if f isa Symbol && f in locals; add!("call of a variable", e); any(a -> a isa Expr && a.head in (:..., :parameters, :kw), e.args[2:end]) && add!("  with keywords or `...`", e)
        elseif f isa Expr && f.head === :. && f.args[1] isa Symbol && f.args[1] in locals; add!("call of a field of a variable, as in `cell.compute(x)`", e)
        elseif f isa Expr && f.head !== :. && f.head !== :curly; add!("call of another expression, as in `make(1)(2)`", e) end
        for a in e.args[2:end]
            v = a isa Expr && a.head in (:kw,) ? a.args[2] : a
            v isa Symbol && !(v in locals) && f !== :isa || continue
            isuppercase(first(string(v))) && (add!("a type as an argument", e); continue)
            (v in functions ? add!("a function of the editor as an argument", e) : isdefined(Base, v) && getfield(Base, v) isa Function && add!("a function of Julia as an argument", e); v in functions || isdefined(Base, v) && getfield(Base, v) isa Function && add!("    `$v`"))
        end
    end
    foreach(a -> walk(a, locals, owner, Any[stack; e]), e.args)
end
collect_all(e, found = Any[]) = (push!(found, e); e isa Expr && foreach(a -> collect_all(a, found), e.args); found)
function top(e, work)
    e isa Expr || return
    e.head === :quote && return
    is_definition(e) && return work(e)
    foreach(a -> top(a, work), e.args)
end
files = [joinpath(r, f) for d in FOLDERS for (r, _, fs) in walkdir(d) for f in fs if endswith(f, ".jl")]; trees = [f => Meta.parseall(read(f, String); filename = f) for f in files]
for (_, t) in trees; top(t, e -> (n = name_of(e); n === nothing || push!(functions, n))); end
for (f, t) in trees; place[] = basename(f); top(t, e -> count_function!(e, name_of(e))); end
println(length(files), " files, ", length(functions), " names of functions")
for (k, v) in sort(collect(counts), by = x -> (startswith(x[1], "    "), startswith(x[1], "  the function"), -x[2]))
    v < 15 && (startswith(k, "    ") || startswith(k, "  the function")) && continue
    println(lpad(v, 7), "  ", k); for x in examples[k]; println("              ", x); end
end
