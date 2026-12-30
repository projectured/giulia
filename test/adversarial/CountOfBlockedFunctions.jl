# After an edit, `blocked_count` counts only the functions that the program still needs (fault 174). In the program, `f0(Int)` and `apply(f0, Int)` call each other,
# and the edit of `f2` removes the last call of this pair from outside. The count is then the one of a new branch with the same text.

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
