# Fault 118. `update` gives "a fault in the server: the store: database is locked" while other clients send edits. A request reads in one state of the store. When the
# value of a variable has a type whose name the store does not have yet, `append_old_types!` in server/InstanceUpdate.gl stores this name with `get_slot_number!`,
# which only a request that writes can call. SQLite refuses a write in a state of a request that reads when another client wrote after this state began, and it does not
# wait. So the busy time of 10 minutes has no effect. A `collect` at the same time does the same as an edit. The test fails until the repair:
#
#   julia --project test/runtests.jl test/adversarial/UpdateBesideEdits.jl

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an update of an instance works while other clients send edits" begin
    make_step(client, number) = "function step$client(n::Int)::Int\n    return n + $number\nend\n"
    mktempdir() do folder
        with_new_server(folder) do send
            code, _ = send("set", "main"; input = "abstract type Item end\n")
            @test code == 0
            code, _ = send("start", "main", "worker")
            @test code == 0
            for client in 1:3
                code, _ = send("branch", "client-$client", "main")
                @test code == 0
            end
            is_done = Ref(false)
            clients = map(1:3) do client
                @async begin
                    count = 0
                    while !is_done[]
                        count += 1
                        send("set", "client-$client"; input = make_step(client, count))
                    end
                    return count
                end
            end
            answers = String[]
            for round in 1:25
                # Each round has structs of its own, because the store keeps the name of a type. With many of them, the time between the start of the state and the write is
                # longer, so an edit of another client comes into it more often.
                make_parts(above) = join(("struct Part$(round)x$number$above\n    value::Int\nend\n" for number in 1:40), "\n")
                send("set", "main"; input = make_parts(""))
                send("update", "worker")
                code, _ = send("evaluate", "worker", join(("part$number = Part$(round)x$number(3)" for number in 1:40), "; "))
                @test code == 0
                send("set", "main"; input = make_parts(" <: Item"))
                code, answer = send("update", "worker")
                if code != 0
                    push!(answers, answer)
                    break
                end
            end
            is_done[] = true
            counts = map(fetch, clients)
            @test answers == String[]
            println("$(sum(counts)) edits of the other clients")
        end
    end
end
