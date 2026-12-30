# Fault 103. `a, b = value` gives a `BoundsError` when the value has only one part. For a text, a number and a character, Julia gives the place 2 as `e.i`. When only the run knows
# the type of the value, Giulia gives the tuple `(2,)`. For an array, `(2,)` is right, also in Julia, and for a tuple the place is 2 in both. The text of the error is the same,
# so only a program that reads `e.i` finds the difference. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/BoundsErrorOfParts.jl

load_helpers("NewServerUse")

@testset "the place of the part that a value of an open type does not have" begin
    mktempdir() do folder
        with_new_server(folder) do send
            cases = ("'c'" => "2", "5" => "2", "2.5" => "2", "\"a\"" => "2", "\"\"" => "1", "true" => "2", "(1,)" => "2", "()" => "1", "[1]" => "(2,)")
            tests = join("""
                function test_place_$index()
                    return get_place(open_it($value)) == "$place"
                end

                """ for (index, (value, place)) in enumerate(cases))
            code, answer = send("set", "main", "--all"; input = """
                function open_it(value)::Any
                    return value
                end

                function get_place(value)::String
                    try
                        first, second = value
                        return string(first, second)
                    catch exception
                        if exception isa BoundsError
                            return string(exception.i)
                        end
                    end
                    return "no BoundsError"
                end

                """ * tests)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for (index, (value, place)) in enumerate(cases)
                @test (value, contains(answer, "\"test\": \"test_place_$index()\"")) == (value, false)
            end
            @test contains(answer, "\"passed\": $(length(cases))")
        end
    end
end
