# A function with two methods is a value, as in `apply(area, square)`, and an edit adds a third method that wins for the value. The tests that call the function as a
# value run again, so `test` and `test --again` give the same result.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a new method runs the tests again that call the function as a value" begin
    program = """
        abstract type Shape end

        struct Square <: Shape
            size::Int
        end

        struct Circle <: Shape
            size::Int
        end

        function area(shape::Shape)
            return 1
        end

        function area(circle::Circle)
            return 1
        end

        function apply(action, value)
            return action(value)
        end

        function get_open(value)::Any
            return value
        end

        function test_value()
            return apply(area, Square(1)) == 1
        end

        function test_direct()
            return area(get_open(Square(1))) == 1
        end
        """
    new_method = """
        function area(square::Square)
            return 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 2")
            send("set", "main"; input = new_method)
            # Both calls select the new method now, so both tests fail.
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 0")
            _, answer = send("test", "main", "--again", "--all")
            @test contains(answer, "\"changed\": []")
        end
    end
end
