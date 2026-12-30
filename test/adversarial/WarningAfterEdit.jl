# Fault 51. The warnings of an exact code depend on the edits before. A branch gets a text in two steps, and a new branch gets the same text at once. Only the new branch has this warning:
#
#   first_step(Box): middle(T) with T = Box, line 2: last_step(T) with T = Pair2{Int}, line 1: there is no last_step(Pair2{Int}, Box); …
#
# Later edits do not bring it back. With the definitions of the same text in another order, only the edited branch has the warning. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/WarningAfterEdit.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const HEAD_OF_WARNING = """
    struct Box
        size::Int
    end

    struct Pair2{A}
        first::A
        size::Int
    end

    function first_step(x::Box)
        return middle(x)
    end
    """

const MIDDLE_BEFORE = """
    function middle(x::T) where {T}
        return 1
    end
    """

const MIDDLE_AFTER = """
    function last_step(x::T, y::Int = Box(2)) where {T}
        return 1
    end

    function middle(x::T) where {T}
        return last_step(Pair2(1, 2))
    end
    """

"The slots of the warnings in an answer, in the order of their names."
list_warned(answer) = contains(answer, "\"warnings\"") ? sort([found[1] for found in eachmatch(r"\"slot\": \"([^\"]*)\", \"line\"", split(answer, "\"warnings\"")[2])]) : String[]

@testset "the warnings after an edit are those of a new branch with the same text" begin
    mktempdir() do folder
        with_new_server(folder) do send
            send("branch", "edited", "main")
            code, _ = send("set", "edited"; input = HEAD_OF_WARNING * "\n" * MIDDLE_BEFORE)
            @test code == 0
            _, edited = send("set", "edited"; input = MIDDLE_AFTER)
            _, new = send("set", "main"; input = HEAD_OF_WARNING * "\n" * MIDDLE_AFTER)
            @test "middle(Any)" in list_warned(new)
            @test list_warned(edited) == list_warned(new)
        end
    end
end
