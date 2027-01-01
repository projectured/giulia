# The places `CartesianIndices(matrix)` and one place `CartesianIndex(row, column)` (`library/cartesian.gl`). Each result is compared with the one of stock Julia.

load_helpers("MatrixForms")

const PLACE_FUNCTIONS = """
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
            return maximum(view(matrix, max(first(every), index - edge):min(last(every), index + edge)))
        end
    end
    """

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
    "grid = hide(make_grid(2, 3))\npart = grid[hide([CartesianIndex(1, 2), CartesianIndex(2, 1)])]\nempty = grid[hide(CartesianIndex{2}[])]\nreturn string(part, typeof(part), empty, typeof(empty))",
    "return string(map(x -> x + 1, make_grid(2, 2)), map(x -> string(x), make_grid(1, 2)), map(x -> x > 11 ? 0.5 : x, make_grid(1, 2)), first(make_grid(2, 2)), last(make_grid(2, 2)))",
    # An element of an array, or a default value.
    "grid = make_grid(2, 3)\nlist = [5, 6]\nreturn string(get(list, 2, 9), get(list, 3, 9), get(list, 0, nothing), get(grid, 6, 9), get(grid, 7, 9), get(2:4, 3, 9), get(2:4, 4, 9), get(list, 0x02, 9), get(Int[], 1, \"none\"))",
    "return string([get(hide(items), hide(place), 9) for items in Any[[5, 6], make_grid(2, 1), 2:4, [\"a\"]] for place in Any[0, 1, 0x02, 3, 5]])",
    "return string([get(make, hide(items), place) for make in Any[() -> \"made\", Vector{Int}, hide(() -> 7)] for items in Any[[5, 6], make_grid(2, 1), 2:4] for place in Any[0, 2, 5]])"]

@testset "the places of a matrix" begin
    @test compare_form_bodies(PLACE_BODIES, PLACE_FUNCTIONS) == []
end
