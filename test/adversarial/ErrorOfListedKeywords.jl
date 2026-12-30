# Fault 136, on the branch named-tuple-forms (9ca4283de), with keyword-lists. In a server, each edit that must get an error at a call with keywords from a value, such as `draw("a"; options...)`, ends in
# "a fault in the server: the index 1 is outside, the number of elements is 0": for a keyword that the method does not have, for a value of another type, for a function that the program does
# not have, and for a method that calls itself with `options...` and has no written result type. The same errors at a call with a list of values have their messages. A program from a text
# without a store has the messages too, so the tests of the compiler pass. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ErrorOfListedKeywords.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an edit with an error at a call with keywords from a value" begin
    start = "function draw(text::String; size::Int = 12)\n    return string(text, size)\nend\n\n"
    # The last value is a part of the message. An empty one asks only for an error.
    cases = [
        ("a keyword that the method does not have", "function show_it()\n    return draw(\"a\"; (width = 5,)...)\nend\n", "width"),
        ("a value of another type", "function show_it()\n    return draw(\"a\"; (size = \"b\",)...)\nend\n", "size"),
        ("a function that is not there", "function show_it(options::NamedTuple)\n    return no_such(1; options...)\nend\n", "there is no function or struct no_such"),
        ("a call of itself", "function count_down(number::Int; options...)\n    if number == 0\n        return length(options)\n    end\n    return count_down(number - 1; options...)\nend\n", "written result type"),
        ("a call with other values", "function show_it(options::NamedTuple)\n    return draw(1; options...)\nend\n", ""),
    ]
    mktempdir() do folder
        with_new_server(folder; errors = devnull) do send
            for (index, (name, text, message)) in enumerate(cases)
                @testset "$name" begin
                    send("branch", "case-$index", "main")
                    code, answer = send("set", "case-$index", "--all"; input = start * text)
                    @test code == 0 && !contains(answer, "a fault in the server")
                    @test contains(answer, "\"slot\"") && !contains(answer, "\"errors\": []") && contains(answer, message)
                end
            end
        end
    end
end
