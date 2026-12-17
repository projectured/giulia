# Random edits and merges of the model in `bound-database.jl`. Four branches change one program. An agent
# knows which thing it means with each name, and writes a text; the checks compare the result with that.
# After each edit: a use that was bound has the same thing, save and load give the same program, the answer
# of `show` changes nothing when it is set again, and a search in the saved files finds one definition for
# each name without a number. All names come from one small list, so that things, fields, arguments and
# variables often have the same name.
# Run: julia --startup-file=no --threads=16 probe/bound-database-edits.jl [edits]
include("bound-database.jl")
const NAMES = ["wrap", "advance", "state", "position", "speed", "limit", "move", "point", "x", "y", "size", "area", "late", "soon"]
const EDITS = 200                    # in each world, which starts from a small program
struct Wrong <: Exception; what::String; end
check(is_right, what) = is_right || throw(Wrong(what))

mutable struct World; programs::Vector{Program}; origins::Vector{Vector{Int}}; branches::Vector{Int}; committed::Vector{Bool}; end
const COUNTS = Dict{Symbol,Int}(); const LOCK = ReentrantLock()
count!(what, n = 1) = lock(() -> (COUNTS[what] = get(COUNTS, what, 0) + n), LOCK)

# ── the agent ───────────────────────────────────────────────────────────────
live(p, T) = sort!([id for (id, c) in p.contents if c isa T])
pick(list) = isempty(list) ? nothing : rand(list)
random_type(p, depth = 1) = rand() < 0.5 || isempty(live(p, Struct)) ? rand((:Int, :Int, :Bool)) : bind_use(rand(live(p, Struct)))
struct Scope; p::Program; types::Types; index::Dict{String,Vector{Id}}; variables::Dict{Symbol,Any}; end
function make_expression(s::Scope, type, depth)
    type === nothing && return rand(0:99)        # an error of a type: the store must hold this too
    p = s.p; ways = Any[]
    for (v, t) in s.variables; t == type && push!(ways, v); end
    if type in (:Int, :Bool)
        depth < 0 && return type === :Int ? rand(0:99) : rand(Bool)
        push!(ways, type === :Int ? rand(0:99) : rand(Bool), :operator)
        type === :Int && for c in live(p, Constant); push!(ways, bind_use(c)); end
    elseif depth > -3; push!(ways, :make); end
    if depth > 0
        for (id, c) in p.contents; c isa Struct || continue
            for (f, t) in c.fields; get_type(p, t) == type && push!(ways, (:field, id, f)); end; end
        for (key, m) in s.types.methods; find_result(s.types, m) == type && push!(ways, (:call, key)); end
    end
    isempty(ways) && return rand(0:99)
    way = rand(ways)
    way === :operator && return type === :Int ? Expr(:call, rand((:+, :*)), make_expression(s, :Int, depth - 1), make_expression(s, :Int, depth - 1)) :
        Expr(:call, rand((:<, :(==))), make_expression(s, :Int, depth - 1), make_expression(s, :Int, depth - 1))
    way === :make && return Expr(:call, bind_use(type), [make_expression(s, get_type(p, t), depth - 1) for (_, t) in p.contents[type].fields]...)
    way isa Tuple && way[1] === :field && return Expr(:., make_expression(s, way[2], depth - 1), bind_use(way[3]))
    way isa Tuple && return Expr(:call, bind_use(way[2][1]), [make_expression(s, t, depth - 1) for t in way[2][2]]...)
    return way
end
function make_body(p, arguments)
    s = Scope(p, make_types(p), make_index(p), Dict{Symbol,Any}(a => get_type(p, t) for (a, t) in arguments)); lines = Any[]
    result = (t = random_type(p); t isa Use ? t.id : t)
    for _ in 1:rand(0:2)
        if rand() < 0.5
            t = (t = random_type(p); t isa Use ? t.id : t); v = Symbol(rand(NAMES)); haskey(s.variables, v) && continue
            push!(lines, Expr(:(=), v, make_expression(s, t, 2))); s.variables[v] = t
        else push!(lines, Expr(:if, make_expression(s, :Bool, 1), Expr(:block, Expr(:return, make_expression(s, result, 1))))); end
    end
    value = make_expression(s, result, 2); hidden = Set(String.(keys(s.variables)))
    if rand() < 0.12                             # a name that no thing has
        name = rand(NAMES); hits = length(get(s.index, name, Id[]))
        hits == 0 && !(name in hidden) && (value = rand() < 0.5 ? Expr(:call, leave_open(name), value) : leave_open(name))
        hits == 0 && rand() < 0.5 && (value = Expr(:., value isa Int && !(name in hidden) ? leave_open(name) : value, leave_open(rand(NAMES))))
    end
    return Expr(:block, lines..., Expr(:return, value))
end
make_arguments(p) = (names = shuffle(NAMES)[1:rand(0:2)]; Pair{Symbol,Any}[Symbol(n) => random_type(p) for n in names])
make_comment() = rand() < 0.15 ? "Note $(rand(1:99))." : ""

# The agent changes its own copy of the program, by numbers. Then it writes the text of what it changed.
function edit_as_agent(p)
    q = copy(p); group = rand(sort!(collect(keys(q.order)))); changed = Id[]; must_number = false
    function add!(name, c); id = make_id(); name === nothing || (must_number |= haskey(make_index(q), name); q.names[id] = name)
        q.contents[id] = c; push!(q.order[group], id); push!(changed, id); return id; end
    for _ in 1:rand(1:2)
        way = rand((:body, :body, :body, :method, :function, :struct, :fields, :constant, :value))
        if way === :body && (m = pick(filter(m -> haskey(q.contents, q.contents[m].owner.id), live(q, Method_)))) !== nothing
            c = q.contents[m]; arguments = rand() < 0.3 ? Pair{Symbol,Any}[a => t for ((_, t), a) in zip(c.arguments, Symbol.(shuffle(NAMES)))] : c.arguments
            q.contents[m] = Method_(make_comment(), c.owner, arguments, make_body(q, arguments)); push!(changed, m)
        elseif way === :method && (f = pick(live(q, Function_))) !== nothing
            a = make_arguments(q); any(c -> c isa Method_ && get_signature(c) == (bind_use(f), Any[t for (_, t) in a]), values(q.contents)) && continue
            add!(nothing, Method_(make_comment(), bind_use(f), a, make_body(q, a)))
        elseif way === :function
            a = make_arguments(q); f = add!(rand(NAMES), Function_("")); pop!(changed); add!(nothing, Method_(make_comment(), bind_use(f), a, make_body(q, a)))
        elseif way === :struct
            names = shuffle(NAMES)[1:rand(1:3)]; fields = Pair{Id,Any}[make_id() => random_type(q) for _ in names]
            for ((f, _), n) in zip(fields, names); q.names[f] = n; end; add!(rand(NAMES), Struct(make_comment(), fields))
        elseif way === :fields && (s = pick(live(q, Struct))) !== nothing && !(s in changed)
            fields = copy(q.contents[s].fields); what = rand((:add, :remove, :order, :rename, :type)); push!(changed, s)
            allunique(q.names[f] for (f, _) in fields) || (must_number = true)
            what === :add && (f = make_id(); q.names[f] = rand(NAMES); any(((x, _),) -> q.names[x] == q.names[f], fields) && (must_number = true); push!(fields, f => rand((:Int, :Bool))))
            what === :remove && length(fields) > 1 && deleteat!(fields, rand(1:length(fields)))
            what === :order && shuffle!(fields)
            what === :rename && (q.names[rand(fields)[1]] = rand(NAMES); must_number = true)
            what === :type && (i = rand(1:length(fields)); fields[i] = fields[i][1] => rand((:Int, :Bool)))
            q.contents[s] = Struct(make_comment(), fields)
        elseif way === :constant; add!(rand(NAMES), Constant(make_comment(), rand(0:99)))
        elseif way === :value && (c = pick(live(q, Constant))) !== nothing; q.contents[c] = Constant(make_comment(), rand(0:99)); push!(changed, c); end
    end
    isempty(changed) && return nothing
    unique!(changed); numbers = must_number || rand() < 0.3; text = write_text(p, q, changed, numbers)
    if !numbers && any(id -> !haskey(p.names, id) && occursin(id, text), keys(q.names)); numbers = true; text = write_text(p, q, changed, numbers); end
    return q, text, group, numbers
end
function write_text(p, q, changed, numbers)
    w = make_writer(q)
    texts = map(changed) do id
        c = q.contents[id]
        together = numbers && c isa Method_ && !haskey(p.contents, c.owner.id) && haskey(q.contents, c.owner.id) ? c.owner.id : nothing
        write_definition(w, id; numbers, together)
    end
    return join(texts, "\n\n")
end
# The numbers of new things can differ, when the text has none. The places and the names tell which is which.
function match_numbers(p, q, r)
    other = Dict{Id,Id}()
    for (g, l) in q.order; length(l) == length(get(r.order, g, Id[])) || return r
        for (a, b) in zip(l, r.order[g]); a == b || (other[b] = a); end; end
    for (id, c) in r.contents; c isa Struct || continue; d = get(q.contents, get(other, id, id), nothing)
        d isa Struct && length(d.fields) == length(c.fields) && for ((a, _), (b, _)) in zip(d.fields, c.fields); a == b || (other[b] = a); end; end
    new(id) = get(other, id, id); change(use, _) = is_open(use) ? use : bind_use(new(use.id))
    contents = Dict{Id,Content}(new(id) => (c = change_uses(change, c); c isa Struct ? Struct(c.comment, [new(f) => t for (f, t) in c.fields]) : c) for (id, c) in r.contents)
    return Program(Dict(new(id) => n for (id, n) in r.names), contents, Dict(g => new.(l) for (g, l) in r.order))
end

function find_difference(a, b)
    for f in (:contents, :names, :order), k in union(keys(getfield(a, f)), keys(getfield(b, f)))
        x, y = get(getfield(a, f), k, nothing), get(getfield(b, f), k, nothing); x == y || return "$f of $k: $x AND $y"
    end
end

# ── the checks ──────────────────────────────────────────────────────────────
# `new` is `old`, but an open use can be bound now, to the only thing that has its name.
function is_same_meaning(p, old, new)
    old == new && return true
    a, b = collect_uses(old), collect_uses(new); length(a) == length(b) || return false
    i = Ref(0); index = make_index(p)
    filled = change_uses((use, place) -> (i[] += 1; is_open(use) && !is_open(b[i[]]) && get(p.names, b[i[]].id, nothing) == use.name &&
        (place isa Object || get(index, use.name, Id[]) == [b[i[]].id]) ? b[i[]] : use), old)
    return filled == new
end
check_others(p, r, except) = for (id, c) in p.contents
    id in except || !haskey(r.contents, id) || check(is_same_meaning(r, c, r.contents[id]), "a use in $id changed without a request")
end
has_unclear_name(p, id) = (c = p.contents[id]; w = make_writer(p); v = c isa Method_ ? find_variables(w.types, c) : nothing; found = false;
    each_use((u, place) -> is_open(u) && length(find_things(p, w.index, w.types, v, u.name, place)) > 1 && (found = true), c); found)
function check_program(p)
    files = save_files(p); q = try load_files(files) catch e; e isa Refused ? throw(Wrong("load refused: $(e.reason)")) : rethrow() end
    check(q == p, "save and load give another program")
    listed = reduce(vcat, values(p.order); init = Id[]); live_things = [id for (id, c) in p.contents if !(c isa Group)]
    check(sort(listed) == sort(live_things), "a thing has no place, or two")
    for c in values(p.contents), u in collect_uses(c); check(is_open(u) || haskey(p.names, u.id), "a use of a thing without a name"); end
    id = pick(live(p, Union{Struct,Constant,Function_,Method_})); id === nothing && return files
    text = write_definition(make_writer(p), id; numbers = p.contents[id] isa Method_ && !haskey(p.contents, p.contents[id].owner.id))
    p.contents[id] isa Method_ && !haskey(p.contents, p.contents[id].owner.id) || has_unclear_name(p, id) || check((try set_text(p, text, first(keys(p.order))) catch e; e isa Refused ? e : rethrow() end) == p, "the answer of show changes the program: $text")
    return files
end
# As a person with a search tool: only the raw text, and no rule of the model.
function check_search(p, files)
    found = Dict{String,Set{Id}}()
    for text in values(files), line in split(text, '\n')
        m = match(r"^(?:(?:struct|const) (\w+)|function (\w+) end).*# ~(\w+)$|^function (\w+)\(.*# ~(\w+) \w+$", line); m === nothing && continue
        x = filter(!isnothing, m.captures); push!(get!(() -> Set{Id}(), found, x[1]), x[2])
    end
    for text in values(files), block in split(chomp(text), "\n\n")
        b = read_block(block); b.kind === Method_ || continue; id = b.numbers[1][end]; i = 0; uses = collect_uses(p.contents[id]); written = collect_uses(b.content)
        each_use(b.content) do use, place
            i += 1; place isa Object && return; use.id == "" || return count!(:numbered)
            hits = get(found, use.name, Set{Id}()); length(b.numbers[1]) == 2 && i == 1 && return
            is_open(uses[i]) ? check(length(hits) != 1, "an open name has one thing") : check(hits == Set([uses[i].id]), "a search for $(use.name) finds $(length(hits)) things")
            count!(:plain)
        end
    end
end

# ── one world ───────────────────────────────────────────────────────────────
function start_program()
    p = add_group(add_group(Program(), "motion", "The motion of one body."), "test"); g, h = sort!(collect(keys(p.order)); by = g -> p.names[g])
    p = set_text(p, "struct State\n    position::Int\n    speed::Int\nend\n\nconst limit = 100\n\n# Back to the start.\nfunction wrap(position::Int)\n    if position < limit\n        return position\n    end\n    return 0\nend", g)
    p = set_text(p, "function advance(state::State)\n    return State(wrap(state.position + state.speed), state.speed)\nend", g)
    return set_text(p, "function test_advance()\n    return advance(State(5, 2)).position == 7\nend", h)
end
add_program!(w, b, p, origins) = (push!(w.programs, p); push!(w.origins, origins); push!(w.committed, rand() < 0.4 || length(origins) == 2); w.branches[b] = length(w.programs))
function merge_step!(w)
    s, t = shuffle(1:4)[1:2]; a, b = w.branches[s], w.branches[t]; a in find_ancestors(w.origins, b) && return
    if b in find_ancestors(w.origins, a); w.branches[t] = a; count!(:forward); return; end
    source, target = w.programs[a], w.programs[b]; numbers = find_bases(w.origins, a, b); bases = [w.programs[n] for n in numbers]
    conflicts = Any[]; length(bases) > 1 && count!(:merges_with_more_bases)
    function choose(kind, id, x, y)
        push!(conflicts, kind)
        kind === :content && any(z -> z !== nothing && all(q -> (q = get(q.contents, id, nothing); q !== nothing && is_same_meaning(source, q, z) || q !== nothing && is_same_meaning(target, q, z)), bases), (x, y)) && count!(:conflict_by_binding)
        return rand((x, y))
    end
    r = merge_programs(bases, source, target, choose); count!(:merges); isempty(conflicts) || count!(:merges_with_conflict)
    for (id, c) in r.contents                    # each content comes from one side, and no use changed its meaning
        check(any(p -> haskey(p.contents, id) && is_same_meaning(r, p.contents[id], c), (source, target)), "the merge made a content that no side has")
        isempty(conflicts) || continue
        if c isa Group && !(haskey(source.contents, id) && haskey(target.contents, id)) && !all(q -> !haskey(q.contents, id), bases)
            check(!isempty(r.order[id]), "a deleted group stays without a thing in it"); count!(:group_stays); continue
        end
        old = [get(p.contents, id, nothing) for p in bases]; x, y = get(source.contents, id, nothing), get(target.contents, id, nothing)
        any(!=(x), old) && check(x !== nothing && is_same_meaning(r, x, c), "the merge lost an edit of the source"); any(!=(y), old) && check(y !== nothing && is_same_meaning(r, y, c), "the merge lost an edit of the target")
    end
    compare_with_git(w, numbers, a, b, r, conflicts); add_program!(w, t, r, [b, a]); check_program(r)
end
has_wrong_use(c, d) = any(((u, v),) -> u != v && !is_open(v), zip(collect_uses(c), collect_uses(d)))      # it leads to another thing, and no error shows it
# What another store and git make of the same merge.
const GIT = Ref(0.1)
function compare_with_git(w, numbers, a, b, r, conflicts)
    known = find_bases(w.origins, a, b, n -> w.committed[n] || n == a || n == b || n == 1)
    others = Any[]; q = merge_programs([w.programs[n] for n in known], w.programs[a], w.programs[b], (k, id, x, y) -> (push!(others, k); k === :double ? x : y))
    isempty(conflicts) || count!(:load_stops_decided); known == numbers || count!(:other_bases)
    isempty(conflicts) && !isempty(others) && count!(:load_stops_bases); isempty(conflicts) && isempty(others) && save_files(q) != save_files(r) && count!(:load_stops_order)
    rand() < GIT[] && length(numbers) == 1 || return
    sides = save_files.((w.programs[numbers[1]], w.programs[b], w.programs[a])); count!(:git)
    files = merge_lines(sides...); files === nothing && return count!(:git_conflict); count!(:git_clean)
    with_hash = merge_lines(add_hash.(sides)...); with_hash === nothing || check(allequal(sides) || sides[2] == sides[3] || sides[1] in sides[2:3], "git made a merge of two changes with the file of the hash")
    with_hash === nothing ? count!(:git_clean_stopped_by_hash) : check(has_right_hash(with_hash), "the hash is wrong after a merge of git that has no change on one side")
    loaded = try load_files(files) catch; nothing end
    loaded === nothing ? count!(:git_clean_refused) : !isempty(conflicts) ? count!(:git_clean_but_conflict) : loaded == r ? count!(:git_clean_equal) :
        any(((id, c),) -> haskey(loaded.contents, id) && has_wrong_use(c, loaded.contents[id]), r.contents) ? count!(:git_clean_wrong_use) :
        loaded.contents == r.contents ? count!(:git_clean_other_order) : count!(:git_clean_open_name)
end
function edit_step!(w)
    b = rand(1:4); p = w.programs[w.branches[b]]; way = rand((:set, :set, :set, :set, :wrong, :rename, :rename, :delete, :bind, :move, :group, :stale)); except = Id[]
    fields = find_fields(p); things = live(p, Union{Struct,Constant,Function_}); names = [things; sort!(collect(keys(fields)))]; r = p
    try
        if way === :set
            made = edit_as_agent(p); made === nothing && return; q, text, group, numbers = made
            want = try finish(q) catch e; e isa Refused ? (return count!(:agent_error)) : rethrow() end
            r = try set_text(p, text, group) catch e; e isa Refused ? throw(Wrong("set refused: $(e.reason)\n$text")) : rethrow() end
            got = numbers ? r : match_numbers(p, want, r); check(got == want, "the text means something else than the agent meant: $(find_difference(want, got))\n$text")
            except = [id for (id, c) in q.contents if get(p.contents, id, nothing) != c]
        elseif way === :wrong                    # a name that two things have, without a number
            index = make_index(p); two = sort!([n for (n, l) in index if length(l) > 1]); isempty(two) && return; name = rand(two)
            is_refused = try set_text(p, "function unused_name()\n    return $name(1)\nend", first(keys(p.order))); false catch e; e isa Refused || rethrow(); true end
            check(is_refused, "a name of two things was accepted"); return count!(:refused_name)
        elseif way === :rename; isempty(names) && return; r = rename(p, rand(names), rand(NAMES))
        elseif way === :delete; length(p.contents) > 10 || return; x = rand(live(p, Content)); r = delete_thing(p, x)
        elseif way === :bind
            from = rand(sort!(collect(keys(p.names)))); to = pick(haskey(fields, from) ? sort!(collect(keys(fields))) : things); (to === nothing || from == to || is_group(p, from)) && return
            r = bind_thing(p, from, to)
            for (id, c) in p.contents
                want = change_uses((u, place) -> u.id == from && (haskey(p.contents, from) || haskey(fields, from) ? !(c isa Method_ && place === :outside && u == c.owner) : true) ? bind_use(to) : u, c)
                check(is_same_meaning(r, want, r.contents[id]), "bind changed another use")
            end
            except = collect(keys(p.contents))
        elseif way === :move; x = pick(live(p, Union{Struct,Constant,Function_,Method_})); g = rand(sort!(collect(keys(p.order)))); behind = pick(setdiff(p.order[g], [x])); x === nothing && return; r = move_thing(p, x, g, behind)
        elseif way === :group; r = rand() < 0.3 ? add_group(p, rand(NAMES)) : (g = rand(sort!(collect(keys(p.order)))); rename(p, g, rand(NAMES)))
        else return stale_step(w, p); end
    catch e
        e isa Refused || rethrow(); return count!(:refused)
    end
    count!(way); r == p || count!(:edits_that_change); check_others(p, r, except); check_names(p, r, way); files = check_program(r); rand() < 0.1 && check_search(r, files); add_program!(w, b, r, [w.branches[b]])
end
check_names(p, r, way) = way in (:delete, :bind, :move) && for (id, n) in r.names; check(get(p.names, id, n) == n, "a name changed"); end
# An agent read a definition, then others changed the program, and then it writes the old text with a new comment.
function stale_step(w, p)
    n = w.branches[1]; seen = rand(sort!(collect(find_ancestors(w.origins, n)))); old, now = w.programs[seen], w.programs[n]
    ids = [m for m in live(old, Method_) if haskey(now.contents, m) && now.contents[m] == old.contents[m] && haskey(old.contents, old.contents[m].owner.id)]; isempty(ids) && return
    m = rand(ids); text = write_definition(make_writer(old), m); count!(:stale)
    if !has_unclear_name(old, m)                 # bound in the program that the agent read, and then merged: no use changes
        q = set_text(old, "# read again\n" * text, first(keys(old.order))); want = copy(now); want.contents[m] = q.contents[m]
        check(merge_programs([old], q, now, (kind, x...) -> throw(Wrong("a conflict at an edit of an old text: $kind"))) == finish(want), "an edit of an old text changed more than the comment"); count!(:stale_merged)
    end
    r = try set_text(now, text, first(keys(now.order))) catch e; e isa Refused || rethrow(); return count!(:stale_refused) end
    r.contents[m] == now.contents[m] && return count!(:stale_equal)
    is_silent = !any(((u, v),) -> u != v && is_open(v), zip(collect_uses(now.contents[m]), collect_uses(r.contents[m])))
    count!(is_silent ? :stale_silent : :stale_open)
end
function run_world(seed, edits)
    Random.seed!(seed); w = World([start_program()], [Int[]], fill(1, 4), [true])
    for k in 1:edits
        try rand() < 0.15 ? merge_step!(w) : edit_step!(w); count!(:steps)
        catch e; e isa Wrong || rethrow(); return (seed, k, e.what); end
    end
    lock(() -> append!(SIZES, length(p.contents) for p in w.programs[w.branches]), LOCK); return nothing
end
const SIZES = Int[]
function main(edits)
    worlds = cld(edits, EDITS); time = @elapsed wrong = filter(!isnothing, fetch.([Threads.@spawn run_world(s, EDITS) for s in 1:worlds]))
    println("fault $FAULT: $(COUNTS[:steps]) steps in $worlds worlds, $(round(time)) s, worlds that stopped with a wrong result: $(length(wrong))")
    for (s, k, what) in first(wrong, 3); println("  world $s, step $k: ", first(what, 700)); end
    isempty(wrong) && println("  things in a program at the end: median $(sort(SIZES)[end ÷ 2]), largest $(maximum(SIZES))\n  ", join(["$k $v" for (k, v) in sort!(collect(COUNTS))], ", "))
    return length(wrong)
end
abspath(PROGRAM_FILE) == @__FILE__() && main(parse(Int, get(ARGS, 1, "140000")))
