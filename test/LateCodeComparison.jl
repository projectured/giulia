# The proof that a run of the tests can wait for the machine code of a function at its first call. Three servers get the same random commands. The first one makes all code before the tests. The
# other two make a function only when a test calls it, one of them with one processor. All answers are equal, and all stores have the same rows, apart from the blocks of the functions that no test
# called. A fifth of the commands also go to a copy of a store, where a process of the server ends with signal 9 at a random moment, or where LLVM can not compile a random function.

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "RandomEdit", "StoreUse", "SystemComparison", "WorkOrderComparison")

"An answer without the functions that the server compiled for it. A server that waits for the calls compiles fewer."
remove_compiled(text) = replace(text, r"\"compiled(_count)?\": (\[[^\]]*\]|\d+)" => "\"compiled\"")

"The machine code of each function in a store, by the number of its text for LLVM and that of its processor."
function read_blocks(folder)
    code = read(only(joinpath(folder, name) for name in list_code_files(folder)))
    return Dict((answer, machine) => code[place-7:place+size] for (answer, machine, place, size) in run_store_query(folder, "SELECT answer, machine, place, size FROM code"))
end

"Print the tables that differ in the stores of two folders, and return whether there is none. With `has_fewer_blocks`, the first store can have fewer blocks of machine code."
function compare_stores(place, folder, other_folder; has_fewer_blocks = false)
    store, other_store = read_whole_store(folder), read_whole_store(other_folder)
    is_equal = true
    for table in sort!(collect(keys(merge(store, other_store))))
        has_fewer_blocks && startswith(table, "code") && table != "code_file" && continue
        rows, other_rows = get(store, table, nothing), get(other_store, table, nothing)
        rows == other_rows && continue
        is_equal = false
        println("The table $table differs $place", first(string(setdiff(rows, other_rows)), 500), "\n", first(string(setdiff(other_rows, rows)), 500))
    end
    if has_fewer_blocks
        blocks, other_blocks = read_blocks(folder), read_blocks(other_folder)
        for (key, block) in blocks
            get(other_blocks, key, nothing) == block && continue
            is_equal = false
            println("The block of the text $(first(key)) differs $place")
        end
    end
    return is_equal
end

"Copy the store of a server that does not run."
function copy_store(folder, other_folder)
    mkpath(other_folder)
    foreach(name -> cp(joinpath(folder, name), joinpath(other_folder, name); force = true), filter(startswith(r"store\.sqlite|code-"), readdir(folder)))
    return other_folder
end

"""
Send an edit to a server that makes the code late, and send `SIGKILL` to one of the processes of this request: at a random moment of the first `time` seconds, or, in half of the cases, soon after the start of the
tests. Then the store is good, no process of the request runs any more, and the same edit and a new run of the tests give the answers of a server without a fault, which `ask_expected` gives. Return whether this
holds, and which process got the signal: `:killed_runs` for one that ran tests, `:killed_makers` for a compile process beside it, `:killed_others`, or `nothing`.
"""
function check_killed_edit(random, folder, branch, input, options, time, ask_expected)
    server = start_new_server(folder; options..., late_code = 0, errors = devnull)
    try
        send(arguments...; input = "") = send_command(folder, arguments...; input)
        send("test", branch)
        read_number() = match(r"^# program (\d+)", last(send("show", branch)))[1]
        number, root = read_number(), getpid(server)
        old = Set(process.id for process in list_process_tree(root))
        request = @async send_request(folder, ["set", branch, "--from", number], input)
        waits_for_run, pause, killed = rand(random, Bool), rand(random), nothing
        waits_for_run || sleep(time * pause)
        while killed === nothing && !istaskdone(request)
            made = filter(process -> !(process.id in old), list_process_tree(root))
            place = findfirst(process -> contains(process.command, "run-tests"), made)
            if waits_for_run && place !== nothing
                # The tests of a random program need some hundredths of a second.
                Libc.systemsleep(0.03 * pause)
                waits_for_run = false
            elseif !waits_for_run && !isempty(made)
                parent = place === nothing ? 0 : made[place].parent
                # Beside the tests, the processes of the request that only wait are of no interest.
                process = rand(random, filter(process -> parent == 0 || process.parent == parent || contains(process.command, "run-tests"), made))
                ccall(:kill, Cint, (Cint, Cint), process.id, 9) == 0 || continue
                killed = contains(process.command, "run-tests") ? :killed_runs : process.parent == parent ? :killed_makers : :killed_others
            end
            pause_look()
        end
        first_answer = fetch(request)
        is_quiet = timedwait(() -> !any(process -> process.depth > 2 || contains(process.command, "run-tests"), list_process_tree(root)), 20; pollint = 0.01) == :ok
        is_quiet || println("Processes of a request run after its end: ", list_process_tree(root))
        faults = find_block_faults(folder)
        isempty(faults) || println("The code file has faults after a kill: ", faults)
        read_number() == number && send("set", branch; input)
        place = "after a process got SIGKILL, with the first answer $first_answer and the input\n$input"
        is_equal = compare_results(place, remove_compiled(last(send("test", branch, "--again"))), ask_expected("test", branch, "--again"))
        is_equal &= compare_results(place, last(send("show", branch)), ask_expected("show", branch))
        return is_equal && is_quiet && isempty(faults), killed
    finally
        kill(server, Base.SIGKILL)
        wait(server)
    end
end

"""
The number of the text for LLVM of each function in the newest check of a program in a store, by the text of its slot, such as `~nr7ft9ukcr(Int)`, and the slot of each test by its name.
"""
function list_code_texts(folder, program)
    answers = read_numbered_answers(folder, program)
    texts = Dict(slot => number for ((slot, kind), (number, text)) in answers if kind == Giulia.CompilerInJulia.ASK_CODE && contains(text, r"^define "m))
    tests = Dict("$name()" => "$thing()" for ((thing, kind), (_, name)) in answers if kind == Giulia.CompilerInJulia.ASK_NAME && startswith(name, "test_"))
    return texts, tests
end

"""
Break the text for LLVM of a random function in copies of three stores, whose servers make all code before the tests, make it late, and make it late with one processor. A server that makes the code late
blocks only the tests that used the function in an earlier run, and gives the other ones their outcome from before. When no function has a copy in its callers, it blocks each test that used the function.
Return whether this holds, and how many tests a late server ran that the first server blocks.
"""
function check_planted_fault(random, folders, branch, program, settings)
    texts, tests = list_code_texts(folders[2], program)
    isempty(texts) && return true, 0
    slot = rand(random, sort!(collect(keys(texts))))
    number = only(only(run_store_query(folders[2], "SELECT MAX(number) FROM texts WHERE text = ?", slot)))
    answers = map(folders, ((;), (; late_code = 0), (; late_code = 0, has_one_processor = true))) do folder, options
        options = (; options..., settings, errors = devnull)
        ask(send) = send("test", branch, "--again")
        before = with_new_server(ask, folder; options...)
        run_store_query(folder, "UPDATE texts SET text = replace(text, char(10) || '}', char(10) || 'planted }') WHERE number = ?", texts[slot])
        run_store_query(folder, "DELETE FROM code")
        return before, with_new_server(ask, folder; options...)
    end
    place = "with a fault in the text for LLVM of $slot"
    is_equal = compare_results(place, last(answers[2]), last(answers[3]))
    (whole_before, whole), (before, late) = [read_json_answer.(pair) for pair in answers[1:2]]
    list_blocked(answer) = Set(entry["test"] for entry in answer["blocked"])
    list_outcomes(answer) = Dict(entry["test"] => entry["outcome"] for entry in answer["problems"])
    count_tests(answer) = answer["passed"] + length(answer["problems"]) + length(answer["blocked"])
    blocked, whole_blocked = setdiff(list_blocked(late), list_blocked(before)), setdiff(list_blocked(whole), list_blocked(whole_before))
    is_equal &= compare_results("$place: the tests that only a late server blocks", setdiff(blocked, whole_blocked), Set())
    is_equal &= compare_results("$place: the outcomes of the tests that ran", list_outcomes(late), filter(((test, _),) -> !(test in blocked), list_outcomes(before)))
    is_equal &= compare_results("$place: the count of the tests", count_tests(late), count_tests(before))
    is_equal &= compare_results("$place: whether the answer names a function without code", contains(get(late, "error", ""), "the machine code of "), !isempty(blocked))
    # The functions that ran, for each run of the text of a test.
    runs = Dict{Int,Vector{Vector{Int32}}}()
    for (text, slots) in run_store_query(folders[2], "SELECT test, slots FROM runs")
        push!(get!(Vector{Vector{Int32}}, runs, text), reinterpret(Int32, collect(codeunits(slots))))
    end
    for (test, test_slot) in tests
        # A test that an error in the program blocks did not run now, but the store can have a run from before the error.
        test in list_blocked(before) && continue
        # A test that ran with other methods before has more than one run in the store.
        used = [number in slots for slots in get(runs, get(texts, test_slot, 0), Vector{Int32}[])]
        (isempty(used) || settings == "" && !(test in blocked)) && continue
        is_equal &= compare_results("$place: whether $test is blocked, and in which of its runs it used the function: $used", (test in blocked) in used, true)
    end
    return is_equal, length(setdiff(whole_blocked, blocked))
end

"Send random commands to the three servers, and compare their answers and their stores after each command."
function compare_late_code(random, command_count)
    counts = Dict(name => 0 for name in (:different, :refused, :merges, :builds, :uncalled, :killed_runs, :killed_makers, :killed_others, :planted, :kept_tests))
    settings = rand(random, ("", "copy limit=0"))
    options = (; seed = rand(random, 1:1_000_000), settings)
    mktempdir() do folder
        places = [joinpath(folder, name) for name in ("whole", "late", "one")]
        function start()
            late_code = rand(random, (0, 0, 0, 4))
            return [start_new_server(places[1]; options..., late_code = nothing), start_new_server(places[2]; options..., late_code), start_new_server(places[3]; options..., late_code, has_one_processor = true)]
        end
        stop(processes) = foreach(process -> (kill(process, Base.SIGKILL); wait(process)), processes)
        processes, edit_time = start(), 0.2
        function send(arguments...; input = "")
            answers = [send_command(place, arguments...; input) for place in places]
            name = "after $(join(arguments, ' ')), with the input\n$input\n"
            code, text = first(answers)
            is_equal = compare_results("in the answer of a late run $name", answers[2], answers[3])
            is_equal &= compare_results("in the answer of a late run, and of a run with all code, $name", (first(answers[2]), remove_compiled(last(answers[2]))), (code, remove_compiled(text)))
            is_equal &= compare_stores("in the stores of two late runs $name", places[2], places[3])
            is_equal &= compare_stores("in the store of a late run, and of a run with all code, $name", places[2], places[1]; has_fewer_blocks = true)
            counts[:different] += !is_equal
            counts[:refused] += code != 0
            return text
        end
        read_definitions(branch) = make_named_program(remove_group_lines(Giulia.remove_head(last(send_command(places[1], "show", branch))))).definitions
        try
            send("set", "main"; input = make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE))
            branches = ["main"]
            for index in 1:command_count
                branch, choice, definitions = rand(random, branches), rand(random), nothing
                if choice < 0.08 && length(branches) < 4
                    send("branch", "agent-$index", branch)
                    push!(branches, "agent-$index")
                elseif choice < 0.2 && length(branches) > 1
                    send("merge", rand(random, filter(!=(branch), branches)), branch, "--all")
                    counts[:merges] += 1
                elseif choice < 0.3
                    tests = sort!([slot for slot in keys(read_definitions(branch)) if startswith(slot, "test_") && endswith(slot, "()")])
                    isempty(tests) && continue
                    send("set", branch; input = "function start_test()::Int\n    $(rand(random, tests))\n    return 0\nend\n")
                    # Each store has all code of the function then, and the bytes of the file do not depend on the way to it.
                    files = map(places) do place
                        path = joinpath(folder, "executable")
                        rm(path; force = true)
                        answer = send_command(place, "build", branch, "start_test()", path)
                        return isfile(path) ? read(path) : answer
                    end
                    counts[:different] += !compare_results("in the bytes of an executable", length(unique(files)), 1)
                    counts[:builds] += first(files) isa Vector{UInt8}
                elseif choice < 0.4
                    send("test", branch, "--again")
                elseif choice < 0.5
                    program = parse(Int, match(r"^# program (\d+)", last(send_command(places[1], "show", branch)))[1])
                    stop(processes)
                    is_equal, kept_count = check_planted_fault(random, [copy_store(place, place * "-planted-$index") for place in places], branch, program, settings)
                    counts[:different] += !is_equal
                    counts[:kept_tests] += kept_count
                    counts[:planted] += 1
                    processes = start()
                else
                    definitions = read_definitions(branch)
                    slots = sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition])
                    slot = rand(random, slots)
                    if choice < 0.55
                        send("delete", branch, slot)
                    else
                        input = make_edit(random, definitions[slot])
                        is_killed = choice > 0.8
                        if is_killed
                            stop(processes)
                            copy_store(places[2], places[2] * "-killed-$index")
                            processes = start()
                        end
                        edit_time = @elapsed code = first(send_command(places[1], "set", branch; input))
                        foreach(place -> send_command(place, "set", branch; input), places[2:3])
                        send("test", branch)
                        if is_killed && code == 0
                            is_equal, killed = check_killed_edit(random, places[2] * "-killed-$index", branch, input, options, edit_time,
                                                                 remove_compiled ∘ send)
                            counts[:different] += !is_equal
                            killed === nothing || (counts[killed] += 1)
                        end
                    end
                end
                counts[:different] > 0 && break
            end
            counts[:uncalled] = length(read_blocks(places[1])) - length(read_blocks(places[2]))
        finally
            stop(processes)
        end
    end
    return NamedTuple(counts)
end
