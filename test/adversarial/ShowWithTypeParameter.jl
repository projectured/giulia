# An own `Base.show` or `Base.print` with a type parameter, and `string(value)` or `println(value)` with a value of an open type. The selection of a method with a type
# parameter for an open value is not in the language yet. But the edit gives no message, and then no test of the branch runs: "a fault in the server: the machine
# code of language print(IO, Any) or of a function after it: the machine code has no function". The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ShowWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an own show with a type parameter stops no other test" begin
    for name in ("show", "print")
        program = """
            struct Box{T}
                value::T
            end

            function Base.$name(io::IO, box::Box{T}) where {T}
                print(io, "box")
            end

            function write_text(value)
                return string(value)
            end

            function test_text()
                return write_text(1) == "1"
            end

            function test_sum()
                return 1 + 1 == 2
            end
            """
        mktempdir() do folder
            with_new_server(folder) do send
                send("set", "main"; input = program)
                _, answer = send("test", "main", "--all")
                @test !contains(answer, "a fault in the server")
                # `test_sum` prints nothing. `test_text` can be blocked by a message at `string(value)`.
                @test contains(answer, "\"passed\": 1") || contains(answer, "\"passed\": 2")
            end
        end
    end
end
