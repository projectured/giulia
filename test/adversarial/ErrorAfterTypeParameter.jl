# Fault 65, on main c15bc21c8 and in general-codes 11cc3b740. A method with a type parameter and a default value has a caller that leaves the value out. An edit takes the
# type parameter away: `get_size(x::T, size::Int = 1) where {T}` becomes `get_size(x, size::Int = 1)`. If the new default value has an error, then `set` ends with
# "a fault in the server: the index 1 is outside, the number of elements is 0", and the edit is refused. The same occurs when the error comes with a later edit. On main, an
# error in another method of the function is enough. A new branch with the same text gives the message of the error. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ErrorAfterTypeParameter.jl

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
