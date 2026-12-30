# `show` as a value, as in `sprint(show, label)`, and a program that has an own `Base.show` for another type. When an edit adds the own `Base.show` of the type of
# `label`, the tests that print it do not run again. So `test` gives the old result, and `test --again` gives another one. A test stays green although it now stops.
# Without the first own `show`, and with `print` as the value, the tests run again. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ResultKeptAfterNewShow.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a new own show runs the tests again that use show as a value" begin
    program = """
        struct Label
            name::String
        end

        struct Other
            size::Int
        end

        function Base.show(io::IO, other::Other)
            print(io, "other")
        end

        function write_text(action, value)
            io = IOBuffer()
            action(io, value)
            return String(Base.take!(io))
        end

        function test_text()
            return write_text(show, Label("a")) != "<a>"
        end
        """
    show_of_label = """
        function Base.show(io::IO, label::Label)
            print(io, "<", label.name, ">")
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 1")
            send("set", "main"; input = show_of_label)
            # The text of the label is now `<a>`, so the test fails.
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 0")
            # A new run of the test gives the result that is kept.
            _, answer = send("test", "main", "--again", "--all")
            @test contains(answer, "\"passed\": 0")
            @test contains(answer, "\"changed\": []")
        end
    end
end
