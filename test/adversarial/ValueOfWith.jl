# A value of a `with` that does not fit in the exact code of a method with type parameters stops the check, and the edit is lost. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ValueOfWith.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a value of a `with` that no method can give stops the run and not the check" begin
    program = """
        const DEPTH = ScopedValue(0)

        function run_deeper(values::T) where {T}
            return with(() -> DEPTH[], DEPTH => values[1])
        end

        function test_array()
            return run_deeper([5, 2]) == 5
        end

        function test_nothing()
            try
                run_deeper(nothing)
            catch exception
                return exception isa MethodError
            end
            return false
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            # The program is right, also in stock Julia, so the store takes it.
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "a fault in the server")) == (0, false)
            code, answer = send("test", "main")
            @test (code, contains(answer, "\"passed\": 2")) == (0, true)
        end
    end
end
