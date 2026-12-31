# A list from a rule with a `,` between two loops, `[f(r, c) for r in rows, c in columns]`. The compiler gives the loops their order (`compiler/BlockValue.gl`), and the library gives the result its shape
# (`library/matrix.gl`). Each result is compared with the one of stock Julia. `MatrixRowTest.jl` has the rows in brackets, and `CartesianIndexTest.jl` has the places of a matrix.

using Random: MersenneTwister
load_helpers("MatrixForms")

const RULE_BODIES = [
    "return string([r + c for r in 1:2, c in 1:3], [r for r in 1:2, c in 1:3 if r < c], [r * c for r in 0:3, c in [5, 7]], [(r, c) for r in (1, 2.5), c in \"ab\"])",
    "return string(typeof([r + c for r in 1:2, c in 1:3]), typeof([r / c for r in 1:2, c in 1:3]), typeof([string(r) for r in 1:2, c in 1:3]), typeof(Any[r for r in 1:2, c in 1:3]), typeof(Float64[r for r in 1:2, c in 1:3]))",
    "return string(typeof([r + c for r in 1:0, c in 1:3]), size([r + c for r in 1:0, c in 1:3]), size([r + c for r in 1:2, c in 1:0]), size(Int[r for r in 1:0, c in 1:0]), [r for r in 1:0, c in 1:3])",
    # The loops with an open type, and an element with an open type.
    "return string([r + c for r in hide(1:2), c in hide([1, 2.5])], typeof([hide(r) for r in 1:2, c in 1:2]), typeof([Any[0.5, 2][r] for r in 1:2, c in 1:2]), [hide(r) for r in Any[1, \"a\"], c in hide((1, 2))])",
    # A test and a later `for` give a list.
    "return string([(r, c) for r in 1:3, c in 1:3 if r != c], [(r, c, d) for r in 1:2, c in 1:2 for d in r:c], [(r, c, d) for r in 1:2, c in 1:3 if r < c for d in c:3 if d > r], [(r, c, d) for r in 1:2, c in 1:2, d in 1:2 if r + c + d > 4])",
    # The values of both loops come one time, before the first element.
    "counter = Counter(0)\nlist = [r + 10 * c + 100 * counter.count for r in make_list(counter, [1, 2]), c in make_list(counter, [3, 4])]\nreturn string(list, counter.count)",
    "count = 3\nlist = [(count = count + 1; r * c) for r in 1:count, c in 1:count]\nreturn string(list, count)",
    "items = [1, 2]\nlist = [(push!(items, r); r + c) for r in 1:length(items), c in 1:length(items)]\nreturn string(list, items)",
    "counter = Counter(0)\nreturn string([(count_up!(counter), r, c) for r in 1:2, c in 1:2])",
    # `enumerate`, `zip` and names in parentheses.
    "return string([(i, x, y) for (i, x) in enumerate([5, 6]), y in 1:2], [(x, y, z) for x in 1:2, (y, z) in zip([1, 2, 3], (4, 5))], [k + v + x for (k, v) in [(1, 2), (3, 4)], x in 1:2], [1 for _ in 1:2, _ in 1:3])",
    "return string([(k, v, s) for (k, v) in Dict(1 => \"a\"), s in Set([7])], [p for p in (a = 1, b = 2), q in 1:2], [(i, x, y) for (i, x) in enumerate(hide([5, 6])), y in enumerate(\"a\")])",
    # The first variable can get another value in the element.
    "return string([(r = r + c; r) for r in 1:2, c in 1:2], [begin s = r * c; s + 1 end for r in 1:2, c in 1:2])",
    "actions = [() -> r * 10 + c for r in 1:2, c in 1:2]\nreturn string(size(actions), actions[1, 2](), actions[2, 1]())",
    "r = 5\nc = 6\nlist = [r + c for r in 1:2, c in 1:2]\nreturn string(r, c, list, [[r * c for r in 1:x, c in 1:y] for x in 1:2, y in 1:2])",
    "return string(sum([r * c for r in 1:3, c in 1:3]), length([r for r in 1:3, c in 1:3]), [r for r in 1:3, c in 1:3][2, 3], [x for x in [1, 2], y in [z for z in 1:3 if z > 1]])",
    # A value that finds its count only with a loop gives a list, and so does a number.
    "return string([string(x, y) for x in eachsplit(\"a b\", ' '), y in 1:2], [string(x, y) for x in 1:2, y in eachsplit(text, 'b')], [x + y for x in hide(5), y in 1:3], [x + y for x in 1:3, y in hide(5)])",
    "return string([x for x in 1:1:3, y in 3:-1:1], [x for x in UInt8(1):UInt8(2), y in 'a':'b'], [x * y for x in [1.0, 2.5], y in Float32[1, 2]])",
    "return string([r + c for r in [1, 2, 0], c in Int[]], [1 ÷ r for r in [1, 0], c in 1:2])",
    "return string([Int8(100 * r) for r in 1:2, c in 1:2])",
    "return string([x for x in hide(nothing), y in 1:2])"]

const RULE_VALUES = ["1:2", "1:3", "0:1", "[1, 2]", "[2.5, 1.0]", "(1, 2, 3)", "Any[1, 2.5]", "hide([1, 2])", "hide((3, 4))", "\"ab\"", "2:-1:1", "Int[]", "UInt8[1, 2]", "[true, false]", "Set([4])", "eachsplit(text, 'b')", "[x + y for x in 1:2 for y in 1:2]"]

"A random list from a rule with two loops or more, whose element names each variable."
function draw_rule_body(random)
    count = rand(random) < 0.8 ? 2 : 3
    names = ["r", "c", "d"][1:count]
    loops = ["$name in $(rand(random, RULE_VALUES))" for name in names]
    has_test = count == 3 || rand(random) < 0.3
    test = has_test ? " if string($(names[1])) != string($(names[2]))" : ""
    later = rand(random) < 0.2 ? " for e in 1:2" : ""
    names = later == "" ? names : [names; "e"]
    type = rand(random, ["", "", "", "Any"])
    element = rand(random, ["($(join(names, ", ")))", "string($(join(names, ", ")))", "[$(join(names, ", "))]", "$(names[1])"])
    # Of an empty list with an open type, no element says which type the elements of the result have.
    any(contains("Int[]"), loops) && any(contains(r"Any|hide"), loops) && return draw_rule_body(random)
    return "list = $type[$element for $(join(loops, ", "))$test$later]\nreturn string(typeof(list), size(list), list)"
end

@testset "a list from a rule with two loops" begin
    random = MersenneTwister(20261231)
    @test compare_form_bodies([RULE_BODIES; [draw_rule_body(random) for _ in 1:40]]) == []
end
