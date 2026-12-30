# Fault 122, on the branch dictionaries (977c77bf4). The language finds the struct `Pair` by its name: `a, b = value`, `(value..., 3)` and `for part in value` take its two
# fields. When only the run knows that the value is a pair, the test does not note that its result needs this name. So a test keeps "passed" after `rename Pair Couple`, although
# each new run stops with "a walk over the elements of a value of the type Couple{Int64, Int64} is not in the language yet". A new branch with the same text says that it stops.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/RenameOfPair.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a kept result after the struct Pair gets another name" begin
    start = "struct Pair{A,B}\n    first::A\n    second::B\nend\n\nfunction make()::Any\n    return Pair{Int,Int}(1, 2)\nend\n\n"
    uses = ["take apart" => "    a, b = make()\n    return a === 1 && b === 2\n",
            "splat" => "    return (make()..., 3)[1] === 1\n",
            "loop" => "    for part in make()\n        return part === 1\n    end\n    return false\n"]
    mktempdir() do folder
        with_new_server(folder) do send
            for (place, (name, body)) in enumerate(uses)
                @testset "$name" begin
                    branch = "edit-$place"
                    send("branch", branch, "main")
                    code, _ = send("set", branch, "--all"; input = start * "function test_use()\n" * body * "end\n")
                    @test code == 0
                    _, answer = send("test", branch, "--all")
                    @test contains(answer, "\"passed\": 1")
                    code, _ = send("rename", branch, "Pair", "Couple")
                    @test code == 0
                    _, answer = send("test", branch, "--all")
                    # A new run of the same program must have the result that the server kept.
                    _, repeated = send("test", branch, "--again", "--all")
                    @test !contains(repeated, "\"before\": \"passed\"")
                    @test contains(answer, "\"passed\": 0")
                end
            end
        end
    end
end
