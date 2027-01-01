# The rows of a matrix in brackets, `[a b; c d]`, with elements, lists and matrices as values. The parser counts the values of each row, and the library joins them (`library/matrix.gl`). Each result is compared
# with the one of stock Julia.

using Random: MersenneTwister
load_helpers("MatrixForms")

"The text of a matrix with one column."
const COLUMN = "[v v][:, 1:1]"
"The rows of a matrix in brackets. `v`, `w`, `m` and `b` are lists and a matrix."
const ROW_VALUES = [
    ["[1 2]", "[1 2; 3 4]", "[1 2.5; 3 4]", "[text \"b\"; \"c\" \"d\"]", "[1 -2; 3 - 1 4]", "[1 2\n 3 4\n 5 6]", "Any[1 2; 3 4]", "Float64[1 2; 3 4]", "[(1, 2) (3, 4)]", "[nothing 1; 2 nothing]", "[1 text; :b nothing]", "[true 2; 3 4.0]", "Int[1 2]"],
    ["[v v]", "[m v]", "[v m]", "[m m; m m]", "[v v; 1 2]", "[v w]", "[1:2 3:4]", "[m; 1 2]", "[m; m]", "[m; m; m]", "Float64[v v; 1 2]", "Int[v v]", "[Int[] Int[]]", "[[1] 2]", "[1 [2.5]; [3] 4]", "Vector{Int}[v v]", "[Any[1, 2] v]", "[v... 1]", "[v... w...]"],
    ["[hide(1) 2; 3 4]", "[hide(v) hide(w)]", "[hide(m); hide(v) hide(v)]", "Any[hide(v) v]", "Float64[hide(1) 2; hide(3) 4]", "[hide(text) 1]", "[hide(1) hide(2.5)]", "[hide(v)... 1]", "[v nothing; 1 2][3, 2]", "[[1] nothing]", "[hide(b) hide(b)]"],
    ["[b b]", "[b [true, false]]", "[[true, false] b]", "[b b; b b]", "[b b; true false]", "[true false; b b]", "[b v]", "[falses(2, 2); trues(1, 2)]"],
    ["[1 2; 3 4][2, 1]", "sum([1 2; 3 4])", "size([1 2 3])", "[1 2; 3 4] == [1 2; 3 4]", "[x + 1 for x in vcat(1, [2, 3])]", "[[1 2] [3 4]]", "[[1 2]; [3 4]]", "[[v; 3] [1; v]]", "[(m[1, 2]) m[2, 1]; v[1] -v[2]]"],
    ["[$COLUMN; v]", "[w; $COLUMN]", "[v; w; $COLUMN]", "[$COLUMN; w; $COLUMN]", "[v; $COLUMN; w]", "Any[m; m]", "Float64[m; m; m]", "Any[v; $COLUMN]", "Float64[v; v; $COLUMN]", "[hide(m); m]", "[m; hide(m); m]", "Any[m; hide(m)]", "[[b b]; [b b]]", "Bool[[b b]; [true false]]"]]
"Rows that give an error, or an element that the type before the `[` does not take."
const ROW_FAULTS = ["[1 2; 3]", "[1; 2 3]", "[1 2; 3 4 5; 6]", "[1 2 3; 4 5; 6]", "[text \"b\"; \"c\"]", "[1 text; 2]", "Any[1 2; 3]", "Int[1.5 2; 3 4]", "Int[hide(text) 2; 3 4]", "[v [1, 2, 3]]", "[v v; 1]", "[m; v]", "[v; m]", "[v; v; m]", "Any[m; v]", "[m; hide(v)]", "[v 1]", "[hide(v) 1]", "[hide(1) 2; 3]",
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

@testset "the rows of a matrix" begin
    random = MersenneTwister(20261231)
    @test compare_form_bodies([ROW_BODIES; [draw_rows_body(random) for _ in 1:40]]) == []
end
