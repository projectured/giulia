# A struct has a constructor inside it, which calls `new`, and a second constructor with only keywords, as in `Row(; size = 1)`. A function calls a type that only the run knows, as in `type(first)`.
# Julia gives the object. The edit names no error, but its answer has "a fault in the server: the machine code of Row(Int; ...::NamedTuple): the machine code has no function", and the test is blocked (fault 485).
#
#   julia --project test/runtests.jl test/adversarial/KeywordMethodBesideInner.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const KEYWORD_METHOD = "function Row(; size = 1)\n    return Row(size)\nend\n"
const INNER = "struct Row\n    x1::Int\n\n    function Row(x1::Int)\n        return new(x1)\n    end\nend\n"
const OPEN_CALLS = "function make_one(type, first)\n    return type(first)\nend\n\nfunction make_none(type)\n    return type()\nend\n\nfunction make_list(type, values...)\n    return type(values...)\nend\n\nfunction make_named(type)\n    return type(size = 3)\nend\n"

"The definitions of a program, its call, and the text of the value in Julia."
const CONSTRUCTORS = ["one value" => (INNER * KEYWORD_METHOD, "make_one(Row, 1)", "Row(1)"), "no value" => (INNER * KEYWORD_METHOD, "make_none(Row)", "Row(1)"),
    "a list of values" => (INNER * KEYWORD_METHOD, "make_list(Row, 2)", "Row(2)"), "a keyword" => (INNER * KEYWORD_METHOD, "make_named(Row)", "Row(3)"),
    "a field with an open type" => (replace(INNER, "Int" => "Any") * KEYWORD_METHOD, "make_one(Row, 1)", "Row(1)"),
    "a mutable struct" => ("mutable " * INNER * KEYWORD_METHOD, "make_one(Row, 1)", "Row(1)"),
    "no constructor inside" => ("struct Row\n    x1::Int\nend\n" * KEYWORD_METHOD, "make_one(Row, 1)", "Row(1)"),
    "a type parameter" => ("struct Row{T}\n    x1::T\n\n    function Row(x1::T) where {T}\n        return new{T}(x1)\n    end\nend\n" * KEYWORD_METHOD, "make_one(Row, 1)", "Row{Int64}(1)"),
    "no keyword method" => (INNER, "make_one(Row, 1)", "Row(1)"), "a call by the name" => (INNER * KEYWORD_METHOD, "Row(size = 3)", "Row(3)")]

@testset "$name" for (name, (definitions, call, result)) in CONSTRUCTORS
    text = "$definitions\n$OPEN_CALLS\nfunction test_row()\n    return string($call) == \"$result\"\nend\n"
    mktempdir() do folder
        with_new_server(folder) do send
            _, answer = send("set", "main"; input = text)
            _, tests = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
