# Fault 247. A value gets the type of its place through an own method of `convert`, and this method throws. The calls in the answers of `test` and `explain` then name a call that no text has, such as
# `language %placed(Type{Radius}, Any)` and `%placed(#undef, 5)`. No command can show a definition with this name. The call before it, `convert(Radius, 5)`, says all.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/PlacedCallInExplain.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "the calls of a stopped run have only names of the program" begin
    program = """
        struct Radius
            size::Int
        end

        function Base.convert(::Type{Radius}, value::Int)
            items = [1, 2]
            return Radius(items[value])
        end

        function give(value::Int)::Radius
            return value
        end

        function open_it(value)::Any
            return value
        end

        function give_open(value)::Radius
            return value
        end

        function test_known()
            return give(5).size == 1
        end

        function test_open()
            return give_open(open_it(5)).size == 1
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main", "--all"; input = program)
            @test code == 0
            for arguments in (("test", "main", "--all"), ("explain", "main", "test_known()"), ("explain", "main", "test_open()"))
                _, answer = send(arguments...)
                @test contains(answer, "the index 5 is outside")
                @test (arguments, contains(answer, "%placed")) == (arguments, false)
            end
        end
    end
end
