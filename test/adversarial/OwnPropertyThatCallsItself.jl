# Fault 111. An own `getproperty` that uses the same property of another value is refused, also with the written result type `Any`: "with .depth of Chain: getproperty(Chain, Symbol)
# calls itself and has no written result type". The code for one name forgets a written `Any` (`put_slot_name!` in compiler/TypeMatch.gl), so that each name has the type of its own
# results. A property that calls itself, such as the depth of a chain, then has no type. With `::Int` or with `::Union{Int,Nothing}` the program is right, and an ordinary function with
# `::Any` is right too. A struct whose fields have different types needs `::Any`, so it can not have such a property. The message is wrong, because the type is written. The test fails
# until the repair:
#
#   julia --project test/runtests.jl test/adversarial/OwnPropertyThatCallsItself.jl

load_helpers("NewServerUse")

@testset "an own property that uses the same property of another value, with the result type `$type`" for type in ("Int", "Union{Int,Nothing}", "Any")
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input = """
                struct Chain
                    next::Union{Nothing,Chain}
                end

                function Base.getproperty(chain::Chain, name::Symbol)::$type
                    if name === :depth
                        next = getfield(chain, :next)
                        if next === nothing
                            return 0
                        end
                        return next.depth + 1
                    end
                    return 100
                end

                function test_depth()
                    return Chain(Chain(Chain(nothing))).depth == 2
                end

                function test_other()
                    return Chain(nothing).other == 100
                end

                function test_named()
                    return getproperty(Chain(Chain(nothing)), Symbol("depth")) == 1
                end
                """)
            @test code == 0
            @test !contains(answer, "has no written result type")
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 3")
        end
    end
end
