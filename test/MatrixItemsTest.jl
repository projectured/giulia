# An `enumerate`, a `zip` and a rule over a matrix. `collect` and `map` give an array with the rows and the columns of the matrix, as stock Julia does.

load_helpers("MatrixPrograms")

"The heights and the widths of the matrices: no row, no column, one of them, and more."
const ITEM_SHAPES = ["0, 0", "0, 3", "3, 0", "1, 1", "1, 3", "3, 1", "2, 3"]

"Calls with one matrix `m`. Julia finds the type of the elements of a rule without an element from its code, and Giulia finds it from the values, so the last calls need an element."
const ITEM_CALLS = ["collect(enumerate(m))", "collect(zip(m, m))", "collect(zip(m, m, m))", "collect(enumerate(zip(m, m)))", "collect(zip(enumerate(m), m))"]
const ELEMENT_CALLS = ["collect((place, item + 1) for (place, item) in enumerate(m))", "collect(item + other for (item, other) in zip(m, m))", "collect(item for item in (x + 1 for x in m))",
                       "map(pair -> pair[1] + pair[2], enumerate(m))", "map(pair -> pair[1] / 2, zip(m, m))", "map(item -> item + 1, (x + 1 for x in m))", "map((item, other) -> item + other, m, m)",
                       "map((item, other, more) -> (item, other, more), m, m, m)", "collect(enumerate(x for x in m))"]

"Calls with more than one shape, calls whose items have no rows and columns, and functions that take the items one after the other."
const SHAPE_CALLS = split_calls("""
    collect(zip(make_matrix(2, 3), make_matrix(3, 2)))
    collect(zip(make_matrix(2, 3), make_matrix(2, 1)))
    collect(zip(make_matrix(2, 3), make_matrix(2, 3), make_matrix(1, 3)))
    map((item, other) -> item + other, make_matrix(2, 3), make_matrix(3, 2))
    map((item, other) -> item + other, hide(make_matrix(2, 3)), hide(make_matrix(2, 2)))
    collect(zip(make_matrix(2, 3), [1, 2, 3]))
    collect(zip([1, 2, 3], make_matrix(2, 3)))
    collect(zip(make_matrix(2, 3), make_matrix(2, 3), 1:2))
    map((item, other) -> item + other, make_matrix(2, 3), [1, 2])
    collect(enumerate(x for x in make_matrix(2, 3) if x > 2))
    collect(pair for pair in enumerate(make_matrix(2, 3)) if pair[1] > 2)
    collect(enumerate([1, 2]))
    collect(zip([1, 2], (3, 4)))
    unique(x > 2 for x in make_matrix(2, 3))
    unique(enumerate(make_matrix(2, 2)))
    length(Set(enumerate(make_matrix(2, 3))))
    typeof(Set(x + 1 for x in make_matrix(2, 3)))
    Dict(enumerate(make_matrix(2, 3)))[2]
    sum(item * place for (place, item) in enumerate(make_matrix(2, 3)))
    typeof(collect(enumerate(hide(make_matrix(2, 0)))))
""")

"The text of an array with its type and its size."
write_shape(call) = "return string(typeof($call), \" \", size($call), \" \", $call)"

@testset "the items over a matrix have its rows and its columns" begin
    calls = [replace(call, r"\bm\b" => "make_matrix($shape)") for shape in ITEM_SHAPES for call in (contains(shape, "0") ? ITEM_CALLS : [ITEM_CALLS; ELEMENT_CALLS])]
    append!(calls, [replace(call, r"\bm\b" => "hide(make_matrix(2, 3))") for call in [ITEM_CALLS; ELEMENT_CALLS]])
    @test compare_matrix_bodies([write_shape.(calls); write_body.(SHAPE_CALLS)]) == []
end

@testset "a list in brackets over the items of a matrix is a clear error" begin
    program = ask_about(MATRIX_LIBRARY * MATRIX_TYPES * "function run_brackets()\n return [place + item for (place, item) in enumerate(make_matrix(2, 3))]\nend\n")
    @test any(contains("a list from a rule with the elements of a matrix is a matrix in Julia"), string.(last.(find_errors(program))))
end
