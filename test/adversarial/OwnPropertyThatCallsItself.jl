# An own `getproperty` uses the same property of another value, such as the depth of a chain, and has the written result type `Any` (fault 111). The program is
# right, as it is with `::Int` or with `::Union{Int,Nothing}`. A struct whose fields have different types needs `::Any`.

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
