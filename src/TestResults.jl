# Keeps the results of tests. A result depends on the machine code of the functions that ran, on the methods that its calls with values
# of open types selected, on the fields that it found by their names, on the descriptions of types that the run read, and on the run process. So a result holds in each program that has the same keys in the slots that ran and
# in the names of these selections. The store keeps the names of both with each run. A test that asked about files of the machine has these questions there too, such
# as `input getsize person.json`, and the result holds as long as each question has the same answer.

# Only the code decides whether a test passes or fails. The other outcomes can come from the
# machine. A test whose stack was full, also when a `catch` took the exception, depends on the size of
# the frames in its code, and on a function that could not start. No mark tells which one it is. A test
# in which a search made a `WeakRef` empty depends on when the search started, and so on how much memory
# its code uses. `depends_on_memory` says both.
const KEPT_OUTCOMES = (passed, failed)

"Whether the result of a test holds again. A test that declares an effect outside of the program runs each time. A C function can read what the store does not see, such as a file."
is_kept(checked::CheckedProgram, result::TestResult) =
    result.outcome in KEPT_OUTCOMES && !result.depends_on_memory && !declares_outside_effect(checked, result.test) && all(slot -> depends_only_on_arguments(checked, slot), result.used_slots)

function compute_result_key(runtime_version::String, keys::Vector{String})
    text = IOBuffer()
    print(text, runtime_version)
    foreach(key -> print(text, '\n', key), keys)
    return bytes2hex(sha256(take!(text)))
end

"""
The key of each name of a run in a checked program, or `nothing` when the program has no slot of one of them. A slot has the key of its
code. A selection `selected f(M)` has the key of the methods that the call `f(M)` selects in the program, a field `found size(Item)` that of the
field that the compiler finds, and a type `type Box` that of its description.
"""
function find_used_keys(runtime_path::String, checked::CheckedProgram, names)
    all(name -> is_input_name(name) || is_selected_name(name) || haskey(checked.keys, name), names) || return nothing
    other_keys = merge(compute_selection_keys(checked, filter(is_selected_name, names)), find_input_keys(runtime_path, filter(is_input_name, names)))
    return String[@something get(other_keys, name, nothing) checked.keys[name] for name in names]
end

const INPUT_NAME_START = "input "
is_input_name(name) = startswith(name, INPUT_NAME_START)

"The key that each input has now. A name in the store has no line end, so the name of a file with one stands there as in a written text."
function find_input_keys(runtime_path::String, names)
    isempty(names) && return Dict{String,String}()
    questions = join(unescape_string(chopprefix(name, INPUT_NAME_START)) * '\0' for name in names)
    keys = split(String(run_process(`$runtime_path find-input-keys $(get_agent_folder())`, Vector{UInt8}(questions))), '\0'; keepempty = false)
    length(keys) == length(names) || error("the run process gave $(length(keys)) keys for $(length(names)) questions")
    return Dict{String,String}(zip(names, keys))
end

"The key of each of some selections in a checked program."
compute_selection_keys(checked::CheckedProgram, names) = isempty(names) ? Dict{String,String}() : @lock COMPILER_LOCK begin
    (; program) = use_questions!(checked)
    Dict{String,String}(name => compute_selection_key(program, name) for name in names)
end

function compute_selection_key(program::Compiler.Program, name::AbstractString)
    row = Compiler.get_number!(program.names, String(name))
    number = Compiler.get_question!(program, Compiler.get_key_kind(program.names, row), Compiler.get_key_name(program.names, row))
    Compiler.find_answer!(program, number)
    return bytes2hex(sha256(string(name, '\n', program.answers.texts[program.questions[number].answer])))
end

"""
The kept result of a test in a checked program, or `nothing`.
"""
function find_result(server, checked::CheckedProgram, test::String)
    (; store, runtime_path, runtime_version) = server
    for (run, text) in run_query!(store.database, "SELECT number, slots FROM test_runs WHERE test = ?", checked.keys[test])
        names = split(text, '\n')
        keys = find_used_keys(runtime_path, checked, names)
        keys === nothing && continue
        rows = run_query!(store.database, "SELECT outcome FROM results WHERE run = ? AND keys = ?", run, compute_result_key(runtime_version, keys))
        isempty(rows) || return TestResult(test, TestOutcome(only(only(rows))), 0, false, Set{String}(filter(name -> !is_input_name(name) && !is_selected_name(name), names)),
                                           Set{String}(filter(is_selected_name, names)),
                                           [name => "" for name in names if is_input_name(name)], NO_FAULT, NO_CALLS, NO_TASKS)
    end
    return nothing
end

"""
Keep the results of tests that ran for a checked program.
"""
function add_results!(server, checked::CheckedProgram, results)
    (; store, runtime_path, runtime_version) = server
    change_store!(store) do
        for result in results
            is_kept(checked, result) || continue
            slots = [collect(result.used_slots); collect(result.selections)]
            # A file that changed during the test is there two times, with two keys. So the result holds for no later request.
            inputs = [INPUT_NAME_START * escape_string(name) => key for (name, key) in result.inputs]
            named_keys = sort!([map(Pair, slots, find_used_keys(runtime_path, checked, slots)); inputs])
            test_key, text = checked.keys[result.test], join(first.(named_keys), '\n')
            run_query!(store.database, "INSERT OR IGNORE INTO test_runs (test, slots) VALUES (?, ?)", test_key, text)
            run = only(only(run_query!(store.database, "SELECT number FROM test_runs WHERE test = ? AND slots = ?", test_key, text)))
            run_query!(store.database, "INSERT OR REPLACE INTO results VALUES (?, ?, ?)", run,
                       compute_result_key(runtime_version, String[last.(named_keys);]), Int(result.outcome))
        end
    end
end
