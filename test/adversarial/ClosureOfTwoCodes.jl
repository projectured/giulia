# Fault 109. One closure of the text with the same values of its variables is not the same for `===` when two codes of its method made it. The guide of the language says that they are
# the same, and stock Julia gives `true`. The type of the closure in Giulia is that of the code: an exact code for a type, the general code, or the code of an own `getproperty` for
# one name. So `make(1) === make(open_it(1))` is `false`, also for `==`, for `isequal` and for `typeof(a) === typeof(b)`. The first two sets fail also on main 316024ac5. The test fails
# until the repair:
#
#   julia --project test/runtests.jl test/adversarial/ClosureOfTwoCodes.jl

load_helpers("NewServerUse")

function test_all_pass(input::String, count::Int, tests::Vector{String})
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main", "--all"; input)
            @test code == 0 && contains(answer, "\"errors\": []")
            _, answer = send("test", "main", "--all")
            for test in tests
                @test (test, contains(answer, "\"test\": \"$test()\"")) == (test, false)
            end
            @test contains(answer, "\"passed\": $count")
        end
    end
end

const SAME = """
    function open_it(value)::Any
        return value
    end

    function are_same(first, second)::Bool
        return first === second
    end

    """

@testset "a closure of a method with a type parameter, from the exact code and from the general one" begin
    test_all_pass(SAME * """
        function make(value::T) where {T}
            return () -> value
        end

        function test_same()
            return are_same(make(1), make(open_it(1)))
        end

        function test_same_type()
            return typeof(make(1)) === typeof(make(open_it(1)))
        end

        function test_same_code()
            return are_same(make(1), make(1)) && are_same(make(open_it(1)), make(open_it(1)))
        end

        function test_other_value()
            return !are_same(make(1), make(open_it(2)))
        end
        """, 4, ["test_same", "test_same_type", "test_same_code", "test_other_value"])
end

@testset "a closure of a method with a type parameter that it does not use" begin
    test_all_pass(SAME * """
        function make(size::Int, value::T) where {T}
            return item -> item + size
        end

        function test_same()
            return are_same(make(1, 2), make(1, open_it(2)))
        end

        function test_two_types()
            return are_same(make(1, 2), make(1, "text"))
        end
        """, 2, ["test_same", "test_two_types"])
end

@testset "a closure of an own `getproperty`, for two names" begin
    test_all_pass(SAME * """
        struct Counter
            size::Int
        end

        function Base.getproperty(counter::Counter, name::Symbol)
            return item -> item + getfield(counter, :size)
        end

        function test_same_name()
            return Counter(1).add === Counter(1).add
        end

        function test_two_names()
            return Counter(1).add === Counter(1).plus
        end

        function test_name_as_a_value()
            return Counter(1).add === getproperty(Counter(1), Symbol("add"))
        end

        function test_other_counter()
            return Counter(1).add !== Counter(2).plus
        end
        """, 4, ["test_same_name", "test_two_names", "test_name_as_a_value", "test_other_counter"])
end
