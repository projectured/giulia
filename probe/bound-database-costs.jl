# What an edit costs when the program is bound. The script stops when a row is not the one of section 7 of
# plan/pending/the-program-is-a-bound-database.md. Then it makes the two merges of that section, with the
# model and with git. Run: julia --startup-file=no probe/bound-database-costs.jl
include("bound-database-compiler.jl")

# ── the table ───────────────────────────────────────────────────────────────
function count_versions(a, b)
    count_changes(x, y) = count(k -> get(x, k, nothing) != get(y, k, nothing), union(keys(x), keys(y)))
    return count_changes(a.names, b.names) + count_changes(a.contents, b.contents) + length(find_moved(a, b))
end
function cycle(title, before, p, want)                     # want: the functions that compile, the tests that run, the tests that fail or can not run
    analysed, compiled, ran, bad = measure_edit(p)
    println("| $title | $(count_versions(before, p)) | $(list(analysed)) | $(list(compiled)) | $(list(ran)) | $(list(bad)) |")
    got = join(list.((compiled, ran, bad)), " / "); got == want || error("$title: expected $want, got $got"); return p
end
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
