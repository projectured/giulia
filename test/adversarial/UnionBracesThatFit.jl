# The other side of the repair of fault 317. A method names a type with braces inside of a union, such as `Union{Nothing,Bag{T}}`, and a call can give `T` no type. Stock Julia takes the method, so Giulia must take it
# too: neither the method nor its caller has an error, and the test of the call passes. The limits of the structs are numbers, types of the program, unions, lists, tuples, functions and types with braces of their own.
#
#   julia --project test/runtests.jl test/adversarial/UnionBracesThatFit.jl

using Random

load_helpers("NewServerUse", "InstanceUse", "CallComparison")

const FIT_DEFINITIONS = """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Box{A}
        item::A
    end
    struct Bag{A<:Real}
        item::A
    end
    struct Cup{A<:Item}
        item::A
    end
    struct Mix{A<:Union{Int,String}}
        item::A
    end
    struct Rows{A<:AbstractVector}
        items::A
    end
    struct Couple{A,B<:Vector{A}}
        first::A
        others::B
    end
    abstract type Kind{A<:Real} end
    struct Dot{A<:Real} <: Kind{A}
        item::A
    end
    struct Deep{A<:Bag}
        item::A
    end
    struct Act{F<:Function}
        call::F
    end
    struct Steps{A<:Tuple}
        parts::A
    end
    function double(x::Int)::Int
        return x + x
    end
    function hide(value)::Any
        return value
    end
    """

# A type with the type parameter `T`, a value of it, and the forms of `T` behind the `where`. Julia takes each form, also one that is larger than the limit of the struct.
const FIT_TYPES = [
    ("Bag{T}", "Bag(1)", ["T", "T<:Real", "T<:Integer", "T<:Union{Int,Float64}"]),
    ("Cup{T}", "Cup(Label(1))", ["T", "T<:Item", "T<:Label"]),
    ("Mix{T}", "Mix(1)", ["T", "T<:Union{Int,String}", "T<:Int"]),
    ("Rows{T}", "Rows([1])", ["T", "T<:AbstractVector", "T<:Vector"]), ("Rows{Vector{T}}", "Rows([1])", ["T", "T<:Real"]),
    ("Couple{T,Vector{T}}", "Couple(1, [2])", ["T", "T<:Real"]),
    ("Kind{T}", "Dot(1)", ["T", "T<:Real"]), ("Dot{T}", "Dot(1)", ["T", "T<:Integer"]),
    ("Deep{T}", "Deep(Bag(1))", ["T", "T<:Bag", "T<:Bag{Int}"]), ("Deep{Bag{T}}", "Deep(Bag(1))", ["T", "T<:Real"]),
    ("Act{T}", "Act(double)", ["T", "T<:Function"]),
    ("Steps{T}", "Steps((1, 2))", ["T", "T<:Tuple"]), ("Steps{Tuple{T,Int}}", "Steps((1, 2))", ["T", "T<:Real"]),
    ("Box{Bag{T}}", "Box(Bag(1))", ["T", "T<:Real"]), ("Bag{<:T}", "Bag(1)", ["T", "T<:Real"])]

# A place with the type `X`, a value with `V`, and a value that gives `T` no type.
const FIT_PLACES = [
    ("Union{Nothing,X}", "V", "nothing"), ("Union{X,String}", "V", "\"a\""), ("Union{Nothing,Int,X}", "V", "3"), ("Union{Nothing,Vector{X}}", "[V]", "nothing"),
    ("Union{Nothing,Tuple{X,Int}}", "(V, 2)", "nothing"), ("Union{Nothing,Tuple{Vararg{X}}}", "(V, V)", "nothing"), ("Union{Nothing,Tuple{Int,Tuple{X}}}", "(2, (V,))", "nothing"),
    ("Union{Nothing,@NamedTuple{a::X}}", "(a = V,)", "nothing"), ("Union{Nothing,X,Vector{X}}", "[V]", "nothing"), ("Union{Nothing,Type{X}}", "typeof(V)", "nothing"),
    ("Union{Nothing,Box{X}}", "Box(V)", "nothing"), ("Tuple{Union{Nothing,X},Int}", "(V, 2)", "(nothing, 2)"), ("Union{Nothing,Vector{Tuple{X,Int}}}", "[(V, 2)]", "nothing"),
    ("Union{Nothing,Tuple{Union{Nothing,X},Int}}", "(V, 2)", "(nothing, 2)")]

# The definitions with `NAME`, the type `W`, the empty value `E` and the type parameter `P`, and the calls. Each call gives 1.
const FIT_METHODS = [
    ("function NAME(x::W, y::S)::S where {P,S}\n    return y\nend\n", ["NAME(E, 1)", "NAME(V, 1)", "NAME(hide(E), 1)", "NAME(E, hide(1))", "NAME(hide(V), hide(1))"]),
    ("function NAME(x::W, y::S) where {S,P}\n    return y\nend\n", ["NAME(E, 1)", "NAME(V, 1)", "NAME(E, hide(1))"]),
    ("function NAME(x::W)::Int where {P}\n    return 1\nend\n", ["NAME(E)", "NAME(V)", "NAME(hide(E))"]),
    ("function NAME(y::S, x::W = E)::S where {P,S}\n    return y\nend\n", ["NAME(1)", "NAME(1, E)", "NAME(1, V)", "NAME(hide(1))"]),
    ("function NAME(y::S; x::W = E)::S where {P,S}\n    return y\nend\n", ["NAME(1)", "NAME(1; x = E)", "NAME(1; x = V)", "NAME(hide(1))"]),
    ("function NAME(y::S, x::W...)::S where {P,S}\n    return y\nend\n", ["NAME(1)", "NAME(1, E)", "NAME(1, E, E)", "NAME(1, V)"]),
    ("struct Made_NAME{S}\n    other::S\nend\nfunction Made_NAME(x::W, y::S) where {P,S}\n    return Made_NAME{S}(y)\nend\n", ["Made_NAME(E, 1).other", "Made_NAME(V, 1).other"]),
    ("struct Call_NAME\n    size::Int\nend\nfunction (call::Call_NAME)(x::W, y::S) where {P,S}\n    return y\nend\n", ["Call_NAME(1)(E, 1)", "Call_NAME(1)(V, 1)", "hide(Call_NAME(1))(E, 1)"]),
    ("struct Mark_NAME\n    size::Int\nend\nfunction Base.:(+)(x::W, y::Mark_NAME)::Int where {P}\n    return y.size\nend\n", ["E + Mark_NAME(1)", "V + Mark_NAME(1)"]),
    ("function inner_NAME(x::W, y::S)::S where {P,S}\n    return y\nend\nfunction NAME(x::W, y::S) where {P,S}\n    return inner_NAME(x, y)\nend\n", ["NAME(E, 1)", "NAME(V, 1)", "NAME(hide(E), 1)"]),
    ("function NAME(x::W, y::Vector{S})::Int where {P,S<:Real}\n    return length(y)\nend\n", ["NAME(E, [1])", "NAME(V, [2.5])", "NAME(hide(E), [1])"])]

"What stock Julia says about each call: whether it gives 1. `nothing` stands for a method that it refuses."
function run_fit_in_julia(text, call)
    program = Module(:Program)
    try
        for part in Meta.parseall(FIT_DEFINITIONS * text).args
            part isa LineNumberNode || Core.eval(program, part)
        end
    catch
        return nothing
    end
    return try Base.invokelatest(Core.eval(program, Meta.parse("() -> $call"))) === 1 catch; false end
end

"The message of the reader about a method, or an empty text. Such a form is not in the language yet, so it says nothing about the check."
function find_reader_error(text)
    try
        return join(Giulia.Compiler.read_definitions(text, Giulia.Compiler.make_program().names).error_messages, "; ")
    catch exception
        exception isa ErrorException || rethrow()
        return exception.msg
    end
end

"Whether a message says that the language does not have the form yet, or that a method waits for such a form."
is_limit(message, limited_slots) = contains(message, r"\byet\b") || any(slot -> startswith(message, "waits for $slot") || startswith(message, "error: the keyword x of $slot "), limited_slots)

@testset "a union with braces that fit is no error, also when a call gives a type parameter no type" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    generator = Xoshiro(317)
    wrong, right_count, method_count, limit_count = String[], 0, 0, 0
    # Each type stands at each place one time or more, with methods in turn.
    cases = shuffle!(generator, vec([(type, place) for type in FIT_TYPES, place in FIT_PLACES]))
    for (part_number, part) in enumerate(Iterators.partition(cases, 80))
        texts, calls = [FIT_DEFINITIONS], Dict{String,Tuple{String,String}}()
        for (index, ((type, value, parameters), (place, filled, empty))) in enumerate(part)
            method, uses = FIT_METHODS[mod1(index + part_number, length(FIT_METHODS))]
            name = "take_$(part_number)_$index"
            fill(text) = replace(text, "NAME" => name, "W" => replace(place, "X" => type), "P" => rand(generator, parameters), r"\bV\b" => replace(filled, "V" => value), r"\bE\b" => empty)
            text = fill(method)
            answers = [(fill(use), run_fit_in_julia(text, fill(use))) for use in uses]
            # Julia refuses some methods, such as one whose default value does not fit.
            any(answer -> last(answer) === nothing, answers) && (println(report, "JULIA REFUSES\t", replace(text, "\n" => ";")); continue)
            refusal = find_reader_error(text)
            refusal == "" || (println(report, "THE READER REFUSES\t$refusal\t", replace(text, "\n" => ";")); continue)
            method_count += 1
            push!(texts, text)
            for (number, (call, gives_one)) in enumerate(answers)
                gives_one || (println(report, "JULIA FAILS\t", call, "\t", replace(text, "\n" => ";")); continue)
                test = "test_$(part_number)_$(index)_$number"
                calls[test] = (call, text)
                push!(texts, "function $test()\n    return $call == 1\nend\n")
            end
        end
        answer = with_new_server(send -> ask_json(send, "set", "main", "--whole", "--all"; input = "# group main.gl\n\n" * join(texts)), mktempdir())
        haskey(answer, "tests") || error("the server refused the text: $(first(string(answer), 1000))")
        tests = answer["tests"]
        problems = Dict{String,String}()
        limited_slots = [item["slot"] for item in answer["errors"] if is_limit(item["message"], [])]
        for item in answer["errors"]
            name = String(first(split(item["slot"], '(')))
            haskey(calls, name) && (get!(problems, name, "error: $(item["message"])"); continue)
            is_limit(item["message"], limited_slots) ? println(report, "LIMIT\tMETHOD\t$(item["slot"])\t$(item["message"])") : push!(wrong, "METHOD\t$(item["slot"])\t$(item["message"])")
        end
        foreach(item -> get!(problems, chopsuffix(item["test"], "()"), "waits for $(item["error_in"])"), tests["blocked"])
        foreach(item -> get!(problems, chopsuffix(item["test"], "()"), "$(item["outcome"]): $(get(item, "reason", get(item, "exception", "")))"), tests["problems"])
        for name in sort!(collect(keys(problems)))
            line = "TEST\t$(problems[name])\t$(first(calls[name]))\t$(replace(last(calls[name]), "\n" => ";"))"
            is_limit(problems[name], limited_slots) || (push!(wrong, line); continue)
            limit_count += 1
            println(report, "LIMIT\t", line)
        end
        right_count += length(calls) - length(problems)
        println(report, "=== part $part_number: ", length(calls), " tests, ", length(problems), " with a problem, passed ", tests["passed"], " ", get(tests, "error", ""))
        flush(report)
    end
    foreach(line -> println(report, line), wrong)
    println(report, "methods $method_count, right tests $right_count, tests with a limit $limit_count, wrong $(length(wrong))")
    report === devnull || close(report)
    @test wrong == []
    @test method_count > 150 && right_count > 400
end
