# `hasmethod(f, Tuple{typeof(value)})` with a value of an open type, and a method of `f` with a type that does not exist, for example after an edit that deletes the
# struct. The edit shows "there is no type Circle". Then no test of the branch runs, also no test without the `hasmethod`: "a fault in the server: the machine code
# of … or of a function after it: the machine code has no function". `hash(value)` asks the same question about `==`, so it has the same result. The test fails until
# the repair:
#
#   julia --project test/runtests.jl test/adversarial/HasMethodBesideMissingType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method with a missing type stops no test that does not use it" begin
    shapes = """
        struct Square
            size::Int
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    question = """

        function area(circle::Circle)
            return 1
        end

        function has_area(value)
            return hasmethod(area, Tuple{typeof(value)})
        end

        function test_question()
            return !has_area(1)
        end
        """
    key = """

        function Base.:(==)(a::Circle, b::Circle)
            return true
        end

        function get_key(value)
            return hash(value)
        end

        function test_key()
            return get_key(1) == get_key(1)
        end
        """
    for program in (question, key)
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = shapes * program)
                _, answer = send("test", "main", "--all")
                @test !contains(answer, "a fault in the server")
                # `test_sum` uses no method of the program. The other test can be blocked by the error of the method.
                @test contains(answer, "\"passed\": 1") || contains(answer, "\"passed\": 2")
            end
        end
    end
end
