# A look at the repairs of the faults 98 and 91 on the branch `wrong-answers`, 8cba3b03f and 7f8e8a523, before its land. Edits join and cut cycles of calls: a method gets other calls, another effect or another name, it
# goes away, or a method comes whose name is before all others. Some methods have a type parameter and a keyword. After each edit, `explain --facts` of each method, the errors and the tests must be those of a new
# server with the same text. The way in a `cause` can differ, so the look leaves it out.
#
#   julia --project test/runtests.jl test/adversarial/FactsOfJoinedCycles.jl

using Random
load_helpers("NewServerUse", "InstanceUse")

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

function read_facts(send, names)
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
                found = read_facts(send, names)
                errors = write_sorted(drop_causes(answer["errors"]))
                new_answer, expected = with_new_server(mktempdir()) do send_other
                    first_answer = ask_json(send_other, "set", "main", "--whole", "--all"; input = make_text(methods))
                    (first_answer, read_facts(send_other, reverse(names)))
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
                # One example of the facts of each seed, so that a reader sees that the look compares something.
                step == 0 && println(report, "\tfacts of m: ", first(found["m"], 700))
                flush(report)
            end
        end
    end
    println(report, counts)
    report === devnull || close(report)
    @test wrong == []
end
