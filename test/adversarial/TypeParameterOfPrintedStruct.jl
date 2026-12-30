# Fault 120. A struct gets a type parameter while a function prints a value of it. The command that brings the new struct ends with "a fault in the server: the index 1 is
# outside, the number of elements is 0", and the program stays as it was. So nobody can give type parameters to a struct that the program prints. The same edit is right when
# no function prints the struct. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/TypeParameterOfPrintedStruct.jl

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
