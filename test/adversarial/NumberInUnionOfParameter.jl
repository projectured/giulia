# Fault 131, on main 26a20f31f. A field has the type `Union{Integer,T}`, and the struct gets a Float64 there. Julia changes the number: `Wide{Int}(2.0)` holds 2, and `Wide{Int}(1.5)` throws an
# `InexactError`. For a plain field `value::Integer`, Giulia ends the run with "Giulia does not change a value of `Float64` into `Integer` yet, and Julia does", which no `catch`
# takes. For the field with the type parameter, it throws a `MethodError`. A `catch` takes it, and the program goes on another way than in Julia.
# The test takes the result of Julia, and also the end of the run with the message. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/NumberInUnionOfParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a number in a field whose union has a type parameter" begin
    program = """
        struct Plain
            value::Integer
        end

        struct Wide{T}
            value::Union{Integer,T}
        end

        function get_open(value)::Any
            return value
        end

        function has_method_error(make)
            try
                make()
            catch exception
                return exception isa MethodError
            end
            return false
        end

        function test_plain()
            return !has_method_error(() -> Plain(get_open(2.0)))
        end

        function test_below()
            return !has_method_error(() -> Wide{Int}(get_open(2.0)))
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main", "--all"; input = program)
            @test code == 0
            code, answer = send("test", "main", "--all")
            @test contains(answer, "\"passed\": ")
            for name in ["plain", "below"]
                @testset "$name" begin
                    @test !contains(answer, "{\"test\": \"test_$name()\", \"outcome\": \"failed\"")
                end
            end
        end
    end
end
