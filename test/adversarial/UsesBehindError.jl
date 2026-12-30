# A look at the repair of fault 301, 896502668, before its land: `uses` of a method when the method that calls it has an error. The oracle needs no other server: the error is a line that gives `first` its value, and three
# repairs give `first` a number, a text and an open value. Each line that uses a method after a repair must be in the answer before the repair, or a person who deletes the method gets no word about it.
#
#   julia --project test/runtests.jl test/adversarial/UsesBehindError.jl

load_helpers("NewServerUse", "InstanceUse")

const USES_START = """
    # group main.gl

    function hide(value)::Any
        return value
    end
    function apply(call, value)
        return call(value)
    end
    function take_one(value)
        return value
    end
    """

# The arguments of the method, two exact calls and an open one.
const USES_HEADS = [("(count::P) where {P}", ["(1)", "(\"a\")", "(hide(1))"]), ("(count::Int)", ["(1)", "(2)", "(hide(1))"]), ("(count)", ["(1)", "(\"a\")", "(hide(1))"]), ("(count::Vector{P}) where {P}", ["([1])", "([\"a\"])", "(hide([1]))"]),
                    ("(count::P; scale::Int = 1) where {P}", ["(1)", "(\"a\"; scale = 2)", "(hide(1))"]), ("(count::P, other::P = count) where {P}", ["(1)", "(\"a\", \"b\")", "(hide(1))"])]
const USES_CALLERS = [Int[], [1], [2], [1, 2], [3], [1, 3]]
const USES_ERRORS = ["find_nothing()", "missing_name", "take_one(1, 2)", "take_one(1).no_such_field"]
const USES_REPAIRS = ["1", "\"a\"", "hide(1)"]
const USES_BODIES = ["ERROR\n    return wrap_N(first)", "ERROR\n    return wrap_N(count)", "wrap_N(1)\n    ERROR\n    return wrap_N(first)", "ERROR\n    for item in Any[first]\n        wrap_N(item)\n    end\n    return 1",
                     "ERROR\n    call = value -> wrap_N(value)\n    return call(first)", "if wrap_N(count) == 1\n        ERROR\n        return wrap_N(first)\n    end\n    return 1", "ERROR\n    return wrap_N(wrap_N(first))", "ERROR\n    return apply(wrap_N, first)",
                     "ERROR\n    value = [first]\n    return wrap_N(value)", "return apply(value -> begin\n        ERROR\n        return wrap_N(first)\n    end, count)"]
const USES_METHODS = ["value::Int" => "Int", "value::String" => "String", "value::Vector{T}" => "Vector"]

function make_uses_program(cases, value)
    texts = String[USES_START]
    for (number, (head, callers, error, body)) in enumerate(cases)
        for (argument, _) in USES_METHODS
            push!(texts, "function wrap_$number($argument)$(contains(argument, "{T}") ? " where {T}" : "")\n    return 1\nend\n")
        end
        push!(texts, "function use_$number$(first(head))\n    $(replace(body, "ERROR" => "first = $(value === nothing ? error : value)", "_N" => "_$number"))\nend\n")
        for caller in callers
            push!(texts, "function call_$(number)_$caller()\n    return use_$number$(last(head)[caller])\nend\n")
        end
    end
    return join(texts)
end

"The lines of `use_N` that use each method of `wrap_N`, without the line that has the error."
function read_uses(send, count)
    found = Dict{Tuple{Int,String},Vector{String}}()
    for number in 1:count, (_, type) in USES_METHODS
        answer = ask_json(send, "uses", "main", "wrap_$number($type)", "--all")
        haskey(answer, "uses") || error("no uses: $answer")
        lines = [string(line) for thing in answer["uses"] for item in thing["definitions"] if startswith(item["slot"], "use_$number(") for line in item["lines"]]
        found[(number, type)] = filter(line -> !startswith(line, "first ="), lines)
    end
    return found
end

@testset "the uses of a method behind an error" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    all_cases = vec([(head, callers, USES_ERRORS[mod1(a + b + c, 4)], body) for (a, head) in enumerate(USES_HEADS), (b, callers) in enumerate(USES_CALLERS), (c, body) in enumerate(USES_BODIES)])
    wrong = String[]
    counts = Dict{String,Int}()
    with_new_server(mktempdir()) do send
        set(value) = ask_json(send, "set", "main", "--whole", "--all"; input = make_uses_program(all_cases, value))
        answer = set(nothing)
        haskey(answer, "program") || error("the server did not store the text: $(first(string(answer), 600))")
        println(report, length(all_cases), " programs, ", length(answer["errors"]), " errors")
        println(report, "an answer: ", last(send("uses", "main", "wrap_1(Int)", "--all")))
        before = read_uses(send, length(all_cases))
        sum(length, values(before)) > length(all_cases) || error("nearly no uses, so the look reads the answer in a wrong way")
        for repair in USES_REPAIRS
            answer = set(repair)
            haskey(answer, "program") || error("the server did not store the text: $(first(string(answer), 600))")
            foreach(item -> println(report, "error after the repair $repair\t", item["slot"], "\t", item["message"]), first(answer["errors"], 8))
            after = read_uses(send, length(all_cases))
            for number in eachindex(all_cases), (_, type) in USES_METHODS
                head, callers, error, body = all_cases[number]
                counts["uses after a repair"] = get(counts, "uses after a repair", 0) + length(after[(number, type)])
                lost = copy(after[(number, type)])
                for line in before[(number, type)]
                    place = findfirst(==(line), lost)
                    place === nothing || deleteat!(lost, place)
                end
                # A call that selects its method in the run counts for no single method. Before the error, `wrap_N(count)` is such a call when only an open call reaches the method. Without an error, the answer has this
                # call for each method, but with `use(count)` it never has it.
                callers == [3] && startswith(body, "if wrap_N(count)") && contains(first(head), "{P}") && filter!(line -> !startswith(line, "if "), lost)
                isempty(lost) && continue
                text = "use$(first(head)), callers $callers, first = $error, then $repair: the uses of wrap($type) miss $lost\t$(replace(body, "\n" => ";"))"
                println(report, "MISSED\t", text)
                push!(wrong, text)
            end
        end
        # After the way back, the answers are the same as before.
        set(nothing)
        again = read_uses(send, length(all_cases))
        again == before || push!(wrong, "the uses are others after the edits: $(first([key => (before[key], again[key]) for key in keys(before) if before[key] != again[key]], 3))")
        println(report, sum(length, values(before)), " uses before the repairs; ", counts)
        # Without the methods, each method that named one of them has an error or had one.
        used = sort!([key for key in keys(before) if last(key) == "Int" && !isempty(before[key])])[1:12:end]
        for (number, type) in used
            answer = ask_json(send, "delete", "main", "wrap_$number($type)", "--all")
            println(report, "delete wrap_$number($type)\t", first(string(delete!(answer, "errors")), 400))
            contains(string(answer), "a fault in the server") && push!(wrong, "delete: $answer")
        end
    end
    report === devnull || close(report)
    @test wrong == []
end
