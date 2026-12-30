# Fault 67, on main c15bc21c8 and in general-codes f8b02e04f. A call gives a keyword and has a value of an abstract type. The two methods that the call can select do not have the
# keyword: `describe(shape::Circle)` and `describe(value, size::Int = 1)`. A third method, `describe(text::String, size::Int = 1; scale::Int = 3)`, has it, but this call can not
# select that method. The test is blocked by `describe(Circle; scale::Int)`, and the list `errors` is empty, so no message names the cause. Without the third method, the message is
# "describe(Any) has no keyword scale; describe(Circle) has no keyword scale". Stock Julia throws a `MethodError`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KeywordOfAnotherMethod.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call gives a keyword that only another method has, and $name" for (name, call, function_text) in (
        ("the test calls it", "describe(open_shape(Square(1)); scale = 4)", ""),
        ("the value is of the first method", "describe(open_shape(Circle(1)); scale = 4)", ""),
        ("a function calls it", "call_it(Square(1))", "function call_it(shape::Shape)\n    return describe(shape; scale = 4)\nend\n"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = """
                abstract type Shape end

                struct Circle <: Shape
                    size::Int
                end

                struct Square <: Shape
                    size::Int
                end

                function open_shape(shape)::Shape
                    return shape
                end

                function describe(shape::Circle)
                    return "circle"
                end

                function describe(value, size::Int = 1)
                    return "value"
                end

                function describe(text::String, size::Int = 1; scale::Int = 3)
                    return "text"
                end

                """ * function_text * """

                function test_call()
                    return $call == "value"
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            has_message = !contains(answer, "\"errors\": []")
            is_blocked = !contains(tests, "\"blocked\": []")
            # A blocked test has a message that names the cause. A test that runs stops with a `MethodError`.
            @test has_message == is_blocked
            @test contains(answer, "has no keyword scale") || contains(tests, "MethodError")
        end
    end
end
