# A space or a tab before the first line `# group motion.gl` of a text. `set` ends with the exit code 0 and without an error, and it stores nothing of the text:
#
#   printf ' # group motion.gl\n\nfunction double(x::Int)\n    return 2 * x\nend\n' | giulia set main
#   {"program": 1, "changes": [], "errors": [], …}
#
# The server must store the definitions, or refuse the text. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/IndentedGroupLine.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a text whose first group line has a space in front is stored or refused" begin
    text = """
        # group motion.gl

        function double(x::Int)
            return 2 * x
        end

        function test_double()
            return double(2) == 4
        end
        """
    indent(text, space) = join((isempty(line) ? line : space * line for line in split(text, '\n')), '\n')
    texts = ("no space" => text, "a space" => " " * text, "a tab" => "\t" * text, "an empty line and a space" => "\n " * text, "each line has four spaces" => indent(text, "    "))
    mktempdir() do folder
        with_new_server(folder) do send
            for (index, (what, input)) in enumerate(texts), option in ((), ("--whole",))
                @testset "$what $(join(option))" begin
                    branch = "case-$index-$(length(option))"
                    send("branch", branch, "main")
                    code, answer = send("set", branch, option...; input)
                    is_stored = contains(send("show", branch)[2], "function double")
                    # A good answer without the definition is a lost edit.
                    @test is_stored == (code == 0)
                    @test is_stored || contains(answer, "error")
                end
            end
        end
    end
end
