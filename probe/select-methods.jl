# Does the rule of Giulia select the method that Julia selects?
#
# The rule: a method fits when each argument is of its declared type. Of the methods that fit, the one wins that accepts the fewest types: each call that
# fits it must also fit the others. When there is no such method, the run stops.
# The probe compares two forms of the rule. "All calls" looks at calls with any number of arguments. "This count" looks only at the calls that have as many
# arguments as the call in question. If two methods accept the same of these calls, the one that accepts fewer of all calls wins. The third line of the
# answer is "this count" again, with the answers of `fit-types.jl` in place of those of Julia.
#
# The probe looks at each function with two or more methods, of which one is in the projectured editor. It takes two kinds of lists of types: those for which
# Julia has compiled a method, with those that the examples add, and lists by chance from the types in memory, chosen so that they fit the methods.
# It also asks both questions of the rule in the small form of `fit-types.jl`, for each method of the function and each list, and for each two methods.
# Run in the folder of projectured-julia, with the compiled packages:
#   julia --startup-file=no --compiled-modules=existing --project=environment/all <path>/select-methods.jl <lists by chance for each method> <file for the differences> <example>...
include("editor-codes.jl"); include("fit-types.jl")
using ProjecturedAll, Random
using ProjecturedKernelTest: walk_printer_output, walk_repl_loop

const LIST_COUNT, OUT = parse(Int, ARGS[1]), open(ARGS[2], "w")
get_parameters(t) = Base.unwrap_unionall(t).parameters
is_editor_method(m) = is_editor_module(string(find_root(m.module)))

# ── the functions ──────────────────────────────────────────────────────────
# The function of a method: the type of the function, or the name of the type that it makes.
function find_function(m)
    f = first(get_parameters(m.sig)); f = f isa TypeVar ? f.ub : f; f = Base.unwrap_unionall(f)
    if f isa TypeOfType
        t = Base.unwrap_unionall(f.parameters[1]); return t isa DataType ? (:make, t.name) : nothing
    end
    return !(f isa DataType) || f === typeof(Core.kwcall) ? nothing : (:call, f.name)        # a call with keyword arguments selects by the same types after the keywords
end
function find_functions()
    found = Dict{Any,Vector{Method}}()
    Base.visit(Core.methodtable) do m
        m isa Method && (f = find_function(m); f === nothing || push!(get!(found, f, Method[]), m)); true
    end
    # The table also keeps a method that another one with the same types replaced. Two equal types can have another order of their parameters.
    for ms in values(found)
        sort!(ms; by = m -> m.primary_world, rev = true); kept = Method[]
        foreach(m -> any(k -> k.sig == m.sig, kept) || push!(kept, m), ms); copy!(ms, kept)
    end
    return filter!(((f, ms),) -> length(ms) >= 2 && any(is_editor_method, ms), found)
end

# ── the rule ───────────────────────────────────────────────────────────────
const IS_NARROWER = Dict{Tuple{Method,Method,Int,Bool},Bool}()
# The types of the arguments of a method for calls with `count` of them, the function included.
function fix_count(@nospecialize(sig), count)
    ps = Any[get_parameters(sig)...]; (isempty(ps) || !(ps[end] isa Core.TypeofVararg)) && return sig
    rest = pop!(ps); added = count - length(ps); variables = TypeVar[]
    while sig isa UnionAll; push!(variables, sig.var); sig = sig.body; end
    fixed = Tuple{ps..., fill(isdefined(rest, :T) ? rest.T : Any, added)...}
    for v in reverse(variables); fixed = isdefined(rest, :N) && rest.N === v ? UnionAll(v, fixed){added} : UnionAll(v, fixed); end
    return fixed
end
function is_narrower(a, b, count, is_small)
    return get!(IS_NARROWER, (a, b, count, is_small)) do
        p, q = count == 0 ? (a.sig, b.sig) : (fix_count(a.sig, count), fix_count(b.sig, count)); is_small ? does_fit(p, q) : p <: q
    end
end
const FORMS = ("all calls", "this count", "this count, with fit-types.jl")
wins(form, a, b, count) = form == FORMS[1] ? is_narrower(a, b, 0, false) :
    (small = form == FORMS[3]; is_narrower(a, b, count, small) && (!is_narrower(b, a, count, small) || is_narrower(a, b, 0, small)))
function find_fitting_methods(methods, @nospecialize(list))                 # a loop, because Julia compiles a closure that holds a type again for each type
    found = Method[]
    for m in methods; list <: m.sig && push!(found, m); end
    return found
end
function select_by_rule(form, fitting, count)                             # a method, or why there is none
    isempty(fitting) && return :none
    winner = findfirst(m -> all(o -> o === m || wins(form, m, o, count), fitting), fitting)
    return winner === nothing ? :many : fitting[winner]
end
function select_by_julia(@nospecialize(list))
    m = Base._which(list; raise = false)
    return m === nothing ? nothing : m.method
end

# ── the lists of types ─────────────────────────────────────────────────────
is_value_type(@nospecialize(t)) = t isa TypeOfType ? !Base.has_free_typevars(t) : t isa DataType && isconcretetype(t)
is_value_list(@nospecialize(list)) = list isa DataType && all(is_value_type, list.parameters)
function find_compiled_lists(methods)
    lists = Base.IdSet{Any}()                                             # an `IdSet`, because Julia compiles `push!` of a `Set` again for each type
    for m in methods, instance in Base.specializations(m); instance === nothing || is_value_list(instance.specTypes) && push!(lists, instance.specTypes); end
    return lists
end
function find_types()                                                    # each type of a value that something in memory names
    types = Base.IdSet{Any}()
    add(t) = (t isa TypeOfType && (t = t.parameters[1]); t isa DataType && !Base.has_free_typevars(t) && !(t in types) || return nothing; isconcretetype(t) && push!(types, t); foreach(p -> p isa Type && add(p), t.parameters); nothing)
    Base.visit(Core.methodtable) do m
        if m isa Method && (is_editor_method(m) || rand() < 0.1)
            foreach(p -> add(p), get_parameters(m.sig))
            for i in Base.specializations(m); i === nothing || i.specTypes isa DataType && foreach(add, i.specTypes.parameters); end
        end
        true
    end
    for name in unique(t.name for t in types if isstructtype(t) && !(t <: Tuple)), t in collect(name.cache); t === nothing || add(t); end
    kept = Any[]; counts = Dict{Any,Int}()                                # at most three types of one name, because most names have many
    for t in shuffle!(sort!(collect(types); by = objectid)); (counts[t.name] = get(counts, t.name, 0) + 1) <= 3 && push!(kept, t); end
    return kept
end
const FITTING = Dict{String,Vector{Any}}()                                  # for a declared type, at most 40 types that fit it
function find_fitting(@nospecialize(declared), types)
    is_value_type(declared) && return Any[declared]
    return get!(FITTING, show_whole(declared)) do
        found = Any[]; u = Base.unwrap_unionall(declared); is_type = u isa TypeOfType
        for i in 0:length(types)-1
            t = types[mod1(i + hash(declared) % Int, length(types))]; is_type && (t = Type{t})
            t <: declared && push!(found, t); length(found) == 40 && break
        end
        found
    end
end
function make_places(m, count, types)                                    # for a call with `count` arguments after the function
    ps = Any[get_parameters(m.sig)...]
    if !isempty(ps) && ps[end] isa Core.TypeofVararg
        v = pop!(ps); while length(ps) < count + 1; push!(ps, isdefined(v, :T) ? v.T : Any); end
    end
    length(ps) == count + 1 || return nothing
    wrap_type(p) = Base.has_free_typevars(p) ? Base.rewrap_unionall(p, m.sig) : p
    return [find_fitting(wrap_type(p), types) for p in ps[2:end]]
end
get_first(m) = (f = first(get_parameters(m.sig)); Base.has_free_typevars(f) || f isa TypeVar ? Base.rewrap_unionall(f, m.sig) : f)
function make_lists(methods, types, count_wanted)
    lists = Base.IdSet{Any}(); counts = unique(Int[length(get_parameters(m.sig)) - 1 for m in methods]); rows = Dict(n => [] for n in counts)
    for n in counts, m in methods; n <= 12 || continue; p = make_places(m, n, types); p === nothing || any(isempty, p) || push!(rows[n], (get_first(m), p)); end
    filter!(((n, r),) -> !isempty(r), rows); isempty(rows) && return lists
    firsts = unique(filter(is_value_type, [f for r in values(rows) for (f, _) in r])); isempty(firsts) && return lists
    for step in 1:count_wanted
        n = rand(collect(keys(rows))); row = rand(rows[n])
        arguments = [rand(rand() < 0.7 ? row[2][i] : rand(rows[n])[2][i]) for i in 1:n]
        push!(lists, Tuple{is_value_type(row[1]) ? row[1] : rand(firsts), arguments...})
    end
    return lists
end

# ── the comparison ─────────────────────────────────────────────────────────
show_method(m) = m isa Method ? string(show_short(m), " ", replace(string(m.sig), r"\s+" => " ")) : string(m)
const COUNTS = Dict{Any,Int}(); const PAIRS = Dict{Any,Tuple{Int,String}}()
function compare!(kind, f, methods, lists)
    for list in lists
        fitting = find_fitting_methods(methods, list); count = length(list.parameters); theirs = select_by_julia(list)
        for form in FORMS
            ours = select_by_rule(form, fitting, count)
            verdict = ours isa Method ? (theirs === ours ? "the same method" : theirs === nothing ? "only the rule selects" : "another method") :
                theirs === nothing ? (ours === :none ? "both find none" : "both find no winner") : "only Julia selects"
            COUNTS[(kind, form, verdict)] = get(COUNTS, (kind, form, verdict), 0) + 1
            (startswith(verdict, "both") || verdict == "the same method") && continue
            other = ours isa Method ? ours : first(filter(o -> o !== theirs && !(theirs isa Method && wins(form, theirs, o, count)), fitting))
            key = (verdict * ", " * form, f, theirs, other); n, e = get(PAIRS, key, (0, string(list))); PAIRS[key] = (n + 1, e)
        end
    end
end
const ANSWERS = Dict{Any,Int}(); const FAULTS = Dict{Any,Vector{String}}()
function check_small_form!(kind, f, @nospecialize(t), @nospecialize(d))
    ours, theirs = does_fit(t, d), t <: d
    ANSWERS[(kind, ours == theirs)] = get(ANSWERS, (kind, ours == theirs), 0) + 1
    ours == theirs || push!(get!(FAULTS, (kind, f, d), String[]), string(ours, "\t", t, "\t", d))
end
function check_small_form!(f, methods, lists)
    few = length(lists) > 300 ? shuffle(lists)[1:300] : lists
    for m in methods; foreach(list -> check_small_form!("a list and a method", f, list, m.sig), few); foreach(o -> o === m || check_small_form!("two methods", f, m.sig, o.sig), methods); end
end
function run_examples(names)
    for name in names
        t = time(); e = get_example(name); walk_printer_output(e.document, e.projection)
        name == "xml" || try walk_repl_loop(e.document, e.projection; onevent = (_...) -> time() - t > 60 && error("time")); catch x; x isa ErrorException && x.msg == "time" || rethrow(); end
        println(rpad(name, 30), round(time() - t; digits = 1), " s"); flush(stdout)
    end
end

Random.seed!(1); run_examples(ARGS[3:end])
time_start = time(); functions = find_functions(); println("functions: ", round(time() - time_start; digits = 1), " s"); flush(stdout); order = sort!(collect(keys(functions)); by = f -> string(f[1], f[2].module, f[2].name))
types = find_types()
println(length(functions), " functions, ", sum(length, values(functions)), " methods, ", length(types), " types of values"); flush(stdout)
multiple = filter(f -> all(is_editor_method, functions[f]), order)
println(length(multiple), " of the functions have only methods of the editor")
t = time()
foreach(f -> compare!("compiled", f, functions[f], find_compiled_lists(functions[f])), order)
println("lists with compiled methods: ", round(time() - t; digits = 1), " s"); flush(stdout)
foreach(f -> check_small_form!(f, functions[f], collect(find_compiled_lists(functions[f]))), order)
println("the small form: ", round(time() - t; digits = 1), " s"); flush(stdout)
for (i, f) in enumerate(LIST_COUNT > 0 ? order : [])
    compare!("by chance", f, functions[f], make_lists(functions[f], types, LIST_COUNT * length(functions[f])))
    i % 200 == 0 && (println(i, " functions: ", round(time() - t; digits = 1), " s"); flush(stdout))
end
println("all lists: ", round(time() - t; digits = 1), " s")
for (k, n) in sort!(collect(COUNTS); by = first); println(rpad(k[1], 12), rpad(k[2], 32), rpad(k[3], 26), n); end
for (k, (n, e)) in sort!(collect(PAIRS); by = p -> (p[1][1], -p[2][1])); println(OUT, join([k[1], n, string(k[2][2].name), show_method(k[3]), show_method(k[4]), e], "\t")); end
for (k, n) in sort!(collect(ANSWERS); by = string); println(rpad(k[1], 24), k[2] ? "the small form agrees " : "the small form differs ", n); end
for (k, v) in FAULTS; println(OUT, join(["small form, " * k[1], length(v), string(k[2][2].name), first(v)], "\t")); end
close(OUT)
