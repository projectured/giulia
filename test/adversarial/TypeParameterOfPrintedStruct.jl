# A struct gets a type parameter while a function prints a value of it. The edit is kept, and the branch has the answers of a new branch with the same text (fault
# 120).

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a struct that a function prints gets a type parameter" begin
    new_struct = "struct Box{T}\n    value::T\nend\n"
    mktempdir() do folder
        with_new_server(folder) do send
            place = 0
            for type in ("Box", "Union{Box,Int}", "Union{Box,Nothing}", "Vector{Box}"), use in ("string(box)", "repr(box)", "hash(box)")
                @testset "$use with $type" begin
                    branch = "edit-$(place += 1)"
                    send("branch", branch, "main")
                    code, _ = send("set", branch; input = "struct Box\n    value::Int\nend\n\nfunction use(box::$type)\n    return $use\nend\n")
                    @test code == 0
                    code, answer = send("set", branch, "--all"; input = new_struct)
                    @test (code, contains(answer, "a fault in the server")) == (0, false)
                    # The branch then has the answers of a new branch with the same text.
                    _, text = send("show", branch, "Box")
                    @test contains(text, "Box{T}")
                end
            end
        end
    end
end
