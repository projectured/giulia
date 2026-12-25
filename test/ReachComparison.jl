# The random comparison of `--reached-by`: a function gives the same in a program that has only the definitions that it reaches.

load_helpers("InstanceUse", "LanguageRun", "LanguageText", "NewServerUse", "RandomLanguageProgram")

"""
Give `count` random programs of the whole language to a server. For each function that a program runs, the server says which definitions it reaches. The function must
give the same in a program with only these definitions, so `--reached-by` leaves out no definition that a run needs. Return how many definitions the programs have and
how many of them the functions reach, each one counted for each function.
"""
function compare_reached_parts(random, count)
    counts = Dict(name => 0 for name in (:calls, :different, :definitions, :reached))
    with_new_server(mktempdir()) do send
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
