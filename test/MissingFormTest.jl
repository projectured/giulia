# A form that Julia has and that Giulia does not have yet: in an executable, it throws a `MissingFormError`, which a `catch` takes. In a test, it ends the run.
# `stop_at_missing_form(text)` does the same with a text of the program.

load_helpers("CallTableUse", "ExecutableComparison", "InstanceUse")

# A reason that is longer than the room for a short text in the run process.
const LONG_REASON = "the program has no text for $("x"^500) here"

const MISSING_FORMS = """
    abstract type Holder{T} end
    struct Shelf{A,B} <: Holder{Vector{A}}
        first::A
        second::B
    end
    struct Pack{T}
        parts::T
    end
    struct Link{T}
        value::T
        next::Union{Nothing,Link{Pack{T}}}
    end
    @noinline function hide(value)::Any
        return value
    end
    @noinline function read_item(items, index)::String
        return string(items[index])
    end
    function get_parts_type(value::T) where {T}
        return fieldtype(Pack{T}, :parts)
    end
    function count_links(value::T)::Int where {T}
        return length(Link{T}[])
    end
    @noinline function count_rows(file)::Int
        stop_at_missing_form(string("the program has no text for count_rows(file::", typeof(file), ")"))
    end
    @noinline function name_type(value)::String
        return string(typeof(value))
    end
    function use_kind(kind::String)::String
        if kind == "operation"
            return read_item(hide(5), hide(1))
        elseif kind == "array"
            return string(length([hide(Shelf(1, 2)), hide(Shelf(2.5, 2))]))
        elseif kind == "question"
            return string(supertype(hide(Vector)::Type))
        elseif kind == "parameter"
            return string(get_parts_type(hide(kind)))
        elseif kind == "power"
            return string(1.0001 ^ (hide(30000)::Int))
        elseif kind == "tuple"
            return name_type(hide(((2.5, 'a', :b), Val(:a))))
        elseif kind == "written"
            return string(count_rows(hide(kind)))
        elseif kind == "long"
            stop_at_missing_form("$LONG_REASON")
        elseif kind == "endless"
            return string(count_links(hide('a'))::Int)
        end
        return name_type(hide((2.5, 'a', :b)))
    end
    function describe_kind(kind::String)::String
        try
            return use_kind(kind)
        catch exception
            output = IOBuffer()
            showerror(output, exception)
            return string(exception isa MissingFormError, " ", String(Base.take!(output)))
        end
    end
    function read_message(kind::String)::String
        try
            return use_kind(kind)
        catch exception
            if exception isa MissingFormError
                return exception.msg
            end
            return "another exception"
        end
    end
    @noinline function use_with_finally(kind::String)::String
        try
            return use_kind(kind)
        finally
            println("finally")
        end
    end
    @noinline function use_again(kind::String)::String
        try
            return use_kind(kind)
        catch
            println("catch")
            rethrow()
        end
    end
    @noinline function use_quiet(kind::String)::String
        declares(!throws)
        return use_kind(kind)
    end
    function describe_quiet(kind::String)::String
        try
            return use_quiet(kind)
        catch exception
            return string(exception isa MissingFormError)
        end
    end
    @noinline function lose_in_task(kind::String)::String
        task = @async use_kind(kind)
        while task.state === :runnable
            sleep(0.001)
        end
        return string(task.state === :failed)
    end
    @noinline function wait_for_task(kind::String)::String
        task = @async use_kind(kind)
        try
            return fetch(task)::String
        catch exception
            return string(exception isa TaskFailedException && exception.task.result isa MissingFormError)
        end
    end
    function run_mode(mode::String, kind::String)::String
        if mode == "describe"
            return describe_kind(kind)
        elseif mode == "message"
            return read_message(kind)
        elseif mode == "finally"
            return use_with_finally(kind)
        elseif mode == "again"
            return use_again(kind)
        elseif mode == "quiet"
            return describe_quiet(kind)
        elseif mode == "lose"
            return lose_in_task(kind)
        elseif mode == "wait"
            return wait_for_task(kind)
        end
        return use_kind(kind)
    end
    function main(arguments::Vector{String})::Int
        for place in 2:length(arguments)
            println(arguments[place], ": ", run_mode(arguments[1], arguments[place]))
        end
        return 0
    end
    """

const MISSING_FORM_TEXTS = [
    "operation" => "Giulia has no `getindex` of `Int64` and `Int64` yet, and Julia has one",
    "array" => "an array without a written type, such as `Any[...]`, for values of the types Shelf{Int64, Int64} and Shelf{Float64, Int64} is not in the language yet",
    "question" => "`supertype` takes no Vector, because the type above it in Julia is a `DenseVector`, which is no value in the language",
    "parameter" => "the type T in a call that selects its method in the run is not in the language yet",
    "power" => "the exponent 30000 of a float is outside of -4096 to 24576, where Julia computes the power with `log` and `exp`, which the language does not have",
    "tuple" => "the type of a tuple with a `Val` whose value only the run knows is not in the language yet",
    "written" => "the program has no text for count_rows(file::String)",
    "long" => LONG_REASON]
const MISSING_FORM_KINDS = first.(MISSING_FORM_TEXTS)

@testset "a missing form in an executable" begin
    tests = join("function test_$kind()\n    declares(outside_effect)\n    return describe_kind(\"$kind\") == \"\"\nend\n" for kind in MISSING_FORM_KINDS)
    mktempdir() do folder
        with_new_server(folder) do send
            @test ask_json(send, "set", "main"; input = MISSING_FORMS * tests)["errors"] == []
            path = joinpath(folder, "forms")
            @test first(send("build", "main", "main(Vector{String})", path)) == 0
            run_forms(arguments...) = run_executable(path, arguments...; missing_form = nothing)
            "The texts of the missing forms that the error output has, without the line with the calls behind each one."
            find_notes(errors) = [found[1] for found in eachmatch(r"^forms: a missing form: ([^\n]*)\nforms: made from program 2 of main; calls [^\n]+\n"m, errors)]
            has_text((kind, text), found) = startswith(found, text)

            @testset "a `catch` takes it, and its text is that of the end of today" begin
                code, output, errors = run_forms("describe", MISSING_FORM_KINDS..., MISSING_FORM_KINDS..., "none")
                lines = split(chomp(output), '\n')
                @test code == 0 && length(lines) == 2 * length(MISSING_FORM_TEXTS) + 1
                @test [kind for ((kind, text), line) in zip([MISSING_FORM_TEXTS; MISSING_FORM_TEXTS], lines) if !startswith(line, "$kind: true $text")] == []
                # The kind `tuple` threw behind the start of the work on the type of its inner tuple, and this kind needs the same type.
                @test last(lines) == "none: Tuple{Float64, Char, Symbol}"
                @testset "each place is in the error output one time" begin
                    notes = find_notes(errors)
                    @test length(notes) == length(MISSING_FORM_TEXTS) && all(has_text.(MISSING_FORM_TEXTS, notes))
                    @test count("\n", errors) == 2 * length(notes)
                end
                @testset "`giulia explain-fault` names its calls" begin
                    answer = ask_json(send, "explain-fault", path; input = last(run_forms("describe", "operation")))
                    calls = [call["method"] => call["expression"] for call in answer["calls"]]
                    # The call of `read_item` is the last one of `use_kind`, so `use_kind` does not wait for it.
                    @test first(calls) == ("read_item(Any, Any)" => "items[index]") && ("describe_kind(String)" => "use_kind(kind)") in calls
                    @test first(last(calls)) == "main(Vector{String})"
                end
            end
            @testset "the work on a type without an end leaves no half made type for the next use" begin
                # The type of the field `next` needs a larger type each time, so the stack gets full.
                @test run_forms("describe", "endless", "endless", "none")[1:2] == (0, "endless: false StackOverflowError:\nendless: false StackOverflowError:\nnone: Tuple{Float64, Char, Symbol}\n")
            end
            @testset "a program can read the message" begin
                @test run_forms("message", "question")[1:2] == (0, "question: $(Dict(MISSING_FORM_TEXTS)["question"])\n")
                @test run_forms("message", "long", "power", "written")[2] == join("$kind: $(Dict(MISSING_FORM_TEXTS)[kind])\n" for kind in ("long", "power", "written"))
            end
            @testset "without a `catch`, the program ends as today: $kind" for (kind, text) in MISSING_FORM_TEXTS
                code, output, errors = run_forms("use", kind)
                @test (code, output) == (1, "") && startswith(errors, "forms: $text") && contains(errors, r"\nforms: made from program 2 of main; calls [^\n]+\n$") && count("\n", errors) == 2
                @test run_executable(path, "use", kind) == (code, output, errors)
            end
            @testset "a `finally` runs, and a `catch` can throw it again" for (mode, word) in ("finally" => "finally", "again" => "catch")
                code, output, errors = run_forms(mode, "operation")
                text = Dict(MISSING_FORM_TEXTS)["operation"]
                @test (code, output) == (1, "$word\n") && find_notes(errors) == [text]
                @test contains(errors, "\nforms: $text\nforms: made from program 2 of main; calls ")
            end
            @testset "a declaration says nothing about it" begin
                @test run_forms("quiet", "operation")[1:2] == (0, "operation: true\n")
            end
            @testset "a task that fails does not hide it" for mode in ("lose", "wait")
                code, output, errors = run_forms(mode, "operation")
                @test (code, output) == (0, "operation: true\n") && find_notes(errors) == [Dict(MISSING_FORM_TEXTS)["operation"]]
            end
            @testset "the variable `GIULIA_MISSING_FORM` with the value `stop` brings back the end, and another value does not: $kind" for (kind, text) in MISSING_FORM_TEXTS
                code, output, errors = run_executable(path, "describe", kind)
                @test (code, output) == (1, "") && startswith(errors, "forms: $text") && find_notes(errors) == []
                @test first(run_executable(path, "describe", kind; missing_form = "")) == 0
            end
            @testset "a test stops there" begin
                problems = Dict(problem["test"] => problem for problem in ask_json(send, "test", "main", "--all")["problems"])
                for (kind, text) in MISSING_FORM_TEXTS
                    problem = problems["test_$kind()"]
                    @test startswith(problem["reason"], text) && !haskey(problem, "exception")
                end
            end
            @testset "`stop_at_missing_form` takes one text and gives no value: $statement" for (statement, message) in [
                    "stop_at_missing_form(5)" => "String", "stop_at_missing_form()" => "`stop_at_missing_form` needs 1 values", "return stop_at_missing_form(\"a\")" => "gives no value"]
                errors = ask_json(send, "set", "main"; input = "function count_wrong()::Int\n    $statement\nend\n")["errors"]
                @test [error["message"] for error in errors if !contains(error["message"], message)] == [] && length(errors) == 1
            end
        end
    end
end
