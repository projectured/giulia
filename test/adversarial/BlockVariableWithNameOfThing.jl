# Fault 346, on `main` 5e06518f8. A variable that exists only in a block has the name of a function, a constant or a struct:
#
#   const limit = 7
#   function work()
#       total = 0
#       for limit in 1:3
#           total += limit
#       end
#       return total + limit          # the constant
#   end
#
# `giulia set` refuses the program: "a path reads limit before it has a value", at the use of the constant outside of the block. Stock Julia runs it.
#
# - It occurs with the variable of a `for`, with `catch limit`, and with a variable that gets its value only in a `for`, a `while` or a part of a `try`.
# - It occurs for a use before the block and after it.
# - No program gets a wrong result: the edit is refused.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/BlockVariableWithNameOfThing.jl

load_helpers("NewServerUse")

# Each block gives `total` the value 6.
const VARIABLE_BLOCKS = ["the variable of a for" => "for limit in 1:3\n    total += limit\nend",
                         "the variable of a for over a list" => "for limit in [2, 4]\n    total += limit\nend",
                         "one of two variables of a for" => "for (index, limit) in [(1, 2), (2, 1)]\n    total += index + limit\nend",
                         "the variable of a catch" => "try\n    error(\"a\")\ncatch limit\n    if limit isa ErrorException\n        total = 6\n    end\nend",
                         "a value in a for" => "for i in 1:1\n    limit = 6\n    total += limit\nend",
                         "a value in a while" => "while total == 0\n    limit = 6\n    total += limit\nend",
                         "a value in a try" => "try\n    limit = 6\n    total += limit\ncatch\n    total = 100\nend",
                         "a value in a catch" => "try\n    error(\"a\")\ncatch\n    limit = 6\n    total += limit\nend"]
const VARIABLE_THINGS = ["a constant" => ("const limit = 7\n\n", "limit"), "a function" => ("function limit()::Int\n    return 7\nend\n\n", "limit()"),
                         "a struct" => ("struct limit\n    size::Int\nend\n\n", "limit(7).size")]

# Each test gives `true` in stock Julia: 6 from the block, and 7 from the thing before it or after it.
write_variable_program(block, (definition, use), is_before) = """
    $(definition)function work()::Int
        before = $(is_before ? use : 0)
        total = 0
        $(replace(block, "\n" => "\n    "))
        return before + total + $(is_before ? 0 : use)
    end

    function test_a()::Bool
        return work() == 13
    end
    """

const VARIABLE_PROGRAMS = [("$title, $thing, $(is_before ? "before" : "after") the block", write_variable_program(block, parts, is_before))
                           for (title, block) in VARIABLE_BLOCKS for (thing, parts) in VARIABLE_THINGS for is_before in (false, true)]

@testset "stock Julia: $title" for (title, text) in VARIABLE_PROGRAMS
    space = Module()
    include_string(space, text)
    @test Base.invokelatest(() -> getglobal(space, :test_a)())
end

@testset "a variable of a block hides a thing with its name only there" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @testset "$title" for (index, (title, text)) in enumerate(VARIABLE_PROGRAMS)
                send("branch", "case-$index", "main")
                _, answer = send("set", "case-$index"; input = text)
                @test contains(answer, "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, \"problems\": []")
            end
        end
    end
end
