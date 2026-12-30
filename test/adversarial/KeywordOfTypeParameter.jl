# A constructor with types in braces takes each number of values, and the type of a keyword is its type parameter: `Crate{T}(items...; more::T = 1) where {T}`. A
# call has a value whose type only the run knows, and leaves the keyword out (fault 151). The result is the one of Julia.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a keyword of a constructor has the type parameter as its type" begin
    program = """
        struct Crate{T}
            value::T
            count::Int
        end

        function get_open(value)::Any
            return value
        end

        function Crate{T}(items...; more::T = 1) where {T}
            return Crate(more, length(items) + 10)
        end

        function test_with_keyword()
            return Crate{Int}(get_open(1); more = 2).value == 2
        end

        function test_open_value()
            return Crate{Int}(get_open(1)).count == 11
        end

        function run_open_value()
            println(Crate{Int}(get_open(1)).count)
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0 && contains(answer, "\"errors\": []") && !contains(answer, "a fault in the server")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 2")
            @testset "an executable" begin
                file = joinpath(folder, "crate")
                code, _ = send("build", "main", "run_open_value()", file)
                @test code == 0 && read(ignorestatus(`$file`), String) == "11\n"
            end
        end
    end
end
