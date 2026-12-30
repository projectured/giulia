# What an answer shows of a value or of a call, and the names in a request of an instance.
#
# The cases share one server, and each one has the branches of its commands for itself.

load_helpers("CaseServer", "InstanceUse")

# ExplainUnnamedArgument
#
# A test that does not pass calls a method with an argument without a name, such as `::Int` or `::Type{T}`. `explain` of this test shows the call. For an argument
# with the type `Type{T}`, it shows the name of the type (fault 155).

@testset "explain of a call with an argument without a name" begin
    methods = ["a number" => ("::Int, x::Int", "", "take(5, 1)"), "a type" => ("::Type{T}, x::Int", " where {T}", "take(Int, 1)"), "a type with a name" => ("type::Type{T}, x::Int", " where {T}", "take(Int, 1)"),
               "a name" => ("first::Int, x::Int", "", "take(5, 1)")]
    with_case("ExplainUnnamedArgument") do send, _
        for (place, (name, (arguments, limits, call))) in enumerate(methods)
            @testset "$name" begin
                branch = "edit-$place"
                send("branch", branch, "main")
                code, _ = send("set", branch, "--all"; input = "function take($arguments)::Int$limits\n    return x\nend\n\nfunction test_take()\n    return $call == 2\nend\n")
                @test code == 0
                code, answer = send("explain", branch, "test_take")
                @test code == 0 && !contains(answer, "a fault in the server")
                @test contains(answer, "\"outcome\": \"failed\"") && !contains(answer, "[, ")
            end
        end
    end
end

# ExplainValWithoutValue
#
# The last calls of `giulia explain` show the value in a `Val`, so a reader can tell `show_mark(Val(:dark))` from `show_mark(Val(:light))` (fault 165). The text is
# the one that the program prints, `Val{:dark}()`.

@testset "explain shows the value of a Val" begin
    values = [":dark" => "Val{:dark}()", "Symbol(\"two words\")" => "Val{Symbol(\\\"two words\\\")}()", "1" => "Val{1}()", "true" => "Val{true}()"]
    tests = join("function test_$place()\n    return show_mark(Val($value))\nend\n" for (place, (value, _)) in enumerate(values))
    with_case("ExplainValWithoutValue") do send, _
        @test send("set", "main", "--all"; input = "function show_mark(mark::Val)::Bool\n    return false\nend\n" * tests)[1] == 0
        for (place, (_, text)) in enumerate(values)
            @test contains(send("explain", "main", "test_$place()")[2], "show_mark($text)")
        end
    end
end

# ShownArrayOfTuples
#
# The answer of `evaluate` shows the parts of a tuple in a `Vector{Tuple}` as Julia does: `Tuple[(true, false)]`. The type of the elements says only `Tuple`, so
# nothing is known about the parts. For `Tuple{Vararg{Bool}}`, the type says that each part is a `Bool`, and Julia shows `1`.

# The same definitions in Giulia and in Julia.
const LISTS = """
    function list_any()
        return Tuple[(true, false), (1.5f0, 1), (Any[true], [1.5f0])]
    end

    function list_known()
        return Tuple{Vararg{Bool}}[(true, false)]
    end

    function list_first()
        return Tuple{Bool,Vararg}[(true, true)]
    end
    """

@testset "evaluate shows an array of tuples of each length as Julia does" begin
    julia = Module()
    Base.include_string(julia, LISTS)
    with_case("ShownArrayOfTuples") do send, _
        code, _ = send("set", "main"; input = LISTS)
        @test code == 0
        code, _ = send("start", "main", "worker")
        @test code == 0
        for name in ("list_any", "list_known", "list_first")
            _, answer = send("evaluate", "worker", "$name()")
            expected = repr(Base.invokelatest(getproperty(julia, Symbol(name))))
            @test contains(answer, "\"value\": \"$expected\"")
        end
    end
end

# OrderOfPartsOfText
#
# `string(a, b)`, `"$a $b"`, `print(a, b)` and `println(a, b)` compute all values before they print the first one, as stock Julia does:
#
#     string(counter, " ", add!(counter))      # "c1 1"
#
# So a later part that changes the value of an earlier one shows in the text, and an own `print` does not run when a later part throws.

@testset "a text computes all its values before it prints the first one" begin
    program = """
        mutable struct Count
            size::Int
        end

        function Base.show(io::IO, count::Count)
            print(io, "c", count.size)
        end

        mutable struct Plain
            size::Int
        end

        function add!(count)
            count.size = count.size + 1
            return count.size
        end

        function stop_after(count::Count)::Int
            throw(ArgumentError("no number"))
        end

        struct Loud
            count::Count
        end

        function Base.show(io::IO, loud::Loud)
            add!(loud.count)
            print(io, "loud")
        end

        function test_output()
            count = Count(0)
            io = IOBuffer()
            print(io, count, " ", add!(count))
            return String(Base.take!(io)) == "c1 1"
        end

        function test_string()
            count = Count(0)
            return string(count, " ", add!(count)) == "c1 1"
        end

        function test_text()
            count = Count(0)
            return "\$count \$(add!(count))" == "c1 1"
        end

        function test_plain()
            count = Plain(0)
            return string(count, " ", add!(count)) == "Plain(1) 1"
        end

        function test_array()
            counts = [Count(0)]
            return string(counts, " ", add!(counts[1])) == "Count[c1] 1"
        end

        function test_throw()
            count = Count(0)
            try
                string(Loud(count), stop_after(count))
            catch problem
                return count.size == 0
            end
            return false
        end
        """
    with_case("OrderOfPartsOfText") do send, _
        code, answer = send("set", "main"; input = program)
        @test (code, contains(answer, "\"line\"")) == (0, false)
        _, answer = send("test", "main", "--all")
        for test in ("output", "string", "text", "plain", "array", "throw")
            @test (test, contains(answer, "\"test\": \"test_$(test)()\"")) == (test, false)
        end
    end
end

# NameWithTypeInRequest
#
# A request of `evaluate` that names a variable of the instance only with a type, as `count::Int`, gets the variable, also when the program has a constant with this
# name (fault 117).

@testset "a request gets a variable of the instance that it names with a type" begin
    with_case("NameWithTypeInRequest") do send, _
        code, answer = send("set", "main"; input = """
            const LIMIT = 1

            function open_it(value)::Any
                return value
            end

            function call_it(action)
                return action()
            end
            """)
        @test code == 0 && contains(answer, "\"errors\": []")
        @test first(send("start", "main", "worker")) == 0
        @test first(send("evaluate", "worker", "count = 5; open = open_it(4); items = [3, 1]; LIMIT = 7")) == 0
        expected = ["count" => "5", "count::Int" => "5", "open::Int" => "4", "(open::Int) + 1" => "5", "items[open::Int - 3]" => "3", "call_it(() -> count::Int)" => "5",
                    "[count::Int]" => "[5]", "other = open::Int; other" => "4", "count = count::Int + 1; count" => "6", "LIMIT" => "7", "LIMIT::Int" => "7"]
        get_value(question) = (found = match(r"\"value\": \"([^\"]*)\"", last(send("evaluate", "worker", question))); found === nothing ? "no value" : String(found[1]))
        @test [question => get_value(question) for (question, _) in expected] == expected
    end
end

# TypedNameInRequest
#
# A request to an instance names a variable with a type, as `table::Table` (fault 117). The program has constants and functions with the names of some variables.
# Stock Julia gives the results: the program is a module, and another module uses it, as the REPL does.

const REQUEST_PROGRAM = """
    struct Item
        size::Int
    end
    struct Box{T}
        value::T
    end
    mutable struct Table
        rows::Vector{Int}
    end
    const limit = 5
    const labels = ["x", "y"]
    function scale(value::Int; factor::Int = 2)::Int
        return value * factor
    end
    function width()::Int
        return 80
    end
    function apply(call, value)
        return call(value)
    end
    function hide(value)::Any
        return value
    end
    """

const REQUEST_START = ["table = Table([1, 2, 3])", "count = 4", "text = \"a\"", "box = Box(7)", "open = hide(8)", "nothing_yet = nothing", "limit = 50", "width = 9", "pair = (1, \"b\")", "named = (size = 3, name = \"c\")", "values = Any[1, \"d\"]", "flag = true", "item = Item(6)", "factor = 10", "call = value -> value + 1\ncall(1)"]

# Each request, and whether it is only for Giulia to answer without a fault, because the REPL has another rule.
const TYPED_REQUESTS = [
    # A constant or a function of the program has the name.
    "limit::Int", "limit::Int + 1", "limit", "labels::Vector{String}", "length(labels::Vector{String})", "width::Int", "scale(limit::Int)", "scale(limit::Int; factor = limit::Int)", "scale::Function === scale", "apply(value -> value + limit::Int, 1)",
    # A wrong type.
    "count::String", "limit::String", "labels::Vector{Int}", "box::Box{String}", "table::Item", "nothing_yet::Int", "pair::Tuple{Int,Int}", "(count::Int, count::String)", "open::String",
    # A name that is no variable.
    "missing_name::Int", "apply(value -> missing_name::Int, 1)", "count::MissingType", "missing_name::MissingType", "table::Box",
    # Types with braces and unions.
    "box::Box{Int} === box", "(box::Box).value", "(box::Box{Int}).value::Int", "(box::Box{<:Integer}).value", "(pair::Tuple{Int,String})[2]", "(named::@NamedTuple{size::Int, name::String}).name", "open::Union{Nothing,Int}", "nothing_yet::Nothing", "nothing_yet::Union{Nothing,Int}", "length(values::Vector{Any})", "values::Vector", "(open::Any)::Int", "open::Real",
    # Places of the name.
    "(table::Table).rows[count::Int - 1]", "table.rows[count::Int - 2] = count::Int", "table.rows", "scale(count::Int; factor = factor::Int)", "scale(count; factor::Int)", "apply(value -> value + count::Int, open::Int)", "apply(count -> count::Int + 1, 2)", "apply((count::Int) -> count + 1, 3)", "apply(value -> apply(other -> other + value + count::Int, 1), 2)",
    "\"\$(count::Int) \$(text::String)\"", "flag::Bool && count::Int > 3", "[count::Int, limit::Int]", "Int[count::Int]", "(count::Int, text::String)", "(a = count::Int, b = limit::Int).b", "Box(count::Int).value", "Box{Int}(count::Int).value", "Item(count::Int).size", "(item::Item).size::Int", "-count::Int", "!(flag::Bool)",
    "call::Function === call", "(call::Function)(1)", "count::Int === count", "typeof(count::Int)", "string(count::Int, limit::Int)", "count isa Int && (count::Int) == 4",
    # An assignment, and then the name with its type.
    "count = count::Int + 1", "count::Int", "count = 2\ncount::Int", "text = 5\ntext::Int", "text::String", "limit = limit::Int + 1\nlimit::Int", "limit::Int", "fresh = limit::Int", "fresh::Int", "for value in values::Vector{Any}\n    print(value)\nend\ncount::Int", "for index in 1:count::Int\n    print(index)\nend\ncount::Int", "total = 0\nfor count in 1:3\n    print(count::Int)\nend\ncount::Int",
    "item = item::Item\nitem::Item === item", "table::Table === table", "other = table::Table\npush!(other.rows, 9)\nlength((table::Table).rows)", "other_labels = labels::Vector{String}\nother_labels::Vector{String}", "labels", "width = \"wide\"\nwidth::String"]

"The value or the kind of the end of a request in stock Julia."
function ask_julia(user, code)
    try
        value = Core.eval(user, Meta.parse("begin\n$code\nend"))
        return "value " * replace(repr(value), r"(\w+\.)*Program\." => "")
    catch exception
        exception isa LoadError && (exception = exception.error)
        return "throws " * string(nameof(typeof(exception)))
    end
end

@testset "a request names a variable with a type" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    names = ["Item", "Box", "Table", "limit", "labels", "scale", "width", "apply", "hide"]
    user = Module(:User)
    Core.eval(user, Meta.parse("module Program\nexport $(join(names, ", "))\n$REQUEST_PROGRAM\nend"))
    Core.eval(user, Meta.parse("using .Program"))
    different = String[]
    with_case("TypedNameInRequest") do send, _
        println(report, "set\t", first(last(send("set", "main"; input = REQUEST_PROGRAM)), 300))
        println(report, "start\t", first(last(send("start", "main", "a")), 200))
        for code in [REQUEST_START; TYPED_REQUESTS]
            expected = ask_julia(user, code)
            answer = ask_json(send, "evaluate", "a", code)
            result = answer["code"] == 0 && haskey(answer, "value") ? "value " * string(answer["value"]) : replace(string(Dict(key => part for (key, part) in answer if !(key in ("program", "newer", "code", "compiled")))), "\n" => " ")
            is_same = result == expected || startswith(expected, "throws ") && !startswith(result, "value ")
            println(report, is_same ? "same" : "DIFFERENT", "\t", replace(code, "\n" => "; "), "\tJulia: ", expected, "\tGiulia: ", first(result, 400))
            is_same || push!(different, code)
            contains(result, "fault in the server") && push!(different, "FAULT $code")
        end
        # A new program changes the struct of a variable, and a variable goes away.
        for (command, code) in ((["set", "main"], "(table::Table).rows"), (["update", "a"], "(table::Table).rows"), (["forget", "a", "count"], "count::Int"), (["forget", "a", "limit"], "limit::Int"), (["copy-instance", "a", "b"], "(box::Box{Int}).value"))
            answer = send(command...; input = command[1] == "set" ? "mutable struct Table\n    rows::Vector{Int}\n    name::String\nend\nconst count = 77" : "")
            println(report, join(command, " "), "\t", first(replace(last(answer), "\n" => " "), 260), "\n\t", code, "\t", first(replace(last(send("evaluate", "a", code)), "\n" => " "), 400))
        end
    end
    report === devnull || close(report)
    @test different == []
end

close_case_server()
