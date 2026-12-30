# `isequal(a, b)` of two values of open types calls the own `==` of the program. When this method has a written result type, `::Bool`, and an error in its body, no test of the
# branch runs: "a fault in the server: the machine code of … has no function". Only the tests that call `isequal` must be blocked, with the name of the method, as they are for
# the same method without a written result type. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/EqualityWithResultTypeAndError.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

make_equality(body) = "function Base.:(==)(a::Name, b::Name)::Bool\n    return $body\nend\n"

@testset "an error in an own == with a written result type blocks only the tests that reach it" begin
    program = """

        struct Name
            text::String
        end

        function open_value(value)::Any
            return value
        end

        function test_same()
            return isequal(open_value(Name("a")), open_value(Name("a")))
        end

        function test_same_number()
            return isequal(open_value(1), open_value(1))
        end

        function test_same_array()
            return isequal(Any[1], Any[1])
        end

        function test_same_value()
            action = open_value(isequal)::Function
            return action(open_value(1), open_value(1))::Bool
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = make_equality("a.word == b.text") * program)
            @test contains(answer, "Name has no field word")
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "\"passed\": 1")
            @test contains(answer, "\"error_in\": \"==(Name, Name)\"")
            # The repair of the method lets each test run.
            send("set", "main"; input = make_equality("a.text == b.text"))
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 5")
            # A new error after the tests ran.
            send("set", "main"; input = make_equality("find_word(a) == b.text"))
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "\"passed\": 1")
        end
    end
end
