# A test that runs while a `collect` ends can get a wrong result, and the store keeps it. The server writes in the middle of its work, and its next read sees the store
# after the `collect`. The memory of the program can not read this state. So a field that the run finds by its name is gone: `row.size` throws a `FieldError`. A test
# that catches the exception gives `false`, and each later `test` says `failed` without a run. `evaluate` gives the same wrong exception. The test fails until the
# repair:
#
#   julia --project test/runtests.jl test/adversarial/ResultBesideCollect.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "a test has its right result when a collect ends during its run" begin
    program = """
        mutable struct Row
            size::Int
        end

        function open_value(x)::Any
            return x
        end

        function give_zero()
            return 0
        end

        function test_caught()
            row = open_value(Row(1))
            try
                row.size = 4 + give_zero()
                return row.size == 4
            catch
                return false
            end
        end

        function test_field()
            row = open_value(Row(1))
            row.size = 4
            return row.size == 4
        end
        """
    mktempdir() do folder
        with_new_server(folder) do send
            send("set", "main"; input = program)
            # Run a command while collects run, and return its answer.
            function send_beside_collects(arguments...; input = "")
                is_done = Ref(false)
                collects = @async while !is_done[]
                    send("collect")
                end
                sleep(0.05 * rand())
                _, given = send(arguments...; input)
                is_done[] = true
                wait(collects)
                return given
            end
            again, edits, kept, faults = String[], String[], String[], String[]
            for round in 1:40
                # Each edit gives a `collect` something to change, and `test_caught()` other code.
                edit = "function give_zero()\n    return $round - $round\nend\n"
                push!(edits, send_beside_collects("set", "main", "--all"; input = edit))
                push!(kept, send("test", "main", "--all")[2])
                push!(again, send_beside_collects("test", "main", "--again", "--all"))
                push!(kept, send("test", "main", "--all")[2])
                # The next round begins with right results.
                send("test", "main", "--again", "--all")
            end
            # How many answers do not say that both tests passed.
            count_wrong(answers) = count(given -> !contains(given, "\"passed\": 2"), answers)
            @test count_wrong(edits) == 0
            @test count_wrong(again) == 0
            @test count_wrong(kept) == 0
        end
    end
end
