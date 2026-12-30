# Fault 63, in general-codes 3ea1304fb and 11cc3b740. An edit gives a type parameter to a method with a default value, and the slot of the method stays: `get_item(row::Row, place::Int = 1)`
# becomes `get_item(row::Row{T}, place::Int = 1) where {T}`. A call with a value of an open type leaves the default value out. After the edit, the test is blocked by
# `get_item(Row, Int)`, and the list `errors` is empty. A new branch with the same text runs the test. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/TypeParameterForDefaultValue.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method with a default value gets a type parameter, and the test of $name runs again" for (name, call) in
    (("an open call that leaves the value out", "get_item(open_it(Row([1, 2])))"), ("an open call with the value", "get_item(open_it(Row([1, 2])), 1)"), ("an exact call", "get_item(Row([1, 2]))"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = """
                struct Row{T}
                    items::Vector{T}
                end

                function open_it(x)::Any
                    return x
                end

                function get_item(row::Row, place::Int = 1)
                    return row.items[place]
                end

                function test_call()
                    return $call == 1
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
            code, answer = send("set", "main", "--from", "2"; input = """
                function get_item(row::Row{T}, place::Int = 1) where {T}
                    return row.items[place]
                end
                """)
            @test code == 0
            @test contains(answer, "\"errors\": []")
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"blocked\": []")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
