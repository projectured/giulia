# What an edit costs when a macro makes the function `wrap` of the example. The script stops when a row is not
# the one of section 7 of plan/pending/the-macros-are-a-program-of-their-own.md.
# Run: julia --startup-file=no probe/macro-program-costs.jl
include("macro-programs.jl")

# ── read a text ─────────────────────────────────────────────────────────────
# A name outside of a quote means a thing of the macro program, and a name in a quote a thing of the main program.
struct Names; own::Program; below::Program; end
find_one(p, name) = (found = [id for (id, n) in p.names if n == string(name) && !is_group(p, id)]; isempty(found) ? nothing : bind_use(only(found)))
function read_code(n::Names, e, variables, quoted = false)
    p = quoted ? n.below : n.own; walk(x, q = quoted) = read_code(n, x, variables, q)
    e isa Symbol && return e in variables || e in TYPES ? e : something(find_one(p, e), e)
    e isa QuoteNode && return read_code(n, Expr(:quote, e.value), variables, quoted)
    e isa Expr || return e
    args = filter(a -> !(a isa LineNumberNode), e.args)
    e.head === :quote && return Expr(:quote, length(args) == 1 ? walk(args[1].head === :block && length(args[1].args) == 2 ? args[1].args[2] : args[1], true) : Expr(:block, [walk(a, true) for a in args]...))
    e.head === :$ && return Expr(:$, walk(args[1], false))
    e.head === :. && return Expr(:., walk(args[1]), find_one(p, args[2].value))
    e.head === :struct && return Expr(:struct, walk(args[2]), [a isa Expr && a.head === :(::) && a.args[1] isa Symbol ? Expr(:(::), something(find_one(n.own, a.args[1]), a.args[1]), walk(a.args[2])) : walk(a) for a in args[3].args if !(a isa LineNumberNode)]...)
    e.head === :macrocall && return Expr(:macrocall, find_one(quoted ? n.own : error("a macro call in a macro"), chopprefix(string(args[1]), "@")), [walk(a) for a in args[2:end]]...)
    return Expr(e.head, Any[is_word(e, i) ? a : walk(a) for (i, a) in enumerate(args)]...)
end
function collect_symbols(e)         # the arguments and the variables, also those of a quote
    found = Set{Symbol}(); each_expression(x -> x.head in (:(=), :(::)) && x.args[1] isa Symbol && push!(found, x.args[1]), e); return found
end
add_thing(p, group, name, c; id = make_id()) = (p = copy(p); p.contents[id] = c; name === nothing || (p.names[id] = name); push!(p.order[group], id); p)
function set_macro(p, below, text, group)          # a macro with the same name gets this content
    e = Meta.parse(text); name = string(e.args[1].args[1]); arguments = Symbol[e.args[1].args[2:end]...]; old = [id for (id, n) in p.names if n == name]
    id = isempty(old) ? make_id() : old[1]; isempty(old) && (p = add_thing(p, group, name, Macro_("", arguments, Expr(:block)); id)); p = copy(p)
    p.contents[id] = Macro_("", arguments, read_code(Names(p, below), e.args[2], union(collect_symbols(e.args[2]), arguments))); return p
end

# ── the programs ────────────────────────────────────────────────────────────
const MACRO = """macro wrap_at(limit, target)
    name = thing(target)
    return quote
        function \$name(position::Int)
            if position < \$limit
                return position
            end
            return 0
        end
    end
end"""
stop(kind, x...) = error("a conflict: $kind $x")
const STORED = Store(); const COMPILED = Set{UInt}()
println("| edit | macro calls that run | functions that compile | tests that run | failed or can not run |\n|---|---|---|---|---|")
function cycle(w, n, title, want)
    chain = get_chain(w, n); STORED.runs[] = 0; plain = make_plain(chain, STORED); isempty(plain.errors) || error("$title: $(plain.errors)")
    macros = String[]; names = chain.macros.program.names
    for kept in Iterators.flatten(values(STORED.records)), (key, h) in kept.ran; h in COMPILED || (push!(COMPILED, h); push!(macros, names[key[2]])); end
    _, compiled, ran, bad = measure_edit(plain.program); got = "$(STORED.runs[]) / " * join(list.((sort!([macros; compiled]), ran, bad)), " / ")
    println("| $title | ", replace(got, " / " => " | "), " |"); got == want || error("$title: expected $want, got $got"); return n
end
w = World([], [], [], [])
main = add_group(Program(), "motion"); const MOTION = only(keys(main.order)); without = [m.match for m in eachmatch(r"^(struct|function) .*?\nend$"sm, TEXT) if !startswith(m.match, "function wrap(")]
main = set_text(main, "function wrap end\n\n" * join(without, "\n\n"), MOTION); const WRAP = find_thing(main, "wrap")
macros = add_group(Program(), "macros"); const MACROS = only(keys(macros.order)); macros = set_macro(macros, main, MACRO, MACROS); const WRAP_AT = find_thing(macros, "wrap_at")
call(limit) = Call_("", Expr(:macrocall, bind_use(WRAP_AT), limit, Define(WRAP, Function_(""))))
const CALL = make_id(); main = copy(main); delete!(main.contents, WRAP); filter!(!=(WRAP), main.order[MOTION]); main = add_thing(main, MOTION, nothing, call(100); id = CALL); main.names[WRAP] = "wrap"
set_call(limit) = p -> (p = copy(p); p.contents[CALL] = call(limit); p)
set_wrap_at(changes...) = p -> set_macro(p, main, replace(MACRO, changes...), MACROS)
above = add_program!(w, macros, 0, Int[]); const THREE = "test_advance, test_second_step, test_wrap"
P = cycle(w, add_program!(w, main, above, Int[]), "the first time", "1 / advance, make_state, test_advance, test_make_state, test_second_step, test_wrap, wrap, wrap_at / test_advance, test_make_state, test_second_step, test_wrap / -")
A = cycle(w, edit_program!(w, P, 0, set_call(50)), "1 agent A: `50` in the call", "1 / wrap / $THREE / -")
B = cycle(w, edit_program!(w, P, 1, set_wrap_at("<" => "<=")), "2 agent B: `<=` in the macro", "1 / wrap, wrap_at / $THREE / test_wrap")
M = cycle(w, merge_numbers!(w, A, B, stop), "3 the merge of A and B", "1 / wrap / $THREE / -")
cycle(w, edit_program!(w, B, 1, set_wrap_at()), "4 agent B undoes the edit", "0 / - / - / -")
cycle(w, edit_program!(w, P, 1, p -> (p = copy(p); c = p.contents[WRAP_AT]; p.contents[WRAP_AT] = Macro_("Back to the start.", c.arguments, c.body); p)), "5 a comment in the macro", "0 / - / - / -")
cycle(w, edit_program!(w, P, 1, set_wrap_at("    return quote" => "    last = limit\n    return quote", "\$limit" => "\$last")), "6 the macro gets another text that makes equal code", "1 / wrap_at / - / -")
cycle(w, edit_program!(w, P, 1, p -> set_macro(p, main, replace(MACRO, "wrap_at" => "other"), MACROS)), "7 a new macro without a call", "0 / - / - / -")
cycle(w, edit_program!(w, P, 0, p -> set_text(p, replace(definition("make_state"), "(0, 2)" => "(10, 2)"), MOTION)), "8 `make_state` gets a new body", "0 / make_state / test_make_state, test_second_step / -")
cycle(w, edit_program!(w, P, 0, p -> rename(p, WRAP, "wrap_position")), "9 `wrap` gets another name", "0 / - / - / -")
cycle(w, edit_program!(w, P, 1, p -> rename(p, WRAP_AT, "wrap_position_at")), "9 the macro gets another name", "0 / - / - / -")
cycle(w, edit_program!(w, P, 1, set_wrap_at("name" => "function_name", "position" => "place")), "  the variables of the macro get other names", "0 / - / - / -")
made = make_plain(get_chain(w, M), STORED).program
println("\nThe merge has these versions: ", join([string(m.body) for (id, m) in made.contents if m isa Method_ && m.owner.id == WRAP], "\n"))
