# A case that the repair of fault 83 (e913a68e7) does not cover. A function prints a list of the type `Vector{Union{Nothing,X}}`, and in `X` stands a tuple, also as the type of a
# field. Then an edit takes a type of the tuple away. `set` and `delete` end with "a fault in the server: the index 1 is outside, the number of elements is 0", and the edit is
# refused. A new branch with the same text has the error "there is no type MissingType". Without `Nothing` in the type of the list, the edit gives the error too. The search
# for an element without a value goes through `has_no_address` in compiler/Checker.gl only for a union with `Nothing`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/PrintOfUnionAfterEdit.jl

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
