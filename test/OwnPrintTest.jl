# An own `show`, `print` or `showerror`, and the forms of a program that reach it through a method of the language: a known value, an open value, a part of an
# array, of a tuple and of a struct, and a function as a value. After each edit of the own method, stock Julia says what each form gives. A form with an error blocks only
# its own test, and a kept result of a test is the one that a new run gives.

load_helpers("InstanceUse", "NamedProgram", "NewServerUse", "ServerUse")

const TYPES = """
    struct Label
        name::String
    end

    struct Other
        size::Int
    end

    struct Box{T}
        value::T
    end

    struct Holder
        value::Any
    end

    function run_action(action, value)
        io = IOBuffer()
        action(io, value)
        return String(Base.take!(io))
    end

    function call_action(action, value)
        return action(value)
    end

    function count_parts(value::Any)
        return 1
    end

    function count_parts(value::Other)
        return 2
    end
    """

# Each form gives a text or a number for a `value` of an open type.
const FORMS = ["text" => "string(value)", "joined" => "\"a \$value\"", "repr" => "repr(value)", "array" => "string(Any[value])", "tuple" => "string((value, 1))",
               "field" => "string(Holder(value))", "print" => "run_action(print, value)", "show" => "run_action(show, value)", "showerror" => "run_action(showerror, value)",
               "closure" => "run_action((io, part) -> print(io, part, 1), value)", "closure_show" => "run_action((io, part) -> show(io, part), value)",
               "closure_error" => "run_action((io, part) -> showerror(io, part), value)", "known" => "string(Label(\"a\"))", "known_repr" => "repr(Label(\"a\"))",
               "known_array" => "string([Label(\"a\")])", "known_box" => "string(Box(1))", "own_function" => "call_action(count_parts, value)", "number" => "string(1)"]
const TESTS = ["test_$name()" for (name, _) in FORMS]
const FORM_PROGRAM = join(("function write_$name(value)\n    return $form\nend\n" for (name, form) in FORMS), "\n")

make_method(name, type, body, parameters = "") = "function Base.$name(io::IO, value::$type)$parameters\n    print(io, $body)\nend\n"

"What each form gives in stock Julia for the value `Label(\"a\")`, or `nothing` when it throws. The names of the types stand there without their module."
function run_in_julia(program)
    stock = Module(:Stock)
    Base.include_string(stock, program * FORM_PROGRAM)
    return map(FORMS) do (name, _)
        value = try
            Base.invokelatest(() -> getfield(stock, Symbol("write_", name))(stock.Label("a")))
        catch
            return nothing
        end
        return value isa String ? replace(value, r"(\w+\.)*Stock\." => "") : value
    end
end

"The outcome of each test in the answer of `test`: `passed`, `failed` or `blocked`."
function read_form_outcomes(answer)
    outcomes = Dict(test => "passed" for test in TESTS)
    foreach(problem -> outcomes[problem["test"]] = problem["outcome"], answer["problems"])
    foreach(blocked -> outcomes[blocked["test"]] = "blocked", answer["blocked"])
    count(==("passed"), values(outcomes)) == answer["passed"] || error("the answer does not name each test that did not pass: $answer")
    return outcomes
end

@testset "each form that reaches an own `$name` through the language" for name in ("show", "print", "showerror")
    base = TYPES * make_method(name, "Other", "\"other\"")
    texts = run_in_julia(base)
    tests = join(("function test_$form()\n    return write_$form(Label(\"a\")) == $(repr(text))\nend\n" for ((form, _), text) in zip(FORMS, texts)), "\n")
    own_count = "function count_parts(value::Label)\n    return 3\nend\n"
    with_new_server(mktempdir()) do send
        "Give the branch a program, and compare the outcome of each test with stock Julia. Return the outcomes and the errors of the program."
        function check_program(program)
            answer = ask_json(send, "set", "main", "--whole"; input = "# group main.gl\n" * program * FORM_PROGRAM * tests)
            haskey(answer, "blocked_count") || error("the server refused the program: $answer")
            errors = answer["errors"]
            outcomes = read_form_outcomes(ask_json(send, "test", "main", "--all"))
            for (test, text, first_text) in zip(TESTS, run_in_julia(program), texts)
                is_right = outcomes[test] == "blocked" ? !isempty(errors) : text !== nothing && outcomes[test] == (text == first_text ? "passed" : "failed")
                is_right || println("$test with an own $name is $(outcomes[test]), and stock Julia gives $(repr(text)) after $(repr(first_text))")
                @test is_right
            end
            again = ask_json(send, "test", "main", "--again", "--all")
            @test isempty(again["changed"]) && read_form_outcomes(again) == outcomes
            @test outcomes["test_number()"] == "passed"
            return outcomes, errors
        end
        first_outcomes, errors = check_program(base)
        @test isempty(errors) && all(==("passed"), values(first_outcomes))
        added = base * make_method(name, "Label", "\"<\", value.name, \">\"") * own_count
        outcomes, errors = check_program(added)
        @test isempty(errors) && outcomes["test_$name()"] == outcomes["test_own_function()"] == "failed"
        @test isempty(last(check_program(base * make_method(name, "Label", "\"[\", value.name, Any[1]"))))
        # An error in the own method stands only there. It blocks the tests that can reach the method.
        outcomes, errors = check_program(base * make_method(name, "Label", "value.nme"))
        @test [error["slot"] for error in errors] == ["$name(IO, Label)"] && outcomes["test_$name()"] == "blocked"
        @test check_program(added)[1]["test_$name()"] == "failed"
        @test first(check_program(base)) == first_outcomes
        # The run process can not select a method with a type parameter for an open value, so the error stands at each form with such a value.
        outcomes, errors = check_program(base * make_method(name, "Box{T}", "\"box\"", " where {T}"))
        @test all(error -> startswith(error["slot"], "write_") && contains(error["message"], "the selection of $name(IO, Box) for a value of the type Any is not in the language yet"), errors)
        @test issetequal([error["slot"] for error in errors], ["write_$(test[6:end-2])(Any)" for test in TESTS if outcomes[test] == "blocked"])
    end
end

@testset "a request and an executable beside an own `show` that the run can not call" begin
    program = """
        struct Holder
            value::Any
        end

        struct Box{T}
            value::T
        end

        function fail(value)
            throw(value)
        end

        function main()
            println(string(Box(1)))
            fail(Holder(1))
        end
        """
    for (method, message) in (make_method("show", "Box{T}", "\"box\"", " where {T}") => "the selection of show(IO, Box) for a value of the type Any is not in the language yet",
                              make_method("show", "Holder", "value.size") => "the request can not run, because show(IO, Holder) has an error")
        mktempdir() do folder
            with_new_server(folder) do send
                @test first(send("set", "main"; input = program * method)) == 0
                @test first(send("start", "main", "work")) == 0
                @test ask_json(send, "evaluate", "work", "string(1)")["value"] == "\"1\""
                for request in ("string(Any[1])", "action = print", "(part -> string(part))(Any[1])")
                    code, answer = send("evaluate", "work", request)
                    @test code == 1 && contains(answer, message)
                end
                # The own `show` can not write the value that ends the run, so the executable writes the name of its type.
                path = joinpath(folder, "program")
                @test first(send("build", "main", "main()", path)) == 0
                output, errors = IOBuffer(), IOBuffer()
                run(pipeline(ignorestatus(`$path`); stdout = output, stderr = errors))
                @test String(take!(output)) == (contains(method, "Box") ? "box\n" : "Box{Int64}(1)\n") && startswith(String(take!(errors)), "program: Holder\n")
            end
        end
    end
end

# Each function as a value of an open type gets 0 to 4 values. When no method of stock Julia takes them, the call throws a `MethodError` and the `catch` takes it. When only Julia
# takes them, the run ends with this reason, and no `catch` takes it.
@testset "a call of a print as a value that only Julia takes ends the run" begin
    values = ["", "IOBuffer()", "1", "IOBuffer(), 1", "1, 2", "IOBuffer(), IOBuffer()", "IOBuffer(), \"a\", \"b\"", "1, 2, 3", "IOBuffer(), 1, 2, 3"]
    program = "struct Label\n name::String\nend\n\nfunction open_value(value)::Any\n return value\nend\n" * join(map(0:4) do count
        arguments = join(["value_$index" for index in 1:count], ", ")
        "function call_value(action$(count == 0 ? "" : ", ")$arguments)::String\n try\n  (action::Function)($arguments)\n catch\n  return \"a catch\"\n end\n return \"takes\"\nend\n"
    end)
    stock = Module()
    Core.eval(stock, Meta.parseall(program))
    calls = ["call_value(open_value($name)$(arguments == "" ? "" : ", ")$arguments)" for name in ("print", "show", "showerror") for arguments in values]
    taken = [redirect_stdout(() -> Core.eval(stock, Meta.parse(call)), devnull) == "takes" for call in calls]
    tests = join("function test_$index()\n return $call == \"$(taken[index] ? "takes" : "a catch")\"\nend\n" for (index, call) in enumerate(calls))
    mktempdir() do folder
        with_new_server(folder) do send
            for method in ("", "function Base.print(io::IO, label::Label)\n print(io, label.name)\nend\n")
                @test first(send("set", "main"; input = program * tests * method)) == 0
                problems = ask_json(send, "test", "main", "--all")["problems"]
                limits = [parse(Int, problem["test"][6:end-2]) for problem in problems if contains(get(problem, "reason", ""), r"^Giulia has no call of typeof\(\w+\) with .* yet, and Julia has one$")]
                @test length(limits) == length(problems) && all(index -> taken[index], limits)
                @test issetequal(limits, [1, 2, 3, 5, 7, 8, 9, 11, 12])
            end
        end
    end
end
