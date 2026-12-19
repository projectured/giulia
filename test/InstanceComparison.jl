# The proof of the instances. A round sends random requests to an instance of the server in the language, and runs each one in stock Julia as the REPL
# does. After each request, three rules hold: the variables of the instance and the program of `main` are both those from before the request, or both
# those from after it; the outcome and the value are those of Julia; and an edit by code gives the program and the test results of `set` with the same
# texts.

using Random: randperm
using REPL: softscope

load_helpers("InstanceUse", "LanguageRun", "LanguageText", "NewServerUse", "RandomLanguageProgram")

"What stock Julia does in the place of a crash of the run process."
struct CrashException <: Exception end

const INSTANCE_EXTRAS = """
    function spin(count::Int)::Int
        total = 0
        for index in 1:count
            total = rem(total * 31 + index, 1000003)
        end
        return total
    end
    """

const CRASH_FUNCTION = """
    const LIBC = "libc.so.6"

    function crash()::Int32
        return ccall((:raise, LIBC), Int32, (Int32,), Int32(6))
    end
    """

# The tools that the requests call, in stock Julia. `set_text!` keeps its text, and answers as the copy of the holder does.
const MODEL_TOOLS = """
    struct BranchProgram
        branch::String
    end

    const EDIT_TEXTS = String[]
    const EDIT_ANSWER = Ref("")

    function set_text!(program::BranchProgram, text::String)
        push!(EDIT_TEXTS, text)
        return EDIT_ANSWER[]
    end
    """

const INSTANCE_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)

"""
The program of an instance in stock Julia. A request runs in a new module that has the names of the program and the variables of the instance, so the
module has no other variable.
"""
mutable struct InstanceModel
    program::Module
    names::Vector{Symbol}                    # the names of the program, which each module of a request has
    state::Dict{Symbol,Any}                  # the variables of the instance
    pending::Vector{String}                  # the texts that `main` has and the instance does not run yet
    applied::Vector{String}                  # the texts that the instance runs, in their order
    value_kinds::Dict{Tuple{Symbol,Int},Set{Bool}}   # for a name and a number of arguments, whether its methods give a value
end

function make_instance_model(text, applied, value_kinds)
    program = define_in_julia(text * MODEL_TOOLS; known = INSTANCE_TEXT_MODULE, is_interpreted = true)
    Core.eval(program, :(crash() = throw($(CrashException()))))
    foreach(applied -> Core.eval(program, Meta.parse(applied)), applied)
    names = Base.invokelatest(list_global_names, program, Symbol[])
    model = InstanceModel(program, names, Dict{Symbol,Any}(), String[], copy(applied), value_kinds)
    model.state[:program] = Core.eval(program, :(BranchProgram("main")))
    return model
end

"The names of the globals of a module, without those of `known`. The caller reads them in the newest world, which has the names that it made."
list_global_names(place::Module, known) =
    [name for name in Base.names(place; all = true) if isdefined(place, name) && !startswith(string(name), '#') && !(name in known) &&
     !(name in (:eval, :include, nameof(place)))]

"Give the instance of the model the texts that `main` has now."
function take_pending_texts!(model)
    for text in model.pending
        Core.eval(model.program, Meta.parse(text))
        push!(model.applied, text)
    end
    empty!(model.pending)
end

"""
The number of bytes of the character of UTF-8 at a place of a text, or 0 when no character starts there, by the rule of the JSON of the server, which
has one form for each character and no half of a pair of UTF-16.
"""
function find_character_size(bytes, place)
    byte = bytes[place]
    byte < 0x80 && return 1
    size = 0xc2 <= byte < 0xe0 ? 2 : 0xe0 <= byte < 0xf0 ? 3 : 0xf0 <= byte < 0xf5 ? 4 : 0
    size == 0 && return 0
    get_next(index) = place + index <= length(bytes) ? bytes[place+index] : 0x00
    second = get_next(1)
    (byte == 0xe0 && second < 0xa0 || byte == 0xed && second >= 0xa0 || byte == 0xf0 && second < 0x90 || byte == 0xf4 && second >= 0x90) && return 0
    all(index -> 0x80 <= get_next(index) < 0xc0, 1:size-1) || return 0
    return size
end

"A text as the answer of the server has it: JSON holds only UTF-8, so each byte that starts no character becomes U+FFFD."
function replace_invalid_bytes(text::String)
    bytes, result, place = codeunits(text), IOBuffer(), 1
    while place <= length(bytes)
        size = find_character_size(bytes, place)
        size == 0 ? print(result, '\ufffd') : write(result, bytes[place:place+size-1])
        place += max(size, 1)
    end
    return String(take!(result))
end

"The text of a value as the run process prints it."
show_value(model, value) = Base.invokelatest(sprint, show, value; context = (:limit => true, :module => model.program))

show_state(model, state) = Dict(string(name) => show_value(model, value) for (name, value) in state)

"""
Run a request in the model as the REPL does. Return the outcome as the server names it, the text of the value or of the reason, the variables after the
request, and the texts of its edits. A request that fails has the variables from before it.
"""
function run_in_model(model, text, edit_answer)
    request = Module(:Request)
    for name in model.names
        Core.eval(request, Expr(:const, Expr(:(=), name, QuoteNode(Base.invokelatest(getglobal, model.program, name)))))
    end
    before = deepcopy(model.state)
    working = deepcopy(model.state)
    for (name, value) in working
        Core.eval(request, Expr(:(=), name, QuoteNode(value)))
    end
    texts = Base.invokelatest(getglobal, model.program, :EDIT_TEXTS)
    empty!(texts)
    Base.invokelatest(getglobal, model.program, :EDIT_ANSWER)[] = edit_answer
    value, last_statement = nothing, nothing
    try
        for expression in softscope(Meta.parseall(text)).args
            expression isa LineNumberNode && continue
            last_statement = expression isa Expr && expression.head == :block ? expression.args[end] : expression
            value = Core.eval(request, expression)
        end
    catch exception
        exception isa CrashException && return (outcome = "crashed", text = "", state = before, edits = String[], is_no_value = false)
        exception isa ErrorException && return (outcome = "stopped", text = replace_invalid_bytes(exception.msg), state = before, edits = String[], is_no_value = false)
        exception isa Union{BoundsError,DivideError,InexactError,ArgumentError,OverflowError} && return (outcome = "stopped", text = "", state = before, edits = String[], is_no_value = false)
        rethrow()
    end
    after = Dict{Symbol,Any}(name => Base.invokelatest(getglobal, request, name) for name in Base.invokelatest(list_global_names, request, model.names))
    # A loop and an `if` give the request no value in the language. `push!` and a function without `return` give none either, and in Julia they give the
    # array or the value of the last statement. The checker refuses each use of such a value, so only the value of a request shows it. The comparison
    # counts it as `nothing_values`. When the name and the number of arguments do not tell whether the method gives a value, the value is not checked.
    is_call = last_statement isa Expr && last_statement.head == :call
    kinds = is_call ? get(model.value_kinds, (last_statement.args[1], length(last_statement.args) - 1), Set([true])) : Set([true])
    is_no_value = kinds == Set([false])
    has_value = value !== nothing && !is_no_value && !(last_statement isa Expr && last_statement.head in (:if, :for, :while))
    return (outcome = "passed", text = length(kinds) == 2 ? :unchecked : has_value ? show_value(model, value) : nothing, state = after, edits = copy(texts),
            is_no_value = is_no_value && value !== nothing)
end

"The program of `main` as a text, without the line with its number."
read_main_text(send, branch = "main") = (text = last(send("show", branch)); text[something(findfirst('\n', text), 0)+1:end])

read_program_number(send, branch = "main") = parse(Int, match(r"^# program (\d+)", last(send("show", branch)))[1])

"Send a signal to a process. It can have ended already."
send_signal(process_id, signal) = ccall(:kill, Cint, (Cint, Cint), process_id, signal)

"Whether a process runs: it exists, and it did not end without its parent knowing it yet."
function is_process_alive(process_id)
    status = try read("/proc/$process_id/stat", String) catch; return false end
    return !(split(status[findlast(')', status)+2:end])[1] in ("Z", "X"))
end

"""
The variables of an instance, each with the text of its value, or `nothing` when the instance is gone. An instance that ends, or whose backup takes its
place, can be busy for a moment, so the reads wait for it.
"""
function read_instance_variables(send, name)
    for _ in 1:200
        listed = ask_json(send, "instances")
        index = findfirst(instance -> instance["name"] == name, listed["instances"])
        index === nothing && return nothing
        instance = listed["instances"][index]
        if get(instance, "busy", false) || !haskey(instance, "variables")
            sleep(0.02)
            continue
        end
        values = Dict{String,String}()
        for variable in instance["variables"]
            answer = ask_json(send, "evaluate", name, variable["name"])
            haskey(answer, "value") || break
            values[variable["name"]] = answer["value"]
        end
        length(values) == length(instance["variables"]) && return values, instance
        sleep(0.02)
    end
    error("the instance $name stays busy")
end

"""
Send a request, and send `SIGKILL` after `delay` seconds to a process of it: the instance, its backup, or a process that the server started for the
request. Each of these three kinds that has a process has the same chance. Return the answer, and the process that got the signal and its parent, or
two zeros.

A backup that took the place of the instance has no parent in the server any more, because its parent ended. So the instance and its backup come
from the process of the instance, and not from the tree of the server.
"""
function send_with_kill(random, send, server, instance_process, delay, arguments...; input = "")
    known = Set(process.id for process in list_process_tree(getpid(server)))
    task = @async send(arguments...; input)
    sleep(delay)
    kinds = [Tuple{Int,Int}[], Tuple{Int,Int}[], Tuple{Int,Int}[]]
    if !istaskdone(task)
        is_process_alive(instance_process) && push!(kinds[1], (instance_process, 0))
        for process in list_process_tree(instance_process)
            push!(kinds[2], (process.id, process.parent))
        end
        for process in list_process_tree(getpid(server))
            process.id in known || process.id == instance_process || process.parent == instance_process || push!(kinds[3], (process.id, process.parent))
        end
    end
    filter!(!isempty, kinds)
    victim, parent = isempty(kinds) ? (0, 0) : rand(random, rand(random, kinds))
    victim == 0 || send_signal(victim, 9)
    return fetch(task), victim, parent
end

"""
A field of the answer of an edit, without the numbers of the work: the second of two equal edits finds the machine code and the results of the tests
of the first one.
"""
function get_edit_result(answer, field)
    value = get(answer, field, nothing)
    value isa AbstractDict || return value
    return filter(((key, _),) -> !(key in ("ran_count", "compiled_count")), value)
end

"An answer of the server as JSON, or an object with the text when the answer is no object, as after a kill."
function read_answer_or_text((code, text))
    try
        return read_json_answer((code, text))
    catch
        return Dict{String,Any}("code" => code, "text" => text)
    end
end

"""
Top-level statements of the generator over the variables of the instance, without `return`. The server refuses a request without code, so they are not
empty. With `must_continue`, a path reaches their end, because the compiler refuses code that can never run.
"""
function make_request_statements(generator, variables; must_continue = false)
    for _ in 1:50
        generator.call_count = 3
        text, continues = make_statements(generator, copy(variables), "", 1, false, false)
        isempty(text) || occursin(r"\breturn\b", text) || must_continue && !continues || return replace(text, r"^    "m => "")
    end
    return "0\n"
end

"The texts of new bodies of some functions of the program."
function make_new_texts(generator, count)
    indexes = unique([rand(generator.random, eachindex(generator.functions)) for _ in 1:count])
    return [make_new_text(generator, index) for index in indexes]
end

"""
Do `count` random requests in an instance, and check the three rules after each one. Return the counts, with `different` 1 when a rule did not
hold.
"""
function compare_instances(random, count)
    program_text, _, generator = make_language_program(random)
    tests = join("function test_$index()::Bool\n    return rem(ncodeunits(run_$index(\"héllo\")), 2) == 0\nend\n" for index in 1:3)
    julia_text = program_text * INSTANCE_EXTRAS * tests
    counts = Dict(name => 0 for name in ("requests", "passed", "stopped", "crashed", "edits", "agent_edits", "updates", "kills", "killed_instances",
                                          "killed_backups", "killed_others", "gone", "forgotten", "nothing_values", "unchecked_values", "scope_differences", "different"))
    mktempdir() do folder
        server = start_new_server(folder; seed = rand(random, 1:2^30))
        try
            send(arguments...; input = "") = send_command(folder, arguments...; input)
            answer = ask_json(send, "set", "main"; input = "# group main.gl\n" * TEXT_FUNCTIONS * julia_text * CRASH_FUNCTION)
            answer["code"] == 0 || error("the program is refused: $answer\n$julia_text")
            instance_count = 1
            name = "work1"
            started = ask_json(send, "start", "main", name)
            started["code"] == 0 || error("the instance does not start: $started")
            # The process of the instance changes when its backup takes its place, so each read of the instance gives it again.
            instance_process = started["process"]
            value_kinds = Dict{Tuple{Symbol,Int},Set{Bool}}((:push!, 2) => Set([false]))
            for callee in generator.functions
                push!(get!(value_kinds, (Symbol(callee.name), length(callee.argument_types)), Set{Bool}()), callee.result_type != "")
            end
            model = make_instance_model(julia_text, String[], value_kinds)
            spin_count = 100_000
            spin_seconds = 0.05
            twin_count = 0
            variables = Dict{String,String}()                # the type of each variable, as the instance names it
            for _ in 1:count
                counts["requests"] += 1
                kind = rand(random, 1:100)
                edits = String[]
                agent_edits = String[]
                kill_delay = -1.0
                if kind <= 40
                    text = make_request_statements(generator, variables)
                elseif kind <= 48
                    text = make_request_statements(generator, variables; must_continue = true) * "crash()\n"
                elseif kind <= 68
                    edits = make_new_texts(generator, rand(random, 1:3))
                    ending = rand(random, 1:4) == 1 ? rand(random, ("error(\"the code stops\")\n", "crash()\n")) : ""
                    text = join("set_text!(program, $(repr(edit)))\n" for edit in edits) * make_request_statements(generator, variables; must_continue = ending != "") * ending
                elseif kind <= 80
                    agent_edits = make_new_texts(generator, rand(random, 1:2))
                    text = ""
                else
                    edits = rand(random, Bool) ? make_new_texts(generator, rand(random, 1:2)) : String[]
                    text = join("set_text!(program, $(repr(edit)))\n" for edit in edits) * make_request_statements(generator, variables; must_continue = true) *
                           "spin($spin_count)\n" * make_request_statements(generator, variables)
                    kill_delay = rand(random) * spin_seconds
                end
                before_number = read_program_number(send)
                before_text = read_main_text(send)
                if !isempty(agent_edits)
                    # An edit by the agent, and then an update of the instance, which can get a kill.
                    counts["agent_edits"] += 1
                    edited = ask_json(send, "set", "main", "--from", string(before_number); input = join(agent_edits, "\n"))
                    edited["code"] == 0 || error("the edit of the agent is refused: $edited\n$(join(agent_edits, "\n"))")
                    append!(model.pending, agent_edits)
                    before_number, before_text = read_program_number(send), read_main_text(send)
                    text = "update"
                    kill_delay = rand(random, 1:3) == 1 ? rand(random) * 0.02 : -1.0
                end
                expected = text == "update" ? (outcome = "passed", text = nothing, state = model.state, edits = String[], is_no_value = false) :
                           Base.invokelatest(run_in_model, model, text, "{\"program\": $before_number}")
                after_text = before_text
                twin = ""
                if !isempty(expected.edits) && expected.outcome == "passed"
                    twin_count += 1
                    twin = "twin$twin_count"
                    first(send("branch", twin, "main")) == 0 || error("the branch $twin is refused")
                end
                arguments = text == "update" ? ("update", name) : ("evaluate", name, "-")
                input = text == "update" ? "" : text
                if kill_delay >= 0
                    raw, victim, victim_parent = send_with_kill(random, send, server, instance_process, kill_delay, arguments...; input)
                    if victim != 0
                        counts["kills"] += 1
                        counts[victim == instance_process ? "killed_instances" : victim_parent == instance_process ? "killed_backups" : "killed_others"] += 1
                    end
                else
                    raw, victim = send(arguments...; input), 0
                end
                answer = read_answer_or_text(raw)
                outcome = get(answer, "outcome", text == "update" && answer["code"] == 0 ? "passed" : "none")
                haskey(counts, outcome) && (counts[outcome] += 1)
                expected.is_no_value && outcome == "passed" && (counts["nothing_values"] += 1)
                # The rule of `set`: the twin gets the same texts from the same program.
                twin_answer = nothing
                if twin != ""
                    twin_answer = ask_json(send, "set", twin, "--from", string(before_number); input = join(expected.edits, "\n"))
                    after_text = read_main_text(send, twin)
                end
                main_text = read_main_text(send)
                read = read_instance_variables(send, name)
                read === nothing || (instance_process = last(read)["process"])
                before_values = show_state(model, model.state)
                after_values = show_state(model, expected.state)
                is_before = main_text == before_text && read !== nothing && first(read) == before_values
                is_after = main_text == after_text && read !== nothing && first(read) == after_values
                is_gone = read === nothing && victim != 0 && main_text in (before_text, after_text)
                # A variable that a request assigns outside a loop is a variable of the request, also in its loops. In the REPL, a loop makes a variable of
                # its own when no global of the name exists when the loop starts, as after an `if` whose branch with the first assignment did not run.
                # So the instance can have a variable that Julia does not have. The comparison counts it, and forgets it in the instance.
                extra = read === nothing ? String[] : [variable for variable in keys(first(read)) if !haskey(after_values, variable) && !haskey(before_values, variable)]
                if !is_before && !is_after && !isempty(extra) && main_text == after_text && all(variable -> occursin(Regex("^ +$variable = ", "m"), text), extra) &&
                   all(variable -> variable in extra || get(first(read), variable, nothing) == get(after_values, variable, nothing), keys(after_values))
                    counts["scope_differences"] += 1
                    first(send("forget", name, extra...)) == 0 || error("`forget` is refused")
                    read = read_instance_variables(send, name)
                    read === nothing || (instance_process = last(read)["process"])
                    is_after = read !== nothing && first(read) == after_values
                end
                problems = String[]
                is_before || is_after || is_gone || push!(problems, "the variables and the program are neither those from before nor those from after the request")
                if victim == 0 && text != "update"
                    if outcome != expected.outcome
                        push!(problems, "the outcome is $outcome, and Julia gives $(expected.outcome)")
                    elseif outcome == "passed" && expected.text === :unchecked
                        counts["unchecked_values"] += 1
                    elseif outcome == "passed" && get(answer, "value", nothing) != expected.text
                        push!(problems, "the value is $(repr(get(answer, "value", nothing))), and Julia gives $(repr(expected.text))")
                    elseif outcome == "stopped" && expected.text != "" && get(answer, "reason", "") != expected.text
                        push!(problems, "the reason is $(repr(get(answer, "reason", ""))), and Julia gives $(repr(expected.text))")
                    end
                end
                if victim == 0 && text == "update" && (answer["code"] != 0 || read === nothing || last(read)["program"] != before_number)
                    push!(problems, "the update did not give the instance the program $before_number")
                end
                # A kill of the process of the request can take its answer away after the edit took effect. The agent then reads the program.
                if is_after && twin_answer !== nothing && main_text != before_text && (victim == 0 || haskey(answer, "edit"))
                    counts["edits"] += 1
                    edit_answer = get(answer, "edit", Dict{String,Any}())
                    # A kill of a process of the tests gives a fault in the results of the tests, so they are compared only without a kill.
                    for field in (victim == 0 ? ("changes", "tests", "errors") : ("changes", "errors"))
                        given, expected_field = get_edit_result(edit_answer, field), get_edit_result(twin_answer, field)
                        given == expected_field || push!(problems, "the field $field of the edit is $given, and `set` gives $expected_field")
                    end
                end
                if !isempty(problems)
                    counts["different"] += 1
                    println("""
                        A difference after the request $(counts["requests"]): $(join(problems, "; ")).
                        The request: $(repr(text))
                        The answer: $answer
                        The process that got SIGKILL: $victim
                        The variables: $(read === nothing ? "none" : first(read))
                        before: $before_values
                        after: $after_values
                        The program of main is $(main_text == before_text ? "the one from before" : main_text == after_text ? "the one from after" : "another one:\n$main_text")
                        The program:
                        $julia_text""")
                    return counts
                end
                twin == "" || send("delete-branch", twin)
                # The model takes the state that the instance has.
                if is_after && read !== nothing
                    model.state = expected.state
                    if main_text != before_text
                        append!(model.pending, expected.edits)
                    end
                end
                read === nothing || (variables = Dict(variable["name"] => variable["type"] for variable in last(read)["variables"] if variable["name"] != "program"))
                if text == "update" && is_after && read !== nothing && last(read)["program"] == read_program_number(send)
                    take_pending_texts!(model)
                end
                if is_gone || read === nothing
                    counts["gone"] += 1
                    main_text == after_text && main_text != before_text && append!(model.pending, expected.edits)
                    instance_count += 1
                    name = "work$instance_count"
                    started = ask_json(send, "start", "main", name)
                    started["code"] == 0 || error("the instance does not start again: $started")
                    instance_process = started["process"]
                    model = make_instance_model(julia_text, [model.applied; model.pending], value_kinds)
                    empty!(variables)
                    continue
                end
                # An edit that took effect needs an update, so the next request runs the new program.
                if !isempty(model.pending)
                    updated = ask_json(send, "update", name)
                    updated["code"] == 0 || error("the update is refused: $updated")
                    counts["updates"] += 1
                    take_pending_texts!(model)
                end
                # Few variables keep the reads short.
                names = sort!([variable for variable in keys(model.state) if variable != :program])
                if length(names) > 10
                    forgotten = names[randperm(random, length(names))[1:length(names)-6]]
                    first(send("forget", name, string.(forgotten)...)) == 0 || error("`forget` is refused")
                    foreach(variable -> (delete!(model.state, variable); delete!(variables, string(variable))), forgotten)
                    counts["forgotten"] += length(forgotten)
                end
                # The spin of a kill takes about 50 ms of processor time. A kill comes at a time before the end of a request with the spin alone, so
                # the compile of the request and the run of its code each get a part of the kills: the backup lives only during the run.
                if kill_delay < 0 && rand(random, 1:10) == 1
                    timed = ask_json(send, "evaluate", name, "spin($spin_count)")
                    milliseconds = max(get(timed, "milliseconds", 1), 1)
                    spin_count = clamp(round(Int, spin_count * 50 / milliseconds), 10_000, 50_000_000)
                    spin_seconds = @elapsed send("evaluate", name, "spin($spin_count)")
                end
            end
        finally
            kill(server, Base.SIGKILL)
            wait(server)
        end
    end
    return (; (Symbol(name) => count for (name, count) in counts)...)
end
