# `string(a, b)`, `"$a $b"`, `print(a, b)` and `println(a, b)` print the value of `a` before the program computes `b`, when `a` needs a `print` or a `show`:
#
#   string(counter, " ", add!(counter))      # "c0 1", and "c1 1" in stock Julia, which computes all values first and then prints them
#
# So the text is wrong when a later part changes the value, and an own `print` runs although a later part throws. `print(io, a, b)` with an `io` is right, and so is a value of
# an open type without an own `show`. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/OrderOfPartsOfText.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a text computes all its values before it prints the first one" begin
    program = """
        mutable struct Count
            size::Int
        end

        function Base.show(io::IO, count::Count)
            print(io, "c", count.size)
        end

        mutable struct Plain
            size::Int
        end

        function add!(count)
            count.size = count.size + 1
            return count.size
        end

        function stop_after(count::Count)::Int
            throw(ArgumentError("no number"))
        end

        struct Loud
            count::Count
        end

        function Base.show(io::IO, loud::Loud)
            add!(loud.count)
            print(io, "loud")
        end

        function test_output()
            count = Count(0)
            io = IOBuffer()
            print(io, count, " ", add!(count))
            return String(Base.take!(io)) == "c1 1"
        end

        function test_string()
            count = Count(0)
            return string(count, " ", add!(count)) == "c1 1"
        end

        function test_text()
            count = Count(0)
            return "\$count \$(add!(count))" == "c1 1"
        end

        function test_plain()
            count = Plain(0)
            return string(count, " ", add!(count)) == "Plain(1) 1"
        end

        function test_array()
            counts = [Count(0)]
            return string(counts, " ", add!(counts[1])) == "Count[c1] 1"
        end

        function test_throw()
            count = Count(0)
            try
                string(Loud(count), stop_after(count))
            catch problem
                return count.size == 0
            end
            return false
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test (code, contains(answer, "\"line\"")) == (0, false)
            _, answer = send("test", "main", "--all")
            for test in ("output", "string", "text", "plain", "array", "throw")
                @test (test, contains(answer, "\"test\": \"test_$(test)()\"")) == (test, false)
            end
        end
    end
end
