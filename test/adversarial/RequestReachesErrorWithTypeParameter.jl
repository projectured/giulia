# Fault 170, found on 0a6eeac21 and also there on `main` 34d4f2231. A request of an instance calls a method that has an error. For a method with a type parameter, the server does not see the error, and the answer is a fault of the server:
#
#   giulia evaluate worker 'weigh(Box(2))'
#   {"error": "a fault in the server: the machine code of ~eah8jkjyla(~c8fahtb3po) where {Int}: the machine code has no function"}
#
# Without the type parameter, the answer is "the request can not run, because weigh(Box) has an error". With it, the answer is right only when a function of the program has a call with
# the same types: `carry` calls `weigh(Box{Int})`, so `weigh(Box(2))` gives the right answer here, and `weigh(Box("a"))` gives the fault.
# The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/RequestReachesErrorWithTypeParameter.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a request that reaches a method with an error names the error" begin
    program(head) = """
        struct Box{T}
            item::T
        end
        function open_box(size::Int)::Any
            return Box(size)
        end
        function $head
            return missing_call(1)
        end
        function carry(box::Box{Int})::Int
            return weigh(box)
        end
        function test_weigh()
            return weigh(Box(2)) == 1
        end
        """
    for head in ("weigh(box::Box)::Int", "weigh(box::Box{T})::Int where {T}")
        @testset "$head" begin
            with_new_server(mktempdir()) do send
                send("set", "main", "--all"; input = program(head))
                @test first(send("start", "main", "worker")) == 0
                for call in ("weigh(Box(2))", "weigh(open_box(2))", "weigh(Box(\"a\"))", "carry(Box(2))")
                    @testset "$call" begin
                        answer = send("evaluate", "worker", call)[2]
                        @test contains(answer, "has an error")
                        @test !contains(answer, "a fault in the server")
                    end
                end
                answer = send("test", "main", "--all")[2]
                @test contains(answer, "test_weigh()") && !contains(answer, "a fault in the server")
                send("stop", "worker")
            end
        end
    end
end
