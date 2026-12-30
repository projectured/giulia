# Compares the calls of a program in the server of the cases with stock Julia.

load_helpers("CaseServer", "GitUse", "InstanceUse", "LanguageRun")

"""
Call a function as `with_case` does. The branch `main` of the case has the library. The first case of a file loads the library, which needs a folder of git.
"""
function with_library_case(action, case)
    server_folder = get_case_server()
    if first(send_command(server_folder, "show", "library")) != 0
        mktempdir() do folder
            git(folder, "init", "-q", "-b", "main")
            cp(joinpath(dirname(@__DIR__), "library"), joinpath(folder, "library"))
            commit_folder(folder)
            code, answer = send_command(server_folder, "load", joinpath(folder, "library"), "library"; limit = 120)
            code == 0 || error("the library did not load: $answer")
        end
    end
    return with_case(action, case; start = "library")
end

"The text of a function for each expression. It gives the text of the value, or the name of the exception."
function make_text_functions(expressions)
    return join("function run_$index(text::String)::String\n    try\n        return string($expression)\n    catch exception\n        return string(\"throws \", nameof(typeof(exception)))\n    end\nend\n"
                for (index, expression) in enumerate(expressions))
end

"""
Set a program in the branch `main` of a case with `options` for the command, and compare functions of it with stock Julia. `text` is the program for both languages, and each function in `names` takes a text and gives a text. The result has the first error of
the check for each definition, and the functions with another result: the name, the text of Julia, and what the server said, which is the text of Giulia, why the run ended, or the error of the check.
"""
function compare_case(send, text, names; options = ["--all"])
    program_module = define_in_julia(text)
    expected = Dict{String,String}()
    for name in names
        outcome, result, _ = run_in_julia(program_module, name, "a")
        outcome == Giulia.passed || error("$name has no result in stock Julia: $result")
        expected[name] = result
    end
    tests = join("function test_$name()\n    text = $name(\"a\")\n    text == \"$(escape_string(expected[name], ['"', '$']))\" || error(text)\n    return true\nend\n" for name in names)
    answer = read_json_answer(send("set", "main", options...; input = text * tests, limit = 120))
    haskey(answer, "tests") || error("the server refused the text: $(first(string(answer), 2000))")
    errors = Dict{String,String}()
    foreach(item -> get!(errors, hide_numbers(item["slot"]), item["message"]), answer["errors"])
    found = Dict{String,String}(hide_numbers(item["test"]) => string(item["outcome"], ": ", get(item, "reason", get(item, "exception", ""))) for item in answer["tests"]["problems"])
    foreach(item -> found[hide_numbers(item["test"])] = "an error of $(item["error_in"]): $(get(errors, hide_numbers(item["error_in"]), "without a message"))", answer["tests"]["blocked"])
    is_complete = answer["tests"]["passed"] + length(found) == length(names)
    is_complete || error("the server ran $(answer["tests"]["passed"]) + $(length(found)) tests of $(length(names)): $(first(string(get(answer["tests"], "error", "")), 500))")
    return (; errors, differences = [(name, expected[name], found["test_$name()"]) for name in names if haskey(found, "test_$name()")])
end
