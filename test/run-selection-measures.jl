# What an edit costs in a program whose calls select their method when the program runs: section 10 of the plan
# `plan/pending/a-call-selects-its-method-when-the-program-runs.md`, with the real server in the language.
#
#   julia --project test/run-selection-measures.jl [<callers>]
#
# The program has 100 callers of each kind, as the probe of the plan, or the count of the command line. The script prints a table with the functions that the
# compiler checks again, the functions and the other blocks that it compiles, the tests that run and the tests that can not run. It ends with the
# exit code 1 when a list is not the one of `list_selection_edits`.

include("Setup.jl")
load_helpers("EditCost")

"Whether a slot is that of a function, and not that of a block such as `open width(Label)`."
is_function_slot(slot) = !startswith(slot, r"[a-z]+ ")

function main(caller_count)
    failures = String[]
    println("| Edit, with $caller_count callers of each kind | the probe | checked | compiled functions | other blocks | tests that ran | tests with an error behind them |")
    println("|---|---|---|---|---|---|---|")
    mktempdir() do folder
        with_new_server(folder) do send
            measure_selection_edits(send, folder, caller_count) do edit, _, answer, cost
                functions = count(is_function_slot, cost.compiled)
                println("| ", join((edit.name, edit.probe, length(cost.checked), functions, length(cost.compiled) - functions, length(cost.ran),
                                    count("\"error_in\"", answer)), " | "), " |")
                for name in (:checked, :compiled, :ran)
                    found, expected = getfield(cost, name), getfield(edit, name)
                    found == expected || push!(failures, "$(edit.name), $name: more $(setdiff(found, expected)), missing $(setdiff(expected, found))")
                end
            end
        end
    end
    foreach(println, failures)
    return isempty(failures) ? 0 : 1
end

exit(main(parse(Int, get(ARGS, 1, "100"))))
