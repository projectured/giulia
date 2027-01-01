# The functions of the library for arrays with two dimensions, and the type `Array{T,N}` of the compiler. Each call gives in Giulia what it gives in stock Julia, in the run process and as an executable compiles it.
# `MatrixPlaceTest.jl` has the reads and the writes of many places, because one file with all these programs needs more instructions than a test file can have.

load_helpers("LanguageRun", "LanguageText", "LibraryCalls", "MatrixPrograms")

"Calls with a matrix, with one element and with a type of an array."
const MATRIX_CALLS = split_calls("""
    map((x, y) -> string(x, y), make_matrix(2, 2), [1, 2, 3])
    map((x, y) -> string(x, y), [1, 2, 3], hide(make_matrix(2, 2)))
    map((x, y) -> string(x, y), make_matrix(1, 2), 5)
    map((x, y, z) -> string(x, y, z), make_matrix(2, 2), (1, 2, 3), make_matrix(2, 1))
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
    Matrix{Int}(undef, 0, typemax(Int))
    Matrix{Int}(undef, typemax(Int), 0)
    reduce(max, zeros(0, 3))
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
    # A matrix with one `Bool` or one `Char`: `+` makes an `Int`, and `*` makes a `String`.
    "one = fill(true, 1, 1)\nreturn string(mapreduce(x -> x, +, one), typeof(reduce(+, one)), typeof(foldl(+, one)), typeof(reduce(*, one)), typeof(sum(one)))",
    # A sum of floats has the bits of a sum of the list of the elements. Stock Julia does not give the same bits in each process for so many floats.
    "matrix = zeros(50, 41)\nfor place in 1:length(matrix)\n    matrix[place] = place / 3\nend\nreturn string(sum(matrix) === sum([matrix[place] for place in 1:length(matrix)]), \" \", sum(matrix; init = 0.1), \" \", sum(zeros(0, 2); init = 2))",
    # The joins of a matrix without elements have a result for the type of the elements.
    "whole, floats, part = zeros(Int, 0, 3), hide(zeros(3, 0)), view(ones(Int, 2, 2), 1:0, 1:2)\nreturn string(sum(whole), \" \", sum(floats), \" \", sum(zeros(Bool, 0, 2)), \" \", sum(abs, floats), \" \", sum(part), \" \", sum(whole; init = 1.5), \" \", size(Matrix{Int}(undef, 0, typemax(Int) - 1)))",
    "whole, floats = zeros(Int, 0, 3), zeros(3, 0)\nreturn string(reduce(+, whole), \" \", reduce(*, floats), \" \", foldl(+, whole), \" \", mapreduce(abs, +, whole), \" \", mapreduce(abs, max, floats), \" \", maximum(abs, whole), \" \", maximum(abs2, make_matrix(2, 3); init = 0), \" \", maximum(abs, Int[]))",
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
    # The four methods that a table of a package has.
    "rows = Rows([[1.0, 2.0], [3.0, 4.0]])\nreturn string(Matrix(rows), Matrix{Int}(rows), Array(rows), Array{Int}(rows), Array{Any,2}(rows))",
    "rows = hide(Rows([[1.0, 2.0], [3.0, 4.0]]))\nreturn string(Matrix(rows), Matrix{Int}(rows), Array(rows), Array{Int}(rows), Array{Any,2}(rows))",
    # The code of the editor for the vectors of texts.
    "columns = Vector{Float32}[]\nmatrix = isempty(columns) ? Matrix{Float32}(undef, 0, 0) : reduce(hcat, columns)\nreturn string(size(matrix), matrix)",
    "columns = [Float32[1, 2], Float32[3, 4], Float32[5, 6]]\nmatrix = isempty(columns) ? Matrix{Float32}(undef, 0, 0) : reduce(hcat, columns)\nreturn string(size(matrix), matrix, matrix[:, 2])",
    "matrix = make_matrix(2, 3)\npart = view(matrix, 1:2, [3, 1])\npart[2, 1] = 9\npart[1, :] = [7, 8]\nreturn string(matrix, part, size(part), part[4])", "return string(view(make_matrix(2, 3), 1:2, 2:3)[3, 1])",
    "matrix = make_matrix(2, 3)\nview(matrix, :, 2)[1] = 9\nview(matrix, 1, :)[3] = 8\nreturn string(matrix)",
    # `map` over two or three matrices keeps their shape.
    "return string(map((x, y) -> string(x, y), make_matrix(2, 2), make_matrix(2, 2)))", "return string(map((x, y) -> string(x, y), hide(make_matrix(2, 2)), make_matrix(2, 3)))",
    "return string(map((x, y, z) -> string(x, y, z), make_matrix(2, 2), make_matrix(2, 2), hide(make_matrix(2, 2))))",
]

"Calls with a matrix type of the program, which has only a `size` and a `getindex`."
const OWN_MATRIX_CALLS = ["Table(2, 3)[2, 3]", "Table(2, 3)[4]", "Table(2, 3)[:, 2]", "Table(2, 3)[1, :]", "Table(2, 3)[:, 2:3]", "Table(2, 3)[:]", "Table(2, 3) == Table(2, 3)", "Table(2, 3) == Table(3, 2)", "length(Table(2, 3))", "copy(Table(2, 3))", "collect(Table(2, 3))",
    "collect(item for item in Table(2, 2))", "collect(item + 1 for item in Table(2, 2))", "sum(Table(2, 3)[:, 1])", "Table(2, 3)[3, 1:2]", "hash(Table(1, 2)) == hash(collect(Table(1, 2)))", "axes(Table(2, 3), 2)", "view(Table(2, 3), :, 2)", "Table(2, 3)[end, end]", "hide(Table(2, 3))[1, 2]", "hide(Table(2, 3))[:, 2]", "3 in Table(2, 3)", "isempty(Table(0, 3))"]

@testset "the functions for matrices give what those of stock Julia give" begin
    @test compare_matrix_bodies([map(write_body, [MATRIX_CALLS; OWN_MATRIX_CALLS]); MATRIX_STEPS]) == []
end

@testset "`map` over two characters ends the run" begin
    # Julia gives an array without a dimension, and the library does not have it yet. No `catch` takes the end.
    bodies = ["return string(map((x, y) -> string(x, y), $pair))" for pair in ["'a', 'b'", "1, hide('a')"]]
    results = run_calls(compile_program(string(MATRIX_LIBRARY, "\n", MATRIX_TYPES, write_runs(bodies))), ["run_$index" => "" for index in eachindex(bodies)])
    reason = "`map` over two collections with one shape, such as two characters, is not in the library yet; write a loop that fills a new array"
    @test [(result.outcome, result.text) for result in results] == fill((Giulia.stopped, reason), length(bodies))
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
