# A constant that holds a struct, such as `const RED = Color(255, 0, 0)`: its value in each place, compared with stock Julia, the errors of its definition, and
# what an edit does in the servers.

load_helpers("LanguageRun", "LanguageText", "NewServerUse", "ServerUse")

const STRUCT_CONSTANT_TEXT = TEXT_FUNCTIONS * """
    struct Color
        red::Int
        green::Int
        blue::Int
    end
    struct Pen
        color::Color
        width::Float64
        name::String
    end
    struct Box{T}
        value::T
    end
    struct Empty
    end
    abstract type Shape end
    struct Circle <: Shape
        radius::Float64
        kind::Symbol
        letter::Char
    end
    struct Holder
        shape::Shape
        next::Union{Holder, Nothing}
        any::Any
    end
    struct Checked
        size::Int
    end
    maintains(Checked, checked -> checked.size > 0)
    struct Counter
        name::String
    end

    const Paint = Color
    const RED = Color(255, 0, 0)
    const DARK = Paint(-1, 2, 3)
    const PEN = Pen(Color(1, 2, 3), 2, "red \\\"pen\\\"")
    const NUMBER = Box{Int}(7)
    const BOXED = Box{Box{Int}}(Box{Int}(8))
    const EMPTY = Empty()
    const CIRCLE = Circle(1.5, :round, 'c')
    const HOLDER = Holder(Circle(2.5, :small, 'd'), Holder(Circle(3.5, :large, 'e'), nothing, true), Empty())
    const CHECKED = Checked(4)
    const COUNTER = Counter("count")

    function show_number(number::Int)
        return make_number_text(number)
    end
    function get_sum(color::Color)
        return color.red + 2 * color.green + 4 * color.blue
    end
    function get_red()
        return RED
    end
    function give_back(value)
        return value
    end
    function choose_color(color::Color = RED)
        return color.red
    end
    function call_twice(action::Function)
        return action(RED) + action(DARK)
    end
    function (counter::Counter)(number::Int)
        return ncodeunits(counter.name) + number
    end
    function run_fields(text::String)
        return join_texts([show_number(RED.red), show_number(get_sum(DARK)), show_number(PEN.color.blue), PEN.name, show_number(Int(PEN.width)), show_number(NUMBER.value),
            show_number(BOXED.value.value), show_number(CHECKED.size)], " ")
    end
    function run_equal(text::String)
        same = [RED === Color(255, 0, 0), get_red() === RED, RED === DARK, EMPTY === Empty(), PEN === Pen(Color(1, 2, 3), 2.0, "red \\\"pen\\\""), NUMBER === Box{Int}(7),
            HOLDER.next === nothing, HOLDER.any === EMPTY, CIRCLE == Circle(1.5, :round, 'c')]
        texts = String[]
        for value in same
            push!(texts, string(value))
        end
        return join_texts(texts, " ")
    end
    function run_places(text::String)
        colors = [RED, DARK]
        push!(colors, PEN.color)
        value = give_back(RED)
        total = 0
        for color in colors
            total = total + get_sum(color)
        end
        if value isa Color
            total = total + value.red
        end
        found, size = (DARK, ncodeunits(text))
        return show_number(total + choose_color() + choose_color(DARK) + call_twice(color -> color.red * size) + found.blue)
    end
    function run_shown(text::String)
        return string(RED, " ", PEN, " ", BOXED, " ", EMPTY, " ", CIRCLE, " ", HOLDER, " \$(NUMBER) \$text")
    end
    function run_call(text::String)
        counter = COUNTER
        return show_number(counter(ncodeunits(text)))
    end
    function run_local(text::String)
        RED = Color(ncodeunits(text), 0, 0)
        return show_number(RED.red + get_red().red)
    end
    """

@testset "a constant that holds a struct has the value that it has in stock Julia" begin
    program = compile_program(STRUCT_CONSTANT_TEXT)
    names = ["run_fields", "run_equal", "run_places", "run_shown", "run_call", "run_local"]
    @test find_differences(program, STRUCT_CONSTANT_TEXT, [name => text for name in names for text in ("", "some text")]) == []
end

@testset "a run at the safety level 2 checks the condition of the struct at each use of a constant" begin
    text = STRUCT_CONSTANT_TEXT * """
        const BROKEN = Checked(0)
        function run_broken(text::String)
            return show_number(BROKEN.size + ncodeunits(text))
        end
        """
    find_texts(level) = [result.text for result in run_calls(compile_program(text; safety_level = level), ["run_fields" => "", "run_broken" => "ab"])]
    good, broken = find_texts(2)
    @test find_texts(1) == [good, "2"]
    @test broken == "`run_broken(String)` broke `checked.size > 0` of `Checked`, with checked = Checked(0)"
end

@testset "the errors of a constant that holds a struct" begin
    find_messages(text) = [message for (_, _, message) in find_errors(ask_about(STRUCT_CONSTANT_TEXT * text * "\nfunction use_wrong(text::String)\n    value = WRONG\n    return text\nend"))]
    for (text, expected) in (
        "const WRONG = Color(1, 2)" => "Color has 3 fields, it gets 2 values",
        "const WRONG = Color(1, 2, 'c')" => "",
        "const WRONG = Color(1, 2, \"c\")" => "field blue needs Int, the value gives String",
        "const WRONG = Pen(Box{Int}(1), 2, \"\")" => "field color needs Color, the value gives Box{Int}",
        "const WRONG = Box(1)" => "write the types of Box in braces, as in `const NAME = Box{Int}(1)`",
        "const WRONG = Shape()" => "Shape is no struct, so a constant can not hold a value of it",
        "const WRONG = Pen(Color(1, 2), 2, \"\")" => "Color has 3 fields, it gets 2 values",
        "const WRONG = Pen(Missing(1), 2, 3)" => "there is no type Missing",
        "const WRONG = get_red()" => "there is no type get_red",
        "const WRONG = Missing()" => "there is no type Missing",
        "const WRONG = Color(1, 2, 3)\nfunction call_wrong(text::String)\n    return WRONG(1)\nend" =>
            "WRONG is a constant, and only a variable can be called here; write `value = WRONG` and call `value`",
        "const WRONG = Holder(Circle(1.0, :a, 'b'), Color(1, 2, 3), 1)" => "field next needs Union{Nothing,Holder}, the value gives Color",
        "mutable struct Changed\n    size::Int\nend\nconst WRONG = Changed(1)" => "Changed can change, and a constant holds a value that can not; write a function that makes the value",
        "struct Own\n    size::Int\nend\nfunction Own(text::String)\n    return Own(1)\nend\nconst WRONG = Own(\"a\")" =>
            "Own has a method of its own for these values, and a constant needs the call that gives a value to each field")
        @test (text, find_messages(text)) == (text, expected == "" ? String[] : [expected])
    end
end

const STRUCT_CONSTANT_PROGRAM = """
    struct Color
        red::Int
        green::Int
    end

    const RED = Color(255, 0)

    function get_red()
        return RED.red
    end

    function test_red()
        return get_red() == 255
    end

    function test_other()
        return 1 + 1 == 2
    end
    """

@testset "both servers know a constant that holds a struct" begin
    with_both_servers() do ask
        find_problems(answer) = [match[1] for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"failed\"", answer)]
        find_messages_of(answer) = [match[1] => match[2] for match in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\": \d+, \"message\": \"([^\"]*)\"", answer)]
        count_runs(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])
        answer = ask("set"; input = STRUCT_CONSTANT_PROGRAM)
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 2")
        @test ask("show") |> contains("const RED = Color(255, 0)")
        @test ask("uses", "RED") |> contains("""{"slot": "get_red()", "lines": ["return RED.red"]}""")
        @test ask("uses", "Color") |> contains("const RED = Color(255, 0)")
        # Only the test that uses the constant runs again.
        answer = ask("set"; input = "const RED = Color(254, 0)")
        @test count_runs(answer) == 1 && find_problems(answer) == ["test_red()"]
        answer = ask("set"; input = "struct Color\n    red::Int\nend")
        @test find_messages_of(answer) == ["RED" => "Color has 1 fields, it gets 2 values"]
        answer = ask("set"; input = "const RED = Color(255)")
        @test contains(answer, "\"errors\": []") && contains(answer, "\"passed\": 2")
        # A struct in the constant that breaks its condition has the place of the use in the report.
        ask("set"; input = "struct Checked\n    size::Int\nend\nmaintains(Checked, checked -> checked.size > 0)\nstruct Box{T}\n    value::T\nend\nconst BROKEN = Box{Checked}(Checked(0))")
        ask("set"; input = "function test_broken()\n    size = 1\n    box = BROKEN\n    return box.value.size == size\nend")
        @test contains(ask("explain", "test_broken()"), "\"calls\": [{\"method\": \"test_broken()\", \"expression\": \"BROKEN\"}]")
        ask("delete", "test_broken()")
        ask("rename", "Color", "Paint")
        ask("rename", "RED", "FIRST")
        text = ask("show")
        @test contains(text, "const FIRST = Paint(255)") && contains(text, "return FIRST.red")
        @test contains(ask("test"), "\"passed\": 2")
        @test find_messages_of(ask("delete", "FIRST")) == ["get_red()" => "FIRST₃ was deleted"]
    end
end
