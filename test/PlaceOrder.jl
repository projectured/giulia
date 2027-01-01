# Programs that show the order in which an assignment computes its value and the parts of its places. Each program runs in Giulia and in stock Julia.

load_helpers("LanguageRun", "LanguageText")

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
    return [(cases[place][3], is_direct, found) for is_direct in (false, true) for found in find_differences(compile_program("$PLACE_LIBRARY\n$text"; is_direct, starts = RUN_FUNCTIONS), text, calls)
            for place in parse(Int, match(r"run_(\d+)", string(found)).captures[1])]
end

const TWO_INNER = "a.count, \" \", b.count"
const TWO_LISTS = "c[1], \" \", c[2], \" \", d[1], \" \", d[2]"

# ------------------------------------------------------------------------------------------------------------------------------ random assignments

# A random assignment to fields, elements and variables, alone or in a chain such as `x = left.count = value`. Each object, index and value can note that it ran, so the result of a call shows the
# order of the parts.

const NOTED_DEFINITIONS = """
    mutable struct Notes
        text::String
    end
    mutable struct Box
        count::Int
        items::Vector{Int}
    end
    function note!(notes::Notes, name::String, value::T) where {T}
        notes.text = string(notes.text, name)
        return value
    end
    """

"A value that notes a letter of its own when it runs. `letters` counts the letters of a function."
function make_noted(letters, value)
    letters[] += 1
    return "note!(notes, \"$('a' + letters[] - 1)\", $value)"
end

"A value, or the same one with a note."
make_part(random, letters, value) = rand(random, Bool) ? value : make_noted(letters, value)

"A place for a number: a variable, the field of an object, or an element of a list."
function make_noted_place(random, letters)
    kind = rand(random, 1:4)
    kind == 1 && return rand(random, ("x", "y"))
    kind == 2 && return "$(make_part(random, letters, rand(random, ("left", "right", "box")))).count"
    list = kind == 3 ? make_part(random, letters, "items") : "$(make_part(random, letters, rand(random, ("left", "right", "box")))).items"
    return "$list[$(rand(random) < 0.2 ? "end" : make_part(random, letters, rand(random, ("1", "place"))))]"
end

"A value for the places. It can give the variables of the places other values before it ends."
function make_noted_value(random, letters)
    kind = rand(random, 1:5)
    number = make_noted(letters, rand(random, 10:99))
    kind == 1 && return number
    kind == 2 && return "box.count + $number"
    kind == 3 && return "$(make_noted(letters, rand(random, Bool))) ? $number : x + 1"
    kind == 4 && return "if $(make_noted(letters, rand(random, Bool)))\n$number\nelse\ny + 1\nend"
    return "begin\nbox = $(rand(random, ("left", "right")))\nplace = $(rand(random, 1:2))\nitems = $(rand(random, ("left", "right"))).items\n$number\nend"
end

"An assignment to one to four places. The last one can be an update, and each value of a place can stand in parentheses."
function make_noted_chain(random, letters)
    places = [make_noted_place(random, letters) for _ in 1:rand(random, (1, 2, 2, 3, 4))]
    chain = "$(last(places)) $(rand(random) < 0.2 ? "+=" : "=") $(make_noted_value(random, letters))"
    return foldl((chain, place) -> rand(random) < 0.2 ? "$place = ($chain)" : "$place = $chain", reverse(places[1:end-1]); init = chain)
end

"A statement with such an assignment: alone, as the value of a `let`, of an `if`, of a block or of a closure, or in parentheses."
function make_noted_statement(random, letters)
    kind, chain = rand(random, 1:8), make_noted_chain(random, letters)
    kind == 1 && return "let z = $chain\nx = z + 1\nend"
    kind == 2 && return "x = if $(make_noted(letters, "place")) > 1\n$chain\nelse\n0\nend"
    kind == 3 && return "y = begin\n$chain\nend"
    kind == 4 && return "change = () -> begin\nreturn $chain\nend\nx = change()"
    kind == 5 && return "y = 1 + ($chain)"
    return chain
end

"A program with `count` such statements, each one in a function `run_<place>`."
function make_places_program(random, count)
    return NOTED_DEFINITIONS * join("""function run_$place(argument::String)
        notes = Notes("")
        left = Box(1, [2, 3])
        right = Box(4, [5, 6])
        box = left
        items = right.items
        place = $(rand(random, 1:2))
        x = 7
        y = 8
        $(make_noted_statement(random, Ref(0)))
        return string(notes.text, " ", x, " ", y, " ", place, " ", left.count, " ", left.items[1], " ", left.items[2], " ", right.count, " ", right.items[1], " ", right.items[2], " ", box.count, " ", items[1])
        end
        """ for place in 1:count)
end

"Compare `count` random assignments with stock Julia. `settings` are those of `compile_program`."
function compare_random_places(random, count; settings...)
    text = make_places_program(random, count)
    differences = find_differences(text, ["run_$place" => "" for place in 1:count]; known_text = PLACE_LIBRARY, is_interpreted = true, is_direct = rand(random, Bool), settings...)
    isempty(differences) || println("These assignments differ: ", join(differences, '\n'), "\nin the program:\n$text\n")
    return (; calls = count, different = length(differences))
end
