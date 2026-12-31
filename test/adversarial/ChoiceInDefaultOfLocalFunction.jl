# A local function has a default value with a `? :`, for example `add(value, step = size > 1 ? size : 2)`. The edit must take it, as it takes the same default value of a function of the program.
#
#   julia --project test/runtests.jl adversarial/ChoiceInDefaultOfLocalFunction

load_helpers("CaseServer")

const DEFAULTS = ["variable-around" => "size > 1 ? size : 2", "only-numbers" => "1 > 0 ? 3 : 2", "argument-in-front" => "value > 0 ? 3 : 2", "parentheses" => "(size > 1 ? size : 2)",
    "in-a-call" => "larger(size > 1 ? size : 2, 1)", "two-tests" => "size > 1 && size < 5 ? 3 : 2", "no-choice" => "size"]
const SIGNATURES = ["position" => ("value, step = DEFAULT", "1", "4"), "keyword" => ("value; step = DEFAULT", "1", "4"), "given-value" => ("value, step = DEFAULT", "1, 5", "6")]

for (name, default) in DEFAULTS, (place, (signature, values, result)) in SIGNATURES
    text = "function larger(left, right)\n    return left > right ? left : right\nend\n\nfunction call(size::Int)\n    function add($(replace(signature, "DEFAULT" => default)))\n        return value + step\n    end\n    return add($values)\nend\n\n" *
           "function test_call()\n    return call(3) == $result\nend\n"
    with_case("$name-$place") do send, _
        _, answer = send("set", "main"; input = text)
        @test !contains(answer, "a fault in the server")
        _, tests = send("test", "main", "--all")
        @test contains(tests, "\"passed\": 1")
    end
end

close_case_server()
