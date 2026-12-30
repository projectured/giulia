# Fault 177, found on a48176bf8 (the code of `main` cac7b0f92) and also on e31d615aa. A program calls a method with a type parameter only as a value, here by `apply(count_down, size)`, and the method
# calls itself without a written result type. The method has an error, but the program shows none, and its test ends with a fault of the server:
#
#   giulia set main --all       "errors": [], "blocked_count": 0
#   giulia test main            {"error": "a fault in the server: the machine code of called count_down(Any): the machine code: there is no code; …", "blocked": [{"test": "test_go()", "error_in": "called count_down(Any)"}]}
#
# Without the type parameter, or with a call by its name, `set` gives the error "count_down(Any) calls itself and has no written result type". The second case, a method with a type parameter that
# calls a method with an error, gives the same fault in the test, but `set` shows its error. In a larger program, `programs/count-177.gl`, `blocked_count` is 0 at first and 2 after an edit of another
# function, and the list of the errors stays empty.
# It is the fault that a new branch or a new server shows; the first branch can give the right cause for the same program. The cause is probably the one of fault 170.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/FunctionValueWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an error in a method with a type parameter that is called as a value" begin
    program(head, call, result) = """
        function apply(action, x)
            return action(x)
        end
        struct Holder
            action::Any
        end
        function fail(size)
            return missing_number
        end
        function count_down$head
            if size < 1
                return 1
            end
            return $result
        end
        function go(size::Int)::Int
            value = $call
            return 1
        end
        function test_go()
            return go(3) == 1
        end
        """
    small_edit = "function other()\n    return 1\nend\n"
    read_count(answer) = parse(Int, match(r"\"blocked_count\": (\d+)", answer)[1])
    for head in ("(size)", "(size::T) where {T}"), call in ("count_down(size)", "apply(count_down, size)", "Holder(count_down).action(size)")
        @testset "count_down$head, $call, $result" for (result, message) in ("count_down(size - 1)" => "calls itself and has no written result type", "fail(size)" => "missing_number")
            with_new_server(mktempdir()) do send
                answer = send("set", "main", "--all"; input = program(head, call, result))[2]
                @test contains(answer, message)
                send("branch", "other", "main")
                for branch in ("main", "other")
                    tests = send("test", branch, "--all")[2]
                    @test contains(tests, "test_go()") && contains(tests, "error_in")
                    @test !contains(tests, "a fault in the server")
                end
                @test read_count(send("set", "other", "--all"; input = small_edit)[2]) == read_count(answer)
            end
        end
    end
end
