# A stop inside an index with `end` in the exact code of a method with type parameters stops the check, and the edit is lost. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/StopInIndexWithEnd.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a value that no method can give inside an index with `end` stops the run and not the check" begin
    program = """
        function get_from_end(value::T) where {T}
            return [1, 2, 3][end - length(value)]
        end

        function test_array()
            return get_from_end([5]) == 2
        end

        function test_symbol()
            try
                get_from_end(:dark)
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
