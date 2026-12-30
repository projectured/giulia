# Fault 83, on main a383cbb46 and on type-questions-with-general-codes b9542ddc8. A function prints a list of the type `Vector{Item}`, with `print`, `string`, `repr` or `show`.
# Then an edit takes the struct `Item` away, or gives it a field whose type does not exist. `set` and `delete` end with "a fault in the server: the index 1 is outside, the
# number of elements is 0", and the edit is refused. A new branch with the text without the struct has no such fault. Without the print, or with `list == list`, `hash(list)`
# or `string(Item(1))` in its place, the edit gives the message too. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/PrintOfListAfterDelete.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a function prints a list of a struct, and $name" for (name, command, edit, message) in (
        ("the struct goes away", ["delete", "main", "--from", "2", "Item", "--all"], "", "was deleted"),
        ("the struct gets a field with an unknown type", ["set", "main", "--from", "2", "--all"], "struct Item\n    size::MissingType\nend\n", "MissingType"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, first_answer = send("set", "main"; input = """
                struct Item
                    size::Int
                end

                function get_text(items::Vector{Item})
                    return string(items)
                end

                function test_text()
                    return get_text([Item(1)]) == "Item[Item(1)]"
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
            code, answer = isempty(edit) ? send(command...) : send(command...; input = edit)
            @test !contains(answer, "a fault in the server")
            @test contains(answer, message)
            @test contains(answer, "\"program\": 3")
        end
    end
end
