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

# A program can have many types as values that it never calls. Their constructors are no part of the program before it calls a type that only the run knows.
@testset "an error in a constructor counts for a type as a value only when the program calls such a type, in both servers" begin
    with_both_servers() do ask
        set(text) = ask("set"; input = text)
        answer = set("""
            struct Label
                text::String
            end
            function Label(value::Int)
                return Label(string("number ", missing_value))
            end
            function is_label(type)
                return type === Label
            end
            function test_type()
                return is_label(Label)
            end
            """)
        @test contains(answer, "\"errors\": [{\"slot\": \"Label(Int)\"") && contains(answer, "\"passed\": 1, \"problems\": [], \"blocked\": []")
        answer = set("function make_item(type, value)\n    return type(value)\nend\nfunction test_item()\n    return make_item(Label, \"a\") == Label(\"a\")\nend\n")
        @test contains(answer, "{\"test\": \"test_item()\", \"error_in\": \"Label(Int)\"}")
        answer = set("function Label(value::Int)\n    return Label(string(\"number \", value))\nend\n")
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 2")
    end
    # The code for each `T` can not know that `Queue{T}(size)` never calls the second method, so the two methods wait for the result type of each other.
    with_both_servers() do ask
        set(text) = ask("set"; input = text)
        method(result) = "function Queue{T}(first::T, size::Int = 4)$result where {T}\n    queue = Queue{T}(size)\n    push!(queue.values, first)\n    return queue\nend\n"
        answer = set("""
            mutable struct Queue{T}
                values::Vector{T}
                size::Int
            end
            function Queue{T}(size::Int) where {T}
                return Queue{T}(T[], size)
            end
            $(method(""))
            function test_queue()
                kind = Queue
                return kind === Queue && Queue{String}("a").size == 4
            end
            """)
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 1")
        answer = set("""
            function fill_braces(kind, part, value)
                return kind{part}(value)
            end
            function test_filled()
                return fill_braces(Queue, String, "a").values == ["a"]
            end
            """)
        @test contains(answer, "for a call that selects in the run: ") && contains(answer, "none of them has a written result type")
        answer = set(method("::Queue{T}"))
        @test contains(answer, "\"errors\": [], \"blocked_count\": 0") && contains(answer, "\"passed\": 2")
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

# An answer about a constructor that nothing calls costs time in each edit, and it can name a caller that the program does not have.
@testset "the store has no answer about the constructors of a type as a value until the program calls such a type" begin
    folder = mktempdir()
    with_new_server(folder) do send
        set(text) = last(send("set", "main"; input = text))
        list_blocks() = [String(name) for (name,) in run_store_query(folder, """SELECT DISTINCT text FROM states JOIN texts ON number = question / 64
                                                                                WHERE question % 64 = ? AND text LIKE 'calls %' AND text NOT LIKE 'calls of %'""", Giulia.CompilerInJulia.ASK_CODE)]
        answer = set("struct Label\n    text::String\nend\nfunction is_label(type)\n    return type === Label\nend\nfunction test_type()\n    return is_label(Label)\nend\n")
        @test contains(answer, "\"passed\": 1") && list_blocks() == []
        # The edit brings the first call, and the definition that has the type as a value is another one.
        answer = set("function make_item(type, value)\n    return type(value)\nend\n")
        @test contains(answer, "\"errors\": []") && length(list_blocks()) == 1
        # The type of an open value can be each type with a description.
        answer = set("function copy_item(item)\n    return typeof(item)(item.text)\nend\nfunction test_copy()\n    return copy_item(Label(\"a\")) == Label(\"a\")\nend\n")
        @test contains(answer, "\"passed\": 2") && length(list_blocks()) > 1
    end
end
