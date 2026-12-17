# What an edit costs when the program is bound: the questions of `count-questions.jl`, asked about things.
# No question gives a name, except `name`, which only the choice of the tests asks. A variable is a number.
# It makes no machine code: the text for LLVM stands for it. The script stops when a row is not the one of
# section 7 of plan/pending/the-program-is-a-bound-database.md. Then it makes the two merges of that
# section, with the model and with git.
# Run: julia --startup-file=no probe/bound-database-costs.jl
include("bound-database.jl")
const Question = Tuple{Symbol,Any}
struct Record; reads::Vector{Pair{Question,UInt}}; answer::Any; end
const STORE = Dict{Question,Vector{Record}}()
struct Run; p::Program; answers::Dict{Question,Any}; stack::Vector{Vector{Pair{Question,UInt}}}; asked::Vector{Question}; end
function ask(r::Run, kind, x)
    q = (kind, x); haskey(r.answers, q) || (r.answers[q] = find_answer(r, q))
    isempty(r.stack) || push!(r.stack[end], q => hash(r.answers[q])); return r.answers[q]
end
function find_answer(r, (kind, x))       # the first four are the program
    kind === :name && return get(r.p.names, x, nothing)
    kind === :content && return drop_names(get(r.p.contents, x, nothing))
    kind === :tests && return sort!([f for (f, c) in r.p.contents if c isa Function_ && startswith(ask(r, :name, f), "test_")])
    kind === :method && return get(make_types(r.p).methods, x, nothing)
    for old in get(STORE, (kind, x), Record[])
        push!(r.stack, []); fits = all(((q, h),) -> hash(ask(r, q...)) == h, old.reads); pop!(r.stack); fits && return old.answer
    end
    push!(r.stack, []); push!(r.asked, (kind, x)); answer = compute(r, Val(kind), x)
    push!(get!(STORE, (kind, x), Record[]), Record(unique(pop!(r.stack)), answer)); return answer
end
drop_names(c) = c
drop_names(c::Struct) = Struct("", c.fields)
function drop_names(c::Method_)
    numbers = Dict{Symbol,Symbol}(); number(v) = get!(() -> Symbol("v", length(numbers) + 1), numbers, v); hidden = collect_variables(c)
    change(e) = e isa Symbol && e in hidden ? number(e) : !(e isa Expr) ? e : Expr(e.head, Any[change(a) for a in e.args]...)
    arguments = Pair{Symbol,Any}[number(a) => t for (a, t) in c.arguments]; return Method_("", c.owner, arguments, change(c.body))
end
struct Unfit <: Exception; message::String; end
compute(r, ::Val{:layout}, s) = (c = ask(r, :content, s); c isa Struct || throw(Unfit("a type was deleted")); "{" * join([t isa Symbol ? t : ask(r, :layout, t.id) for (_, t) in c.fields], ",") * "}")
find_layout(r, t) = t isa Symbol ? string(t) : ask(r, :layout, t)
to_key(t) = t isa Use ? t.id : t
compute(r, ::Val{:result}, m) = ask(r, :function, m)[1]
compute(r, ::Val{:code}, text) = length(text)
function compute(r, ::Val{:function}, m)                  # the type of the result, the text for LLVM and the called slots
    c = ask(r, :content, m); types = Dict{Symbol,Any}(a => to_key(t) for (a, t) in c.arguments); results = Any[]; slots = Any[]
    function walk(e)
        e isa Bool && return (:Bool, string(e)); e isa Int && return (:Int, string(e)); e isa Symbol && return (types[e], "%$e")
        e.head === :block && return (nothing, join([walk(x)[2] for x in e.args], ";"))
        e.head === :return && ((t, s) = walk(e.args[1]); push!(results, t); return (t, "ret $(find_layout(r, t)) $s"))
        e.head === :(=) && ((t, s) = walk(e.args[2]); get!(types, e.args[1], t); return (t, "%$(e.args[1]) = $s"))
        e.head === :if && return (nothing, "br " * join([walk(x)[2] for x in e.args], " | "))
        if e.head === :.
            t, s = walk(e.args[1]); fields = ask(r, :content, t).fields; i = findfirst(f -> f[1] == e.args[2].id, fields)
            i === nothing && throw(Unfit("the type has no such field")); return (to_key(fields[i][2]), "$s.$i")
        end
        f = e.args[1]; a = [walk(x) for x in e.args[2:end]]; s = join(last.(a), ", "); f in OPERATORS && return (f in (:<, :(==)) ? :Bool : :Int, "$f $s")
        is_open(f) && throw(Unfit("no thing has the name $(f.name)"))
        d = ask(r, :content, f.id); d isa Struct && return (f.id, "make $(find_layout(r, f.id)) $s")
        n = ask(r, :method, (f.id, Any[first.(a)...])); n === nothing && throw(Unfit(d === nothing ? "a function was deleted" : "no method"))
        push!(slots, (f.id, first.(a))); t = ask(r, :result, n); t === nothing && throw(Unfit("a called function has an error")); return (t, "call #$(length(slots)) $(find_layout(r, t)) $s")
    end
    text = try walk(c.body)[2] catch e; e isa Unfit ? (return (nothing, "", e.message)) : rethrow() end
    return (results[1], "define $(find_layout(r, results[1])) ($(join([find_layout(r, to_key(t)) for (_, t) in c.arguments], ", "))) $text", slots)
end
machine(r, m) = (f = ask(r, :function, m); f[1] === nothing || ask(r, :code, f[2]); f)
compute(r, ::Val{:machine}, m) = machine(r, m)
function reaches_error(r, m, seen = Set{Id}())
    m in seen && return false; push!(seen, m); f = ask(r, :function, m); f[1] === nothing && return true
    return any(s -> reaches_error(r, ask(r, :method, (s[1], Any[s[2]...])), seen), f[3])
end
function compute(r, ::Val{:test}, m)                      # it runs in Julia, with a number for each name
    reaches_error(r, m) && return nothing
    space = Module(); used = Set{Id}(); Core.eval(space, :(const USED = $used)); symbol(u) = Symbol("n_", u.id)
    julia(e) = e isa Use ? symbol(e) : !(e isa Expr) ? e : e.head === :. ? Expr(:., julia(e.args[1]), QuoteNode(symbol(e.args[2]))) : Expr(e.head, Any[julia(a) for a in e.args]...)
    for (s, c) in r.p.contents; c isa Struct && Core.eval(space, Expr(:struct, false, Symbol("n_", s), Expr(:block, [Expr(:(::), Symbol("n_", f), julia(t)) for (f, t) in c.fields]...))); end
    for (id, c) in r.p.contents
        c isa Method_ || continue
        Core.eval(space, Expr(:function, Expr(:call, symbol(c.owner), [Expr(:(::), a, julia(t)) for (a, t) in c.arguments]...), Expr(:block, :(push!(USED, $id)), julia(c.body))))
    end
    passed = Base.invokelatest(Base.invokelatest(getfield, space, symbol(r.p.contents[m].owner)))
    for n in sort!(collect(used)); push!(r.stack[end], (:machine, n) => hash((push!(r.stack, []); x = machine(r, n); pop!(r.stack); x))); end
    return passed
end

# ── the table ───────────────────────────────────────────────────────────────
function count_versions(a, b)
    count_changes(x, y) = count(k -> get(x, k, nothing) != get(y, k, nothing), union(keys(x), keys(y)))
    return count_changes(a.names, b.names) + count_changes(a.contents, b.contents) + length(find_moved(a, b))
end
function cycle(title, before, p, want)                     # want: the functions that compile, the tests that run, the tests that fail or can not run
    r = Run(p, Dict(), [], []); tests = [(f, only(m for (m, c) in p.contents if c isa Method_ && c.owner.id == f)) for f in ask(r, :tests, nothing)]
    results = [(f, ask(r, :test, m)) for (f, m) in tests]; name(m) = p.names[p.contents[m].owner.id]
    texts = Dict(r.answers[(:function, m)][2] => name(m) for (k, m) in keys(r.answers) if k === :function)
    analysed = sort!([name(m) for (k, m) in r.asked if k === :function]); compiled = sort!([texts[t] for (k, t) in r.asked if k === :code])
    ran = sort!([name(m) for (k, m) in r.asked if k === :test && r.answers[(k, m)] !== nothing]); bad = sort!([p.names[f] for (f, x) in results if x !== true])
    list(x) = isempty(x) ? "-" : join(x, ", "); println("| $title | $(count_versions(before, p)) | $(list(analysed)) | $(list(compiled)) | $(list(ran)) | $(list(bad)) |")
    got = join(list.((compiled, ran, bad)), " / "); got == want || error("$title: expected $want, got $got"); return p
end
const TEXT = match(r"const BASE = \"\"\"\n(.*?)\"\"\""s, read(joinpath(@__DIR__, "count-edits.jl"), String))[1]
definition(head) = match(Regex("^(struct|function) " * head * "\\b.*?\\nend\$", "sm"), TEXT).match
find_thing(p, name) = only(id for (id, n) in p.names if n == name && (haskey(p.contents, id) || haskey(find_fields(p), id)) && !is_group(p, id)); find_method(p, name) = only(m for (m, c) in p.contents if c isa Method_ && c.owner.id == find_thing(p, name))
println("| edit | new versions | analysed again | LLVM | tests that run | failed or can not run |\n|---|---|---|---|---|---|")
const EMPTY = add_group(add_group(Program(), "motion"), "other"); const MOTION = only(g for (g, n) in EMPTY.names if n == "motion"); const OTHER = only(g for (g, n) in EMPTY.names if n == "other")
edit(p, name, changes...) = set_text(p, replace(definition(name), changes...), MOTION)
const ALL = join([m.match for m in eachmatch(r"^(struct|function) .*?\nend$"sm, TEXT)], "\n\n"); const THREE = "test_advance, test_second_step, test_wrap"
P = cycle("1 first time", EMPTY, set_text(EMPTY, ALL, MOTION), "advance, make_state, test_advance, test_make_state, test_second_step, test_wrap, wrap / test_advance, test_make_state, test_second_step, test_wrap / -")
cycle("2 a comment", P, set_text(P, "# Back to the start.\n" * definition("wrap"), MOTION), "- / - / -")
A = cycle("3 agent A: wrap at 50", P, edit(P, "wrap", "100" => "50"), "wrap / $THREE / -")
B = cycle("4 agent B: start at 10", P, edit(P, "make_state", "(0, 2)" => "(10, 2)"), "make_state / test_make_state, test_second_step / -")
stop(kind, x...) = error("a conflict: $kind $x")
cycle("5 merge of A and B", B, merge_programs([P], A, B, stop), "- / test_second_step / -")
cycle("6 A undoes the edit", A, edit(A, "wrap"), "- / - / -")
cycle("7 a fault: wrap at 5", P, edit(P, "wrap", "100" => "5"), "wrap / $THREE / test_advance")
cycle("8 a new function without a caller", P, set_text(P, "function double(x::Int)\n    return x * 2\nend", MOTION), "- / - / -")
cycle("9 a new field in State", P, set_text(P, join([replace(definition("State"), "speed::Int" => "speed::Int\n    paused::Bool"), replace(definition("make_state"), "0, 2" => "0, 2, false"),
    replace(definition("advance"), ", state.speed)" => ", state.speed, state.paused)"), replace(definition("test_advance"), "5, 2" => "5, 2, false")], "\n\n"), MOTION),
    "advance, make_state, test_advance, test_make_state, test_second_step / test_advance, test_make_state, test_second_step / -")
D = cycle("11 wrap is deleted", P, delete_thing(P, find_thing(P, "wrap")), "- / - / $THREE")
cycle("12 wrap comes back, with its number", D, set_text(D, write_definition(make_writer(P), find_method(P, "wrap"); together = find_thing(P, "wrap")), MOTION), "- / - / -")
N = cycle("12 wrap comes back, without a number", D, edit(D, "wrap"), "- / - / $THREE")
cycle("   and then `bind`", N, bind_thing(N, find_thing(P, "wrap"), find_thing(N, "wrap")), "- / $THREE / -")
cycle("wrap gets another name", P, rename(P, find_thing(P, "wrap"), "wrap_position"), "- / - / -")
cycle("the field speed gets another name", P, rename(P, find_thing(P, "speed"), "pace"), "- / - / -")
cycle("an argument of wrap gets another name", P, edit(P, "wrap", "position" => "place"), "- / - / -")
cycle("State moves to another group", P, move_thing(P, find_thing(P, "State"), OTHER), "- / - / -")
cycle("advance and its method move to another group", P, move_thing(move_thing(P, find_thing(P, "advance"), OTHER), find_method(P, "advance"), OTHER), "- / - / -")

# ── the merges of section 7, with the model and with git ────────────────────
double(p) = p.contents[find_method(p, "double_step")]
called(p) = (u = first(u for u in collect_uses(double(p)) if u.id != double(p).owner.id && (is_open(u) || get(p.contents, u.id, nothing) isa Function_)); is_open(u) ? "open: $(u.name)" : "$(p.names[u.id])~$(u.id)")
println("\nA and B start from the program of row 1, where `wrap` is $(find_thing(P, "wrap"))")
B = set_text(P, "function double_step(position::Int)\n    return wrap(position + 2)\nend", OTHER); RENAMED = rename(P, find_thing(P, "wrap"), "wrap_position")
for (title, A) in ["A renames `wrap`" => RENAMED, "A also writes another `wrap`" => set_text(RENAMED, "function wrap(position::Int)\n    return position * 1000\nend", MOTION)]
    conflicts = []; m = merge_programs([P], A, B, (k, x...) -> (push!(conflicts, k); x[end])); println("$title\n  model: $(length(conflicts)) conflicts, `double_step` calls $(called(m)), save and load are equal: $(load_files(save_files(m)) == m)")
    files = merge_lines(save_files(P), save_files(B), save_files(A)); files === nothing && (println("  git: a conflict"); continue)
    g = try load_files(files) catch e; e end; println("  git: no conflict; each file is what save writes: ", g isa Program, g isa Program ? ", `double_step` calls $(called(g)), equal to the merge of the model: $(g == m)" : " ($(g.reason))")
end
files = save_files(P); by_hand = Dict(f => replace(t, "position < 100" => "position < 50") for (f, t) in files)
println("\nA person changes 100 to 50 in a file. The load accepts it: ", by_hand != files && load_files(by_hand) != P)
println("\n", files["motion.jl"])
