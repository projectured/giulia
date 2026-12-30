# A function with two methods as a value, such as `apply(area, square)`, and an edit that adds a third method of this function. The new method wins for the value, but the test does not run
# again. So `test` gives the old result, and `test --again` gives another one. A test stays green although it now fails. The direct call `area(value)` with a value of an
# open type is right, and so is a function with one method before the edit. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ResultKeptAfterNewMethod.jl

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
