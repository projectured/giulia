# Fault 166, found on 353991409 and also there on 3e5588f5c. The message of an uncaught `FieldError` in an executable has room for 400 bytes of the name of the field. The cut can lie in the
# middle of a character, so the output is no valid UTF-8 text. A name with one byte more before the same characters gives a valid text. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CutTextInExecutable.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an executable cuts a long name between two characters" begin
    program = """
        struct Point
            x::Int
        end

        function read_field(point::Point, name::Symbol)::Any
            return getfield(point, name)
        end

        function make_name(first::String, count::Int)
            text = first
            for index in 1:count
                text = string(text, "é")
            end
            return Symbol(text)
        end

        function main_even()
            read_field(Point(1), make_name("", 300))
            return 0
        end

        function main_odd()
            read_field(Point(1), make_name("a", 300))
            return 0
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            @test send("set", "main", "--all"; input = program)[1] == 0
            for name in ("main_even", "main_odd")
                file = joinpath(folder, name)
                @test send("build", "main", "$name()", file)[1] == 0
                errors = IOBuffer()
                run(pipeline(ignorestatus(`$file`); stdout = devnull, stderr = errors))
                reason = String(take!(errors))
                @test contains(reason, "a value of Point has no field")
                @test isvalid(reason)
            end
        end
    end
end
