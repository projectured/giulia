# `print` as a value of an open type takes an `IO` and one value. A call with more values, such as the one in `sprint(print, "a", "b")`, writes all of them in stock Julia. Giulia
# has no such call yet, which is a limit, and the known call `f = print; f(io, "a", "b")` is an error that says so. But the open call throws a `MethodError`, and a `catch`
# takes it. So the program goes on with another result than in Julia. `+` with three values has the right end: "Giulia has no call of typeof(+) with 3 values yet, and Julia
# has one", which no `catch` takes. `show` with three values has no method in Julia either, so its `MethodError` is right. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/PrintAsValueWithMoreValues.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a catch takes no MethodError for print as a value with a count of values that Julia takes" begin
    program = """
        function open_value(value)::Any
            return value
        end

        function write_two(writer)::String
            buffer = IOBuffer()
            try
                (writer::Function)(buffer, "a", "b")
            catch
                return "a catch"
            end
            return String(Base.take!(buffer))
        end

        function write_none(writer)::String
            buffer = IOBuffer()
            try
                (writer::Function)(buffer)
            catch
                return "a catch"
            end
            return String(Base.take!(buffer))
        end

        function test_two()
            return write_two(open_value(print)) == "ab"
        end

        function test_none()
            return write_none(open_value(print)) == ""
        end

        function test_show()
            return write_two(open_value(show)) == "a catch"
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = program)
            @test code == 0
            _, answer = send("test", "main", "--all")
            for test in ("test_two", "test_none")
                @test (test, contains(answer, "\"test\": \"$(test)()\", \"outcome\": \"failed\"")) == (test, false)
            end
            @test !contains(answer, "\"test\": \"test_show()\"")
        end
    end
end
