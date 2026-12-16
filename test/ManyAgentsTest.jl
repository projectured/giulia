"The commands of an agent: edits of its branch with a test after each one, and a merge. Each command has its arguments and its input."
function make_agent_commands(random, branch, definitions, edit_count)
    functions = sort!([definition for (_, definition) in definitions if definition isa FunctionDefinition]; by = get_slot)
    edits = [(["set", branch], make_edit(random, rand(random, functions))) => (["test", branch], "") for _ in 1:edit_count]
    return [(["branch", branch, "main"], ""); collect(Iterators.flatten(edits)); (["merge", "other", branch], ""); (["test", branch], ""); (["show", branch], "")]
end

"An answer without the number of the program, and without what depends on the work of other agents."
remove_order(text) = replace(remove_work(text), r"\"program\": \d+" => "")

"""
Start agents that work at the same time, each in its own branch, while another one sends `collect` again and again.
Compare the answers with those of a server that gets the commands of one agent after the other. Return how many answers
differ, and how many faults the code file has.
"""
function compare_agents(random, agent_count, edit_count)
    text = make_tested_program(random)
    definitions = make_program(text).definitions
    agents = [make_agent_commands(random, "agent-$index", definitions, edit_count) for index in 1:agent_count]
    other_edits = filter(((arguments, _),) -> arguments[1] in ("branch", "set"), make_agent_commands(random, "other", definitions, 4))
    commands = [(["set", "main"], text); other_edits]
    mktempdir() do folder
        answers = with_server_process(folder) do send
            foreach(((arguments, input),) -> send(arguments...; input), commands)
            is_done = Ref(false)
            collecting = @async while !is_done[]
                first(send("collect")) == 0 || error("`collect` failed")
            end
            answers = asyncmap(commands -> [last(send(arguments...; input)) for (arguments, input) in commands], agents; ntasks = agent_count)
            is_done[] = true
            wait(collecting)
            answers
        end
        store = open_store(folder)
        faults = find_code_faults(store)
        close_store!(store)
        with_server() do server
            ask(commands) = [answer_request!(server, arguments, input).text for (arguments, input) in commands]
            ask(commands)
            different = sum(((commands, agent_answers),) -> count(remove_order.(agent_answers) .!= remove_order.(ask(commands))), zip(agents, answers))
            return (; different, faults = length(faults))
        end
    end
end

"A program with many functions, where a test calls the last one, and each function calls the one before it."
make_long_program(function_count) = string("function f0(x::Int)\n return x\nend\n",
    (string("function f", index, "(x::Int)\n return f", index - 1, "(x + ", index, ")\nend\n") for index in 1:function_count)...,
    "function test_last()\n return f", function_count, "(0) == ", sum(1:function_count), "\nend\n")

@testset "many agents" begin
    @testset "code that many agents need at the same time is made one time" begin
        checked = make_checked_program(make_program(make_long_program(100)))
        slots = collect(keys(checked.keys))
        get_code_hashes(store) = Dict(key => hash for (key, hash) in run_query!(store.database, "SELECT key, hash FROM code"))
        with_store(store -> with_store() do other_store
            foreach(slot -> (get_slot_number!(store, slot), get_slot_number!(other_store, slot)), slots)      # the code holds them
            uses = fetch.([Threads.@spawn use_code!(store, checked, shuffle(slots)) for _ in 1:8])
            @test sort!(reduce(vcat, (use.compiled for use in uses))) == sort!(slots)
            @test allequal(use.offsets for use in uses) && length(uses[1].offsets) == length(slots)
            @test isempty(store.compile_works) && length(store.code_uses) == 8
            @test isempty(find_code_faults(store))
            foreach(slot -> use_code!(other_store, checked, [slot]), slots)
            @test get_code_hashes(store) == get_code_hashes(other_store)
        end)
    end

    @testset "a long work does not hold another agent, and agents lose no edit in the same branch" begin
        mktempdir() do folder
            with_server_process(folder) do send
                send("branch", "shared", "main"), send("set", "main"; input = EXAMPLE), send("branch", "large", "main"), send("test", "main")
                send("set", "large"; input = make_long_program(1000))
                large = @async send("test", "large")
                send("set", "main"; input = replace(EXAMPLE, "< 100" => "< 50"))
                @test first(send("test", "main")) == 0
                @test !istaskdone(large)
                @test contains(last(fetch(large)), "\"passed\": 5, \"problems\": []")

                make_text(agent, value) = "function f_$agent()\n return $value\nend\n\nfunction test_$agent()\n return f_$agent() == $value\nend\n"
                codes = asyncmap(1:8; ntasks = 8) do agent
                    [first(answer) for value in 1:10 for answer in (send("set", "shared"; input = make_text(agent, value)), send("test", "shared"))]
                end
                @test all(iszero, reduce(vcat, codes))
                _, text = send("show", "shared")
                @test Set(definition.text for definition in read_definitions(text)) ==
                      Set(definition.text for agent in 1:8 for definition in read_definitions(make_text(agent, 10)))
            end
        end
    end

    @testset "16 agents at the same time get the answers that each one gets alone" begin
        @test compare_agents(MersenneTwister(40), 16, 5) == (different = 0, faults = 0)
    end
end
