# Fault 60, on main c15bc21c8 too. A call gives a closure to a keyword and leaves out a default value before the `;`: `f(4; c = x -> x + 9)` for `f(a::Int, b::Int = 1; c = 2)`.
# The edit gives the error "run() calls itself through f(Int), and none of them has a written result type", but no method calls `run`. A written result type does not repair it:
# with one at both methods the error is "run() gives a closure of its own to f(Int), which needs a written result type". Julia accepts each program. These calls have no error:
# `f(4, 1; c = x -> x + 9)`, a keyword that gets a named function, and a closure before the `;` with a default value that the call leaves out.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/KeywordClosureWithDefault.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a closure as the value of a keyword needs no default value of the call, with $name" for (name, method, call, result) in
    (("each default value given", "f(a::Int, b::Int = 1; c = 2)", "f(4, 1; c = x -> x + 9)", "1 13"),
     ("a default value left out", "f(a::Int, b::Int = 1; c = 2)", "f(4; c = x -> x + 9)", "1 13"),
     ("written result types", "f(a::Int, b::Int = 1; c = 2)::String", "f(4; c = x -> x + 9)", "1 13"),
     ("a keyword without a default value", "f(a::Int, b::Int = 1; c)", "f(4; c = x -> x + 9)", "1 13"),
     ("a variable that holds the closure", "f(a::Int, b::Int = 1; c = 2)", "f(4; c = add)", "1 13"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                function $method
                    return string(b, " ", c(a))
                end

                function run_call()::String
                    add = x -> x + 9
                    return $call
                end

                function test_call()
                    return run_call() == "$result"
                end
                """)
            @test code == 0
            @test !contains(answer, "written result type")
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
