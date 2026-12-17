# A small compiler for the model in `bound-database.jl`: the questions of `count-questions.jl`, asked about
# things. No question gives a name, except `name`, which only the choice of the tests asks. A variable is a
# number. It makes no machine code: the text for LLVM stands for it. `bound-database-costs.jl` and
# `macro-program-costs.jl` use it.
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
        e.head === :failed && throw(Unfit(e.args[1]))            # a macro call without a result (macro-programs.jl)
        e.head === :block && return (nothing, join([walk(x)[2] for x in e.args], ";"))
        e.head === :return && ((t, s) = walk(e.args[1]); push!(results, t); return (t, "ret $(find_layout(r, t)) $s"))
        e.head === :(=) && ((t, s) = walk(e.args[2]); get!(types, e.args[1], t); return (t, "%$(e.args[1]) = $s"))
        e.head === :if && return (nothing, "br " * join([walk(x)[2] for x in e.args], " | "))
        if e.head === :.
            t, s = walk(e.args[1]); fields = ask(r, :content, t).fields; i = findfirst(f -> f[1] == e.args[2].id, fields)
            i === nothing && throw(Unfit("the type has no such field")); return (to_key(fields[i][2]), "$s.$i")
        end
        f = e.args[1]; a = [walk(x) for x in e.args[2:end]]; s = join(last.(a), ", "); f in OPERATORS && return (f in (:<, :<=, :(==)) ? :Bool : :Int, "$f $s")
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

# What the cycle of an edit does: the functions that it analyses, the ones that compile, the tests that run, and the
# ones that fail or can not run. The store holds the answers of all programs that were there before.
function measure_edit(p)
    r = Run(p, Dict(), [], []); tests = [(f, only(m for (m, c) in p.contents if c isa Method_ && c.owner.id == f)) for f in ask(r, :tests, nothing)]
    results = [(f, ask(r, :test, m)) for (f, m) in tests]; name(m) = p.names[p.contents[m].owner.id]
    texts = Dict(r.answers[(:function, m)][2] => name(m) for (k, m) in keys(r.answers) if k === :function)
    analysed = sort!([name(m) for (k, m) in r.asked if k === :function]); compiled = sort!([texts[t] for (k, t) in r.asked if k === :code])
    ran = sort!([name(m) for (k, m) in r.asked if k === :test && r.answers[(k, m)] !== nothing]); return analysed, compiled, ran, sort!([p.names[f] for (f, x) in results if x !== true])
end
list(x) = isempty(x) ? "-" : join(x, ", ")
const TEXT = match(r"const BASE = \"\"\"\n(.*?)\"\"\""s, read(joinpath(@__DIR__, "count-edits.jl"), String))[1]        # the example program
definition(head) = match(Regex("^(struct|function) " * head * "\\b.*?\\nend\$", "sm"), TEXT).match
find_thing(p, name) = only(id for (id, n) in p.names if n == name && (haskey(p.contents, id) || haskey(find_fields(p), id)) && !is_group(p, id))
find_method(p, name) = only(m for (m, c) in p.contents if c isa Method_ && c.owner.id == find_thing(p, name))
