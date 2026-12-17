# Random edits and merges of the model in `macro-programs.jl`. Four branches change a main program, its macro
# program and the older macro program of that one. After each edit:
#   the plain program with the kept results is equal to one with an empty store, and the calls ran in another order;
#   a new name, a new comment, a new name of a variable and an undo run no macro and change nothing for the compiler;
#   each use has a name, and no variable of a macro is a variable of the call;
#   a field that the agent wrote as a name is the one that it meant, also when a macro made it or the type of its object.
# Run: julia --startup-file=no --threads=16 probe/macro-program-edits.jl [steps]
include("macro-programs.jl")
const WORDS = ["wrap", "advance", "state", "limit", "x", "y", "size", "area", "target", "name"]
const FIELDS = [WORDS; "field_" .* string.(1:20)]
const STEPS = 200
struct Wrong <: Exception; what::String; end
check(is_right, what) = is_right || throw(Wrong(what))
const COUNTS = Dict{Symbol,Int}(); const LOCK = ReentrantLock()
count!(what, n = 1) = lock(() -> (COUNTS[what] = get(COUNTS, what, 0) + n), LOCK)
pick(l) = isempty(l) ? nothing : rand(l)
live(p, T) = sort!([id for (id, c) in p.contents if c isa T])
written(p, T) = sort!([x for (id, c) in p.contents for (x, d) in get_definitions(id, c) if d isa T && !occursin('/', x)])
word() = Symbol(rand(WORDS))

# ── the agent: macros ───────────────────────────────────────────────────────
block(x...) = Expr(:block, x...); give(x) = Expr(:return, x); code(x) = Expr(:quote, x); put(x) = Expr(:$, x); put_all(x) = Expr(:$, Expr(:..., x))
call(f, x...) = Expr(:call, f, x...); typed(a, t) = Expr(:(::), a, t); define(f, arguments, body) = Expr(:function, call(f, arguments...), body)
const KINDS = Dict{Id,Symbol}()                  # what the arguments of a macro must be: the agent knows it
get_kind(id) = lock(() -> get(KINDS, id, :none), LOCK)
of_kind(p, kind) = p === nothing ? Id[] : [m for m in live(p, Macro_) if get_kind(m) === kind]
function make_number(older)                      # a number in a macro, or a call of an older macro that makes one
    m = pick(of_kind(older, :expression)); return m === nothing || rand() < 0.7 ? rand(0:9) : Expr(:macrocall, bind_use(m), rand(0:9))
end
function make_macro(own, below, older, kind)     # `own` is the program of the macro, and `below` the one that uses it
    a, b = kind === :expression || kind === :thing ? (word(), :none) : (w = shuffle(WORDS); (Symbol(w[1]), Symbol(w[2]))); n = make_number(older); v = word()
    f = pick(written(below, Function_)); s = pick(written(below, Struct)); h = pick(live(own, Function_)); k = pick(live(own, Constant)); other = pick([m for m in of_kind(own, kind) if rand() < 0.1 || !has_call(own.contents[m].body)]); field = pick(sort!(collect(keys(find_fields(below)))))
    ways = kind === :expression ? [
        () -> block(give(code(call(:+, put(a), put(n))))),
        () -> block(Expr(:if, call(:is_number, a), block(give(call(:*, a, n))), block(give(code(call(something(f === nothing ? nothing : bind_use(f), :+), put(a))))))),
        () -> block(give(code(block(Expr(:(=), v, put(a)), call(:+, v, v))))),
        () -> h === nothing ? nothing : block(Expr(:(=), v, call(bind_use(h), a)), give(v)),
        () -> other === nothing ? nothing : block(give(code(Expr(:macrocall, bind_use(other), put(a))))),
        () -> k === nothing ? nothing : block(give(code(call(:+, put(a), put(bind_use(k)))))),
        () -> field === nothing ? nothing : block(give(code(Expr(:., put(a), bind_use(field))))),
        () -> block(Expr(:if, call(:is_number, a), block(Expr(:if, call(:<, a, 2), block(give(a)))), block(call(:error, 1))), other === nothing ? give(a) : give(code(call(:+, 1, Expr(:macrocall, bind_use(other), put(call(:-, a, 1)))))))] :
      kind === :thing ? [
        () -> block(give(call(:+, call(:count, call(:fields, call(:content, a))), n))),
        () -> block(give(call(:+, call(:name, a), n))),
        () -> s === nothing ? nothing : block(give(call(:count, call(:fields, call(:content, code(bind_use(s))))))),
        () -> f === nothing || h === nothing ? nothing : block(give(code(call(bind_use(f), put(call(:count, call(:each, call(:fields, call(:content, a)), bind_use(h))))))))] :
      kind === :definition ? [
        () -> block(Expr(:(=), v, call(:thing, b)), give(code(define(put(v), [typed(:x, :Int)], block(Expr(:if, call(:<, :x, put(a)), block(give(:x))), give(put(n))))))),
        () -> block(give(code(block(define(put(call(:thing, b)), [typed(:x, :Int)], block(give(put(a)))), define(put(call(:thing, b)), [typed(:y, rand((:Int, :Bool)))], block(give(put(n)))))))),
        () -> block(give(code(block(define(:helper, [typed(:x, :Int)], block(give(call(:+, :x, put(a))))), define(put(call(:thing, b)), [typed(:y, :Int)], block(give(call(:helper, :y)))))))),
        () -> f === nothing ? nothing : block(give(code(define(put(call(:thing, b)), [typed(:y, :Int)], block(Expr(:(=), v, call(bind_use(f), :y)), give(call(:+, v, put(a))))))))] :
      [() -> (extra = make_id(); body = kind === :view ? put_all(call(:fields, call(:content, b))) : put_all(call(:fields, a));
            (block(give(code(block(Expr(:struct, put(call(:thing, a)), (kind === :view ? put_all(call(:fields, a)) : put_all(call(:fields, a))), (kind === :view ? (body,) : ())..., typed(bind_use(extra), rand((:Int, :Bool)))),
                (f === nothing || rand() < 0.5 ? () : (define(bind_use(f), [typed(:object, put(call(:thing, a)))], block(give(Expr(:., :object, bind_use(extra))))),))...)))), extra)),
       () -> other === nothing ? nothing : block(give(code(Expr(:macrocall, bind_use(other), put(a), (kind === :view ? (put(b),) : (0,))...))))]
    for way in shuffle(ways)
        body = way(); body === nothing && continue; extra = nothing; body isa Tuple && ((body, extra) = body)
        return Macro_("", kind in (:expression, :thing) ? [a] : [a, b], body), extra
    end
end
function set_macro(p, below, older, id = nothing)
    kind = id === nothing ? rand((:expression, :expression, :thing, :definition, :struct, :view)) : get_kind(id); m, extra = make_macro(p, below, older, kind); p = copy(p)
    if id === nothing; id = make_id(); lock(() -> (KINDS[id] = kind), LOCK); p.names[id] = rand(WORDS); push!(p.order[first(keys(p.order))], id); end
    extra === nothing || (p.names[extra] = rand(FIELDS)); p.contents[id] = m; return finish(p)
end
function set_helper(p, below, older, f = nothing)       # a function of the macro program
    p = copy(p); g = first(keys(p.order)); a, v = word(), word(); n = make_number(older); t = rand((:Code, :Code, :Int)); u = pick(written(below, Function_))
    f === nothing && (f = make_id(); p.names[f] = rand(WORDS); p.contents[f] = Function_(""); push!(p.order[g], f))
    body = t === :Int || u === nothing ? block(Expr(:(=), v, call(:+, a, n)), give(v)) : rand() < 0.5 ? block(give(code(call(bind_use(u), put(a))))) : block(Expr(:(=), v, code(call(:+, :x, put(a)))), give(v))
    t === :Code && u === nothing && (body = block(give(code(call(:+, put(a), n)))))
    old = [m for (m, c) in p.contents if c isa Method_ && c.owner.id == f && c.arguments[1][2] === t]; m = isempty(old) ? make_id() : old[1]; isempty(old) && push!(p.order[g], m)
    p.contents[m] = Method_("", bind_use(f), [a => t], body); return finish(p)
end

# ── the agent: the main program ─────────────────────────────────────────────
struct Scope; program::Program; macros::Union{Nothing,Program}; plain::Program; variables::Vector{Pair{Symbol,Any}}; end
function make_expression(s::Scope, depth)
    way = depth < 0 ? rand((:number, :variable)) : rand((:number, :variable, :operator, :call, :macro, :macro, :thing, :field, :field, :field, :field))
    if way === :variable; v = pick(s.variables); return v === nothing ? 1 : v[1]
    elseif way === :operator; return call(rand((:+, :*)), make_expression(s, depth - 1), make_expression(s, depth - 1))
    elseif way === :call; f = pick(written(s.program, Function_)); return f === nothing ? 2 : call(bind_use(f), make_expression(s, depth - 1))
    elseif way === :macro; m = pick(of_kind(s.macros, :expression)); return m === nothing ? 3 : Expr(:macrocall, bind_use(m), make_expression(s, depth - 1))
    elseif way === :thing; m = pick(of_kind(s.macros, :thing)); x = pick(written(s.program, Struct)); return m === nothing || x === nothing ? 4 : Expr(:macrocall, bind_use(m), bind_use(x))
    elseif way === :field; v = pick([v for v in s.variables if v[2] isa Use]); v === nothing && return 5
        c = get(s.plain.contents, v[2].id, nothing); c isa Struct && !isempty(c.fields) || return 6; return Expr(:., v[1], bind_use(rand(c.fields)[1])); end
    return rand(0:9)
end
function make_method(s::Scope, f)
    x = pick(written(s.program, Struct)); arguments = Pair{Symbol,Any}[word() => x === nothing || rand() < 0.25 ? :Int : bind_use(x)]; s = Scope(s.program, s.macros, s.plain, copy(arguments)); lines = Any[]
    rand() < 0.4 && (v = word(); push!(lines, Expr(:(=), v, make_expression(s, 1))); v == arguments[1][1] || push!(s.variables, v => :Int))
    return Method_("", bind_use(f), arguments, block(lines..., give(make_expression(s, 2))))
end
function make_call(p, macros, old = nothing)            # a call between the definitions; a changed one defines the same thing
    kind = old === nothing ? rand((:definition, :struct, :view)) : get_kind(old.code.args[1].id); m = pick(of_kind(macros, kind)); m === nothing && return nothing
    target = old === nothing ? nothing : only(a for a in old.code.args if a isa Define); names = Dict{Id,String}()
    if kind === :definition; target === nothing && (target = Define(make_id(), Function_("")); names[target.id] = rand(WORDS)); return Call_("", Expr(:macrocall, bind_use(m), rand(0:9), target)), names; end
    fields = target === nothing ? Pair{Id,Any}[] : copy(target.content.fields); target === nothing && (target = Define(make_id(), Struct("", [])); names[target.id] = rand(WORDS))
    f = make_id(); names[f] = rand(FIELDS); push!(fields, f => rand((:Int, :Bool))); length(fields) > 3 && popfirst!(fields)
    target = Define(target.id, Struct("", fields)); x = pick(setdiff(written(p, Struct), [target.id])); kind === :view && x === nothing && return nothing
    return Call_("", Expr(:macrocall, bind_use(m), target, kind === :view ? bind_use(x) : 0)), names
end
function change_names(e::Content)                       # other names for the variables of a content
    old = Symbol[]; change_variables(v -> (v in old || push!(old, v); v), Expr(:block, (e isa Method_ ? first.(e.arguments) : e.arguments)..., e.body))
    new = Dict(zip(old, shuffle([Symbol("other_", i) for i in 1:length(old)]))); change(x) = change_variables(v -> get(new, v, v), x)
    return e isa Method_ ? Method_(e.comment, e.owner, Pair{Symbol,Any}[change(a) => t for (a, t) in e.arguments], change(e.body)) : Macro_(e.comment, change.(e.arguments), change(e.body))
end
change_comment(c::T, text) where {T<:Content} = T(text, [getfield(c, i) for i in 2:fieldcount(T)]...)
same_for_compiler(a::Plain, b::Plain) = keys(a.program.contents) == keys(b.program.contents) && all(((id, c),) -> drop_code_names(c) == drop_code_names(b.program.contents[id]), a.program.contents)
same_plain(a::Plain, b::Plain) = a.program.contents == b.program.contents && a.program.names == b.program.names && a.errors == b.errors
asks_name(c) = c !== nothing && (any(x -> (found = false; x isa Union{Macro_,Method_} && each_expression(e -> found |= e.head === :call && e.args[1] === :name, x.body); found), values(c.program.contents)) || asks_name(c.macros))

# ── the checks ──────────────────────────────────────────────────────────────
function check_program(w, store, n, before = 0, quiet = "")      # `quiet` names an edit that the compiler must not see
    chain = get_chain(w, n); runs = store.runs[]; plain = make_plain(chain, store); runs = store.runs[] - runs; count!(:runs, runs)
    empty = Store(); new = make_plain(chain, empty); count!(:calls, empty.runs[]); count!(:blocked, length(plain.errors)); count!(:made, length(setdiff(keys(plain.program.contents), keys(chain.program.contents))))
    check(same_plain(plain, new), "the kept plain program is not the new one: " * (same_plain(plain, new) ? "" : explain(plain, new)))
    if quiet != ""; check(runs == 0, "$quiet: $runs macros ran"); check(same_for_compiler(plain, make_plain(get_chain(w, before), store)), "$quiet: the compiler gets an edit"); end
    for (c, level) in ((chain, 0), (chain.macros, 1)), _ in 1:(c === nothing ? 0 : 1)
        names = find_names(w, level == 0 ? n : w.above[n]); needed = union!(collect_names(c.program, false), c.macros === nothing ? () : collect_names(c.macros.program, true))
        check(all(id -> haskey(names, id), needed), "a use has no name at level $level")
    end
    for (id, c) in chain.program.contents             # a variable of a macro has a mark, and each other one is written in this definition
        c isa Method_ && has_call(c.body) && haskey(plain.program.contents, id) || continue; seen(x) = (found = Set{Symbol}(); change_variables(v -> (push!(found, v); v), x); found)
        check(all(v -> '@' in string(v) || v in seen(Expr(:block, first.(c.arguments)..., c.body)), seen(plain.program.contents[id].body)), "a variable of a macro has no mark")
    end
    return plain
end
write_text(e) = e isa Expr ? "($(join(Any[e.head; write_text.(e.args)], " ")))" : e isa Use ? "$(e.name)~$(e.id)" : e isa Union{Content,Define} ? "$(nameof(typeof(e)))[$(join([write_text(getfield(e, i)) for i in 1:fieldcount(typeof(e))], ", "))]" : e isa Pair ? "$(e[1])::$(write_text(e[2]))" : e isa Vector ? join(write_text.(e), ", ") : string(e)
explain(a, b) = first(join([string(id, ": ", write_text(get(a.program.contents, id, "nothing")), "\n   AND ", write_text(get(b.program.contents, id, "nothing"))) for id in union(keys(a.program.contents), keys(b.program.contents)) if get(a.program.contents, id, nothing) != get(b.program.contents, id, nothing)], "\n") * " errors $(setdiff(a.errors, b.errors)) AND $(setdiff(b.errors, a.errors))", 600)
# The agent writes a method with names of fields, and the binder must find the fields that the agent meant.
function check_fields(w, store, n, id)
    p = w.programs[n]; c = p.contents[id]; whole = make_plain(get_chain(w, n), store); plain = whole.program; types = make_types(plain); has_twins = false
    for x in values(plain.contents); x isa Struct && (allunique([plain.names[f] for (f, _) in x.fields]) || (has_twins = true)); end; has_twins && return     # then the text has a number
    text = copy(p); opened = 0; text.contents[id] = change_uses((u, place) -> place isa Object && !is_open(u) && place.expression isa Symbol ? (opened += 1; leave_open(plain.names[u.id])) : u, c); opened == 0 && return
    found = bind_fields(Chain(text, get_chain(w, n).macros), store).contents[id]; count!(:fields, opened)
    each_use((u, place) -> place isa Object && is_open(u) && count!(:fields_open), found); made = Set{Id}(f for x in values(plain.contents) if x isa Struct for (f, _) in x.fields if !haskey(p.names, f))
    each_use((u, _) -> u.id in made && count!(:fields_made), found)
    has_call(c.body) || haskey(whole.errors, id) || check(!any(is_open, collect_uses(found)), "a name of a field that has one meaning stays open")
    check(all(((u, v),) -> u == v || is_open(v), zip(collect_uses(c), collect_uses(found))), "a name of a field is another field than the agent meant")
end

# ── the steps ───────────────────────────────────────────────────────────────
get_group(p) = first(keys(p.order))
delete_content!(p, id) = (delete!(p.contents, id); foreach(l -> filter!(!=(id), l), values(p.order)))
add_content!(p, id, c, name = nothing) = (haskey(p.contents, id) || push!(p.order[get_group(p)], id); p.contents[id] = c; name === nothing || (p.names[id] = string(name)); p)
function set_method(p, s::Scope, is_new)
    p = copy(p); f = is_new ? nothing : pick(live(p, Function_)); f === nothing && (f = make_id(); add_content!(p, f, Function_(""), word())); c = make_method(s, f)
    old = [m for (m, d) in p.contents if d isa Method_ && d.owner.id == f && last.(d.arguments) == last.(c.arguments)]; m = isempty(old) ? make_id() : old[1]
    return finish(add_content!(p, m, c)), m
end
function set_struct(p)
    p = copy(p); fields = Pair{Id,Any}[make_id() => rand((:Int, :Bool)) for _ in 1:rand(1:3)]; for (f, _) in fields; p.names[f] = rand(FIELDS); end
    return finish(add_content!(p, make_id(), Struct("", fields), word()))
end
set_constant(p) = (id = something(pick(live(p, Constant)), make_id()); finish(add_content!(copy(p), id, Constant("", rand(0:99)), get(p.names, id, word()))))
set_content(p, id, c) = (p = copy(p); p.contents[id] = c; p)
function take_function(p, from, f)               # the macro program lists a function in the version of the main program
    p = copy(p); ids = [m for (m, c) in from.contents if c isa Method_ && c.owner.id == f]
    for m in [m for (m, c) in p.contents if c isa Method_ && c.owner.id == f && !(m in ids)]; delete_content!(p, m); end
    for x in [f; ids], u in collect_uses(from.contents[x]); haskey(from.names, u.id) && get!(p.names, u.id, from.names[u.id]); end
    for x in [f; ids]; add_content!(p, x, from.contents[x]); end
    p.names[f] = from.names[f]; return finish(p)
end
function edit_step!(w, store)
    b = rand(1:4); n = w.branches[b]; level = rand((0, 0, 0, 0, 1, 1, 1, 2)); numbers = [n, w.above[n], w.above[w.above[n]]]; p = w.programs[numbers[level + 1]]
    macros = level == 2 ? nothing : w.programs[numbers[level + 2]]; below = level == 0 ? nothing : w.programs[numbers[level]]; is_quiet = false; method = nothing
    way = level == 0 ? rand((:method, :method, :body, :body, :body, :call, :call, :change, :change, :struct, :delete, :rename, :names, :comment, :take)) :
        rand((:macro, :macro, :macro, :again, :again, :again, :helper, :helper, :again_helper, :constant, :delete, :rename, :names, :comment))
    if way === :method || way === :body
        s = Scope(p, macros, make_plain(get_chain(w, n), store).program, []); edit = q -> ((q, method) = set_method(q, s, way === :method); q)
    elseif way === :struct; edit = set_struct
    elseif way === :constant; edit = set_constant
    elseif way === :call || way === :change
        old = way === :call ? nothing : pick(live(p, Call_)); way === :change && old === nothing && return
        made = make_call(p, macros, old === nothing ? nothing : p.contents[old]); made === nothing && return
        edit = q -> (q = copy(q); merge!(q.names, made[2]); finish(add_content!(q, something(old, make_id()), made[1])))
    elseif way === :macro; edit = q -> set_macro(q, below, macros)
    elseif way === :helper; edit = q -> set_helper(q, below, macros)
    elseif way === :again || way === :again_helper
        x = pick(live(p, way === :again ? Macro_ : Function_)); x === nothing && return; edit = q -> way === :again ? set_macro(q, below, macros, x) : set_helper(q, below, macros, x)
    elseif way === :take; f = pick(live(p, Function_)); f === nothing && return; level = 1; edit = q -> take_function(q, p, f)
    elseif way === :delete; x = rand(live(p, Content)); (length(p.contents) < 12 || p.contents[x] isa Group) && return; edit = q -> delete_thing(q, x)
    elseif way === :rename
        x = pick([written(p, Union{Struct,Function_,Constant,Macro_}); sort!(collect(keys(find_fields(p))))]); x === nothing && return
        is_quiet = !asks_name(get_chain(w, n).macros); edit = q -> rename(q, x, rand(WORDS))
    else
        x = pick(live(p, way === :names ? Union{Method_,Macro_} : Union{Method_,Macro_,Call_,Struct})); x === nothing && return
        is_quiet = true; c = way === :names ? change_names(p.contents[x]) : change_comment(p.contents[x], "Note $(rand(1:99))."); edit = q -> set_content(q, x, c)
    end
    new = try edit_program!(w, n, level, edit) catch e; e isa Refused || rethrow(); return count!(:refused) end
    count!(way); w.programs[new] == w.programs[n] && (level == 0 || w.programs[w.above[new]] == w.programs[w.above[n]]) || count!(:edits_that_change)
    w.branches[b] = new; check_program(w, store, new, n, is_quiet ? "$way at level $level" : ""); method === nothing || check_fields(w, store, new, method)
    if rand() < 0.1                              # an undo: a program that was there before runs nothing
        old = rand(collect(CHECKED[])); runs = store.runs[]; make_plain(get_chain(w, old), store); check(store.runs[] == runs, "an old program runs a macro again")
    end
    push!(CHECKED[], new)
end
const CHECKED = Base.ScopedValues.ScopedValue(Set{Int}())
ignore_fields(c) = c === nothing ? c : change_uses((u, place) -> place isa Object ? Use("field", "") : u, c)
is_before(w, a, b) = a == b || a == 0 || a in find_ancestors(w.origins, b)
# A conflict is real when both sides changed the thing since the last common programs of its own level.
function is_conflict(w, s, t, (kind, id, x, y))
    kind === :double && return true; part(n) = get(kind === :name ? w.programs[n].names : w.programs[n].contents, id, nothing)
    while s != 0 && t != 0
        bases = find_bases(w.origins, s, t); ignore_fields(part(s)) == ignore_fields(x) && ignore_fields(part(t)) == ignore_fields(y) && (isempty(bases) || any(b -> part(b) != part(s), bases) && any(b -> part(b) != part(t), bases)) && return true
        s, t = w.above[s], w.above[t]
    end
    return false
end
function merge_step!(w, store)
    s, t = shuffle(1:4)[1:2]; a, b = w.branches[s], w.branches[t]; conflicts = Any[]; levels = rand((0, 0, 0, 1)); from, before = a, b     # with 1, only the macro programs
    levels == 1 && ((a, b) = (w.above[a], w.above[b])); r = merge_numbers!(w, a, b, (kind, id, x, y) -> (push!(conflicts, (kind, id, x, y)); rand((x, y)))); r == b && return check(is_before(w, a, b), "the merge lost a program")
    levels == 1 && (w.branches[t] = add_program!(w, complete_names(w, w.programs[before], r, [before, from]), r, [before]); count!(:merges_of_macros)); levels == 0 && (w.branches[t] = r)
    r == a && levels == 0 && return count!(:forward)
    count!(:merges); isempty(conflicts) || count!(:merges_with_conflict); check(all(c -> is_conflict(w, a, b, c), conflicts), "the merge gives a conflict that is none")
    x, y, z = a, b, r
    while isempty(conflicts) && z != 0 && x != 0 && y != 0 && z != x && z != y       # the edits of both sides are there, at each level
        bases = [w.programs[k] for k in find_bases(w.origins, x, y)]; isempty(bases) && push!(bases, Program())
        for id in union(keys(w.programs[x].contents), keys(w.programs[y].contents), keys(w.programs[z].contents))
            c, d, e = (ignore_fields(get(w.programs[k].contents, id, nothing)) for k in (x, y, z)); old = [ignore_fields(get(q.contents, id, nothing)) for q in bases]
            any(!=(c), old) && (c == e || throw(Wrong("the merge lost an edit of the source: $(join(write_text.([old; c; d; e]), " | "))"))); any(!=(d), old) && check(d == e, "the merge lost an edit of the target")
        end
        x, y, z = w.above[x], w.above[y], w.above[z]
    end
    check(is_before(w, x, z) && is_before(w, y, z), "the merge lost a program of the chain")
    check_program(w, store, w.branches[t]); push!(CHECKED[], w.branches[t])
end
function start_world()
    p = add_group(Program(), "main"); q = add_group(Program(), "macros"); o = add_group(Program(), "older"); w = World([], [], [], [])
    for _ in 1:3; o = set_macro(o, q, nothing); end; a = add_program!(w, o, 0, Int[]); for _ in 1:2; q = set_helper(q, p, o); end
    for _ in 1:6; q = set_macro(q, p, o); end; b = add_program!(w, q, a, Int[]); push!(w.branches, (add_program!(w, p, b, Int[]) for _ in 1:1)...); append!(w.branches, fill(w.branches[1], 3)); return w
end
function run_world(seed, steps)
    Random.seed!(seed); w = start_world(); store = Store(); make_plain(get_chain(w, w.branches[1]), store)
    return Base.ScopedValues.with(CHECKED => Set{Int}(w.branches[1])) do
        for k in 1:steps
            try rand() < 0.15 ? merge_step!(w, store) : edit_step!(w, store); count!(:steps)
            catch e; e isa Wrong || rethrow(); return (seed, k, e.what); end
        end
        lock(() -> append!(SIZES, length(w.programs[n].contents) for n in w.branches), LOCK); return nothing
    end
end
const SIZES = Int[]
function main(steps)
    worlds = cld(steps, STEPS); time = @elapsed wrong = filter(!isnothing, fetch.([Threads.@spawn run_world(s, STEPS) for s in 1:worlds]))
    println("fault $FAULT: $(COUNTS[:steps]) steps in $worlds worlds, $(round(time)) s, worlds that stopped with a wrong result: $(length(wrong))")
    for (s, k, what) in first(wrong, 3); println("  world $s, step $k: ", first(what, 700)); end
    isempty(wrong) && println("  things in a main program at the end: median $(sort(SIZES)[end ÷ 2]), largest $(maximum(SIZES))\n  ", join(["$k $v" for (k, v) in sort!(collect(COUNTS))], ", "))
    return length(wrong)
end
abspath(PROGRAM_FILE) == @__FILE__() && main(parse(Int, get(ARGS, 1, "140000")))
