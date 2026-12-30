# A program calls a method with a type parameter only as a value, here by `apply(count_down, size)`, and the method has an error: it calls itself without a written
# result type, or it calls a method with an error. The answer of `set` or of the test names this error, and gives no fault of the server (fault 177). A new branch
# and a new server matter here, because a branch with older answers can give the right cause for the same program.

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
