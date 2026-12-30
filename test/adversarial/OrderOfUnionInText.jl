# On add2cfc36 and on main. One text in 12 new branches of one store: the test passes in some branches and fails in the others. The print of a union names its members in the order of
# the long numbers of its structs, and these numbers are random. language.md promises "the order of their names". So a program can pass its tests on one computer, and fail after `load`
# on another one. The test fails until the order depends only on the program:
#
#   julia --project test/runtests.jl test/adversarial/OrderOfUnionInText.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const UNION_TEXT = """
    struct Alpha
        value::Int
    end

    struct Beta
        value::Int
    end

    function test_union()
        return string(Union{Alpha,Beta}) == "Union{Alpha, Beta}"
    end

    function test_list()
        return string(typeof(Union{Alpha,Beta}[])) == "Vector{Union{Alpha, Beta}}"
    end
    """

@testset "the text of a union depends only on the program" begin
    with_new_server(mktempdir()) do send
        answers = map(1:12) do index
            index > 1 && send("branch", "copy$index", "empty")
            branch = index == 1 ? "main" : "copy$index"
            index == 1 && send("branch", "empty", "main")
            @test send("set", branch, "--all"; input = UNION_TEXT)[1] == 0
            code, text = send("test", branch, "--all")
            return String(match(r"\"passed\": \d+", text).match)
        end
        @test answers == fill("\"passed\": 2", 12)
    end
end
