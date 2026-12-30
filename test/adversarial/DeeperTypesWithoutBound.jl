# Fault 169, on the branch type-depth-limit (3e5588f5c). The types of an exact code can now have 8 types inside each other in place of 5. The number of the exact codes of a method that
# calls itself with deeper types grows with the power of this limit, and nothing bounds the number itself. A method with three such calls had 121 exact codes and has 3,280 now, and `set`
# of it needs 37 s in place of 1 s. With two arguments and four such calls, there are 65,025 in place of 961: after 155 s to 300 s the request had used 4.4 GB of memory, and the answer
# was "a fault in the server: the process of the request ended with the signal 9". Stock Julia runs both at once, because it takes a wider type for the deeper calls.
# The test takes each answer within 20 s: a program, or an error message about the program. On `main` (368c0354f) it passes in 2.4 s. It fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/DeeperTypesWithoutBound.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a method that calls itself with three deeper types has an answer in a short time" begin
    program = """
        struct Box{T}
            item::T
        end

        struct Bag{T}
            item::T
        end

        struct Cup{T}
            item::T
        end

        function count_down(value::T, count::Int)::Int where {T}
            if count == 0
                return 0
            end
            return count_down(Box(value), count - 1) + count_down(Bag(value), count - 1) + count_down(Cup(value), count - 1)
        end

        function test_count_down()
            return count_down(1, 3) == 0
        end
        """
    with_new_server(mktempdir()) do send
        # The first request also starts the server.
        @test send("set", "main", "--all"; input = "function get_one()\n    return 1\nend\n")[1] == 0
        seconds = @elapsed code, answer = send("set", "main", "--all"; input = program)
        println("the answer needed ", round(seconds; digits = 1), " s")
        @test !contains(answer, "a fault in the server")
        @test seconds < 20
    end
end
