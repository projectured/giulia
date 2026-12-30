# Fault 121. `nameof(typeof(exception))` for the exception of `Int(c)` with a character that is not UTF-8 gives `Base.InvalidCharError{Char}`, and stock Julia gives `InvalidCharError`. The text of the
# type itself, `string(typeof(exception))`, is `Base.InvalidCharError{Char}` in both. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/NameOfCharacterError.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "nameof of the type of an exception has no module and no braces" begin
    program = """
        function name_error(text)::String
            try
                return string(Int(text[1]))
            catch exception
                return string(nameof(typeof(exception)))
            end
        end

        function test_name()
            return name_error("\\xff") == "InvalidCharError"
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0
            @test contains(answer, "\"passed\": 1")
        end
    end
end
