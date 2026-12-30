# The versions of the small program: for each one, its name and the edit that makes it from the first version.
using Random: Xoshiro

const TRIANGLE = """
    struct Triangle <: Shape
        sides::Vector{Int}
    end

    function describe_shape(triangle::Triangle)
        return string("triangle ", length(triangle.sides), " ", sum(triangle.sides))
    end

    function make_shapes()
        shapes = Any[Circle(3), Square(4), Triangle([3, 4, 5])]
        return shapes
    end
    """

const VERSIONS = [
    "first" => "",
    # The body of a function.
    "body" => """
        function describe_shape(square::Square)
            return string("SQUARE of ", square.side * square.side)
        end
        """,
    # A function whose result has another type, with its callers.
    "result" => """
        function get_scale()
            return 2.5
        end
        """,
    # A small function that its callers copy.
    "copied" => """
        @noinline function work_once(count::Int)
            return count + 100
        end
        """,
    # A new struct, a new method, and a function that makes a value of it.
    "struct" => TRIANGLE,
    # The same text on a branch of its own: the store has two structs with one name.
    "again" => TRIANGLE,
    # A constant whose computation changed.
    "constant" => """
        function make_colors()
            return ["black", "white", "grey"]
        end
        """,
    # A constant with another value, and a closure with other code that reads it.
    "numbers" => """
        function make_marks()
            return [5, 6]
        end

        @noinline function make_mark_cell()
            name = string("mar", "ks")
            return Cell(() -> name == "" ? nothing : MARKS, name)
        end
        """,
    # The functions that wait on a stack in some commands.
    "inside" => """
        @noinline function change_inside(state::ProbeState, number::Int)
            println("inside of another version")
            change_version(state, number)
            return
        end
        """,
    "held" => """
        @noinline function hold_in_task(state::ProbeState)
            tick = take!(state.holds)
            println("held in another version ", tick)
            return
        end
        """,
]

# Versions that the process of the first one refuses: a task that waits holds a copy of a function that changed, or a struct is another one.
const REFUSED_VERSIONS = [
    # The closure of a task that waits.
    "closure" => """
        @noinline function make_waiting_task(state::ProbeState)
            return Task(() -> println("the closure of another version held ", take!(state.holds)::Int))
        end
        """,
    # A small function that a closure copies. The function that makes the closure waits.
    "maker" => """
        function get_made_text()
            return "two"
        end
        """,
    "step" => """
        function get_step()
            return 1
        end
        """,
    "field" => """
        struct Square <: Shape
            side::Int
            name::String
        end

        function make_shapes()
            shapes = Any[Circle(3), Square(4, "s")]
            return shapes
        end
        """,
    "type" => """
        struct Square <: Shape
            side::Float64
        end

        function make_shapes()
            shapes = Any[Circle(3), Square(4.0)]
            return shapes
        end
        """,
    "mutable" => """
        mutable struct Square <: Shape
            side::Int
        end
        """,
    "above" => """
        abstract type Corner <: Shape end

        struct Square <: Corner
            side::Int
        end
        """,
]

# The versions of `special-cases.jl`. A line `# delete f()` deletes a function.
const SPECIAL_VERSIONS = [
    "noteless" => """
        @noinline function make_note_cell()
            return Cell(() -> "no note", "note")
        end
        # delete get_note()
        """,
    # A closure that calls a new function, which waits for its first call.
    "lazy" => """
        @noinline function make_mark_cell()
            return Cell(() -> string("lazy ", compute_lazily(3)), "marks")
        end

        @noinline function compute_lazily(count::Int)
            return count * compute_deeply(count)
        end

        @noinline function compute_deeply(count::Int)
            return count + get_scale()
        end
        """,
    # A function that takes other counts of values, and none without a value.
    "counts" => """
        function get_note(first::Any)
            return string("a note of ", first)
        end

        function get_note(first::Any, second::Any, rest...)
            return string("a note of ", 2 + length(rest))
        end
        # delete get_note()

        @noinline function make_note_cell()
            return Cell(get_note, "notes")
        end
        """,
    # The function has a keyword too.
    "keywords" => """
        function get_note(; mark::String = "?")
            return string("a note", mark)
        end
        """,
    # A scoped value with another first value, and one with another type.
    "level" => """
        const LEVEL = ScopedValue(5)

        @noinline function make_level_cell()
            return Cell(() -> string("LEVEL ", LEVEL[]), "level")
        end
        """,
    "leveltype" => """
        const LEVEL = ScopedValue("high")
        """,
    "leveltypes" => """
        const LEVEL = ScopedValue{Union{Int, Nothing}}(1)
        """,
    # What only new code brings.
    "hidden" => """
        struct Hidden
            name::String
            count::Int
        end

        function make_hidden(count::Int)
            return Hidden("one", count)
        end
        """,
    "covered" => """
        @noinline function make_hidden_cell(title::String)
            count = ncodeunits(title)
            return Cell(() -> string("covered ", count), title)
        end
        """,
]

# The parts of the small program that a random version chooses, each one with its texts. `Triangle` is a struct that some versions do not have.
const PARTS = [
    :colors => ["""
        function make_colors()
            return $value
        end
        """ for value in ("[\"red\", \"green\", \"blue\"]", "[\"black\", \"white\", \"grey\"]", "[1, 22, 333]")],
    :marks => ["""
        function make_marks()
            return $value
        end
        """ for value in ("[\"mark\"]", "[\"other\", \"marks\"]", "[5, 6]")],
    :mark_cell => ["", """
        @noinline function make_mark_cell()
            name = string("mar", "ks")
            return Cell(() -> name == "" ? nothing : MARKS, name)
        end
        """],
    :scale => ["""
        function get_scale()
            return $value
        end
        """ for value in ("2", "2.5", "7")],
    :size => ["""
        function get_size(title::String)
            return $value
        end
        """ for value in ("length(title)", "10 * length(title)", "1.5 * length(title)")],
    :square => ["""
        function describe_shape(square::Square)
            return string("$word", square.side)
        end
        """ for word in ("square ", "SQUARE of ")],
    :label => ["""
        @noinline function make_label(title::String, count::Int)
            $text
        end
        """ for text in ("return Cell(() -> string(title, \" \", get_size(title) + count), title)", "return Cell(() -> string(title, \"+\", count), title)",
                         "mark = string(count, \"!\")\n    return Cell(() -> string(title, \" \", get_size(title), \" \", mark), title)")],
    :outer => ["""
        @noinline function make_outer_cell(cell::Cell)
            return Cell(() -> string("$first", cell.compute(), "$last"), "outer")
        end
        """ for (first, last) in (("(", ")"), ("<", ">"))],
    :board => ["""
        @noinline function make_board_cell(board::Board)
            return Cell(() -> string("$word", describe_any(board.shape)), "board")
        end
        """ for word in ("board ", "BOARD with ")],
    :work => ["""
        @noinline function work_once(count::Int)
            return count + $value
        end
        """ for value in (1, 100)],
    :shapes => ["", ""],                                # the second one starts from the version `struct`
]

"""
Random versions: for each one its name, the version that it changes, its edit and its choices. The first one has the first choice of each part, as the small program.
"""
function make_random_versions(count, seed)
    random = Xoshiro(seed)
    versions = [(name = "first", base = "main", edit = "", choices = Dict(name => 1 for (name, _) in PARTS))]
    while length(versions) < count
        choices = Dict(name => rand(random, 1:length(texts)) for (name, texts) in PARTS)
        any(version -> version.choices == choices, versions) && continue
        push!(versions, (name = "random$(length(versions))", base = choices[:shapes] == 2 ? "struct" : "main", edit = join((texts[choices[name]] for (name, texts) in PARTS if choices[name] != 1), "\n"), choices = choices))
    end
    return versions
end

const RANDOM_VERSIONS = make_random_versions(24, 1)
