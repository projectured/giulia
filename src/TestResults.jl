# Keeps the results of tests. A result depends on the machine code of the functions that ran, and on
# the run process. So a result holds in each program that has the same keys in the slots that ran.

# Only the code decides whether a test passes or fails. The other outcomes can come from the
# machine. A test with a full stack also depends on a function that could not start, and no mark
# tells which one it is.
const KEPT_OUTCOMES = (passed, failed)

"Whether the result of a test holds again. A C function can read what the store does not see, such as a file or a clock."
is_kept(checked::CheckedProgram, result::TestResult) =
    result.outcome in KEPT_OUTCOMES && all(slot -> depends_only_on_arguments(checked, slot), result.used_slots)

function compute_result_key(checked::CheckedProgram, runtime_version::String, slots)
    text = IOBuffer()
    print(text, runtime_version)
    foreach(slot -> print(text, '\n', checked.keys[slot]), slots)
    return bytes2hex(sha256(take!(text)))
end

"""
The kept result of a test in a checked program, or `nothing`.
"""
function find_result(store::Store, checked::CheckedProgram, runtime_version::String, test::String)
    for (run, text) in run_query!(store.database, "SELECT number, slots FROM test_runs WHERE test = ?", checked.keys[test])
        slots = split(text, '\n')
        all(slot -> haskey(checked.keys, slot), slots) || continue
        rows = run_query!(store.database, "SELECT outcome FROM results WHERE run = ? AND keys = ?", run, compute_result_key(checked, runtime_version, slots))
        isempty(rows) || return TestResult(test, TestOutcome(only(only(rows))), 0, Set{String}(slots), NO_FAULT)
    end
    return nothing
end

"""
Keep the results of tests that ran for a checked program.
"""
function add_results!(store::Store, checked::CheckedProgram, runtime_version::String, results)
    change_store!(store) do
        for result in results
            is_kept(checked, result) || continue
            slots = sort!(collect(result.used_slots))
            test_key, text = checked.keys[result.test], join(slots, '\n')
            run_query!(store.database, "INSERT OR IGNORE INTO test_runs (test, slots) VALUES (?, ?)", test_key, text)
            run = only(only(run_query!(store.database, "SELECT number FROM test_runs WHERE test = ? AND slots = ?", test_key, text)))
            run_query!(store.database, "INSERT OR REPLACE INTO results VALUES (?, ?, ?)", run,
                       compute_result_key(checked, runtime_version, slots), Int(result.outcome))
        end
    end
end
