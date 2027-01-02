# The random comparison of the two servers: the one in the language gives each answer that the one in Julia gives.

using Giulia: get_branch_state!, get_program, run_query!

load_helpers("BinderComparison", "ComparedPart", "FormComparison", "GitUse", "InstanceUse", "NamedProgram", "NewServerUse", "ServerUse", "SystemComparison")

"""
Send random commands to both servers, and compare each answer and each new program in the stores. Each server has a store of its own. Sometimes the server in the
language starts again, also with other settings of its compiler. Return how many commands of each kind there were.

With `check_store`, two more checks prove the store of the server in the language: after each command, the compiler made no answer that the store had and
that its search looked at, and at the end, each answer of a new store with the program of a branch is the answer of the kept store. With `spoils_tables`, the
server starts more often, and each time it finds the computed tables of another version and makes them again.
"""
function compare_servers(random, command_count; check_store = false, spoils_tables = false)
    counts = Dict(name => 0 for name in (:different, :refused, :late, :restarts))
    seed, last_number, program_count = rand(random, 1:1_000_000), Ref{Function}(), Ref{Function}()
    with_server(; draw_seed = () -> UInt64(seed + program_count[]())) do server
        last_number[] = () -> first(only(run_query!(server.store.database, "SELECT MAX(number) FROM programs")))
        # The seed counts the programs that `collect` deleted too, as `GIULIA_SEED` does in the server in the language. With the largest number of a program,
        # an edit after a `collect` of the newest program gets the seed of the edit before, and the server in the language does not take its numbers again.
        program_count[] = () -> first(only(run_query!(server.store.database, "SELECT COALESCE(MAX(seq), 0) FROM sqlite_sequence WHERE name = 'programs'")))
        mktempdir() do folder
            process, programs, has_other_settings, settings = start_new_server(folder; seed), Ref(1), Ref(false), Ref("")
            # The records up to this number had their check after the command that made them.
            judged_records = Ref(0)
            # Each server saves into a folder of its own. Both folders are git repositories with the same commits.
            old_files, new_files, commits = mktempdir(), mktempdir(), String[]
            foreach(files -> git(files, "init", "-q", "-b", "main"), (old_files, new_files))
            function compare(arguments, input = ""; new_arguments = arguments)
                # The server in Julia gives a short number no second time, also after an edit that was refused.
                server.store.last_number[] = find_last_stored_number(server.store)
                time = @elapsed expected = answer_request!(server, arguments, input)
                time += @elapsed code, text = send_request(folder, new_arguments, input)
                text = replace(text, new_files => old_files)
                has_versions = text != remove_versions(text)
                text = remove_versions(text)
                # The search for a program where the test passed has a limit of time, so a slow search can find another program in each server.
                arguments[1] == "explain" && time > 2 && (counts[:slow_explain] = get(counts, :slow_explain, 0) + 1)
                # With other settings, the compiler makes other code, so the counts and the calls of an answer can differ.
                if has_other_settings[]
                    text, expected_text = remove_parts_of_settings(text), remove_parts_of_settings(expected.text)
                else
                    expected_text = expected.text
                end
                if text != expected_text && has_versions
                    # Another count of the blocked functions has a known cause, so this difference stays and is alone.
                    count = match(r"(?<=\"blocked_count\": )\d+", text)
                    whole_text = count === nothing ? expected_text : replace(expected_text, r"(?<=\"blocked_count\": )\d+" => count.match)
                    if is_same_in_limit(first(read_json_value(text)), first(read_json_value(whole_text)))
                        counts[:limited] = get(counts, :limited, 0) + 1
                        text = whole_text
                    end
                end
                counts[:different] += !compare_answers(arguments, input, string(1 - code, text), string(Int(expected.is_good), expected_text))
                count_outcomes!(counts, expected.text)
                number = last_number[]()
                # An edit that stored no program can have drawn numbers for new things. The next edit draws the same ones, and the server in Julia would take others when
                # it remembers these.
                arguments[1] in ("show", "test", "uses", "list", "compare", "explain", "save", "collect") || number > programs[] || empty!(server.branches)
                # A load can write a program for each commit.
                for new_number in (programs[] + 1):number
                    parts, expected_parts = read_new_parts(folder, new_number), read_parts(server.store, new_number)
                    counts[:different] += !compare_results("in the program $new_number, after $(join(arguments, ' ')), with the input\n$input",
                                                           sort_parts(setdiff(parts, expected_parts)), sort_parts(setdiff(expected_parts, parts)))
                end
                programs[] = max(programs[], number)
                check_store && check_new_records!(counts, folder, judged_records, arguments)
                return expected
            end
            try
                branches = ["main"]
                for _ in 1:command_count
                    branch = rand(random, branches)
                    arguments, input = choose_random_command(random, server, branches, branch)
                    name = Symbol(arguments[1])
                    counts[name] = get(counts, name, 0) + 1
                    counts[:late] += "--from" in arguments && parse(Int, arguments[4]) != get_program_number(server.store, branch)
                    is_good = compare(arguments, input).is_good
                    counts[:refused] += !is_good
                    is_good && arguments[1] == "branch" && push!(branches, arguments[2])
                    is_good && arguments[1] == "delete-branch" && filter!(!=(arguments[2]), branches)
                    if branch in branches
                        if rand(random) < 0.2
                            tests = [String(found[1]) for found in eachmatch(r"\{\"test\": \"([^\"]*)\"", compare(["test", branch]).text)]
                            if !isempty(tests) && rand(random) < 0.5
                                counts[:explain] = get(counts, :explain, 0) + 1
                                compare(["explain", branch, rand(random, [tests; "test_a()"])])
                            end
                        end
                        if rand(random) < 0.3
                            query = choose_random_query(random, get_branch_state!(server, branch).checked, branches, branch)
                            counts[Symbol(query[1])] = get(counts, Symbol(query[1]), 0) + 1
                            compare(query)
                            if query[1] == "compare"
                                part = compare_random_part(random, server, folder, query[2], branch, checked -> choose_references(random, checked))
                                counts[:part_changes] = get(counts, :part_changes, 0) + part.changes
                                counts[:part_bound] = get(counts, :part_bound, 0) + part.bound
                                counts[:different] += part.different
                            end
                        end
                        if rand(random) < 0.05
                            counts[:save] = get(counts, :save, 0) + 1
                            change_saved_files!(random, old_files, new_files)
                            is_saved = compare(["save", branch, old_files]; new_arguments = ["save", branch, new_files]).is_good
                            files, expected_files = Giulia.read_folder(new_files), Giulia.read_folder(old_files)
                            counts[:different] += !compare_results("in the files after save $branch", sort_parts(setdiff(files, expected_files)),
                                                                   sort_parts(setdiff(expected_files, files)))
                            rand(random) < 0.5 && commit_saved_files!(random, counts, commits, old_files, new_files)
                            # After a refused save, the agent takes a folder without files.
                            is_saved || foreach(files -> foreach(name -> name == ".git" || rm(joinpath(files, name); recursive = true), readdir(files)), (old_files, new_files))
                        end
                        if rand(random) < 0.04 && !isempty(commits)
                            counts[:load] = get(counts, :load, 0) + 1
                            target, name = rand(random, [branches; "l1"; "l2"]), choose_commit_name(random, commits)
                            words = isempty(name) ? String[] : [name]
                            answer = compare(["load", old_files, target, words...]; new_arguments = ["load", new_files, target, words...])
                            counts[:skipped] = get(counts, :skipped, 0) + count("\"commit\": ", answer.text)
                            counts[:loaded] = get(counts, :loaded, 0) + answer.is_good
                            answer.is_good && !(target in branches) && push!(branches, target)
                        end
                        if rand(random) < 0.01
                            counts[:collect] = get(counts, :collect, 0) + 1
                            answer = compare(["collect"])
                            counts[:collected] = get(counts, :collected, 0) + parse(Int, match(r"\"programs\": (\d+)", answer.text)[1])
                        end
                        compare(["show", branch, ["--numbers"; String[]][1:rand(random, 0:1)]...])
                        references = choose_references(random, get_branch_state!(server, branch).checked)
                        isempty(references) || compare(["show", branch, references...])
                    end
                    for name in branches
                        counts[:different] += !compare_stopped_tests(counts, folder, name, get_branch_state!(server, name).checked)
                    end
                    counts[:different] > 0 && return
                    if rand(random) < (spoils_tables ? 0.05 : 0.02)
                        kill(process, Base.SIGKILL)
                        wait(process)
                        settings[] = rand(random, ("", "copy limit=0"))
                        start() = start_new_server(folder; seed, settings = settings[])
                        if spoils_tables
                            process, differences = start_with_spoiled_tables(start, folder)
                            foreach(println, differences)
                            counts[:different] += length(differences)
                            judged_records[] = 0
                        else
                            process = start()
                        end
                        has_other_settings[] |= spoils_tables || settings[] != ""
                        counts[:restarts] += 1
                    end
                end
                counts[:checks_again] = length(run_store_query(folder, "SELECT number FROM checks WHERE parent = 0")) - 1
                if check_store
                    merge_definitions!(branch -> choose_references(random, get_branch_state!(server, branch).checked), counts, random, folder, branches, judged_records)
                    counts[:compared_answers] = compare_with_new_stores(counts, folder, branches, seed, settings[])
                    counts[:different] += !compare_results("the reads of states without a row in `readers`", list_missing_readers(folder), [])
                end
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end
    return counts
end

"""
Whether the row of `stopped_tests` of the newest program of a branch says the same as a new search of the server in Julia: the tests that can reach an error. A program without a row is right
when nobody asked for it after a `load` or a start, so the counts say how many rows the run compared and how many programs with an error had none.
"""
function compare_stopped_tests(counts, folder, branch, checked)
    rows = run_store_query(folder, "SELECT program, tests FROM stopped_tests WHERE program = (SELECT program FROM branches WHERE name = ?)", branch)
    obstacles = Giulia.find_obstacles(checked)
    if isempty(rows)
        counts[:programs_without_row] = get(counts, :programs_without_row, 0) + !isempty(obstacles)
        return true
    end
    program, bytes = only(rows)
    texts = [only(only(run_store_query(folder, "SELECT text FROM texts WHERE number = ?", Int(number)))) for number in reinterpret(Int32, Vector{UInt8}(bytes))]
    expected = [slot for slot in keys(checked.program.definitions) if Giulia.is_test(checked.program, slot) && haskey(obstacles, slot)]
    counts[:stopped_rows] = get(counts, :stopped_rows, 0) + 1
    counts[:stopped_tests] = get(counts, :stopped_tests, 0) + length(expected)
    return compare_results("in the stopped tests of the program $program of $branch", sort!(texts), sort!(expected))
end

"Change the saved files of both servers in the same way, as a person or a merge of git can do."
function change_saved_files!(random, folders...)
    names = sort!(collect(keys(Giulia.read_folder(first(folders)))))
    choice = rand(random)
    for folder in folders
        if choice < 0.1 && !isempty(names)
            path = joinpath(folder, names[1 + floor(Int, 10 * choice * length(names))])
            write(path, read(path, String) * "# a change\n")
        elseif choice < 0.15 && Giulia.HASH_FILE in names
            write(joinpath(folder, Giulia.HASH_FILE), "<<<<<<< HEAD\n$('a' ^ 64)\n=======\n$('b' ^ 64)\n>>>>>>> other\n")
        elseif choice < 0.2 && Giulia.HASH_FILE in names
            rm(joinpath(folder, Giulia.HASH_FILE))
        end
    end
end

"""
Commit the files of both folders in the same way: after the last commit, after another one, or with both as parents. The files can be those of a save, or
others, which a person changed.
"""
function commit_saved_files!(random, counts, commits, folders...)
    choice = rand(random)
    parents = isempty(commits) ? String[] : choice < 0.6 ? [last(commits)] : choice < 0.8 ? [rand(random, commits)] : unique([last(commits), rand(random, commits)])
    ids = map(folders) do folder
        git(folder, "add", "-A")
        id = git(folder, "commit-tree", git(folder, "write-tree"), collect(Iterators.flatten(("-p", parent) for parent in parents))..., "-m", "edit $(length(commits))")
        git(folder, "update-ref", "HEAD", id)
        return id
    end
    allequal(ids) || error("the folders got other commits: $ids")
    length(parents) > 1 && (counts[:merge_commits] = get(counts, :merge_commits, 0) + 1)
    push!(commits, first(ids))
end

"The name of a commit for a load: `HEAD`, one before it, one of the commits, none, or a wrong one."
function choose_commit_name(random, commits)
    choice = rand(random)
    choice < 0.3 && return "HEAD"
    choice < 0.4 && return ""
    choice < 0.5 && return "HEAD~1"
    choice < 0.55 && return rand(random, ("-x", "no-commit"))
    return rand(random, commits)
end

find_last_stored_number(store) =
    only(only(run_query!(store.database, "SELECT COALESCE(MAX(CAST(version AS INTEGER)), 0) FROM changes WHERE part = ?", Giulia.PART_SHORT_NUMBER)))

sort_parts(parts) = join(sort!(map(string, collect(parts))), '\n')

"The parts that things got with a program: the long number of the thing, the part, and its version."
read_parts(store, number) = Set(run_query!(store.database, """
    SELECT thing, part, CASE part WHEN ? THEN (SELECT text FROM contents WHERE hash = version) ELSE version END FROM changes WHERE program = ?""", Giulia.PART_CONTENT, number))

"Print where two answers start to differ. Return whether they are equal."
function compare_answers(arguments, input, answer, expected)
    answer == expected && return true
    bytes, expected_bytes = codeunits(answer), codeunits(expected)
    place = something(findfirst(index -> bytes[index] != expected_bytes[index], 1:min(length(bytes), length(expected_bytes))), min(length(bytes), length(expected_bytes)) + 1)
    show(bytes) = String(bytes[max(1, place - 150):min(end, place + 250)])
    println("A difference after $(join(arguments, ' ')), with the input\n$input\nat byte $place of the answer:\n$(show(bytes))\nexpected:\n$(show(expected_bytes))\n")
    return false
end

"Count the results of the tests and the open uses in an answer, so that a round shows what it reached."
function count_outcomes!(counts, text)
    for (name, pattern) in (:passed => r"\"passed\": (\d+)", :ran => r"\"ran_count\": (\d+)", :compiled => r"\"compiled_count\": (\d+)")
        for found in eachmatch(pattern, text)
            counts[name] = get(counts, name, 0) + parse(Int, found[1])
        end
    end
    for outcome in ("failed", "stopped", "stack_full", "time_over", "crashed")
        counts[Symbol(outcome)] = get(counts, Symbol(outcome), 0) + count("\"outcome\": \"$outcome\"", text)
    end
    counts[:blocked_tests] = get(counts, :blocked_tests, 0) + count("\"error_in\":", text)
    counts[:conflicts] = get(counts, :conflicts, 0) + contains(text, "\"conflicts\": ")
    # The entries of an edit that took the name of a field away have a number of tests. Those of `uses` have none.
    counts[:open_uses] = get(counts, :open_uses, 0) + count(r"\"lines\": \[[^\]]*\], \"tests\": \d", text)
end

"""
The number of the answers that the compiler made although it looked at a record with the same answer. A question looks at the newest `LARGEST_RECORD_COUNT` = 8
records that start with its first read and the answer of that read, so a new record that has the same reads and answer as an older one is a fault only when fewer
than 8 records with that start are between the two. Only the records after `judged_records` get a check: `collect` deletes records, so a later check can not
count the records that were between them when the compiler made the new one. The answer of a circle has no record that another check can use, so it is made
again.
"""
count_made_again(folder, judged_records) = only(only(run_store_query(folder, """SELECT COUNT(*) FROM records AS new WHERE new.number > ?
    AND new.number NOT IN (SELECT 0 - record FROM states WHERE record < 0) AND EXISTS (SELECT 1 FROM records AS old WHERE old.question = new.question
    AND old.first_read = new.first_read AND old.first_answer = new.first_answer AND old.answer = new.answer AND old.reads IS new.reads AND old.number < new.number
    AND old.number NOT IN (SELECT 0 - record FROM states WHERE record < 0) AND (SELECT COUNT(*) FROM records AS other WHERE other.question = new.question
    AND other.first_read = new.first_read AND other.first_answer = new.first_answer AND other.number > old.number AND other.number < new.number) < 8)""",
    judged_records[])))

"""
The number of the questions with a new record that does not begin with the same question as an older one. The store takes the first read of one record for all records of a question, so it can not
find the others.
"""
count_changed_first_reads(folder, judged_records) = only(only(run_store_query(folder, """SELECT COUNT(DISTINCT new.question) FROM records AS new WHERE new.number > ?
    AND new.first_read > 0 AND EXISTS (SELECT 1 FROM records AS old WHERE old.question = new.question AND old.first_read > 0 AND old.first_read <> new.first_read)""", judged_records[])))

"Look at the records that the store got from a command. The compiler must make no answer that the store had, and each record of a question must begin with the same question."
function check_new_records!(counts, folder, judged_records, arguments)
    made_again = count_made_again(folder, judged_records)
    made_again == 0 || println("after $(join(arguments, ' ')), the compiler made $made_again answers that the store had")
    changed_first_reads = count_changed_first_reads(folder, judged_records)
    changed_first_reads == 0 || println("after $(join(arguments, ' ')), $changed_first_reads questions read another question first than before")
    counts[:different] += made_again > 0 || changed_first_reads > 0
    judged_records[] = only(only(run_store_query(folder, "SELECT COALESCE(MAX(number), 0) FROM records")))
end

"""
Make small merges between the branches of the server in the language, each one with the tests of its program. The server in Julia has no small merges, so only the
checks of the store follow. `choose_names` gives names of things of a branch from before these merges, and a name can mean nothing now.
"""
function merge_definitions!(choose_names, counts, random, folder, branches, judged_records)
    counts[:small_merges] = counts[:small_changes] = 0
    length(branches) > 1 || return
    for _ in 1:15
        source, target = first(shuffle(random, branches), 2)
        names = choose_names(source)
        isempty(names) && continue
        options = [option for option in ("--with-used", "--replace") if rand(random) < 0.5]
        for arguments in (["merge", source, target, "--only", names..., options...], ["test", target])
            code, answer = send_request(folder, arguments)
            has_fault = contains(answer, "a fault in the server")
            has_fault && println("$(join(arguments, ' ')) gives $answer")
            counts[:different] += has_fault
            check_new_records!(counts, folder, judged_records, arguments)
            arguments[1] == "merge" && code == 0 && (counts[:small_merges] += 1; counts[:small_changes] += contains(answer, "\"change\": "))
        end
    end
end

"""
Bring the program of each branch through `save` and `load` into a new store, with the same settings, and run its tests there and in the kept store. Each question
that both stores answered must have the same answer. A check asks only the questions that it needs, so each store can have answers that the other one does not
have. Return the number of the compared answers.
"""
function compare_with_new_stores(counts, folder, branches, seed, settings)
    read_program_number(folder, branch) = parse(Int, match(r"^# program (\d+)", last(send_request(folder, ["show", branch])))[1])
    compared = 0
    for branch in branches
        files = mktempdir()
        git(files, "init", "-q", "-b", "main")
        # The test gives the program a check with the compiler of these settings.
        send_request(folder, ["test", branch])
        first(send_request(folder, ["save", branch, files])) == 0 || continue
        commit_folder(files)
        kept = read_check_answers(folder, read_program_number(folder, branch))
        mktempdir() do new_folder
            process = start_new_server(new_folder; seed, settings)
            try
                code, answer = send_request(new_folder, ["load", files, "main"])
                code == 0 || error("the new store can not load the branch $branch: $answer")
                send_request(new_folder, ["test", "main"])
                for (key, answer) in read_check_answers(new_folder, read_program_number(new_folder, "main"))
                    kept_answer = get(kept, key, nothing)
                    if kept_answer === nothing
                        counts[:only_in_new_store] = get(counts, :only_in_new_store, 0) + 1
                        continue
                    end
                    compared += 1
                    kept_answer == answer && continue
                    println("the question $key of the branch $branch has in the kept store the answer\n$kept_answer\nand in a new store\n$answer\n")
                    counts[:different] += 1
                end
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end
    return compared
end

"""
An answer without the parts that depend on the settings of the compiler: the counts and the names of the compiled functions and of the tests that ran, the counts of the
blocks of code and of the results, and the calls that waited at the end of a run. The call at the end of a function can be a jump, and then its function is in no list. A
copy of the same function in its caller stays in the list.
"""
remove_parts_of_settings(text) = replace(text, r", \"compiled_count\": \d+, \"ran_count\": \d+" => "", r", \"compiled\": \[[^\]]*\], \"ran\": \[[^\]]*\]" => "", r", \"code\": \d+, \"results\": \d+" => "",
                               r", \"calls\": \[(?:\{(?:\"(?:[^\"\\]|\\.)*\"|[^\"}])*\}(?:, )?)*\](?:, \"more_calls\": \d+)?" => "")

"Names of one to three things of a program, each as an agent can write it."
function choose_references(random, checked)
    (; program) = checked
    slots = Set(Giulia.get_thing_slot(program, thing) for thing in Iterators.flatten((keys(program.contents), keys(program.names))))
    references = sort!(show_names(checked, [replace(slot, "~" => rand(random, ("~", "~~"))) for slot in sort!(collect(slots))]))
    return isempty(references) ? String[] : rand(random, references, rand(random, 1:3))
end

"""
The arguments of a random query of a branch: where some things are used, the groups, the definitions of some groups or with a text, or all changes from another
branch. Some groups are no groups. Only the server in the language gives a part of the changes, or another form of them.
"""
function choose_random_query(random, checked, branches, branch)
    references = choose_references(random, checked)
    words = rand(random) < 0.2 ? ["--all"] : String[]
    if rand(random) < 0.3
        groups = rand(random) < 0.5 || isempty(references) ? ["main.gl"] : rand(random, references, rand(random, 1:2))
        words = [words; "--in"; groups[1:rand(random, 0:length(groups))]]
    end
    choice = rand(random)
    if choice < 0.4
        names = [references; RANDOM_NAMES["function"]; "A.a"]
        return ["uses", branch, rand(random, names, rand(random, 1:2))..., words...]
    elseif choice < 0.8
        rand(random) < 0.4 && return ["list", branch, words...]
        lines = filter(!isempty, split(Giulia.write_program(checked), '\n'))
        characters = isempty(lines) ? ['f'] : collect(rand(random, lines))
        first = rand(random, 1:length(characters))
        return ["list", branch, String(characters[first:rand(random, first:min(first + 8, length(characters)))]), words...]
    end
    return ["compare", rand(random, branches), branch, "--all"]
end

"The arguments of a random command for a branch, and its input."
function choose_random_command(random, server, branches, branch)
    rand(random) < 0.05 && return choose_random_merge(random, server, branches, branch)
    choice = rand(random)
    choice < 0.03 && return ["branch", rand(random, ("main", "b1", "b2", "b3")), rand(random, ("main", "b1", "b2", "b3"))], ""
    choice < 0.05 && return ["delete-branch", rand(random, ("main", "b1", "b2", "b3"))], ""
    number = get_program_number(server.store, branch)
    # Sometimes the agent read an older program of the branch.
    from = rand(random) < 0.25 ? rand(random, last(sort!(collect(keys(Giulia.find_ancestors(server.store, number)))), 8)) : number
    checked = from == number ? get_branch_state!(server, branch).checked : make_checked_program(get_program(server.store, from))
    if choice < 0.12
        text = Giulia.write_program(checked, rand(random, Bool))
        other = rand(random, branches)
        choice < 0.07 && (text = answer_request!(server, ["show", other], "").text)
        choice > 0.10 && (text = text * "\n" * make_random_text(random, checked))
        return ["set", branch, "--from", "$from", "--whole"], text
    end
    choice < 0.22 && return ["set", branch, "--from", "$from"], choose_random_test(random)
    arguments, input = choose_random_edit(random, checked)
    return [arguments[1], branch, "--from", "$from", arguments[2:end]...], input
end

"A merge of a random branch into a branch. Some merges say which definitions hold, or which things go away, where both sides changed a part."
function choose_random_merge(random, server, branches, branch)
    source = rand(random, branches)
    arguments = ["merge", source, branch]
    rand(random) < 0.3 || return arguments, ""
    checked = get_branch_state!(server, source).checked
    references = choose_references(random, checked)
    rand(random) < 0.5 && !isempty(references) && return [arguments; references[1:1]], ""
    return [arguments; "-"], rand(random) < 0.5 ? Giulia.write_program(checked) : make_random_text(random, checked)
end

"A test that passes, fails, stops or can not run, which calls a random function, reads a random constant or compares two structs."
function choose_random_test(random)
    value() = rand(random, 0:3)
    make_struct(name = rand(random, RANDOM_NAMES["struct"])) = "$name($(value()))"
    body = rand(random, ["return $(value()) == $(value())",
                         "return $(rand(random, RANDOM_NAMES["function"]))($(value())) == $(value())",
                         "return $(rand(random, RANDOM_NAMES["constant"])) == $(value())",
                         "return $(make_struct()) $(rand(random, ("==", "!=", "<"))) $(make_struct())",
                         "return $(make_struct("$(rand(random, RANDOM_NAMES["struct"])){Int}")).a == $(value())",
                         "return length($(make_struct())) == $(value())",
                         "if $(value()) == 2\n        error(\"stop $(value())\")\n    end\n    return true"])
    return "function test_$(rand(random, ("a", "b", "c")))()\n    $body\nend\n"
end
