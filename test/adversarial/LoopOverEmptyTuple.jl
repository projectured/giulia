# A method with `for x in v` for `v::Tuple{Vararg{T}}`, `v::Tuple` or a value without a type can not take `()`: the run stops at the loop with "`()` has no part, so this
# loop never runs", and no `catch` takes this stop. In stock Julia the loop runs zero times. The message is right for a person who writes `for x in ()`, and here nobody did.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/LoopOverEmptyTuple.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a loop over a tuple without a part runs zero times" begin
    program = """
        function count_parts(values::Tuple{Vararg{T}}) where {T}
            count = 0
            for value in values
                count = count + 1
            end
            return count
        end

        function count_numbers(values::Tuple{Vararg{Int}})
            count = 0
            for value in values
                count = count + value
            end
            return count
        end

        function test_two()
            return count_parts((1, 2)) == 2 && count_numbers((1, 2)) == 3
        end

        function test_numbers()
            return count_numbers(()) == 0
        end

        function test_empty()
            return count_parts(()) == 0
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            @test !contains(answer, "this loop never runs")
            @test contains(answer, "\"passed\": 3")
        end
    end
end
