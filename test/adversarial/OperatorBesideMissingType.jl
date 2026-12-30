# Fault 326, found on main 2c1b6192e. Two methods of `+` take different types as the second argument, so no call fits both. When one of them has a type that is not in the language yet, such as
# `Type{Rows{T}}`, only this method is wrong. But the tests of the other method wait for it: `blocked` names them with the wrong method. With a plain name in place of `+`, the tests run.
# A person who writes such a method for one struct loses the tests of the same operator for all other structs. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/OperatorBesideMissingType.jl

load_helpers("NewServerUse", "InstanceUse", "CallComparison")

"The number of the tests that pass, the pairs of a blocked test and the method that it waits for, and the messages of the errors, in a program with a method `name` for `MarkA` with a missing type and a good one for `MarkB`."
function run_beside_missing_type(name, call)
    text = """
        # group main.gl

        struct Rows{A}
            item::A
        end

        struct MarkA
            size::Int
        end

        struct MarkB
            size::Int
        end

        function $name(x::Union{Nothing,Type{Rows{T}}}, y::MarkA)::Int where {T}
            return y.size
        end

        function $name(x::Union{Nothing,Vector{T}}, y::MarkB)::Int where {T<:Real}
            return y.size
        end

        function test_nothing()
            return $(call("nothing")) == 1
        end

        function test_list()
            return $(call("[2]")) == 1
        end
        """
    answer = with_new_server(send -> ask_json(send, "set", "main", "--whole", "--all"; input = text), mktempdir())
    return answer["tests"]["passed"], [(item["test"], item["error_in"]) for item in answer["tests"]["blocked"]], [item["message"] for item in answer["errors"]]
end

@testset "a test waits for no method of an operator that never fits its call" begin
    # An edit does not look at the type of a method with a plain name before a call needs it.
    @test run_beside_missing_type("join_parts", first -> "join_parts($first, MarkB(1))") == (2, [], [])
    for sign in ["+", "-", "*", "/"]
        passed, blocked, messages = run_beside_missing_type("Base.:($sign)", first -> "($first $sign MarkB(1))")
        # When the language has the type of the first method, this list is empty, and the file needs another missing type.
        @test length(messages) == 1 && contains(messages[1], "is not in the language yet")
        @test (sign, passed, blocked) == (sign, 2, [])
    end
end
