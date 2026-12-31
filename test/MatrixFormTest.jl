# The forms of a matrix in a program: its rows in brackets, `[a b; c d]`, a list from a rule with a `,` between two loops, `[f(r, c) for r in rows, c in columns]`, and the places
# `CartesianIndices(matrix)`. The compiler gives the loops their order (`compiler/BlockValue.gl`), and the library gives the result its shape (`library/matrix.gl`, `library/cartesian.gl`). Each result
# is compared with the one of stock Julia.

using Random: MersenneTwister
load_helpers("LibraryCalls", "MatrixPrograms")

const FORM_LIBRARY = string(MATRIX_LIBRARY, "\n", read_groups("cartesian.gl", "eachsplit.gl"))

const FORM_FUNCTIONS = """
    function hide(value)::Any
        return value
    end
    mutable struct Counter
        count::Int
    end
    function count_up!(counter::Counter)
        counter.count = counter.count + 1
        return counter.count
    end
    function describe(value)
        return string(typeof(value), " ", value, "; ")
    end
    function make_list(counter::Counter, items::Vector{Int})
        count_up!(counter)
        return items
    end
    function make_grid(height::Int, width::Int)::Matrix{Int}
        return [10 * row + column for row in 1:height, column in 1:width]
    end
    function add_all(items::A) where {T, A<:AbstractMatrix{T}}
        total = zero(T)
        for place in CartesianIndices(items)
            total = total + items[place]
        end
        return total
    end
    # The places of `matrix` that a way from its edge reaches without a wall, as the hand cursor of ProjecturEd finds them.
    function find_outside(matrix::AbstractMatrix{Int})
        outside = falses(size(matrix))
        rows, columns = axes(matrix)
        pending = [index for index in CartesianIndices(matrix)
                   if index[1] in (first(rows), last(rows)) || index[2] in (first(columns), last(columns))]
        steps = (CartesianIndex(1, 0), CartesianIndex(-1, 0), CartesianIndex(0, 1), CartesianIndex(0, -1))
        while !isempty(pending)
            index = pop!(pending)
            checkbounds(Bool, matrix, index) && !outside[index] && matrix[index] < 5 || continue
            outside[index] = true
            for step in steps
                push!(pending, index + step)
            end
        end
        return outside
    end
    function find_largest(matrix::AbstractMatrix{Int}, reach::Int)
        every = CartesianIndices(matrix)
        edge = CartesianIndex(reach, reach)
        return map(every) do index
            maximum(view(matrix, max(first(every), index - edge):min(last(every), index + edge)))
        end
    end
    """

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

"The rows of a matrix in brackets. `v`, `w`, `m` and `b` are lists and a matrix."
const ROW_VALUES = [
    ["[1 2]", "[1 2; 3 4]", "[1 2.5; 3 4]", "[text \"b\"; \"c\" \"d\"]", "[1 -2; 3 - 1 4]", "[1 2\n 3 4\n 5 6]", "Any[1 2; 3 4]", "Float64[1 2; 3 4]", "[(1, 2) (3, 4)]", "[nothing 1; 2 nothing]", "[1 text; :b nothing]", "[true 2; 3 4.0]", "Int[1 2]"],
    ["[v v]", "[m v]", "[v m]", "[m m; m m]", "[v v; 1 2]", "[v w]", "[1:2 3:4]", "[m; 1 2]", "[m; m]", "[m; m; m]", "Float64[v v; 1 2]", "Int[v v]", "[Int[] Int[]]", "[[1] 2]", "[1 [2.5]; [3] 4]", "Vector{Int}[v v]", "[Any[1, 2] v]", "[v... 1]", "[v... w...]"],
    ["[hide(1) 2; 3 4]", "[hide(v) hide(w)]", "[hide(m); hide(v) hide(v)]", "Any[hide(v) v]", "Float64[hide(1) 2; hide(3) 4]", "[hide(text) 1]", "[hide(1) hide(2.5)]", "[hide(v)... 1]", "[v nothing; 1 2][3, 2]", "[[1] nothing]", "[hide(b) hide(b)]"],
    ["[b b]", "[b [true, false]]", "[[true, false] b]", "[b b; b b]", "[b b; true false]", "[true false; b b]", "[b v]", "[falses(2, 2); trues(1, 2)]"],
    ["[1 2; 3 4][2, 1]", "sum([1 2; 3 4])", "size([1 2 3])", "[1 2; 3 4] == [1 2; 3 4]", "[x + 1 for x in vcat(1, [2, 3])]", "[[1 2] [3 4]]", "[[1 2]; [3 4]]", "[[v; 3] [1; v]]", "[(m[1, 2]) m[2, 1]; v[1] -v[2]]"]]
"Rows that give an error, or an element that the type before the `[` does not take."
const ROW_FAULTS = ["[1 2; 3]", "[1; 2 3]", "[1 2; 3 4 5; 6]", "[1 2 3; 4 5; 6]", "[text \"b\"; \"c\"]", "[1 text; 2]", "Any[1 2; 3]", "Int[1.5 2; 3 4]", "Int[hide(text) 2; 3 4]", "[v [1, 2, 3]]", "[v v; 1]", "[m; v]", "[v; m]", "[v 1]", "[hide(v) 1]", "[hide(1) 2; 3]",
                    "v[1 -1]"]
const ROW_START = "v = [1, 2]\nw = [3.5, 4]\nm = [1 2; 3 4]\nb = falses(2)\nb[1] = true\n"
const ROW_BODIES = [["$(ROW_START)return string($(join(("describe($value)" for value in values), ", ")))" for values in ROW_VALUES]; ["$(ROW_START)return describe($value)" for value in ROW_FAULTS]]

"The rows of a random matrix, whose values have a known or an open type. Most rows have the same width."
function draw_rows_body(random)
    lists = rand(random, Bool)
    values = lists ? ["v", "w", "[7, 8]", "m", "b", "1:2", "UInt8[1, 2]", "Any[1, text]"] : ["1", "2.5", "true", "UInt8(3)", "text", "nothing", "'c'", "(1, 2)"]
    width = rand(random, 1:3)
    kinds = rand(random, values, rand(random, 1:3))
    rows = [join((rand(random) < 0.2 ? "hide($(rand(random, kinds)))" : rand(random, kinds) for _ in 1:(rand(random) < 0.05 ? width + 1 : width)), " ") for _ in 1:rand(random, (width == 1 ? 2 : 1):3)]
    return "$(ROW_START)return describe($(rand(random, ("", "", "", "Any")))[$(join(rows, "; "))])"
end

const PLACE_BODIES = [
    "grid = make_grid(2, 3)\nevery = CartesianIndices(grid)\nreturn string(every, typeof(every), size(every), length(every), first(every), last(every), every[2], every[2, 3], every[end], collect(every), every == CartesianIndices((2, 3)))",
    "place = CartesianIndex(1, 2)\nother = CartesianIndex(2, 1)\nreturn string(place, typeof(place), place[1], place[2], place.I, Tuple(place), place + other, place - other, min(place, other), max(place, other), place < other, isless(other, place), place == CartesianIndex(1, 2), length(place), repr(place))",
    "return string(CartesianIndex(3), CartesianIndex(1, 2, 3), CartesianIndex((4, 5)), CartesianIndex(1) + CartesianIndex(2), CartesianIndex(1, 2, 3) - CartesianIndex(1, 1, 1), min(CartesianIndex(1, 5, 3), CartesianIndex(2, 1, 3)), CartesianIndex(1, 2, 3) < CartesianIndex(3, 2, 1))",
    "grid = make_grid(3, 4)\npart = CartesianIndex(2, 2):CartesianIndex(3, 4)\nreturn string(part, typeof(part), size(part), collect(part), view(grid, part), grid[part], sum(grid[part]), CartesianIndex(1, 1) in part, CartesianIndex(3, 3) in part, isempty(CartesianIndex(2, 2):CartesianIndex(1, 4)))",
    "grid = make_grid(2, 3)\nreturn string([place for place in CartesianIndices(grid)  if grid[place] > 12], [Tuple(place) for place in CartesianIndices(grid) if place[1] == 2], count(place -> grid[place] > 20, CartesianIndices(grid)), add_all(grid), add_all(view(grid, 1:2, 2:3)))",
    "grid = make_grid(2, 3)\nfor place in CartesianIndices(grid)\n grid[place] += place[1] * 100\nend\ngrid[CartesianIndex(1, 1)] = 7\nreturn string(grid, grid[[CartesianIndex(1, 1), CartesianIndex(2, 3)]], map(place -> grid[place] + 1, CartesianIndices(grid)))",
    "grid = make_grid(5, 6)\nreturn string(find_outside([grid[r, c] % 9 for r in 1:5, c in 1:6]), find_largest([r * c % 7 for r in 1:4, c in 1:5], 1))",
    "list = [5, 6, 7]\nreturn string(CartesianIndices(list), [list[place] for place in CartesianIndices(list)], list[CartesianIndex(2)], CartesianIndices((3,)), CartesianIndices((1:2, 3:4)), CartesianIndices((0, 2)), keys(make_grid(1, 2)))",
    "grid = make_grid(2, 3)\nreturn string(checkbounds(Bool, grid, 2, 3), checkbounds(Bool, grid, 3, 1), checkbounds(Bool, grid, 6), checkbounds(Bool, grid, 7), checkbounds(Bool, grid, CartesianIndex(0, 1)), checkbounds(Bool, grid, CartesianIndex(2, 3)))",
    "return string(make_grid(2, 3)[CartesianIndex(3, 1)])", "return string(CartesianIndices((2, 3))[7])", "return string(CartesianIndices((2, 3))[3, 1])", "checkbounds(make_grid(2, 3), CartesianIndex(0, 1))\nreturn \"no error\"",
    "checkbounds(make_grid(2, 3), 3, 1)\nreturn \"no error\"", "return string(sort([CartesianIndex(2, 1), CartesianIndex(1, 2), CartesianIndex(1, 1)]), Dict(CartesianIndex(1, 2) => 3)[CartesianIndex(1, 2)], CartesianIndex(1, 2) in Set([CartesianIndex(1, 2)]))",
    "place = hide(CartesianIndex(1, 2))\nreturn string(hide(make_grid(2, 3))[place], place + place, [hide(place)[1] for place in hide(CartesianIndices((2, 2)))  if true], typeof([place for place in hide(CartesianIndices((2, 2))) if place[1] == 1]))",
    "return string(map(x -> x + 1, make_grid(2, 2)), map(x -> string(x), make_grid(1, 2)), map(x -> x > 11 ? 0.5 : x, make_grid(1, 2)), first(make_grid(2, 2)), last(make_grid(2, 2)))"]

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

@testset "the rows of a matrix, a list from a rule with two loops, and the places of a matrix" begin
    random = MersenneTwister(20261231)
    @test compare_bodies(FORM_LIBRARY, FORM_FUNCTIONS, [RULE_BODIES; PLACE_BODIES; ROW_BODIES; [draw_rule_body(random) for _ in 1:40]; [draw_rows_body(random) for _ in 1:40]]) == []
end
