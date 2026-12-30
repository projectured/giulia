# A method with a type parameter calls itself and a second method, and the second method calls the first one with a struct that has a type parameter. Nothing has a written
# result type, so the edit must give the error "… calls itself … and none of them has a written result type". Two programs give no such error:
#
#   function first_step(x::T) where {T}         # fault 53: no error at all since 421ca9aa, and each test that calls the circle is blocked without a message
#       before = first_step(x)
#       return second_step(1)
#   end
#   function second_step(x::Int)
#       return first_step(Box(1))
#   end
#
# With `second_step(hide(1))` and `x::Any` (fault 50), the whole edit ends with "a fault in the server: the index 1 is outside, the number of elements is 0", and the branch
# keeps nothing of the text. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CircleWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a circle of methods with a type parameter gives an error, with $name" for (name, call, type) in
    (("a known value", "second_step(1)", "Int"), ("a value of an open type", "second_step(hide(1))", "Any"))
    program = """
        struct Box{A}
            value::A
        end

        function hide(value)::Any
            return value
        end

        function first_step(x::T) where {T}
            before = first_step(x)
            return $call
        end

        function second_step(x::$type)
            return first_step(Box(1))
        end

        function test_circle()
            second_step(1)
            return true
        end

        function test_sum()
            return 1 + 1 == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test !contains(answer, "a fault in the server")
            @test code == 0
            @test contains(answer, "calls itself")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 1")
        end
    end
end
