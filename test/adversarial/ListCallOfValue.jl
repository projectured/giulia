# Fault 135, on the branch named-tuple-forms (9ca4283de), with keyword-lists. In a server, each text with the call of a value with a list, such as `f(items...)` where `f` is an argument, ends in
# "a fault in the server: the index 0 is outside, the number of elements is 858", so no such text goes into a program. The node of this call has the name 0, and compiler/Use.gl asks
# `has_braces(names, node.name)` for it. A program from a text without a store does not come to this place, so the tests of the compiler pass. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ListCallOfValue.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a program in a store calls a value with the elements of a list" begin
    start = "function pass_pair(first, second)\n    return first * 10 + second\nend\n\n"
    # The last two have a list whose count only the run knows. The language gives an error for them now, which names this case.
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
