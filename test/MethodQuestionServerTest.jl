# A question about the methods of a function value, such as `applicable(action, value)`, in the store: which tests an edit of a method runs again, which programs hold the blocks with the answers, and
# what a running instance answers before and after the edit. Both servers give the same answers.

load_helpers("CaseComparison", "InstanceUse", "NamedProgram", "NewServerUse", "ServerUse")

const QUESTION_PROGRAM = """
    abstract type Shape end

    struct Circle <: Shape
        size::Int
    end

    struct Box <: Shape
        size::Int
    end

    function corner(circle::Circle)
        return 0
    end

    function draw(shape::Shape, scale::Int; color = 1)
        return scale
    end

    function takes_shape(action, shape)
        return applicable(action, shape)
    end

    function takes_type(action, type)
        return hasmethod(action, Tuple{type})
    end

    function takes_name(action, name)
        return hasmethod(action, Tuple{Box,Int}, (name,))
    end

    function test_circle()
        return takes_shape(corner, Circle(1))
    end

    function test_box()
        return !takes_shape(corner, Box(1))
    end

    function test_circle_type()
        return takes_type(corner, Circle)
    end

    function test_box_type()
        return !takes_type(corner, Box)
    end

    function test_constructor()
        return takes_shape(Box, "a") && takes_shape(Box, 1)
    end

    function test_name()
        return takes_name(draw, :color) && !takes_name(draw, :width)
    end

    function test_number()
        return 1 + 1 == 2
    end
    """

"The names of the tests that an edit ran and that did not pass."
list_failed_tests(answer) = sort([String(match[1]) for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"", answer)])

"How many tests an edit ran."
count_run_tests(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])

@testset "an edit of a method runs the tests whose question it changes" begin
    with_both_servers() do ask
        set(input) = ask("set"; input)
        @test contains(set(QUESTION_PROGRAM), "\"passed\": 7")
        # The new method takes a `Box`, so the answers about a `Circle` stay.
        answer = set("function corner(box::Box)\n    return 4\nend\n")
        @test count_run_tests(answer) == 2 && list_failed_tests(answer) == ["test_box()", "test_box_type()"]
        # A question calls no method, so a change of a body runs no test.
        @test count_run_tests(set("function corner(box::Box)\n    return 5\nend\n")) == 0
        # A method for another count of values gives no other answer.
        @test list_failed_tests(set("function corner(box::Box, scale::Int)\n    return 6\nend\n")) == ["test_box()", "test_box_type()"]
        # The names of the keywords are a part of the answer.
        answer = set("function draw(shape::Shape, scale::Int; width = 1)\n    return scale\nend\n")
        @test list_failed_tests(answer) == ["test_box()", "test_box_type()", "test_name()"]
        ask("delete", "corner(Box)", "--all")
        @test list_failed_tests(ask("test", "--all")) == ["test_name()"]
    end
end

@testset "a running instance answers questions about the methods of its program" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(command...; input = "") = read_json_answer(send(command...; input))
            @test ask("set", "main"; input = QUESTION_PROGRAM)["code"] == 0
            @test ask("start", "main", "a")["code"] == 0
            show_value(code) = (answer = ask("evaluate", "a", code); (answer["code"], get(answer, "value", get(answer, "reason", ""))))
            @test first(show_value("actions = Any[corner, Box, x -> x]")) == 0
            answers() = [last(show_value("takes_shape(actions[$index], $value)")) for index in 1:3 for value in ("Circle(1)", "Box(1)", "1")]
            # The default constructor `Box(size)` converts its value, so it takes each one.
            @test answers() == ["true", "false", "false", "true", "true", "true", "true", "true", "true"]
            @test show_value("applicable(corner, Box(1))") == (0, "false")
            @test show_value("hasmethod(corner, Tuple{Circle})") == (0, "true")
            @test ask("set", "main"; input = "function corner(box::Box)\n    return 4\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test answers() == ["true", "true", "false", "true", "true", "true", "true", "true", "true"]
            @test show_value("applicable(corner, Box(1))") == (0, "true")
            # The first method for two values.
            @test show_value("applicable(corner, Box(1), 2)") == (0, "false")
            @test ask("set", "main"; input = "function corner(box::Box, scale::Int)\n    return scale\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test show_value("applicable(corner, Box(1), 2)") == (0, "true")
            @test ask("stop", "a")["code"] == 0
        end
    end
end

# An answer about the methods of a function costs time in each edit, and a program without such a question does not need it.
@testset "the store has no block with these answers until the program asks such a question" begin
    folder = mktempdir()
    with_new_server(folder) do send
        set(text) = last(send("set", "main"; input = text))
        list_blocks() = sort([String(name) for (name,) in run_store_query(folder, """SELECT DISTINCT text FROM states JOIN texts ON number = question / 64
                                                                                     WHERE question % 64 = ? AND text LIKE 'asks %'""", Giulia.CompilerInJulia.ASK_CODE)])
        answer = set("function double(value::Int)\n    return 2 * value\nend\nfunction keep(action)\n    return action\nend\nfunction test_call()\n    return keep(double)(2) == 4\nend\n")
        @test contains(answer, "\"passed\": 1") && list_blocks() == []
        # The question about the name of a function brings the block of this function only.
        answer = set("function asks_double(value)\n    return applicable(double, value)\nend\nfunction test_double()\n    return asks_double(1) && !asks_double(\"a\")\nend\n")
        @test contains(answer, "\"passed\": 2")
        # The store can get the code of a late block with the next edit.
        set("function test_number()\n    return 1 + 1 == 2\nend\n")
        @test length(list_blocks()) == 1 && startswith(only(list_blocks()), "asks Typeof {")
        # The question about an open value brings the block of each function that is a value.
        answer = set("function takes(action, value)\n    return applicable(action, value)\nend\nfunction test_takes()\n    return takes(double, 1) && takes(x -> x, 1)\nend\n")
        @test contains(answer, "\"passed\": 4") && length(list_blocks()) > 1
    end
end
