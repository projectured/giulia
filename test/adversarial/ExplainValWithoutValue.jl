# Fault 165, found on 353991409 and also there on 3e5588f5c. The last calls of `giulia explain` show each value of the type `Val` as `Val()`, so a reader cannot tell `show_mark(Val(:dark))` from
# `show_mark(Val(:light))`. The program itself prints `Val{:dark}()`, as stock Julia does. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ExplainValWithoutValue.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "explain shows the value of a Val" begin
    values = [":dark" => "Val{:dark}()", "Symbol(\"two words\")" => "Val{Symbol(\\\"two words\\\")}()", "1" => "Val{1}()", "true" => "Val{true}()"]
    tests = join("function test_$place()\n    return show_mark(Val($value))\nend\n" for (place, (value, _)) in enumerate(values))
    with_new_server(mktempdir()) do send
        @test send("set", "main", "--all"; input = "function show_mark(mark::Val)::Bool\n    return false\nend\n" * tests)[1] == 0
        for (place, (_, text)) in enumerate(values)
            @test contains(send("explain", "main", "test_$place()")[2], "show_mark($text)")
        end
    end
end
