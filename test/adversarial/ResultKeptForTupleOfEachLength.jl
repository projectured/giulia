# A call with a value of the type `Tuple{Vararg{Int}}`, and an edit that adds a method for this type. The new method wins, but the test does not run again. So `test`
# gives the old result, and `test --again` gives another one. A test stays green although it now fails. A value of the type `Tuple` is right. The test fails until the
# repair:
#
#   julia --project test/runtests.jl test/adversarial/ResultKeptForTupleOfEachLength.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a new method for a tuple of each length runs the tests again that call it" begin
    program = """
        function get_numbers(numbers::Tuple{Vararg{Int}})::Tuple{Vararg{Int}}
            return numbers
        end

        function count_parts(parts)
            return 1
        end

        function test_count()
            return count_parts(get_numbers((1, 2))) == 1
        end
        """
    new_method = """
        function count_parts(parts::Tuple{Vararg{Int}})
            return 2
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 1")
            send("set", "main"; input = new_method)
            # The call selects the new method now, so the test fails.
            _, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": 0")
            _, answer = send("test", "main", "--again", "--all")
            @test contains(answer, "\"changed\": []")
        end
    end
end
