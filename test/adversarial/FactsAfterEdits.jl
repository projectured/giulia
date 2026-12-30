# What `explain --facts` and `uses` say of a method after each edit.
#
# Each part starts servers of its own, because the facts after edits must be those of a new server.

using Random

load_helpers("InstanceUse", "NewServerUse")

# FactsOfJoinedCycles
#
# Edits join and cut cycles of calls: a method gets other calls, another effect or another name, it goes away, or a method comes whose name is before all others.
# Some methods have a type parameter and a keyword. After each edit, `explain --facts` of each method, the errors and the tests are those of a new server with the
# same text (faults 91 and 98). The way in a `cause` can differ, so the comparison leaves it out.

const CYCLE_NAMES = ["a", "b", "ca", "d", "h", "m", "n", "z"]
const CYCLE_EFFECTS = ["", "", "", "push!(values, 1)", "values[1] = 2", "print(\"a\")", "count == 0 && error(\"no\")", "total = Any[count]", "while count < 5\n  count = count + 1\n end", "box = Any[values]\n push!(box, 1)", "text = string(count)"]

# What a method is: its calls, its effect, the form of its arguments, and whether it has a measure.
mutable struct CycleMethod
    calls::Vector{String}
    effect::String
    form::Int
    end_text::String
end

function make_method_text(name, method, methods)
    call(other) = (haskey(methods, other) ? methods[other].form : 1) == 3 ? "$other(values, count - 1; scale = 2)" : "$other(values, count - 1)"
    result = isempty(method.calls) ? "count" : join(call.(method.calls), " + ")
    arguments, parameters = method.form == 1 ? ("values::Vector{Int}, count::Int", "") : method.form == 2 ? ("values::Vector{T}, count::Int", " where {T}") : ("values::Vector{T}, count::Int; scale::Int = 1", " where {T}")
    effect = method.effect == "" ? "" : " $(method.effect)\n"
    return "function $name($arguments)::Int$parameters\n$(method.end_text) if count <= 0\n $effect  return 0\n end\n return $result\nend\n"
end

const CYCLE_START = "# group main.gl\n\nfunction test_cycle()\n    return m([1, 2], 3) >= 0\nend\n"
make_text(methods) = CYCLE_START * join(make_method_text(name, methods[name], methods) for name in sort!(collect(keys(methods))))

"An answer without the causes, whose steps can stand in another order."
drop_causes(value) = value isa AbstractDict ? Dict(key => drop_causes(part) for (key, part) in value if !(key in ("cause", "line", "program"))) : value isa Vector ? sort!([drop_causes(part) for part in value]; by = string) : value
"The text of an answer, with the keys of each object in the order of their names."
write_sorted(value) = value isa AbstractDict ? "{" * join([string(key, ": ", write_sorted(value[key])) for key in sort!(collect(keys(value)))], ", ") * "}" : value isa Vector ? "[" * join(write_sorted.(value), ", ") * "]" : string(value)

function read_named_facts(send, names)
    facts = Dict(name => write_sorted(drop_causes(ask_json(send, "explain", "main", name, "--facts"))) for name in names)
    tests = ask_json(send, "test", "main", "--all")
    facts["the tests"] = write_sorted(Dict(key => drop_causes(tests[key]) for key in ("passed", "problems", "blocked", "error") if haskey(tests, key)))
    return facts
end

function change_methods!(methods, random)
    names = sort!(collect(keys(methods)))
    name = rand(random, names)
    kind = rand(random, 1:10)
    all_names = [CYCLE_NAMES; "aa"]
    if kind <= 5
        methods[name].calls = rand(random, names, rand(random, 0:2))
    elseif kind == 6
        methods[name].effect = rand(random, CYCLE_EFFECTS)
    elseif kind == 7
        methods[name].form = rand(random, 1:3)
    elseif kind == 8 && name != "m"
        delete!(methods, name)
        return "delete $name"
    elseif kind == 9
        methods[name].end_text = methods[name].end_text == "" ? " declares(ends, measure = count)\n" : ""
    else
        free = setdiff(all_names, names)
        isempty(free) && return "nothing"
        new_name = rand(random, free)
        methods[new_name] = CycleMethod(rand(random, names, 1), rand(random, CYCLE_EFFECTS), 1, "")
        methods[name].calls = [methods[name].calls; new_name]
        return "a new method $new_name, and $name calls it"
    end
    return "$name: calls $(join(methods[name].calls, " ")), effect $(repr(methods[name].effect)), form $(methods[name].form), measure $(methods[name].end_text != "")"
end

"The effects that a server takes in a method of each form, without an error."
function find_taken_effects(report)
    return with_new_server(mktempdir()) do send
        map(1:3) do form
            filter(CYCLE_EFFECTS) do effect
                method = CycleMethod(["m"], effect, form, "")
                answer = ask_json(send, "set", "main", "--whole", "--all"; input = make_text(Dict("m" => method)))
                is_taken = haskey(answer, "program") && isempty(answer["errors"])
                is_taken || println(report, "not taken in form $form: ", repr(effect), "\t", first(string(get(answer, "errors", answer)), 300))
                return is_taken
            end
        end
    end
end

"Give a method another effect when its form does not take the one that it has."
function fit_effect!(method, taken)
    method.effect in taken[method.form] || (method.effect = "")
    return method
end

@testset "the facts of cycles that edits join and cut" begin
    report = haskey(ENV, "LOOK") ? open(ENV["LOOK"], "w") : devnull
    taken = find_taken_effects(report)
    wrong = String[]
    counts = Dict{String,Int}()
    for seed in range(parse(Int, get(ENV, "FIRST_SEED", "1")); length = parse(Int, get(ENV, "SEEDS", "3")))
        random = Xoshiro(seed)
        methods = Dict(name => CycleMethod(rand(random, CYCLE_NAMES, rand(random, 1:2)), rand(random, CYCLE_EFFECTS), rand(random, (1, 1, 1, 2, 3)), "") for name in CYCLE_NAMES)
        foreach(method -> fit_effect!(method, taken), values(methods))
        with_new_server(mktempdir()) do send
            answer = ask_json(send, "set", "main", "--whole", "--all"; input = make_text(methods))
            for step in 0:parse(Int, get(ENV, "STEPS", "14"))
                edit = "the start"
                if step > 0
                    edit = change_methods!(methods, random)
                    foreach(method -> fit_effect!(method, taken), values(methods))
                    # Each second edit gives only the changed text, and the others give the whole program.
                    answer = ask_json(send, "set", "main", "--whole", "--all"; input = make_text(methods))
                end
                names = sort!(collect(keys(methods)))
                haskey(answer, "program") || error("the server did not store the text: $answer\n$(make_text(methods))")
                found = read_named_facts(send, names)
                errors = write_sorted(drop_causes(answer["errors"]))
                new_answer, expected = with_new_server(mktempdir()) do send_other
                    first_answer = ask_json(send_other, "set", "main", "--whole", "--all"; input = make_text(methods))
                    (first_answer, read_named_facts(send_other, reverse(names)))
                end
                new_errors = write_sorted(drop_causes(new_answer["errors"]))
                println(report, "seed $seed step $step\t$edit\t$(length(answer["errors"])) errors\t", replace(found["the tests"], '\n' => ' '))
                for name in [names; "the tests"]
                    counts[name == "the tests" ? name : "facts"] = get(counts, name == "the tests" ? name : "facts", 0) + 1
                    contains(found[name], "\"error\"") && println(report, "\t", name, ": ", found[name])
                    # Each method of the program has facts.
                    name == "the tests" || contains(found[name], "reads_only") || push!(wrong, "seed $seed step $step: no facts of $name: $(found[name])")
                    found[name] == expected[name] && continue
                    text = "seed $seed step $step, $edit, $name\n  after the edits: $(found[name])\n  a new server:    $(expected[name])"
                    println(report, "DIFFERENT ", text, "\n", make_text(methods))
                    push!(wrong, text)
                end
                errors == new_errors || (println(report, "DIFFERENT ERRORS seed $seed step $step, $edit\n  $errors\n  $new_errors\n", make_text(methods)); push!(wrong, "errors: seed $seed step $step"))
                # One example of the facts of each seed, so that a reader sees that the test compares something.
                step == 0 && println(report, "\tfacts of m: ", first(found["m"], 700))
                flush(report)
            end
        end
    end
    println(report, counts)
    report === devnull || close(report)
    @test wrong == []
end

# FactsOfSelectedMethods
#
# `explain --facts` of a method with a type parameter that a call selects in the run (fault 302). Each method has a twin whose argument has the type `Any`, with the
# same body and the same callers. The run can come to each step of the twin, so where a fact of the twin is `no` or `unknown`, the worst fact of the codes of the
# method must not be a `yes`. The edits then take the open callers away and bring them back, and a new server gives the same answers.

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

# UsesBehindError
#
# `uses` of a method when the method that calls it has an error (fault 301). The error is a line that gives `first` its value, and three repairs give `first` a
# number, a text and an open value. Each line that uses a method after a repair is in the answer before the repair, or a person who deletes the method gets no word
# about it.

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
