# The time limit of a request can end the run in the middle of a search for free memory. An instance with `--no-backup` goes on with this memory, so its values must
# be whole: the next request gives the right values, and the variables of the instance stay (fault 189). The program puts new arrays between arrays that die, so each
# search moves them.

load_helpers("NamedProgram", "NewServerUse", "ServerUse")

@testset "an instance without a backup keeps its values when the time limit ends a search" begin
    mktempdir() do folder
        with_new_server(folder) do send
            code, answer = send("set", "main"; input = """
                mutable struct Node
                    next::Any
                    items::Vector{Int}
                end

                function make_chain(count::Int)
                    chain = nothing
                    for index in 1:count
                        chain = Node(chain, [index])
                    end
                    return chain
                end

                function spread_always(chain::Any)
                    while true
                        node = chain
                        while node isa Node
                            for index in 1:10
                                lost = [index, index, index, index, index, index]
                                push!(lost, index)
                            end
                            node.items = copy(node.items)
                            node = node.next
                        end
                        GC.gc()
                    end
                end

                function sum_chain(chain::Any)
                    sum = 0
                    node = chain
                    while node isa Node
                        sum = sum + node.items[1]
                        node = node.next
                    end
                    return sum
                end
                """)
            @test code == 0 && contains(answer, "\"errors\": []")
            lost = String[]
            for name in ["first", "second"]
                @test first(send("start", "main", name, "--no-backup")) == 0
                send("evaluate", name, "chain = make_chain(20000); 0")
                for request in 1:6
                    send("evaluate", name, "spread_always(chain)", "--time", "1")
                    answer = last(send("evaluate", name, "sum_chain(chain)"))
                    contains(answer, "\"value\": \"200010000\"") && continue
                    push!(lost, "$name, request $request: $answer")
                    break
                end
            end
            @test lost == String[]
        end
    end
end
