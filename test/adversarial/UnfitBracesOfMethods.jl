# A look at the repair of fault 101 on the branch `wrong-answers`, 7f8e8a523, before its land. A method names a type whose braces do not fit, such as `Row{T}` for a struct `Row` without type parameters, also inside of
# a tuple, a list or a union, and as each kind of argument. Only this method has an error, and each test that calls it waits for it. Then the struct changes so that the braces fit, and it changes back. After each edit,
# the errors and the blocked tests must be those of a new server with the same text.
#
# Fault 317: on 5834c67f3, a type in a union still gives a fault: `f(x::Union{Nothing,Row{T}}, y::S)::Int where {T,S}` with the call `f(Row(1), 1)` ends with "the index 1 is outside, the number of elements is 0".
# The repair is 33629ba26 on the same branch, and this file passes on 69474f7c0.
#
#   julia --project test/runtests.jl test/adversarial/UnfitBracesOfMethods.jl

load_helpers("NewServerUse", "InstanceUse", "CallComparison", "LanguageRun", "LanguageText")

# The first line of the text of a whole program.
const GROUP_LINE = "# group main.gl\n\n"

# The type, the definitions that do not fit it, and the definitions that do.
const UNFIT_TYPES = [
    ("Row{T}", "struct Row\n    item::Int\nend\nfunction make_value()\n    return Row(1)\nend\n", "struct Row{A}\n    item::A\nend\nfunction make_value()\n    return Row(1)\nend\n"),
    ("Row{Int}", "mutable struct Row\n    item::Int\nend\nfunction make_value()\n    return Row(1)\nend\n", "mutable struct Row{A}\n    item::A\nend\nfunction make_value()\n    return Row(1)\nend\n"),
    ("Bag{String}", "struct Bag{A<:Real}\n    item::A\nend\nfunction make_value()\n    return Bag(1)\nend\n", "struct Bag{A}\n    item::A\nend\nfunction make_value()\n    return Bag(\"a\")\nend\n"),
    ("Box{T,Int}", "struct Box{A}\n    item::A\nend\nfunction make_value()\n    return Box(1)\nend\n", "struct Box{A,B}\n    item::A\n    other::B\nend\nfunction make_value()\n    return Box(1, 2)\nend\n"),
    ("Kind{T}", "abstract type Kind end\nstruct Dot <: Kind\n    item::Int\nend\nfunction make_value()\n    return Dot(1)\nend\n", "abstract type Kind{A} end\nstruct Dot <: Kind{Int}\n    item::Int\nend\nfunction make_value()\n    return Dot(1)\nend\n"),
    ("Holder{Row{T}}", "struct Holder{A}\n    item::A\nend\nstruct Row\n    item::Int\nend\nfunction make_value()\n    return Holder(Row(1))\nend\n", "struct Holder{A}\n    item::A\nend\nstruct Row{A}\n    item::A\nend\nfunction make_value()\n    return Holder(Row(1))\nend\n")]

# A type with `X` in it, and a value with `V`.
const UNFIT_PLACES = ["X" => "V", "Tuple{X,Int}" => "(V, 2)", "Tuple{Int,Tuple{X}}" => "(2, (V,))", "@NamedTuple{a::X}" => "(a = V,)", "Vector{X}" => "[V]", "Union{Nothing,X}" => "V", "Vector{Tuple{X,Int}}" => "[(V, 2)]",
                      "Union{Nothing,Tuple{X,Int}}" => "(V, 2)", "Type{X}" => "typeof(V)", "Tuple{Vector{X},Int}" => "([V], 2)"]

# The definitions with `NAME`, the type `W`, the value `V` and `WHERE`, and the calls.
const UNFIT_METHODS = [
    ("function NAME(x::W)::Int WHERE\n    return 1\nend\n", ["NAME(V)", "NAME(hide(V))", "pass_NAME(V)", "apply(NAME, V)"], "function pass_NAME(x::S)::Int where {S}\n    return NAME(x)\nend\n"),
    ("function NAME(x::W) WHERE\n    return 1\nend\nfunction NAME(x::String)\n    return 2\nend\n", ["NAME(V)", "NAME(hide(V))", "NAME(\"a\") - 1"], ""),
    ("function NAME(y::Int, x::W)::Int WHERE\n    return y\nend\n", ["NAME(1, V)", "NAME(hide(1), V)"], ""),
    ("function NAME(y::Int; x::W)::Int WHERE\n    return y\nend\n", ["NAME(1; x = V)", "NAME(1; x = hide(V))"], ""),
    ("function NAME(y::Int, x::W...)::Int WHERE\n    return y\nend\n", ["NAME(1, V, V)", "NAME(1)"], ""),
    ("function NAME(x::W, y::Int = 1)::Int WHERE\n    return y\nend\n", ["NAME(V)", "NAME(V, 1)"], ""),
    ("function NAME(::W)::Int WHERE\n    return 1\nend\n", ["NAME(V)"], ""),
    ("struct Call_NAME\nend\nfunction (call::Call_NAME)(x::W)::Int WHERE\n    return 1\nend\n", ["Call_NAME()(V)", "apply(Call_NAME(), V)"], ""),
    ("struct Made_NAME\n    size::Int\nend\nfunction Made_NAME(x::W, y::Int) WHERE\n    return Made_NAME(y)\nend\n", ["Made_NAME(V, 1).size"], ""),
    ("struct Mark_NAME\nend\nfunction Base.:(+)(x::W, y::Mark_NAME)::Int WHERE\n    return 1\nend\n", ["V + Mark_NAME()", "hide(V) + Mark_NAME()"], ""),
    # The body has an error too, in the code for each type, with and without a written result type.
    ("function NAME(x::W, y) WHERE\n    return y.no_such_field\nend\n", ["NAME(V, 1)", "NAME(V, hide(1))", "pass_NAME(V)"], "function pass_NAME(x::S) where {S}\n    return NAME(x, 1)\nend\n"),
    ("function NAME(x::W, y::S)::Int where {T,S}\n    return missing_function(y)\nend\n", ["NAME(V, 1)", "pass_NAME(V)"], "function pass_NAME(x::S)::Int where {S}\n    return NAME(x, x)\nend\n")]

"The definitions of the methods with one unfit type, the tests with their calls, and the names whose definitions have the type."
function make_unfit_methods(type, unfit, fit, tell)
    texts, calls = String[], Pair{String,String}[]
    helpers = "function hide(value)::Any\n    return value\nend\nfunction apply(call, value)::Int\n    return call(value)\nend\n"
    for (place_index, (place, value)) in enumerate(UNFIT_PLACES), (method_index, (method, uses, helper)) in enumerate(UNFIT_METHODS)
        name = "method_$(place_index)_$method_index"
        faults = String[]
        fill(text) = replace(text, "WHERE" => contains(type, "T") ? "where {T}" : "", "NAME" => name, "W" => replace(place, "X" => type), "V" => replace(value, "V" => "make_value()"))
        # A method that the compiler can not check without a fault of its own stays out, and the report names it.
        for (state_name, definitions) in (("unfit", unfit), ("fits", fit)), use in uses
            fault = try find_errors(ask_about(definitions * helpers * fill(method) * fill(helper) * "function use_it()\n    return $(fill(use))\nend\n")); "" catch exception; first(sprint(showerror, exception), 200) end
            fault == "" || push!(faults, "$type\t$state_name\t$(replace(fill(method), '\n' => ';'))\t$(fill(use))\t$(replace(fault, '\n' => ' '))")
        end
        if !isempty(faults)
            foreach(fault -> tell("FAULT\t$fault"), faults)
            continue
        end
        push!(texts, fill(method), fill(helper))
        for (index, use) in enumerate(uses)
            push!(calls, "test_$(name)_$index" => fill(use))
        end
    end
    push!(texts, helpers)
    append!(texts, ["function $name()\n    return $call == 1\nend\n" for (name, call) in calls])
    return join(texts), Dict(calls)
end

"The errors, the blocked tests and the other tests of an answer, each sorted."
function read_state(answer)
    haskey(answer, "errors") || error("the server refused the text: $answer")
    tests = answer["tests"]
    return sort!([string(item["slot"], " line ", get(item, "line", 0), ": ", item["message"]) for item in answer["errors"]]), sort!([item["test"] => item["error_in"] for item in tests["blocked"]]),
           sort!([string(item["test"], ": ", item["outcome"], " ", get(item, "reason", get(item, "exception", ""))) for item in tests["problems"]]), string(get(tests, "error", ""), " passed ", tests["passed"], ", blocked ", answer["blocked_count"])
end

"Whether stock Julia runs each call and gives 1."
function run_in_julia(definitions, text, calls)
    program = Module(:Program)
    for part in Meta.parseall(definitions * text).args
        part isa LineNumberNode && continue
        try Core.eval(program, part) catch end
    end
    return Dict(name => (try Base.invokelatest(Core.eval(program, Symbol(name))) === true catch; false end) for name in keys(calls))
end

@testset "a method whose braces do not fit: only it has an error, and its callers wait" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    wrong = String[]
    tell(text) = (println(report, text); flush(report); push!(wrong, text))
    for (type, unfit, fit) in UNFIT_TYPES
        text, calls = make_unfit_methods(type, unfit, fit, tell)
        states = with_new_server(mktempdir()) do send
            set(input, options...) = read_state(ask_json(send, "set", "main", options..., "--all"; input))
            [set(GROUP_LINE * unfit * text, "--whole"), set(fit), set(unfit), set(fit)]
        end
        fresh = with_new_server(send -> read_state(ask_json(send, "set", "main", "--whole", "--all"; input = GROUP_LINE * fit * text)), mktempdir())
        println(report, "=== ", type, "  ", [(length(state[1]), length(state[2]), length(state[3]), state[4]) for state in [states; [fresh]]])
        for (name, first_state, second_state) in (("back to the unfit struct", states[1], states[3]), ("the struct that fits", fresh, states[2]), ("the struct that fits, for the second time", fresh, states[4]))
            for part in 1:4
                first_state[part] == second_state[part] && continue
                tell("$type\tSTATE $name, part $part\t$(first_state[part] isa Vector ? (setdiff(first_state[part], second_state[part]), setdiff(second_state[part], first_state[part])) : (first_state[part], second_state[part]))")
            end
        end
        # What each test does, for a comparison of two versions of Giulia.
        for (state_name, state) in (("unfit", states[1]), ("fits", fresh)), name in sort!(collect(keys(calls)))
            found = [filter(startswith("$name()"), state[1]); [string("waits for ", last(pair)) for pair in state[2] if first(pair) == "$name()"]; filter(startswith("$name()"), state[3])]
            println(report, "STATUS\t$type\t$state_name\t$(calls[name])\t$(isempty(found) ? "passed" : first(found))")
        end
        # In the unfit program, only the methods with the type have an error.
        in_julia = run_in_julia(fit, text, calls)
        for error in states[1][1]
            println(report, type, "\terror\t", error)
            startswith(error, "test_") || startswith(error, "pass_") || startswith(error, "apply") || continue
            name = chopsuffix(first(split(error, ' ')), "()")
            # This is no fault: the caller has an error of its own beside the one of the method.
            println(report, "$type\tERROR IN A CALLER, Julia runs it after the repair: $(get(in_julia, name, "?"))\t$(get(calls, name, ""))\t$error")
        end
        # The name that a blocked test gives must be the one of a method with an error.
        for (state_name, state) in (("unfit", states[1]), ("fits", fresh), ("unfit again", states[3]))
            slots = Set(first(split(error, " line ")) for error in state[1])
            for (test, error_in) in state[2]
                # A method with a default value has the name `default …` here, and its error has the name of the definition.
                error_in in slots || startswith(error_in, "default ") || tell("$type\tNO ERROR IN THE NAMED METHOD, $state_name\t$(calls[chopsuffix(test, "()")])\t$error_in")
            end
        end
        blocked = Set(chopsuffix(first(pair), "()") for pair in states[1][2])
        for name in sort!(collect(keys(calls)))
            name in blocked || contains(calls[name], "\"a\"") || println(report, type, "\tNOT BLOCKED\t", calls[name])
        end
        foreach(problem -> println(report, type, "\tproblem\t", problem), states[1][3])
        # In the program that fits, a call that Julia runs has no problem.
        failed = Dict{String,String}()
        foreach(error -> get!(failed, chopsuffix(first(split(error, ' ')), "()"), error), fresh[1])
        foreach(pair -> get!(failed, chopsuffix(first(pair), "()"), "waits for $(last(pair))"), fresh[2])
        foreach(problem -> get!(failed, chopsuffix(first(split(problem, ": ")), "()"), problem), fresh[3])
        for name in sort!(collect(keys(calls)))
            in_julia[name] == haskey(failed, name) && println(report, type, "\tFITS, Julia ", in_julia[name], "\t", calls[name], "\t", get(failed, name, "passed"))
        end
        foreach(error -> println(report, type, "\tfits, error\t", error), filter(error -> !startswith(error, "test_"), fresh[1]))
        flush(report)
    end
    report === devnull || close(report)
    @test wrong == []
end
