# A look at the repair of fault 117 on the branch `wrong-answers`, 4bf436e89, before its land: a request to an instance names a variable with a type, as `table::Table`. The program has constants and functions with the
# names of some variables. Stock Julia gives the results: the program is a module, and another module uses it, as the REPL does.
#
#   julia --project test/runtests.jl test/adversarial/TypedNameInRequest.jl

load_helpers("NewServerUse", "InstanceUse")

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
    with_new_server(mktempdir()) do send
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
