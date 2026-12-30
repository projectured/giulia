# Faults 142 and 144, on the branch type-families (merged commit e1dea4f9b). `hasmethod` with a `Val` in the braces gives a wrong answer or ends the process:
#
# - 142: `hasmethod(f, Tuple{Val{:dark}, typeof(size)})` with a `size` whose type only the run knows ends the process with signal 11. No method of `f` needs a `Val`. An executable ends in
#   the same way.
# - 144: `hasmethod(f, Tuple{Val})` gives `false` for `f(::Val{K}) where {K}`, and Julia gives `true`, because the method takes each `Val`. The type of an open value beside it changes nothing.
#
# The test takes the result of Julia. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/HasmethodWithVal.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "hasmethod with a Val" begin
    program = """
        function get_open(value)::Any
            return value
        end

        function get_both(first, second)
            return "any"
        end

        function get_choice(::Val{K}, size::Int) where {K}
            return K
        end

        function get_name(::Val{K}) where {K}
            return K
        end

        function get_dark(::Val{:dark})
            return "dark"
        end

        function has_both(size)
            return hasmethod(get_both, Tuple{Val{:dark}, typeof(size)}) && hasmethod(get_both, Tuple{typeof(size), Val{3}})
        end

        function has_choice(size)
            return hasmethod(get_choice, Tuple{Val{:dark}, typeof(size)})
        end

        function has_each(size)
            return hasmethod(get_choice, Tuple{Val, typeof(size)})
        end

        function test_value_beside_open()
            return has_both(get_open(1)) && has_both(get_open("s"))
        end

        function test_value_of_parameter()
            return has_choice(get_open(1)) && !has_choice(get_open("s"))
        end

        function test_each_beside_open()
            return has_each(get_open(1)) && !has_each(get_open("s"))
        end

        function test_each()
            return hasmethod(get_name, Tuple{Val}) && !hasmethod(get_dark, Tuple{Val})
        end

        function run_choice()
            println(has_choice(get_open(1)), " ", has_choice(get_open("s")))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = program)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for name in ("test_value_beside_open()", "test_value_of_parameter()", "test_each_beside_open()", "test_each()")
                @testset "$name" begin
                    @test !contains(answer, "{\"test\": \"$name\"")
                end
            end
            @testset "an executable" begin
                file = joinpath(folder, "choice")
                code, _ = send("build", "main", "run_choice()", file)
                @test code == 0 && read(ignorestatus(`$file`), String) == "true false\n"
            end
        end
    end
end
