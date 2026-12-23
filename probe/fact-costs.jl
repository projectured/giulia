# The cost of the summaries of all methods of the compiler, for measure 1 of step 1 of plan/pending/the-summary-of-a-method-holds-its-facts.md, and
# what makes it. Part 1 runs the machine code of the compiler on its own source: the time and the memory of the compiler for one check of each
# definition, then for the local facts of each function, then for the summary of each function. Part 2 runs the same source with the compiler in
# Julia, and counts the work of the summaries: the methods whose local facts each summary reads, and the solutions of a method, in three orders:
#
#   whole reach  each summary solves all methods that it reaches together, in rounds from the last reached method to the first one, until no
#                summary changes;
#   components   each summary solves the cycles of calls in its reach one after the other, the called ones first: a method without a cycle one
#                time, and a cycle until no summary of it changes;
#   one time     the cycles of calls of the whole program are solved one time, the called ones first, as the compiler does.
#
# Each order must give the same values of the summary of each method, and so must the answer of the compiler. The probe checks this, and that
# the cycles of calls of the compiler are those of the local facts. One difference is right: the solution of a method has only `OBJECT_COUNT` objects, and all
# values after them share the last one. In a cycle of calls the order says which values share it, so the summary of such a method and those of its callers can be
# less exact in one order. The probe counts them as `shared_differ`, and stops at each other difference. The step that a summary names as the cause of a fact can differ between two
# orders in a cycle of calls, so the probe only counts the answers of the compiler with another cause than the order "one time", and each of them must be in a cycle.
# Part 2 also counts the methods that end and, for each other method, why it is not known to end, the methods that throw nothing, and the
# methods for each type of an exception that can leave them.
#
#   julia --project probe/fact-costs.jl [<rounds of part 1>]
using Giulia
using Statistics: median
const Compiler = Giulia.Compiler
const CompilerInJulia = Giulia.CompilerInJulia
const CompilerMemory = Giulia.CompilerMemory
const ROUNDS = isempty(ARGS) ? 3 : parse(Int, ARGS[1])

"A program of a compiler, with the definitions of a text, and the slot of each definition. `update_program!` checks each definition."
function make_program(compiler, text; update = true)
    program = compiler.make_program()
    reading = compiler.read_definitions(text, program.names)
    isempty(reading.error_lines) || error("the source has errors")
    slots = String[]
    for (index, definition) in enumerate(reading.definitions)
        compiler.set_definition!(program, definition.slot, compiler.get_read_definition_text(reading, index))
        push!(slots, compiler.get_text(program.names, definition.slot))
    end
    update && compiler.update_program!(program)
    return program, unique(slots)
end
answer!(compiler, program, kind, slot) = compiler.find_answer!(program, compiler.get_question!(program, kind, compiler.get_number!(program.names, slot)))
get_used_size(program) = CompilerMemory.get_used_size(CompilerMemory.get_region(program))

"The time of each part, and the memory of the compiler after it."
function measure_machine_code()
    GC.gc()
    program, slots = make_program(Compiler, CompilerInJulia.SOURCE; update = false)
    functions = filter(slot -> endswith(slot, ')'), slots)
    before = get_used_size(program)
    check = @elapsed begin
        Compiler.update_program!(program)
        foreach(slot -> answer!(Compiler, program, Giulia.get_answer_kind(slot), slot), slots)
    end
    after_check = get_used_size(program)
    local_facts = @elapsed foreach(slot -> answer!(Compiler, program, Compiler.ASK_LOCAL_FACTS, slot), functions)
    after_local_facts = get_used_size(program)
    summaries = @elapsed foreach(slot -> answer!(Compiler, program, Compiler.ASK_SUMMARY, slot), functions)
    after_summaries = get_used_size(program)
    return (; definitions = length(slots), functions = length(functions), check, local_facts, summaries,
            check_memory = after_check - before, local_facts_memory = after_local_facts - after_check, summaries_memory = after_summaries - after_local_facts)
end

# ------------------------------------------------------------------------------------------------------------------------------------ part 2

"The local facts of each function, with the place of each called method in the list, and the called methods of each function in the order of its steps."
function read_all_local_facts(program, slots)
    C = CompilerInJulia
    names = [slot for slot in slots if endswith(slot, ')')]
    place_of = Dict(name => index for (index, name) in enumerate(names))
    all_facts, calls = Any[], Vector{Vector{Int}}()
    index = 1
    while index <= length(names)
        number = C.get_number!(program.names, names[index])
        C.find_answer!(program, C.get_question!(program, C.ASK_LOCAL_FACTS, number))
        facts = C.read_local_facts(program, C.ask(program, C.ASK_LOCAL_FACTS, number))
        called = Int[]
        for step in eachindex(facts.kinds)
            C.is_call_step(facts.kinds[step]) || continue
            name = C.get_text(program.names, facts.slots[step])
            place = get!(place_of, name) do
                push!(names, name)
                length(names)
            end
            facts.places[step] = place
            place in called || push!(called, place)
        end
        push!(all_facts, facts)
        push!(calls, called)
        index += 1
    end
    return names, all_facts, calls
end

"The methods that a method reaches, in the order in which a search from the method finds them."
function find_reach(calls, first)
    reached = [first]
    index = 1
    while index <= length(reached)
        for called in calls[reached[index]]
            called in reached || push!(reached, called)
        end
        index += 1
    end
    return reached
end

"The cycles of calls, the called ones first (Tarjan), and whether each one calls itself."
function find_components(calls)
    count = length(calls)
    order, lowest, on_stack, stack, components = zeros(Int, count), zeros(Int, count), falses(count), Int[], Vector{Vector{Int}}()
    next = Ref(1)
    function visit(method)
        order[method] = lowest[method] = next[]
        next[] += 1
        push!(stack, method)
        on_stack[method] = true
        for called in calls[method]
            if order[called] == 0
                visit(called)
                lowest[method] = min(lowest[method], lowest[called])
            elseif on_stack[called]
                lowest[method] = min(lowest[method], order[called])
            end
        end
        if lowest[method] == order[method]
            component = Int[]
            while true
                member = pop!(stack)
                on_stack[member] = false
                push!(component, member)
                member == method && break
            end
            push!(components, component)
        end
    end
    foreach(method -> order[method] == 0 && visit(method), 1:count)
    return components
end

const C = CompilerInJulia
start_summary(facts) = C.make_first_summary(facts.is_known)

"Whether two summaries say the same about their method. The causes of their facts can differ."
has_same_values(summary, other) = summary.is_known == other.is_known && summary.changed == other.changed && summary.given == other.given && summary.held == other.held &&
                                  summary.values == other.values && summary.thrown == other.thrown && summary.start_thrown == other.start_thrown

"""
Check the methods of a reach whose summaries differ from the ones of the order "one time". Each one must have a cause: its solution, or that of a method that it calls through others that
differ, has more values than objects.
"""
function check_shared_objects(name, reach, summaries, final, solutions, calls)
    different = Set(method for method in reach if !has_same_values(summaries[method], final[method]))
    explained = filter(method -> solutions[method].next_object > C.OBJECT_COUNT, different)
    while true
        callers = filter(method -> !(method in explained) && any(in(explained), calls[method]), different)
        isempty(callers) && break
        union!(explained, callers)
    end
    length(explained) == length(different) || error("$name: another summary by the whole reach than one time")
end

"Solve some methods in rounds, in an order, until no summary changes. Return the count of solutions. The compiler has no closures."
function solve_in_rounds!(program, summaries, solutions, all_facts, methods)
    solved, is_changed = 0, true
    while is_changed
        is_changed = false
        for method in methods
            C.solve_local_facts!(solutions[method], all_facts[method], summaries)
            solved += 1
            summary = C.make_summary(program, all_facts[method], solutions[method], false)
            if !C.is_same_summary(summary, summaries[method])
                summaries[method] = summary
                is_changed = true
            end
        end
    end
    return solved
end

function reset!(summaries, solutions, all_facts, methods)
    for method in methods
        summaries[method] = start_summary(all_facts[method])
        solutions[method] = C.make_fact_solution(all_facts[method])
    end
end

"Solve the cycles of calls one after the other. A method without a cycle needs one solution, because the summaries of its called methods are known."
function solve_components!(program, summaries, solutions, all_facts, calls, components)
    solved = 0
    for component in components
        if length(component) == 1 && !(component[1] in calls[component[1]])
            method = component[1]
            C.solve_local_facts!(solutions[method], all_facts[method], summaries)
            summaries[method] = C.make_summary(program, all_facts[method], solutions[method], false)
            solved += 1
        else
            solved += solve_in_rounds!(program, summaries, solutions, all_facts, component)
        end
    end
    return solved
end

"""
How many methods end, and why the other ones are not known to end: the first step of the own code of each method that is the cause, and the
step at the end of the calls from it. Also the loops of the methods, and each `for` over an array whose body can change the array.
"""
function count_ends(summaries, solutions, all_facts, component_of)
    name_cause(kind, is_cycle_call) = is_cycle_call ? "a call in a cycle" : kind == C.STEP_WHILE ? "while" : kind == C.STEP_FOR ? "for" :
                                      kind == C.STEP_EFFECT ? "C function" : C.is_call_step(kind) ? "call" : "not checked"
    write_counts(counts) = join(("$name $count" for (name, count) in sort!(collect(counts); by = last, rev = true)), ", ")
    ends_yes = 0
    own_causes, last_causes = Dict{String,Int}(), Dict{String,Int}()
    for method in eachindex(summaries)
        if summaries[method].values[C.FACT_ENDS] != C.FACT_UNKNOWN
            ends_yes += 1
            continue
        end
        current, is_own = method, true
        while true
            step = summaries[current].causes[C.FACT_ENDS]
            kind = step == 0 ? 0 : all_facts[current].kinds[step]
            called = C.is_call_step(kind) ? all_facts[current].places[step] : 0
            name = name_cause(kind, called != 0 && component_of[called] == component_of[current])
            is_own && (own_causes[name] = get(own_causes, name, 0) + 1)
            is_own = false
            if called == 0 || component_of[called] == component_of[current]
                last_causes[name] = get(last_causes, name, 0) + 1
                break
            end
            current = called
        end
    end
    count_steps(kind) = sum(facts -> count(==(kind), facts.kinds), all_facts)
    throws_nothing = count(summary -> summary.is_known && isempty(summary.thrown), summaries)
    thrown_types = Dict{String,Int}()
    foreach(summary -> foreach(type -> thrown_types[type] = get(thrown_types, type, 0) + 1, summary.thrown), summaries)
    # Why the body of a `for` can change its array: the objects of the method are not known, the array and the written array are one object
    # that the method made, or both come from outside of the method. Two objects from outside can be one array when a caller gives it for two arguments.
    for_causes = Dict{String,Int}()
    for method in eachindex(all_facts), step in eachindex(all_facts[method].kinds)
        facts, solution = all_facts[method], solutions[method]
        facts.kinds[step] == C.STEP_FOR && C.is_end_unknown(solution, facts, summaries, step) || continue
        writes = solution.is_known ? C.compute_array_writes(solution, facts, summaries, step + 1, facts.targets[step]) : 0
        array = solution.is_known ? solution.values[facts.sources[step]] : 0
        outside = solution.arguments
        name = !solution.is_known ? "unknown objects" : (writes & array & outside) != 0 ? "one object from outside" :
               (writes & outside) != 0 && (array & outside) != 0 ? "two objects from outside" : "one made object"
        for_causes[name] = get(for_causes, name, 0) + 1
    end
    return (; ends_yes, ends_unknown = length(summaries) - ends_yes, own_causes = write_counts(own_causes), last_causes = write_counts(last_causes),
            throws_nothing, thrown_types = write_counts(thrown_types), while_steps = count_steps(C.STEP_WHILE), for_steps = count_steps(C.STEP_FOR), changed_for_steps = write_counts(for_causes))
end

function count_work()
    program, slots = make_program(CompilerInJulia, CompilerInJulia.SOURCE)
    local_facts_time = @elapsed (names, all_facts, calls) = read_all_local_facts(program, slots)
    count = length(names)
    summaries, solutions = Vector{C.Summary}(undef, count), Vector{C.FactSolution}(undef, count)
    components = find_components(calls)
    component_of = zeros(Int, count)
    foreach(((index, component),) -> foreach(method -> component_of[method] = index, component), enumerate(components))
    # one time
    reset!(summaries, solutions, all_facts, 1:count)
    one_time_solved = 0
    component_solved = zeros(Int, length(components))
    one_time = @elapsed for (index, component) in enumerate(components)
        component_solved[index] = solve_components!(program, summaries, solutions, all_facts, calls, [component])
    end
    one_time_solved = sum(component_solved)
    final = copy(summaries)
    ends = count_ends(final, solutions, all_facts, component_of)
    # the answers of the compiler
    answers_differ = causes_differ = cycles_differ = shared_differ = 0
    is_cycle(component) = length(component) > 1 || component[1] in calls[component[1]]
    for method in 1:count
        number = C.get_number!(program.names, names[method])
        C.find_answer!(program, C.get_question!(program, C.ASK_SUMMARY, number))
        answer = C.read_summary(C.ask(program, C.ASK_SUMMARY, number))
        has_same_values(answer, final[method]) || (answers_differ += 1)
        if answer.causes != final[method].causes
            is_cycle(components[component_of[method]]) || error("$(names[method]): another cause than one time, outside of a cycle of calls")
            causes_differ += 1
        end
    end
    found_cycles = Set(Set(names[component]) for component in components if is_cycle(component))
    compiler_cycles = Set(Set(String.(split(block, '\n'))) for block in split(C.ask(program, C.ASK_CYCLES, C.NAME_MODULE), "\n\n"; keepempty = false))
    cycles_differ = length(symdiff(found_cycles, compiler_cycles))
    # the whole reach, and the components of each reach
    read_reach = solved_reach = solved_components = 0
    reach_sizes, rounds = Int[], Int[]
    edit_solved, edit_read = zeros(Int, count), zeros(Int, count)          # for an edit of the local facts of a method: the summaries that read them
    reach_time = @elapsed for method in 1:count
        reach = find_reach(calls, method)
        reset!(summaries, solutions, all_facts, reach)
        solved = solve_in_rounds!(program, summaries, solutions, all_facts, reverse(reach))
        if !has_same_values(summaries[method], final[method])
            check_shared_objects(names[method], reach, summaries, final, solutions, calls)
            shared_differ += 1
        end
        read_reach += length(reach)
        solved_reach += solved
        push!(reach_sizes, length(reach))
        push!(rounds, solved ÷ length(reach))
        foreach(reached -> (edit_solved[reached] += solved; edit_read[reached] += length(reach)), reach)
        solved_components += sum(component_solved[index] for index in unique(component_of[reach]))
    end
    components_time = @elapsed for method in 1:count
        reach = find_reach(calls, method)
        reset!(summaries, solutions, all_facts, reach)
        reached_components = sort!(unique(component_of[reach]))
        solve_components!(program, summaries, solutions, all_facts, calls, components[reached_components])
        has_same_values(summaries[method], final[method]) || error("$(names[method]): another summary by components than one time")
    end
    cycles = filter(is_cycle, components)
    return (; methods = count, components = length(components), cycles = length(cycles), largest_cycle = maximum(length, components),
            steps = sum(facts -> length(facts.kinds), all_facts), reach_median = median(reach_sizes), reach_largest = maximum(reach_sizes),
            reach_sum = sum(reach_sizes), rounds_median = median(rounds), rounds_largest = maximum(rounds), read_reach, solved_reach, solved_components,
            edit_solved_median = median(edit_solved), edit_solved_largest = maximum(edit_solved), edit_read_median = median(edit_read),
            edit_read_largest = maximum(edit_read),
            one_time_solved, answers_differ, causes_differ, cycles_differ, shared_differ, local_facts_time, reach_time, components_time, one_time, ends...)
end

function main()
    println("part 1: the machine code of the compiler, $ROUNDS rounds, each with a new program")
    results = [measure_machine_code() for _ in 1:ROUNDS]
    for key in keys(results[1])
        values = [getfield(result, key) for result in results]
        println("  ", rpad(key, 20), key in (:definitions, :functions) ? values[1] : "median $(round(median(values); sigdigits = 4)), $(round(minimum(values); sigdigits = 4)) to $(round(maximum(values); sigdigits = 4))")
    end
    println("part 2: the work of the summaries, counted with the compiler in Julia")
    for (key, value) in pairs(count_work())
        println("  ", rpad(key, 20), value isa AbstractFloat ? round(value; sigdigits = 4) : value)
    end
end

main()
