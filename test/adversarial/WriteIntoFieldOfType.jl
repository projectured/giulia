# Fault 163. `kind.size = 1` for a value `kind` that is a type, such as `Int`, throws a `FieldError`. Stock Julia throws an `ErrorException`: "setfield! fields of Types should not be changed".
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/WriteIntoFieldOfType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a write into a field of a type throws the exception of Julia" begin
    program = """
        mutable struct Box
            size::Int
        end

        function open_it(value)::Any
            return value
        end

        function write_size(value)::String
            try
                value.size = 1
            catch exception
                return string(typeof(exception))
            end
            return "no exception"
        end

        function test_box()
            return write_size(open_it(Box(2))) == "no exception"
        end

        function test_type()
            return write_size(open_it(Int)) == "ErrorException"
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0
            @test contains(answer, "\"passed\": 2")
        end
    end
end
