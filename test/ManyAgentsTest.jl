using Giulia: run_query!

load_helpers("Example", "NamedProgram", "ServerUse", "StoreUse", "SystemComparison")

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
                large = @async send("set", "large"; input = make_long_program(1000))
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
                @test get_texts(text) == get_texts(join(make_text(agent, 10) for agent in 1:8))
            end
        end
    end

    @testset "the answers of two stores name the same methods in one order" begin
        make_answer(first, second) = "{\"used\": [\"language show(IO, Bool)\", \"language show(IO, Union{$first})\", \"language show(IO, Union{$second})\", \"test_a()\"]}"
        @test remove_order(make_answer("S1,S4", "S2,S3")) == remove_order(make_answer("S2,S3", "S4,S1"))
        @test remove_order(make_answer("S1,S4", "S2,S3")) != remove_order(make_answer("S2,S3", "S4,S5"))
        @test remove_order("{\"used\": []}") == "{\"used\": []}"
    end

    @testset "16 agents at the same time get the answers that each one gets alone" begin
        @test compare_agents(MersenneTwister(40), 16, 5) == (different = 0, faults = 0, taken_back = 0)
    end
end
