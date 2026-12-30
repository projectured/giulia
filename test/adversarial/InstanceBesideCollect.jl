# An instance that starts or takes a newer program while `collect` works loses its program, and then `collect` fails too. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/InstanceBesideCollect.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "collect keeps the program of an instance that starts or gets a newer program at the same time" begin
    program(number) = """
        function compute_next(value::Int)
            return value + $number
        end

        function test_next()
            return compute_next(1) > 1
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = program(1))
            @test code == 0
            for round in 1:4
                work = @async send("collect")
                _, answer = send("start", "main", "worker")
                wait(work)
                @test !contains(answer, "a fault in the server")
                # An instance can need a new start after a `collect`, and the answer then says so. It must not lose its program.
                _, answer = send("evaluate", "worker", "compute_next(1)")
                @test !contains(answer, "a fault in the server")
                code, answer = send("collect")
                @test (code, contains(answer, "a fault in the server")) == (0, false)
                send("stop", "worker")
            end
            for round in 1:4
                send("start", "main", "worker")
                send("set", "main"; input = program(round + 1))
                work = @async send("collect")
                send("update", "worker")
                wait(work)
                _, answer = send("evaluate", "worker", "compute_next(1)")
                @test !contains(answer, "a fault in the server")
                code, answer = send("collect")
                @test (code, contains(answer, "a fault in the server")) == (0, false)
                send("stop", "worker")
            end
        end
    end
end
