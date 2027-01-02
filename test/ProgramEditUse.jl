# A program that edits itself with `edit_program`, and the comparison of its versions with those of `giulia set` in another store.

load_helpers("PreparedStore", "RandomEdit", "RandomProgram")

"""
The program waits for a text with a byte 4 at its end, and answers with the version and the program of the branch, or with the reason why the store does not have the edit. A text can start with a
line `# branch <name>` or `# from <number>`.
"""
const EDITING_PROGRAM = """
    # group main.gl
    function read_edit_text()
        bytes = UInt8[]
        byte = compiler_make_bytes(1)
        while compiler_read_bytes!(0, byte, 1, 1) == 1 && byte[1] != 4
            push!(bytes, byte[1])
        end
        return compiler_make_text(bytes)
    end

    # The process keeps the questions with a fault of the program that its last edit made. They must be those that the store gives. Each written edit
    # keeps them for its own program, and a refused one for the program where it started.
    function find_wrong_faults(is_written::Bool)
        new_code = compiler_get_new_code()
        known = new_code.faults
        if known.check == 0
            return ""
        end
        store = compiler_make_own_connection(new_code.own, compiler_open_store(compiler_combine_texts([new_code.own.folder, "/"])))
        try
            compiler_start_reading!(store)
            bound = compiler_open_program(store, new_code.edited == 0 ? new_code.own.program : new_code.edited)
            link = bound.program.store
            if known.collect_count != link.collect_count || !is_written && known.check != link.check
                return ""
            end
            asked = compiler_list_fault_questions(bound)
            if known.check != link.check || known.questions != asked
                return string("fault the check ", link.check, " has the faults ", asked, " and not ", known.questions, " of ", known.check, "; ")
            end
        finally
            compiler_disconnect_store!(store)
        end
        return ""
    end

    function answer_edits()
        while true
            text = read_edit_text()
            if text == ""
                return
            end
            branch, from = "", 0
            if compiler_starts_with(text, "# branch ")
                branch = compiler_get_text_part(text, 10, compiler_find_byte(text, 10) - 1)
            elseif compiler_starts_with(text, "# from ")
                from = parse(Int, compiler_get_text_part(text, 8, compiler_find_byte(text, 10) - 1))
            end
            start = time_ns()
            used = 0
            try
                edit = edit_program(text; branch, from)
                used = Int(time_ns() - start)
                print(find_wrong_faults(true), "version ", edit.version, " ", edit.merged, " ", edit.branch, "\\n", compiler_join_texts(edit.taken, ";"), "\\n", compiler_join_texts(edit.modified, ";"))
            catch exception
                used = Int(time_ns() - start)
                if exception isa EditException
                    print(find_wrong_faults(false), "refused ", exception.message)
                else
                    print("fault ", repr(exception))
                end
            end
            print(" time ", used, "\\x04")
            ccall((:fflush, COMPILER_LIBC), Int32, (Int,), 0)
        end
    end
    """

"The same program for a branch that has the compiler with no prefix in its names."
const PREPARED_EDITING_PROGRAM = replace(EDITING_PROGRAM, "compiler_" => "", "COMPILER_LIBC" => "LIBC")

"What the program answers to an edit. `kind` is `version`, `refused` or `fault`. The text is the name of the branch of a version, or the reason."
struct EditOutcome
    kind::String
    version::Int
    merged::Int
    taken::Vector{String}
    modified::Vector{String}
    text::String
    seconds::Float64
end

function read_outcome(line)
    text, time = match(r"^(.*) time (\d+)\x04$"s, line)
    kind, rest = split(text, ' '; limit = 2)
    kind == "version" || return EditOutcome(kind, 0, 0, String[], String[], rest, parse(Int, time) / 1e9)
    first_line, taken, modified = split(rest, '\n'; limit = 3)
    version, merged, branch = split(first_line, ' '; limit = 3)
    return EditOutcome(kind, parse(Int, version), parse(Int, merged), split(taken, ';'; keepempty = false), split(modified, ';'; keepempty = false), branch, parse(Int, time) / 1e9)
end

"A program that runs and edits itself. The edit gives an `EditOutcome`."
struct EditingProcess
    process::Base.Process
    seed::Int
end
# The settings of the process are wrong on purpose: the compiler must use those of the server that built the program.
start_editing(path; seed = 0) = EditingProcess(open(addenv(`$path`, "GIULIA_SEED" => string(seed), "GIULIA_SETTINGS" => "copy limit=3"), "r+"), seed)

function edit!(editing::EditingProcess, text)
    write(editing.process, text, '\x04')
    flush(editing.process)
    return read_outcome(with_time_limit(() -> readuntil(editing.process, '\x04'; keep = true), editing.process, 60))
end

"End the program, and return its exit code."
stop_editing(editing::EditingProcess) = (close(editing.process.in); wait(editing.process); editing.process.exitcode)

"Run commands one after the other, each one as a function."
function run_commands(steps...)
    for step in steps
        code, answer = step()
        code == 0 || error("the program that edits itself has no build: ", first(answer, 2000))
    end
end

"Make the store with the program that edits itself, and build the program at a path. It takes `edit_program` from the branch `giulia-compiler`, as each program does."
build_editing_program(send, path) = run_commands(() -> send("set", "main"; input = EDITING_PROGRAM, limit = 120),
    () -> send("merge", "giulia-compiler", "main", "--only", "edit_program", "EditException", "--with-used"; limit = 120),
    () -> send("build", "main", "answer_edits()", path; limit = 120))

"""
Build a program in a copy of the prepared store in the folder `folder`. The branch there already has the checked compiler and most of its machine code, so the build costs a fraction of the one before.
The names of the compiler have no prefix there, and the branch gets the hash of the compiler, which `giulia merge giulia-compiler` writes in other programs. `program` is the text of the program.
"""
function build_from_prepared_store(folder, path; branch = SERVER_BRANCH, program = PREPARED_EDITING_PROGRAM, start = "answer_edits()")
    with_prepared_store(() -> copy_store(joinpath(STORE_FOLDER, "files"), folder))
    hash = only(only(run_store_query(folder, "SELECT hash FROM compilers ORDER BY number DESC LIMIT 1")))
    names = setdiff(list_files("parser/compiler-groups"), list_files("server/groups"))
    sources = join("# group $name\n\n$(read_project_file(name))\n" for name in names)
    with_new_server(folder) do send
        run_commands(() -> send("set", branch; input = "$sources\n$program\nconst COMPILER_HASH = \"$hash\"\n", limit = 120),
                     () -> send("build", branch, start, path; limit = 120))
    end
end

"The definitions of a text, one for each group of lines that ends with `end` at the start of a line."
split_definitions(text) = [String(strip(part[1])) for part in eachmatch(r"((?:^|\n)(?:abstract type .* end|(?:struct|mutable struct|function) .*?\nend))"s, text)]

"A random edit for definitions that a program has: some of them with other values, or some definitions of another random program. Some edits have an error."
function make_edit_text(random, definitions)
    chance = rand(random)
    if chance < 0.75
        # Many random definitions have no value to change, or get the same one.
        for _ in 1:50
            old = rand(random, definitions)
            text = make_edit(random, (; text = old))
            text in definitions || return rand(random) < 0.7 ? text : text * "\n\n" * make_edit(random, (; text = rand(random, definitions)))
        end
    elseif chance < 0.95
        parts = split_definitions(make_random_program(random; struct_count = 2, function_count = 8))
        return join(unique(rand(random, parts, rand(random, 1:4))), "\n\n")
    end
    return mutate(random, split_tokens(rand(random, definitions)))
end

"The number that stands for the whole compiler in a record, as `server/StoredQuestion.gl` says."
const WHOLE_COMPILER = 1000000000000000000

"The states that the check of a program wrote: each question with its answer as texts."
read_new_states(folder, program) = Set(run_store_query(folder, """
    SELECT names.text, states.question % $KIND_ROOM, answers.text FROM checks JOIN states ON states.check_number = checks.number JOIN texts AS names ON names.number = states.question / $KIND_ROOM
    LEFT JOIN texts AS answers ON answers.number = states.answer WHERE checks.program = ?""", program))

"The versions that a program gave its definitions. `server/Version.gl` has the number 10 of this part."
read_new_versions(folder, program) = Set(run_store_query(folder, "SELECT texts.text, version FROM changes JOIN texts ON texts.number = thing WHERE program = ? AND part = 10", program))

"One of so many edits comes after a `collect`."
const COLLECT_ROOM = 30

"""
Send random edits to a program that edits itself, and the same texts to a copy of its store with `giulia set`. Each version must have the same definitions with the same versions, and its check must write the same answers.
A text that the program refuses must give an error in a third store, which has the same edits. At the end, `readers` must have each read of a state. Return the counts and the times of the edits.
"""
function compare_program_edits(random, count, path, stores; base = "main", seed = rand(random, 1:1_000_000), show_fault = println)
    counts = Dict(name => 0 for name in ("versions", "refused", "same", "different", "collects"))
    seconds, definitions = Float64[], String[]
    report(text...) = (counts["different"] += 1; show_fault(text...))
    with_new_server(stores[2]; seed) do set_same
        with_new_server(stores[3]) do set_other
            editing = start_editing(path; seed)
            same_version, other_version, version = 0, 0, 0
            for index in 1:count
                # The version of the program is the newest one of its branch, so `collect` keeps it. It does not keep an older one that a process runs (fault 818), so `compare_agents` runs no `collect`.
                if index > 1 && rand(random, 1:COLLECT_ROOM) == 1
                    answers = [with_new_server(send -> send("collect"), stores[1]), set_same("collect"), set_other("collect")]
                    all(answer -> first(answer) == 0, answers) || report("edit $index: a `collect` gives ", last.(answers))
                    counts["collects"] += 1
                end
                text = isempty(definitions) ? make_random_program(random; struct_count = 3, function_count = 10) : make_edit_text(random, definitions)
                outcome = edit!(editing, text)
                push!(seconds, outcome.seconds)
                if index == 1
                    foreach(send -> send("branch", "editor-1", base), (set_same, set_other))
                    same_version = other_version = version = find_branch_program(set_same, base)
                end
                if outcome.kind == "version"
                    counts[outcome.version == version ? "same" : "versions"] += 1
                    code, answer = set_same("set", "editor-1", "--from", string(same_version); input = text)
                    same_version = parse(Int, something(match(r"\"program\": (\d+)", answer), ["0"])[1])
                    (code, same_version) == (0, outcome.version) || (report("edit $index: version $(outcome.version), and `giulia set` gives $code $answer for\n$text"); break)
                    if outcome.version != version
                        for (name, read) in ("definitions" => read_new_parts, "versions" => read_new_versions, "answers" => read_new_states)
                            own, expected = read(stores[1], outcome.version), read(stores[2], outcome.version)
                            own == expected || report("edit $index: other $name\n", first(setdiff(own, expected), 5), "\n", first(setdiff(expected, own), 5), "\nfor\n$text")
                        end
                    end
                    version = outcome.version
                    append!(definitions, split_definitions(text))
                    length(definitions) > 60 && splice!(definitions, 1:(length(definitions)-60))
                    other_version = parse(Int, match(r"\"program\": (\d+)", last(set_other("set", "editor-1", "--from", string(other_version); input = text)))[1])
                elseif outcome.kind == "refused"
                    counts["refused"] += 1
                    set_other("branch", "try", "editor-1")
                    code, answer = set_other("set", "try", "--from", string(other_version); input = text)
                    code != 0 || !contains(answer, "\"errors\": []") || report("edit $index: refused with $(outcome.text), and `giulia set` gives $answer for\n$text")
                    set_other("delete-branch", "try")
                else
                    report("edit $index: $(outcome.text) for\n$text")
                    break
                end
                counts["different"] > 3 && break
            end
            stop_editing(editing) == 0 || report("the program ended with a fault")
        end
    end
    for store in stores[1:2]
        missed = list_missing_readers(store)
        isempty(missed) || report("$(length(missed)) reads of states have no row in `readers` of the store $(basename(store))")
    end
    return counts, seconds
end

"""
Let a program edit itself while other agents edit the same branch and another one, and prove that no edit goes away. Each definition is a list of numbers. An agent adds a new number to the
list that it read, so a number that the store took and that is not in the end was lost. An agent that gets a conflict reads the list there, and tries again. Another agent gives some functions an error
and repairs them. The program and the agents make `count` edits each. With `ignores_taken`, the program sends an old text as one of its last version, and the comparison must find a loss. Return the counts.
"""
function compare_agents(random, count, path, store; base = "main", list_count = 6, ignores_taken = false, show_fault = println)
    write_list(index, numbers) = "function get_list_$index()\n    return [$(join(numbers, ", "))]\nend"
    read_list(text, index) = parse.(Int, split(match(Regex("function get_list_$index\\(\\)\\s+return \\[([^]]*)\\]"), replace(text, "\\n" => "\n"))[1], r"[,\s]+"; keepempty = false))
    counts = Dict(name => 0 for name in ("program", "program conflicts", "taken", "agent", "agent conflicts", "other branch", "errors", "lost"))
    given, last_number = Set{Tuple{Int,Int}}(), Ref(100)
    next_number() = last_number[] += 1
    with_new_server(store) do send
        read_number(text) = parse(Int, match(r"\"program\": (\d+)", text)[1])
        editing = start_editing(path)
        first_text = join((write_list(index, [index]) for index in 1:list_count), "\n\n")
        edit!(editing, "# branch shared\n" * first_text).kind == "version" || error("the first edit failed")
        send("branch", "other", base)
        is_done = Ref(false)
        # The program knows the text of each list from its own version, or from a conflict with the number of a program.
        texts = Dict(index => (0, [index]) for index in 1:list_count)
        program = @async try
            while min(counts["program"], counts["agent"]) < count
                sleep(0.05 * rand(random))
                # The program needs much less time for an edit than a command does. When it goes ahead, almost each edit of an agent gets a conflict.
                counts["program"] < counts["agent"] + list_count || continue
                index, number = rand(random, 1:list_count), next_number()
                while true
                    from, numbers = texts[index]
                    outcome = edit!(editing, (from == 0 ? "" : "# from $from\n") * write_list(index, [numbers; number]))
                    if outcome.kind == "version"
                        counts["program"] += 1
                        counts["taken"] += !isempty(outcome.taken)
                        texts[index] = (0, [numbers; number])
                        push!(given, (index, number))
                        # The text of another list that came from another agent is old now, and it belongs to the version before.
                        for name in (ignores_taken ? String[] : outcome.taken)
                            found = match(r"get_list_(\d+)", name)
                            other = found === nothing ? index : parse(Int, found[1])
                            other == index || (texts[other] = (outcome.version, read_list(last(send("show", "shared", "get_list_$other")), other)))
                        end
                        break
                    end
                    outcome.kind == "refused" && contains(outcome.text, "conflicts") || (show_fault("the program: ", outcome); return)
                    counts["program conflicts"] += 1
                    into = match(r"\"into\": \"(.*?)\"", outcome.text)[1]
                    texts[index] = (read_number(outcome.text), read_list(into, index))
                end
            end
        finally
            is_done[] = true
        end
        agents = [@async(while !is_done[]
            index, number = rand(random, 1:list_count), next_number()
            # `show` gives the number of the program and the text together.
            text = last(send("show", "shared", "get_list_$index"))
            code, answer = send("set", "shared", "--from", string(read_number(text)); input = write_list(index, [read_list(text, index); number]))
            code == 0 ? push!(given, (index, number)) : contains(answer, "conflicts") || (show_fault("an agent: ", answer); break)
            counts[code == 0 ? "agent" : "agent conflicts"] += 1
        end) for _ in 1:2]
        other = @async while !is_done[]
            first(send("set", "other"; input = write_list(1, [next_number()]))) == 0 && (counts["other branch"] += 1)
        end
        breaker = @async while !is_done[]
            from = string(read_number(last(send("show", "shared", "get_list_1"))))
            text = "function get_wrong_$(rand(random, 1:3))()\n    return $(rand(random, Bool) ? "no_such_name" : rand(random, 1:9))\nend"
            code, answer = send("set", "shared", "--from", from; input = text)
            contains(answer, "conflicts") && continue
            code == 0 || (show_fault("the agent with errors: ", answer); break)
            counts["errors"] += contains(text, "no_such_name")
        end
        foreach(wait, [program; agents; other; breaker])
        stop_editing(editing) == 0 || show_fault("the program ended with a fault")
        for index in 1:list_count
            numbers = read_list(last(send("show", "shared", "get_list_$index")), index)
            lost = setdiff([number for (list, number) in given if list == index], numbers)
            counts["lost"] += length(lost)
            isempty(lost) || show_fault("list $index lost ", lost)
        end
    end
    return counts
end

"""
A round of random edits: a program that edits itself, first alone and then beside other agents. The program takes its compiler from the branch `giulia-compiler`, as each program does. `different` counts
the versions that are not those of `giulia set`, and the numbers that went away.
"""
compare_own_edits(random, edit_count, agent_edit_count) = mktempdir() do folder
    first_store, path = joinpath(folder, "first"), joinpath(folder, "editor")
    stores = [joinpath(folder, name) for name in ("store", "same", "other")]
    renew_stores() = foreach(store -> (rm(store; recursive = true, force = true); copy_store(first_store, store)), stores)
    # A program without copies of small functions costs much less, and the check of an edit does the same work.
    withenv("GIULIA_SETTINGS" => "copy limit=0") do
        with_new_server(send -> build_editing_program(send, path), mkpath(stores[1]); search_each = get_search_of_large_server())
        copy_store(stores[1], first_store)
        renew_stores()
        counts, _ = compare_program_edits(random, edit_count, path, stores)
        renew_stores()
        faults = Ref(0)
        agents = compare_agents(random, agent_edit_count, path, stores[1]; show_fault = (text...) -> (faults[] += 1; println(text...)))
        return (; edits = edit_count, versions = counts["versions"], refused = counts["refused"], conflicts = agents["program conflicts"] + agents["agent conflicts"], taken = agents["taken"], errors = agents["errors"], collects = counts["collects"],
                different = counts["different"] + faults[])
    end
end

"""
The outcomes of a program with checks that are no `passed`, and behind them the checks of a text that have no outcome. A test compares this list with an empty one, so the first line of a failure
names the checks, also in a log that cuts it.
"""
function find_wrong_outcomes(outcomes, text)
    names = [found[1] for found in eachmatch(r"^function (check_\w+)\(\)"m, text)]
    absent = ["$name has no outcome" for name in names if !any(startswith("$name "), outcomes)]
    return vcat(filter(!endswith(" passed"), outcomes), absent)
end
