# Fault 151, on the branch named-tuple-forms (1337c2bc1). A constructor with types in braces takes each number of values, and the type of a keyword is its type parameter:
# `Crate{T}(items...; more::T = 1) where {T}`. A call with a value whose type only the run knows, and without the keyword, gives "a fault in the server: the machine code of methods
# Crate{#1}(Any, Any): the machine code has no function". A `build` ends with the same error. With `more::Int` or with the keyword in the call, the result is right. The test takes the
# result of Julia. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KeywordOfTypeParameter.jl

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
