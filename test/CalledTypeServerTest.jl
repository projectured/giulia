# The call of a type that only the run knows, such as `type(value)`, in the store: which tests an edit of a constructor runs again, what an error in a constructor blocks, and what a running
# instance does before and after the edit. Both servers give the same answers.

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "ServerUse")

const TYPE_PROGRAM = """
    abstract type Item end

    struct Label <: Item
        text::String
    end

    struct Size <: Item
        count::Int
    end

    struct Box{T} <: Item
        value::T
    end

    function make_item(type::Type{<:Item}, value)::Item
        return type(value)
    end

    function make_two(type, first, second)
        return type(first, second)
    end

    function has_no_method(action)
        try
            action()
        catch exception
            return exception isa MethodError
        end
        return false
    end

    function test_label()
        return make_item(Label, "a") == Label("a")
    end

    function test_label_of_number()
        return has_no_method(() -> make_item(Label, 1))
    end

    function test_size()
        return make_item(Size, 3.0).count == 3
    end

    function test_two()
        return has_no_method(() -> make_two(Size, 1, 2))
    end

    function test_box()
        return make_item(Box, 1) == Box{Int}(1)
    end

    function test_number()
        return 1 + 1 == 2
    end
    """

"The names of the tests that an edit ran and that did not pass."
list_failed_tests(answer) = sort([String(match[1]) for match in eachmatch(r"\"test\": \"([^\"]*)\", \"outcome\": \"", answer)])

"How many tests an edit ran."
count_run_tests(answer) = parse(Int, match(r"\"ran_count\": (\d+)", answer)[1])

@testset "an edit of a constructor runs the tests that call the type" begin
    with_both_servers() do ask
        set(input) = ask("set"; input)
        @test contains(set(TYPE_PROGRAM), "\"passed\": 6")
        # No constructor took a number, so the test took the `MethodError`.
        answer = set("function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")
        @test list_failed_tests(answer) == ["test_label_of_number()"]
        # A change of a body runs only the tests that ran it.
        answer = set("function Label(value::Int)\n    return Label(string(\"the number \", value))\nend\n")
        @test count_run_tests(answer) == 1 && list_failed_tests(answer) == ["test_label_of_number()"]
        answer = set("function test_label_of_number()\n    return make_item(Label, 1) == Label(\"the number 1\")\nend\n")
        @test contains(answer, "\"passed\": 6")
        # A constructor for another count of values.
        answer = set("function Size(first, second)\n    return Size(first + second)\nend\n")
        @test list_failed_tests(answer) == ["test_two()"]
        answer = set("function test_two()\n    return make_two(Size, 1, 2) == Size(3)\nend\n")
        @test contains(answer, "\"passed\": 6")
        # An own constructor of a type with a type parameter.
        answer = set("function Box(value::Int)\n    return Box{Int}(value + 1)\nend\n")
        @test list_failed_tests(answer) == ["test_box()"]
        ask("delete", "Box(Int)", "--all")
        ask("delete", "Size(Any, Any)", "--all")
        @test list_failed_tests(ask("test", "--all")) == ["test_two()"]
        # A new field of a struct is one value more for the default constructor.
        answer = ask("set", "--all"; input = "struct Size <: Item\n    count::Int\n    height::Int\nend\n")
        @test "test_size()" in list_failed_tests(ask("test", "--all"))
    end
end

@testset "a running instance calls the constructors of its program" begin
    mktempdir() do folder
        with_new_server(folder) do send
            ask(command...; input = "") = read_json_answer(send(command...; input))
            @test ask("set", "main"; input = TYPE_PROGRAM)["code"] == 0
            @test ask("start", "main", "a")["code"] == 0
            show_value(code) = (answer = ask("evaluate", "a", code); (answer["code"], get(answer, "value", get(answer, "reason", ""))))
            @test first(show_value("types = Any[Label, Size]")) == 0
            @test show_value("make_item(types[1], \"b\")") == (0, "Label(\"b\")")
            @test show_value("make_item(types[2], 2.0)") == (0, "Size(2)")
            @test show_value("make_item(types[1], 1)") == (1, "no method changes a value of Int64 into String")
            @test ask("set", "main"; input = "function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test show_value("make_item(types[1], 1)") == (0, "Label(\"number 1\")")
            # The type of a value that only the run knows stays in a variable too.
            @test show_value("more = Any[typeof(make_item(types[1], 1))]") == (0, "Any[Label]")
            @test ask("set", "main"; input = "function Label(value::Bool)\n    return Label(string(\"flag \", value))\nend\n")["code"] == 0
            @test ask("update", "a")["code"] == 0
            @test show_value("more[1](true)") == (0, "Label(\"flag true\")")
            @test ask("stop", "a")["code"] == 0
        end
    end
end
