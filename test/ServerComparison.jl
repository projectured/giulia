# The random comparison of the two servers: the one in the language gives each answer that the one in Julia gives.

using Giulia: get_branch_state!, get_program

load_helpers("BinderComparison", "NamedProgram", "NewServerUse", "ServerUse", "SystemComparison")

"""
Send random commands to both servers, and compare each answer. Each server has a store of its own. Sometimes the server in the language starts again. Return how many
commands of each kind there were.
"""
function compare_servers(random, command_count)
    counts = Dict(name => 0 for name in (:different, :refused, :late, :restarts))
    with_server() do server
        mktempdir() do folder
            process = start_new_server(folder)
            function compare(arguments, input = "")
                expected = answer_request!(server, arguments, input)
                code, text = send_request(folder, arguments, input)
                counts[:different] += !compare_results("after $(join(arguments, ' ')), with the input\n$input", (code, text), (expected.is_good ? 0 : 1, remove_tests(expected.text)))
                return expected.is_good
            end
            try
                branches = ["main"]
                for _ in 1:command_count
                    branch = rand(random, branches)
                    arguments, input = choose_random_command(random, server, branches, branch)
                    name = Symbol(arguments[1])
                    counts[name] = get(counts, name, 0) + 1
                    counts[:late] += "--from" in arguments && parse(Int, arguments[4]) != get_program_number(server.store, branch)
                    is_good = compare(arguments, input)
                    counts[:refused] += !is_good
                    is_good && arguments[1] == "branch" && push!(branches, arguments[2])
                    is_good && arguments[1] == "delete-branch" && filter!(!=(arguments[2]), branches)
                    if branch in branches
                        compare(["show", branch, ["--numbers"; String[]][1:rand(random, 0:1)]...])
                        references = choose_references(random, get_branch_state!(server, branch).checked)
                        isempty(references) || compare(["show", branch, references...])
                    end
                    counts[:different] > 0 && return
                    if rand(random) < 0.02
                        kill(process, Base.SIGKILL)
                        wait(process)
                        process = start_new_server(folder)
                        counts[:restarts] += 1
                    end
                end
            finally
                kill(process, Base.SIGKILL)
                wait(process)
            end
        end
    end
    return counts
end

# The server in the language does not run tests yet.
remove_tests(text) = replace(text, r", \"tests\": \{.*\}\}\n$" => "}\n")

"Names of one to three things of a program, each as an agent can write it."
function choose_references(random, checked)
    (; program) = checked
    slots = Set(Giulia.get_thing_slot(program, thing) for thing in Iterators.flatten((keys(program.contents), keys(program.names))))
    references = sort!(show_names(checked, [replace(slot, "~" => rand(random, ("~", "~~"))) for slot in sort!(collect(slots))]))
    return isempty(references) ? String[] : rand(random, references, rand(random, 1:3))
end

"The arguments of a random command for a branch, and its input."
function choose_random_command(random, server, branches, branch)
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
        choice < 0.07 && (text = last(split(answer_request!(server, ["show", other], "").text, '\n'; limit = 3)))
        choice > 0.10 && (text = text * "\n" * make_random_text(random, checked))
        return ["set", branch, "--from", "$from", "--whole"], text
    end
    arguments, input = choose_random_edit(random, checked)
    return [arguments[1], branch, "--from", "$from", arguments[2:end]...], input
end
