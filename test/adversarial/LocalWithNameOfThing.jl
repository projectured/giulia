# Fault 343, found on the branch `language-joined` 39fd013f4, before its land. A `local` in a loop or in a part of a `try` has the name of a function, a constant or a struct, and gets a second value:
#
#   const limit = 7
#   function work(items)
#       total = 0
#       for item in items
#           local limit = item
#           if limit > 5
#               limit = 5
#           end
#           total += limit
#       end
#       return total + limit          # the constant
#   end
#
# `giulia set` refuses the program: "a path reads limit before it has a value", at the use of the constant outside of the loop. Stock Julia runs it.
#
# - It occurs in a `for`, a `while`, a `try`, a `catch` and a `finally`, for a use before and after the block, and also with `limit += 1`, and with `local limit` and `limit = 5` in the next line.
# - It does not occur with one assignment, in a `let`, or when the thing outside is a variable of the function.
# - No program gets a wrong result: also when each path goes through the block, the edit is refused.
#
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/LocalWithNameOfThing.jl

load_helpers("NewServerUse")

# The head and the end of each block, and a value that the block adds beside the `local`.
const LOCAL_BLOCKS = ["for" => ("for i in 1:1", "end"), "while" => ("while total == 0", "end"), "try" => ("try", "catch\n        total = 100\n    end"),
                      "catch" => ("try\n        error(\"a\")\n    catch", "end"), "finally" => ("try\n        total = 0\n    finally", "end"), "let" => ("let other = 1", "end")]
const LOCAL_BODIES = ["one assignment" => "local limit = 6", "a second assignment" => "local limit = 5\n        limit = limit + 1", "+=" => "local limit = 5\n        limit += 1",
                      "without a value" => "local limit\n        limit = 6", "a second assignment in an if" => "local limit = 9\n        if limit > 6\n            limit = 6\n        end"]
const LOCAL_THINGS = ["a constant" => ("const limit = 7\n\n", "limit"), "a function" => ("function limit()::Int\n    return 7\nend\n\n", "limit()"),
                      "a struct" => ("struct limit\n    size::Int\nend\n\n", "limit(7).size")]

# Each test gives `true` in stock Julia: 6 from the block, and 7 from the thing before it or after it.
write_local_program((head, last), body, (definition, use), is_before) = """
    $(definition)function work()::Int
        before = $(is_before ? use : 0)
        total = 0
        $(replace(head, "\n" => "\n    "))
            $(replace(body, "\n" => "\n    "))
            total += limit
        $(replace(last, "\n" => "\n    "))
        return before + total + $(is_before ? 0 : use)
    end

    function test_a()::Bool
        return work() == 13
    end
    """

const LOCAL_PROGRAMS = [("$block, $body, $thing, $(is_before ? "before" : "after") the block", write_local_program(texts, code, parts, is_before))
                        for (block, texts) in LOCAL_BLOCKS for (body, code) in LOCAL_BODIES for (thing, parts) in LOCAL_THINGS for is_before in (false, true)]

@testset "stock Julia: $title" for (title, text) in LOCAL_PROGRAMS
    space = Module()
    include_string(space, text)
    @test Base.invokelatest(() -> getglobal(space, :test_a)())
end

@testset "a `local` in a block hides a thing with its name only there" begin
    mktempdir() do folder
        with_new_server(folder) do send
            @testset "$title" for (index, (title, text)) in enumerate(LOCAL_PROGRAMS)
                send("branch", "case-$index", "main")
                _, answer = send("set", "case-$index"; input = text)
                @test contains(answer, "\"errors\": [], \"blocked_count\": 0, \"tests\": {\"passed\": 1, \"problems\": []")
            end
        end
    end
end
