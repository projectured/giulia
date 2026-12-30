# The call of a function that the program does not have gives an error of the edit, also when only the run knows the count of its list, `no_such(items...)`, and when
# the keywords come from a value (fault 137). So a wrong name, or a function that an edit deletes, never stays without a message.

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
