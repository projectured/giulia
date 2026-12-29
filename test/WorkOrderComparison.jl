# The proof that a store does not depend on the order of the work: two servers get the same random commands, and the second one mixes the order in which it finds its answers. After each command, both
# stores have the same rows and the same bytes of machine code.

load_helpers("NamedProgram", "NewServerUse", "RandomEdit", "SystemComparison")

"The rows of each table of a store, and the bytes of the files with its machine code."
function read_whole_store(folder)
    names = first.(run_store_query(folder, "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"))
    tables = Dict{String, Any}(name => run_store_query(folder, "SELECT * FROM $name") for name in names)
    return merge!(tables, Dict(name => read(joinpath(folder, name)) for name in readdir(folder) if startswith(name, "code")))
end

"The kinds of the questions that never have a state: those about the parts of the compiler, its settings, and the possible slots of a call (`is_stored` in `server/StoredQuestion.gl`)."
const KINDS_WITHOUT_STATE = (3, 4, 8, 52)

"""
The questions that the record of a state reads and that have no state in the store. There must be none: without the state, a new process of the server does not see that a change reaches the reader through this
question. The memory of the server can know the answer of such a question from an earlier request. A record that a build wrote has no state, and no edit looks at it, so it does not count here.
"""
function list_reads_without_state(store)
    known = Set(first(row) for row in store["states"])
    used = Set(abs(row[4]) for row in store["states"])
    found = Set{Int}()
    for row in store["records"]
        first(row) in used || continue
        reads = reinterpret(Int32, collect(codeunits(last(row))))
        union!(found, Iterators.filter(question -> question % KIND_ROOM ∉ KINDS_WITHOUT_STATE && question ∉ known, view(reads, 1:2:length(reads))))
    end
    return sort!(collect(found))
end

"Some random settings of the compiler. With other ones than before, a server checks each program again."
make_order_settings(random) = rand(random, ["", "copy limit=0"])

"""
Send random commands to two servers in the language: edits, new branches, merges, builds of executables, and starts with other settings of the compiler. The second server mixes the order of its work, in another way after each start.
Compare the answers and the whole stores after each command.
"""
function compare_work_orders(random, command_count)
    counts = Dict(name => 0 for name in (:different, :refused, :merges, :builds, :built, :restarts))
    seed = rand(random, 1:1_000_000)
    mktempdir() do folder
        places = [joinpath(folder, "ordered"), joinpath(folder, "mixed")]
        start(settings) = [start_new_server(place; seed, settings, order_seed) for (place, order_seed) in zip(places, (0, rand(random, 1:1_000_000)))]
        stop(processes) = foreach(process -> (kill(process, Base.SIGKILL); wait(process)), processes)
        settings = ""
        processes = start(settings)
        function send(arguments...; input = "")
            (code, text), (other_code, other_text) = [send_command(place, arguments...; input) for place in places]
            name = "after $(join(arguments, ' ')), with the settings \"$settings\" and the input\n$input\n"
            is_equal = compare_results("in the answer $name", (code, text), (other_code, other_text))
            store, other_store = read_whole_store.(places)
            for table in sort!(collect(keys(merge(store, other_store))))
                rows, other_rows = get(store, table, nothing), get(other_store, table, nothing)
                rows == other_rows && continue
                is_equal = false
                println("The table $table differs $name", first(string(setdiff(rows, other_rows)), 500), "\n", first(string(setdiff(other_rows, rows)), 500))
            end
            for found in list_reads_without_state.((store, other_store))
                isempty(found) && continue
                is_equal = false
                println("A record reads the questions ", first(found, 5), " without a state ", name)
            end
            counts[:different] += !is_equal
            counts[:refused] += code != 0
            return text
        end
        try
            send("set", "main"; input = make_tested_program(random; operation_chance = OPERATION_CHANCE, print_chance = PRINT_CHANCE))
            branches = ["main"]
            for index in 1:command_count
                branch, choice = rand(random, branches), rand(random)
                if choice < 0.08
                    stop(processes)
                    settings = make_order_settings(random)
                    processes = start(settings)
                    counts[:restarts] += 1
                elseif choice < 0.16 && length(branches) < 4
                    send("branch", "agent-$index", branch)
                    push!(branches, "agent-$index")
                elseif choice < 0.3 && length(branches) > 1
                    send("merge", rand(random, filter(!=(branch), branches)), branch, "--all")
                    counts[:merges] += 1
                elseif choice < 0.38
                    definitions = make_named_program(remove_group_lines(Giulia.remove_head(last(send_command(places[1], "show", branch))))).definitions
                    tests = sort!([slot for slot in keys(definitions) if startswith(slot, "test_") && endswith(slot, "()")])
                    isempty(tests) && continue
                    send("set", branch; input = "function start_test()::Int\n    $(rand(random, tests))\n    return 0\nend\n")
                    answer = send("build", branch, "start_test()", joinpath(folder, "executable"))
                    counts[:built] += !occursin("\"error\"", answer)
                    counts[:builds] += 1
                else
                    definitions = make_named_program(remove_group_lines(Giulia.remove_head(last(send_command(places[1], "show", branch))))).definitions
                    slots = sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition])
                    slot = rand(random, slots)
                    choice < 0.45 ? send("delete", branch, slot) : send("set", branch; input = make_edit(random, definitions[slot]))
                end
            end
        finally
            stop(processes)
        end
    end
    return NamedTuple(counts)
end
