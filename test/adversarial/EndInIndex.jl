# An `end` in the index of a value that has no last index stops the compiler and not the run. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/EndInIndex.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method with type parameters that reads the last element stops the run for a struct, and the other tests have their results" begin
    program = """
        struct Point
            place::Int
        end

        function get_last(values::T) where {T}
            return values[end]
        end

        function test_array()
            return get_last([1, 2]) == 2
        end

        function test_point()
            try
                get_last(Point(1))
            catch exception
                return exception isa MethodError
            end
            return false
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = program)
            @test !contains(answer, "a fault in the server")
            # Julia throws the `MethodError` of `lastindex(::Point)`.
            code, answer = send("test", "main")
            @test (code, contains(answer, "\"passed\": 2")) == (0, true)
        end
    end
end
