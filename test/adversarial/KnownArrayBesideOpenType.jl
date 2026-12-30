# A call with an argument of an open type refuses a value with known types for an argument of a type with a free type parameter, such as `Vector`, `Vector{<:Real}` or
# `Pair{Int}`. The run throws a `MethodError`, which a `catch` takes, and stock Julia calls the method. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KnownArrayBesideOpenType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call with an open type and an array reaches the method with the type Vector" begin
    program = """
        struct Pair{K,V}
            key::K
            value::V
        end

        function open_value(value)::Any
            return value
        end

        function count_values(values::Vector, more::Int)
            return more + 2
        end

        function count_numbers(values::Vector{<:Real}, more::Int)
            return more + 2
        end

        function get_key(pair::Pair{Int}, more::Int)
            return pair.key + more
        end

        function test_known()
            return count_values([1, 2], 1) == 3
        end

        function test_array()
            return count_values([1, 2], open_value(1)) == 3
        end

        function test_array_with_limit()
            return count_numbers([1, 2], open_value(1)) == 3
        end

        function test_struct()
            return get_key(Pair(1, "a"), open_value(1)) == 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test !contains(answer, "\"line\"")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 4")
            @test !contains(answer, "MethodError")
        end
    end
end
