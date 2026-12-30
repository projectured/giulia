# `typeof(value)` for a tuple in a value of an open type is not in the language yet. The run throws an `ErrorException` for it, so a `catch` of the program takes the exception,
# and the program goes on with a wrong value. Each other limit of the language ends the run, and no `catch` takes it. The test accepts both the right text and this end:
#
#   julia --project test/runtests.jl test/adversarial/TypeOfTupleStopsTheRun.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "no catch takes the stop at the type of a tuple" begin
    program = """
        function hide(value)::Any
            return value
        end

        function name_type(value)
            try
                return string(typeof(value))
            catch
                return "no type"
            end
        end

        function test_type()
            return name_type(hide((1, 2))) != "no type"
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "\"outcome\": \"failed\"")
        end
    end
end
