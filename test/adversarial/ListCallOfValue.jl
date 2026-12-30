# In a program of a store, a call of a value with a list, such as `f(items...)` where `f` is an argument, runs (fault 135). A program from a text without a store
# takes another way through the compiler, so this test needs a server.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a program in a store calls a value with the elements of a list" begin
    start = "function pass_pair(first, second)\n    return first * 10 + second\nend\n\n"
    # The last two have a list whose count only the run knows. An error that names this case is right too.
    cases = [
        "a tuple with a known count" => "function call(f, items::Tuple{Int,Int})\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, (1, 2)) == 12\nend\n",
        "a written tuple" => "function call(f)\n    return f((1, 2)...)\nend\n\nfunction test_call()\n    return call(pass_pair) == 12\nend\n",
        "a closure" => "function test_call()\n    add = (a, b) -> a * 10 + b\n    return add((1, 2)...) == 12\nend\n",
        "an array" => "function call(f, items::Vector{Int})\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, [1, 2]) == 12\nend\n",
        "an open list" => "function call(f, items)::Any\n    return f(items...)\nend\n\nfunction test_call()\n    return call(pass_pair, [1, 2]) == 12\nend\n",
    ]
    mktempdir() do folder
        with_new_server(folder; errors = devnull) do send
            for (index, (name, text)) in enumerate(cases)
                @testset "$name" begin
                    branch = "case-$index"
                    send("branch", branch, "main")
                    code, answer = send("set", branch, "--all"; input = start * text)
                    @test code == 0 && !contains(answer, "a fault in the server")
                    if contains(answer, "\"errors\": []")
                        _, answer = send("test", branch)
                        @test contains(answer, "\"passed\": 1")
                    else
                        @test index > 3 && contains(answer, "with a list whose count only the run knows is not in the language yet")
                    end
                end
            end
        end
    end
end
