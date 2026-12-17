using Giulia: answer_requests!, compute_layout, get_branch_state!, open_socket

"Call a function with a server that answers commands in this process, and with a function that sends a command to it."
function with_open_server(action; options...)
    with_server(; options...) do server
        listener = open_socket(server)
        @async answer_requests!(server, listener)
        send(arguments...; input = "") = send_command(dirname(server.runtime_path), arguments...; input)
        try
            action(server, send)
        finally
            close(listener)
        end
    end
end

"Run the program of a branch with the command `giulia run`. Each `readline` of the process gives a line, or \"\" after its end."
function with_run(action, server, branch, pause = 1)
    process = open(ignorestatus(`$(server.runtime_path) run $branch $pause`))
    try
        with_time_limit(() -> action(process), process)
    finally
        kill(process, Base.SIGKILL)
        wait(process)
    end
end

const STOP_SIGNAL, CONTINUE_SIGNAL = 19, 18

is_state(line) = startswith(line, "{\"step\"") && !contains(line, "fault")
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

"The memory that a process does not share, in kB."
read_private_memory(process) = sum(parse(Int, match[1]) for match in eachmatch(r"Private_\w+: +(\d+) kB", read("/proc/$(getpid(process))/smaps_rollup", String)))

"Wait until a condition holds, and return whether it holds in time."
wait_until(condition) = timedwait(condition, 10.0; pollint = 0.005) == :ok

const NEW_FIELD = ["    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                   "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)"]
const OTHER_STATE = "State, or a struct in it, changed; the program runs with the old one"

"""
Run random programs in which each state has the results of some functions, and make random edits. Julia runs the same
programs, one step for each step of the process. After each edit, another agent makes new code in its own branch, and
deletes the old code of the store. Return how many steps were equal and how many differed, and how many
edits the programs took and refused.
"""
function compare_runs(random, program_count, edit_count)
    counts = Dict(name => 0 for name in (:equal, :different, :taken, :refused))
    for _ in 1:program_count
        with_open_server(; draw_seed = make_seed_source(1)) do server, send
            text = make_random_steps(random)
            first(send("set", "main"; input = text)) == 0 || error("the program is not correct:\n$text")
            send("branch", "other", "main")
            send("set", "other"; input = "function test_steps()\n return advance(make_state()).count == 1\nend")
            with_run(server, "main") do process
                state = nothing
                steps = load_steps(get_checked_program(server.store, "main"))
                first_type = steps.type                                    # the process prints the names of its first fields
                show(state) = "\"state\": $(write_state(convert_state(first_type, state)))}"
                versions = [get_program(server.store, "main")]
                for edit_index in 0:edit_count
                    if edit_index > 0
                        definitions = get_named_program(server.store, "main").definitions
                        number, choice = get_program_number(server.store, "main"), rand(random)
                        if choice < 0.3
                            restore_program!(server, "main", rand(random, versions))
                        elseif choice < 0.4
                            change_struct!(random, send, definitions)
                        else
                            slot = rand(random, sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition]))
                            send("set", "main"; input = make_edit(random, definitions[slot]))
                        end
                        number == get_program_number(server.store, "main") && continue
                        push!(versions, get_program(server.store, "main"))
                        send("set", "other"; input = last(send("show", "main"))), send("test", "other"), send("collect")
                    end
                    while is_state((line = readline(process);))
                        state = steps.advance(state)
                        counts[contains(line, show(state)) ? :equal : :different] += 1
                    end
                    new_steps = load_steps(get_checked_program(server.store, "main"))
                    can_take = new_steps !== nothing && new_steps.form == steps.form
                    can_take == contains(line, "\"changed\"") || (counts[:different] += 1)
                    counts[can_take ? :taken : :refused] += 1
                    can_take && (steps = new_steps)
                    state = edit_index == 0 ? steps.make_state() : convert_state(steps.type, state)
                    if edit_index == 0
                        counts[contains(readline(process), show(state)) ? :equal : :different] += 1
                    end
                    # One step or more after each edit, so that an edit does not hide the one before it.
                    state = steps.advance(state)
                    counts[contains(readline(process), show(state)) ? :equal : :different] += 1
                end
            end
        end
    end
    return counts
end

"A random program with a state. `advance` puts the results of random functions into the next state."
function make_random_steps(random)
    text = make_random_program(random; function_count = 12)
    program = make_program(text)
    result_types = sort!(collect(find_result_types(program)); by = first)
    chosen = [rand(random, result_types) for _ in 1:4]
    fields = ["count" => "Int"; ["y$index" => type for (index, (_, type)) in enumerate(chosen)]]
    make_value(type) = type == "Int" ? string(rand(random, 0:9)) : type == "Bool" ? string(rand(random, Bool)) :
                       "$type($(join((make_value(field.type) for field in program.definitions[type].fields), ", ")))"
    function make_argument(type)
        places = ["state.$name" for (name, other) in fields if other == type]
        return isempty(places) ? make_value(type) : rand(random, places)
    end
    calls = ["$(program.definitions[slot].name)($(join((make_argument(argument.type) for argument in program.definitions[slot].arguments), ", ")))" for (slot, _) in chosen]
    return """
        $text
        struct State
        $(join(("    $name::$type" for (name, type) in fields), "\n"))
        end
        function make_state()
            return State($(join((make_value(type) for (_, type) in fields), ", ")))
        end
        function advance(state::State)
            return State($(join(["state.count + 1"; calls], ", ")))
        end
        """
end

"Rename a field of a struct, or write the struct with another field in the place of it. Then the uses of the field change too, or they stay."
function change_struct!(random, send, definitions)
    slot = rand(random, sort!([slot for (slot, definition) in definitions if definition isa StructDefinition && !isempty(definition.fields)]))
    name, choice = rand(random, definitions[slot].fields).name, rand(random)
    choice < 0.6 && return send("rename", "main", "$slot.$name", "z$name")
    change(text) = replace(text, Regex("\\b$name\\b") => "z$name")
    return send("set", "main"; input = choice < 0.8 ? change(definitions[slot].text) : join((change(definition.text) for (_, definition) in definitions), "\n"))
end

"Give a branch an older program. It has the things with the numbers that they had."
function restore_program!(server, branch, program)
    known = get_branch_state!(server, branch)
    changes = Giulia.find_changes(known.checked.program, program)
    return Giulia.put_branch_state!(server, branch, known, [known.number], Giulia.EditedProgram(program, changes, Set()))
end

"The fields in a type of a program, each with its number and its type."
function get_form(program, type)
    definition = get(program.definitions, type, nothing)
    return definition === nothing ? type : [(field.name, get_form(program, field.type)) for field in definition.fields]
end

"The functions of a program in Julia, or `nothing` when `advance` can not run. Julia interprets them, because each edit makes a new module."
function load_steps(numbered)
    state_thing = only(thing for (thing, name) in numbered.program.names if name == "State" && haskey(numbered.program.contents, thing))
    program = make_named_program(numbered)
    checked = make_checked_program(program)
    haskey(Giulia.find_obstacles(checked.checks), "advance(State)") && return nothing
    definitions = filter(((slot, _),) -> is_valid(checked.checks[slot]), program.definitions)
    julia_module = load_in_julia(Giulia.Program(definitions); is_interpreted = true)
    call(name) = (arguments...) -> Base.invokelatest(getglobal, julia_module, name) |> f -> Base.invokelatest(f, arguments...)
    return (; form = get_form(numbered.program, state_thing), type = Base.invokelatest(getglobal, julia_module, :State), make_state = call(:make_state), advance = call(:advance))
end

"The state as a value of the struct `type`, which can be in another module of Julia."
convert_state(type, value) = value isa Union{Int,Bool} ? value :
    Base.invokelatest(type, (convert_state(field_type, getfield(value, index)) for (index, field_type) in enumerate(fieldtypes(type)))...)

get_fields(value) = value isa Union{Int,Bool} ? value : NamedTuple{fieldnames(typeof(value))}(ntuple(index -> get_fields(getfield(value, index)), fieldcount(typeof(value))))
write_state(value) = sprint(write_json, get_fields(value))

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
                    @test read_position(readline(process)) == 0
                    set(NEW_FIELD...)
                    line, position = read_message(process, 0, 50)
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
                @test change("return 0" => "return false") == """"refused": "advance(State) can not run, because wrap(Int) has an error\""""
                @test change("function advance(state::State)" => "function advance(state::State)\n    if true\n        return 1\n    end") ==
                    """"refused": "advance(State) has an error\""""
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
                        set_wrap(fault == "stack_full" ? "0 - wrap(x + 1)" : "wrap(x + 1)")
                        @test contains(read_fault(), "\"changed\": [\"wrap(Int)\"]")
                        line = read_fault()
                        @test contains(line, "\"fault\": \"$fault\"")
                        @test read_private_memory(process) < 1000                                            # a full stack has 8 MB
                        # An edit that the program does not reach, or does not take, is no reason to try again.
                        send("set", "main"; input = "function unused_$fault()\n return 1\nend")
                        @test contains(read_fault(), "\"changed\": []")
                        send("set", "main"; input = "struct State\n position::Int\nend")
                        @test contains(read_fault(), "\"refused\"")
                        # The field comes back with its number. Without it, this is another field.
                        speed = only(thing for (thing, name) in get_program(server.store, "main").names if name == "speed")
                        send("set", "main"; input = "struct State\n position::Int\n var\"speed$speed\"::Int\nend")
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
            send("set", "main"; input = replace(EXAMPLE, "return 0" => "return false"))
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
                send("set", "main"; input = replace(EXAMPLE, "< 100" => "< 50"))
                line, position = read_message(process, 0, 100)
                @test startswith(line, "{\"program\": 3, \"refused\": \"a fault in the server: ")
                @test read_position(readline(process)) == (position == 98 ? 0 : position + 2)
            end
        end
    end

    @testset "a struct has the same form in memory as in Julia" begin
        random = MersenneTwister(21)
        for _ in 1:10
            program = make_program(make_random_program(random; struct_count = 5))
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
        counts = compare_runs(MersenneTwister(27), 2, 40)
        @test counts[:different] == 0
        @test counts[:equal] > 100
        @test counts[:taken] > 20 && counts[:refused] > 10
    end
end
