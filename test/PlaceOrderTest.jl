# When an assignment reads its place, before or after the new value. In each program, a closure gives another value to a variable, to a field or to an index while the assignment runs, and
# the result shows which object got the new value. Each program runs in Giulia and in stock Julia, and both give the same text.

load_helpers("CallComparison", "LanguageComparison", "LanguageRun", "LanguageText")

"The functions of the library that the programs call, such as `map`. Stock Julia has its own ones."
const PLACE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "array.gl", "function.gl", "order.gl", "output.gl", "text.gl", "number.gl", "character.gl", "range.gl",
                                                    "power.gl"]), "\n")

const PLACE_DEFINITIONS = """
    mutable struct Inner
        count::Int
    end
    mutable struct Own
        count::Int
    end
    Base.getproperty(own::Own, name::Symbol) = getfield(own, :count)
    Base.setproperty!(own::Own, name::Symbol, value::Int) = setfield!(own, :count, value)
    struct Shelf
        items::Vector{Int}
    end
    Base.getindex(shelf::Shelf, place::Int) = shelf.items[place]
    function Base.setindex!(shelf::Shelf, value::Int, place::Int)
        shelf.items[place] = value
        return shelf
    end
    Base.lastindex(shelf::Shelf) = length(shelf.items)
    struct Board
        items::Vector{Int}
    end
    Base.getindex(board::Board, row::Int, place::Int) = board.items[place]
    function Base.setindex!(board::Board, value::Int, row::Int, place::Int)
        board.items[place] = value
        return board
    end
    Base.lastindex(board::Board, place::Int) = length(board.items)
    struct Radius
        size::Int
    end
    Base.convert(::Type{Radius}, size::Int) = Radius(size)
    mutable struct Disc
        radius::Radius
    end
    mutable struct Outer
        inner::Inner
        items::Vector{Int}
    end
    """

"A program with one function `run_<place>` for each case: the first lines, what the closure changes, the assignment, and the values of the result. The closure gives 9."
make_place_program(cases) =
    PLACE_DEFINITIONS * join("""function run_$place(argument::String)
        a = Inner(1)
        b = Inner(2)
        c = [1, 2]
        d = [3, 4]
        $start
        change = () -> begin
            $changes
            return 9
        end
        $assignment
        return string($shown)
        end
        """ for (place, (start, changes, assignment, shown)) in enumerate(cases))

"The assignments that give another result than in stock Julia, for each kind of code."
function find_wrong_places(cases)
    calls = ["run_$place" => "abc" for place in eachindex(cases)]
    text = make_place_program(cases)
    return [(cases[place][3], is_direct, found) for is_direct in (false, true) for found in find_differences(compile_program("$PLACE_LIBRARY\n$text"; is_direct), text, calls)
            for place in parse(Int, match(r"run_(\d+)", string(found)).captures[1])]
end

const TWO_INNER = "a.count, \" \", b.count"
const TWO_LISTS = "c[1], \" \", c[2], \" \", d[1], \" \", d[2]"

const FIELD_CASES = [
    # A variable is read after the value.
    ("box = a", "box = b", "box.count = change()", TWO_INNER),
    ("box = a", "box = b", "box.count += change()", TWO_INNER),
    ("own = Own(1)\nfirst = own", "own = Own(2)", "own.total = change()", "getfield(first, :count), \" \", getfield(own, :count)"),
    ("own = Own(1)\nfirst = own", "own = Own(2)", "own.total += change()", "getfield(first, :count), \" \", getfield(own, :count)"),
    ("box = a", "box = b", "box.count, x = (change(), 1)", TWO_INNER),
    # An own method of `convert` changes the value into the type of the field.
    ("p = Disc(Radius(1))\nq = Disc(Radius(2))\ndisc = p", "disc = q", "disc.radius = change()", "p.radius.size, \" \", q.radius.size"),
    # Each other object is computed before the value.
    ("outer = Outer(a, [1, 2])", "outer.inner = b", "outer.inner.count = change()", TWO_INNER),
    ("outer = Outer(a, [1, 2])", "outer.inner = b", "outer.inner.count += change()", TWO_INNER),
    ("outer = Outer(a, [1, 2])", "outer = Outer(b, [3, 4])", "outer.inner.count = change()", TWO_INNER),
    ("outer = Outer(a, [1, 2])", "outer = Outer(b, [3, 4])", "outer.inner.count += change()", TWO_INNER)]

const INDEX_CASES = [
    # The list and the index are read after the value.
    ("items = c", "items = d", "items[1] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[1] += change()", TWO_LISTS),
    ("i = 1", "i = 2", "c[i] = change()", TWO_LISTS),
    ("i = 1", "i = 2", "c[i] += change()", TWO_LISTS),
    ("i = 1", "i = 2", "c[i + 0] = change()", TWO_LISTS),
    ("i = 1", "i = 2", "c[i + 0] += change()", TWO_LISTS),
    ("items = c\ni = 1", "items = d", "items[i + 0] = change()", TWO_LISTS),
    ("items = c\ni = 1", "items = d", "items[i + 0] += change()", TWO_LISTS),
    ("items = c", "items = d", "items[1], x = (change(), 1)", TWO_LISTS),
    ("items = c", "items = d", "items[change() - 8] = 8", TWO_LISTS),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[1] = change()", TWO_LISTS),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[1] += change()", TWO_LISTS),
    ("shelf = Shelf(c)", "shelf = Shelf(d)", "shelf[1] = change()", TWO_LISTS),
    ("shelf = Shelf(c)", "shelf = Shelf(d)", "shelf[1] += change()", TWO_LISTS),
    ("board = Board(c)", "board = Board(d)", "board[1, 2] = change()", TWO_LISTS),
    ("p = [Radius(1)]\nq = [Radius(2)]\nradii = p", "radii = q", "radii[1] = change()", "p[1].size, \" \", q[1].size"),
    # The index itself changes the list. An update computes its index first, and then it reads the list.
    ("items = c", "items = d", "items[change() - 8] += 8", TWO_LISTS),
    ("shelf = Shelf(c)", "shelf = Shelf(d)", "shelf[change() - 8] += 8", TWO_LISTS),
    ("board = Board(c)\ni = 1", "board = Board(d)\ni = 2", "board[change(), i] += 8", TWO_LISTS),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[change() - 8] += 8", TWO_LISTS)]

const END_CASES = [
    # With an `end` in the index, the list is read one time and before the value, also when it is a variable. The index is computed after the value.
    ("e = [5]\nitems = e", "items = c", "items[end] = change()", "e[1], \" \", $TWO_LISTS"),
    ("e = [5]\nitems = e", "items = c", "items[end] += change()", "e[1], \" \", $TWO_LISTS"),
    ("p = [Radius(1)]\nq = [Radius(2)]\nradii = p", "radii = q", "radii[end] = change()", "p[1].size, \" \", q[1].size"),
    ("items = c", "push!(items, 0)", "items[end] = change()", "c[1], \" \", c[2], \" \", c[3]"),
    ("items = c", "push!(items, 7)", "items[end] += change()", "c[1], \" \", c[2], \" \", c[3]"),
    ("i = 1", "i = 0", "c[end - i] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[end - 0] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[end - 0] += change()", TWO_LISTS),
    ("items = c", "items = d", "items[end] = change() + items[end]", TWO_LISTS),
    ("items = c", "items = d", "items[end], x = (change(), 1)", TWO_LISTS),
    ("items = c", "items = d", "items[items[end] - 2] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[c[end] - 1] += change()", TWO_LISTS),
    ("items = c", "items = d", "items[a.count + length(c[1:end]) - 2] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[map(x -> c[end] - 1, (1, 2))[1]] = change()", TWO_LISTS),
    ("items = c", "items = d", "items[(1, 2)[end]] = change()", TWO_LISTS),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[c[end]] = change()", TWO_LISTS),
    ("items = c", "items = [7]", "items[change() - 9 + end] = 8", "c[1], \" \", c[2], \" \", items[1]"),
    ("items = c", "items = [7]", "items[change() - 9 + end] += 8", "c[1], \" \", c[2], \" \", items[1]"),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[end] = change()", TWO_LISTS),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[end] += change()", TWO_LISTS),
    ("shelf = Shelf(c)", "shelf = Shelf(d)", "shelf[end] = change()", TWO_LISTS),
    ("shelf = Shelf(c)", "shelf = Shelf(d)", "shelf[end] += change()", TWO_LISTS),
    ("board = Board(c)", "board = Board(d)", "board[1, end] = change()", TWO_LISTS),
    ("board = Board(c)", "board = Board(d)", "board[1, end] += change()", TWO_LISTS)]

const READ_CASES = [
    # The index itself changes the variable. The `end` belongs to the list that the element comes from.
    ("items = c", "items = [7]", "n = items[change() - 9 + end]", "n"),
    ("items = c", "items = [7]", "n = items[end + change() - 9]", "n"),
    ("items = c", "items = [7]", "n = d[items[change() - 9 + end]]", "n"),
    ("items = Any[1, 2]", "items = Any[7]", "n = items[change() - 9 + end]", "n"),
    ("s = \"ab\"", "s = \"c\"", "n = s[change() - 9 + end]", "n"),
    ("pair = (1, 2)", "pair = (3, 4)", "n = pair[change() - 9 + end]", "n"),
    ("shelf = Shelf(c)", "shelf = Shelf([7])", "n = shelf[change() - 9 + end]", "n"),
    ("board = Board(c)", "board = Board([7])", "n = board[change(), end]", "n"),
    ("outer = Outer(a, c)", "outer.items = [7]", "n = outer.items[change() - 9 + end]", "n"),
    ("item = Any[c][1]", "item = [7]", "n = item[change() - 9 + end]", "n"),
    ("item = Any[Shelf(c)][1]", "item = Shelf([7])", "n = item[change() - 9 + end]", "n")]

@testset "an assignment reads the object of a field as stock Julia does" begin
    @test find_wrong_places(FIELD_CASES) == []
end

@testset "an assignment reads the list and the index of an element as stock Julia does" begin
    @test find_wrong_places(INDEX_CASES) == []
end

@testset "an index with an `end`" begin
    @test find_wrong_places(END_CASES) == []
end

@testset "a read with an `end`" begin
    @test find_wrong_places(READ_CASES) == []
end

@testset "a place that can not change computes its list before the value" begin
    text = """
        mutable struct Log
            text::String
        end
        function note!(log::Log, name::String, value::T) where {T}
            log.text = string(log.text, name)
            return value
        end
        function change_last(item::T, log::Log) where {T}
            note!(log, "list ", item)[end] = note!(log, "value ", 3)
            return nothing
        end
        function run_array(argument::String)
            log = Log("")
            change_last([1, 2], log)
            return log.text
        end
        function run_tuple(argument::String)
            log = Log("")
            try
                change_last((1, 2), log)
            catch problem
                return string(log.text, typeof(problem))
            end
            return log.text
        end
        """
    @test find_differences(compile_program("$PLACE_LIBRARY\n$text"), text, ["run_array" => "", "run_tuple" => ""]) == []
end
