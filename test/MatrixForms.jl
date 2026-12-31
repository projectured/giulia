# The library and the functions of the programs with the forms of a matrix, for `MatrixFormTest` and `MatrixRowTest`.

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

"The bodies with another result in Giulia than in stock Julia, in programs of at most 35 bodies."
compare_form_bodies(bodies) = compare_matrix_bodies(bodies; library = FORM_LIBRARY, text = FORM_FUNCTIONS, size = 35, open_size = 35)
