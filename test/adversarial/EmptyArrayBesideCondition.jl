# Fault 61, in general-codes c8b6afb52 and not on main, which has no general code. A general code changes an array of a struct with a `maintains`, and has an empty `T[]`. The edit
# gives no error. Then `test --all` answers "a fault in the server: the index 1 is outside, the number of elements is 0", and no test of the branch has a result. The safety
# levels 1 and 0 have no fault, and neither has `T[3]` or `Vector{T}(undef, 1)` in the place of `T[]`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/EmptyArrayBesideCondition.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a general code with an empty array of a type parameter checks the condition of a struct, with $name" for (name, condition, body, passed) in
    (("an array in a variable", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    list = T[]", 2),
     ("a condition for each type", "maintains(Pile, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    pile.items = T[]", 2),
     ("a change of one element", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "pile.items[1] = 5\n    list = T[]", 2),
     ("a condition that the method breaks", "maintains(Pile{Int}, pile -> length(pile.items) < 2)", "push!(pile.items, 3)\n    list = T[]", 1),
     ("an array with an element", "maintains(Pile{Int}, pile -> length(pile.items) < 9)", "push!(pile.items, 3)\n    list = T[3]", 2))
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = """
                mutable struct Pile{T}
                    items::Vector{T}
                end

                $condition

                function change!(pile::Pile{T}) where {T}
                    $body
                    return nothing
                end

                function open_it(x)::Any
                    return x
                end

                function test_change()
                    change!(open_it(Pile([1])))
                    return true
                end

                function test_other()
                    return 1 + 1 == 2
                end
                """)
            @test code == 0
            _, tests = send("test", "main", "--all")
            @test !contains(tests, "a fault in the server")
            @test contains(tests, "\"passed\": $passed")
        end
    end
end
