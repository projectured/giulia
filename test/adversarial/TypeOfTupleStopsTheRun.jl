# `typeof(value)` for a tuple in a value of an open type gives the type of stock Julia, or it ends the run in a way that no `catch` takes. An exception for a limit
# of the language would let the program go on with a wrong value.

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
