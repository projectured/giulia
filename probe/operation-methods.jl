# Do the methods that the projectured editor writes for the operations of the language fit the rules of the plan?
#
# It takes each method of the loaded editor for a function that is an operation of Giulia, and answers four questions:
#   1. Has it a type of the editor at one place or more (proposal P1)?
#   2. What else does it use: any number of arguments, a type parameter, an abstract type of Julia such as `Integer`?
#   3. Which types of the editor lie below an abstract type of Julia such as `AbstractVector`? They get methods of the library of Julia that the editor does not
#      write.
#   4. Does the rule of Giulia select the method that Julia selects? The rule: of the methods that fit, the one wins that accepts the fewest types for this
#      number of arguments. The lists of types hold one type of the editor or more.
# Run in the folder of projectured-julia, with the compiled packages:
#   julia --startup-file=no --compiled-modules=existing --project=environment/all <path>/operation-methods.jl
time_start = time()
using ProjecturedAll
println("load ", round(time() - time_start; digits = 1), " s"); flush(stdout)

const FUNCTIONS = Any[getindex, setindex!, length, push!, pop!, copy, codeunit, ncodeunits, +, -, *, /, ^, div, rem, xor, sqrt, round, &, |, <<, >>>, !, ==, !=, <, >, <=, >=, isless, reinterpret]
find_root(m::Module) = (p = parentmodule(m); p === m || p === Main ? m : find_root(p))
is_editor_module(m::Module) = (name = string(find_root(m)); startswith(name, "Projectured") && !endswith(name, "Test"))
get_places(m::Method) = Base.unwrap_unionall(m.sig).parameters[2:end]
# The types that a place accepts, each part of a union alone, and the limit of a type parameter.
function split_type(@nospecialize(t))
    t isa TypeVar && return split_type(t.ub)
    t isa UnionAll && return split_type(Base.unwrap_unionall(t))
    t isa Union && return Any[split_type(t.a); split_type(t.b)]
    return Any[t]
end
is_editor_type(@nospecialize(t)) = t isa DataType && is_editor_module(t.name.module)
is_rest(@nospecialize(p)) = p isa Core.TypeofVararg
has_editor_place(m) = any(p -> !is_rest(p) && all(is_editor_type, split_type(p)), get_places(m))
show_method(m) = string(replace(string(m), r"@ .* " => "@ "), " ", basename(string(m.file)), ":", m.line)
const JULIA_ABSTRACT = Any[Integer, Signed, Unsigned, Real, Number, AbstractFloat, AbstractString, AbstractChar, AbstractVector, AbstractArray, AbstractDict, AbstractRange, AbstractSet, IO, Function]
uses_julia_abstract(@nospecialize(t)) = t isa DataType && isabstracttype(t) && t !== Any && !is_editor_type(t)

# ── 1 and 2: the methods ───────────────────────────────────────────────────
own = Dict{Any,Vector{Method}}(f => [m for m in methods(f) if is_editor_module(m.module)] for f in FUNCTIONS)
println("\n", rpad("function", 14), lpad("methods", 9), lpad("no editor type", 16), lpad("any number", 12), lpad("parameter", 11), lpad("Julia abstract", 16), lpad("arguments", 14))
for f in FUNCTIONS
    ms = own[f]; isempty(ms) && continue
    counts = sort!(unique(length(get_places(m)) for m in ms))
    println(rpad(string(f), 14), lpad(length(ms), 9), lpad(count(!has_editor_place, ms), 16), lpad(count(m -> any(is_rest, get_places(m)), ms), 12),
            lpad(count(m -> m.sig isa UnionAll, ms), 11), lpad(count(m -> any(p -> any(uses_julia_abstract, split_type(is_rest(p) ? (isdefined(p, :T) ? p.T : Any) : p)), get_places(m)), ms), 16), lpad(join(counts, ", "), 14))
end
println(rpad("all", 14), lpad(sum(length, values(own)), 9), lpad(sum(ms -> count(!has_editor_place, ms), values(own)), 16))
for f in FUNCTIONS, m in own[f]; has_editor_place(m) || println("NO EDITOR TYPE: ", show_method(m)); end
abstract_uses = Dict{Any,Int}()
for ms in values(own), m in ms, p in get_places(m), t in split_type(is_rest(p) ? (isdefined(p, :T) ? p.T : Any) : p); uses_julia_abstract(t) && (abstract_uses[t.name.name] = get(abstract_uses, t.name.name, 0) + 1); end
println("abstract types of Julia at a place: ", join((string(t, " ", n) for (t, n) in sort!(collect(abstract_uses); by = last, rev = true)), ", "))
for f in FUNCTIONS, m in own[f]; f in (+, -, *, /, ==, <, isless) && length(get_places(m)) > 2 && println("AN OPERATOR WITH MORE THAN TWO ARGUMENTS: ", show_method(m)); end
flush(stdout)

# ── 3: the types of the editor below a type of Julia ───────────────────────
const EDITOR_TYPES = let found = Base.IdSet{Any}(), seen = Base.IdSet{Module}()
    function walk(m)
        m in seen && return; push!(seen, m)
        for n in names(m; all = true, imported = false)
            isdefined(m, n) || continue; x = getfield(m, n)
            x isa Module && parentmodule(x) === m && x !== m && walk(x)
            x isa Type && !(x isa Union) && !(x <: Function) && is_editor_type(Base.unwrap_unionall(x)) && push!(found, x)      # Julia makes a type for each function
        end
    end
    for m in values(Base.loaded_modules); is_editor_module(m) && walk(m); end
    collect(found)
end
# A type with parameters stands for the types that exist in memory, or for the one with the limits of its parameters.
function find_exact_types(@nospecialize(t))
    t isa DataType && return isconcretetype(t) ? Any[t] : Any[]
    name = Base.unwrap_unionall(t).name; found = Any[x for x in collect(name.cache) if x isa DataType && isconcretetype(x)]
    isempty(found) || return first(sort!(found; by = string), 2)
    made = try; Base.unwrap_unionall(t).name.wrapper{(v isa TypeVar ? v.ub : v for v in Base.unwrap_unionall(t).parameters)...}; catch; nothing; end
    return made !== nothing && isconcretetype(made) ? Any[made] : Any[]
end
const EXACT = unique(Any[x for t in EDITOR_TYPES for x in find_exact_types(t)])
function find_julia_parent(@nospecialize(t))                              # the first type above that Julia defines, but for `Any`
    while t !== Any; is_editor_type(t) || return t; t = supertype(t); end
    return nothing
end
parents = Dict{Any,Vector{Any}}()
for t in EXACT; p = find_julia_parent(t); p === nothing || push!(get!(parents, Base.unwrap_unionall(p).name.name, Any[]), t); end
println("\n", length(EDITOR_TYPES), " types of the editor, ", length(EXACT), " exact ones in this probe")
for (p, ts) in sort!(collect(parents); by = x -> -length(x[2])); println("below `", p, "`: ", length(unique(t.name for t in ts)), " types: ", join(first(sort!(unique(string(t.name.name) for t in ts)), 8), ", ")); end
flush(stdout)

# ── 4: the rule ────────────────────────────────────────────────────────────
const FEWER = Dict{Tuple{Method,Method,Int},Bool}()
accepts_fewer(a, b, count) = get!(() -> typeintersect(a.sig, Tuple{Vararg{Any,count + 1}}) <: b.sig, FEWER, (a, b, count))
function find_fitting_methods(methods, @nospecialize(signature))           # a loop, because Julia compiles a closure that holds a type again for each type
    found = Method[]
    for m in methods; signature <: m.sig && push!(found, m); end
    return found
end
function select_by_rule(fitting, count)
    isempty(fitting) && return :none
    winner = findfirst(m -> all(o -> o === m || accepts_fewer(m, o, count) && (!accepts_fewer(o, m, count) || m.sig <: o.sig), fitting), fitting)
    return winner === nothing ? :many : fitting[winner]
end
is_fallback(m) = all(p -> is_rest(p) || p === Any || p isa TypeVar && p.ub === Any, get_places(m))
const LANGUAGE_TYPES = Any[Int, UInt8, Float64, Bool, Char, Symbol, String, Nothing, DataType, Vector{Int}, Vector{Any}, Vector{String}]
const PLACE_TYPES = Dict{Any,Vector{Any}}()
special = Any[t for ts in values(parents) for t in ts]                    # those of the third question
verdicts = Dict{Any,Int}(); examples = Dict{Any,String}(); from_julia = Dict{Any,Set{Any}}(); lists = 0
function check!(@nospecialize(f), list::Vector{Any})
    global lists += 1
    signature = Tuple{typeof(f),list...}; theirs = (r = Base._which(signature; raise = false); r === nothing ? nothing : r.method)
    ours = select_by_rule(find_fitting_methods(own[f], signature), length(list))
    verdict = if ours isa Method
        theirs === ours ? "the same method of the editor" : theirs === nothing ? "the rule selects, Julia finds no winner" : is_editor_module(theirs.module) ? "another method of the editor" : "Julia selects a method of its library, the rule one of the editor"
    elseif ours === :many
        theirs === nothing ? "both find no winner" : "only Julia finds a winner"
    else
        theirs === nothing ? "no method" : is_fallback(theirs) ? "the fallback" : "a method of the library of Julia"
    end
    verdicts[(f, verdict)] = get(verdicts, (f, verdict), 0) + 1
    get!(examples, (f, verdict), string(join(list, ", "), theirs === nothing ? "" : " → " * show_method(theirs)))
    verdict == "a method of the library of Julia" && push!(get!(Set{Any}, from_julia, (f, theirs)), list)
    return nothing
end
# For each method: the types that fit each place, at most 12 of the editor and those of the language.
function find_place_types(@nospecialize(p), sig)
    p = is_rest(p) ? (isdefined(p, :T) ? p.T : Any) : p; whole = Base.has_free_typevars(p) ? Base.rewrap_unionall(p, sig) : p
    haskey(PLACE_TYPES, whole) && return PLACE_TYPES[whole]
    fitting = whole === Any ? special : find_below(EXACT, whole)
    if isempty(fitting)                                                   # the type of the place with the limits of its parameters, such as `CellVector{Any,ReactiveCell}`
        for t in split_type(whole)
            made = try; t.name.wrapper{(v isa TypeVar ? v.ub : v for v in t.parameters)...}; catch; nothing; end
            made isa DataType && isconcretetype(made) && made <: whole && push!(fitting, made)
        end
    end
    return PLACE_TYPES[whole] = Any[fitting[1:max(1, length(fitting) ÷ 12):end]; find_below(LANGUAGE_TYPES, whole)]
end
function find_below(types, @nospecialize(above))
    found = Any[]
    for t in types; t <: above && push!(found, t); end
    return found
end
for f in FUNCTIONS
    seen = Set{UInt}(); add(list) = any(is_editor_type, list) && (key = objectid(Tuple{list...})) ∉ seen && (push!(seen, key); check!(f, list))
    for m in own[f]
        places = Any[find_place_types(p, m.sig) for p in get_places(m)]; any(isempty, places) && (println("NO TYPE FITS: ", show_method(m)); continue)
        for list in Iterators.product(places...); add(Any[list...]); end
        # The same method with one place that has another type, so also lists that this method does not take.
        for i in eachindex(places), other in Any[LANGUAGE_TYPES; special[1:max(1, length(special) ÷ 12):end]]; list = Any[first(p) for p in places]; list[i] = other; add(list); end
    end
    counts = f in (length, pop!, copy, !, sqrt, round, ncodeunits) ? (1,) : f === getindex ? (1, 2) : f === setindex! ? (2, 3) : f === (-) ? (1, 2) : (2,)
    for t in special, n in counts, second in (n == 1 ? (nothing,) : (t, Int, String, Vector{Int})); add(n == 1 ? Any[t] : n == 2 ? Any[t, second] : Any[t, Int, second]); end
end
println("\n", lists, " lists of types with a type of the editor, ", round(time() - time_start; digits = 1), " s")
total = Dict{String,Int}(); for ((_, v), n) in verdicts; total[v] = get(total, v, 0) + n; end
for (v, n) in sort!(collect(total); by = last, rev = true); println(rpad(v, 70), n); end
for ((f, v), n) in sort!(collect(verdicts); by = string)
    v in ("the same method of the editor", "the fallback", "no method", "a method of the library of Julia") || println("  ", f, ": ", v, ", ", n, " lists, such as ", examples[(f, v)])
end
println("\nthe methods of the library of Julia that a type of the editor gets:")
for ((f, m), ls) in sort!(collect(from_julia); by = x -> (string(x[1][1]), -length(x[2])))
    named = unique(string(Base.unwrap_unionall(t).name.name) for l in ls for t in l if is_editor_type(t))
    println(rpad(string(f), 11), lpad(length(ls), 6), "  ", rpad(first(replace(string(Base.unwrap_unionall(m.sig)), r"^Tuple\{typeof\([^)]*\)+, " => "("), 80), 82), join(first(named, 5), ", "), length(named) > 5 ? " and $(length(named) - 5) more" : "")
end
