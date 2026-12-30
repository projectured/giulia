# A look at the repair of fault 302, 1790c3d35, before its land: `explain --facts` of a method with a type parameter that a call selects in the run. Each method has a twin whose argument has the type `Any`, with the same
# body and the same callers. The run can come to each step of the twin, so where a fact of the twin is `no` or `unknown`, the worst fact of the codes of the method must not be a `yes`. The edits then take the open
# callers away and bring them back, and a new server must give the same answers.
#
#   julia --project test/runtests.jl test/adversarial/FactsOfSelectedMethods.jl

load_helpers("NewServerUse", "InstanceUse")

const SELECTED_START = """
    # group main.gl

    mutable struct Counter
        total::Int
    end
    function hide(value)::Any
        return value
    end
    function apply(call, value)
        return call(value)
    end
    """

# What the method for a number and the method for a text do.
const SELECTED_EFFECTS = ["return 1", "print(\"a\")\n    return 1", "error(\"no\")", "counter.total = 1\n    return 1", "items = Any[value]\n    return length(items)", "while counter.total > 0\n        counter.total = counter.total - 1\n    end\n    return 1"]
const SELECTED_BODIES = ["return wrap_N(value, counter)", "if value isa String\n        print(\"b\")\n    end\n    return wrap_N(value, counter)", "items = [value]\n    return length(items)", "return value", "call = part -> wrap_N(part, counter)\n    return call(value)", "return wrap_N(value, counter) == 1 || value isa Int"]
# The callers: an exact call, another one, an open one, one in a loop, a function as a value, and a method with a type parameter that an open call selects.
const SELECTED_CALLERS = ["exact" => "return NAME(1, counter)", "text" => "return NAME(\"a\", counter)", "open" => "return NAME(hide(1), counter)", "loop" => "for value in Any[1, \"a\"]\n        NAME(value, counter)\n    end\n    return 1", "function" => "return apply(value -> NAME(value, counter), hide(1))", "chain" => "return between_NAME(hide(1), counter)"]
const SELECTED_SETS = [["exact"], ["exact", "text"], ["open"], ["exact", "open"], ["text", "loop"], ["exact", "function"], ["chain"], ["exact", "chain"]]
is_open(callers) = any(in(("open", "loop", "function", "chain")), callers)

function make_selected_program(cases, sets)
    texts = String[SELECTED_START]
    for (number, (numbers, text, body)) in enumerate(cases)
        push!(texts, "function wrap_$number(value::Int, counter::Counter)::Int\n    $numbers\nend\nfunction wrap_$number(value::String, counter::Counter)::Int\n    $text\nend\n")
        for (name, head) in (("pass_$number", "(value::P, counter::Counter) where {P}"), ("twin_$number", "(value, counter::Counter)"))
            push!(texts, "function $name$head\n    $(replace(body, "_N" => "_$number"))\nend\n")
            for caller in sets[number]
                caller == "chain" && push!(texts, "function between_$name(value::Q, counter::Counter) where {Q}\n    return $name(value, counter)\nend\n")
                push!(texts, "function $(caller)_$name(counter::Counter)\n    $(replace(Dict(SELECTED_CALLERS)[caller], "NAME" => name))\nend\n")
            end
        end
    end
    return join(texts)
end

const FACT_RANKS = Dict("no" => 0, "unknown" => 1, "yes" => 2)
"The names of the codes of a method, and the worst value of each fact."
function read_facts(send, name)
    answer = ask_json(send, "explain", "main", name, "--facts")
    haskey(answer, "methods") || error("no facts of $name: $answer")
    worst = Dict{String,String}()
    for method in answer["methods"], (fact, item) in method["facts"]
        haskey(FACT_RANKS, item["value"]) || continue
        fact in ("call_depth", "made_bytes") && continue
        (!haskey(worst, fact) || FACT_RANKS[item["value"]] < FACT_RANKS[worst[fact]]) && (worst[fact] = item["value"])
    end
    return sort!([method["method"] for method in answer["methods"]]), worst
end

@testset "the facts of a method that a call selects in the run" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    # All 216 programs need more than the runner gives to a file, so `STEP=1` asks for them.
    cases = vec([(numbers, text, body) for numbers in SELECTED_EFFECTS, text in SELECTED_EFFECTS, body in SELECTED_BODIES])[1:parse(Int, get(ENV, "STEP", "5")):end]
    sets = [SELECTED_SETS[mod1(number + div(number - 1, 8), length(SELECTED_SETS))] for number in eachindex(cases)]
    closed = [filter(caller -> !is_open([caller]), callers) for callers in sets]
    wrong, looser = String[], Dict{String,Int}()
    set(send, callers) = (answer = ask_json(send, "set", "main", "--whole", "--all"; input = make_selected_program(cases, callers)); haskey(answer, "program") || error("not stored: $(first(string(answer), 600))"); answer)
    read_all(send) = [(read_facts(send, "pass_$number"), read_facts(send, "twin_$number")) for number in eachindex(cases)]
    fresh_open = with_new_server(send -> (set(send, sets); read_all(send)), mktempdir())
    fresh_closed = with_new_server(send -> (set(send, closed); read_all(send)), mktempdir())
    with_new_server(mktempdir()) do send
        answer = set(send, sets)
        println(report, length(cases), " programs, ", length(answer["errors"]), " errors ", first(string(answer["errors"]), 500))
        for (step, callers, fresh) in (("the start", sets, fresh_open), ("without the open callers", closed, fresh_closed), ("with the open callers again", sets, fresh_open))
            step == "the start" || set(send, callers)
            found = read_all(send)
            for number in eachindex(cases)
                found[number] == fresh[number] || push!(wrong, "$step, program $number, a new server gives others: $(found[number]) and $(fresh[number])")
            end
        end
    end
    for number in eachindex(cases)
        (codes, facts), (_, twin) = fresh_open[number]
        label = "callers $(join(sets[number], ", ")), number: $(repr(cases[number][1])), text: $(repr(cases[number][2])), body: $(repr(cases[number][3]))"
        has_general = any(endswith("where {*}"), codes)
        println(report, number, "\t", codes, "\t", join(sort!(["$fact $value$(get(twin, fact, "") == value ? "" : " (twin $(get(twin, fact, "-")))")" for (fact, value) in facts]), ", "), "\t", label)
        has_general == is_open(sets[number]) || push!(wrong, "$label: the codes are $codes")
        is_open(sets[number]) || continue
        for (fact, value) in twin
            FACT_RANKS[get(facts, fact, "yes")] <= max(FACT_RANKS[value], 0) && continue
            FACT_RANKS[value] == 2 || (value == "unknown" && get(facts, fact, "yes") == "no") || push!(wrong, "$label: $fact is $(get(facts, fact, "missing")), and that of the twin is $value")
        end
        foreach(fact -> get(twin, fact, "") == facts[fact] || (looser[fact] = get(looser, fact, 0) + 1), keys(facts))
    end
    println(report, "other than the twin: ", looser)
    foreach(text -> println(report, "WRONG\t", text), wrong)
    report === devnull || close(report)
    @test wrong == []
end
