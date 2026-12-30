# An edit takes the type parameter of a method with a default value away: `get_size(x::T, size::Int = 1) where {T}` becomes `get_size(x, size::Int = 1)`, and a
# caller leaves the value out. An error in the new default value, in a later edit, or in another method of the function gives its message, as in a new branch with
# the same text (fault 65).

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method with a default value loses its type parameter, and $name" for (name, edits) in (
        ("the new default value has an error", ["function get_size(x, size::Int = missing_function())\n    return size\nend\n"]),
        ("the default value gets an error later", ["function get_size(x, size::Int = 1)\n    return size\nend\n", "function get_size(x, size::Int = missing_function())\n    return size\nend\n"]),
        ("another method has an error", ["function get_size(x, size::Int = 1)\n    return size\nend\n\nfunction get_size(x::Vector, size::Int = 1)\n    return missing_function()\nend\n"]))
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = """
                function get_size(x::T, size::Int = 1) where {T}
                    return size
                end

                function test_size()
                    return get_size([1]) == 1
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
            answer = ""
            for (index, edit) in enumerate(edits)
                _, answer = send("set", "main", "--from", string(index + 1), "--all"; input = edit)
            end
            @test !contains(answer, "a fault in the server")
            @test contains(answer, "there is no function or struct missing_function")
        end
    end
end
