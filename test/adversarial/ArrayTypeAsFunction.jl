# `T(1)` with an array type for `T` makes an array, and stock Julia throws a `MethodError`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ArrayTypeAsFunction.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call of a type parameter with a number throws a MethodError when the type is that of an array" begin
    program = """
        function make_one(value::T) where {T}
            made = Any[]
            try
                push!(made, T(1))
            catch exception
                push!(made, exception isa MethodError)
            end
            return made[1]
        end

        function test_number()
            return make_one(2.5) === 1.0
        end

        function test_array()
            return make_one([5, 6]) === true
        end

        function test_array_of_texts()
            return make_one(["a"]) === true
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            code, answer = send("test", "main")
            @test (code, contains(answer, "\"passed\": 3")) == (0, true)
        end
    end
end
