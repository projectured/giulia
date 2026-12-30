# Fault 150, on the branch named-tuple-forms (1337c2bc1). A call such as `Crate{String}(items...)`, with a list whose count only the run knows, ignores the type in the braces when a
# constructor takes any number of values:
#
# - With only `Crate{Int}(items...)`, the call `Crate{String}(items...)` runs the constructor of `Crate{Int}`. Julia throws a `MethodError`.
# - With one such constructor for `Int` and one for `String`, each of the two calls ends the run with "a list fits Crate{Int}(Vararg{Any}) and Crate{String}(Vararg{Any}), and none of them
#   accepts fewer types". Julia runs the constructor of the written type.
#
# A constructor with a fixed count of values is right, and also a call without a list. The test takes the result of Julia. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ListCallOfOtherType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the types in the braces of a constructor select also in a call with a list" begin
    program = """
        struct Crate{T}
            value::T
            count::Int
        end

        struct Shelf{T}
            value::T
            count::Int
        end

        function get_open(value)::Any
            return value
        end

        function Crate{Int}(items...)
            return Crate(0, length(items))
        end

        function Shelf{Int}(items...)
            return Shelf(0, length(items))
        end

        function Shelf{String}(items...)
            return Shelf("none", length(items))
        end

        function throws_method_error(items)
            try
                Crate{String}(items...)
            catch e
                return e isa MethodError
            end
            return false
        end

        function test_written_type()
            return Crate{Int}(get_open((1, 2, 3))...).count == 3
        end

        function test_other_type()
            return throws_method_error(get_open((1, 2, 3)))
        end

        function test_vector()
            return throws_method_error([1, 2, 3])
        end

        function test_two_types()
            return Shelf{Int}(get_open((1, 2, 3))...).value == 0 && Shelf{String}(get_open((1, 2, 3))...).value == "none"
        end

        function run_other_type()
            println(throws_method_error([1, 2, 3]))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for name in ("test_written_type()", "test_other_type()", "test_vector()", "test_two_types()")
                @testset "$name" begin
                    @test !contains(answer, "{\"test\": \"$name\"")
                end
            end
            @testset "an executable" begin
                file = joinpath(folder, "other")
                code, _ = send("build", "main", "run_other_type()", file)
                @test code == 0 && read(ignorestatus(`$file`), String) == "true\n"
            end
        end
    end
end
