# The functions of the library for arrays with two dimensions, and the type `Array{T,N}` of the compiler. Each call gives in Giulia what it gives in stock Julia, in the run process and as an executable compiles it.

using Random: Xoshiro

load_helpers("LanguageRun", "LanguageText", "LibraryCalls", "MatrixComparison")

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

"Calls with a matrix, with one element and with a type of an array."
const MATRIX_CALLS = split_calls("""
    make_matrix(2, 3)
    hide(make_matrix(2, 3))
    make_matrix(2, 3)[2, 3]
    hide(make_matrix(2, 3))[2, 3]
    make_matrix(2, 3)[3, 1]
    hide(make_matrix(2, 3))[3, 1]
    make_matrix(2, 3)[0, 0]
    make_matrix(2, 3)[7]
    make_matrix(2, 3)[4]
    make_matrix(2, 3)[end]
    make_matrix(2, 3)[end, 1]
    make_matrix(2, 3)[end, end]
    size(make_matrix(2, 3))
    size(hide(make_matrix(2, 3)))
    size(make_matrix(2, 3), 1)
    size(make_matrix(2, 3), 2)
    size(make_matrix(2, 3), 5)
    size(make_matrix(2, 3), 0)
    length(make_matrix(2, 3))
    length(hide(make_matrix(2, 3)))
    ndims(make_matrix(2, 3))
    eltype(make_matrix(2, 3))
    axes(make_matrix(2, 3))
    axes(make_matrix(2, 3), 1)
    axes(make_matrix(2, 3), 3)
    axes([1, 2])
    isempty(make_matrix(2, 0))
    isempty(make_matrix(2, 1))
    make_matrix(0, 3)
    make_matrix(3, 0)
    make_matrix(0, 0)
    make_matrix(3, 1)
    make_matrix(1, 1)
    make_matrix(1, 3)
    typeof(make_matrix(1, 3))
    typeof(hide(make_matrix(1, 3)))
    typeof(zeros(1, 2))
    Matrix{Int}
    Array{Int,2}
    Array{Int,3}
    Array{Int,1}
    Array
    Array{Int}
    zeros(2, 2)
    zeros(Int, 2, 2)
    zeros(Float32, 1, 2)
    zeros((2, 1))
    zeros(-1, 2)
    ones(2, 2)
    ones(Int, 1, 2)
    fill("a", 1, 2)
    fill('a', 2, 2)
    fill(nothing, 1, 2)
    fill(:a, 1, 2)
    fill(1.5, (2, 2))
    fill([1, 2], 1, 2)
    fill(Point(1), 1, 2)
    fill(0x01, 1, 2)
    fill(true, 1, 2)
    fill((1, 'a'), 1, 2)
    fill(1 => 2, 1, 2)
    Matrix{Any}(undef, 2, 1)
    Matrix{String}(undef, 1, 2)
    Matrix{Int}(undef, (0, 2))
    Matrix{Int}(undef, -1, 2)
    Matrix{Int}(undef, 0, -1)
    Matrix{Int}(undef, 0, 2^62)
    Matrix{Int8}(undef, 2^32, 2^32)
    Matrix{Int8}(undef, 2^32, 2^31)
    zeros(2^32, 2^32)
    falses(-1, 2)
    trues(2, -3)
    size(ones(2, 2), 0)
    axes([1, 2], 2)
    axes(falses(2, 3), 2)
    isassigned(ones(2, 2), 3)
    isassigned(ones(2, 2), 5)
    isassigned(ones(2, 2), 0)
    isassigned(falses(2, 2), 4)
    isassigned(Matrix{String}(undef, 1, 2), 2)
    falses(2, 3)
    trues(1, 2)
    falses(0, 2)
    falses((1, 1))
    typeof(falses(2, 3))
    falses(2, 3) == zeros(Bool, 2, 3)
    make_matrix(2, 3) == make_matrix(2, 3)
    hide(make_matrix(2, 3)) == make_matrix(2, 3)
    hide(make_matrix(2, 3)) == hide(make_matrix(3, 2))
    make_matrix(2, 3) == make_matrix(3, 2)
    make_matrix(2, 1) == [1, 2]
    [1, 2] == make_matrix(2, 1)
    isequal(make_matrix(2, 3), make_matrix(2, 3))
    isequal(fill(NaN, 1, 1), fill(NaN, 1, 1))
    fill(NaN, 1, 1) == fill(NaN, 1, 1)
    fill(1.0, 1, 1) == fill(1, 1, 1)
    hash(make_matrix(2, 3)) == hash(make_matrix(2, 3))
    hash(make_matrix(2, 3)) == hash(make_matrix(3, 2))
    hash(make_matrix(2, 1)) == hash([1, 2])
    hash(fill(1.0, 1, 1)) == hash(fill(1, 1, 1))
    hash(falses(1, 2)) == hash(zeros(Int, 1, 2))
    hash(hide(make_matrix(2, 3))) == hash(make_matrix(2, 3))
    copy(make_matrix(2, 3))
    copy(hide(make_matrix(2, 3)))
    typeof(copy(hide(make_matrix(2, 3))))
    copy(falses(1, 2))
    3 in make_matrix(2, 3)
    9 in make_matrix(2, 3)
    collect(falses(1, 2))
    hcat([1, 2], [3, 4])
    hcat([1, 2])
    hcat([1, 2], [3])
    reduce(hcat, [[1, 2], [3, 4]])
    reduce(hcat, [[1.5], [2.0]])
    reduce(hcat, [[1, 2], [3]])
    reduce(hcat, Vector{Int}[])
    summary(make_matrix(2, 3))
    summary(falses(2, 3))
    collect(make_matrix(2, 3))
    collect(item + 0.5 for item in make_matrix(2, 3))
    collect(item > 2 for item in make_matrix(2, 2))
    collect(string(item) for item in make_matrix(1, 2))
    collect(item for item in make_matrix(0, 2))
    [item for item in make_matrix(2, 3) if item > 2]
    [fill(true, 1, 2)]
    Any[fill(true, 1, 2)]
    (fill(true, 1, 2), 1)
    [[make_matrix(1, 2)]]
    Matrix[make_matrix(1, 2)]
    Matrix{Vector{Bool}}(undef, 1, 1)
    Matrix{Matrix{Int}}(undef, 0, 1)
    fill(Bool[], 1, 1)
    fill([true], 1, 1)
    fill(make_matrix(1, 2), 1, 2)
    [zeros(0, 2)]
    [zeros(0, 2), zeros(1, 2)]
    repr(make_matrix(6, 6); context = IOContext(IOBuffer(), :limit => true))
    repr(make_matrix(6, 1); context = IOContext(IOBuffer(), :limit => true))
    repr(make_matrix(1, 6); context = IOContext(IOBuffer(), :limit => true))
    repr(make_matrix(5, 5); context = IOContext(IOBuffer(), :limit => true))
    repr(make_matrix(4, 4); context = IOContext(IOBuffer(), :limit => true))
    [make_matrix(1, 2), make_matrix(2, 1)]
    [make_matrix(1, 2), [1]]
    Any[make_matrix(1, 2), 1]
    (make_matrix(1, 2), 2)
    Dict(1 => make_matrix(1, 2))
    Dict(make_matrix(1, 2) => 1)[make_matrix(1, 2)]
    count_type(make_matrix(1, 2))
    count_type(zeros(1, 2))
    count_type([1])
    count_type(falses(1, 2))
    count_type(falses(2))
    count_type(1)
    count_type(hide(make_matrix(1, 2)))
    take_array(make_matrix(1, 2))
    take_array([1.5])
    take_array("a")
    take_matrix(make_matrix(1, 2))
    take_matrix([1])
    take_matrix(falses(1, 1))
    take_abstract(make_matrix(1, 2))
    take_abstract(falses(1, 1))
    take_abstract([1])
    make_matrix(1, 2) isa AbstractMatrix{Int}
    make_matrix(1, 2) isa AbstractMatrix{<:Real}
    make_matrix(1, 2) isa AbstractVector
    [1, 2] isa Array{Int,1}
    [1, 2] isa Array{Int,2}
    [1, 2] isa Array{Int}
    hide([1, 2]) isa Array{Int}
    hide([1, 2]) isa Array{Float64}
    hide([1, 2]) isa Array{<:Real}
    Vector{Int} <: Array
    Vector{Int} <: Array{Int}
    Matrix{Int} <: Array{Int}
    Matrix{Int} <: AbstractMatrix
    Matrix{Int} <: AbstractArray{Int}
    Array{Int} <: AbstractArray{Int}
    Array <: AbstractArray
    Array{Int,1} === Vector{Int}
    Holder(make_matrix(1, 2)).matrix[1, 2]
    Holder{Float64}(zeros(1, 2)).matrix
    convert(Matrix{Float64}, make_matrix(2, 2))
    convert(Matrix{Int}, zeros(1, 2))
    convert(Matrix{Int}, fill(1.5, 1, 1))
    convert(Matrix{Bool}, falses(1, 2))
    typeof(convert(Matrix{Bool}, falses(1, 2)))
    Matrix{Float64}(make_matrix(2, 2))
    Matrix{Bool}(falses(1, 2))
    Holder{Float64}(make_matrix(1, 2)).matrix
    undef
    typeof(undef)
    nameof(Matrix{Int})
    fieldcount(Matrix{Int})
    fieldcount(typeof(hide(make_matrix(1, 2))))
    hasfield(Matrix{Int}, :size)
    hasproperty(make_matrix(1, 2), :size)
    hasproperty(hide(make_matrix(1, 2)), :size)
    propertynames(make_matrix(1, 2))
    propertynames(hide(make_matrix(1, 2)))
    """)

"Bodies with more than one statement."
const MATRIX_STEPS = [
    "matrix = make_matrix(2, 3)\nmatrix[2, 1] = 9\nreturn string(matrix)",
    "matrix = make_matrix(2, 3)\nmatrix[2, 1] = 2.5\nreturn string(matrix)",
    "matrix = make_matrix(2, 3)\nmatrix[3, 1] = 9\nreturn string(matrix)",
    "matrix = zeros(2, 2)\nmatrix[2, 1] = 2\nmatrix[4] = 5\nreturn string(matrix)",
    "matrix = hide(zeros(2, 2))\nmatrix[2, 1] = 2\nmatrix[4] = 5\nreturn string(matrix)",
    "flags = falses(2, 2)\nflags[1, 2] = true\nflags[4] = 1\nreturn string(flags)",
    "matrix = make_matrix(2, 2)\nother = matrix\nother[1, 1] = 7\nreturn string(matrix, matrix === other, matrix === copy(matrix))",
    "total = 0\nfor item in make_matrix(2, 3)\n    total += item\nend\nreturn string(total)",
    "total = 0\nfor item in hide(make_matrix(2, 3))\n    total += item\nend\nreturn string(total)",
    "total = 0\nmatrix = make_matrix(2, 3)\nfor place in eachindex(matrix)\n    total += matrix[place] * place\nend\nreturn string(total)",
    "matrix = Matrix{Any}(undef, 2, 2)\nmatrix[1, 1] = \"a\"\nmatrix[2, 2] = make_matrix(1, 1)\nreturn string(matrix)",
    "matrix = Matrix{Any}(undef, 1, 2)\nreturn string(matrix[1, 1])",
    "matrix = make_matrix(2, 2)\nfill!(matrix, 4)\nreturn string(matrix)",
    "matrix = Matrix{Any}(undef, 1, 2)\nmatrix[1] = 1\nmatrix[2] = matrix\nreturn string(matrix)",
    "matrix = Matrix{Union{Int,Nothing}}(undef, 1, 2)\nmatrix[1] = 1\nmatrix[2] = nothing\nreturn string(matrix)",
    "total = 0\nfor item in falses(2, 3)\n    total += item ? 1 : 10\nend\nreturn string(total)",
    "matrix = fill(Int[], 1, 2)\npush!(matrix[1], 5)\nreturn string(matrix)",
    # The code of the editor for a document with rows and columns of cells.
    "items = [1, 2, 3]\nitems[[3, 1, 2]] = items\nreturn string(items)",
    "items = [1, 2, 3]\nitems[3:-1:1] = items\nreturn string(items)",
    "items = [3, 1, 2]\nitems[items] = [5, 6, 7]\nreturn string(items)",
    "items = [1, 2, 3, 4]\nitems[2:4] = view(items, 1:3)\nreturn string(items)",
    "items = [1, 2, 3]\nview(items, 3:-1:1)[:] = items\nreturn string(items)",
    "items = [1, 2, 3]\nitems[2:3] = [2.0, 5.0]\nreturn string(items)",
    "flags = trues(3)\nflags[1] = false\nflags[3:-1:1] = flags\nreturn string(flags)",
    "matrix = make_matrix(2, 2)\nmatrix[2:-1:1, :] = matrix\nreturn string(matrix)",
    "matrix = make_matrix(2, 2)\nmatrix[4:-1:1] = matrix\nreturn string(matrix)",
    "matrix = make_matrix(2, 2)\nmatrix[1, :] = view(matrix, :, 1)\nreturn string(matrix)",
    "matrix = fill(Point(1), 2, 2)\nr = 2\nrows = Matrix{Point}(undef, 3, 2)\nrows[1:r-1, :] = view(matrix, 1:r-1, :)\nrows[r, :] = [Point(5), Point(6)]\nrows[r+1:end, :] = view(matrix, r:2, :)\nreturn string(rows)",
    "matrix = fill(Point(1), 2, 2)\ncolumns = Matrix{Point}(undef, 2, 1)\ncolumns[:, 1:0] = view(matrix, :, 1:0)\ncolumns[:, 1:end] = view(matrix, :, 2:2)\nreturn string(columns)",
    # The code of the editor for small charts in the cells of a table.
    "present = Dict{Tuple{Tuple,Tuple},Matrix{Bool}}()\nflags = falses(2, 3)\nflags[1, 2] = true\npresent[((1,), (\"a\",))] = flags\nreturn string(present, findall(present[((1,), (\"a\",))][1, :]))",
    "rows = [collect(row) for row in [make_matrix(2, 3)[r, :] for r in axes(make_matrix(2, 3), 1)]]\nreturn string(rows)",
    # The methods of `Array` that a program has for its own struct.
    "return string(Matrix{Int}(Grid([1, 2])), Array{Float64,2}(Grid([1, 2])), Matrix{Bool}(Grid([1, 2])), Array(Grid([1, 2])))",
    "return string(Matrix{Float64}(hide(Grid([1, 2]))), Matrix{Bool}(hide(Grid([1, 2]))), Array(hide(Grid([1, 2]))))",
    # The code of the editor for the vectors of texts.
    "columns = Vector{Float32}[]\nmatrix = isempty(columns) ? Matrix{Float32}(undef, 0, 0) : reduce(hcat, columns)\nreturn string(size(matrix), matrix)",
    "columns = [Float32[1, 2], Float32[3, 4], Float32[5, 6]]\nmatrix = isempty(columns) ? Matrix{Float32}(undef, 0, 0) : reduce(hcat, columns)\nreturn string(size(matrix), matrix, matrix[:, 2])",
    "matrix = make_matrix(2, 3)\npart = view(matrix, 1:2, [3, 1])\npart[2, 1] = 9\npart[1, :] = [7, 8]\nreturn string(matrix, part, size(part), part[4])", "return string(view(make_matrix(2, 3), 1:2, 2:3)[3, 1])",
    "matrix = make_matrix(2, 3)\nview(matrix, :, 2)[1] = 9\nview(matrix, 1, :)[3] = 8\nreturn string(matrix)",
]

"Calls with `:`, with a range and with a list of places as an index. `matrix` is `make_matrix(2, 3)`."
const PLACE_READS = split_calls("""
    matrix[:, 1]
    matrix[1, :]
    matrix[:, :]
    matrix[1:2, 2]
    matrix[2, 2:3]
    matrix[1:2, 2:3]
    matrix[[2, 1], :]
    matrix[[2, 1], [3, 1]]
    matrix[:]
    matrix[2:4]
    matrix[[6, 1]]
    matrix[2:2]
    matrix[:, 4]
    matrix[3, :]
    matrix[3:4, 1]
    matrix[0:1, 1]
    matrix[1, 2:5]
    matrix[[1, 9], 1]
    matrix[5:8]
    matrix[[0]]
    matrix[:, 3:4]
    matrix[3, 4:5]
    matrix[3:4, 4:5]
    matrix[1:0, 1]
    matrix[1:0, :]
    matrix[:, 1:0]
    matrix[5:4, 9:8]
    matrix[1:0, 4]
    matrix[Int[], 1]
    matrix[1:2:3, 1]
    matrix[2:-1:1, 1]
    matrix[2:-1:1, :]
    matrix[:, end]
    matrix[end, :]
    matrix[:, end-1:end]
    matrix[axes(matrix, 1), 1]
    matrix[axes(make_matrix(3, 1), 1), 1]
    matrix[axes(make_matrix(9, 1), 1)]
    typeof(matrix[:, 1:1])
    typeof(matrix[:, 1])
    [matrix[row, :] for row in axes(matrix, 1)]
    sum(matrix[:, 2])
    view(matrix, :, 2)
    view(matrix, 1, :)
    view(matrix, 1:2, 1)[2]
    view(matrix, [2, 1], 1)
    view(matrix, 1, [3, 1])
    view(matrix, 2, 3:-1:1)
    view(matrix, 3, :)
    view(matrix, :, 4)
    view(matrix, 2:4)
    view(matrix, :)
    view(matrix, 1:0, 1)
    view(matrix, 1, 1:0)
    collect(view(matrix, :, 2))
    sum(view(matrix, :, 2))
    length(view(matrix, 1, :))
    view(matrix, :, 2) == [3, 4]
    hide(matrix)[:, 1]
    hide(matrix)[1, :]
    hide(matrix)[:, :]
    hide(matrix)[:]
    hide(matrix)[1:2, 1]
    hide(matrix)[3:4, 1]
    matrix[hide(1:2), 1]
    matrix[hide(:), 1]
    matrix[1, hide(:)]
    [1, 2, 3][:]
    [1, 2, 3][hide(:)]
    (1:3)[:]
    view([1, 2, 3], :)
    trues(2, 2)[:, 1]
    typeof(trues(2, 2)[:, 1])
    typeof(trues(2, 2)[1, :])
    typeof(trues(2, 2)[:, :])
    typeof(trues(2, 2)[1:3])
    trues(2, 2)[:, 3]
    view(trues(2, 2), :, 1)
    :
    typeof(:)
    [:, :]
    (:, 1)
    Any[:, 1]
    hide(:)
    typeof(hide(:))
    nameof(:)
    nameof(typeof(:))
    (:)(1, 3)
    (:)(1, 2, 5)
    : === hide(:)
    : isa Function
    hide(:) isa Colon
    hide(+) isa Colon
    Colon
    Colon === typeof(:)
    hash(:) == hash(hide(:))
    isequal(:, hide(:))
    : == hide(:)
    take_colon(:)
    take_colon(hide(:))
    take_colon(1)
    take_colon(hide(+))
    take_only_colon(hide(1))
    hide(:)(1, 3)
    hide(:)(1)
    matrix[5:2:9]
    matrix[-1:2:3]
    matrix[5:1:8]
    matrix[8:-1:5]
    matrix[2:2:6]
    [1, 2, 3][2:1:5]
    trues(2, 2)[3:1:6]
    hide(matrix)[hide(5:2:9)]
    """)

"Writes to many places. `list` is `[1, 2, 3]`, and `flags` is `falses(2, 2)`."
const PLACE_WRITES = split_calls("""
    matrix[:, 1] = [7, 8]
    matrix[1, :] = [7, 8, 9]
    matrix[1, :] = [7, 8]
    matrix[:, 1] = 5
    matrix[:, 5] = 5
    matrix[:, :] = make_matrix(3, 2)
    matrix[:, :] = make_matrix(2, 2)
    matrix[:, 1:2] = make_matrix(2, 2)
    matrix[:, 1:2] = make_matrix(1, 4)
    matrix[:, 1:2] = make_matrix(4, 1)
    matrix[1:1, 1:2] = make_matrix(2, 1)
    matrix[1:2, 1:1] = make_matrix(1, 2)
    matrix[:, 1:2] = [1, 2, 3, 4]
    matrix[:, 1:2] = [1, 2, 3]
    matrix[:] = 1:6
    matrix[:] = 1:5
    matrix[:] = matrix
    matrix[2:3] = [0, 0]
    matrix[2:3] = [1, 2, 3]
    matrix[2:3] = 5
    matrix[7:8] = [1, 2]
    matrix[[1, 1], 1] = [5, 6]
    matrix[:, 4] = [5, 6]
    matrix[:, 4] = [5]
    matrix[1:1, 1] = 5
    matrix[1:1, 1] = [5]
    matrix[1, 1] = [5]
    matrix[:, 1] = [1.5, 2]
    matrix[:, 1] = [1.0, 2]
    matrix[:, 1] = make_matrix(1, 2)
    matrix[:, 1] = make_matrix(1, 3)
    matrix[1:0, 1] = Int[]
    matrix[1:0, 1] = [1]
    matrix[1:2, 1:0] = Int[]
    matrix[1:2, 1:0] = [1]
    matrix[:, 1] = matrix[:, 2]
    matrix[1, :] = matrix[2, :]
    matrix[:, 2:3] = matrix[:, 1:2]
    matrix[2:-1:1, :] = matrix
    matrix[:, :] = matrix[:, 3:-1:1]
    matrix[1, :] = view(matrix, 1, 3:-1:1)
    matrix[:, 1] = (7, 8)
    matrix[:, 1] = "ab"
    matrix[:, 1] = nothing
    matrix[1, :] = [1.0, 2.0, 3.0]
    matrix[1, :] = Any[1, 2, 3]
    matrix[1, :] = Any["a", 1, 2]
    matrix[[1, 2], [1, 3]] = make_matrix(2, 2)
    matrix[-1, :] = [1]
    matrix[:, 1] = falses(2)
    matrix[1, 1:2] = hide([5, 6])
    matrix[hide(:), 1] = [5, 6]
    matrix[hide(1), 1] = 5
    hide(matrix)[:, 1] = [5, 6]
    hide(matrix)[1, :] = [5, 6]
    hide(matrix)[1, :] = 5
    list[:] = [4, 5, 6]
    list[:] = [4, 5]
    list[2:3] = [4, 5]
    list[2:3] = [4, 5, 6]
    list[2:3] = 5
    list[2:4] = [1, 2, 3]
    list[:] = 5
    list[[1, 3]] = [7, 8]
    list[1:2] = list[2:3]
    hide(list)[1:2] = [8, 9]
    flags[:, 1] = [true, true]
    flags[:, 1] = [1, 0]
    flags[1, :] = [true]
    flags[:, 1] = trues(2)
    flags[:, 1] = true
    flags[:] = [true, false, true, false]
    matrix[0:3] = [1, 2]
    matrix[0:3] = [1.0, 2.0]
    matrix[0:3] = matrix
    matrix[[0, 1]] = [1]
    matrix[[0, 1]] = [1, 2]
    matrix[0:2:2] = [1]
    list[3:4] = [1]
    list[3:4] = [1.0]
    list[[4]] = matrix
    list[2:3] = [1.0, 2.0]
    matrix[3, 1] = 1.5
    matrix[9] = 1.5
    flags[3, 1] = 2
    flags[0:3] = [true]
    flags[0:3] = [1.0]
    matrix[0:3, 1] = [1]
    hide(matrix)[0:3] = hide([1.0])
    hide(list)[hide(3:4)] = hide([1])
    """)

write_place_read(call) = string(occursin("matrix", call) ? "matrix = make_matrix(2, 3)\n" : "", write_body(replace(call, r"^:(?=$| )" => "(:)")))
write_place_write(statement) = "matrix = make_matrix(2, 3)\nlist = [1, 2, 3]\nflags = falses(2, 2)\n$statement\nreturn string(matrix, list, flags)"

"Calls with a matrix type of the program, which has only a `size` and a `getindex`."
const OWN_MATRIX_CALLS = ["Table(2, 3)[2, 3]", "Table(2, 3)[4]", "Table(2, 3)[:, 2]", "Table(2, 3)[1, :]", "Table(2, 3)[:, 2:3]", "Table(2, 3)[:]", "Table(2, 3) == Table(2, 3)", "Table(2, 3) == Table(3, 2)", "length(Table(2, 3))", "copy(Table(2, 3))", "collect(Table(2, 3))",
    "collect(item for item in Table(2, 2))", "collect(item + 1 for item in Table(2, 2))", "sum(Table(2, 3)[:, 1])", "Table(2, 3)[3, 1:2]", "hash(Table(1, 2)) == hash(collect(Table(1, 2)))", "axes(Table(2, 3), 2)", "view(Table(2, 3), :, 2)", "Table(2, 3)[end, end]", "hide(Table(2, 3))[1, 2]", "hide(Table(2, 3))[:, 2]", "3 in Table(2, 3)", "isempty(Table(0, 3))"]

"""
A result without the parts that Giulia does not write: the size of an array of the library or of the program in the text of a BoundsError, and the lines after the first line of a MethodError.
"""
function forget_known_parts(text)
    text = replace(text, r"(MethodError: [^\n]*)\n.*"s => s"\1")
    return replace(text, r"attempt to access (\d+×\d+ )?(Table|BitMatrix|SubMatrix\{.*\}|view\(.*\) with eltype \w+) at index" => "attempt to access an array at index")
end

@testset "the functions for matrices give what those of stock Julia give" begin
    bodies = [map(write_body, [MATRIX_CALLS; OWN_MATRIX_CALLS]); MATRIX_STEPS; map(write_place_read, PLACE_READS); map(write_place_write, PLACE_WRITES)]
    # A program of Julia names `size` with its module to give it a method. One program with all bodies needs more memory than a test file has, and each program compiles the library again.
    for part in Iterators.partition(bodies, 160)
        @test compare_bodies(MATRIX_LIBRARY, MATRIX_TYPES, collect(part); julia_head = "import Base: size\n", forget = forget_known_parts) == []
    end
end

@testset "random indices, writes and views give what those of stock Julia give" begin
    @test compare_random_matrices(Xoshiro(1), 2000).different == 0
end

@testset "the compiler knows the type of the result" begin
    calls = [("Matrix{Int}", "value[1, 2]", "Int"), ("Matrix{Int}", "value[3]", "Int"), ("Matrix{Int}", "value[:, 1]", "Vector{Int}"), ("Matrix{Int}", "value[1, 2:3]", "Vector{Int}"), ("Matrix{Int}", "value[:, 1:2]", "Matrix{Int}"), ("Matrix{Int}", "value[:]", "Vector{Int}"),
             ("Matrix{Int}", "size(value)", "Tuple{Int,Int}"), ("Matrix{Int}", "copy(value)", "Matrix{Int}"), ("Matrix{Int}", "view(value, :, 1)", "SubArray{Int,Matrix{Int},UnitRange{Int}}"), ("BitMatrix", "value[1, :]", "BitVector"), ("BitMatrix", "value[:, :]", "BitMatrix"),
             ("Int", "zeros(value, 2)", "Matrix{Float64}"), ("Int", "falses(value, 2)", "BitMatrix"), ("Char", "fill(value, 2, 3)", "Matrix{Char}"), ("Int", "Matrix{String}(undef, value, 2)", "Matrix{String}"), ("Vector{Vector{Int}}", "reduce(hcat, value)", "Matrix{Int}"), ("Vector{Int}", "value[:]", "Vector{Int}")]
    program = ask_about(string(MATRIX_LIBRARY, "\n", join("function f_$index(value::$type)\n return $call\nend\n" for (index, (type, call, _)) in enumerate(calls))))
    @test find_errors(program) == []
    @test [string(get_answer(program, Compiler.ASK_RESULT_TYPE, "f_$index($type)")) for (index, (type, _, _)) in enumerate(calls)] == last.(calls)
end

@testset "a caller copies the read and the write of one item" begin
    copied = ["getindex(Matrix, Int, Int) where {Float64}", "setindex!(Matrix{#1}, #1, Int, Int) where {Float64}", "getindex(Matrix, Int) where {Int}", "getindex(BitVector, Int)", "getindex(BitMatrix, Int, Int)", "getindex(Table, Int, Int)"]
    others = ["make_matrix(Int, Int)", "count_type(Any)"]
    list_copies(program) = filter(slot -> get_answer(program, Compiler.ASK_COPY, slot) != "", [copied; others])
    @test list_copies(ask_about(string(MATRIX_LIBRARY, "\n", MATRIX_TYPES))) == copied
    @test list_copies(ask_about(string(MATRIX_LIBRARY, "\n", MATRIX_TYPES); copy_limit = 20)) == []
end
