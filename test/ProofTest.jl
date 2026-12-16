# The proof that a kept answer is correct. After each random edit, three systems give the outcome of each test: the
# server, which keeps code and results; a server with an empty store; and stock Julia.

using Giulia: StructCheck, find_obstacles, get_branch_state!

"A call in Julia calls too deep or too often."
struct NoEndException <: Exception end

const MAXIMUM_CALL_COUNT, MAXIMUM_STACK_SIZE = 1_000_000, 4_000_000

"The address of the place on the stack that a call of this function has."
@noinline get_stack_address() = Int(ccall("llvm.frameaddress.p0", llvmcall, Ptr{Cvoid}, (Int32,), 0))

"""
The outcome of some tests in stock Julia, each with the slots of the functions that ran. A test that calls too deep or
too often has the outcome "no end".
"""
function run_tests_in_julia(program, tests)
    used_slots, call_count, stack_address = Set{String}(), Ref(0), get_stack_address()
    function start_call(slot)
        push!(used_slots, slot)
        call_count[] += 1
        (call_count[] > MAXIMUM_CALL_COUNT || stack_address - get_stack_address() > MAXIMUM_STACK_SIZE) && throw(NoEndException())
        return nothing
    end
    julia_module = load_in_julia(program; is_interpreted = true, start_call)
    return Dict(test => begin
                    empty!(used_slots)
                    call_count[] = 0
                    run_test() = getglobal(julia_module, Symbol(program.definitions[test].name))()
                    outcome = try
                        Base.invokelatest(run_test) ? "passed" : "failed"
                    catch exception
                        exception isa NoEndException || rethrow()
                        "no end"
                    end
                    (outcome, copy(used_slots))
                end for test in tests)
end

"The outcome of a test in Giulia, in the words of `run_tests_in_julia`."
describe_outcome(result) = result.outcome in (Giulia.stack_full, Giulia.time_over) ? "no end" : string(result.outcome)

"A program without the definitions that have an error or need one that has an error."
remove_errors(program, checks) = Giulia.Program(filter(((slot, _),) -> is_valid(checks[slot]), program.definitions))

get_random_key(random, dict) = rand(random, sort!(collect(keys(dict))))

"A run of a function can reach the same function again."
can_call_itself(checks, slot) = slot in find_reached_slots(checks, values(checks[slot].called_slots))

"A text that changes one function: a new body, sometimes with another result type or other arguments, or a new test."
function make_function_edit(random, program, checks)
    valid = remove_errors(program, checks)
    result_types = Dict(slot => checks[slot].result_type for (slot, definition) in valid.definitions if definition isa FunctionDefinition && !is_test(definition))
    isempty(result_types) && return nothing
    slot = get_random_key(random, result_types)
    choice = rand(random)
    if choice < 0.3
        # A random call must have an end, so it reaches no function that can call itself.
        haskey(find_obstacles(checks), slot) && return nothing
        any(reached -> can_call_itself(checks, reached), find_reached_slots(checks, [slot])) && return nothing
        return make_test(random, valid, load_in_julia(valid; is_interpreted = true), "test_$(rand(random, 1:99))", slot, result_types[slot])
    end
    # Most functions call only those that do not call them, so most tests end.
    can_make_circle = rand(random) < 0.1
    callees = sort!([callee for callee in keys(result_types) if can_make_circle || !(slot in find_reached_slots(checks, [callee]))])
    get_types(slot) = [argument.type for argument in program.definitions[slot].arguments]
    structs = [slot => [field.name => field.type for field in definition.fields]
               for (slot, definition) in sort!(collect(valid.definitions); by = first) if definition isa StructDefinition]
    generator = ProgramGenerator(random, structs, [RandomFunction(program.definitions[callee].name, get_types(callee), result_types[callee]) for callee in callees], 0)
    argument_types = choice < 0.4 ? [choose_type(generator) for _ in 1:rand(random, 0:4)] : get_types(slot)
    result_type = choice < 0.5 ? choose_type(generator) : result_types[slot]
    return make_function(generator, program.definitions[slot].name, argument_types, result_type)
end

"A text that gives a struct other fields. Mostly, it also changes the functions that use the struct."
function make_struct_edit(random, program)
    structs = filter(((_, definition),) -> definition isa StructDefinition, program.definitions)
    isempty(structs) && return nothing
    definition = structs[get_random_key(random, structs)]
    (; name, fields) = definition
    if rand(random) < 0.2 || isempty(fields)
        types = ["Int"; "Bool"; sort!(collect(keys(structs)))]
        return write_struct(name, ["x$position" => rand(random, types) for position in 1:rand(random, 0:4)])
    elseif rand(random) < 0.4
        field = rand(random, fields).name
        return replace(write_program(program), Regex("\\b$field\\b") => "$(field)z")
    end
    # A new first field, which each call of the constructor gets. The order of the old fields can change too.
    field = "n$(rand(random, 1:9999))"
    text = write_struct(name, [field => "Int"; [field.name => field.type for field in fields]])
    others = [definition.text for (slot, definition) in sort!(collect(program.definitions); by = first) if slot != name]
    return join([text; replace.(others, Regex("\\b$name\\((?!\\))") => "$name($(rand(random, 0:9)), ")], "\n")
end

"""
Make random edits, merges and deletions in three branches of a server. After each one, compare the outcome of each test
of the branch, and the functions that ran for it, in the three systems. Sometimes the server starts again, and it deletes
what it does not need. With `known_store`, the second system keeps its code, which is much faster. Return what happened.
"""
function compare_three_systems(random, edit_count; known_store = nothing)
    counts = Dict(name => 0 for name in (:different, :edits, :outcomes, :passed, :failed, :no_end, :crashed, :blocked, :kept, :ran, :compiled, :changed, :merges, :restarts))
    folder = mktempdir()
    cp(RUNTIME_PATH, joinpath(folder, "giulia"))
    server = open_server(folder; time_limit = 0.2)
    ask(arguments...; input = "") = answer_request!(server, collect(String, arguments), input)
    get_checked(branch) = get_branch_state!(server, branch).checked
    branches = ["main", "agent-a", "agent-b"]
    ask("set", "main"; input = make_tested_program(random))
    foreach(branch -> ask("branch", branch, "main"), branches[2:end])
    old_texts, old_outcomes = String[], Dict(branch => Dict() for branch in branches)
    while counts[:edits] < edit_count
        branch, choice = rand(random, branches), rand(random)
        before = get_checked(branch)
        (; program, checks) = before
        if choice < 0.12
            source = rand(random, branches)
            answer = ask("merge", source, branch)
            if !answer.is_good
                definitions = get_checked(source).program.definitions
                slots = [match[1] for match in eachmatch(r"\{\"slot\": \"([^\"]*)\"", answer.text)]
                removed = filter(slot -> !haskey(definitions, slot), slots)
                ask("merge", source, branch, removed..., "-"; input = join((definitions[slot].text for slot in setdiff(slots, removed)), "\n"))
            end
            counts[:merges] += 1
        elseif choice < 0.17
            ask("delete", branch, get_random_key(random, program.definitions))
        else
            input = choice < 0.40 ? make_edit(random, program.definitions[get_random_key(random, program.definitions)]) :
                    choice < 0.45 ? "# a comment\n" * program.definitions[get_random_key(random, program.definitions)].text :
                    choice < 0.55 && !isempty(old_texts) ? rand(random, old_texts) :
                    choice < 0.65 ? make_struct_edit(random, program) : make_function_edit(random, program, checks)
            input === nothing && continue
            ask("set", branch; input)
        end
        after = get_checked(branch)
        after.program === program && continue                                               # nothing changed
        union_slots = union(keys(program.definitions), keys(after.program.definitions))
        for slot in union_slots
            haskey(program.definitions, slot) && get(after.program.definitions, slot, nothing) !== program.definitions[slot] && push!(old_texts, program.definitions[slot].text)
        end

        counts[:edits] += 1
        if rand(random) < 0.02
            close_server!(server)
            server = open_server(folder; time_limit = 0.2)
            counts[:restarts] += 1
        end
        report = run_branch_tests!(server, branch)
        get_outcomes(report) = Dict(result.test => (describe_outcome(result), result.used_slots) for result in report.results)
        outcomes = get_outcomes(report)
        new_report = compute_new_report(write_program(after.program), known_store)
        is_equal = outcomes == get_outcomes(new_report) && report.obstacles == new_report.obstacles
        julia_outcomes = run_tests_in_julia(remove_errors(after.program, after.checks), collect(keys(outcomes)))
        # Where a test that never ends stops is not the same in each system.
        is_equal &= all(((test, outcome),) -> first(outcome) == "no end" == first(julia_outcomes[test]) || outcome == julia_outcomes[test], outcomes)
        is_equal || @error "the three systems do not agree" counts[:edits] branch report new_report julia_outcomes program = write_program(after.program)
        counts[:different] += !is_equal

        counts[:outcomes] += length(outcomes)
        foreach(((outcome, _),) -> counts[outcome == "no end" ? :no_end : Symbol(outcome)] += 1, values(outcomes))
        counts[:blocked] += length(report.obstacles)
        counts[:ran] += length(report.ran)
        counts[:kept] += length(outcomes) - length(report.ran)
        counts[:compiled] += length(report.compiled)
        counts[:changed] += count(((test, outcome),) -> haskey(old_outcomes[branch], test) && first(old_outcomes[branch][test]) != first(outcome), outcomes)
        old_outcomes[branch] = outcomes
        rand(random) < 0.05 && ask("collect")
        # An edit with new errors or with a test that never ends is mostly taken back, so that most tests run.
        is_worse = length(find_obstacles(after.checks)) > length(find_obstacles(checks)) || any(outcome -> first(outcome) == "no end", values(outcomes))
        if is_worse && rand(random) < 0.85
            foreach(slot -> haskey(program.definitions, slot) || ask("delete", branch, slot), setdiff(keys(after.program.definitions), keys(program.definitions)))
            ask("set", branch; input = write_program(program))
        end
    end
    close_server!(server)
    rm(folder; recursive = true)
    return counts
end

"The report about the tests of a program from a server that knows nothing about it, but can have code from before."
function compute_new_report(text, known_store)
    function compute(server)
        answer_request!(server, ["set", "main"], text).is_good || error("the text of a program has an error")
        return run_branch_tests!(server, "main")
    end
    known_store === nothing && return with_server(compute; time_limit = 0.2)
    checked = make_checked_program(make_program(text))
    obstacles = filter(((slot, _),) -> is_test(checked.program.definitions[slot]), find_obstacles(checked.checks))
    tests = [slot for (slot, definition) in checked.program.definitions if is_test(definition) && !haskey(obstacles, slot)]
    return (; results = compile_and_run_tests(RUNTIME_PATH, known_store, checked, tests; time_limit = 0.2), obstacles)
end

@testset "random edits give the outcomes of an empty store and of Julia" begin
    counts = with_store(store -> compare_three_systems(MersenneTwister(21), 60; known_store = store))
    @test counts[:different] == counts[:crashed] == 0
    # The edits must cover each case. With another generator, another seed can be necessary.
    @test all(name -> counts[name] > 0, (:no_end, :blocked, :merges, :restarts))
    @test all(name -> counts[name] > 50, (:passed, :failed, :kept, :ran, :compiled, :changed))
end
