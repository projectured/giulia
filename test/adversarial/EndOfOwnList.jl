# In a program of a store, an `end` in an index of an own list calls the own method of `lastindex`. The names of such a program have numbers, and a program from a
# text without a store has plain names, so this test needs a server.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an end in an index calls the own lastindex of a program in a store" begin
    list = """
        struct Steps <: AbstractVector{Int}
            last::Int
        end

        function Base.getindex(items::Steps, place::Int)
            return place * 10
        end

        function Base.lastindex(items::Steps)
            return items.last
        end

        function open_it(value)::Any
            return value
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = list)
            @test code == 0
            for (name, value) in ("known" => "Steps(3)[end]", "before the last" => "Steps(3)[end - 1] + 10", "open" => "open_it(Steps(3))[end]", "by its name" => "Steps(3)[lastindex(Steps(3))]")
                @testset "$name" begin
                    branch = replace(name, " " => "-")
                    send("branch", branch, "main")
                    send("set", branch, "--all"; input = "function test_last()\n    return $value == 30\nend\n")
                    _, answer = send("test", branch)
                    @test contains(answer, "\"passed\": 1")
                end
            end
        end
    end
end
