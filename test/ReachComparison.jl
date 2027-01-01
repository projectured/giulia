# The random comparisons of `--reached-by`: a function gives the same in a program that has only the definitions that it reaches, and the edit that changes the result of a test
# is a change that this test reaches.

load_helpers("InstanceUse", "LanguageRun", "LanguageText", "NewServerUse", "RandomEdit", "RandomLanguageProgram")

"""
Give `count` random programs of the whole language to a server. For each function that a program runs, the server says which definitions it reaches. The function must
give the same in a program with only these definitions, so `--reached-by` leaves out no definition that a run needs. Return how many definitions the programs have and
how many of them the functions reach, each one counted for each function.
"""
function compare_reached_parts(random, count)
    counts = Dict(name => 0 for name in (:calls, :different, :definitions, :reached))
    with_new_server(mktempdir(); seed = draw_server_seed(random)) do send
        for _ in 1:count
            text, runs = make_language_program(random)
            text = TEXT_FUNCTIONS * text
            code, answer = send("set", "main", "--whole"; input = "# group main.gl\n\n" * text)
            code == 0 || error("the server does not take the program: $answer\n$text")
            slots = list_definitions(send, text)
            whole = compile_program(text)
            bound = Compiler.make_bound_program(whole.questions)
            for run in runs
                reached = Set(list_definitions(send, text, "--reached-by", run))
                counts[:definitions], counts[:reached] = counts[:definitions] + length(slots), counts[:reached] + length(reached)
                calls = [run => argument for argument in ("", "héllo")]
                counts[:calls] += length(calls)
                results = run_calls(whole, calls; time_limit = 0.02)
                part = try
                    compile_program(text; has_definition = slot -> sort_unions(Compiler.write_names(bound, slot)) in reached)
                catch exception
                    exception isa ErrorException || rethrow()
                    counts[:different] += 1
                    println("The part that $run reaches has errors: $(exception.msg)\nwithout $(join(setdiff(slots, reached), ", "))\nin the program:\n$text\n")
                    continue
                end
                for (call, expected, result) in zip(calls, results, run_calls(part, calls; time_limit = 0.02))
                    any(has_reached_limit, (expected, result)) && continue
                    describe_result(expected) == describe_result(result) && continue
                    counts[:different] += 1
                    println("$call gives $(describe_result(result)) and not $(describe_result(expected))\nwithout $(join(setdiff(slots, reached), ", "))\nin the program:\n$text\n")
                end
                free_program!(part.questions)
            end
            free_program!(whole.questions)
        end
    end
    return NamedTuple(counts)
end

describe_result(result::CallResult) = (result.outcome, result.text, result.exception)

"The names of the definitions of the branch `main`, or of a part of it, which has the program `text`. The parts of a union have the order of their texts, because the server has them in another one."
function list_definitions(send, text, words...)
    code, answer = send("list", "main", "--in", "main.gl", words..., "--all")
    code == 0 || error("the server does not list the definitions: $(join(words, ' ')) gives $answer\nin the program:\n$text")
    return [sort_unions(definition["slot"]) for definition in first(read_json_value(answer))["definitions"]]
end

"""
Make random edits of a random program with tests, each one in a new branch. Half of the tests call their function through a method with type parameters. An edit gives or deletes one
definition, and many give an error, which blocks a part of the tests. When a
test then has another result, `compare --reached-by` with this test names the edit. Most edits that block a test go away again, so that the next ones find tests that run. Return how
many edits were made, and how many results of tests moved, with those that an error blocks before or after the edit.
"""
function compare_reached_edits(random, edit_count)
    counts = Dict(name => 0 for name in (:edits, :refused, :kept, :moved, :blocked, :different))
    with_new_server(mktempdir(); seed = draw_server_seed(random)) do send
        text = make_tested_program(random; condition_chance = 0.2, operation_chance = 0.3, parameter_chance = 0.5)
        code, answer = send("set", "main"; input = text)
        code == 0 || error("the server does not take the program: $answer\n$text")
        branch, definitions, results = "main", make_program(text).definitions, read_test_results(send, "main")
        for number in 1:edit_count
            new_branch, new_definitions = "edit-$number", copy(definitions)
            send("branch", new_branch, branch)
            if rand(random) < 0.2
                slot, input = rand(random, sort!([slot for slot in keys(definitions) if !startswith(slot, "test_")])), ""
                code, answer = send("delete", new_branch, slot)
                delete!(new_definitions, slot)
            else
                input = make_random_definition(random, Giulia.Program(definitions); operation_chance = 0.3)
                definition = only(read_definitions(input))
                slot = Giulia.get_slot(definition)
                code, answer = send("set", new_branch; input)
                new_definitions[slot] = definition
            end
            counts[code == 0 ? :edits : :refused] += 1
            new_results = code == 0 ? read_test_results(send, new_branch) : results
            moved = sort!([test for (test, result) in new_results if !is_same_result(result, results[test])])
            is_blocked(test) = any(haskey(results[test], "error_in") for results in (results, new_results))
            counts[:moved] += length(moved)
            counts[:blocked] += count(is_blocked, moved)
            for test in moved
                _, answer = send("compare", branch, new_branch, "--reached-by", test, "--names", "--all")
                isempty(get(first(read_json_value(answer)), "groups", [])) || continue
                counts[:different] += 1
                println("No change reaches $test, which had $(results[test]) and has $(new_results[test]) after the edit of $slot:\n$input\nThe answer is $answer\n" *
                        "The program after it:\n$(last(send("show", new_branch)))\n")
            end
            if code == 0 && (!any(is_blocked, moved) || rand(random) < 0.1)
                counts[:kept] += 1
                branch, definitions, results = new_branch, new_definitions, new_results
            end
        end
    end
    return NamedTuple(counts)
end

"Whether two results of a test are the same for its run. The reason of a `MethodError` also names methods that do not take the values, which the run does not need."
function is_same_result(result, other)
    remove_reason(result) = get(result, "exception", "") == "MethodError" ? filter(part -> first(part) != "reason", result) : result
    return remove_reason(result) == remove_reason(other)
end

"What the server says about each test of a branch: nothing for a test that passes, its problem, or the definition with an error that blocks it."
function read_test_results(send, branch)
    code, answer = send("test", branch, "--all")
    tests = first(read_json_value(answer))
    haskey(tests, "problems") || error("the server does not run the tests: $answer")
    found = Dict{String,Any}(entry["test"] => delete!(entry, "used") for entry in [tests["problems"]; tests["blocked"]])
    code, answer = send("list", branch, "--in", "main.gl", "--all")
    slots = [definition["slot"] for definition in first(read_json_value(answer))["definitions"]]
    return Dict(slot => get(found, slot, Dict()) for slot in slots if startswith(slot, "test_"))
end
