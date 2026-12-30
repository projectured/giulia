# A call gives a keyword and has a value of an abstract type. The two methods that the call can select do not have the keyword, and a third method of the function
# has it. A message names the cause, or the run throws a `MethodError` as Julia does. A test that is blocked by an error that no list has is a fault (fault 67).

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
