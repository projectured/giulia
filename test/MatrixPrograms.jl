# The library groups, the types and the comparison of the programs with matrices, for `MatrixLibraryTest.jl`, `MatrixPlaceTest.jl` and `MatrixComparison.jl`.

load_helpers("LibraryCalls")

const MATRIX_LIBRARY = string(CALL_LIBRARY, "\n", read_groups("fold.gl", "flags.gl", "iterator.gl", "generator.gl", "matrix.gl"))

const MATRIX_TYPES = """
    struct Point
        x::Int
    end
    hide(value) = Any[value, nothing][1]
    function make_matrix(height::Int, width::Int)::Matrix{Int}
        matrix = Matrix{Int}(undef, height, width)
        for place in 1:height * width
            matrix[place] = place
        end
        return matrix
    end
    function count_type(value)::Int
        return value isa Matrix{Int} ? 1 : value isa Matrix ? 2 : value isa Array ? 3 : value isa AbstractMatrix ? 4 : value isa AbstractArray ? 5 : 6
    end
    take_array(items::Array{T,N}) where {T, N} = string(T, " ", N)
    take_array(other) = "other"
    take_matrix(items::Matrix{T}) where {T} = string(T)
    take_matrix(other) = "other"
    take_abstract(items::AbstractArray{T,2}) where {T} = string(T)
    take_abstract(other) = "other"
    struct Holder{T}
        matrix::Matrix{T}
    end
    take_colon(all::Colon) = "all"
    take_colon(other) = "other"
    take_only_colon(all::Colon) = "all"
    struct Grid
        items::Vector{Int}
    end
    function Base.Array{T,2}(grid::Grid) where {T}
        matrix = Matrix{T}(undef, length(grid.items), 1)
        for place in 1:length(grid.items)
            matrix[place] = grid.items[place]
        end
        return matrix
    end
    Base.Array{Bool,2}(grid::Grid) = fill(true, 1, length(grid.items))
    Base.Array(grid::Grid) = grid.items
    struct Rows
        columns::Vector{Vector{Float64}}
    end
    Base.Matrix(rows::Rows) = Matrix{Float64}(rows)
    function Base.Matrix{T}(rows::Rows) where {T}
        matrix = Matrix{T}(undef, length(rows.columns[1]), length(rows.columns))
        for place in 1:length(rows.columns)
            matrix[:, place] = rows.columns[place]
        end
        return matrix
    end
    Base.Array(rows::Rows) = Matrix(rows)
    Base.Array{T}(rows::Rows) where {T} = Matrix{T}(rows)
    struct Table <: AbstractMatrix{Int}
        height::Int
        width::Int
    end
    size(table::Table) = (table.height, table.width)
    function Base.getindex(table::Table, row::Int, column::Int)::Int
        if row < 1 || row > table.height || column < 1 || column > table.width
            throw(BoundsError(table, (row, column)))
        end
        return 10 * row + column
    end
    """

"The lines of a text with calls."
split_calls(text) = filter(!isempty, split(text, '\n'))

"""
A result without the parts that Giulia does not write: the size of an array of the library or of the program in the text of a BoundsError, the form of Julia for the name of a view in it, the modules of `OneTo` and `CodeUnits`, and the lines after the first line of a MethodError.
"""
function forget_known_parts(text)
    text = replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1")
    # Julia writes these names with their module, because it does not export them.
    text = replace(text, "Base.OneTo{" => "OneTo{", "Base.CodeUnits{" => "CodeUnits{")
    text = replace(text, r"-element (view\([^;]*?\) with eltype \w+|SubArray\{[^;]*?\}) at index" => "-element view at index")
    return replace(text, r"attempt to access (\d+×\d+ )?(Table|BitMatrix|CartesianIndices\{.*\}|SubMatrix\{.*\}|view\(.*\) with eltype \w+) at index" => "attempt to access an array at index")
end

"""
The bodies with another result in Giulia than in stock Julia. Each one runs in the run process. A body with a value of an open type also runs as an executable compiles it, because its calls have other code there. Each
program compiles the library again, so all bodies of one way stand in one program, when they do not need more memory than a test file has. `size` is how many bodies a program has at most, and `open_size` is the same
for the executable.
"""
function compare_matrix_bodies(bodies; library = MATRIX_LIBRARY, text = MATRIX_TYPES, size = length(bodies), open_size = length(bodies))
    differences = []
    # A program of Julia names `size`, `similar` and `zero` with their module to give them a method.
    compare_part(part, is_direct) = compare_compiled_bodies(library, text, part, is_direct, "import Base: size, similar, zero\n", forget_known_parts)
    open_bodies = filter(contains(r"\bhide\(|\bAny\b"), bodies)
    parts = [[(part, false) for part in Iterators.partition(bodies, size)]; [(part, true) for part in Iterators.partition(open_bodies, open_size)]]
    for (part, is_direct) in parts
        append!(differences, compare_part(part, is_direct))
        GC.gc()
    end
    return differences
end
