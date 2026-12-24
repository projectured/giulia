# The forms of a program that reach an own method through a method of the language, such as `string(value)`, which calls an own `show`. After each edit of the own method,
# stock Julia says what each form gives. A form with an error blocks only its own test, and a kept result of a test is the one that a new run gives.

"""
Some forms with their names, such as `"text" => "string(value)"`, the parameters of the function that each form gets, and the values of its call in a test.
"""
struct FormTable
    forms::Vector{Pair{String,String}}
    parameters::String
    values::String
end

list_form_tests(table) = ["test_$name()" for (name, _) in table.forms]

"The program with the function of each form."
write_form_program(table) = join(("function write_$name($(table.parameters))\n    return $form\nend\n" for (name, form) in table.forms), "\n")

"The tests which say that each form gives a value of the list."
function write_form_tests(table, values)
    return join(("function test_$name()\n    return write_$name($(table.values)) == $(repr(value))\nend\n" for ((name, _), value) in zip(table.forms, values)), "\n")
end

"What each form gives in stock Julia, or `nothing` when it throws. The names of the types stand there without their module."
function run_forms_in_julia(table, program)
    stock = Module(:Stock)
    Base.include_string(stock, program * write_form_program(table))
    return map(table.forms) do (name, _)
        value = try
            Base.include_string(stock, "write_$name($(table.values))")
        catch
            return nothing
        end
        return value isa String ? replace(value, r"(\w+\.)*Stock\." => "") : value
    end
end

"The outcome of each test in the answer of `test`: `passed`, `failed`, `stopped` or `blocked`."
function read_form_outcomes(table, answer)
    outcomes = Dict(test => "passed" for test in list_form_tests(table))
    foreach(problem -> outcomes[problem["test"]] = problem["outcome"], answer["problems"])
    foreach(blocked -> outcomes[blocked["test"]] = "blocked", answer["blocked"])
    count(==("passed"), values(outcomes)) == answer["passed"] || error("the answer does not name each test that did not pass: $answer")
    return outcomes
end

"""
Give the branch `main` a program, and compare the outcome of each test with stock Julia: a form that throws there stops here. `first_values` has what each form gave when
the tests were written. Return the outcomes and all errors of the program.
"""
function check_forms(send, table, program, first_values)
    answer = ask_json(send, "set", "main", "--whole", "--all"; input = "# group main.gl\n" * program * write_form_program(table) * write_form_tests(table, first_values))
    haskey(answer, "blocked_count") || error("the server refused the program: $answer")
    errors = answer["errors"]
    outcomes = read_form_outcomes(table, ask_json(send, "test", "main", "--all"))
    for (test, value, first_value) in zip(list_form_tests(table), run_forms_in_julia(table, program), first_values)
        is_right = outcomes[test] == "blocked" ? !isempty(errors) : outcomes[test] == (value === nothing ? "stopped" : value == first_value ? "passed" : "failed")
        is_right || println("$test is $(outcomes[test]), and stock Julia gives $(repr(value)) after $(repr(first_value))")
        @test is_right
    end
    again = ask_json(send, "test", "main", "--again", "--all")
    @test isempty(again["changed"]) && read_form_outcomes(table, again) == outcomes
    @test outcomes["test_number()"] == "passed"
    return outcomes, errors
end
