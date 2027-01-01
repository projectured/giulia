# The matrices of the library, `library/matrix.gl`, with random sizes, indices and items: Giulia with the library and stock Julia give the same texts, and exceptions with the same texts.

load_helpers("MatrixPrograms")

# A call has a line of numbers for each case, with a `\1` between them: the kind of the items, the height, the width, whether the types are open, the operation, two indices with five
# numbers each, and the kind, the height and the width of the matrix that a write takes. The result has a `\2` between the results of the lines.
const MATRIX_PROGRAM = """
    # The use of an index: a place, two kinds of a range, each place, or a list of places.
    function use_index(use::F, parts::Vector{Int}, place::Int)::String where {F}
        form = parts[place]
        if form == 1
            return use(parts[place + 1])
        elseif form == 2
            return use(parts[place + 1]:parts[place + 2])
        elseif form == 3
            return use(parts[place + 1]:parts[place + 3]:parts[place + 2])
        elseif form == 4
            return use(:)
        end
        places = Int[]
        for index in 1:parts[place + 4]
            push!(places, parts[place + index])
        end
        return use(places)
    end

    function fill_matrix(matrix::M, make::F)::M where {M, F}
        for place in 1:length(matrix)
            matrix[place] = make(place)
        end
        return matrix
    end

    function make_any(place::Int)::Any
        if rem(place, 3) == 0
            return nothing
        elseif rem(place, 3) == 1
            return place
        end
        return string("item ", place)
    end

    # Calls `use` with a matrix of a kind.
    function use_matrix(use::F, kind::Int, height::Int, width::Int)::String where {F}
        if kind == 1
            return use(fill_matrix(Matrix{Int}(undef, height, width), place -> place))
        elseif kind == 2
            return use(fill_matrix(Matrix{Float64}(undef, height, width), place -> place / 2))
        elseif kind == 3
            return use(fill_matrix(falses(height, width), place -> rem(place, 3) == 1))
        elseif kind == 4
            return use(fill_matrix(Matrix{String}(undef, height, width), place -> string("t", place)))
        end
        return use(fill_matrix(Matrix{Any}(undef, height, width), make_any))
    end

    read_two(matrix::M, rows::I, columns::J) where {M, I, J} = string(matrix[rows, columns])
    read_one(matrix::M, places::P) where {M, P} = string(matrix[places])
    view_two(matrix::M, rows::I, columns::J) where {M, I, J} = string(view(matrix, rows, columns))
    view_one(matrix::M, places::P) where {M, P} = string(view(matrix, places))

    function write_two(matrix::M, items::S, rows::I, columns::J)::String where {M, S, I, J}
        matrix[rows, columns] = items
        return string(matrix)
    end

    function write_one(matrix::M, items::S, places::P)::String where {M, S, P}
        matrix[places] = items
        return string(matrix)
    end

    function read_two_open(matrix, rows, columns)::String
        return string(matrix[rows, columns])
    end

    function read_one_open(matrix, places)::String
        return string(matrix[places])
    end

    function write_two_open(matrix, items, rows, columns)::String
        matrix[rows, columns] = items
        return string(matrix)
    end

    function describe_whole(matrix::M)::String where {M}
        total = 0
        for item in matrix
            total = total + length(string(item))
        end
        other = copy(matrix)
        text = string(size(matrix), length(matrix), isempty(matrix), axes(matrix), eachindex(matrix), total, matrix == other, isequal(matrix, other), hash(matrix) == hash(other), matrix === other)
        return string(text, summary(matrix), typeof(matrix[:, :]), typeof(matrix[:]), repr(matrix), collect(matrix))
    end

    # What a write takes: all items of a matrix as a list, the matrix itself, or one item.
    function write_items(write::F, matrix::M, form::Int)::String where {F, M}
        if form == 1
            return write(matrix[:])
        elseif form == 2
            return write(matrix)
        end
        return write(matrix[1])
    end

    function run_case(matrix::M, parts::Vector{Int})::String where {M}
        is_open = parts[4] == 1
        operation = parts[5]
        if operation == 1 && is_open
            return use_index(rows -> use_index(columns -> read_two_open(matrix, rows, columns), parts, 11), parts, 6)
        elseif operation == 1
            return use_index(rows -> use_index(columns -> read_two(matrix, rows, columns), parts, 11), parts, 6)
        elseif operation == 2 && is_open
            return use_index(places -> read_one_open(matrix, places), parts, 6)
        elseif operation == 2
            return use_index(places -> read_one(matrix, places), parts, 6)
        elseif operation == 3
            return use_matrix(source -> write_items(items -> write_places(matrix, items, parts), source, parts[19]), parts[16], parts[17], parts[18])
        elseif operation == 4
            return use_matrix(source -> write_items(items -> use_index(places -> write_one(matrix, items, places), parts, 6), source, parts[19]), parts[16], parts[17], parts[18])
        elseif operation == 5
            return use_index(rows -> view_two(matrix, rows, parts[12]), parts, 6)
        elseif operation == 6
            return use_index(columns -> view_two(matrix, parts[7], columns), parts, 11)
        elseif operation == 7
            return use_index(places -> view_one(matrix, places), parts, 6)
        end
        return describe_whole(matrix)
    end

    function write_places(matrix::M, items::S, parts::Vector{Int})::String where {M, S}
        if parts[4] == 1
            return use_index(rows -> use_index(columns -> write_two_open(matrix, items, rows, columns), parts, 11), parts, 6)
        end
        return use_index(rows -> use_index(columns -> write_two(matrix, items, rows, columns), parts, 11), parts, 6)
    end

    function run_matrix_line(line::String)::String
        parts = [parse(Int, String(part)) for part in split(line, '\\x01')]
        try
            return use_matrix(matrix -> run_case(matrix, parts), parts[1], parts[2], parts[3])
        catch exception
            if exception isa InexactError
                return "InexactError"
            end
            return sprint(showerror, exception)
        end
    end

    function run_matrices(text::String)::String
        return join([run_matrix_line(String(line)) for line in split(text, '\\x02')], '\\x02')
    end
    """

# An executable runs the calls: a matrix can have a type that no text names, and an instance makes no such type.
const get_matrix_program = OncePerProcess{CompiledProgram}(() -> compile_program(MATRIX_LIBRARY * "\n" * MATRIX_PROGRAM; is_direct = true))
const get_matrix_module = OncePerProcess{Module}(() -> define_in_julia(MATRIX_PROGRAM))

"The five numbers of an index for a count of places: its form, and the numbers for it. Most places are there."
function draw_index(random, count; forms = 1:5)
    form = rand(random, forms)
    draw_place() = rand(random) < 0.93 && count > 0 ? rand(random, 1:count) : rand(random, -1:count+2)
    form in (2, 3) || return [form, draw_place(), draw_place(), draw_place(), rand(random, 0:3)]
    first, last = minmax(draw_place(), draw_place())
    rand(random) < 0.1 && (last = first - 1)
    form == 2 && return [form, first, last, 1, 0]
    step = rand(random, (1, 1, 2, -1))
    return step < 0 ? [form, last, first, step, 0] : [form, first, last, step, 0]
end

"A line for one case. A write takes a kind of items that the matrix can hold, and the right count of them in most cases."
function draw_matrix_line(random)
    kind, height, width = rand(random, 1:5), rand(random, 0:4), rand(random, 0:4)
    operation = rand(random, (1, 1, 1, 2, 2, 3, 3, 3, 3, 4, 4, 5, 6, 7, 8))
    is_open = rand(random, 0:1)
    one = operation in (2, 4, 7) ? draw_index(random, height * width; forms = operation == 7 ? (2:5) : (1:5)) : draw_index(random, height; forms = operation == 5 ? (2:5) : (1:5))
    # A write to one place takes one item, and the comparison has none of a list there.
    other = draw_index(random, width; forms = operation == 6 ? (2:5) : operation == 5 ? (1:1) : (1:5))
    operation == 6 && (one[1] = 1)
    count_places(index, count) = index[1] == 1 ? 1 : index[1] == 2 ? index[3] - index[2] + 1 : index[1] == 3 ? length(index[2]:index[4]:index[3]) : index[1] == 4 ? count : index[5]
    source = kind == 4 ? 4 : kind == 5 ? rand(random, 1:5) : rand(random, 1:3)
    is_one_place = one[1] == 1 && (operation == 4 || other[1] == 1)
    source_height, source_width = operation == 4 ? (count_places(one, height * width), 1) : (count_places(one, height), count_places(other, width))
    rand(random) < 0.1 && ((source_height, source_width) = (source_width, source_height))
    rand(random) < 0.1 && (source_width = rand(random, 0:4))
    form = is_one_place ? 3 : rand(random) < 0.1 ? 3 : rand(random, 1:2)
    form == 3 && ((source_height, source_width) = (1, 1))
    return [kind, height, width, is_open, operation, one..., other..., source, source_height, source_width, form]
end

"Run `count` random cases in Giulia and in stock Julia. Return the number of the cases and of those with another text."
function compare_random_matrices(random, count)
    lines = [draw_matrix_line(random) for _ in 1:count]
    text = join((join(line, '\x01') for line in lines), '\x02')
    answer = only(run_calls(get_matrix_program(), ["run_matrices" => text]))
    answer.outcome == Giulia.passed || error("the call of run_matrices ends with $(answer.text)")
    matrix_module = get_matrix_module()
    # The `BoundsError` of a `BitMatrix` has no size in the language ([library.md](../documentation/package/library/library.md#the-matrices)).
    hide_size(line) = replace(line, r"attempt to access \d+×\d+ BitMatrix" => "attempt to access BitMatrix")
    expected = hide_size.(split(Base.invokelatest(() -> matrix_module.run_matrices(text)), '\x02'))
    given = split(answer.text, '\x02')
    length(expected) == length(given) == count || error("a line of run_matrices has no result")
    differences = findall(expected .!= given)
    for place in first(differences, 5)
        println("the case $(lines[place]) gives $(repr(given[place])) in Giulia, and $(repr(expected[place])) in Julia")
    end
    return (; calls = count, different = length(differences))
end
