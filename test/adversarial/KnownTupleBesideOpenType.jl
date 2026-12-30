# A call with an argument of an open type refuses a tuple with known parts for an argument of the type `Tuple`. The run throws a `MethodError`, which a `catch` takes, and
# stock Julia calls the method. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KnownTupleBesideOpenType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call with an open type and a tuple with known parts reaches the method with the type Tuple" begin
    program = """
        abstract type Shape end

        struct Box <: Shape
            width::Int
        end

        struct Dot <: Shape
        end

        function find_shape(width::Int)::Shape
            if width > 0
                return Box(width)
            end
            return Dot()
        end

        function open_steps(steps)::Tuple
            return steps
        end

        function count_parts(steps::Tuple, others::Tuple)
            return length(steps) + length(others)
        end

        function count_parts(shape::Shape, others::Tuple)
            return length(others)
        end

        function test_open_first()
            return count_parts(open_steps((1, 2)), (3,)) == 3
        end

        function test_open_second()
            return count_parts((1, 2), open_steps((3,))) == 3
        end

        function test_shape()
            return count_parts(find_shape(1), (1, "a")) == 2
        end

        function test_both_open()
            return count_parts(open_steps((1, 2)), open_steps((3,))) == 3
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 4")
            @test !contains(answer, "MethodError")
        end
    end
end
