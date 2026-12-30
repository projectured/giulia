# A method has a closure of its own, and a struct with a type parameter holds this closure. The three programs have no error in stock Julia:
#
#     k = Any[Holder(g)]          # the value goes to an open type, and the method calls `g()` too
#     h = Holder(g)               # the method calls no method
#     h === h
#     return nothing              # or `Holder(() -> count)`: a method with these two results
#
# The closure itself, or a tuple that holds it, stands in place of the struct too.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

const HEAD_OF_HOLDER = """
    struct Holder{F}
        action::F
    end

    struct Chain{F}
        action::F
        next::Union{Nothing,Chain{F}}
    end

    function test_sum()
        return 1 + 1 == 2
    end
    """

const PROGRAMS_WITH_HOLDER = [
    "a value of an open type, and a call of the closure" => """
        function use(count::Int)::Int
            read = () -> count
            held = Any[Holder(read)]
            return read() + length(held)
        end

        function test_use()
            return use(3) == 4
        end
        """,
    "a variable with two types, and a call of the closure" => """
        function use(count::Int)::Int
            read = () -> count
            holder = nothing
            if count > 0
                holder = Holder(read)
            end
            if holder === nothing
                return 0
            end
            return holder.action()
        end

        function test_use()
            return use(3) == 3 && use(0) == 0
        end
        """,
    "a struct that holds a union with its own type" => """
        function use(count::Int)::Int
            read = () -> count
            chain = Chain(read, Chain(read, nothing))
            return chain.action()
        end

        function test_use()
            return use(3) == 3
        end
        """,
    "a struct beside itself with ===" => """
        function use(count::Int)::Int
            read = () -> count
            holder = Holder(read)
            if holder === holder
                return 3
            end
            return 1
        end

        function test_use()
            return use(3) == 3
        end
        """,
    "a result that is nothing or the struct" => """
        function make(count::Int)
            if count > 5
                return nothing
            end
            return Holder(() -> count)
        end

        function test_use()
            return make(7) === nothing && !(make(3) === nothing)
        end
        """]

@testset "a struct that holds a closure of the method can go to an open type" begin
    for (name, program) in PROGRAMS_WITH_HOLDER
        @testset "$name" begin
            mktempdir() do folder
                with_new_server(folder) do send
                    code, answer = send("set", "main"; input = HEAD_OF_HOLDER * "\n" * program)
                    @test (code, contains(answer, "\"line\"")) == (0, false)
                    _, answer = send("test", "main", "--all")
                    @test !contains(answer, "a fault in the server")
                    @test !contains(answer, "\"error_in\"")
                    @test contains(answer, "\"passed\": 2")
                end
            end
        end
    end
end
