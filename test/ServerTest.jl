using Giulia: answer_request!, close_server!, open_server, run_branch_tests!, write_json, write_program

"Call a function with the server of a new store, and remove the store after it."
function with_server(action; options...)
    mktempdir() do folder
        cp(RUNTIME_PATH, joinpath(folder, "giulia"))          # the server does not build it again
        server = open_server(folder; options...)
        try
            action(server)
        finally
            close_server!(server)
        end
    end
end

"Call a function, and stop a process when it takes too long. A test that waits for an answer that never comes must end."
function with_time_limit(action, process)
    limit = Timer(_ -> kill(process, Base.SIGKILL), 30)
    try
        return action()
    finally
        close(limit)
    end
end

"Send a command to the server of the store in a folder. Return the exit code and the answer."
function send_command(folder, arguments...; input = "")
    answer = IOBuffer()
    client = run(pipeline(`$(joinpath(folder, "giulia")) $(collect(arguments))`; stdin = IOBuffer(input), stdout = answer); wait = false)
    with_time_limit(() -> wait(client), client)
    client.termsignal == 0 || error("the command $(join(arguments, ' ')) got no answer in time")
    return client.exitcode, String(take!(answer))
end

"Start a server in a process of its own, and call a function with a function that sends a command to it."
function with_server_process(action, folder)
    julia = `$(Base.julia_cmd()) --startup-file=no --threads=4 --project=$(Base.active_project()) -m Giulia $folder`
    process = open(pipeline(julia; stderr))
    try
        startswith(readline(process), "The server is ready.") || error("the server did not start")
        action((arguments...; options...) -> send_command(folder, arguments...; options...))
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

"The texts in a list of an answer."
read_list(answer, name) = Set(match[1] for match in eachmatch(r"\"([^\"]*)\"", match(Regex("\"$name\": \\[([^]]*)\\]"), answer)[1]))

const TEST_NAMES = Dict("make_state" => "test_make_state()", "wrap" => "test_wrap()", "advance" => "test_advance()", "second_step" => "test_second_step()")
get_tests(names...) = Set(TEST_NAMES[name] for name in names)

"A random program with tests of each function. Each test compares a call with the value that Julia gives, so it passes."
function make_tested_program(random)
    program = make_program(make_random_program(random; function_count = 12))
    julia_module = load_in_julia(program)
    parts = [definition.text for (_, definition) in sort!(collect(program.definitions); by = first)]
    function make_value(type)
        type == "Int" && return string(rand(random, (-1, 0, 1, 2, 100)))
        type == "Bool" && return string(rand(random, Bool))
        return "$type($(join((make_value(field.type) for field in program.definitions[type].fields), ", ")))"
    end
    for (index, (slot, type)) in enumerate(sort!(collect(find_result_types(program)))), call_index in 1:3
        definition = program.definitions[slot]
        call = "$(definition.name)($(join((make_value(argument.type) for argument in definition.arguments), ", ")))"
        while !(type in ("Int", "Bool"))
            fields = program.definitions[type].fields
            isempty(fields) && break
            field = rand(random, fields)
            call, type = "$call.$(field.name)", field.type
        end
        type in ("Int", "Bool") || continue
        push!(parts, "function test_$(index)_$call_index()\n return $call == $(Core.eval(julia_module, Meta.parse(call)))\nend")
    end
    return join(parts, "\n")
end

"Change a number, a `Bool` or an operator in a definition."
function make_edit(random, definition)
    choices = [["0", "1", "2", "7", "100"], ["true", "false"], ["+", "-", "*"], ["<", "=="]]
    tokens = split_tokens(definition.text)
    positions = findall(token -> any(choice -> token in choice, choices), tokens)
    isempty(positions) && return definition.text
    position = rand(random, positions)
    tokens[position] = rand(random, choices[findfirst(choice -> tokens[position] in choice, choices)])
    return join(tokens)
end

"""
Make random edits and merges in three branches. After each one, compare the results of the tests with
those of a store that keeps no result. `expected_store` is this store, which keeps the machine code. Without it,
each comparison has an empty store, which takes much longer. Return what the server did, and how many results an
edit changed.
"""
function compare_test_runs(server, random, edit_count, expected_store = nothing)
    branches = ["main", "agent-a", "agent-b"]
    set_definitions!(server.store, "main", make_tested_program(random))
    foreach(branch -> create_branch!(server.store, branch, "main"), branches[2:end])
    counts = (; differences = Ref(0), kept = Ref(0), ran = Ref(0), changed = Ref(0))
    old_results = Dict(branch => Dict() for branch in branches)
    get_parts(results) = Dict(result.test => (result.outcome, result.used_slots) for result in results)
    for _ in 1:edit_count
        branch = rand(random, branches)
        definitions = get_program(server.store, branch).definitions
        if rand(random) < 0.2
            source = rand(random, branches)
            conflicts = try
                merge_branch!(server.store, source, branch)
                Giulia.MergeConflict[]
            catch exception
                exception isa MergeException || rethrow()
                exception.conflicts
            end
            isempty(conflicts) || merge_branch!(server.store, source, branch; resolutions = Changes(conflict.slot => conflict.source for conflict in conflicts))
        else
            edited = definitions[rand(random, sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition]))]
            set_definitions!(server.store, branch, make_edit(random, edited))
        end
        report = run_branch_tests!(server, branch)
        program = get_program(server.store, branch)
        expected = expected_store === nothing ? with_store(store -> run_all_tests(store, program)) : run_all_tests(expected_store, program)
        counts.differences[] += get_parts(report.results) != get_parts(expected)
        counts.ran[] += length(report.ran)
        counts.kept[] += length(report.results) - length(report.ran)
        new_results = get_parts(report.results)
        counts.changed[] += count(((test, parts),) -> haskey(old_results[branch], test) && old_results[branch][test] != parts, new_results)
        old_results[branch] = new_results
    end
    return map(getindex, counts)
end

function run_all_tests(store, program)
    checked = make_checked_program(program)
    obstacles = Giulia.find_obstacles(checked.checks)
    tests = [slot for (slot, definition) in program.definitions if is_test(definition) && !haskey(obstacles, slot)]
    return compile_and_run_tests(RUNTIME_PATH, store, checked, tests)
end

@testset "server" begin
    @testset "the commands give the table of the plan" begin
        mktempdir() do folder
            with_server_process(folder) do send
                "Edit a branch, test it, and compare what compiled and what ran."
                function check_row(branch, compiled, ran; failed = Set(), changes = [], input = replace(EXAMPLE, changes...))
                    isempty(input) || @test first(send("set", branch; input)) == 0
                    exit_code, answer = send("test", branch)
                    @test exit_code == (isempty(failed) ? 0 : 1)
                    @test read_list(answer, "compiled") == Set(compiled)
                    @test read_list(answer, "ran") == ran
                    @test Set(match[1] for match in eachmatch(r"\"test\": \"([^\"]*)\"", answer)) == failed
                end
                make_branch(name, source = "main") = @test first(send("branch", name, source)) == 0
                functions = ["make_state()", "wrap(Int)", "advance(State)", values(TEST_NAMES)...]

                check_row("main", functions, get_tests("make_state", "wrap", "advance", "second_step"))                     # 1
                make_branch("comment")
                check_row("comment", [], Set(); changes = ["    if position" => "    # a comment\n    if position"])          # 2
                make_branch("agent-a")
                check_row("agent-a", ["wrap(Int)"], get_tests("wrap", "advance", "second_step"); changes = ["< 100" => "< 50"])  # 3
                make_branch("agent-b")
                check_row("agent-b", ["make_state()"], get_tests("make_state", "second_step"); changes = ["State(0, 2)" => "State(10, 2)"])  # 4
                make_branch("merged", "agent-a")
                @test first(send("merge", "agent-b", "merged")) == 0
                check_row("merged", [], get_tests("second_step"); input = "")                                               # 5
                check_row("agent-a", [], Set())                                                                             # 6
                make_branch("fault")
                check_row("fault", ["wrap(Int)"], get_tests("wrap", "advance", "second_step");
                          failed = get_tests("advance"), changes = ["< 100" => "< 5"])                                      # 7
                make_branch("new-function")
                check_row("new-function", [], Set(); input = "function double(x::Int)\n    return x * 2\nend\n")            # 8
                make_branch("new-field")
                check_row("new-field", ["make_state()", "advance(State)", "test_make_state()", "test_advance()", "test_second_step()"],
                          get_tests("make_state", "advance", "second_step");
                          changes = ["    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                                     "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)"])  # 9
                exit_code, text = send("show", "main")
                @test exit_code == 0 && Set(definition.text for definition in read_definitions(text)) == Set(definition.text for definition in read_definitions(EXAMPLE))
            end
            # A new server knows the results too.
            with_server_process(folder) do send
                @test send("test", "merged") == (0, "{\"passed\": 4, \"problems\": [], \"blocked\": [], \"compiled\": [], \"ran\": []}\n")
                # A second server can not open the store, and the first one continues.
                @test_throws "database is locked" open_server(folder)
                @test first(send("test", "fault")) == 1
            end
            client = pipeline(`$(joinpath(folder, "giulia")) test main`; stderr = devnull)
            @test !success(client)
        end
    end

    @testset "the answers" begin
        with_server() do server
            function ask(arguments...; input = "")
                answer = answer_request!(server, collect(String, arguments), input)
                return (answer.is_good, chomp(answer.text))
            end
            @test first(ask("set", "main"; input = EXAMPLE))
            @test ask("branch", "agent-a", "main") == (true, """{"branch": "agent-a", "program": 2}""")
            @test ask("set", "agent-a"; input = "function wrap(position::Int)\n    return position < 100\nend") ==
                (true, """{"program": 3, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Bool"}, """ *
                       """"callers": ["advance(State)", "test_wrap()"]}], """ *
                       """"errors": [{"slot": "advance(State)", "line": 2, "message": "field position needs Int, wrap(Int) gives Bool"}, """ *
                       """{"slot": "test_wrap()", "line": 2, "message": "`==` needs two Int or two Bool, it gets Bool and Int"}], "blocked_count": 2}""")
            @test ask("test", "agent-a") ==
                (false, """{"passed": 1, "problems": [], "blocked": [{"test": "test_advance()", "error_in": "advance(State)"}, """ *
                        """{"test": "test_second_step()", "error_in": "advance(State)"}, {"test": "test_wrap()", "error_in": "test_wrap()"}], """ *
                        """"compiled": ["make_state()", "test_make_state()"], "ran": ["test_make_state()"]}""")
            @test ask("show", "agent-a", "advance(State)") ==
                (true, """{"slot": "advance(State)", "text": "function advance(state::State)\\n    return State(wrap(state.position + state.speed), state.speed)\\nend", """ *
                       """"result": null, "callers": ["test_advance()", "test_second_step()"], """ *
                       """"errors": [{"line": 2, "message": "field position needs Int, wrap(Int) gives Bool"}], "blocked_by": null}""")
            @test ask("show", "main", "State") ==
                (true, """{"slot": "State", "text": "struct State\\n    position::Int\\n    speed::Int\\nend", "errors": [], "blocked_by": null}""")
            @test ask("delete", "agent-a", "wrap(Int)") ==
                (true, """{"program": 4, "changes": [{"slot": "wrap(Int)", "change": "removed", "result": {"old": "Bool", "new": null}, """ *
                       """"callers": ["advance(State)", "test_wrap()"]}], "errors": [{"slot": "advance(State)", "line": 2, "message": "there is no function or struct wrap"}, """ *
                       """{"slot": "test_wrap()", "line": 2, "message": "there is no function or struct wrap"}], "blocked_count": 2}""")
            # Both branches change `wrap`. The merge stops, and its repeat gives the definition that holds.
            set_wrap(limit) = "function wrap(position::Int)\n    if position < $limit\n        return position\n    end\n    return 0\nend"
            ask("set", "main"; input = set_wrap(60))
            @test ask("merge", "agent-a", "main") == (false, """{"conflicts": [{"slot": "wrap(Int)", "from": null, "into": $(sprint(write_json, set_wrap(60)))}]}""")
            @test ask("merge", "agent-a", "main", "-"; input = set_wrap(70)) ==
                (true, """{"program": 6, "changes": [{"slot": "wrap(Int)", "change": "changed", "result": {"old": "Int", "new": "Int"}}], "errors": [], "blocked_count": 0}""")
            ask("set", "agent-a"; input = set_wrap(80)), ask("set", "main"; input = set_wrap(90))
            @test first(ask("merge", "agent-a", "main", "wrap(Int)"))
            @test ask("show", "main", "wrap(Int)") == (false, """{"error": "the branch main has no wrap(Int)"}""")

            @test ask("set", "main"; input = "x = 1\nfunction f()\nend") ==
                (false, """{"errors": [{"line": 1, "message": "`x = 1`: the top level holds only `struct` and `function`"}, """ *
                        """{"line": 2, "message": "a path through f ends without `return`"}]}""")
            # An edit gives a function another type, and it adds a caller.
            caller = "function use_number()\n return number() + 1\nend\n"
            @test first(ask("set", "main"; input = "function number()\n return 1\nend"))
            @test contains(last(ask("set", "main"; input = caller * "function number()\n return true\nend")), """"callers": ["use_number()"]""")
            @test ask("test", "nobody") == (false, """{"error": "there is no branch nobody"}""")
            @test ask("tset", "main") == ask() == ask("set") == (false, chomp(Giulia.USAGE))
        end
    end

    @testset "a test that ends in another way runs each time" begin
        with_server() do server
            test(text) = (answer_request!(server, ["set", "main"], text); answer_request!(server, ["test", "main"], ""))
            text = "function f(x::Int)::Int\n return f(x + 1) + 1\nend\nfunction test_stack()\n return f(1) == 1\nend\n"
            expected = """{"passed": 0, "problems": [{"test": "test_stack()", "outcome": "stack_full", "signal": 0, "used": ["f(Int)", "test_stack()"]}], "blocked": [], """
            @test test(text).text == expected * """"compiled": ["f(Int)", "test_stack()"], "ran": ["test_stack()"]}\n"""
            @test test(text).text == expected * """"compiled": [], "ran": ["test_stack()"]}\n"""
            failing = "function test_stack()\n return false\nend"
            @test occursin("\"ran\": [\"test_stack()\"]", test(failing).text) && occursin("\"ran\": []", test(failing).text)
        end
    end

    @testset "random edits give the results of a store without results" begin
        counts = with_store(store -> with_server(server -> compare_test_runs(server, MersenneTwister(10), 150, store)))
        @test counts.differences == 0
        @test counts.kept > counts.ran
        @test counts.changed > 50
    end

    @testset "a fault in the server is an answer, and the server then starts from the store" begin
        with_server() do server
            answer_request!(server, ["set", "main"], EXAMPLE)
            mv(server.runtime_path, server.runtime_path * ".away")
            answer = @test_logs (:error, "a request gave a fault in the server: test main") answer_request!(server, ["test", "main"], "")
            @test !answer.is_good && startswith(answer.text, """{"error": "a fault in the server: """)
            mv(server.runtime_path * ".away", server.runtime_path)
            @test answer_request!(server, ["test", "main"], "").is_good
        end
    end

    @testset "the text of a program gives the same program, and Julia can read it" begin
        random = MersenneTwister(9)
        for text in [EXAMPLE; [make_random_program(random) for _ in 1:50]]
            program = make_program(text)
            written = write_program(program)
            @test Dict(slot => definition.text for (slot, definition) in make_program(written).definitions) ==
                  Dict(slot => definition.text for (slot, definition) in program.definitions)
            @test Core.eval(Module(), Meta.parseall(written)) isa Any
        end
        circle = make_program("struct A\n b::B\nend\nstruct B\n a::A\nend")
        @test length(read_definitions(write_program(circle))) == 2
    end

    @testset "JSON" begin
        @test sprint(write_json, (; a = [1, 2], b = nothing, c = true, d = (; e = "x"), f = String[])) == """{"a": [1, 2], "b": null, "c": true, "d": {"e": "x"}, "f": []}"""
        @test sprint(write_json, "é \" \\ \n \t \x01 \xff") == "\"é \\\" \\\\ \\n \\u0009 \\u0001 \\ufffd\""
    end
end
