using Giulia: compute_layout

load_helpers("AddressState", "Example", "JuliaComparison", "OpenValueProgram", "RandomProgram", "ServerUse", "SystemComparison")

read_position(line) = parse(Int, match(r"\"position\": (-?\d+)", line)[1])

"""
Read the states before the next line of another kind, in a program whose `wrap` has a limit. Return this line and the
position of the last state.
"""
function read_message(process, position, limit)
    positions, expected = Int[], Int[]
    while is_state((line = readline(process);))
        position = position + 2 < limit ? position + 2 : 0
        push!(positions, read_position(line)), push!(expected, position)
    end
    @test positions == expected                       # one check, because the number of states depends on the machine
    return line, position
end

"The memory that a process wrote and does not share, in kB. A page of a file that it only read is private when no other process has it at that moment, so it does not count."
read_private_memory(process) = sum(parse(Int, match[1]) for match in eachmatch(r"Private_(?:Dirty|Hugetlb): +(\d+) kB", read("/proc/$(getpid(process))/smaps_rollup", String)))

const NEW_FIELD = ["    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                   "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)"]
const OTHER_STATE = "State, or a struct in it, changed; the program runs with the old one"

@testset "running program" begin
    @testset "a program takes an edit between two steps, and refuses another state" begin
        with_open_server() do server, send
            send("set", "main"; input = EXAMPLE)
            send("branch", "agent-a", "main")
            with_run(server, "main", 10) do other
                with_run(server, "agent-a", 10) do process
                    set(changes...) = @test first(send("set", "agent-a"; input = replace(EXAMPLE, changes...))) == 0
                    @test readline(process) == """{"program": 2, "changed": ["advance(State)", "make_state()", "wrap(Int)"]}"""
                    @test readline(process) == """{"step": 0, "state": {"position": 0, "speed": 2}}"""
                    for step in 1:30
                        @test readline(process) == """{"step": $step, "state": {"position": $(2step), "speed": 2}}"""
                    end
                    set("< 100" => "< 50")                                                                   # at position 60
                    line, position = read_message(process, 60, 100)
                    @test line == """{"program": 3, "changed": ["wrap(Int)"]}"""
                    next_position = read_position(readline(process))            # a slow edit comes after the position went back to 0
                    @test next_position == (position + 2 < 50 ? position + 2 : 0)
                    set(NEW_FIELD...)
                    line, position = read_message(process, next_position, 50)
                    @test line == """{"program": 4, "refused": "$OTHER_STATE"}"""
                    next_position = read_position(readline(process))                                        # it continues
                    @test next_position == (position == 48 ? 0 : position + 2)
                    set("< 100" => "< 2")                                                                    # the old state comes back
                    line, position = read_message(process, next_position, 50)
                    @test line == """{"program": 5, "changed": ["wrap(Int)"]}"""
                    @test read_position(readline(process)) == 0
                end
                @test all(step -> read_position(readline(other)) == 2step, [readline(other); 0:30][2:end])  # no edit of another branch
            end
        end
    end

    # The selection of a step stays in a table of the process. The code of `describe(Any)` is the same after the edit, and only the supertypes of `Box` change.
    @testset "a call selects another method after an edit of a supertype" begin
        program = """
            abstract type Shape end
            struct Box <: Shape
                size::Int
            end
            struct State
                kind::Int
            end
            function describe(value::Any)
                return 1
            end
            function describe(shape::Shape)
                return 2
            end
            function describe_box(value::Any)
                return describe(value)
            end
            function make_state()
                return State(0)
            end
            function advance(state::State)
                return State(describe_box(Box(1)))
            end
            """
        with_open_server() do server, send
            @test first(send("set", "main"; input = program)) == 0
            with_run(server, "main", 10) do process
                read_kinds(count) = [parse(Int, match(r"\"kind\": (\d)", readline(process))[1]) for _ in 1:count]
                readline(process)
                @test read_kinds(4) == [0, 2, 2, 2]
                for (text, kind) in (replace(program, "struct Box <: Shape" => "struct Box") => 1, program => 2)
                    @test first(send("set", "main"; input = text)) == 0
                    while is_state((line = readline(process);)) end
                    @test startswith(line, "{\"program\": ") && contains(line, "\"changed\": [")
                    @test read_kinds(3) == [kind, kind, kind]
                end
            end
        end
    end

    @testset "what a program takes, and what it refuses" begin
        with_open_server() do server, send
            send("set", "main"; input = EXAMPLE)
            with_run(server, "main") do process
                "Change the example, and return what the program prints about it."
                function change(changes...; command = ["set", "main"])
                    send(command...; input = replace(EXAMPLE, changes...))
                    while is_state((line = readline(process);)) end
                    return match(r"^\{\"program\": \d+, (.*)\}$", line)[1]
                end
                @test startswith(readline(process), "{\"program\": 2")
                @test change("    position::Int" => "    # a comment\n    position::Int") == """"changed": []"""
                @test change("2)\nend" => "3)\nend") == """"changed": []"""                                  # `make_state` ran already
                # The places in memory are the same here, but the values would change their meaning.
                @test change("position::Int\n    speed" => "speed::Int\n    position") == "\"refused\": \"$OTHER_STATE\""
                @test change("return 0" => "return missing_name") == """"refused": "advance(State) can not run, because wrap(Int) has an error\""""
                @test change("function advance(state::State)" => "function advance(state::State)\n    if true\n        return missing_name\n    end") ==
                    """"refused": "advance(State) has an error\""""
                @test change("function advance(state::State)" => "function advance(state::State)\n    if true\n        return 1\n    end") ==
                    """"refused": "advance(State) gives Any and not State\""""
                @test change("    return State(wrap(state.position + state.speed), state.speed)" => "    return state.speed") == """"refused": "advance(State) gives Int and not State\""""
                @test change(; command = ["delete", "main", "advance(State)"]) == """"refused": "the program has no advance(State)\""""
                @test change("make_state()\n    return State(0, 2)" => "make_state()\n    return 0") == """"changed": []"""
            end
        end
    end

    @testset "a program keeps its state when a step can not end" begin
        with_open_server(; time_limit = 0.05) do server, send
            send("set", "main"; input = EXAMPLE)
            with_run(server, "main") do process
                read_fault() = (while is_state((line = readline(process);)) end; line)
                set_wrap(text) = @test first(send("set", "main"; input = "function wrap(x::Int)::Int\n return $text\nend")) == 0
                foreach(_ -> readline(process), 1:6)                                                         # position 8
                set_wrap("8")
                @test read_fault() == """{"program": 3, "changed": ["wrap(Int)"]}"""
                foreach(fault -> begin
                        before = read_private_memory(process)
                        set_wrap(fault == "stack_full" ? "0 - wrap(x + 1)" : "wrap(x + 1)")
                        @test contains(read_fault(), "\"changed\": [\"wrap(Int)\"]")
                        line = read_fault()
                        @test contains(line, "\"fault\": \"$fault\"")
                        # A full stack has 8 MB. The system can give the process a page of 2 MB for a small write, so the limit is half of a stack.
                        @test read_private_memory(process) - before < 4000
                        # An edit that the program does not reach, or does not take, is no reason to try again.
                        send("set", "main"; input = "function unused_$fault()\n return 1\nend")
                        @test contains(read_fault(), "\"changed\": []")
                        send("set", "main"; input = "struct State\n position::Int\nend")
                        @test contains(read_fault(), "\"refused\"")
                        # The field comes back with its number. Without it, this is another field.
                        (; names, short_numbers) = get_program(server.store, "main")
                        speed = only(name * write_low(short_numbers[thing]) for (thing, name) in names if name == "speed")
                        send("set", "main"; input = "struct State\n position::Int\n $speed::Int\nend")
                        @test contains(read_fault(), "\"changed\": []")
                        set_wrap("x + 100")
                        @test contains(read_fault(), "\"changed\": [\"wrap(Int)\"]")
                        step = match(r"\"step\": \d+", line).match
                        @test readline(process) == "{$step, \"state\": {\"position\": 110, \"speed\": 2}}"
                        set_wrap("8"), read_fault()
                        @test read_position(readline(process)) == 8
                    end, ("stack_full", "time_over"))
            end
            send("branch", "fault", "main")
            send("set", "fault"; input = "function make_state()::State\n return State(make_state().position + 1, 2)\nend")
            with_run(server, "fault") do process
                @test readline(process) != "" && readline(process) == """{"step": 0, "fault": "stack_full"}"""
                wait(process)
                @test process.exitcode == 1
            end
        end
    end

    @testset "a broken `provides` names the struct of its value" begin
        with_open_server() do server, send
            send("set", "main"; input = replace(EXAMPLE, "function make_state()\n" => "function make_state()\n    provides(state -> state.speed > 2)\n"))
            with_run(server, "main") do process
                @test startswith(readline(process), "{\"program\": 2")
                line = readline(process)
                @test startswith(line, "{\"step\": 0, \"fault\": \"stopped\"") && endswith(line, "with the value State(0, 2)\"}")
            end
        end
    end

    @testset "a broken declaration names what the run did" begin
        with_open_server() do server, send
            send("set", "main"; input = BROKEN_DECLARATION_EXAMPLE)
            with_run(server, "main") do process
                @test startswith(readline(process), "{\"program\": 2")
                line = readline(process)
                @test startswith(line, "{\"step\": 0, \"fault\": \"stopped\"") && endswith(line, " declares the fact $(Compiler.FACT_MAKES_NOTHING), and its run made a value\"}")
            end
        end
    end

    @testset "a selection that stops names the call and its methods as the program shows them" begin
        with_open_server() do server, send
            send("set", "main"; input = STOPPED_SELECTION_EXAMPLE)
            with_run(server, "main") do process
                @test startswith(readline(process), "{\"program\": 2")
                @test readline(process) == """{"step": 0, "fault": "stopped", "reason": "$STOPPED_SELECTION"}"""
            end
        end
    end

    @testset "a program that runs finds a field by its name of now" begin
        with_open_server() do server, send
            send("set", "main"; input = FOUND_FIELD_RUN)
            with_run(process -> (@test edit_found_field_run(send, process) == FOUND_FIELD_RUN_LINES), server, "main")
        end
    end

    @testset "a throw without a `catch` ends the step with the print of the exception" begin
        with_open_server() do server, send
            thrown = """
                function make_state()
                    try
                        error("taken")
                    catch
                    end
                    state = State(7, 1)
                    if state.position == 7
                        throw(state)
                    end
                    return state
                end"""
            send("set", "main"; input = replace(EXAMPLE, "function make_state()\n    return State(0, 2)\nend" => thrown))
            with_run(server, "main") do process
                @test startswith(readline(process), "{\"program\": 2")
                @test readline(process) == """{"step": 0, "fault": "stopped", "reason": "State(7, 1)"}"""
            end
        end
    end

    @testset "a stop by a person ends the program, in a step and between two steps" begin
        # The program sends the signal of Ctrl-C, or `SIGTERM`, to its own process, so the place of the stop is the same in each run. The function of `atexit` writes with C, so the
        # program needs no library.
        write_press(number) = """
            const LIBC = "libc.so.6"
            function write_end()
                ccall((:write, LIBC), Int, (Int32, Ptr{UInt8}, Int), Int32(1), "the end\\n", 8)
                return nothing
            end
            function press(position::Int)
                Base._wait2(nothing, Task(write_end))
                ccall((:raise, LIBC), Int32, (Int32,), Int32($number))
                while position > 0
                    position = position + 1
                end
                return position
            end
            """
        read_rest(process) = (lines = readlines(process); wait(process); (lines, process.termsignal))
        with_open_server() do server, send
            state_line = "{\"step\": 1, \"state\": {\"position\": 0, \"speed\": 2}}"
            # Ctrl-C ends the program with the line of the step, and `SIGTERM` after the functions of `atexit`.
            for (branch, limit, number, rest) in (("in-step", "press(state.position)", Base.SIGINT, ["{\"step\": 1, \"fault\": \"stopped\", \"reason\": \"InterruptException()\"}"]),
                                                  ("at-end", "press(0)", Base.SIGINT, [state_line]), ("end-in-step", "press(state.position)", Base.SIGTERM, ["the end"]),
                                                  ("end-at-end", "press(0)", Base.SIGTERM, [state_line, "the end"]))
                send("branch", branch, "main")
                program = replace(EXAMPLE, "State(0, 2)" => "State(1, 2)", "wrap(state.position + state.speed)" => limit) * write_press(number)
                @test first(send("set", branch; input = program)) == 0
                with_run(server, branch) do process
                    @test startswith(readline(process), "{\"program\": ")
                    @test readline(process) == """{"step": 0, "state": {"position": 1, "speed": 2}}"""
                    @test read_rest(process) == (rest, number)
                end
            end
            send("branch", "between", "main")
            @test first(send("set", "between"; input = EXAMPLE)) == 0
            for number in (Base.SIGINT, Base.SIGTERM)
                with_run(server, "between", 3_600_000) do process
                    readline(process)
                    @test readline(process) == """{"step": 0, "state": {"position": 0, "speed": 2}}"""
                    kill(process, number)
                    @test read_rest(process) == (String[], number)
                end
            end
        end
    end

    @testset "the program table grows with the program" begin
        with_open_server() do server, send
            send("set", "main"; input = "function make_state()\n return 1\nend\nfunction keep(x::Int)\n return x\nend\nfunction advance(state::Int)\n return keep(state)\nend")
            with_run(server, "main") do process
                @test readline(process) == """{"program": 2, "changed": ["advance(Int)", "keep(Int)", "make_state()"]}"""
                @test readline(process) == """{"step": 0, "state": 1}"""
                send("set", "main"; input = join("function unused_$i()\n return $i\nend\n" for i in 1:5000))
                send("set", "main"; input = "function advance(state::Int)\n return add(keep(state))\nend\nfunction add(state::Int)\n return state * 3\nend")
                while !contains((line = readline(process);), "add(Int)") end
                @test line == """{"program": 4, "changed": ["add(Int)", "advance(Int)"]}"""
                @test [match(r"\"state\": (\d+)", readline(process))[1] for _ in 1:3] == ["3", "9", "27"]
            end
        end
    end

    @testset "the end of a program, and of its server" begin
        with_open_server() do server, send
            @test send("run", "main") == (1, "{\"error\": \"the program has no make_state()\"}\n")
            @test send("run", "nobody") == (1, "{\"error\": \"there is no branch nobody\"}\n")
            send("set", "main"; input = replace(EXAMPLE, "return 0" => "return missing_name"))
            @test send("run", "main") == (1, "{\"error\": \"advance(State) can not run, because wrap(Int) has an error\"}\n")
            send("set", "main"; input = EXAMPLE)
            @test all(pause -> contains(last(send("run", "main", pause)), "the pause is a number"), ("x", "-1", "3600001"))
            with_run(process -> @test(readline(process) != "" && length(server.runs) == 1), server, "main")
            @test wait_until(() -> isempty(server.runs))
            @test isempty(server.store.code_uses)
        end
        mktempdir() do folder
            errors = IOBuffer()
            process = with_server_process(folder) do send
                send("set", "main"; input = EXAMPLE)
                process = open(pipeline(ignorestatus(`$(joinpath(folder, "giulia")) run main 1`); stderr = errors))
                @test readline(process) != ""
                process
            end
            read(process), wait(process)
            @test process.exitcode == 100
            @test String(take!(errors)) == "the server stopped, so the program stops too\n"
        end
    end

    @testset "a fault in the server leaves the program as it is" begin
        # The log belongs to the task that starts the server.
        @test_logs (:error, "an update of a program gave a fault in the server") with_open_server() do server, send
            send("set", "main"; input = EXAMPLE)
            with_run(server, "main") do process
                foreach(_ -> readline(process), 1:2)
                close(server.store.code_file)
                set_without_tests(server, "main", replace(EXAMPLE, "< 100" => "< 50"))
                line, position = read_message(process, 0, 100)
                @test startswith(line, "{\"program\": 3, \"refused\": \"a fault in the server: ")
                @test read_position(readline(process)) == (position == 98 ? 0 : position + 2)
            end
        end
    end

    @testset "a float in the state is a number of JSON, and NaN and Inf are texts" begin
        with_open_server() do server, send
            send("set", "main"; input = """
                struct State
                    size::Float64
                    part::Float32
                    flag::Bool
                end
                function make_state()
                    return State(1.0e16, 1.5f0, true)
                end
                function advance(state::State)
                    return State(state.size * -1.0e300, state.part - state.part / 0.0f0, !state.flag)
                end
                """)
            with_run(server, "main") do process
                @test startswith(readline(process), """{"program": 2""")
                @test [readline(process) for _ in 1:3] == ["""{"step": 0, "state": {"size": 1.0e16, "part": 1.5, "flag": true}}""",
                                                           """{"step": 1, "state": {"size": "-Inf", "part": "-Inf", "flag": false}}""",
                                                           """{"step": 2, "state": {"size": "Inf", "part": "NaN", "flag": true}}"""]
            end
        end
    end

    @testset "a character in the state is a text of JSON with its repr" begin
        with_open_server() do server, send
            send("set", "main"; input = """
                struct State
                    letter::Char
                    count::Int8
                end
                function make_state()
                    return State('"', Int8(0))
                end
                function advance(state::State)
                    letters = ['\\\\', 'é', Char(0), Char(8203), String(copy([UInt8(192), UInt8(128)]))[1]]
                    return State(letters[Int(state.count) + 1], state.count + Int8(1))
                end
                """)
            with_run(server, "main") do process
                @test startswith(readline(process), """{"program": 2""")
                @test [readline(process) for _ in 1:6] == ["""{"step": 0, "state": {"letter": "'\\"'", "count": 0}}""",
                                                           """{"step": 1, "state": {"letter": "'\\\\\\\\'", "count": 1}}""",
                                                           """{"step": 2, "state": {"letter": "'é'", "count": 2}}""",
                                                           """{"step": 3, "state": {"letter": "'\\\\0'", "count": 3}}""",
                                                           """{"step": 4, "state": {"letter": "'\\\\u200b'", "count": 4}}""",
                                                           """{"step": 5, "state": {"letter": "'\\\\xc0\\\\x80'", "count": 5}}"""]
            end
        end
    end

    @testset "a symbol in the state is a text of JSON with its repr" begin
        with_open_server() do server, send
            send("set", "main"; input = """
                struct State
                    name::Symbol
                    count::Int8
                end
                function make_state()
                    return State(:size, Int8(0))
                end
                function advance(state::State)
                    names = [Symbol("a b"), Symbol("=="), :push!, Symbol("é")]
                    return State(names[Int(state.count) + 1], state.count + Int8(1))
                end
                """)
            with_run(server, "main") do process
                @test startswith(readline(process), """{"program": 2""")
                @test [readline(process) for _ in 1:5] == ["""{"step": 0, "state": {"name": ":size", "count": 0}}""",
                                                           """{"step": 1, "state": {"name": "Symbol(\\"a b\\")", "count": 1}}""",
                                                           """{"step": 2, "state": {"name": ":(==)", "count": 2}}""",
                                                           """{"step": 3, "state": {"name": ":push!", "count": 3}}""",
                                                           """{"step": 4, "state": {"name": ":é", "count": 4}}"""]
            end
        end
    end

    @testset "an address of C in the state is a text of JSON with its repr" begin
        with_open_server() do server, send
            send("set", "main"; input = ADDRESS_STATE_PROGRAM)
            with_run(server, "main") do process
                @test startswith(readline(process), """{"program": 2""")
                @test [readline(process) for _ in 1:3] == ADDRESS_STATE_LINES
                send("set", "main"; input = ADDRESS_STATE_EDIT)
                @test read_edit_line(process) == """{"program": 3, "changed": []}"""
            end
        end
    end

    @testset "a struct has the same form in memory as in Julia" begin
        # A state holds values of exact types only.
        random = MersenneTwister(21)
        for _ in 1:10
            program = make_program(make_random_program(random; struct_count = 5, open_types = false))
            structs = [definition for definition in values(program.definitions) if definition isa StructDefinition]
            julia_module = load_in_julia(Giulia.Program(Dict{String,Giulia.Definition}(definition.name => definition for definition in structs)))
            @test all(structs) do definition
                type = Base.invokelatest(getglobal, julia_module, Symbol(definition.name))
                layout = compute_layout(structs, definition.name)
                return layout.size == sizeof(type) && layout.offsets == fieldoffset.(type, 1:fieldcount(type))
            end
        end
    end

    @testset "random edits give the states of Julia" begin
        # A small round. The comparison `programs` of `run-comparisons.jl` does the large rounds, with new seeds.
        counts = compare_runs(MersenneTwister(41), 1, 40)
        @test counts[:different] == 0
        @test counts[:equal] > 100
        @test counts[:taken] > 15 && counts[:refused] > 3
    end
end
