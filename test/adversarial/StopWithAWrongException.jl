# An exact code throws a `MethodError` that a `catch` takes, where stock Julia has a method and gives a value, or throws another exception. The test fails until
# the repair:
#
#   julia --project test/runtests.jl test/adversarial/StopWithAWrongException.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an exact code throws a MethodError only where stock Julia has no method" begin
    # `is_missing` is true when the operation threw a `MethodError`. In Julia, two symbols have an order, `fetch` gives each other value itself, and a sum of a
    # `Money` and a number throws an `ErrorException`. Where the language does not have the operation, a stop that no `catch` takes is right too.
    program = """
        struct Point
            place::Int
        end

        struct Money <: Number
            cents::Int
        end

        function compare(first::T, second::T) where {T}
            try
                is_less = isless(first, second)
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function fetch_value(value::T) where {T}
            try
                fetched = fetch(value)
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function add_one(value::T) where {T}
            try
                total = value + 1
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function double(value::Int)
            return 2 * value
        end

        # Julia throws a `TypeError` for a value of an `invoke` that has not the written type.
        function double_wrong(value::T) where {T}
            try
                doubled = invoke(double, Tuple{Int}, value)
            catch exception
                return exception isa TypeError
            end
            return false
        end

        function test_invoke()
            return double_wrong(2.5)
        end

        function test_symbols()
            return !compare(:b, :a)
        end

        function test_fetch()
            return !fetch_value(Point(1))
        end

        function test_money()
            return !add_one(Money(1))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            @test contains(last(send("set", "main"; input = program)), "\"errors\": []")
            _, answer = send("test", "main")
            for test in ("test_symbols", "test_fetch", "test_money", "test_invoke")
                @test (test, contains(answer, "\"test\": \"$test()\", \"outcome\": \"failed\"")) == (test, false)
            end
        end
    end
end
