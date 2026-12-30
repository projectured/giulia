# A function prints a list of the type `Vector{Union{Nothing,X}}`, and in `X` stands a tuple, also as the type of a field. Then an edit takes a type of the tuple
# away. The edit is kept and has the error "there is no type MissingType", as in a new branch with the same text.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a function prints a list of $element, and $name" for element in ("Tuple{Item,Int}", "Union{Nothing,Tuple{Item,Int}}", "Holder", "Union{Nothing,Holder}"),
        (name, command, edit, message) in (
            ("Item goes away", ["delete", "main", "--from", "2", "Item", "--all"], "", "was deleted"),
            ("Item gets a tuple with an unknown type", ["set", "main", "--from", "2", "--all"], "struct Item\n    size::Tuple{MissingType,Int}\nend\n", "no type MissingType"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = """
                struct Item
                    size::Int
                end

                struct Holder
                    part::Tuple{Item,Int}
                end

                function get_text(items::Vector{$element})
                    return string(items)
                end

                function test_text()
                    return get_text(Vector{$element}(undef, 0)) != ""
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
            _, answer = send(command...; input = edit)
            @test !contains(answer, "a fault in the server")
            @test contains(answer, message)
            @test contains(answer, "\"program\": 3")
        end
    end
end
