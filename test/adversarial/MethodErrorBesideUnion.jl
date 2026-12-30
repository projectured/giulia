# Two methods fit an open value and neither accepts fewer types, such as `Union{Int,Nothing}` and `Integer`. Stock Julia finds a winner for such a pair and calls it. Giulia
# has no winner, which is a limit of today, so the known call `get_kind(1)` is an error. But the open call throws a `MethodError`, and a `catch` takes it. So the program
# goes on with another result than in Julia. A run that ends here must end in a way that no `catch` takes, as at each other place where only Julia has a method.
# The pair of `add_part` has no winner in Julia either, so its `MethodError` is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/MethodErrorBesideUnion.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a catch takes no MethodError where stock Julia finds a winner between a union and another type" begin
    program = """
        abstract type Shape end

        struct Circle <: Shape
            size::Int
        end

        function open_value(value)::Any
            return value
        end

        function get_kind(value::Union{Int,Nothing})
            return 1
        end

        function get_kind(value::Integer)
            return 2
        end

        function get_form(value::Union{Circle,Nothing})
            return 1
        end

        function get_form(value::Shape)
            return 2
        end

        function add_part(first::Int, second)
            return 1
        end

        function add_part(first, second::Int)
            return 2
        end

        function test_number()
            result = 0
            try
                result = get_kind(open_value(1))::Int
            catch
                result = 3
            end
            return result == 1
        end

        function test_struct()
            result = 0
            try
                result = get_form(open_value(Circle(1)))::Int
            catch
                result = 3
            end
            return result == 1
        end

        function test_no_winner()
            result = 0
            try
                result = add_part(open_value(1), open_value(1))::Int
            catch e
                e isa MethodError || rethrow()
                result = 3
            end
            return result == 3
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test code == 0
            _, answer = send("test", "main", "--all")
            for test in ("test_number", "test_struct")
                @test (test, contains(answer, "\"test\": \"$(test)()\", \"outcome\": \"failed\"")) == (test, false)
            end
            @test !contains(answer, "\"test\": \"test_no_winner()\"")
        end
    end
end
