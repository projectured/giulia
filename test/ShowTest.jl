# `show`, `print`, `repr` and `string` of each value: the print of the language for exact and for open types, and the own methods of a program. Stock Julia runs
# each program too, and gives the same texts.

load_helpers("Example", "InstanceUse", "LanguageRun", "LanguageText", "NamedProgram", "NewServerUse", "ServerUse")

# The types of the programs. `Label` and the shapes have methods of their own.
const SHOWN_TYPES = """
    struct Point
        x::Int
        y::Float64
    end

    struct Empty end

    mutable struct Counter
        name::String
        count::Int
        next::Union{Nothing,Counter}
    end

    struct Holder
        value::Any
        flags::Vector{Bool}
        kind::Symbol
    end

    struct Mixed
        is_open::Bool
        width::Float32
        size::UInt8
        letter::Char
        name::String
        kind::Symbol
        nothing_here::Nothing
    end

    struct Box
        value::Any
    end

    struct Flag
        is_on::Bool
    end

    struct Label
        name::String
    end

    struct Frame
        flag::Flag
        label::Label
        corner::Tuple{Int,Bool}
    end

    function Base.show(io::IO, label::Label)
        print(io, "<", label.name, ">")
    end

    abstract type Shape end

    struct Circle <: Shape
        radius::Int
    end

    struct Square <: Shape
        width::Float32
    end

    function Base.show(io::IO, circle::Circle)
        print(io, "circle of ")
        show(io, circle.radius)
    end

    mutable struct Node
        name::Symbol
        children::Vector{Node}
        parent::Any
    end

    struct Quoted
        text::String
    end

    function Base.show(io::IO, quoted::Quoted)
        return write(io, string("'", quoted.text, "'"))
    end

    function Base.print(io::IO, quoted::Quoted)
        return print(io, quoted.text)
    end

    struct Choice
        size::Union{Nothing,UInt16}
        width::Union{Nothing,Float32}
        is_on::Union{Nothing,Bool}
    end

    function Base.show(io::IO, choice::Choice)
        print(io, choice.size, choice.width)
        print(io, choice.size)
        println(io, choice.is_on)
        show(io, choice.size)
        show(io, choice.width)
    end

    struct Only
        value::Nothing
        empty::Empty
    end

    struct Money <: Signed
        count::Int
    end

    struct Mask <: Unsigned
        bits::Int
    end

    struct Name <: AbstractString
        text::String
    end

    struct Letter <: AbstractChar
        code::Int
    end

    struct Coin <: Signed
        count::Int
    end

    function Base.show(io::IO, coin::Coin)
        print(io, coin.count, " coins")
    end

    struct Mark <: AbstractChar
        code::Int
    end

    function Base.print(io::IO, mark::Mark)
        print(io, "mark ", mark.code)
    end

    struct Cell{T}
        value::T
    end

    struct Couple{A,B}
        first::A
        second::B
    end

    struct Chest{T}
        value::T
    end

    function Base.show(io::IO, chest::Chest)
        print(io, "chest of ", chest.value)
    end

    function width(point::Point)
        return point.x
    end

    function hide(value::Any)::Any
        return value
    end
    """

# The values whose prints the test compares.
const SHOWN_VALUES = [
    "5", "-3", "UInt8(7)", "UInt16(300)", "UInt32(7)", "UInt64(255)", "Int8(-7)", "true", "1.5", "1.0f0", "1.0f10", "-0.0", "1.0e100", "NaN", "Inf32", "nothing",
    "'a'", "'\\n'", "'\\''", "'é'", "\"text\"", "\"a \\\"quoted\\\" \\\\ \\\$ line\\n\\t\"", "\"é€😀\"", ":name", "Symbol(\"two words\")", "Symbol(\"+\")", "Symbol(\"==\")", "Symbol(\"\")", "Symbol(\"a!\")", "Symbol(\"+₁\")", "Symbol(\"é\")",
    "Int", "Point", "Vector{Point}", "Box", "Point(1, 2.5)", "Empty()", "Counter(\"a\", 1, nothing)", "Counter(\"a\", 1, Counter(\"b\", 2, nothing))",
    "Holder(1, [true, false], :kind)", "Holder(\"text\", Bool[], :kind)", "Holder(Label(\"x\"), [true], :kind)", "Holder([1.0f0, 2.0f0], [true], :kind)",
    "Mixed(true, 1.5f0, UInt8(3), 'x', \"name\", :kind, nothing)", "Box(1)", "Box(1.0f0)", "Box(true)", "Box(Box(true))", "Flag(true)", "Frame(Flag(false), Label(\"f\"), (1, true))",
    "Label(\"x\")", "Box(Label(\"y\"))", "Circle(3)", "Square(2.0f0)",
    "[1, 2, 3]", "Int[]", "Float64[]", "String[]", "[1.0, 2.0]", "Float32[1, 2]", "[true, false]", "Bool[]", "UInt8[1, 2]", "['a', 'b']", "[\"a\", \"b\"]", "[:a, :b]",
    "Any[]", "Any[1, true, 1.0f0, \"a\", nothing, :b, 'c', UInt8(1)]", "[[1, 2], [3]]", "[[true], Bool[]]", "[Point(1, 2.0)]", "Point[]", "[Label(\"a\"), Label(\"b\")]",
    "[Empty(), Empty()]", "Shape[Circle(1), Square(2.0f0)]", "Union{Nothing,Int}[1, nothing]", "[nothing, nothing]", "[Int, Bool]", "Any[Any[1], [2], Int8[3]]",
    "(1, 2)", "(1,)", "()", "(true, 1.0f0, \"a\")", "((1, true), [false])", "[(1, true), (2, false)]", "[(1, 2)]", "Any[(true, 1.0f0)]", "(Label(\"a\"), Circle(2))",
    "(a = 1, b = true)", "(a = 1,)", "[(a = true, b = 1.0f0)]", "(a = Label(\"a\"), b = (c = false,))", "(a = [true], b = \"x\")",
    "[Circle(1), Circle(2)]", "Quoted(\"q\")", "[Quoted(\"q\")]", "(Quoted(\"q\"), 1)", "Any[Quoted(\"q\")]", "width", "[width]", "Holder(width, [true], :kind)",
    "Union{Nothing,Bool}[true, nothing]", "Union{Nothing,Float32}[1.5f0, nothing]", "Union{Bool,Float32}[1.5f0, true]", "Union{Nothing,Vector{Bool}}[[true], nothing]", "Union{Nothing,UInt8}[UInt8(1), nothing]",
    "Tuple{Union{Nothing,Bool},Union{Nothing,Float32}}[(true, 1.5f0), (nothing, nothing)]", "Union{Nothing,Tuple{Bool,Int}}[(true, 1), nothing]",
    "Tuple{Vararg{Float32}}[(1.5f0,), (1.5f0, 2.5f0), ()]", "Tuple{Int,Vararg{Bool}}[(1, true), (2,)]", "Union{Nothing,Tuple{Vararg{Bool}}}[(true, false), nothing]",
    "[Only(nothing, Empty())]", "Any[[Only(nothing, Empty())]]", "[(Only(nothing, Empty()), 1)]", "[Box(nothing)]", "Choice(UInt16(7), 1.5f0, true)", "[Choice(UInt16(7), 1.5f0, true)]", "Choice(nothing, nothing, nothing)",
    "Money(3)", "[Money(3)]", "Mask(3)", "(Mask(3), 1)", "Name(\"n\")", "Any[Name(\"n\")]", "Letter(3)", "[Letter(3)]", "Coin(3)", "Any[Coin(3), 1]", "Mark(3)", "[Mark(3)]",
    "Cell(1)", "Cell(true)", "Cell(1.5f0)", "Cell(\"a\")", "Cell(Cell(UInt8(1)))", "Cell{Any}(1)", "Cell([true])", "Cell((1, true))", "[Cell(1), Cell(2)]", "Cell{Int}[]",
    "Any[Cell(:a), Cell(1)]", "(Cell(1), 2)", "Couple(1, true)", "Couple(Cell(1), nothing)", "[Couple(1, 2.0f0)]", "Cell{Int}", "Couple{Int,Bool}", "Box(Cell(1))",
    "Chest(1)", "[Chest(true)]", "Any[Chest(\"x\"), Chest(2)]", "Cell(Chest(1.0f0))",
    "collect_numbers(20)", "collect_numbers(21)", "Any[collect_numbers(25), 1]"]

const SHOWN_PROGRAM = string(SHOWN_TYPES, """

    function collect_numbers(count::Int)
        numbers = Int[]
        for number in 1:count
            push!(numbers, number)
        end
        return numbers
    end

    """, (string("function run_", index, "(text::String)\n    value = ", value, "\n    other = hide(", value,
                 ")\n    return string(repr(value), \"\\n\", value, \"\\n\", repr(other), \"\\n\", other)\nend\n\n") for (index, value) in enumerate(SHOWN_VALUES))...)

# Own methods with type parameters. Each value has an exact type, because the run process selects no method with type parameters.
const PARAMETER_TYPES = """
    struct Cell{T}
        value::T
    end

    struct Couple{A,B}
        first::A
        second::B
    end

    function Base.show(io::IO, cell::Cell{T}) where {T<:Integer}
        print(io, "whole ", cell.value, " of ", T)
    end

    function Base.show(io::IO, couple::Couple{A,A}) where {A}
        print(io, "two of ", A)
    end

    function Base.print(io::IO, couple::Couple{Int,B}) where {B}
        print(io, couple.first, " beside ", couple.second)
    end
    """

const PARAMETER_VALUES = [
    "Cell(1)", "Cell(true)", "Cell(1.5)", "Cell(\"a\")", "Cell(Cell(1))", "[Cell(1)]", "[Cell(1.5)]", "(Cell(UInt8(1)), Cell(2.0f0))", "Couple(1, 2)", "Couple(1, true)",
    "Couple(true, 1)", "Couple(Cell(1), Cell(2))", "[Couple(1, 2)]", "Couple(Couple(1, 2), 3)"]

const PARAMETER_PROGRAM = string(PARAMETER_TYPES, (string("\nfunction run_", index, "(text::String)\n    value = ", value,
    "\n    return string(repr(value), \"\\n\", value)\nend\n") for (index, value) in enumerate(PARAMETER_VALUES))...)

# Some tests write the name of a type or of a function into a text, and some do not.
const NAMED_PROGRAM = """
    struct Point
        x::Int
    end

    struct Label
        name::String
    end

    function Base.show(io::IO, label::Label)
        print(io, "<", label.name, ">")
    end

    function get_size(point::Point)
        return point.x
    end

    function hide(value::Any)::Any
        return value
    end

    function test_exact()
        return string(Point(1)) == "Point(1)"
    end

    function test_open()
        return repr(hide([Point(1)])) == "Point[Point(1)]"
    end

    function test_field()
        return ncodeunits(repr(Point(1))) == 8 && Point(3).x == 3
    end

    function test_own_method()
        return string(hide(Label("a")), Label("b")) == "<a><b>"
    end

    function test_function()
        return string(hide(get_size)) == "get_size"
    end

    function test_no_name()
        return get_size(Point(2)) == 2
    end
    """

const NEW_NAME_NOTE = "the two runs differ, and no changed function did it; a name in a text of the run changed: Point is now Place"

@testset "show" begin
    @testset "the print of each kind of value is that of Julia" begin
        differences = find_differences(SHOWN_PROGRAM, ["run_$index" => "" for index in eachindex(SHOWN_VALUES)]; is_interpreted = true)
        foreach(difference -> println(difference), differences)
        @test isempty(differences)
    end

    @testset "an own method with type parameters takes the values that it takes in Julia" begin
        differences = find_differences(PARAMETER_PROGRAM, ["run_$index" => "" for index in eachindex(PARAMETER_VALUES)]; is_interpreted = true)
        foreach(difference -> println(difference), differences)
        @test isempty(differences)
    end

    @testset "a new name repeats exactly the tests that wrote it into a text" begin
        with_server() do server
            run_tests() = (answer = ask_server(server, "test", "main"; input = "").text; (parse(Int, match(r"\"passed\": (\d+)", answer)[1]), read_list(answer, "ran")))
            rename(from, to) = ask_server(server, "rename", "main", from, to; input = "")
            @test set_without_tests(server, "main", NAMED_PROGRAM)
            @test run_tests() == (6, Set(["test_$name()" for name in ("exact", "open", "field", "own_method", "function", "no_name")]))
            rename("Point", "Place")
            # `ncodeunits` of the new text is the same number.
            @test run_tests() == (4, Set(["test_exact()", "test_open()", "test_field()"]))
            answer = ask_server(server, "explain", "main", "test_exact()"; input = "").text
            @test contains(answer, NEW_NAME_NOTE) && contains(answer, "string(Place(1))")
            rename("Label", "Name")
            @test run_tests() == (4, Set{String}())
            rename("Place", "Point")
            @test run_tests() == (6, Set{String}())
            rename("get_size", "find_size")
            @test run_tests() == (5, Set(["test_function()"]))
        end
    end

    # The language finds a pair by its name: it gives its two values to `a, b = value`, to `(value..., 3)` and to a loop, and an array of pairs shows no type.
    @testset "a new name of the struct Pair repeats the tests where only the run knows that a value is a pair, in both servers" begin
        text = """
            struct Pair{A,B}
                first::A
                second::B
            end
            function Base.show(io::IO, pair::Pair)
                print(io, "p")
            end
            function make()::Any
                return Pair{Int,Int}(1, 2)
            end
            function make_list()::Any
                return [Pair{Int,Int}(1, 2)]
            end
            function test_take_apart()
                first, second = make()
                return first === 1 && second === 2
            end
            function test_splat()
                return (make()..., 3)[1] === 1
            end
            function test_loop()
                for part in make()
                    return part === 1
                end
                return false
            end
            function test_text()
                return string(make_list()) == "[p]"
            end
            function test_no_name()
                return make() !== 3
            end
            """
        with_both_servers() do ask
            @test contains(ask("set"; input = text), "\"errors\": []")
            @test contains(ask("test"), "\"passed\": 5")
            ask("rename", "Pair", "Couple")
            answer = ask("test")
            @test contains(answer, "\"passed\": 1") && read_list(answer, "ran") == Set(["test_take_apart()", "test_splat()", "test_loop()", "test_text()"])
            ask("rename", "Couple", "Pair")
            @test contains(ask("test"), "\"passed\": 5")
        end
    end

    # An update asks for the print of `Vector{Item}` again before it checks the function that calls it, and then `Item` can have no definition. The struct `Late` has a field
    # without a value.
    @testset "an edit takes away a type whose values a program prints inside other values, in both servers" begin
        types = ["Vector{Item}", "Vector{Vector{Item}}", "Vector{Tuple{Item,Int}}", "Vector{Union{Nothing,Item}}", "Tuple{Item,Int}", "@NamedTuple{first::Item}", "Union{Int,Item}",
                 "Union{Int,Vector{Item}}", "Holder{Item}", "Vector{Holder{Item}}", "Outer", "Vector{Outer}", "Late", "Vector{Late}", "Item",
                 "Vector{Union{Nothing,Tuple{Item,Int}}}", "Vector{Union{Nothing,@NamedTuple{first::Item}}}", "Vector{Union{Nothing,Tuple{Tuple{Item},Int}}}",
                 "Vector{Union{Nothing,Holder{Tuple{Item,Int}}}}", "Vector{Union{Nothing,Part}}"]
        uses = ["string(value)", "repr(value)", "string(value, 1)"]
        definition = "struct Item\n    size::Int\nend"
        text = """
            $definition
            struct Holder{T}
                value::T
            end
            struct Outer
                item::Item
            end
            struct Part
                part::Tuple{Item,Int}
            end
            mutable struct Late
                count::Int
                item::Item
                function Late()
                    return new(1)
                end
            end
            function get_text()
                return string([Item(1)])
            end
            function test_text()
                return get_text() == "Item[Item(1)]"
            end
            """ * join("function show_$(place)_$number(value::$type)\n    return $use\nend\n" for (place, type) in enumerate(types) for (number, use) in enumerate(uses))
        with_both_servers() do ask
            @test contains(ask("set", "--all"; input = text), "\"errors\": []")
            for type in ("MissingType", "Tuple{MissingType,Int}")
                answer = ask("set"; input = "struct Item\n    size::$type\nend")
                @test contains(answer, "there is no type MissingType") && contains(answer, "\"test\": \"test_text()\", \"error_in\": \"get_text()\"")
                @test contains(ask("set"; input = definition), "\"errors\": []") && contains(ask("test"), "\"passed\": 1")
            end
            answer = ask("delete", "Item", "--all")
            @test contains(answer, " was deleted") && contains(answer, "\"test\": \"test_text()\", \"error_in\": \"get_text()\"")
        end
    end

    @testset "the server in the language keeps the results by the names too" begin
        mktempdir() do folder
            with_new_server(folder) do send
                ask(arguments...; input = "") = ask_json(send, arguments...; input)
                run_tests() = (answer = ask("test", "main"); (answer["passed"], Set(answer["ran"])))
                @test ask("set", "main"; input = NAMED_PROGRAM)["errors"] == []
                @test first(run_tests()) == 6                    # the server ran them at the edit
                ask("rename", "main", "Point", "Place")
                @test run_tests() == (4, Set(["test_exact()", "test_open()", "test_field()"]))
                @test [ask("explain", "main", test)["note"] for test in ("test_exact()", "test_open()")] == [NEW_NAME_NOTE, NEW_NAME_NOTE]
                @test only(ask("explain", "main", "test_exact()")["last_calls"])["call"] == "string(Place(1))"
                ask("rename", "main", "Label", "Name")
                @test run_tests() == (4, Set{String}())
                ask("rename", "main", "Place", "Point")
                @test run_tests() == (6, Set{String}())
                ask("rename", "main", "get_size", "find_size")
                @test run_tests() == (5, Set(["test_function()"]))
            end
        end
    end
end
