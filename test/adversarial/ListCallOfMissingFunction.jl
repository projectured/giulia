# Fault 137, on the branch named-tuple-forms (9ca4283de), with keyword-lists. The call of a function that the program does not have gets no error in the edit when only the run knows the count of its
# list: `no_such(items...)` throws a `MethodError` in the run, which a `catch` takes. In Julia it throws an `UndefVarError`, and `no_such(1)` and `no_such((1, 2)...)` have the error "there is
# no function or struct no_such". So a wrong name, or a function that an edit deletes, stays without a message. With keywords from a value, the edit ends in "a fault in the server: the
# index 1 is outside, the number of elements is 0". The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ListCallOfMissingFunction.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call with a list names a function that the program does not have" begin
    calls = ["no_such(items...)", "no_such(1, items...)", "no_such(items...; width = 1)", "no_such(1; options...)", "no_such(; options...)", "no_such(items...; options...)", "no_such(; (width = 1,)...)"]
    mktempdir() do folder
        with_new_server(folder; errors = devnull) do send
            for (index, call) in enumerate(calls)
                @testset "$call" begin
                    send("branch", "case-$index", "main")
                    code, answer = send("set", "case-$index", "--all"; input = "function call_it(items::Vector{Int}, options::NamedTuple)\n    return $call\nend\n")
                    @test code == 0 && contains(answer, "there is no function or struct no_such")
                end
            end
            @testset "an edit deletes the called function" begin
                send("branch", "deleted", "main")
                code, answer = send("set", "deleted", "--all"; input = "function add_two(a, b)\n    return a + b\nend\n\nfunction call_it(items::Vector{Int})\n    return add_two(items...)\nend\n")
                @test code == 0 && contains(answer, "\"errors\": []")
                code, answer = send("delete", "deleted", "add_two(Any, Any)", "--all")
                @test code == 0 && !contains(answer, "\"errors\": []")
            end
        end
    end
end
