# The reads and the writes of many places of a matrix, with `:`, ranges and lists of places as an index. Each one gives in Giulia what it gives in stock Julia. The last part reads in an instance.

load_helpers("LanguageRun", "LanguageText", "MatrixPrograms", "NewServerUse")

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
    Colon()
    Colon() === (:)
    hide(:) === Colon()
    hide(1) === Colon()
    typeof(Colon())
    Colon()(1, 3)
    [Colon(), 1]
    [1, 2, 3][Colon()]
    matrix[Colon(), 1]
    matrix[1, Colon()]
    matrix[Colon()]
    view(matrix, Colon(), 2)
    take_colon(Colon())
    take_only_colon(Colon())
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

@testset "the reads and the writes of many places give what those of stock Julia give" begin
    @test compare_matrix_bodies([map(write_place_read, PLACE_READS); map(write_place_write, PLACE_WRITES)]) == []
end

# The program of an instance can change, so a run there makes no type of its own. It has the types that the code before names, so each read runs in a new instance. Only the run knows the type
# of the matrix and of the range. `read_open` reads the elements one by one: a loop over a matrix with an open type and its print need types that no code names (fault 479).
const OPEN_READS = ["count_items(hide(1:3))" => "3", "count_items(hide(1:2:5))" => "3", "count_items(make_places(4))" => "4", "read_open(hide(1:2), hide(3))" => "5 6 ", "read_open(hide(2), hide(1:2:3))" => "2 6 ",
                    "read_open(hide(1:2), hide(2:3))" => "3 4 5 6 ", "read_open(hide(:), hide(1))" => "1 2 ", "read_open(hide([2, 1]), hide(:))" => "2 1 4 3 6 5 "]

@testset "a new instance reads a matrix and a range whose types only the run knows" begin
    program = string(MATRIX_LIBRARY, "\n", MATRIX_TYPES, """
        function count_items(items)::String
            count = 0
            for item in items
                count = count + 1
            end
            return string(count)
        end
        function read_open(rows, columns)::String
            matrix = hide(make_matrix(2, 3))
            part = matrix[rows, columns]
            text = ""
            for place in 1:length(part)
                text = string(text, part[place], " ")
            end
            return text
        end
        function make_places(count::Int)::Any
            return OneTo(count)
        end
        function main()
            return nothing
        end
        """)
    with_new_server(mktempdir()) do send
        @test first(send("set", "main"; input = program)) == 0
        for (index, (call, text)) in enumerate(OPEN_READS)
            @test first(send("start", "main", "work-$index")) == 0
            @test contains(last(send("evaluate", "work-$index", call)), "\"outcome\": \"passed\", \"value\": \"\\\"$text\\\"\"")
            @test first(send("stop", "work-$index")) == 0
        end
    end
end
