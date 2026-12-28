# The proof that a store does not depend on the order of the work: two servers get the same random commands, and the second one mixes the order in which it finds its answers. After each command, both
# stores have the same rows and the same bytes of machine code.

load_helpers("NamedProgram", "NewServerUse", "RandomEdit", "SystemComparison")

"The rows of each table of a store, and the bytes of the files with its machine code."
function read_whole_store(folder)
    names = first.(run_store_query(folder, "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name"))
    tables = Dict{String, Any}(name => run_store_query(folder, "SELECT * FROM $name") for name in names)
    return merge!(tables, Dict(name => read(joinpath(folder, name)) for name in readdir(folder) if startswith(name, "code")))
end

"Some random settings of the compiler. With other ones than before, a server checks each program again."
make_order_settings(random) = rand(random, ["", "copy limit=0"])

"""
Send random commands to two servers in the language: edits, new branches, merges, and starts with other settings of the compiler. The second server mixes the order of its work, in another way after each start.
Compare the answers and the whole stores after each command.
"""
function compare_orders(random, command_count)
    counts = Dict(name => 0 for name in (:different, :refused, :merges, :restarts))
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
                else
                    definitions = make_named_program(remove_group_lines(Giulia.remove_head(last(send_command(places[1], "show", branch))))).definitions
                    slots = sort!([slot for (slot, definition) in definitions if definition isa FunctionDefinition])
                    slot = rand(random, slots)
                    choice < 0.4 ? send("delete", branch, slot) : send("set", branch; input = make_edit(random, definitions[slot]))
                end
            end
        finally
            stop(processes)
        end
    end
    return NamedTuple(counts)
end
