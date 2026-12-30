# A call of a function that is a value, such as `call(f, value)`, never selects a method whose type has a limit in its braces:
#
#   function size_of(box::Box{<:Real})
#       return 2
#   end
#   call(size_of, Box(1.5))        # a `MethodError` that a `catch` takes. In stock Julia it is 2, and `size_of(Box(1.5))` is 2 in the language too.
#
# `Vector{<:Real}`, `Box{<:Box}` and `Union{Int,Box{<:Real}}` do the same. A method with a type parameter, such as `Box{T}`, stops the run with "is not in the language yet",
# which no `catch` takes. The test accepts this stop, and it fails while the exception is a wrong one:
#
#   julia --project test/runtests.jl test/adversarial/FunctionValueWithOpenBraces.jl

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
