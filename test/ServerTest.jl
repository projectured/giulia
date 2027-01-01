using Giulia: get_branch_state!, open_server, show_names, write_json

load_helpers("AddressState", "Example", "GitUse", "JuliaComparison", "NamedProgram", "OpenValueProgram", "RandomProgram", "ServerUse")

@testset "server" begin
    @testset "the commands give the table of the plan" begin
        mktempdir() do folder
            with_open_server(folder) do server, send
                "Edit a branch, test it, and compare what compiled and what ran."
                function check_row(branch, compiled, ran; failed = Set(), changes = [], input = replace(EXAMPLE, changes...))
                    isempty(input) || @test set_without_tests(server, branch, input)
                    exit_code, answer = send("test", branch)
                    @test exit_code == (isempty(failed) ? 0 : 1)
                    @test read_list(answer, "compiled") == Set(compiled)
                    @test read_list(answer, "ran") == ran
                    @test Set(match[1] for match in eachmatch(r"\"test\": \"([^\"]*)\"", answer)) == failed
                end
                make_branch(name, source = "main") = @test first(send("branch", name, source)) == 0
                functions = ["make_state()", "wrap(Int)", "advance(State)", values(TEST_NAMES)...]

                check_row("main", functions, get_tests("make_state", "wrap", "advance", "second_step"))                     # 1
                make_branch("comment")
                check_row("comment", [], Set(); changes = ["    if position" => "    # a comment\n    if position"])          # 2
                make_branch("agent-a")
                check_row("agent-a", ["wrap(Int)"], get_tests("wrap", "advance", "second_step"); changes = ["< 100" => "< 50"])  # 3
                make_branch("agent-b")
                check_row("agent-b", ["make_state()"], get_tests("make_state", "second_step"); changes = ["State(0, 2)" => "State(10, 2)"])  # 4
                make_branch("merged", "agent-a")
                exit_code, answer = send("merge", "agent-b", "merged")                                                      # 5
                @test exit_code == 0 && contains(answer, "\"tests\": {\"passed\": 4, \"problems\": [], \"blocked\": [], \"compiled_count\": 0, \"ran_count\": 1}")
                check_row("merged", [], Set(); input = "")
                check_row("agent-a", [], Set())                                                                             # 6
                make_branch("fault")
                check_row("fault", ["wrap(Int)"], get_tests("wrap", "advance", "second_step");
                          failed = get_tests("advance"), changes = ["< 100" => "< 5"])                                      # 7
                make_branch("new-function")
                check_row("new-function", [], Set(); input = "function double(x::Int)\n    return x * 2\nend\n")            # 8
                make_branch("new-field")
                check_row("new-field", ["make_state()", "advance(State)", "test_make_state()", "test_advance()", "test_second_step()"],
                          get_tests("make_state", "advance", "second_step");
                          changes = ["    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                                     "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)"])  # 9
                exit_code, text = send("show", "main")
                @test exit_code == 0 && text == "# program 2, groups: main.gl\n\n# group main.gl\n\n" * EXAMPLE
            end
            # A new server knows the results too.
            with_server_process(folder) do send
                @test send("test", "merged") == (0, "{\"passed\": 4, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []}\n")
                # A second server can not open the store, and the first one continues.
                @test_throws "database is locked" open_server(folder)
                @test first(send("test", "fault")) == 1
            end
            client = pipeline(`$(joinpath(folder, "giulia")) test main`; stderr = devnull)
            @test !success(client)
        end
    end

    # Both tests call `area` through `measure` with a value of the open type `Shape`. The new method changes the selection only for a `Box`.
    # The call selects in the same way with a keyword.
    @testset "a new method runs again only the tests whose selection it changes$given" for (keyword, given) in (("", ""), ("; scale::Int = 1", "; scale = 2"))
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function area(shape::Shape$keyword)
                return 0
            end
            function measure(shapes::Vector{Shape})
                total = 0
                for shape in shapes
                    total = total + area(shape$given)
                end
                return total
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return measure(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return measure(shapes) == 0
            end
            """
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", program)
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set(["test_boxes()", "test_circles()"])
                @test set_without_tests(server, "main", "function area(box::Box$keyword)\n    return 4\nend\n")
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set(["test_boxes()"])
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
            end
            # A new server finds the selections of the kept results in the store.
            with_server_process(folder) do send
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set()
            end
        end
    end

    @testset "a test runs again only when a field that it found by its name changes" begin
        mktempdir() do folder
            with_open_server(folder) do _, send
                @test first(send("set", "main"; input = FOUND_FIELD_PROGRAM)) == 0
                @test [arguments => send_tested_edit(send, arguments, input) for ((arguments, input), _) in FOUND_FIELD_EDITS] ==
                      [arguments => expected for ((arguments, _), expected) in FOUND_FIELD_EDITS]
            end
            # A new server finds what a kept result found by a name in the store.
            with_server_process(folder) do send
                @test send("test", "main") == (0, """{"passed": 3, "problems": [], "blocked": [], "compiled": [], "ran": []}\n""")
                @test send_tested_edit(send, MORE_FIELDS_EDIT, "") == (0, 1, ["test_box()"])
                @test contains(last(send("test", "main")), "\"reason\": \"Box has more than one field size\"")
            end
        end
    end

    # No code of a function has the abstract types above `Box`: the run reads them in the description of the type.
    @testset "a new supertype runs again only the tests that read the supertypes of the struct: $reader" for (reader, reads, outcome, first_difference) in
            (("isa", "return value isa Shape", "failed", "\"first_difference\": {\"call\": \"read_shape(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""),
             ("declares", "try\n    leave(value)\ncatch\n    return true\nend\nreturn false", "stopped", "\"first_difference\": {\"call\": \"leave(Box(2))\""),
             ("a selection", "return is_known(value)", "failed", "\"first_difference\": {\"call\": \"is_known(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""),
             ("hasmethod", "return hasmethod(name_shape, Tuple{typeof(value)})", "failed", "\"first_difference\": {\"call\": \"read_shape(Box(2))\", \"place\": \"result\", \"before\": \"true\", \"now\": \"false\""))
        program = """
            abstract type Shape <: Exception end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function throw_value(value::Exception)
                throw(value)
            end
            function leave(value::Exception)
                declares(throws(Shape))
                throw_value(value)
            end
            function is_known(value::Exception)
                return false
            end
            function is_known(shape::Shape)
                return true
            end
            function name_shape(shape::Shape)
                return "a shape"
            end
            function read_shape(value::Exception)
                $reads
            end
            function test_box()
                return read_shape(Box(2))
            end
            function test_circle()
                return read_shape(Circle(3))
            end
            """
        make_box(supertype) = "struct Box <: $supertype\n    size::Int\nend\n"
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", program)
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set(["test_box()", "test_circle()"])
                @test set_without_tests(server, "main", make_box("Exception"))
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set(["test_box()"])
                @test contains(answer, "\"test\": \"test_box()\", \"outcome\": \"$outcome\"") && !contains(answer, r"\"used\": \[[^\]]*\"type ")
                @test contains(last(send("explain", "main", "test_box()")), first_difference)
                @test set_without_tests(server, "main", make_box("Shape"))
            end
            # A new server finds the types of the kept results in the store.
            with_server_process(folder) do send
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set()
            end
        end
    end

    # The run process answers the `hasmethod` of both tests. The new method changes its answer only for a `Box`.
    @testset "a new method for the type of a tuple runs each test again whose selection it changes" begin
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", TUPLE_SELECTION_PROGRAM)
                @test contains(last(send("test", "main")), "\"passed\": $(length(TUPLE_SELECTIONS)), ")
                for (result, passed) in ((2, 1), (1, length(TUPLE_SELECTIONS)))
                    @test set_without_tests(server, "main", make_tuple_methods(result))
                    _, answer = send("test", "main")
                    @test contains(answer, "\"passed\": $passed, ") && read_list(answer, "ran") == CHANGED_TUPLE_TESTS
                end
            end
        end
    end

    @testset "a new method runs again only the tests whose hasmethod it changes" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function corner(circle::Circle)
                return 1
            end
            function count_corners(shapes::Vector{Shape})
                count = 0
                for shape in shapes
                    if hasmethod(corner, Tuple{typeof(shape)})
                        count = count + 1
                    end
                end
                return count
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return count_corners(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return count_corners(shapes) == 1
            end
            """
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", program)
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set(["test_boxes()", "test_circles()"])
                @test set_without_tests(server, "main", "function corner(box::Box)\n    return 4\nend\n")
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set(["test_boxes()"])
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
            end
            with_server_process(folder) do send
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set()
            end
        end
    end

    # The run process selects the method of the `invoke` of both tests for the type of the shape and for `Any`. A new method for a `Box` and an `Int`
    # changes nothing, and one for a `Box` and `Any` changes one test.
    @testset "a new method runs again only the tests whose invoke it changes" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct Circle <: Shape
                size::Int
            end
            function corner(circle::Shape, scale::Any)
                return 0
            end
            function corner(circle::Circle, scale::Any)
                return 1
            end
            function count_corners(shapes::Vector{Shape})
                count = 0
                for shape in shapes
                    count = count + invoke(corner, Tuple{typeof(shape), Any}, shape, 2)
                end
                return count
            end
            function test_boxes()
                shapes = Shape[]
                push!(shapes, Box(2))
                return count_corners(shapes) == 0
            end
            function test_circles()
                shapes = Shape[]
                push!(shapes, Circle(3))
                return count_corners(shapes) == 1
            end
            """
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", program)
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set(["test_boxes()", "test_circles()"])
                # The call selects for `Any` at the second place, so a method for an `Int` there does not take part.
                @test set_without_tests(server, "main", "function corner(box::Box, scale::Int)\n    return 4\nend\n")
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && isempty(read_list(answer, "ran"))
                @test set_without_tests(server, "main", "function corner(box::Box, scale::Any)\n    return 4\nend\n")
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set(["test_boxes()"])
                @test contains(answer, "\"test\": \"test_boxes()\", \"outcome\": \"failed\"")
            end
            with_server_process(folder) do send
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set()
            end
        end
    end

    @testset "an edit gives a warning for a call that fits two methods without a winner, and the program runs" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            function combine(a::Box, b::Shape)
                return 1
            end
            function combine(a::Shape, b::Box)
                return 2
            end
            function combine_all(a::Shape, b::Shape)
                return combine(a, b)
            end
            """
        warnings = """"blocked_count": 0, "warnings": [{"slot": "combine_all(Shape, Shape)", "line": 2, "message": "the call combine(Shape, Shape) fits """ *
                """combine(Box, Shape) and combine(Shape, Box) for values of the types (Box, Box), and none of them accepts fewer types, so the run stops """ *
                """for them; write a method for combine(Box, Box), or make one of them narrower"}]"""
        with_server() do server
            answer = ask_server(server, "set", "main"; input = program)
            @test answer.is_good && contains(sort_selection_names(answer.text), warnings)
            answer = ask_server(server, "set", "main"; input = "function other()\n    return 1\nend\n")
            @test answer.is_good && contains(sort_selection_names(answer.text), warnings)
            answer = ask_server(server, "set", "main"; input = "function combine(a::Box, b::Box)\n    return 3\nend\n")
            @test answer.is_good && !contains(answer.text, "warnings")
        end
    end

    # Without the method for a `Symbol`, `make_box` changes the value in its own code, so the first method of the program changes that code.
    @testset "a method of a struct runs again only the tests whose selection it changes" begin
        program = """
            struct Box
                size::Int
            end
            function Box(name::Symbol)
                return Box(0)
            end
            function make_box(value)
                return Box(value)
            end
            function test_number()
                return make_box(2).size == 2
            end
            function test_text()
                return make_box("2").size == 2
            end
            """
        method = "function Box(text::String)\n    return Box(ncodeunits(text) + 1)\nend\n"
        mktempdir() do folder
            with_open_server(folder) do server, send
                @test set_without_tests(server, "main", program)
                exit_code, answer = send("test", "main")
                @test exit_code == 1 && read_list(answer, "ran") == Set(["test_number()", "test_text()"])
                @test set_without_tests(server, "main", method)
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set(["test_text()"])
            end
            with_server_process(folder) do send
                exit_code, answer = send("test", "main")
                @test exit_code == 0 && read_list(answer, "ran") == Set()
            end
        end
    end

    @testset "the answers" begin
        with_server() do server
            function ask(arguments...; input = "")
                answer = ask_server(server, arguments...; input)
                return (answer.is_good, chomp(answer.text))
            end
            # A sum of a text and a number is an error in the caller, and `==` of them is `false`.
            @test first(ask("set", "main"; input = replace(EXAMPLE, "wrap(100) == 0" => "wrap(100) + 0 == 0")))
            @test ask("branch", "agent-a", "main") == (true, """{"branch": "agent-a", "program": 2}""")
            test_results = """"passed": 1, "problems": [], "blocked": [{"test": "test_advance()", "error_in": "advance(State)"}, """ *
                           """{"test": "test_second_step()", "error_in": "advance(State)"}, {"test": "test_wrap()", "error_in": "test_wrap()"}]"""
            @test ask("set", "agent-a"; input = "function wrap(position::Int)\n    return \"a\"\nend") ==
                (true, """{"program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "String"}, """ *
                       """"callers": ["advance(State)", "test_wrap()"]}], """ *
                       """"errors": [{"slot": "advance(State)", "line": 2, "message": "field position needs Int, wrap(Int) gives String"}, """ *
                       """{"slot": "test_wrap()", "line": 2, "message": "`+` needs two numbers, it gets String and Int"}], "blocked_count": 2, """ *
                       """"tests": {$test_results, "compiled_count": 0, "ran_count": 0}}""")
            @test ask("test", "agent-a") == (false, """{$test_results, "compiled": [], "ran": []}""")
            @test ask("show", "agent-a", "advance(State)") ==
                (true, """{"program": 3, "slot": "advance(State)", "group": "main.gl", "text": "function advance(state::State)\\n    return State(wrap(state.position + state.speed), state.speed)\\nend", """ *
                       """"result": null, "callers": ["test_advance()", "test_second_step()"], """ *
                       """"errors": [{"line": 2, "message": "field position needs Int, wrap(Int) gives String"}], "blocked_by": null}""")
            @test ask("show", "main", "State") ==
                (true, """{"program": 2, "slot": "State", "group": "main.gl", "text": "struct State\\n    position::Int\\n    speed::Int\\nend", "errors": [], "blocked_by": null}""")
            @test hide_numbers(last(ask("delete", "agent-a", "wrap"))) == string(
                       """{"program": 4, "changes": [{"slot": "wrapₙ(Int)", "change": "removed", "result": {"old": "String", "new": null}, """,
                       """"callers": ["advance(State)", "test_wrap()"]}], "errors": [{"slot": "advance(State)", "line": 2, "message": "wrapₙ was deleted"}, """,
                       """{"slot": "test_wrap()", "line": 2, "message": "wrapₙ was deleted"}], "blocked_count": 2, "tests": {$test_results, "compiled_count": 0, "ran_count": 0}}""")
            # Both branches change `wrap`. The merge stops, and its repeat gives the definition that holds.
            set_wrap(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    end\n    return 0\nend"
            ask("set", "main"; input = set_wrap(60))
            @test ask("merge", "agent-a", "main") == (false, """{"program": 5, "conflicts": [{"slot": "wrap(Int)", "part": "content", "from": null, "into": $(sprint(write_json, set_wrap(60)))}]}""")
            @test ask("merge", "agent-a", "main", "-"; input = set_wrap(70)) ==
                (true, """{"program": 6, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Int"}}], "errors": [], "blocked_count": 0, """ *
                       """"tests": {"passed": 4, "problems": [], "blocked": [], "compiled_count": 1, "ran_count": 3}}""")
            ask("merge", "main", "agent-a")
            @test ask("merge", "agent-a", "main", "-"; input = set_wrap(75)) ==
                (false, """{"error": "main has all edits of agent-a already, so there is no conflict to decide; `giulia set` and `giulia delete` change a definition"}""")
            ask("set", "agent-a"; input = set_wrap(80)), ask("set", "main"; input = set_wrap(90))
            @test first(ask("merge", "agent-a", "main", "wrap(Int)"))
            @test ask("show", "main", "wrap(Int)") == (false, """{"error": "the program has no wrap(Int)"}""")

            @test ask("set", "main"; input = "x = 1\ny = 2") ==
                (false, """{"errors": [{"line": 1, "message": "`x = 1`: the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro"}, """ *
                        """{"line": 2, "message": "`y = 2`: the top level holds only `struct`, `abstract type`, `primitive type`, `maintains`, `function`, `macro`, `const`, `keeps`, `precompile` and the call of a macro"}]}""")
            # An edit gives a function another type, and it adds a caller.
            caller = "function use_number()\n return number() + 1\nend\n"
            @test first(ask("set", "main"; input = "function number()\n return 1\nend"))
            @test contains(last(ask("set", "main"; input = caller * "function number()\n return true\nend")), """"callers": ["use_number()"]""")
            @test ask("test", "nobody") == (false, """{"error": "there is no branch nobody"}""")
            @test ask("tset", "main") == ask() == (false, chomp(Giulia.write_usage("giulia")))
            @test ask("set") == (false, chomp(Giulia.write_usage("set")))
        end
    end

    @testset "a test that ends in another way runs each time" begin
        with_server() do server
            test(text) = (set_without_tests(server, "main", text); ask_server(server, "test", "main"))
            text = "function f(x::Int)::Int\n return 0 - f(x + 1)\nend\nfunction test_stack()\n return f(1) == 1\nend\n"
            # The answer without the list of the calls that waited.
            test_alone(text) = replace(test(text).text, r"\"calls\": \[.*?\], \"more_calls\": \d+, " => "")
            expected = """{"passed": 0, "problems": [{"test": "test_stack()", "outcome": "stack_full", "signal": 0, "used": ["f(Int)", "test_stack()"]}], "blocked": [], """
            @test test_alone(text) == expected * """"compiled": ["f(Int)", "test_stack()"], "ran": ["test_stack()"]}\n"""
            @test test_alone(text) == expected * """"compiled": [], "ran": ["test_stack()"]}\n"""
            failing = "function test_stack()\n return false\nend"
            @test occursin("\"ran\": [\"test_stack()\"]", test(failing).text) && occursin("\"ran\": []", test(failing).text)
            # A test whose stack was full runs each time, also when it caught the exception and passed.
            for _ in 1:2
                answer = test(FULL_STACK_TESTS).text
                @test startswith(answer, """{"passed": 1, "problems": [{"test": "test_parser()", "outcome": "stack_full", "signal": 0, """)
                @test contains(answer, """"blocked": [], "runs_again": [{"test": "test_caught()", "reason": "its calls filled the whole stack"}], "compiled": [""")
                @test endswith(answer, "\"ran\": [\"test_caught()\", \"test_parser()\"]}\n")
            end
        end
        with_server() do server
            set_without_tests(server, "main", WEAK_REFERENCE_TESTS)
            answers = [ask_server(server, "test", "main").text for _ in 1:2]
            @test startswith(answers[1], "{\"passed\": 2, \"problems\": []") && endswith(answers[1], "\"ran\": [\"test_empty()\", \"test_held()\"]}\n")
            @test startswith(answers[2], "{\"passed\": 2, \"can_be_old_count\": 1, \"problems\": []") && endswith(answers[2], "\"ran\": []}\n")
        end
    end

    @testset "the result of a test that uses the memory of C can be old" begin
        with_server() do server
            set_without_tests(server, "main", C_MEMORY_PROGRAM)
            @test startswith(ask_server(server, "test", "main").text, "{\"passed\": 5, \"problems\": [], ")
            @test ask_server(server, "test", "main").text == C_MEMORY_ANSWER
        end
    end

    @testset "a fault in the server is an answer, and the server then starts from the store" begin
        with_server() do server
            mv(server.runtime_path, server.runtime_path * ".away")
            # The program is in the store before the tests run. So the edit holds, and the answer says what happened to the tests.
            answer = @test_logs (:error, "the tests after an edit gave a fault in the server") ask_server(server, "set", "main"; input = EXAMPLE)
            @test answer.is_good && contains(answer.text, """"blocked_count": 0, "tests": {"error": "a fault in the server: """)
            @test get_texts(server.store, "main") == get_texts(EXAMPLE)
            answer = @test_logs (:error, "a request gave a fault in the server: test main") ask_server(server, "test", "main")
            @test !answer.is_good && startswith(answer.text, """{"error": "a fault in the server: """)
            mv(server.runtime_path * ".away", server.runtime_path)
            @test ask_server(server, "test", "main").is_good
        end
    end

    @testset "a function without machine code takes the result only from the tests that reach it" begin
        with_server() do server
            write_program(value) = join(("function get_$name()\n    return $value\nend\nfunction test_$name()\n    return get_$name() > 0\nend\n" for name in ("bad", "good")), "\n")
            ask_server(server, "set", "main"; input = write_program(1))
            checked = get_checked_program(server.store, "main")
            find_key(checked, name) = checked.keys[only(slot for slot in keys(checked.checks) if show_names(checked, slot) == name)]
            # Another task makes the code of `get_bad` now, and LLVM gives it a fault.
            next = make_checked_program(Giulia.set_text(checked, write_program(2)).program)
            work = Giulia.CompileWork(find_key(next, "get_bad()"), () -> "", Base.Event(), Giulia.LlvmException("planted"))
            notify(work.done)
            server.store.compile_works[work.key] = work
            answer = @test_logs (:error, "the server could not make some machine code") ask_server(server, "set", "main"; input = write_program(2))
            fault = "\"error\": \"a fault in the server: the machine code of get_bad(): LlvmException: planted\", \"passed\": 1"
            blocked = "\"blocked\": [{\"test\": \"test_bad()\", \"error_in\": \"get_bad()\"}]"
            @test answer.is_good && contains(answer.text, "\"tests\": {$fault") && contains(answer.text, blocked)
            # A function that needs a section which Giulia does not take is no fault in the server.
            work.result = ErrorException("LLVM needs the section .data for it, which Giulia does not take")
            answer = @test_logs (:error, "the server could not make some machine code") ask_server(server, "test", "main")
            @test startswith(answer.text, "{\"error\": \"Giulia can not make the machine code of get_bad(): LLVM needs the section .data for it, which Giulia does not take\", \"passed\": 1")
            work.result = Giulia.LlvmException("planted")
            answer = @test_logs (:error, "the server could not make some machine code") ask_server(server, "test", "main")
            @test !answer.is_good && startswith(answer.text, "{$fault") && contains(answer.text, blocked) && contains(answer.text, "\"compiled\": [], \"ran\": []")
            delete!(server.store.compile_works, work.key)
            @test startswith(ask_server(server, "test", "main").text, "{\"passed\": 2, \"problems\": [], \"blocked\": [], \"compiled\": [\"get_bad()\"], \"ran\": [\"test_bad()\"]}")
        end
    end

    @testset "a fault in the answer of a request changes no branch" begin
        make_good(value) = "function good()\n    return $value\nend\n"
        mktempdir() do files
            with_server() do server
                git(files, "init", "-q", "-b", "main")
                ask(arguments...; input = "") = ask_server(server, arguments...; input)
                @test ask("set", "main"; input = "function bad()\n    return nothing_here()\nend\n" * make_good(1)).is_good
                ask("branch", "newer", "main"), ask("branch", "other", "main")
                @test ask("set", "newer"; input = make_good(2)).is_good && ask("set", "other"; input = "const LIMIT = 3\n").is_good
                ask("save", "newer", files), commit_folder(files)
                read_branches() = [ask("show", branch, "good").text for branch in ("main", "newer", "other")]
                branches = read_branches()
                requests = [("main", ["set", "main"], make_good(3)), ("main", ["load", files, "main"], ""), ("other", ["merge", "newer", "other"], ""),
                            ("main", ["merge", "newer", "main"], "")]
                for (branch, arguments, input) in requests
                    # The answer walks to the error of a blocked function. Here the definition with the error does not exist. The states are new, and that of the
                    # branch is the last one, so the check of a program that comes from it does not make the check of `bad` again.
                    empty!(server.branches)
                    for (; checked) in [get_branch_state!(server, name) for name in ("newer", branch)]
                        slot = only(slot for (slot, check) in checked.checks if !isempty(check.errors))
                        checked.checks[slot] = Giulia.FunctionCheck(nothing, [], [], "no slot", [], [], slot, true, nothing)
                    end
                    answer = @test_logs (:error, r"^a request gave a fault in the server: ") ask(arguments...; input)
                    @test !answer.is_good && startswith(answer.text, """{"error": "a fault in the server: """)
                    @test read_branches() == branches
                end
                @test all(((_, arguments, input),) -> ask(arguments...; input).is_good, requests[3:4])
            end
        end
    end

    @testset "the text of a program in another order gives the same program, and Julia can read it" begin
        random = MersenneTwister(9)
        for text in [EXAMPLE; [make_random_program(random) for _ in 1:50]]
            program = make_program(text)
            written = write_julia_program(program)
            @test get_texts(make_program(written)) == get_texts(program)
            @test Core.eval(Module(), Meta.parseall(written)) isa Any
        end
        circle = make_program("struct A\n b::B\nend\nstruct B\n a::A\nend")
        @test length(read_definitions(write_julia_program(circle))) == 2
    end

    @testset "JSON" begin
        @test sprint(write_json, (; a = [1, 2], b = nothing, c = true, d = (; e = "x"), f = String[])) == """{"a": [1, 2], "b": null, "c": true, "d": {"e": "x"}, "f": []}"""
        @test sprint(write_json, "é \" \\ \n \t \x01 \xff") == "\"é \\\" \\\\ \\n \\u0009 \\u0001 \\ufffd\""
    end
end
