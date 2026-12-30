# A call of a function that is a value, such as `call(f, value)`, selects a method whose type has a limit in its braces, as the call by the name does:
#
#     function size_of(box::Box{<:Real})
#         return 2
#     end
#     call(size_of, Box(1.5))        # 2
#
# `Vector{<:Real}`, `Box{<:Box}`, `Union{Int,Box{<:Real}}` and `Box{T}` are the other types. The test also takes a stop of the run with "is not in the language yet",
# which no `catch` takes. A `MethodError` is wrong.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a call of a function that is a value selects a method with a limit in its braces, or stops the run" begin
    program = """
        struct Box{T}
            value::T
        end

        function call(action, value)
            return action(value)
        end

        function size_of(box::Box{<:Real})
            return 2
        end

        function size_of(text::String)
            return 1
        end

        function count_of(numbers::Vector{<:Real})
            return 1
        end

        function count_of(text::String)
            return 1
        end

        function is_inner(box::Union{Int,Box{<:Box}})
            return true
        end

        function is_inner(text::String)
            return false
        end

        # Whether the call throws a `MethodError`.
        function is_refused(action, value)
            try
                call(action, value)
            catch problem
                return problem isa MethodError
            end
            return false
        end

        function test_known()
            return size_of(Box(1.5)) == 2 && count_of([1.5]) == 1 && is_inner(Box(Box(1)))
        end

        function test_box()
            return !is_refused(size_of, Box(1.5))
        end

        function test_array()
            return !is_refused(count_of, [1.5])
        end

        function test_inner()
            return !is_refused(is_inner, Box(Box(1)))
        end

        function test_right()
            return is_refused(size_of, Box("a")) && is_refused(count_of, ["a"]) && call(size_of, "a") == 1
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "a fault in the server")
            for test in ("known", "box", "array", "inner", "right")
                @test (test, contains(answer, "\"test\": \"test_$(test)()\", \"outcome\": \"failed\"")) == (test, false)
            end
        end
    end
end
