# Fault 174, found on cf8b0b2e8 and also there on a48176bf8 and in a store of 2026-12-25. After an edit, `blocked_count` counts functions that nothing calls any more:
#
#   the first program      "blocked_count": 1
#   after the edit         "blocked_count": 1
#   a new branch           "blocked_count": 0     with the same text
#
# `f0(Int)` and `apply(f0, Int)` call each other. The edit of `f2` removes the last call of this pair from outside, and the pair still counts. The errors and the blocked tests are right.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/CountOfBlockedFunctions.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an edit counts only the blocked functions that the program still has" begin
    kept = """
        function apply(action, x)
        end
        function f0(d::T)::T where {T}
            if d > 2
                v = apply(f0, d - 1)
            end
            return f4(d - 1) + 1
        end
        function f4(d)::Int
            v = string((f5(d - 1), 1)[1])
            return d
        end
        """
    caller = "function f2(d::Int)\n    v = string(apply(y -> f0(y), d - 1))\nend\n"
    edited = "function f2(d::Int)::Int\n    return 2\nend\n"
    read_count(answer) = parse(Int, match(r"\"blocked_count\": (\d+)", answer)[1])
    with_new_server(mktempdir()) do send
        send("branch", "other", "main")
        @test read_count(send("set", "main", "--all"; input = kept * caller)[2]) == 1
        after_edit = read_count(send("set", "main", "--all"; input = edited)[2])
        @test after_edit == read_count(send("set", "other", "--all"; input = kept * edited)[2])
    end
end
