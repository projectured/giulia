# Fault 76, on main a383cbb46 and in the merge 5c12d66ab. A value has the type `Holder{T}`, an abstract type with braces, and `T` is the type of a closure with a
# variable from outside. An exact code reads the field with the closure and calls it. `set` ends with "a fault in the server: the index -1 is outside, the number of elements is 6",
# and the edit is refused. The same program with `Vector{Keeper{T}}`, or with a function in place of the closure, is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ClosureInFieldOfAbstractType.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a closure in a field of a value with the type $type, from $name" for (name, type, result, argument) in (
        ("an array of an abstract type", "Holder{T}", "", "make_adder(3)"),
        ("an array of a struct", "Keeper{T}", "", "make_adder(3)"),
        ("an array of an abstract type with a function", "Holder{T}", "", "add_three"),
        ("an array of an abstract type with a written result type and a closure of the test", "Holder{T}", "::Int", "x -> x + 3"))
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = """
                abstract type Holder{T} end

                struct Keeper{T} <: Holder{T}
                    action::T
                end

                function make_adder(count)
                    return x -> x + count
                end

                function add_three(x)
                    return x + 3
                end

                function call_first(action::T)$result where {T}
                    keepers = $type[Keeper{T}(action)]
                    return keepers[1].action(5)
                end

                function test_call()
                    return call_first($argument) == 8
                end
                """)
            @test code == 0
            @test !contains(answer, "a fault in the server")
            _, tests = send("test", "main", "--all")
            @test contains(tests, "\"passed\": 1")
        end
    end
end
