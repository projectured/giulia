# A struct has a constructor inside it, which calls `new`, and a second constructor with only keywords, as in `Box(; size = 1)`. The program calls `Box()`, and it calls another type that only the
# run knows with a list of values, as in `type(values...)`. As in Julia, such an edit has no error and its tests pass, and so do three programs that have only a part of this (fault 500).
# Each edit has 10 s for its answer. Each program has a server of its own, because an edit without an answer would block the branches of the others.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const INNER_BOX = "struct Box\n    size::Int\n\n    function Box(size::Int)\n        return new(size)\n    end\nend\n"
const PLAIN_BOX = "struct Box\n    size::Int\nend\n"
const KEYWORD_BOX = "function Box(; size = 1)\n    return Box(size)\nend\n"
const OTHER_TYPE = "struct Row\n    size::Int\nend\n\nfunction make_any(type, values...)\n    return type(values...)\nend\n"
const BOX_TEST = "function test_box()\n    return string(Box()) == \"Box(1)\"\nend\n"
const ROW_TEST = "function test_row()\n    return string(make_any(Row, 1)) == \"Row(1)\"\nend\n"

"The definitions of a program, and how many of its tests pass in Julia. Only the first one has all four parts."
const PROGRAMS = ["all four parts" => ([INNER_BOX, KEYWORD_BOX, OTHER_TYPE, BOX_TEST, ROW_TEST], 2),
    "no constructor inside" => ([PLAIN_BOX, KEYWORD_BOX, OTHER_TYPE, BOX_TEST, ROW_TEST], 2),
    "a value in place of the keyword" => ([INNER_BOX, OTHER_TYPE, replace(BOX_TEST, "Box()" => "Box(1)"), ROW_TEST], 2),
    "no call with a list of values" => ([INNER_BOX, KEYWORD_BOX, BOX_TEST], 1)]

@testset "$name" for (name, (definitions, count)) in PROGRAMS
    mktempdir() do folder
        with_new_server(folder) do send
            # The first request also starts the server.
            @test send("set", "main"; input = "function get_one()\n    return 1\nend\n")[1] == 0
            answer = try
                last(send("set", "main"; input = join(definitions, "\n"), limit = 10))
            catch exception
                sprint(showerror, exception)
            end
            @test !contains(answer, "got no answer in time")
            if !contains(answer, "got no answer in time")
                @test contains(last(send("test", "main", "--all")), "\"passed\": $count")
            end
        end
    end
end
