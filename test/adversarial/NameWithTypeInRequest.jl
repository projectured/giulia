# Fault 117. A request of `evaluate` that names a variable of the instance only with a type, as `count::Int`, does not get the variable. It is refused with "there is no variable or
# constant count". When the program has a constant with the name of the variable, the request gives the value of the constant with no message, so `LIMIT` gives 5 and `LIMIT::Int`
# gives 1. `mark_used_variables!` in compiler/Request.gl counts the names of the nodes that are a use, and a name with a type (`NODE_TYPED_NAME`) is not in its list. The same text
# with the assignment in the request itself runs. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/NameWithTypeInRequest.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a request gets a variable of the instance that it names with a type" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                const LIMIT = 1

                function open_it(value)::Any
                    return value
                end

                function call_it(action)
                    return action()
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            @test first(send("start", "main", "worker")) == 0
            @test first(send("evaluate", "worker", "count = 5; open = open_it(4); items = [3, 1]; LIMIT = 7")) == 0
            expected = ["count" => "5", "count::Int" => "5", "open::Int" => "4", "(open::Int) + 1" => "5", "items[open::Int - 3]" => "3", "call_it(() -> count::Int)" => "5",
                        "[count::Int]" => "[5]", "other = open::Int; other" => "4", "count = count::Int + 1; count" => "6", "LIMIT" => "7", "LIMIT::Int" => "7"]
            get_value(question) = (found = match(r"\"value\": \"([^\"]*)\"", last(send("evaluate", "worker", question))); found === nothing ? "no value" : String(found[1]))
            @test [question => get_value(question) for (question, _) in expected] == expected
        end
    end
end
