# Checks what the system computes again after an edit, and that a kept answer is always the one of a new computation.

using Giulia: run_branch_tests!

load_helpers("Example", "KeptObjects", "NamedProgram", "QuestionComparison", "ServerUse")

"What a change made the system do: the functions that it analysed and compiled, and the tests that it ran."
function run_change!(change, server)
    known = get(server.branches, "main", nothing)
    known === nothing || empty!(known.checked.questions.program.computed)
    change()
    number = get_program_number(server.store, "main")
    known === nothing || Giulia.make_branch_state!(server, "main", known, number, get_program(server.store, number))
    report = run_branch_tests!(server, "main")
    (; checked) = server.branches["main"]
    (; program) = checked.questions
    analysed = [get_name(program, question) for question in program.questions[program.computed] if question.kind == Compiler.ASK_BODY]
    (; outcomes, obstacles, compiled, ran) = name_report(report)
    return (; analysed = show_slots(checked, filter(slot -> haskey(checked.program.definitions, slot), analysed)), compiled, ran,
            stopped = Set(keys(obstacles)), failed = Set(test for (test, (outcome, _)) in outcomes if outcome != "passed"))
end

"Call a function with a server that copies no function into another, so that each row of the table shows what the change itself reaches."
with_plain_server(action) = withenv(() -> with_server(action), "GIULIA_SETTINGS" => "copy limit=0")

@testset "the table of section 3 of the plan" begin
    with_plain_server() do server
        "Change the program, and compare what the system did with a row of the table."
        function check_row(change, analysed, compiled, ran; stopped = Set(), failed = Set())
            row = run_change!(change, server)
            @test row == (; analysed = Set(analysed), compiled = Set(compiled), ran = Set(ran), stopped = Set(stopped), failed = Set(failed))
        end
        "Give the branch the program of the example with changes."
        function set_example!(changes...)
            text = foldl(replace_text, changes; init = EXAMPLE)
            set_definitions!(server.store, "main", text)
            slots = Set(get_slot(definition) for definition in read_definitions(text))
            for slot in keys(get_named_program(server.store, "main").definitions)
                slot in slots || delete_definition!(server.store, "main", slot)
            end
        end
        tests = get_tests("make_state", "wrap", "advance", "second_step")
        reach_wrap = get_tests("wrap", "advance", "second_step")
        handle_state = ["make_state()", "advance(State)", get_tests("make_state", "advance", "second_step")...]
        change_wrap, change_start = "< 100" => "< 50", "State(0, 2)" => "State(10, 2)"

        check_row(() -> set_example!(), ["make_state()", "wrap(Int)", "advance(State)", tests...], ["make_state()", "wrap(Int)", "advance(State)", tests...], tests)  # 1
        check_row(() -> set_example!("    if position" => "    # a comment\n    if position"), [], [], [])                        # 2
        check_row(() -> set_example!(change_wrap), ["wrap(Int)"], ["wrap(Int)"], reach_wrap)                                     # 3
        check_row(() -> set_example!(), [], [], [])
        check_row(() -> set_example!(change_start), ["make_state()"], ["make_state()"], get_tests("make_state", "second_step"))  # 4
        check_row(() -> set_example!(change_wrap, change_start), [], [], get_tests("second_step"))                               # 5
        check_row(() -> set_example!(), [], [], [])                                                                              # 6
        check_row(() -> set_example!("< 100" => "< 5"), ["wrap(Int)"], ["wrap(Int)"], reach_wrap; failed = get_tests("advance")) # 7
        check_row(() -> set_example!(), [], [], [])
        # The system analyses the new function, and no function that was there before.
        check_row(() -> set_definitions!(server.store, "main", "function double(x::Int)\n    return x * 2\nend\n"), ["double(Int)"], [], [])  # 8
        check_row(() -> set_example!("    speed::Int\n" => "    speed::Int\n    paused::Bool\n", "State(0, 2)" => "State(0, 2, false)",
                                     "), state.speed)" => "), state.speed, state.paused)", "State(5, 2)" => "State(5, 2, false)"),
                  handle_state, handle_state, get_tests("make_state", "advance", "second_step"))                                 # 9
        check_row(() -> set_example!(), [], [], [])
        check_row(() -> set_example!("position::Int)\n    if position" => "place::Int)\n    if place", "return position\n" => "return place\n"),
                  ["wrap(Int)"], [], [])                                                                                         # 10
        wrap = match(r"function wrap.*?\nend\n"s, EXAMPLE).match
        check_row(() -> set_example!(wrap => ""), ["advance(State)", reach_wrap...], [], []; stopped = reach_wrap)               # 11
        check_row(() -> set_example!(), [], [], [])                                                                              # 12

        (; questions) = server.branches["main"].checked
        less, call = "write_less!(LlvmWriter, Node)", "write_call!(LlvmWriter, Node)"
        less_text, call_text = get_part_text(less), get_part_text(call)
        new_less = replace_text(less_text, "write_comparison!(writer, node, \"lt \")" =>
                                           "add_value!(writer, [\"xor i1 true, \", write_comparison!(writer, node, \"ge \")])")
        check_row(() -> change_compiler!(questions, less, new_less), ["wrap(Int)"], ["wrap(Int)"], reach_wrap)                   # 13
        new_call = replace_text(call_text, "arguments = String[]" => "arguments = copy(String[])")
        check_row(() -> change_compiler!(questions, call, new_call), ["make_state()", "advance(State)", tests...], [], [])       # 14
        # The old compiler comes back, and its answers are known.
        check_row(() -> (change_compiler!(questions, less, less_text); change_compiler!(questions, call, call_text)), [], [], [])
    end
end

@testset "an edit that lets a function write reaches only the conditions that can call it" begin
    reader = "function get_count(values::Vector{Int})\n return length(values)\nend\n"
    others = "function f(values::Vector{Int})\n requires(get_count(values) > 0)\n return 1\nend\n" *
             "function g(values::Vector{Int})\n return get_count(values)\nend\n" *
             "function h(values::Vector{Int})\n requires(length(values) > 0)\n return get_count(values)\nend\n" *
             "function is_full(values::Vector{Int})\n return get_count(values) > 10\nend\n" *
             "function k(values::Vector{Int})\n requires(is_full(values))\n return 1\nend\n"
    questions = Giulia.Questions()
    "Check a program after the one before, and return the bodies that the compiler checked again, the functions whose rules it ran again, and the errors."
    function check_edit(text)
        program = make_program(text * others)
        return @lock Giulia.COMPILER_LOCK begin
            empty!(questions.program.computed)
            Giulia.use_program!(questions, program)
            checks = Dict(slot => Giulia.make_check(questions, slot) for slot in keys(program.definitions))
            (; names, computed) = questions.program
            list_computed(kind) = Set(names.texts[question.name] for question in questions.program.questions[computed] if question.kind == kind)
            (; bodies = list_computed(Compiler.ASK_BODY), analysed = list_computed(Compiler.ASK_FUNCTION),
             errors = Dict(slot => [(error.line, error.message) for error in check.errors] for (slot, check) in checks if !is_valid(check)))
        end
    end
    vector_slots(names...) = Set("$name(Vector{Int})" for name in names)
    all_slots = vector_slots("get_count", "f", "g", "h", "is_full", "k")
    @test check_edit(reader) == (; bodies = all_slots, analysed = all_slots, errors = Dict())
    writer = replace(reader, " return length" => " push!(values, 0)\n return length")
    # The body of a method with a condition keeps its answer, and only the rule of its condition runs again.
    @test check_edit(writer) == (; bodies = vector_slots("get_count"), analysed = vector_slots("get_count", "f", "k"),
                                 errors = Dict("f(Vector{Int})" => [(2, "a `requires` only reads, get_count(Vector{Int}) can change values")],
                                               "k(Vector{Int})" => [(2, "a `requires` only reads, is_full(Vector{Int}) can change values")]))
    # The answers about the first program are known again.
    @test check_edit(reader) == (; bodies = Set{String}(), analysed = Set{String}(), errors = Dict())
    # A new body that writes no more than the one before reaches no condition.
    @test check_edit(replace(reader, "length(values)" => "length(values) + 1")) ==
          (; bodies = vector_slots("get_count"), analysed = vector_slots("get_count"), errors = Dict())
end

@testset "the cycles of calls are data, and a summary reads the summaries of the methods that its method calls" begin
    walks = """
        function first_step(values::Vector{Int}, count::Int)::Int
            if count == 0
                return 0
            end
            return second_step(values, count - 1)
        end
        function second_step(values::Vector{Int}, count::Int)::Int
            push!(values, count)
            return first_step(values, count)
        end
        function count_down(count::Int)::Int
            if count == 0
                return 0
            end
            return count_down(count - 1)
        end
        function repeat_walk(values::Vector{Int}, count::Int = 2)::Int
            if count == 0
                return length(values)
            end
            return repeat_walk(values)
        end
        function start(values::Vector{Int})
            return first_step(values, 3) + count_down(2) + repeat_walk(values, 1)
        end
        """
    program = ask_about(walks)
    @test list_all_methods(program) == ["count_down(Int)", "first_step(Vector{Int}, Int)", "repeat_walk(Vector{Int}, Int)",
                                        "second_step(Vector{Int}, Int)", "start(Vector{Int})"]
    @test get_answer(program, Compiler.ASK_CALLS, "start(Vector{Int})") == "count_down(Int)\nfirst_step(Vector{Int}, Int)\nrepeat_walk(Vector{Int}, Int)"
    # A method that calls itself is a cycle, and a method of default values is in the cycle of its method.
    @test get_answer(program, Compiler.ASK_CYCLES, "module") == "count_down(Int)\n\ndefault repeat_walk(Vector{Int})\nrepeat_walk(Vector{Int}, Int)\n\n" *
                                                                "first_step(Vector{Int}, Int)\nsecond_step(Vector{Int}, Int)"
    @test get_answer(program, Compiler.ASK_CYCLE, "second_step(Vector{Int}, Int)") == "first_step(Vector{Int}, Int)\nsecond_step(Vector{Int}, Int)"
    @test get_answer(program, Compiler.ASK_CYCLE, "start(Vector{Int})") == ""
    read_changed(slot) = (summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)); (summary.is_known, summary.changed))
    # The object of the first argument has the bit 1. Each method of a cycle can change what one of them changes.
    @test read_changed("first_step(Vector{Int}, Int)") == read_changed("second_step(Vector{Int}, Int)") == read_changed("start(Vector{Int})") == (true, 1)
    @test read_changed("count_down(Int)") == read_changed("repeat_walk(Vector{Int}, Int)") == read_changed("default repeat_walk(Vector{Int})") == (true, 0)

    chain = Dict("leaf(Vector{Int})" => "function leaf(values::Vector{Int})\n return length(values)\nend",
                 "f(Vector{Int}, Int)" => "function f(values::Vector{Int}, count::Int)::Int\n return leaf(values) + count\nend",
                 "g(Vector{Int}, Int)" => "function g(values::Vector{Int}, count::Int)::Int\n return f(values, count)\nend",
                 "h(Vector{Int})" => "function h(values::Vector{Int})\n return g(values, 1)\nend",
                 "other(Vector{Int})" => "function other(values::Vector{Int})\n return leaf(values)\nend")
    slots = sort!(collect(keys(chain)))
    program = ask_about(join((chain[slot] for slot in slots), '\n'))
    read_all_changed() = [read_changed(slot)[2] for slot in slots]
    @test read_all_changed() == [0, 0, 0, 0, 0]
    "Give a method another text, and return the questions of some kinds that the compiler computed again, and what each method can change."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        changed = read_all_changed()
        list_computed(kind) = sort!([program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == kind])
        return (; cycles = list_computed(Compiler.ASK_CYCLE), cycle_facts = list_computed(Compiler.ASK_CYCLE_FACTS), summaries = list_computed(Compiler.ASK_SUMMARY), changed)
    end
    # A new cycle of `f` and `g`: each method asks for its cycle again, and the two methods of the cycle solve again. A method in a cycle is not
    # known to end, so `h`, which calls one of them, solves again too.
    in_cycle = "function f(values::Vector{Int}, count::Int)::Int\n if count == 0\n  return 0\n end\n return g(values, count - 1) + leaf(values)\nend"
    in_chain = ["f(Vector{Int}, Int)", "g(Vector{Int}, Int)", "h(Vector{Int})"]
    @test edit("f(Vector{Int}, Int)", in_cycle) == (; cycles = slots, cycle_facts = ["f(Vector{Int}, Int)"], summaries = in_chain, changed = [0, 0, 0, 0, 0])
    # A method outside of the cycle begins to write: the cycles stay, and each method that reaches it solves again.
    @test edit("leaf(Vector{Int})", "function leaf(values::Vector{Int})\n push!(values, 0)\n return length(values)\nend") ==
          (; cycles = String[], cycle_facts = ["f(Vector{Int}, Int)"], summaries = slots, changed = [1, 1, 1, 1, 1])
    # The cycle goes away: the answers about the cycles of the first program are known again, and the two methods solve again, each one alone.
    # They end now, so `h` solves again too. The facts of the cycle that went away get an empty answer, which no summary reads.
    @test edit("f(Vector{Int}, Int)", chain["f(Vector{Int}, Int)"]) ==
          (; cycles = String[], cycle_facts = ["f(Vector{Int}, Int)"], summaries = in_chain, changed = [1, 1, 1, 1, 1])
    @test get_answer(program, Compiler.ASK_CYCLE_FACTS, "f(Vector{Int}, Int)") == ""
end

@testset "a fact of a method is yes, no or unknown, and the question about a fact does not hold its cause" begin
    source = """
        function get_size(values::Vector{Int})
            return length(values)
        end
        function add(values::Vector{Int}, value::Int)
            total = get_size(values)
            push!(values, value)
            return total
        end
        function add_two(others::Vector{Int}, values::Vector{Int})
            add(values, 1)
            return get_size(others)
        end
        function show_two(others::Vector{Int}, values::Vector{Int})
            return add_two(others, values) > 0
        end
        function clean(values::Vector{Int})
            GC.gc()
            return get_size(values)
        end
        function broken(values::Vector{Int})::Int
            return missing_function(values)
        end
        function uses_broken(values::Vector{Int})
            return get_size(values) + broken(values)
        end
        const LIBC = "libc.so.6"
        function report(values::Vector{Int})
            ccall((:getppid, LIBC), Int32, ())
            return get_size(values)
        end
        function uses_both(values::Vector{Int})
            return report(values) + broken(values)
        end
        """
    program = ask_about(source)
    slots = sort!(filter(endswith(")"), get_slots(program)))
    @test slots == ["add(Vector{Int}, Int)", "add_two(Vector{Int}, Vector{Int})", "broken(Vector{Int})", "clean(Vector{Int})", "get_size(Vector{Int})",
                    "report(Vector{Int})", "show_two(Vector{Int}, Vector{Int})", "uses_both(Vector{Int})", "uses_broken(Vector{Int})"]
    yes, no, unknown = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN
    read_fact(kind, slot) = Compiler.read_fact_value(get_answer(program, kind, slot))
    """
    For each method: whether it only reads, the objects of its arguments that it can change, whether it can change the memory of the run, and
    whether it has no effect outside of the program.
    """
    read_facts() = [(read_fact(Compiler.ASK_READS_ONLY, slot), Compiler.read_fact_changes(get_answer(program, Compiler.ASK_READS_ONLY, slot)),
                     Compiler.read_fact_run_change(get_answer(program, Compiler.ASK_READS_ONLY, slot)), read_fact(Compiler.ASK_NO_OUTSIDE_EFFECT, slot))
                    for slot in slots]
    # The object of the first argument has the bit 1, and the object of the second one the bit 2. `GC.gc` changes the memory of the run, which is
    # no effect outside of the program. Only a C function is one, and it makes the fact a no also when nothing more is known about the method.
    @test read_facts() == [(no, 1, false, yes), (no, 2, false, yes), (unknown, 0, false, unknown), (no, 0, true, yes), (yes, 0, false, yes),
                           (yes, 0, false, no), (no, 2, false, yes), (unknown, 0, false, no), (unknown, 0, false, unknown)]
    "The step that is the cause of a fact of a method: its kind and its name, or `nothing` when the method itself is the cause."
    function find_cause(slot, fact)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        summary.causes[fact] == 0 && return nothing
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[fact])
        return (cause.kind, program.names.texts[cause.name])
    end
    reads_only, no_outside_effect = Compiler.FACT_READS_ONLY, Compiler.FACT_NO_OUTSIDE_EFFECT
    @test find_cause("add(Vector{Int}, Int)", reads_only) == (Compiler.STEP_STORE, "push!")
    @test find_cause("add_two(Vector{Int}, Vector{Int})", reads_only) == (Compiler.STEP_CALL, "add(Vector{Int}, Int)")
    @test find_cause("show_two(Vector{Int}, Vector{Int})", reads_only) == (Compiler.STEP_CALL, "add_two(Vector{Int}, Vector{Int})")
    @test find_cause("clean(Vector{Int})", reads_only) == (Compiler.STEP_EFFECT, "GC.gc")
    @test find_cause("report(Vector{Int})", no_outside_effect) == (Compiler.STEP_EFFECT, "ccall((:getppid, LIBC))")
    @test find_cause("uses_broken(Vector{Int})", reads_only) == find_cause("uses_broken(Vector{Int})", no_outside_effect) == (Compiler.STEP_CALL, "broken(Vector{Int})")
    # Each fact has the cause of its own value: the call that shows the effect, and the call about which nothing is known.
    @test find_cause("uses_both(Vector{Int})", no_outside_effect) == (Compiler.STEP_CALL, "report(Vector{Int})")
    @test find_cause("uses_both(Vector{Int})", reads_only) == (Compiler.STEP_CALL, "broken(Vector{Int})")
    # A fact that is yes has no cause, and the cause of an unknown of a method with an error is the method itself.
    @test [find_cause(slot, fact) for slot in ("get_size(Vector{Int})", "broken(Vector{Int})") for fact in (reads_only, no_outside_effect)] == fill(nothing, 4)
    @test find_cause("add(Vector{Int}, Int)", no_outside_effect) === find_cause("clean(Vector{Int})", no_outside_effect) === nothing

    "Give a method another text, and return the facts, and the questions of some kinds that the compiler computed again."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        facts = read_facts()
        list_computed(kind) = sort!([program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == kind])
        return (; facts, summaries = list_computed(Compiler.ASK_SUMMARY), reads_only = list_computed(Compiler.ASK_READS_ONLY),
                no_outside_effect = list_computed(Compiler.ASK_NO_OUTSIDE_EFFECT))
    end
    first_facts = read_facts()
    read_summary_text(slot) = get_answer(program, Compiler.ASK_SUMMARY, slot)
    first_summary = read_summary_text("add(Vector{Int}, Int)")
    # One call more before the `push!` moves the step that is the cause. The summary of `add` changes, so the summary of its caller and the
    # facts of `add` are computed again, and they stay. So the summary of `show_two` and the facts of `add_two` have no new computation.
    moved = "function add(values::Vector{Int}, value::Int)\n total = get_size(values) + get_size(values)\n push!(values, value)\n return total\nend"
    @test edit("add(Vector{Int}, Int)", moved) == (; facts = first_facts, summaries = ["add(Vector{Int}, Int)", "add_two(Vector{Int}, Vector{Int})"],
                                                   reads_only = ["add(Vector{Int}, Int)"], no_outside_effect = ["add(Vector{Int}, Int)"])
    @test read_summary_text("add(Vector{Int}, Int)") != first_summary
    @test find_cause("add(Vector{Int}, Int)", reads_only) == (Compiler.STEP_STORE, "push!")
    # `add` writes no more: each method that reaches it only reads.
    reaching = ["add(Vector{Int}, Int)", "add_two(Vector{Int}, Vector{Int})", "show_two(Vector{Int}, Vector{Int})"]
    @test edit("add(Vector{Int}, Int)", "function add(values::Vector{Int}, value::Int)\n return get_size(values) + value\nend") ==
          (; facts = [(yes, 0, false, yes), (yes, 0, false, yes), (unknown, 0, false, unknown), (no, 0, true, yes), (yes, 0, false, yes),
                      (yes, 0, false, no), (yes, 0, false, yes), (unknown, 0, false, no), (unknown, 0, false, unknown)], summaries = reaching,
             reads_only = reaching, no_outside_effect = reaching)
    # The error of `broken` goes away, and `broken` has an effect outside: the other fact of each caller is yes now.
    @test edit("broken(Vector{Int})", "function broken(values::Vector{Int})::Int\n return report(values)\nend").facts[[3, 8, 9]] == fill((yes, 0, false, no), 3)
    @test find_cause("uses_broken(Vector{Int})", no_outside_effect) == (Compiler.STEP_CALL, "broken(Vector{Int})")
    # `broken` calls `clean`: it changes the memory of the run, and so does each caller.
    @test edit("broken(Vector{Int})", "function broken(values::Vector{Int})::Int\n return clean(values)\nend").facts[[3, 8, 9]] ==
          [(no, 0, true, yes), (no, 0, true, no), (no, 0, true, yes)]
end

# A read of the memory of C changes nothing, but it can give another value each time. A write changes it, and C can have the address of a value of the
# program there.
@testset "the facts of a method that uses the memory of C" begin
    program = ask_about("""
        function read_number(place::Ptr{Int})
            return unsafe_load(place, 2)
        end
        function read_text(place::Ptr{UInt8})
            return unsafe_string(place)
        end
        function write_number(place::Ptr{Int})
            unsafe_store!(place, 1)
            return 1
        end
        function uses_write(place::Ptr{Int})
            return write_number(place) + read_number(place)
        end
        """)
    yes, no = Compiler.FACT_YES, Compiler.FACT_NO
    function read_facts(slot)
        reads_only, others... = (get_answer(program, kind, slot) for kind in (Compiler.ASK_READS_ONLY, Compiler.ASK_NO_OUTSIDE_EFFECT, Compiler.ASK_SAME_RESULT))
        return (Compiler.read_fact_value(reads_only), Compiler.read_fact_run_change(reads_only), Compiler.read_fact_value.(others)...)
    end
    slots = ["read_number(Ptr{Int})", "read_text(Ptr{UInt8})", "write_number(Ptr{Int})", "uses_write(Ptr{Int})"]
    @test read_facts.(slots) == [(yes, false, yes, no), (yes, false, yes, no), (no, true, no, no), (no, true, no, no)]
    # Only a text of the memory of C is a value in the memory of the program. The text is new, and nothing else has it.
    read_memory_facts(slot) = Tuple(Compiler.read_fact_value(get_answer(program, kind, slot)) for kind in (Compiler.ASK_MAKES_NOTHING, Compiler.ASK_KEEPS_NOTHING, Compiler.ASK_FRESH_RESULT))
    @test read_memory_facts.(slots) == [(yes, yes, yes), (no, yes, yes), (yes, yes, yes), (yes, yes, yes)]
end

@testset "a shared variable lies in a box, which is no object of an argument, and which can hold one" begin
    source = """
        function count_items(values::Vector{Int})
            count = 0
            step = () -> begin
                count = count + length(values)
            end
            step()
            step()
            return count
        end
        function count_down(values::Vector{Int})
            count = length(values)
            function step(limit::Int)::Int
                count = count - 1
                if count > limit
                    return step(limit)
                end
                return count
            end
            return step(0)
        end
        function add_to_new(values::Vector{Int})
            others = Int[]
            add = () -> begin
                push!(others, 1)
                others = Int[]
            end
            add()
            return length(others) + length(values)
        end
        function add_to_taken(values::Vector{Int})
            others = Int[]
            take = () -> begin
                others = values
            end
            take()
            push!(others, 1)
            return 1
        end
        function add_in_closure(values::Vector{Int})
            add = () -> begin
                push!(values, 1)
                values = Int[]
            end
            add()
            return 1
        end
        function add_after(values::Vector{Int})
            read = () -> length(values)
            count = read()
            push!(values, 1)
            values = Int[]
            return count
        end
        function add_in_loop(values::Vector{Int}, others::Vector{Int})
            count = 0
            for list in [others]
                add = () -> begin
                    push!(list, 1)
                    list = Int[]
                end
                add()
                count = count + 1
            end
            return count + length(values)
        end
        function give_reader(values::Vector{Int})
            read = () -> values
            values = Int[]
            return read
        end
        function get_values(values::Vector{Int})
            read = () -> values
            result = read()
            values = Int[]
            return result
        end
        function add_to_result(values::Vector{Int})
            push!(get_values(values), 1)
            return 1
        end
        """
    program = ask_about(source)
    "The arguments whose objects a method can change, and the fields, without the boxes."
    function list_changes(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        changes = [argument for argument in 1:2 if (summary.changed >>> (argument - 1)) & 1 == 1 || (summary.changed >>> (argument + Compiler.ARGUMENT_LIMIT - 1)) & 1 == 1]
        @test (summary.values[Compiler.FACT_READS_ONLY] == Compiler.FACT_YES) == isempty(changes)
        return (changes, summary.fields)
    end
    @test Dict(first(split(slot, '(')) => list_changes(slot) for slot in list_all_methods(program)) ==
          Dict("count_items" => ([], []), "count_down" => ([], []), "add_to_new" => ([], []), "add_to_taken" => ([1], []), "add_in_closure" => ([1], []),
               "add_after" => ([1], []), "add_in_loop" => ([2], []), "give_reader" => ([], []), "get_values" => ([], []), "add_to_result" => ([1], []))
    # The summary of a closure names the box that it changes.
    closure = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "Closure {1, count_items(Vector{Int})}()"))
    @test (closure.changed, closure.fields, closure.values[Compiler.FACT_READS_ONLY]) == (0, ["Shared {Int}.value"], Compiler.FACT_NO)
end

@testset "the facts of a method with a closure are those of the code that its calls run" begin
    source = """
        const LIBC = "libc.so.6"
        struct Cell
            compute::Function
        end
        function double(value::Int)
            return 2 * value
        end
        function make_cell(step::Int)
            return Cell((item::Int) -> item + step)
        end
        function read_cell(cell::Cell, item::Int)
            return cell.compute(item)
        end
        function read_number(cell::Cell, item::Int)
            return cell.compute(item)::Int
        end
        function read_new(item::Int)
            return Cell(double).compute(item)
        end
        function use_named(item::Int)
            action = double
            return action(item)
        end
        function use_known(item::Int)
            add = (value::Int) -> value + item
            return add(1)
        end
        function use_writer(values::Vector{Int})
            add = () -> begin
                push!(values, 1)
            end
            add()
            return 1
        end
        function make_writer(values::Vector{Int})
            return () -> begin
                push!(values, 1)
            end
        end
        function use_outside(item::Int)
            ask = () -> ccall((:getppid, LIBC), Int32, ())
            return ask()
        end
        function make_outside()
            return () -> ccall((:getppid, LIBC), Int32, ())
        end
        function use_number(values::Vector{Int})
            ask = () -> objectid(values)
            return ask()
        end
        function get_closure_number(values::Vector{Int})
            read = () -> values
            return objectid(read)
        end
        function get_plain_number(size::Int)
            read = () -> size
            return objectid(read)
        end
        function get_box_number(size::Int)
            read = () -> size
            size = 2
            return objectid(read)
        end
        function use_division(item::Int)
            divide = (other::Int) -> div(other, item)
            return divide(3)
        end
        function make_division(item::Int)
            return (other::Int) -> div(other, item)
        end
        function get_typed(value)
            return value::Int
        end
        function get_same(value::Int)
            return value::Int
        end
        function use_while(count::Int)
            wait = () -> begin
                while count > 0
                    count = count - 1
                end
                return count
            end
            return wait()
        end
        function make_while(count::Int)
            return () -> begin
                while count > 0
                    count = count - 1
                end
                return count
            end
        end
        function use_measure(count::Int)
            wait = () -> begin
                while count > 0
                    declares(ends, measure = count)
                    count = count - 1
                end
                return count
            end
            return wait()
        end
        function use_local(count::Int)
            function walk(rest::Int)::Int
                if rest == 0
                    return 0
                end
                return walk(rest - 1)
            end
            return walk(count)
        end
        function walk_through(count::Int)::Int
            next = (rest::Int) -> walk_through(rest)
            if count == 0
                return 0
            end
            return next(count - 1)
        end
        function walk_measured(count::Int)::Int
            declares(ends, measure = count)
            next = (rest::Int) -> walk_measured(rest)
            if count == 0
                return 0
            end
            return next(count - 1)
        end
        function grow_in_loop(values::Vector{Int})
            add = () -> begin
                push!(values, 1)
            end
            for value in values
                add()
            end
            return 1
        end
        function grow_shared(values::Vector{Int})
            list = Int[]
            add = () -> begin
                push!(list, 1)
            end
            list = values
            for value in list
                add()
            end
            return 1
        end
        function sum_in_loop(values::Vector{Int})
            total = 0
            add = (value::Int) -> begin
                total = total + value
            end
            for value in values
                add(value)
            end
            return total
        end
        function call_in_loop(values::Vector{Int}, action::Function)
            for value in values
                action(value)
            end
            return 1
        end
        function catch_all(cell::Cell)
            try
                return cell.compute(1)::Int
            catch
                return 0
            end
        end
        function throw_again(item::Int)
            read = () -> begin
                try
                    return div(1, item)
                catch
                    rethrow()
                end
            end
            return read()
        end
        function use_in_catch(item::Int)
            try
                return div(1, item)
            catch exception
                give = () -> exception
                throw(give())
            end
        end
        """
    program = ask_about(source)
    for slot in list_all_methods(program)
        @test (slot, Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot)).error_messages) == (slot, [])
    end
    words = Dict(Compiler.FACT_YES => "yes", Compiler.FACT_NO => "no", Compiler.FACT_UNKNOWN => "unknown", Compiler.FACT_DECLARED_YES => "declared")
    "The method only reads, has no effect outside of the program, ends, and gives the same result each time; and the types of the exceptions that can leave it."
    function list_facts(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        facts = (Compiler.FACT_READS_ONLY, Compiler.FACT_NO_OUTSIDE_EFFECT, Compiler.FACT_ENDS, Compiler.FACT_SAME_RESULT)
        @test (summary.values[Compiler.FACT_THROWS_NOTHING] == Compiler.FACT_YES) == isempty(summary.thrown)
        return (join((words[summary.values[fact]] for fact in facts), " "), summary.thrown)
    end
    known(types...) = ("yes yes yes yes", collect(types))
    unknown(types...) = ("unknown unknown unknown unknown", collect(types))
    @test Dict(first(split(slot, '(')) => list_facts(slot) for slot in list_all_methods(program)) == Dict(
        # A method that only makes a closure or a cell runs none of its code.
        "make_cell" => known(), "make_writer" => known(), "make_outside" => known(), "make_division" => known(), "make_while" => known(),
        # Only the run knows the function in a field and in an argument, so nothing is known, also when the method made the cell itself. A `catch` takes
        # each exception, and `value::Type` throws one of its own.
        "read_cell" => unknown("Any"), "read_number" => unknown("Any", "TypeError"), "read_new" => unknown("Any"), "call_in_loop" => unknown("Any"), "catch_all" => unknown(),
        # A variable with one closure or with one function: the facts are those of its code.
        "double" => known(), "use_named" => known(), "use_known" => known(), "sum_in_loop" => known(), "use_division" => known("DivideError"), "throw_again" => known("DivideError"),
        "use_writer" => ("no yes yes yes", []), "use_outside" => ("yes no unknown no", ["ErrorException"]), "use_number" => ("no yes yes no", []),
        # The number of a closure comes from its contents, when they can not change.
        "get_plain_number" => known(), "get_closure_number" => ("no yes yes no", []), "get_box_number" => ("no yes yes no", []),
        # The type of the value of `use_in_catch` is open, and `get_same` needs no test of a type.
        "get_typed" => known("TypeError"), "get_same" => known(), "use_in_catch" => known("Any"),
        # A closure ends as a method does: it needs a measure for a `while`, and a cycle of calls through a closure is a cycle.
        "use_while" => ("yes yes unknown yes", []), "use_measure" => known(), "use_local" => ("yes yes unknown yes", []), "walk_through" => ("yes yes unknown yes", []),
        "walk_measured" => ("yes yes declared yes", []),
        # A closure that writes the array of a loop gives it more elements, also when the array is the value of a shared variable.
        "grow_in_loop" => ("no yes unknown yes", []), "grow_shared" => ("no yes unknown yes", []))
    # The cause of a fact of a closure is a step of its text, which is a part of the text of its method.
    function read_cause(slot, fact)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[fact])
        node = Compiler.find_node(Compiler.ask_tree(program, cause.definition), cause.node)
        return (cause.kind, program.names.texts[cause.definition], node.kind)
    end
    @test read_cause("Closure {1, use_measure(Int)}()", Compiler.FACT_ENDS) == (Compiler.STEP_WHILE, "use_measure(Int)", Compiler.NODE_WHILE)
    @test read_cause("Closure {1, use_division(Int)}(Int)", Compiler.FACT_THROWS_NOTHING) == (Compiler.STEP_THROW, "use_division(Int)", Compiler.NODE_CALL)
end

@testset "each form of a write gives its argument or its field" begin
    source = """
        const LIBC = "libc.so.6"
        mutable struct Counter
            total::Int
            items::Vector{Int}
        end
        struct Holder
            counter::Counter
        end
        function set_total!(counter::Counter, total::Int)
            counter.total = total
            return nothing
        end
        function set_item!(items::Vector{Int}, item::Int)
            items[1] = item
            return nothing
        end
        function add_item!(counter::Counter, item::Int)
            push!(counter.items, item)
            return nothing
        end
        function take_item!(items::Vector{Int})
            return pop!(items)
        end
        function take_first!(items::Vector{Int})
            return popfirst!(items)
        end
        function reset!(holder::Holder)
            holder.counter.total = 0
            return nothing
        end
        function read_bytes!(file::Int32, bytes::Vector{UInt8})
            return ccall((:read, LIBC), Int, (Int32, Ptr{UInt8}, Int), file, bytes, 1)
        end
        function reset_both!(holder::Holder, items::Vector{Int})
            reset!(holder)
            set_item!(items, 0)
            return nothing
        end
        function replace_items!(first::Counter, second::Counter)
            second.items = first.items
            set_total!(second, first.total)
            return nothing
        end
        function share_items!(first::Counter, second::Counter, items::Vector{Int})
            first.items = items
            push!(second.items, 1)
            return nothing
        end
        function make_counter(total::Int)
            counter = Counter(0, Int[])
            counter.total = total
            set_total!(counter, total)
            push!(counter.items, total)
            return counter
        end
        function count_items(counter::Counter)
            return length(counter.items)
        end
        """
    program = ask_about(source)
    yes, no = Compiler.FACT_YES, Compiler.FACT_NO
    """
    The fact "reads only" of a method: its value, the objects of its arguments that it can change, those of them that a write of an array can
    change, and the fields.
    """
    function read_writes(slot)
        answer = get_answer(program, Compiler.ASK_READS_ONLY, slot)
        return (Compiler.read_fact_value(answer), Compiler.read_fact_changes(answer), Compiler.read_fact_array_changes(answer), Compiler.read_fact_fields(answer))
    end
    # The object of the first argument has the bit 1, and that of the second one the bit 2. The parts of an argument are 31 bits higher.
    first, second, first_parts = 1, 2, 1 << 31
    # An assignment to a field changes the object of the argument, and names the field.
    @test read_writes("set_total!(Counter, Int)") == (no, first, 0, ["Counter.total"])
    # An assignment to an element, `pop!`, and a C function without the pure declaration are writes of an array, and name no field.
    @test read_writes("set_item!(Vector{Int}, Int)") == read_writes("take_item!(Vector{Int})") == read_writes("take_first!(Vector{Int})") == (no, first, first, [])
    @test read_writes("read_bytes!(Int32, Vector{UInt8})") == (no, second, second, [])
    # `push!` to the array of a field changes the parts of the argument. A field of a part is a field of the parts.
    @test read_writes("add_item!(Counter, Int)") == (no, first_parts, first_parts, [])
    @test read_writes("reset!(Holder)") == (no, first_parts, 0, ["Counter.total"])
    # A call gives its caller the objects and the fields of the called method. The fields are in the order of their texts. A call that puts no object
    # into the parts of an argument does not change what they hold, so the second call changes only the second argument.
    @test read_writes("reset_both!(Holder, Vector{Int})") == (no, first_parts | second, second, ["Counter.total"])
    @test read_writes("replace_items!(Counter, Counter)") == (no, second, 0, ["Counter.items", "Counter.total"])
    # A caller can give one counter for both arguments, and the array of the second one is then the third argument.
    second_parts, third = 1 << 32, 4
    @test read_writes("share_items!(Counter, Counter, Vector{Int})") == (no, first | second_parts | third, second_parts | third, ["Counter.items"])
    # A change of an object that the method made is no change of the summary, also through a call.
    @test read_writes("make_counter(Int)") == read_writes("count_items(Counter)") == (yes, 0, 0, [])
    # A new field of a called method reaches the summary of its caller.
    Compiler.set_definition!(program, Compiler.get_number!(program.names, "reset!(Holder)"),
                             "function reset!(holder::Holder)\n holder.counter.total = 0\n holder.counter.items = Int[]\n return nothing\nend")
    Compiler.update_program!(program)
    @test read_writes("reset_both!(Holder, Vector{Int})") == (no, first_parts | second, second, ["Counter.items", "Counter.total"])
end

@testset "a text is an object that a result and a new value can hold, and that no write changes" begin
    source = """
        struct Label
            text::String
            size::Int
        end
        mutable struct Page
            title::String
            size::Int
        end
        function get_title(page::Page, title::String)
            return page.title
        end
        function choose(page::Page, title::String)
            if page.size > 0
                return title
            end
            return "empty"
        end
        function make_label(page::Page, title::String)
            return Label(title, page.size)
        end
        function make_titles(page::Page, title::String)
            return [page.title, title]
        end
        function make_text(page::Page, title::String)
            bytes = UInt8[]
            push!(bytes, codeunit(title, 1))
            return String(copy(bytes))
        end
        function set_title!(page::Page, title::String)
            page.title = title
            return nothing
        end
        function clear_first!(items::Vector{Any})
            first = items[1]
            if first isa Page
                first.title = ""
            end
            return nothing
        end
        function clear!(page::Page, title::String)
            items = Any[]
            push!(items, page)
            push!(items, title)
            clear_first!(items)
            return items
        end
        function is_same(page::Page, title::String)
            return objectid(title) == objectid(page.title)
        end
        """
    program = ask_about(source)
    "The summary of a method with a page and a title: the changed objects of the arguments, and what the result can be and hold."
    function read_objects(name)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "$name(Page, String)"))
        return (summary.changed, summary.given, summary.held)
    end
    page, title, page_parts = 1, 2, 1 << 31
    @test read_objects("get_title") == (0, page_parts, 0)
    # A written text is a part of the program, and no value of the run.
    @test read_objects("choose") == (0, title, 0)
    @test read_objects("make_label") == (0, 0, title)
    @test read_objects("make_titles") == (0, 0, page_parts | title)
    # `String(copy(bytes))` makes a new text, which holds nothing.
    @test read_objects("make_text") == (0, 0, 0)
    # A write changes the page, and not its title.
    @test read_objects("set_title!") == (page, 0, 0)
    @test read_objects("clear!") == (page, 0, page | page_parts | title)
    # The number of a text comes from its bytes, so `objectid` of a text changes nothing.
    @test read_objects("is_same") == (0, 0, 0)
    @test Compiler.read_fact_value(get_answer(program, Compiler.ASK_READS_ONLY, "is_same(Page, String)")) == Compiler.FACT_YES
end

@testset "a method makes no value when no step of it takes memory for one" begin
    source = """
        const LIBC = "libc.so.6"
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        mutable struct Ring <: Shape
            size::Int
        end
        struct Pair
            first::Int
            second::Any
        end
        mutable struct Holder
            value::Any
        end
        function sum_items(items::Vector{Int}, count::Int)
            sum = 0
            for item in items
                sum = sum + item * count
            end
            items[1] = sum
            return Box(sum)
        end
        function call_sum(items::Vector{Int}, count::Int)
            return sum_items(items, count).size + pop!(items)
        end
        function get_text(items::Vector{Int}, count::Int)
            return "a text of the program"
        end
        function check_count(items::Vector{Int}, count::Int)
            if count < 0
                throw(ArgumentError("below 0"))
            end
            return ncodeunits("abc") + div(count, items[1])
        end
        struct Refused <: Exception
            items::Vector{Int}
        end
        function refuse_new(items::Vector{Int}, count::Int)
            if count < 0
                left = copy(items)
                if length(left) > 1
                    add_item!(left, count)
                end
                throw(Refused(left))
            end
            return count
        end
        function refuse_each(items::Vector{Int}, count::Int)
            throw(Refused([count]))
        end
        function refuse_in_finally(items::Vector{Int}, count::Int)
            try
                if count < 0
                    throw(Refused([count]))
                end
            finally
                items[1] = count
            end
            return count
        end
        # These blocks have a way out that is no exception.
        function refuse_or_return(items::Vector{Int}, count::Int)
            if count < 0
                left = copy(items)
                if length(left) > 1
                    return 0
                end
                throw(Refused(left))
            end
            return count
        end
        function refuse_or_stop(items::Vector{Int}, count::Int)
            for item in items
                if item == count
                    add_item!(items, count)
                    if length(items) > 1
                        break
                    end
                    throw(Refused(items))
                end
            end
            return count
        end
        function refuse_later(items::Vector{Int}, count::Int)
            left = [count]
            if count < 0
                throw(Refused(left))
            end
            return count
        end
        function make_array(items::Vector{Int}, count::Int)
            return [count]
        end
        function make_empty(items::Vector{Int}, count::Int)
            return Int[]
        end
        function make_ring(items::Vector{Int}, count::Int)
            return Ring(count)
        end
        function make_copy(items::Vector{Int}, count::Int)
            return copy(items)
        end
        function make_text(items::Vector{UInt8}, count::Int)
            return String(copy(items))
        end
        function make_symbol(items::Vector{Int}, count::Int)
            return Symbol("abc")
        end
        function add_item!(items::Vector{Int}, count::Int)
            push!(items, count)
            return nothing
        end
        function call_add!(items::Vector{Int}, count::Int)
            add_item!(items, count)
            return nothing
        end
        function catch_fault(items::Vector{Int}, count::Int)
            try
                return div(1, count)
            catch
                return 0
            end
        end
        function get_number(items::Vector{Int}, count::Int)
            return objectid(items)
        end
        function take_shape(shape::Shape)
            return 1
        end
        function give_box(items::Vector{Int}, count::Int)
            return take_shape(Box(count))
        end
        function give_ring(ring::Ring, count::Int)
            return take_shape(ring)
        end
        function return_box(items::Vector{Int}, count::Int)::Any
            return count
        end
        function return_array(items::Vector{Int}, count::Int)::Any
            return items
        end
        function store_box!(holder::Holder, count::Int)
            holder.value = count
            return nothing
        end
        function store_nothing!(holder::Holder, count::Int)
            holder.value = nothing
            return nothing
        end
        function make_pair(items::Vector{Int}, count::Int)
            return Pair(count, count)
        end
        function pair_array(items::Vector{Int}, count::Int)
            return Pair(count, items).first
        end
        function set_element!(items::Vector{Any}, count::Int)
            items[1] = count
            return nothing
        end
        function change_type(items::Vector{Int}, count::Int)
            value = count
            if count > 0
                value = nothing
            end
            return value === nothing
        end
        # The box of a number of the text is a part of the program too.
        function change_type_of_number(items::Vector{Int}, count::Int)
            value = 1
            if count > 0
                value = nothing
            end
            return value === nothing
        end
        function change_argument(items::Vector{Int}, count::Int)
            if count > 0
                count = nothing
            end
            return count === nothing
        end
        function check_copy(items::Vector{Int}, count::Int)
            requires(length(copy(items)) > 0)
            return count
        end
        function is_small(items::Vector{Int})
            return length(copy(items)) < 3
        end
        function check_small(items::Vector{Int}, count::Int)
            requires(is_small(items))
            return count
        end
        function width(shape::Box)
            return shape.size
        end
        function width(shape::Ring)
            return 1
        end
        function select_width(shape::Shape, count::Int)
            return width(shape)
        end
        function select_declared(shape::Shape, count::Int)
            declares(makes_nothing)
            return width(shape)
        end
        # A caller of a method that declares makes no value by this declaration, and so does a caller of the caller, also in a cycle of calls.
        function call_declared(ring::Ring, count::Int)
            return select_declared(ring, count)
        end
        function call_twice(ring::Ring, count::Int)
            return call_declared(ring, count) + select_declared(ring, count)
        end
        function call_down(ring::Ring, count::Int)::Int
            if count == 0
                return call_declared(ring, count)
            end
            return call_down(ring, count - 1)
        end
        function call_and_make(ring::Ring, count::Int)
            return call_declared(ring, count) + length([count])
        end
        function call_and_select(ring::Ring, count::Int, shape::Shape)
            return call_declared(ring, count) + width(shape)
        end
        # What only an exception needs is no part of the fact, so no promise is in it.
        function refuse_declared(ring::Ring, count::Int)
            if count > 0
                return count
            end
            throw(call_declared(ring, count))
        end
        function check_declared(ring::Ring, count::Int)
            requires(call_declared(ring, count) == 1)
            return count
        end
        function get_parent(items::Vector{Int}, count::Int)
            return ccall((:getppid, LIBC), Int32, ())
        end
        function sum_down(items::Vector{Int}, count::Int)::Int
            if count == 0
                return 0
            end
            return items[count] + sum_down(items, count - 1)
        end
        function add_down!(items::Vector{Int}, count::Int)::Int
            if count == 0
                return 0
            end
            push!(items, count)
            return add_down!(items, count - 1)
        end
        """
    program = ask_about(source)
    yes, no, unknown = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN
    find_slot(name) = only(slot for slot in get_slots(program) if startswith(slot, "$name("))
    "The fact of the method of a name, and the kind and the name of the step that is its cause, or on which a yes rests as a promise."
    function read_make(name)
        slot = find_slot(name)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        value = Compiler.read_fact_value(get_answer(program, Compiler.ASK_MAKES_NOTHING, slot))
        @test value == summary.values[Compiler.FACT_MAKES_NOTHING]
        promise = summary.promises[Compiler.FACT_MAKES_NOTHING]
        value == yes && promise == 0 && return yes
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), value == yes ? promise : summary.causes[Compiler.FACT_MAKES_NOTHING])
        return value, cause.kind, Compiler.get_text(program.names, cause.name)
    end
    # A struct that can not change is a part of its place. A written text is a part of the program. An exception ends the call.
    for name in ("sum_items", "call_sum", "get_text", "check_count", "refuse_new", "refuse_each", "refuse_declared", "refuse_in_finally", "sum_down", "give_ring", "return_array", "store_nothing!", "change_type_of_number", "pair_array", "get_parent")
        @test read_make(name) == yes
    end
    make, box, call, side_call = Compiler.STEP_MAKE, Compiler.STEP_MAKE_BOX, Compiler.STEP_CALL, Compiler.STEP_SIDE_CALL
    for (name, cause) in ("make_array" => (make, "Vector{Int}"), "make_empty" => (make, "Vector{Int}"), "make_ring" => (make, "Ring"), "make_copy" => (make, "Vector{Int}"),
                          "make_text" => (make, "String"), "make_symbol" => (make, "Symbol"), "add_item!" => (make, "Vector{Int}"), "call_add!" => (call, "add_item!(Vector{Int}, Int)"),
                          "catch_fault" => (make, "Exception"), "get_number" => (make, "objectid"), "add_down!" => (make, "Vector{Int}"),
                          "refuse_or_return" => (make, "Vector{Int}"), "refuse_or_stop" => (call, "add_item!(Vector{Int}, Int)"), "refuse_later" => (make, "Vector{Int}"),
                          "check_copy" => (make, "Vector{Int}"), "check_small" => (side_call, "is_small(Vector{Int})"),
                          # A value of an exact type gets a box in a place of an open type, but not an address, and not `nothing`.
                          "give_box" => (box, "Box"), "return_box" => (box, "Int"), "store_box!" => (box, "Int"), "make_pair" => (box, "Int"), "set_element!" => (box, "Int"),
                          "change_type" => (box, "Int"), "change_argument" => (box, "Int"))
        @test read_make(name) == (no, cause...)
    end
    @test read_make("select_width") == (unknown, call, "select width(Shape)")
    # A declaration counts where the compiler can not say, and the yes of a caller rests on it. A no and an unknown are stronger than a yes by a declaration.
    declared_yes = Compiler.FACT_DECLARED_YES
    for (name, cause) in ("select_declared" => (declared_yes, call, "select width(Shape)"), "call_declared" => (yes, call, "select_declared(Shape, Int)"),
                          "call_twice" => (yes, call, "call_declared(Ring, Int)"), "call_down" => (yes, call, "call_declared(Ring, Int)"),
                          "call_and_make" => (no, make, "Vector{Int}"), "call_and_select" => (unknown, call, "select width(Shape)"),
                          "check_declared" => (yes, side_call, "call_declared(Ring, Int)"))
        @test read_make(name) == cause
    end
end

@testset "the forms with a text, a new array, an open field and a tuple with names say which memory they take" begin
    program = ask_about("""
        abstract type Item end
        struct Small <: Item
            size::Int
            name::String
            next::Union{Item, Nothing}
            tags::Vector{Int}
            value::Int
        end
        mutable struct Large <: Item
            size::Int
            name::String
            next::Union{Item, Nothing}
            tags::Vector{Int}
            value::Any
        end
        function join_two(name::String, count::Int)
            return "\$name: \$count"
        end
        function call_string(name::String, count::Int)
            return string(count)
        end
        function join_one(name::String, count::Int)
            return "\$name"
        end
        function join_none(name::String, count::Int)
            return string()
        end
        function make_undefined(name::String, count::Int)
            return Vector{String}(undef, count)
        end
        function make_typed(name::String, count::Int)
            return Float64[count, 2]
        end
        function name_parts(name::String, count::Int)
            return (name = name, count = count)
        end
        function get_last(name::String, items::Vector{Int})
            return items[end]
        end
        function read_size(item::Item, other::Item)
            return item.size
        end
        function read_name(item::Item, other::Item)
            return item.name
        end
        function read_next(item::Item, other::Item)
            return item.next
        end
        function read_value(item::Item, other::Item)
            return item.value
        end
        function write_tags!(item::Item, tags::Vector{Int})
            item.tags = tags
            return nothing
        end
        function write_size!(item::Item, size::Int)
            item.size = size
            return nothing
        end
        function read_known(options::@NamedTuple{name::String, count::Int}, name::Symbol)
            return getfield(options, :name)
        end
        function read_part(options::NamedTuple, name::Symbol)
            return options.name
        end
        function find_part(options::NamedTuple, name::Symbol)
            return getfield(options, name)
        end
        """)
    @test find_errors(program) == []
    yes, no, make, box = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.STEP_MAKE, Compiler.STEP_MAKE_BOX
    "Whether a method makes nothing, with the step that is the cause of a no, and whether its result is fresh."
    function read_memory(name)
        slot = only(slot for slot in get_slots(program) if startswith(slot, "$name("))
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        fresh = summary.values[Compiler.FACT_FRESH_RESULT]
        summary.values[Compiler.FACT_MAKES_NOTHING] == yes && return yes, fresh
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_MAKES_NOTHING])
        return summary.values[Compiler.FACT_MAKES_NOTHING], cause.kind, Compiler.get_text(program.names, cause.name), fresh
    end
    for (name, memory...) in (("join_two", no, make, "String", yes), ("call_string", no, make, "String", yes), ("make_undefined", no, make, "Vector{String}", yes),
                              ("make_typed", no, make, "Vector{Float64}", yes),
                              # The text of one text is this text, and the text of no value is a part of the program.
                              ("join_one", yes, no), ("join_none", yes, no), ("name_parts", yes, no), ("get_last", yes, yes),
                              # The run gives a field in a box only when the place of the result needs one.
                              ("read_size", yes, yes), ("read_name", yes, no), ("read_value", no, box, "Int", no),
                              # A `Small` in the place of an open type lies in a box already.
                              ("read_next", yes, no),
                              ("write_tags!", yes, yes), ("write_size!", no, box, "Int", yes),
                              ("read_known", yes, no), ("read_part", no, make, "getfield", no), ("find_part", no, make, "getfield", no))
        @test (name, read_memory(name)) == (name, memory)
    end
end

@testset "a method keeps nothing when nothing new holds an object of an argument after a call" begin
    source = """
        const LIBC = "libc.so.6"
        const LIBC_strlen_is_pure = true
        mutable struct Group
            name::String
            items::Vector{Int}
            other::Vector{Int}
        end
        mutable struct Cell
            next::Any
        end
        function add_total!(totals::Vector{Int}, items::Vector{Int})
            push!(totals, length(items))
            return nothing
        end
        function add_group!(groups::Vector{Vector{Int}}, group::Vector{Int})
            push!(groups, group)
            return nothing
        end
        function add_through!(groups::Vector{Vector{Int}}, group::Vector{Int})
            add_group!(groups, group)
            return nothing
        end
        function add_copy!(groups::Vector{Vector{Int}}, group::Vector{Int})
            push!(groups, copy(group))
            return nothing
        end
        function add_first!(groups::Vector{Vector{Int}}, others::Vector{Vector{Int}})
            push!(groups, others[1])
            return nothing
        end
        function set_name!(group::Group, name::String)
            group.name = name
            return nothing
        end
        function swap!(group::Group, name::String)
            items = group.items
            group.items = group.other
            group.other = items
            return nothing
        end
        function call_swap!(group::Group, name::String)
            swap!(group, name)
            return nothing
        end
        function get_items(group::Group, name::String)
            return group.items
        end
        function get_name(group::Group, name::String)
            return name
        end
        function wrap(group::Group, name::String)
            return [name]
        end
        function count_name(group::Group, name::String)
            wrapped = [name, group.name]
            return length(wrapped)
        end
        function read_bytes!(group::Group, name::String)
            ccall((:read, LIBC), Int, (Int32, Ptr{Int}, Int), Int32(0), group.items, 8)
            return nothing
        end
        function count_bytes(group::Group, name::String)
            return ccall((:strlen, LIBC), Int, (Ptr{UInt8},), name)
        end
        function put_cell!(cell::Cell, value::Vector{Int})
            inner = Cell(nothing)
            cell.next = inner
            inner.next = value
            return nothing
        end
        function put_through!(cell::Cell, value::Vector{Int})
            put_cell!(cell, value)
            return nothing
        end
        function get_through(cell::Cell, value::Vector{Int})
            own = Cell(nothing)
            put_cell!(own, value)
            inner = own.next
            if inner isa Cell
                return inner.next
            end
            return nothing
        end
        function add_cell!(cells::Vector{Cell}, count::Int)::Cell
            cell = Cell(nothing)
            push!(cells, cell)
            return cell
        end
        function link_new!(cells::Vector{Cell}, value::Vector{Int})
            cell = add_cell!(cells, 1)
            cell.next = value
            return nothing
        end
        function add_each!(groups::Vector{Vector{Int}}, group::Vector{Int}, count::Int)::Int
            if count == 0
                push!(groups, group)
                return 0
            end
            return add_each!(groups, group, count - 1)
        end
        """
    program = ask_about(source)
    yes, no = Compiler.FACT_YES, Compiler.FACT_NO
    "The fact of the method of a name, the objects that its result can be or hold, who keeps what, and the kind of the step that is its cause."
    function read_keep(name)
        slot = only(slot for slot in get_slots(program) if startswith(slot, "$name("))
        answer = get_answer(program, Compiler.ASK_KEEPS_NOTHING, slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_KEEPS_NOTHING])
        keepers = Compiler.read_fact_keepers(answer)
        return Compiler.read_fact_value(answer), Compiler.read_fact_result_objects(answer), [keepers[index] => keepers[index + 1] for index in 1:2:length(keepers)], cause.kind
    end
    first, second, first_parts, second_parts, new_values = 1, 2, 1 << 31, 1 << 32, 1 << 62
    keeper_c = Compiler.KEEPER_C
    store, call, result, keep = Compiler.STEP_STORE, Compiler.STEP_CALL, Compiler.STEP_RETURN, Compiler.STEP_KEEP
    @test read_keep("add_total!") == (yes, 0, [], 0)
    @test read_keep("add_group!") == (no, 0, [1 => second], store)
    @test read_keep("add_through!") == (no, 0, [1 => second], call)
    # A copy is a new value, and it holds nothing of the array.
    @test read_keep("add_copy!") == (yes, 0, [1 => new_values], 0)
    @test read_keep("add_first!") == (no, 0, [1 => second_parts], store)
    @test read_keep("set_name!") == (no, 0, [1 => second], store)
    # An argument that keeps its own parts keeps nothing new.
    @test read_keep("swap!") == read_keep("call_swap!") == (yes, 0, [1 => first_parts], 0)
    @test read_keep("get_items") == (no, first_parts, [], result)
    @test read_keep("get_name") == read_keep("wrap") == (no, second, [], result)
    @test read_keep("count_name") == (yes, 0, [], 0)
    # C can keep the address of an array, unless the program says that the function is pure.
    @test read_keep("read_bytes!") == (no, 0, [keeper_c => first_parts], keep)
    @test read_keep("count_bytes") == (yes, 0, [], 0)
    # The new value in the first argument holds the second one, also when the method puts it there later.
    @test read_keep("put_cell!") == (no, 0, [1 => second | new_values], store)
    @test read_keep("put_through!") == (no, 0, [1 => second | new_values], call)
    @test read_keep("get_through") == (no, second, [], result)
    # The first argument holds the result of the call, so it holds what goes into this result later.
    @test read_keep("link_new!") == (no, 0, [1 => second | new_values], call)
    # A cycle of calls has the facts of its methods together.
    @test read_keep("add_each!") == (no, 0, [1 => second], store)
end

# Each method of this text has the answer about its result in the test below.
const FRESH_RESULTS = """
    const LIBC = "libc.so.6"
    const NAME = "constant"
    mutable struct Item
        name::String
        next::Any
    end
    mutable struct List
        items::Vector{Item}
    end
    struct Both
        items::Vector{Int}
        name::String
    end
    struct Nobody
    end
    abstract type Action end
    struct Push <: Action
        list::List
    end
    struct Skip <: Action
        list::List
    end
    function act!(action::Push, item::Item)
        push!(action.list.items, item)
        return nothing
    end
    function act!(action::Skip, item::Item)
        return nothing
    end
    function act_only!(action::Action, item::Item)
        declares(reads_only)
        act!(action, item)
        return nothing
    end
    function make_array(count::Int)::Vector{Int}
        return [count, 2]
    end
    function copy_items(items::Vector{Item})::Vector{Item}
        return copy(items)
    end
    function make_item(name::String)::Item
        return Item(name, nothing)
    end
    function call_make(name::String)::Item
        item = make_item(name)
        return item
    end
    function make_text(bytes::Vector{UInt8})::String
        return String(copy(bytes))
    end
    function count_items(items::Vector{Item})::Int
        return length(items)
    end
    function make_or_nothing(count::Int)::Union{Item,Nothing}
        if count > 0
            return Item("a", nothing)
        end
        return nothing
    end
    function make_and_drop(name::String)::Item
        list = List(Item[])
        item = make_item(name)
        push!(list.items, item)
        return item
    end
    function take_part(name::String)::Vector{Item}
        list = List([make_item(name)])
        return list.items
    end
    function take_last(name::String)::Item
        items = [make_item(name)]
        return pop!(items)
    end
    function make_box(count::Int)::Any
        return count
    end
    function make_tuple(items::Vector{Int})::Tuple{Vector{Int},Int}
        return (copy(items), length(items))
    end
    function make_empty(count::Int)::Tuple{Any,Bool}
        return (nothing, true)
    end
    function make_deep(count::Int)::Tuple{Tuple{Vector{Int},Int},Vector{Int}}
        return (([count], 1), [count])
    end
    function call_tuple(items::Vector{Int})::Vector{Int}
        pair = make_tuple(items)
        return pair[1]
    end
    function pass_tuple(items::Vector{Int})::Tuple{Vector{Int},Int}
        pair = make_tuple(items)
        return pair
    end
    function make_both(bytes::Vector{UInt8})::Both
        return Both([1], make_text(bytes))
    end
    function make_again(count::Int)::Vector{Int}
        if count == 0
            return [count]
        end
        return make_again(count - 1)
    end
    function choose_new(items::Vector{Int})::Vector{Int}
        inner = [1]
        outer = [inner]
        if length(items) > 0
            return inner
        end
        return outer[1]
    end
    function make_reader(items::Vector{Int})::Function
        own = copy(items)
        return () -> length(own)
    end
    function make_exact_reader(items::Vector{Int})
        own = copy(items)
        return () -> length(own)
    end

    function give_argument(item::Item)::Item
        return item
    end
    function give_part(list::List)::Vector{Item}
        return list.items
    end
    function give_text(count::Int)::String
        return "written"
    end
    function give_constant(count::Int)::String
        return NAME
    end
    function choose_text(bytes::Vector{UInt8})::String
        text = "none"
        if length(bytes) > 0
            text = String(copy(bytes))
        end
        return text
    end
    function call_text(count::Int)::String
        return give_text(count)
    end
    function add_item!(list::List, name::String)::Item
        item = make_item(name)
        push!(list.items, item)
        return item
    end
    function put_item!(list::List, item::Item)
        push!(list.items, item)
        return nothing
    end
    function add_through!(list::List, name::String)::Item
        item = make_item(name)
        put_item!(list, item)
        return item
    end
    function give_through(list::List)::Vector{Item}
        return give_part(list)
    end
    function read_bytes(count::Int)::Vector{Int}
        bytes = [0]
        ccall((:read, LIBC), Int, (Int32, Ptr{Int}, Int), Int32(0), bytes, 8)
        return bytes
    end
    function share_box!(values::Vector{Any}, count::Int)::Any
        cell = nothing
        if count > 0
            cell = count
        end
        push!(values, cell)
        return cell
    end
    # A value without data has no box of its own, so nothing is shared here.
    function share_nobody!(values::Vector{Any}, count::Int)::Any
        cell = nothing
        if count > 0
            cell = Nobody()
        end
        push!(values, cell)
        return cell
    end
    function choose_part!(values::Vector{Any}, index::Int)::Any
        pair = (1, 2.5)
        value = pair[index]
        push!(values, value)
        return value
    end
    function give_reader(items::Vector{Int})
        return () -> length(items)
    end
    mutable struct Wide
        pair::Tuple{Int,Any}
    end
    function make_numbers(count::Int)::Tuple{Int,Int}
        return (count, count)
    end
    function share_part!(values::Vector{Any}, count::Int)::Any
        wide = Wide(make_numbers(count))
        push!(values, wide.pair[2])
        return wide.pair[2]
    end
    function share_pass!(values::Vector{Any}, count::Int)::Any
        last = nothing
        for index in 1:count
            if index > 3
                index = nothing
            end
            push!(values, index)
            last = index
        end
        return last
    end
    function remember!(references::Vector{WeakRef}, name::String)::Item
        item = make_item(name)
        push!(references, WeakRef(item))
        return item
    end
    function pair_argument(items::Vector{Int})::Tuple{Vector{Int},Int}
        return (items, 1)
    end
    function change_pair!(items::Vector{Int})
        pair = pair_argument(items)
        push!(pair[1], 5)
        return nothing
    end
    function pair_text(count::Int)::Tuple{String,Int}
        return ("written", count)
    end
    function give_two(count::Int)::Tuple{Vector{Int},Vector{Vector{Int}}}
        inner = [count]
        outer = [inner]
        return (inner, outer)
    end
    function push_pair!(pairs::Vector{Tuple{Vector{Int},Int}}, count::Int)::Tuple{Vector{Int},Int}
        pair = ([count], count)
        push!(pairs, pair)
        return pair
    end
    function share_variable!(list::List, name::String)::Item
        item = make_item(name)
        put = () -> push!(list.items, item)
        put()
        return item
    end

    function make_chain(count::Int)::Item
        item = Item("a", nothing)
        for index in 1:count
            item = Item("b", item)
        end
        return item
    end
    function make_circle(name::String)::Item
        item = make_item(name)
        item.next = item
        return item
    end
    function give_twice(count::Int)::Tuple{Vector{Int},Vector{Int}}
        items = [count]
        return (items, items)
    end
    function make_lists(count::Int)::Vector{Vector{Int}}
        inner = [count]
        return [inner, inner]
    end
    function take_first(count::Int)::Vector{Int}
        return make_lists(count)[1]
    end
    function call_twice(count::Int)::Tuple{Vector{Int},Vector{Int}}
        return give_twice(count)
    end
    struct Box
        action::Action
    end
    function act_box!(box::Box, item::Item)
        declares(reads_only)
        act!(box.action, item)
        return nothing
    end
    function trust_box!(box::Box, name::String)::Item
        item = make_item(name)
        act_box!(box, item)
        return item
    end
    function trust!(action::Action, name::String)::Item
        item = make_item(name)
        act_only!(action, item)
        return item
    end
    function catch_error(items::Vector{Int})::Any
        try
            pop!(items)
        catch exception
            return exception
        end
        return nothing
    end
    """

@testset "a result is fresh when each object that it gives is new, and when nothing else holds one of them" begin
    program = ask_about(FRESH_RESULTS)
    @test find_errors(program) == []
    yes, no, unknown = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN
    "The fact of the method of a name, and the kind of the step that is its cause with the method that it calls."
    function read_fresh(name)
        slot = only(slot for slot in list_all_methods(program) if startswith(slot, "$name("))
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        value = Compiler.read_fact_value(get_answer(program, Compiler.ASK_FRESH_RESULT, slot))
        value == summary.values[Compiler.FACT_FRESH_RESULT] || error("the summary and the question differ for $slot")
        value == yes && return yes
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_FRESH_RESULT])
        return value, cause.kind, cause.kind == Compiler.STEP_CALL ? first(split(program.names.texts[cause.name], '(')) : ""
    end
    for name in ("make_array", "copy_items", "make_item", "call_make", "make_text", "count_items", "make_or_nothing", "make_and_drop", "take_part", "take_last", "make_box",
                 "make_tuple", "make_empty", "make_deep", "call_tuple", "pass_tuple", "make_both", "make_again", "choose_new", "make_reader", "make_exact_reader", "make_lists",
                 "share_nobody!")
        @test (name, read_fresh(name)) == (name, yes)
    end
    # A change of the array in the tuple is one of the argument.
    @test Compiler.read_fact_value(get_answer(program, Compiler.ASK_READS_ONLY, "change_pair!(Vector{Int})")) == no
    give, store, hold, call, keep = Compiler.STEP_RETURN, Compiler.STEP_STORE, Compiler.STEP_HOLD, Compiler.STEP_CALL, Compiler.STEP_KEEP
    for (name, cause...) in (("give_argument", give, ""), ("give_part", give, ""), ("give_text", give, ""), ("give_constant", give, ""), ("choose_text", give, ""),
                             ("call_text", call, "give_text"), ("add_item!", store, ""), ("add_through!", call, "put_item!"), ("give_through", give, ""),
                             ("read_bytes", keep, ""), ("share_box!", store, ""), ("choose_part!", give, ""), ("give_reader", give, ""), ("share_part!", store, ""),
                             ("share_pass!", store, ""), ("remember!", hold, ""), ("pair_argument", give, ""), ("pair_text", give, ""),
                             ("give_two", hold, ""), ("push_pair!", store, ""), ("share_variable!", call, "Closure {1, share_variable!"),
                             # The steps do not follow a thrown value, so a caught exception can be each object of the method.
                             ("catch_error", give, ""))
        @test (name, read_fresh(name)) == (name, (no, cause...))
    end
    for (name, cause...) in (("make_chain", give, ""), ("make_circle", give, ""), ("give_twice", hold, ""), ("take_first", give, ""), ("call_twice", call, "give_twice"),
                             # A wrong declaration must not break the memory, so the fact does not trust it.
                             ("trust!", call, "select act_only!"), ("trust_box!", call, "act_box!"))
        @test (name, read_fresh(name)) == (name, (unknown, cause...))
    end
end

# A summary has 63 objects at most. All values after them share the last one, so the compiler can not tell them apart, and its answer must stay careful.
@testset "a method that makes more values than a summary has objects gets a careful answer about its result" begin
    lines = join("items$index = [count]\n" for index in 1:70)
    program = ask_about("""
        function make_first(count::Int)::Vector{Int}
            $(lines)return items1
        end
        function make_last(count::Int)::Vector{Int}
            $(lines)return items70
        end
        function share_other!(lists::Vector{Vector{Int}}, count::Int)::Vector{Int}
            $(lines)push!(lists, items69)
            return items70
        end
        """)
    read_fresh(slot) = Compiler.read_fact_value(get_answer(program, Compiler.ASK_FRESH_RESULT, slot))
    @test read_fresh("make_first(Int)") == read_fresh("make_last(Int)") == Compiler.FACT_YES
    @test read_fresh("share_other!(Vector{Vector{Int}}, Int)") == Compiler.FACT_NO
end

@testset "a closure takes memory for a box, and what it puts into a box stays with the method that made the box" begin
    source = """
        mutable struct Holder
            values::Vector{Int}
            action::Function
        end
        struct Plain
        end
        function call_known(values::Vector{Int}, others::Vector{Int})
            read = (index::Int) -> values[index]
            return read(1)
        end
        function count_shared(values::Vector{Int}, others::Vector{Int})
            count = 0
            step = () -> begin
                count = count + 1
            end
            step()
            return count
        end
        function call_named(values::Vector{Int}, others::Vector{Int})
            action = count_plain
            return action(values, others)
        end
        function count_plain(values::Vector{Int}, others::Vector{Int})
            return count_any(Plain())
        end
        function count_any(value)
            return 1
        end
        function call_open(action::Function, others::Vector{Int})
            action()
            return 1
        end
        function call_open_with(action::Function, others::Vector{Int})
            action(length(others))
            return 1
        end
        function call_wide(values::Vector{Int}, others::Vector{Int})
            is_number = (value::Union{Int, Nothing}) -> value isa Int
            return is_number(length(others))
        end
        function call_with_number(values::Vector{Int}, others::Vector{Int})
            is_number = (value::Union{Int, Nothing}) -> value isa Int
            return is_number(3)
        end
        function make_reader(values::Vector{Int}, others::Vector{Int})
            return () -> values
        end
        function put_reader!(holder::Holder, others::Vector{Int})
            holder.action = () -> others
            return 1
        end
        function put_plain!(holder::Holder, others::Vector{Int})
            holder.action = () -> 1
            return 1
        end
        function put_in_box(values::Vector{Int}, others::Vector{Int})
            list = values
            put = (items::Vector{Int}) -> begin
                list = items
            end
            put(others)
            return length(list)
        end
        function get_from_box(values::Vector{Int}, others::Vector{Int})
            list = Int[]
            put = (items::Vector{Int}) -> begin
                list = items
            end
            put(others)
            return list
        end
        function put_through_box!(holder::Holder, others::Vector{Int})
            list = Int[]
            put = (items::Vector{Int}) -> begin
                list = items
            end
            put(others)
            holder.values = list
            return 1
        end
        function put_by_closure!(holder::Holder, others::Vector{Int})
            function put()
                holder.values = others
            end
            put()
            return 1
        end
        """
    program = ask_about(source)
    @test find_errors(program) == []
    yes, no, unknown, box, call = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN, Compiler.STEP_MAKE_BOX, Compiler.STEP_CALL
    find_slot(name) = only(slot for slot in list_all_methods(program) if startswith(slot, "$name("))
    function read_make(name)
        slot = find_slot(name)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        summary.values[Compiler.FACT_MAKES_NOTHING] == yes && return yes
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_MAKES_NOTHING])
        return summary.values[Compiler.FACT_MAKES_NOTHING], cause.kind, Compiler.get_text(program.names, cause.name)
    end
    # A closure is a part of its place, and a value without data is a constant.
    for name in ("call_known", "call_named", "call_with_number", "count_plain", "make_reader", "put_plain!", "put_by_closure!")
        @test (name, read_make(name)) == (name, yes)
    end
    @test read_make("count_shared") == (no, Compiler.STEP_MAKE, "Shared {Int}")
    @test read_make("call_open") == (unknown, call, Compiler.OPEN_CALL_SLOT)
    @test read_make("call_open_with") == read_make("call_wide") == (no, box, "Int")
    @test read_make("put_reader!") == (no, box, "Closure {1, put_reader!(Holder, Vector{Int})}")
    @test Compiler.describe_make(program.names, Compiler.STEP_MAKE, Compiler.get_number!(program.names, "Shared {Int}")) ==
          "makes the box of a variable of the type `Int`, which a closure shares"
    "The fact, what the result can be or hold, and the arguments that keep an object of the second argument."
    function read_keep(name)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, find_slot(name)))
        return summary.values[Compiler.FACT_KEEPS_NOTHING], summary.given, summary.held, [keeper for (keeper, kept) in zip(summary.keepers, summary.kept_objects) if kept & 2 != 0]
    end
    for name in ("call_known", "count_shared", "call_wide", "put_plain!", "put_in_box")
        @test (name, read_keep(name)) == (name, (yes, 0, 0, []))
    end
    @test read_keep("call_open") == (unknown, 0, 0, [])
    @test read_keep("make_reader") == (no, 0, 1, [])
    @test read_keep("put_reader!") == read_keep("put_through_box!") == (no, 0, 0, [1])
    @test read_keep("get_from_box") == (no, 2, 2, [])
    # The objects that a closure holds are one object of its summary, so the parts of the holder count too.
    @test read_keep("put_by_closure!") == (no, 0, 0, [1, 32])
end

@testset "an object in a tuple is a part of it, and a value that is taken apart gives its objects to the variables" begin
    source = """
        mutable struct Counter
            total::Int
        end
        struct Both
            first::Counter
            second::Counter
        end
        function swap(first::Counter, second::Counter)
            return (second, first)
        end
        function make_both(first::Counter, second::Counter)
            return Both(second, first)
        end
        function count_both(first::Counter, second::Counter)
            pair = (first.total, second.total)
            count, other = pair
            return (count + other, count)
        end
        function change_part!(first::Counter, second::Counter)
            pair = (first, 1)
            pair[1].total = 2
            return nothing
        end
        function change_taken!(first::Counter, second::Counter)
            taken, _ = swap(first, second)
            taken.total = 2
            return nothing
        end
        function change_field_taken!(first::Counter, second::Counter)
            taken = make_both(first, second).first
            taken.total = 2
            return nothing
        end
        function change_swapped!(first::Counter, second::Counter)
            first, second = second, first
            first.total = 2
            return nothing
        end
        function change_named!(first::Counter, second::Counter)
            taken, number = (second, 1)
            taken.total = number
            return nothing
        end
        function change_each!(pairs::Vector{Tuple{Counter,Int}}, second::Counter)
            for (counter, number) in pairs
                counter.total = number
            end
            return nothing
        end
        function change_field!(first::Counter, second::Counter)
            count, first.total = (1, 2)
            return count
        end
        function change_new!(first::Counter, second::Counter)
            pair = (Counter(1), first.total)
            pair[1].total = pair[2]
            return pair
        end
        """
    program = ask_about(source)
    read_summary(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    both = "(Counter, Counter)"
    first, second = 1, 2
    # The result holds the two objects of the arguments, and is none of them, as with a struct in place of the tuple.
    summary, with_struct = read_summary("swap$both"), read_summary("make_both$both")
    @test (summary.is_known, summary.changed, summary.given, summary.held & (first | second)) == (true, 0, 0, first | second)
    @test (summary.given, summary.held, summary.values) == (with_struct.given, with_struct.held, with_struct.values)
    # A tuple of numbers holds no object.
    summary = read_summary("count_both$both")
    @test (summary.is_known, summary.changed, summary.given, summary.held, summary.values) == (true, 0, 0, 0, fill(Compiler.FACT_YES, Compiler.FACT_COUNT))
    read_changed(slot) = (summary = read_summary(slot); (summary.is_known, summary.changed, summary.fields))
    @test read_changed("change_part!$both") == (true, first, ["Counter.total"])
    @test read_changed("change_named!$both") == (true, second, ["Counter.total"])
    @test read_changed("change_field!$both") == (true, first, ["Counter.total"])
    # The steps of a method have no order, so the object that a part can be is each object that the tuple holds.
    @test read_changed("change_swapped!$both") == (true, first | second, ["Counter.total"])
    @test read_changed("change_taken!$both") == read_changed("change_field_taken!$both")
    @test read_changed("change_taken!$both")[2] & (first | second) == first | second
    @test read_changed("change_each!(Vector{Tuple{Counter,Int}}, Counter)") == (true, first << 31, ["Counter.total"])
    # A write into an object that the method made is no change.
    @test read_changed("change_new!$both") == (true, 0, [])
end

@testset "the exception of a `catch` can be each object that its method reaches" begin
    source = """
        mutable struct Counter
            total::Int
        end
        struct Refused <: Exception
            counter::Counter
        end
        function refuse(counter::Counter)
            throw(Refused(counter))
        end
        function sum_caught(counter::Counter, values::Vector{Int})
            sum = 0
            try
                refuse(counter)
            catch
                sum = 1
            finally
                sum = sum + values[1]
            end
            return sum
        end
        function keep_caught(counter::Counter, values::Vector{Int})
            try
                refuse(counter)
            catch exception
                return exception
            end
            return nothing
        end
        function change_caught!(counter::Counter, values::Vector{Int})
            try
                refuse(counter)
            catch exception
                if exception isa Refused
                    exception.counter.total = 1
                end
            end
            return nothing
        end
        function change_after!(counter::Counter, values::Vector{Int})
            try
                refuse(counter)
            finally
                values[1] = 2
            end
            return nothing
        end
        """
    program = ask_about(source)
    read_summary(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    both = "(Counter, Vector{Int})"
    counter, values = 1, 2
    all = (counter | values) | (counter | values) << 31
    # A throw changes nothing, so a method that throws an object of its argument only reads.
    summary = read_summary("refuse(Counter)")
    @test (summary.is_known, summary.changed, summary.values[1:4]) == (true, 0, [Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES])
    summary = read_summary("sum_caught$both")
    @test (summary.is_known, summary.changed, summary.given, summary.held, summary.values[1:4]) == (true, 0, 0, 0, [Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES])
    # The result is the exception, which can be or hold each object of an argument. The method still changes nothing.
    summary = read_summary("keep_caught$both")
    @test (summary.is_known, summary.changed, summary.given, summary.held, summary.values[1:4]) == (true, 0, all, all, [Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES])
    # A write into the exception can change each argument. A struct and an array of numbers have no parts that can change.
    summary = read_summary("change_caught!$both")
    @test (summary.is_known, summary.changed, summary.fields, summary.values[1:4]) == (true, counter | values, ["Counter.total"], [Compiler.FACT_NO, Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES])
    summary = read_summary("change_after!$both")
    @test (summary.changed, summary.array_changed, summary.values[1:4]) == (values, values, [Compiler.FACT_NO, Compiler.FACT_YES, Compiler.FACT_YES, Compiler.FACT_YES])
    # For the rule of a declaration, the exception is a new value: the compiler can not say more, and the run of level 2 checks it.
    head = "function change_caught!(counter::Counter, values::Vector{Int})\n"
    program = ask_about(replace(source, head => "$head    declares(reads_only)\n"))
    answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, "change_caught!$both"))
    @test answer.error_messages == []
    summary = read_summary("change_caught!$both")
    @test (summary.changed, summary.values[Compiler.FACT_READS_ONLY]) == (0, Compiler.FACT_DECLARED_YES)
end

@testset "the types of the exceptions that can leave a method" begin
    # Each function has the types that the compiler finds, and the kind of the first step that throws.
    step_throw, step_call, step_rethrow = Compiler.STEP_THROW, Compiler.STEP_CALL, Compiler.STEP_RETHROW
    cases = [("read(values::Vector{Int}, i::Int)", "values[i]", ["BoundsError"], step_throw),
             ("read_text(text::String, i::Int)", "Int(text[i])", ["Base.InvalidCharError{Char}", "BoundsError", "StringIndexError"], step_throw),
             ("read_byte(text::String, i::Int)", "Int(codeunit(text, i))", ["BoundsError"], step_throw),
             ("take!(values::Vector{Int})", "pop!(values)", ["ArgumentError"], step_throw),
             ("take_first!(values::Vector{Int})", "popfirst!(values)", ["ArgumentError"], step_throw),
             ("take_name!(names::Vector{String})", "popfirst!(names)", ["ArgumentError", "UndefRefError"], step_throw),
             ("divide(a::Int, b::Int)", "div(a, b) + rem(a, b)", ["DivideError"], step_throw),
             # A written divisor throws only for 0, and for -1 with the smallest number.
             ("halve(a::Int)", "div(a, 2) + rem(a, -1)", String[], 0),
             ("negate(a::Int)", "div(a, -1)", ["DivideError"], step_throw),
             ("narrow(a::Int)", "UInt8(a)", ["InexactError"], step_throw),
             ("widen(a::UInt8)", "Int(a) + Int(UInt16(a))", String[], 0),
             ("truncate(a::Float64)", "Int(a) + round(Int, a)", ["InexactError"], step_throw),
             ("make_float(a::Int)", "Float64(a) + round(1.5)", String[], 0),
             ("find_root(a::Float64)", "sqrt(a)", ["DomainError"], step_throw),
             ("raise(a::Int, n::Int)", "a^n", ["DomainError"], step_throw),
             ("square(a::Int, b::Float64, n::Int)", "a^2 + a^5 + round(Int, 1.0 * (b^n))", ["InexactError"], step_throw),
             ("make_character(a::UInt32)", "Char(a)", ["Base.CodePointError{UInt32}"], step_throw),
             ("make_small_character(a::UInt8)", "Char(a)", String[], 0),
             ("read_number(a::Char)", "UInt32(a)", ["Base.InvalidCharError{Char}"], step_throw),
             ("make_symbol(text::String)", "Symbol(text)", ["ArgumentError"], step_throw),
             ("call_outside()", "Int(ccall((:getppid, LIBC), Cint, ()))", ["ErrorException"], step_throw),
             # The checker knows that a tuple has a part with a written number.
             ("read_second(pair::Tuple{Int,Int})", "pair[2]", String[], 0),
             ("read_part(pair::Tuple{Int,Int}, i::Int)", "pair[i]", ["BoundsError"], step_throw),
             ("read_width(size::@NamedTuple{width::Int,height::Int})", "size.width + size[2]", String[], 0),
             ("read_named_part(size::@NamedTuple{width::Int,height::Int}, i::Int)", "size[i]", ["BoundsError"], step_throw),
             ("read_height(size::@NamedTuple{width::Int,height::Int})", "getfield(size, :height)", String[], 0),
             # The run finds the part, and Julia throws for a name that no part has.
             ("read_chosen_part(size::@NamedTuple{width::Int,height::Int}, name::Symbol)", "getfield(size, name)", ["FieldError"], step_throw),
             ("read_option(options::NamedTuple)", "options.width === 1", ["FieldError"], step_throw),
             # `typeof` of a value that can be a tuple has no result yet when the type of the tuple is open.
             ("is_number(value)", "typeof(value) === Int", ["ErrorException"], step_throw),
             ("is_box(kind::Kind)", "typeof(kind) === Box", String[], 0),
             ("select(kind::Kind)", "describe(kind)", ["Any"], step_call),
             # A caller has the types of the method that it calls.
             ("read_twice(values::Vector{Int}, i::Int)", "div(read(values, i), i)", ["BoundsError", "DivideError"], step_call),
             # The `requires` is a fault of the caller, and an exception of its condition is one too.
             ("use_first(values::Vector{Int})", "find_first(values)", ["BoundsError", "ConditionError"], step_call),
             ("use_limit(a::Int)", "limit(a)", ["ConditionError", "DivideError"], step_call)]
    blocks = [("refuse(a::Int)", " error(\"no\")", ["ErrorException"], step_throw),
              ("refuse_own(a::Int)", " throw(NotFound(a))", ["NotFound"], step_throw),
              ("refuse_kind(kind::Kind)", " throw(kind)", ["Kind"], step_throw),
              ("find_first(values::Vector{Int})", " requires(values[1] > 0)\n return 1", String[], 0),
              ("limit(a::Int)", " provides(result -> div(10, result) > 0)\n return a", ["ConditionError", "DivideError"], step_throw),
              ("count_down(a::Int)", " while a > 0\n  declares(ends, measure = div(a, a))\n  a = a - 1\n end\n return a", ["DivideError"], step_throw),
              ("walk(a::Int)::Int", " declares(ends, measure = div(10, a))\n if a > 0\n  return walk(a - 1)\n end\n return 0", ["DivideError"], step_call),
              ("write!(values::Vector{Int}, i::Int)", " values[i] = 1\n return 0", ["BoundsError"], step_throw),
              # An array can have fewer elements than the left side has places, and a tuple can not.
              ("add_pair(pair::Tuple{Int,Int})", " a, b = pair\n return a + b", String[], 0),
              ("add_two(values::Vector{Int})", " a, b = values\n return a + b", ["BoundsError"], step_throw),
              ("add_pairs(pairs::Vector{Tuple{Int,Int}})", " total = 0\n for (a, b) in pairs\n  total = total + a * b\n end\n return total", String[], 0),
              ("add_rows(rows::Vector{Vector{Int}})", " total = 0\n for (a, b) in rows\n  total = total + a * b\n end\n return total", ["BoundsError", "UndefRefError"], step_throw),
              # A `catch` takes each exception of its `try`, and none of its own block.
              ("catch_all(values::Vector{Int})", " try\n  return pop!(values) + read(values, 1)\n catch\n  return 0\n end", String[], 0),
              ("catch_and_divide(a::Int)", " try\n  return div(1, a)\n catch\n  return Int(UInt8(a))\n end", ["InexactError"], step_throw),
              ("throw_again(values::Vector{Int})", " try\n  return pop!(values)\n catch\n  rethrow()\n end", ["ArgumentError"], step_rethrow),
              ("throw_caught(values::Vector{Int})", " try\n  return pop!(values)\n catch exception\n  throw(exception)\n end", ["Any"], step_throw),
              # `rethrow()` throws what the `try` of its own `catch` threw, and an outer `try` takes it.
              ("catch_inner(values::Vector{Int}, a::Int)",
               " try\n  try\n   return div(1, a)\n  catch\n   rethrow()\n  end\n catch\n  return values[1]\n end", ["BoundsError"], step_throw),
              ("catch_outer(values::Vector{Int}, a::Int)",
               " try\n  return div(1, a)\n catch\n  try\n   return pop!(values)\n  catch\n   a = 0\n  end\n  rethrow()\n end", ["DivideError"], step_rethrow),
              ("finish(values::Vector{Int}, a::Int)", " try\n  return div(1, a)\n finally\n  push!(values, Int(UInt8(a)))\n end", ["DivideError", "InexactError"], step_throw),
              # The methods of a cycle of calls have one list.
              ("even(a::Int, values::Vector{Int})::Int", " if a == 0\n  return values[1]\n end\n return odd(a - 1, values)", ["BoundsError", "DivideError"], step_throw),
              ("odd(a::Int, values::Vector{Int})::Int", " return even(div(a, values[1]), values)", ["BoundsError", "DivideError"], step_throw)]
    source = """
        const LIBC = "libc.so.6"
        abstract type Kind end
        struct Box <: Kind
            size::Int
        end
        struct Circle <: Kind
            size::Int
        end
        struct NotFound <: Exception
            place::Int
        end
        function describe(kind::Box)
            return 1
        end
        function describe(kind::Circle)
            return 2
        end
        """ * join("function $head\n return $value\nend\n" for (head, value) in cases) * join("function $head\n$body\nend\n" for (head, body) in blocks)
    program = ask_about(source)
    slots = Dict(first(split(slot, '(')) => slot for slot in program.names.texts if endswith(slot, ')') && !startswith(slot, "select ") && !startswith(slot, "ccall"))
    for (head, _, types, kind) in [cases; blocks]
        slot = slots[first(split(head, '('))]
        answer = Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot))
        @test answer.error_messages == []
        fact = get_answer(program, Compiler.ASK_THROWS_NOTHING, slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_THROWS_NOTHING])
        @test (slot, Compiler.read_fact_value(fact), Compiler.read_fact_types(fact), cause.kind) ==
              (slot, isempty(types) ? Compiler.FACT_YES : Compiler.FACT_UNKNOWN, types, kind)
    end
    # A declaration counts where the compiler finds a type that it does not have. Then each caller gets the types of the declaration.
    "The value and the types of the fact for a method and for a caller of it, when the method has a declaration."
    function declare(name, declaration, caller)
        slot = slots[name]
        number = Compiler.get_number!(program.names, slot)
        text = get_answer(program, Compiler.ASK_SOURCE, slot)
        Compiler.set_definition!(program, number, replace(text, "\n return" => "\n declares($declaration)\n return"; count = 1))
        Compiler.update_program!(program)
        facts = [get_answer(program, Compiler.ASK_THROWS_NOTHING, slots[other]) for other in (name, caller)]
        Compiler.set_definition!(program, number, text)
        Compiler.update_program!(program)
        return [(Compiler.read_fact_value(fact), Compiler.read_fact_types(fact)) for fact in facts]
    end
    yes, unknown, declared_yes, declared_no = Compiler.FACT_YES, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES, Compiler.FACT_DECLARED_NO
    @test declare("read", "throws_nothing", "read_twice") == [(declared_yes, []), (unknown, ["DivideError"])]
    @test declare("read", "throws, NotFound", "read_twice") == [(declared_no, ["NotFound"]), (unknown, ["DivideError", "NotFound"])]
    @test declare("read", "throws, Exception", "read_twice") == [(unknown, ["BoundsError"]), (unknown, ["BoundsError", "DivideError"])]
    @test declare("select", "throws, NotFound, BoundsError", "select") == fill((declared_no, ["BoundsError", "NotFound"]), 2)
    # In a cycle of calls, the declaration of one method takes the type from each method of the cycle, but not what another method throws itself.
    @test declare("odd", "throws_nothing", "even") == [(declared_yes, []), (unknown, ["BoundsError"])]
    # A broken `provides` is a fault of the method, so the declaration is about it too. A broken `requires` is a fault of the caller, so the
    # declaration says nothing about it.
    @test declare("limit", "throws_nothing", "use_limit") == [(declared_yes, []), (yes, [])]
    @test declare("find_first", "throws_nothing", "use_first") == [(yes, []), (unknown, ["BoundsError", "ConditionError"])]
    # The exceptions before the body are a list of their own.
    read_start(name) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slots[name])).start_thrown
    @test (read_start("find_first"), read_start("limit"), read_start("walk")) == (["BoundsError", "ConditionError"], [], ["DivideError"])
end

@testset "a call of a struct without the braces of its type parameters has the facts of the call with them" begin
    source = """
        struct Box{T}
            value::T
        end
        mutable struct Holder{T}
            value::T
        end
        struct Pair{A,B}
            first::A
            second::B
        end
        const Other = Box
        mutable struct Counter
            count::Int
        end
        """
    # Each call without braces, the same call with them, the objects that the result holds, and the bytes of the call.
    calls = [("Box(counter)", "Box{Counter}(counter)", 1, 0), ("Other(counter)", "Box{Counter}(counter)", 1, 0), ("Holder(counter)", "Holder{Counter}(counter)", 1, 16),
             ("Holder(1)", "Holder{Int}(1)", 0, 16), ("Pair(1, counter)", "Pair{Int,Counter}(1, counter)", 1, 0), ("Box(Box(counter))", "Box{Box{Counter}}(Box{Counter}(counter))", 1, 0),
             ("[Box(counter)]", "[Box{Counter}(counter)]", 1, 56), ("(Holder(counter), 1)", "(Holder{Counter}(counter), 1)", 1, 16), ("Box(1)", "Box{Int}(1)", 0, 0)]
    make_method(name, call) = "function $name(counter::Counter)\n    return $call\nend\n"
    program = ask_about(source * join(make_method("make$index", call) * make_method("name$index", named) for (index, (call, named, _, _)) in enumerate(calls)))
    @test find_errors(program) == []
    function read_facts(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        return (summary.is_known, summary.values, summary.changed, summary.given, summary.held, only(read_made_bytes(program, [slot])))
    end
    for (index, (call, _, held, bytes)) in enumerate(calls)
        facts = read_facts("make$index(Counter)")
        @test (call, facts) == (call, read_facts("name$index(Counter)"))
        @test (call, facts[1], facts[5], facts[6]) == (call, true, held, bytes)
    end
    # A condition can not change the counter through the new value.
    program = ask_about(source * """
        function is_ready(counter::Counter)
            box = Box(counter)
            box.value.count = box.value.count + 1
            return true
        end
        function get_count(counter::Counter)
            requires(is_ready(counter))
            return counter.count
        end
        """)
    @test find_errors(program) == [("get_count(Counter)", 2, "a `requires` only reads, is_ready(Counter) can change counter")]
end

@testset "a call of a method of a struct has the facts of this method" begin
    # `Holder(number)` calls the method with an `Int`, and `Holder(values)` makes the value from its fields.
    program = ask_about("""
        const LIBC = "libc.so.6"
        struct Holder
            values::Vector{Int}
        end
        function Holder(number::Int)
            return Holder([number, Int(ccall((:getppid, LIBC), Cint, ()))])
        end
        function Holder(values::Vector{Int}, number::Int)
            push!(values, number)
            return Holder(values)
        end
        function use_number(number::Int)
            return length(Holder(number).values)
        end
        function use_values(values::Vector{Int})
            return length(Holder(values).values)
        end
        function add_number(values::Vector{Int}, number::Int)
            return Holder(values, number)
        end
        struct Checked
            values::Vector{Int}
            function Checked(values::Vector{Int})
                return new(values)
            end
        end
        function change_checked(values::Vector{Int})
            checked = Checked(values)
            push!(checked.values, 1)
            return length(values)
        end
        """)
    yes, no = Compiler.FACT_YES, Compiler.FACT_NO
    read_values(slot) = [Compiler.read_fact_value(get_answer(program, kind, slot)) for kind in (Compiler.ASK_READS_ONLY, Compiler.ASK_NO_OUTSIDE_EFFECT)]
    @test read_values("use_number(Int)") == [yes, no]
    @test read_values("use_values(Vector{Int})") == [yes, yes]
    @test read_values("add_number(Vector{Int}, Int)") == [no, yes]
    # The value that `new` makes holds the array, so a write into this array is a write of the argument.
    @test read_values("change_checked(Vector{Int})") == [no, yes]
end

@testset "a declaration counts where the compiler can not say, and an edit of it reaches the summaries that read it" begin
    shapes = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Circle <: Shape
            size::Int
        end
        function describe(shape::Box)
            return shape.size
        end
        function describe(shape::Circle)
            return 0
        end
        """
    texts = Dict("leaf(Shape)" => "function leaf(shape::Shape)\n return describe(shape)\nend",
                 "other(Shape)" => "function other(shape::Shape)\n return 1\nend",
                 "top(Box)" => "function top(box::Box)\n return other(box) + 1\nend",
                 "user(Box)" => "function user(box::Box)\n return leaf(box)\nend")
    slots = sort!(collect(keys(texts)))
    program = ask_about(shapes * join((texts[slot] for slot in slots), '\n'))
    yes, no, unknown, declared_yes, declared_no = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES, Compiler.FACT_DECLARED_NO
    read_values() = [Compiler.read_fact_value(get_answer(program, Compiler.ASK_NO_OUTSIDE_EFFECT, slot)) for slot in slots]
    # `leaf` calls `describe` with a value of an open type, so the call selects its method when the program runs, and the compiler can not say.
    # `user` and `top` call with a value of an exact type, so the compiler knows their methods.
    @test read_values() == [unknown, yes, yes, unknown]
    "Give a method another text, and return the questions of two kinds that the compiler computed again, and the value of the fact of each method."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        values = read_values()
        list_computed(kind) = sort!([program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == kind])
        return (; local_facts = list_computed(Compiler.ASK_LOCAL_FACTS), summaries = list_computed(Compiler.ASK_SUMMARY), values)
    end
    declare(slot, word) = replace(texts[slot], "\n return" => "\n declares($word)\n return")
    # The declaration is in the tree of the method, so its local facts are computed again. The fact of `leaf` comes from the declaration, and it
    # is a yes for its caller.
    @test edit("leaf(Shape)", declare("leaf(Shape)", "no_outside_effect")) ==
          (; local_facts = ["leaf(Shape)"], summaries = ["leaf(Shape)", "user(Box)"], values = [declared_yes, yes, yes, yes])
    # The other word declares the effect, and the caller has the effect through its call.
    @test edit("leaf(Shape)", declare("leaf(Shape)", "outside_effect")) ==
          (; local_facts = ["leaf(Shape)"], summaries = ["leaf(Shape)", "user(Box)"], values = [declared_no, yes, yes, no])
    summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "user(Box)"))
    cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, "user(Box)"), summary.causes[Compiler.FACT_NO_OUTSIDE_EFFECT])
    @test (cause.kind, program.names.texts[cause.name]) == (Compiler.STEP_CALL, "leaf(Shape)")
    # Where the compiler finds the value, a declaration changes nothing: the summary of `other` is computed again and stays, so that of its
    # caller is not computed again.
    @test edit("other(Shape)", declare("other(Shape)", "no_outside_effect")) ==
          (; local_facts = ["other(Shape)"], summaries = ["other(Shape)"], values = [declared_no, yes, yes, no])
    # The first texts again compute nothing: the answers of the first program are known.
    @test edit("other(Shape)", texts["other(Shape)"]) == (; local_facts = String[], summaries = String[], values = [declared_no, yes, yes, no])
    @test edit("leaf(Shape)", texts["leaf(Shape)"]) == (; local_facts = String[], summaries = String[], values = [unknown, yes, yes, unknown])
end

@testset "a method gives the same result each time unless it reaches a C function or the number of a value that can change" begin
    texts = Dict("change!(Vector{Int})" => "function change!(values::Vector{Int})\n GC.gc()\n push!(values, 1)\nend",
                 "even(Vector{Int}, Int)" => "function even(values::Vector{Int}, count::Int)::Bool\n return count == 0 || odd(values, count - 1)\nend",
                 "leaf(Shape)" => "function leaf(shape::Shape)\n return describe(shape)\nend",
                 "number(Vector{Int})" => "function number(values::Vector{Int})\n return objectid(values)\nend",
                 "number(Int)" => "function number(value::Int)\n return objectid(value)\nend",
                 "odd(Vector{Int}, Int)" => "function odd(values::Vector{Int}, count::Int)::Bool\n return count != 0 && even(values, count - 1)\nend",
                 "parent()" => "function parent()\n return ccall((:getppid, LIBC), Int32, ())\nend",
                 "user(Box)" => "function user(box::Box)\n return leaf(box)\nend")
    slots = sort!(collect(keys(texts)))
    @test slots == ["change!(Vector{Int})", "even(Vector{Int}, Int)", "leaf(Shape)", "number(Int)", "number(Vector{Int})", "odd(Vector{Int}, Int)", "parent()", "user(Box)"]
    program = ask_about("""
        const LIBC = "libc.so.6"
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Circle <: Shape
            size::Int
        end
        function describe(shape::Box)
            return shape.size
        end
        function describe(shape::Circle)
            return 0
        end
        function open_value(value)::Any
            return value
        end
        """ * join((texts[slot] for slot in slots), '\n'))
    yes, no, unknown, declared_yes = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES
    read_values(kind) = [Compiler.read_fact_value(get_answer(program, kind, slot)) for slot in slots]
    # A method that changes its argument gives the same change each time. The number of an `Int` comes from its value.
    @test read_values(Compiler.ASK_SAME_RESULT) == [yes, yes, unknown, yes, no, yes, no, unknown]
    # Each no of the fact "no effect outside of the program" is a no here too, and the number of an array is no effect outside.
    @test read_values(Compiler.ASK_NO_OUTSIDE_EFFECT) == [yes, yes, unknown, yes, yes, yes, no, unknown]
    function find_cause(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_SAME_RESULT])
        return (cause.kind, program.names.texts[cause.name])
    end
    @test find_cause("number(Vector{Int})") == (Compiler.STEP_EFFECT, "objectid")
    @test find_cause("parent()") == (Compiler.STEP_EFFECT, "ccall((:getppid, LIBC))")
    @test find_cause("user(Box)") == (Compiler.STEP_CALL, "leaf(Shape)")
    "Give a method another text, and return the values of the two facts."
    function edit(slot, text)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        return read_values(Compiler.ASK_SAME_RESULT), read_values(Compiler.ASK_NO_OUTSIDE_EFFECT)
    end
    declare(slot, word) = replace(texts[slot], "\n return" => "\n declares($word)\n return")
    # `same_result` gives both facts a yes for a caller, and `no_outside_effect` only its own.
    @test edit("leaf(Shape)", declare("leaf(Shape)", "same_result")) == ([yes, yes, declared_yes, yes, no, yes, no, yes], [yes, yes, declared_yes, yes, yes, yes, no, yes])
    @test edit("leaf(Shape)", declare("leaf(Shape)", "no_outside_effect")) == ([yes, yes, unknown, yes, no, yes, no, unknown], [yes, yes, declared_yes, yes, yes, yes, no, yes])
    # `outside_effect` says a no about both facts.
    @test edit("leaf(Shape)", declare("leaf(Shape)", "outside_effect")) ==
          ([yes, yes, Compiler.FACT_DECLARED_NO, yes, no, yes, no, no], [yes, yes, Compiler.FACT_DECLARED_NO, yes, yes, yes, no, no])
    @test edit("leaf(Shape)", declare("leaf(Shape)", "no_outside_effect"))[1][3] == unknown
    # A method of a cycle of calls gives a no to each method of the cycle.
    @test edit("even(Vector{Int}, Int)", "function even(values::Vector{Int}, count::Int)::Bool\n return objectid(values) == UInt64(count) || odd(values, count - 1)\nend") ==
          ([yes, no, unknown, yes, no, no, no, unknown], [yes, yes, declared_yes, yes, yes, yes, no, yes])
    @test find_cause("odd(Vector{Int}, Int)") == (Compiler.STEP_CALL, "even(Vector{Int}, Int)")
    # So does the read of the value of a weak reference, which a search can make empty. It changes nothing, and it is no effect outside.
    @test edit("odd(Vector{Int}, Int)", "function odd(values::Vector{Int}, count::Int)::Bool\n return WeakRef(values).value === nothing\nend")[2][6] == yes
    @test read_values(Compiler.ASK_SAME_RESULT)[6] == no
    @test find_cause("odd(Vector{Int}, Int)") == (Compiler.STEP_RUN_READ, "WeakRef")
    @test Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "odd(Vector{Int}, Int)")).values[Compiler.FACT_READS_ONLY] == yes
    # A field `value` that the run finds can be the one of a weak reference. The compiler can not say, and the declaration then gives a yes.
    odd(line = "") = "function odd(values::Vector{Int}, count::Int)::Bool\n $line\n return open_value(values).value === nothing\nend"
    @test edit("odd(Vector{Int}, Int)", odd())[1][6] == unknown
    @test find_cause("odd(Vector{Int}, Int)") == (Compiler.STEP_OPEN_READ, "WeakRef")
    @test edit("odd(Vector{Int}, Int)", odd("declares(same_result)"))[1][6] == declared_yes
end

@testset "a declaration of what a method changes counts where the compiler can not say" begin
    source = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Circle <: Shape
            size::Int
        end
        mutable struct Counter
            total::Int
            items::Vector{Int}
        end
        function measure(shape::Box)
            return shape.size
        end
        function measure(shape::Circle)
            return 0
        end
        function sum_shapes(shapes::Vector{Shape}, counter::Counter, values::Vector{Int})
            for shape in shapes
                counter.total = counter.total + measure(shape)
            end
            return counter.total
        end
        function sum_twice(shapes::Vector{Shape}, counter::Counter, values::Vector{Int})
            sum_shapes(shapes, counter, values)
            return sum_shapes(shapes, counter, values)
        end
        function sum_all(shapes::Vector{Shape}, counter::Counter, values::Vector{Int})
            push!(counter.items, 1)
            return sum_twice(shapes, counter, values)
        end
        """
    program = ask_about(source)
    yes, no, unknown, declared_yes, declared_no = Compiler.FACT_YES, Compiler.FACT_NO, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES, Compiler.FACT_DECLARED_NO
    "The fact \"reads only\" of a method: its value, the objects that it can change, those that it can change as an array, and the fields."
    function read_writes(slot)
        answer = get_answer(program, Compiler.ASK_READS_ONLY, "$slot(Vector{Shape}, Counter, Vector{Int})")
        return (Compiler.read_fact_value(answer), Compiler.read_fact_changes(answer), Compiler.read_fact_array_changes(answer), Compiler.read_fact_fields(answer))
    end
    "The summary of a method: what its result can be, and what its result can hold."
    read_result(slot) = (summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, "$slot(Vector{Shape}, Counter, Vector{Int})")); (summary.given, summary.held))
    "Put some declarations at the start of a method."
    function declare!(slot, declarations...)
        text = match(Regex("function $slot\\(.*?\\nend\\n", "s"), source).match
        lines = join(("\n    declares($declaration)" for declaration in declarations))
        Compiler.set_definition!(program, Compiler.get_number!(program.names, "$slot(Vector{Shape}, Counter, Vector{Int})"), replace(text, ")\n" => ")$lines\n"; count = 1))
        Compiler.update_program!(program)
    end
    read_all() = [read_writes(slot) for slot in ("sum_shapes", "sum_twice", "sum_all")]
    # The objects of the three arguments, and those of their parts, which are 31 bits higher.
    shapes, counter, values = 1, 2, 4
    parts(object) = object << 31
    whole(object) = object | parts(object)
    all = whole(shapes) | whole(counter) | whole(values)
    # The call of `measure` selects its method when the program runs. So nothing is known about `sum_shapes`, and about each method that reaches it.
    @test read_all() == fill((unknown, 0, 0, []), 3)
    # The summary of a method that declares has the declared changes. An argument is its object with each part, and each kind of change.
    declare!("sum_shapes", "writes, counter")
    @test read_writes("sum_shapes") == (declared_no, whole(counter), whole(counter), [])
    # The result of a method whose objects the compiler does not find can be each argument, and can hold each one.
    @test read_result("sum_shapes") == (all, all)
    # A caller of a method that declares is known. The objects that the call changes can hold each object that the call reaches, so the changes
    # that the compiler finds for the caller are more than the declared ones. An array of numbers has no parts.
    reached = all - parts(values)
    @test read_writes("sum_twice") == read_writes("sum_all") == (no, reached, reached, [])
    # The declaration of the caller says less, so it counts. The result stays the one that the compiler finds.
    declare!("sum_twice", "writes, counter")
    @test read_writes("sum_twice") == (declared_no, whole(counter), whole(counter), [])
    @test read_result("sum_twice") == (0, 0)
    @test read_writes("sum_all") == (no, reached, reached, [])
    # A declared field can be in each object that the method reaches, so each argument can change, and only by this field.
    declare!("sum_shapes", "writes, Counter.total")
    @test read_writes("sum_shapes") == (declared_no, reached, 0, ["Counter.total"])
    declare!("sum_shapes", "writes, Counter.total, values")
    @test read_writes("sum_shapes") == (declared_no, reached, whole(values), ["Counter.total"])
    # `reads_only` says that the method changes nothing. Then its callers change only what their own steps change.
    declare!("sum_shapes", "reads_only")
    @test read_writes("sum_shapes") == (declared_yes, 0, 0, [])
    declare!("sum_twice")
    @test read_writes("sum_twice") == (yes, 0, 0, [])
    @test read_writes("sum_all") == (no, parts(counter), parts(counter), [])
    # Where the compiler finds no more than the declaration, the declaration changes nothing.
    declare!("sum_all", "writes, counter")
    @test read_writes("sum_all") == (no, parts(counter), parts(counter), [])
    # The first texts again: nothing is known.
    foreach(declare!, ("sum_shapes", "sum_twice", "sum_all"))
    @test read_all() == fill((unknown, 0, 0, []), 3)
end

@testset "a method ends when each of its loops has a last pass and each method that it calls ends" begin
    source = """
        const LIBC = "libc.so.6"
        const LIBC_getppid_is_pure = true
        abstract type Shape end
        struct Square <: Shape
            side::Int
        end
        function sum_range(count::Int)
            total = 0
            for number in 1:count
                total = total + number
            end
            return total
        end
        function copy_items(items::Vector{Int})
            result = Int[]
            for item in items
                push!(result, item)
            end
            return result
        end
        function double_items!(items::Vector{Int})
            for item in items
                push!(items, item)
            end
            return nothing
        end
        function add_item!(items::Vector{Int}, item::Int)
            push!(items, item)
            return nothing
        end
        function double_by_call!(items::Vector{Int})
            for item in items
                add_item!(items, item)
            end
            return nothing
        end
        function fill_after!(items::Vector{Int})
            for item in items
                sum_range(item)
            end
            push!(items, 0)
            return nothing
        end
        function add_all!(target::Vector{Int}, items::Vector{Int})
            for item in items
                push!(target, item)
            end
            return nothing
        end
        function push_to_both!(pair::Tuple{Vector{Int},Vector{Int}})
            for items in pair
                push!(items, length(items))
            end
            return nothing
        end
        mutable struct Holder
            items::Vector{Int}
        end
        function add_to_holder!(holder::Holder, items::Vector{Int})
            for item in items
                push!(holder.items, item)
            end
            return nothing
        end
        function read_made(count::Int)
            numbers = Int[]
            for number in 1:count
                push!(numbers, number)
            end
            total = 0
            for number in numbers
                total = total + number
            end
            return total
        end
        function copy_made(count::Int)
            numbers = Int[]
            push!(numbers, count)
            result = Int[]
            for number in numbers
                push!(result, number)
            end
            return result
        end
        function make_lists()
            return [[1]]
        end
        function fill_inner()
            lists = make_lists()
            inner = lists[1]
            for item in inner
                push!(inner, item)
            end
            return nothing
        end
        function fill_shared(first::Holder, second::Holder)
            items = [1]
            first.items = items
            for item in second.items
                push!(items, item)
            end
            return nothing
        end
        function fill_each_pass(count::Int)
            last = [count]
            for number in 1:count
                items = [number]
                for item in last
                    push!(items, item)
                end
                last = items
            end
            return last
        end
        function count_down(count::Int)
            while count > 0
                count = count - 1
            end
            return count
        end
        function count_nodes(depth::Int)::Int
            if depth == 0
                return 1
            end
            return 1 + count_nodes(depth - 1)
        end
        function is_even(number::Int)::Bool
            if number == 0
                return true
            end
            return is_odd(number - 1)
        end
        function is_odd(number::Int)::Bool
            if number == 0
                return false
            end
            return is_even(number - 1)
        end
        function use_all(count::Int)
            return sum_range(count) + count_down(count)
        end
        function use_cycle(number::Int)
            return is_even(number)
        end
        function get_process()
            return ccall((:getpid, LIBC), Int32, ())
        end
        function get_parent()
            return ccall((:getppid, LIBC), Int32, ())
        end
        function stop_at(count::Int)
            if count > 3
                error("too many")
            end
            return count
        end
        function measure(shape::Square)
            return shape.side
        end
        function measure_first(shapes::Vector{Shape})
            return measure(shapes[1])
        end
        """
    program = ask_about(source)
    yes, unknown = Compiler.FACT_YES, Compiler.FACT_UNKNOWN
    read_end(slot) = Compiler.read_fact_value(get_answer(program, Compiler.ASK_ENDS, slot))
    "The kind of the step that is the cause of the fact of a method, and the method that the step calls, or \"\"."
    function read_cause(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_ENDS])
        return (cause.kind, cause.kind == Compiler.STEP_CALL ? program.names.texts[cause.name] : "")
    end
    # A `for` over a range ends, and so does a `for` over an array that its body does not change, also when the body changes another array.
    @test read_end("sum_range(Int)") == read_end("copy_items(Vector{Int})") == yes
    # The body of the `for` can give the array more elements: with a write, and with a call of a method that writes.
    @test (read_end("double_items!(Vector{Int})"), read_cause("double_items!(Vector{Int})")) == (unknown, (Compiler.STEP_FOR, ""))
    @test (read_end("double_by_call!(Vector{Int})"), read_cause("double_by_call!(Vector{Int})")) == (unknown, (Compiler.STEP_FOR, ""))
    # No body makes a tuple longer, also when it makes the parts longer.
    @test read_end("push_to_both!(Tuple{Vector{Int},Vector{Int}})") == yes
    # A write after the loop is no write of its body.
    @test read_end("fill_after!(Vector{Int})") == yes
    # Two arguments can be one array, and an argument can be a part of another one: `add_all!(items, items)` gets a new element at each pass.
    @test (read_end("add_all!(Vector{Int}, Vector{Int})"), read_cause("add_all!(Vector{Int}, Vector{Int})")) == (unknown, (Compiler.STEP_FOR, ""))
    @test (read_end("add_to_holder!(Holder, Vector{Int})"), read_cause("add_to_holder!(Holder, Vector{Int})")) == (unknown, (Compiler.STEP_FOR, ""))
    # A loop over an array that the method made ends when its body writes no array, or only one that another step of the method made.
    @test read_end("read_made(Int)") == read_end("copy_made(Int)") == yes
    # All values that one step makes are one object: the arrays of two passes of a loop, and the new values that a call leaves behind.
    @test (read_end("fill_each_pass(Int)"), read_cause("fill_each_pass(Int)")) == (unknown, (Compiler.STEP_FOR, ""))
    @test (read_end("fill_inner()"), read_cause("fill_inner()")) == (unknown, (Compiler.STEP_FOR, ""))
    # A caller can give one holder for both arguments, and the loop then reads the array that its body writes.
    @test (read_end("fill_shared(Holder, Holder)"), read_cause("fill_shared(Holder, Holder)")) == (unknown, (Compiler.STEP_FOR, ""))
    # A `while` has no known last pass.
    @test (read_end("count_down(Int)"), read_cause("count_down(Int)")) == (unknown, (Compiler.STEP_WHILE, ""))
    # A method in a cycle of calls is not known to end, and the cause is its call of a method of the cycle.
    @test (read_end("count_nodes(Int)"), read_cause("count_nodes(Int)")) == (unknown, (Compiler.STEP_CALL, "count_nodes(Int)"))
    @test (read_end("is_even(Int)"), read_cause("is_even(Int)")) == (unknown, (Compiler.STEP_CALL, "is_odd(Int)"))
    @test (read_end("is_odd(Int)"), read_cause("is_odd(Int)")) == (unknown, (Compiler.STEP_CALL, "is_even(Int)"))
    # A method that calls a method which is not known to end is not known to end, and the cause is the call.
    @test (read_end("use_all(Int)"), read_cause("use_all(Int)")) == (unknown, (Compiler.STEP_CALL, "count_down(Int)"))
    @test (read_end("use_cycle(Int)"), read_cause("use_cycle(Int)")) == (unknown, (Compiler.STEP_CALL, "is_even(Int)"))
    # A C function can wait for the outside, unless the program declares it pure.
    @test (read_end("get_process()"), read_cause("get_process()")) == (unknown, (Compiler.STEP_EFFECT, ""))
    @test read_end("get_parent()") == yes
    # A fault ends the run, so a method that can stop with a fault ends.
    @test read_end("stop_at(Int)") == yes
    # A call that selects its method when the program runs is a call about which nothing is known.
    @test read_end("measure(Square)") == yes
    @test (read_end("measure_first(Vector{Shape})"), read_cause("measure_first(Vector{Shape})")) == (unknown, (Compiler.STEP_CALL, "select measure(Shape)"))
    # A new body without the `while` ends, and so does its caller: the edit reaches the summary that reads it.
    Compiler.set_definition!(program, Compiler.get_number!(program.names, "count_down(Int)"), "function count_down(count::Int)\n return 0\nend")
    Compiler.update_program!(program)
    @test read_end("count_down(Int)") == read_end("use_all(Int)") == yes
    # A method that leaves its cycle of calls ends, and the other method of the cycle with it.
    Compiler.set_definition!(program, Compiler.get_number!(program.names, "is_odd(Int)"), "function is_odd(number::Int)::Bool\n return number == 1\nend")
    Compiler.update_program!(program)
    @test read_end("is_even(Int)") == read_end("is_odd(Int)") == read_end("use_cycle(Int)") == yes
    # A method that comes into a cycle of calls is not known to end any more, and its caller with it.
    Compiler.set_definition!(program, Compiler.get_number!(program.names, "is_odd(Int)"),
                             "function is_odd(number::Int)::Bool\n if number == 0\n  return false\n end\n return is_even(number - 1)\nend")
    Compiler.update_program!(program)
    @test read_end("is_even(Int)") == read_end("is_odd(Int)") == read_end("use_cycle(Int)") == unknown
end

@testset "the steps of a method that can break the condition of a struct" begin
    # Each function has the text of each step of it that can break the condition, in the order of its steps.
    make, assign, array = "makes a value of the type List", "an assignment changes a value of the type List", "`push!` changes an array of List"
    give(method) = "gives an array of List to $method"
    cases = [("make_list()", "List(Int[], 0, \"\", [[1]], Frame(Int[], 0))", [make]),
             ("make_frame()", "Frame(Int[], 0)", String[]),
             # Only an assignment to a field that the condition reads counts.
             ("set_count!(list::List)", "list.count = 1", [assign]),
             ("set_name!(list::List)", "list.name = \"a\"", String[]),
             ("set_both!(list::List)", "(list.name, list.count) = (\"a\", 1)", [assign]),
             # An array belongs to the value that the method read it from, directly or through variables.
             ("add!(list::List)", "push!(list.items, 1)", [array]),
             ("take!(list::List)", "return pop!(list.items) + popfirst!(list.items)", ["`pop!` changes an array of List", "`popfirst!` changes an array of List"]),
             ("set_item!(list::List)", "list.items[1] = 2", [assign]),
             ("set_row!(list::List)", "list.rows[1][2] = 3", [assign]),
             ("add_later!(list::List)", "items = list.items\n others = items\n push!(others, 1)", [array]),
             ("add_part!(list::List)", "(items, count) = (list.items, 1)\n push!(items, count)", [array]),
             ("add_rows!(list::List)", "for row in list.rows\n  push!(row, 1)\n end", [array]),
             ("add_mark!(list::List)", "frame = list.frame\n push!(frame.marks, 1)", [array]),
             ("add_other_mark!(frame::Frame)", "push!(frame.marks, 1)", String[]),
             ("add_in_loop!(list::List)", "items = Int[]\n for index in 1:2\n  push!(items, index)\n  items = list.items\n end", [array]),
             ("add_copy!(list::List)", "items = copy(list.items)\n push!(items, 1)", String[]),
             # A use whose field the run finds counts for each struct that the value can be.
             ("set_open!(value::Any)", "value.count = 1", [assign]),
             ("set_open_name!(value::Any)", "value.name = \"a\"", String[]),
             ("set_maybe!(value::Union{Nothing, List})", "value.count = 1", [assign]),
             ("add_open!(value::Any)", "items = value.items\n push!(items, 1)", [array]),
             ("add_open_mark!(value::Any)", "push!(value.frame.marks, 1)", [array]),
             ("give_open!(value::Any)", "clear!(1, value.items)", [give("clear!(Int, Vector{Int})")]),
             ("read_open(value::Any)", "return get_first(value.items)", String[]),
             ("read(list::List)", "items = list.items\n return items[1] + length(list.rows[1]) + list.count", String[]),
             # A call counts only when the method can change the array that it gets.
             ("give_item!(list::List)", "clear!(1, list.items)", [give("clear!(Int, Vector{Int})")]),
             ("give_row!(list::List)", "clear!(1, list.rows[1])", [give("clear!(Int, Vector{Int})")]),
             ("give_other!(list::List)", "clear!(list.items[1], [1])", String[]),
             ("give_to_reader(list::List)", "get_first(list.items)", String[]),
             ("give_twice!(list::List)", "clear_first!(list.items, list.rows[1])", [give("clear_first!(Vector{Int}, Vector{Int})")]),
             ("give_to_method!(list::List, bag::Bag)", "bag[2] = list.items", [give("setindex!(Bag, Vector{Int}, Int)")]),
             ("give_to_c!(list::List)", "ccall((:memset, LIBC), Ptr{Cvoid}, (Ptr{Int}, Cint, Csize_t), list.items, Int32(0), UInt64(8))", ["a C function can change an array of List"]),
             # The compiler does not follow an array that another method gives as its result. The method that has only the array has no step.
             ("get_items(list::List)", "return list.items", String[]),
             ("add_result!(list::List)", "push!(get_items(list), 1)", String[]),
             ("clear!(count::Int, items::Vector{Int})", "pop!(items)", String[]),
             ("clear_first!(items::Vector{Int}, others::Vector{Int})", "return pop!(items) + length(others)", String[]),
             ("get_first(items::Vector{Int})", "return items[1]", String[])]
    condition = "maintains(List, list -> list.count <= length(list.items) && length(list.rows) > 0 && length(list.frame.marks) > 0)\n"
    source = """
        const LIBC = "libc.so.6"
        struct Frame
            marks::Vector{Int}
            size::Int
        end
        mutable struct List
            items::Vector{Int}
            count::Int
            name::String
            rows::Vector{Vector{Int}}
            frame::Frame
        end
        struct Bag
            size::Int
        end
        function Base.setindex!(bag::Bag, items::Vector{Int}, index::Int)
            items[1] = index
        end
        $condition""" * join("function $signature\n $body\nend\n" for (signature, body, _) in cases)
    program = ask_about(source)
    slots = Dict(first(split(slot, '(')) * string(count(==(','), slot)) => slot for slot in list_all_methods(program))
    find_slot(signature) = slots[first(split(signature, '(')) * string(count(==(','), signature))]
    "The text of each step that can break a condition, and the types of the exceptions that can leave the method."
    function find_steps(slot)
        get_answer(program, Compiler.ASK_SUMMARY, slot)
        parts = Compiler.list_break_parts(program, Compiler.get_number!(program.names, slot))
        @test all(part -> program.names.texts[part.method] == "maintains(List)" && part.step.node != 0, parts)
        return [part.text for part in parts], Compiler.read_fact_types(get_answer(program, Compiler.ASK_THROWS_NOTHING, slot))
    end
    for (signature, _, steps) in cases
        slot = find_slot(signature)
        @test Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot)).error_messages == []
        found, thrown = find_steps(slot)
        @test (slot, found) == (slot, steps)
        @test (slot, "ConditionError" in thrown) == (slot, !isempty(steps))
    end
    # An edit of the condition reaches the methods that assign a field, and one that takes it away leaves no step.
    function edit(slot, text)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
    end
    edit("maintains(List)", "maintains(List, list -> list.name != \"\")")
    @test first.(find_steps.(find_slot.(["set_count!(list::List)", "set_name!(list::List)", "add!(list::List)", "make_list()"]))) == [[], [assign], [], [make]]
    @test first.(find_steps.(find_slot.(["set_open!(value::Any)", "set_open_name!(value::Any)", "add_open!(value::Any)"]))) == [[], [assign], []]
    edit("maintains(List)", "")
    @test all(signature -> find_steps(find_slot(signature)) == ([], []), ["set_count!(list::List)", "set_name!(list::List)", "make_list()"])
    @test all(signature -> isempty(first(find_steps(find_slot(signature)))), ["set_open!(value::Any)", "set_open_name!(value::Any)"])
    edit("maintains(List)", chomp(condition))
    @test first(find_steps(find_slot("set_count!(list::List)"))) == [assign]
end

@testset "the measures of a cycle of calls make its methods end, and a call of a condition is a call of the method" begin
    is_even(declaration) = "function is_even(number::Int)::Bool\n$declaration if number == 0\n  return true\n end\n return is_odd(number - 1)\nend"
    measure = " declares(ends, measure = number)\n"
    source = """
        function count_nodes(depth::Int)::Int
            declares(ends, measure = depth)
            if depth == 0
                return 1
            end
            return 1 + count_nodes(depth - 1)
        end
        $(is_even(measure))
        function is_odd(number::Int)::Bool
            if number == 0
                return false
            end
            return is_even(number - 1)
        end
        function use_cycle(number::Int)
            return is_even(number)
        end
        function wait_even(number::Int)::Bool
            declares(ends, measure = number)
            while number > 10
                number = number - 1
            end
            if number == 0
                return true
            end
            return wait_even(number - 1)
        end
        function check(number::Int)::Bool
            requires(is_valid(number))
            return true
        end
        function is_valid(number::Int)::Bool
            if number == 0
                return true
            end
            return check(number - 1)
        end
        function use_condition(number::Int)
            requires(is_even(number))
            return number
        end
        function use_loop(number::Int)
            requires(wait_even(number))
            return number
        end
        """
    program = ask_about(source)
    yes, unknown, declared = Compiler.FACT_YES, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES
    read_end(slot) = Compiler.read_fact_value(get_answer(program, Compiler.ASK_ENDS, slot))
    "The kind of the step that is the cause of the fact of a method, and the method that the step calls."
    function read_cause(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_ENDS])
        return (cause.kind, Compiler.is_call_step(cause.kind) ? program.names.texts[cause.name] : "")
    end
    function edit(slot, text)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
    end
    # A method that calls itself ends by its measure, and the cause is its call. One measure cuts the cycle of two methods, so both end by
    # it, and their caller ends.
    @test (read_end("count_nodes(Int)"), read_cause("count_nodes(Int)")) == (declared, (Compiler.STEP_CALL, "count_nodes(Int)"))
    @test (read_end("is_even(Int)"), read_cause("is_even(Int)")) == (declared, (Compiler.STEP_CALL, "is_odd(Int)"))
    @test (read_end("is_odd(Int)"), read_cause("is_odd(Int)")) == (declared, (Compiler.STEP_CALL, "is_even(Int)"))
    @test read_end("use_cycle(Int)") == read_end("use_condition(Int)") == yes
    # A measure does not count for a `while`.
    @test (read_end("wait_even(Int)"), read_cause("wait_even(Int)")) == (unknown, (Compiler.STEP_WHILE, ""))
    @test (read_end("use_loop(Int)"), read_cause("use_loop(Int)")) == (unknown, (Compiler.STEP_SIDE_CALL, "wait_even(Int)"))
    # The call of a condition makes a cycle of calls: `check` calls `is_valid` in its `requires`, and `is_valid` calls `check`.
    @test (read_end("check(Int)"), read_cause("check(Int)")) == (unknown, (Compiler.STEP_SIDE_CALL, "is_valid(Int)"))
    @test (read_end("is_valid(Int)"), read_cause("is_valid(Int)")) == (unknown, (Compiler.STEP_CALL, "check(Int)"))
    # An edit that takes the measure away reaches each method of the cycle and its callers, and an edit that brings it back does too.
    edit("is_even(Int)", is_even(""))
    @test read_end("is_even(Int)") == read_end("is_odd(Int)") == read_end("use_cycle(Int)") == read_end("use_condition(Int)") == unknown
    edit("is_even(Int)", is_even(measure))
    @test read_end("is_even(Int)") == read_end("is_odd(Int)") == declared
    @test read_end("use_cycle(Int)") == read_end("use_condition(Int)") == yes
    # A measure of the method with the condition cuts the cycle through the condition.
    edit("check(Int)", "function check(number::Int)::Bool\n requires(is_valid(number))\n declares(ends, measure = number)\n return true\nend")
    @test read_end("check(Int)") == read_end("is_valid(Int)") == declared
end

@testset "the measure of a `while` makes it end, and a call in it is a call of the method" begin
    count_down(declaration) = "function count_down(count::Int)\n while count > 0\n$declaration  count = count - 1\n end\n return count\nend"
    measure = "  declares(ends, measure = count)\n"
    source = """
        $(count_down(measure))
        function use_down(count::Int)
            return count_down(count)
        end
        function wait_twice(count::Int)
            while count > 10
                declares(ends, measure = count)
                count = count - 1
            end
            while count > 0
                count = count - 1
            end
            return count
        end
        function wait_even(number::Int)::Bool
            declares(ends, measure = number)
            while number > 10
                declares(ends, measure = number)
                number = number - 1
            end
            if number == 0
                return true
            end
            return wait_even(number - 1)
        end
        function get_size(number::Int)::Int
            if number <= 0
                return 0
            end
            return wait_size(number - 1)
        end
        function wait_size(number::Int)::Int
            while number > 3
                declares(ends, measure = get_size(number) + number)
                number = number - 1
            end
            return number
        end
        """
    program = ask_about(source)
    yes, unknown, declared = Compiler.FACT_YES, Compiler.FACT_UNKNOWN, Compiler.FACT_DECLARED_YES
    read_end(slot) = Compiler.read_fact_value(get_answer(program, Compiler.ASK_ENDS, slot))
    function read_cause(slot)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_ENDS])
        return (cause.kind, Compiler.is_call_step(cause.kind) ? program.names.texts[cause.name] : "")
    end
    function edit(slot, text)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
    end
    # The method ends by the measure of its loop, which is the cause, and its caller ends.
    @test (read_end("count_down(Int)"), read_cause("count_down(Int)")) == (declared, (Compiler.STEP_WHILE, ""))
    @test read_end("use_down(Int)") == yes
    # Each `while` needs a measure, and the measure of the method does not count for a loop.
    @test (read_end("wait_twice(Int)"), read_cause("wait_twice(Int)")) == (unknown, (Compiler.STEP_WHILE, ""))
    @test read_end("wait_even(Int)") == declared
    # The measure of the loop calls `get_size`, which calls `wait_size`. So the two methods are in a cycle of calls without a measure.
    @test (read_end("wait_size(Int)"), read_cause("wait_size(Int)")) == (unknown, (Compiler.STEP_SIDE_CALL, "get_size(Int)"))
    @test (read_end("get_size(Int)"), read_cause("get_size(Int)")) == (unknown, (Compiler.STEP_CALL, "wait_size(Int)"))
    # An edit that takes the measure away reaches the caller, and an edit that brings it back does too.
    edit("count_down(Int)", count_down(""))
    @test read_end("count_down(Int)") == read_end("use_down(Int)") == unknown
    edit("count_down(Int)", count_down(measure))
    @test (read_end("count_down(Int)"), read_end("use_down(Int)")) == (declared, yes)
end

const OPEN_SHAPES = """
    const LIBC = "libc.so.6"
    abstract type Shape end
    struct Box <: Shape
        size::Int
    end
    struct Circle <: Shape
        size::Int
    end
    mutable struct Place
        value::Any
    end
    struct Holder
        value::Any
    end
    function describe(shape::Box)
        return shape.size
    end
    function describe(shape::Circle)
        return 0
    end
    """

@testset "a method has exact types unless a step depends on a type that only the run knows" begin
    # The text of the step that is the cause, for each method with one.
    causes = Dict(
        "function select(shape::Shape)\n return describe(shape)\nend" => (Compiler.STEP_SELECT, "describe(Shape)"),
        # A call with a value of an open type selects its method, also when only one method fits.
        "function call_double(value::Any)\n return double(value)\nend" => (Compiler.STEP_SELECT, "double(Any)"),
        # A value of an exact type goes into a place of an open type: an argument, a field, a variable, a result, and an element.
        "function call_open(box::Box)\n return take(box)\nend" => (Compiler.STEP_BOX, "Box"),
        "function make_holder(count::Int)\n return Holder(count)\nend" => (Compiler.STEP_BOX, "Int"),
        "function set_field(place::Place, size::Float64)\n place.value = size\nend" => (Compiler.STEP_BOX, "Float64"),
        "function set_element(items::Vector{Any}, flag::Bool)\n items[1] = flag\nend" => (Compiler.STEP_BOX, "Bool"),
        "function add_element(items::Vector{Any}, letter::Char)\n push!(items, letter)\nend" => (Compiler.STEP_BOX, "Char"),
        "function make_shapes(box::Box)\n return Shape[box]\nend" => (Compiler.STEP_BOX, "Box"),
        "function set_variable(count::Int)\n found = nothing\n if count > 1\n  found = count\n end\n return found === nothing\nend" => (Compiler.STEP_BOX, "Int"),
        "function set_argument(count::Int)\n if count > 1\n  count = nothing\n end\n return count === nothing\nend" => (Compiler.STEP_BOX, "Int"),
        "function give_open(count::Int)::Any\n return count\nend" => (Compiler.STEP_BOX, "Int"),
        # A function of the language that asks the run process about a type.
        "function compare(value::Any, other::Any)\n return value === other\nend" => (Compiler.STEP_OPEN_USE, "==="),
        "function get_number(value::Any)\n return objectid(value)\nend" => (Compiler.STEP_OPEN_USE, "objectid"),
        "function get_part_number(holder::Holder)\n return objectid(holder)\nend" => (Compiler.STEP_OPEN_USE, "objectid"),
        "function has_description(value::Any)\n return hasmethod(describe, Tuple{typeof(value)})\nend" => (Compiler.STEP_OPEN_USE, "hasmethod"),
        # The run finds the code of a value that is a function. A closure in an open place gets a box, and so does what a closure gets or keeps there.
        "function call_value(compute::Function)\n return compute(1)\nend" => (Compiler.STEP_SELECT, "the call of a value"),
        "function call_open_closure(count::Int)\n read = value -> 1\n return read(count)\nend" => (Compiler.STEP_BOX, "Int"),
        "function hold_closure(place::Place, count::Int)\n place.value = () -> count\nend" => (Compiler.STEP_BOX, "Closure {1, hold_closure(Place, Int)}"),
        "function share_open(count::Int)\n found = nothing\n set = () -> begin\n  found = count\n end\n set()\n return found === nothing\nend" =>
            (Compiler.STEP_CALL, "Closure {1, share_open(Int)}()"),
        # A tuple is no value of an open type, but it gets a box in a place of one, and so does a part in the place of an open part.
        "function hold_pair(place::Place)\n place.value = (1, 2)\nend" => (Compiler.STEP_BOX, "Tuple{Int,Int}"),
        "function hold_open_pair(place::Place, pair::Tuple{Int,Any})\n place.value = pair\nend" => (Compiler.STEP_BOX, "Tuple{Int,Any}"),
        "function give_pair()::Tuple{Int,Any}\n return (1, 2)\nend" => (Compiler.STEP_BOX, "Int"),
        "function take_apart(count::Int)\n found = nothing\n _, found = (1, count)\n return found === nothing\nend" => (Compiler.STEP_BOX, "Int"),
        "function set_taken_field(place::Place)\n count, place.value = (1, 2.5)\n return count\nend" => (Compiler.STEP_BOX, "Float64"),
        "function call_chosen(count::Int)\n return invoke(take, Tuple{Any}, count)\nend" => (Compiler.STEP_BOX, "Int"),
        "function use_scale(count::Int)\n return scale(count; by = count)\nend" => (Compiler.STEP_BOX, "Int"),
        # The run finds a part of an open type in a value of an open type, and a part at a place that only the run knows.
        "function open_pair(value::Any)\n if value isa Tuple{Int,Any}\n  return value[1]\n end\n return 0\nend" => (Compiler.STEP_OPEN_USE, "Tuple{Int,Any}"),
        "function open_typed(value::Any)\n pair = value::Tuple{Int,Any}\n return pair[1]\nend" => (Compiler.STEP_OPEN_USE, "Tuple{Int,Any}"),
        "function choose_part(pair::Tuple{Int,String}, index::Int)\n return pair[index]\nend" => (Compiler.STEP_OPEN_USE, "Tuple{Int,String}"),
        "function count_parts(pair::Tuple{Int,String})\n count = 0\n for part in pair\n  count = count + 1\n end\n return count\nend" =>
            (Compiler.STEP_OPEN_USE, "Tuple{Int,String}"),
        "function test_part(value::Any)\n return value isa Tuple{Any,Tuple{Int}}\nend" => (Compiler.STEP_OPEN_USE, "isa"),
        "function test_known_part(pair::Tuple{Int,Any})\n return pair isa Tuple{Int,Tuple{Any,Tuple{Int}}}\nend" => (Compiler.STEP_OPEN_USE, "isa"),
        "function compare_pairs(pair::Tuple{Int,Any}, other::Tuple{Int,Any})\n return pair === other\nend" => (Compiler.STEP_OPEN_USE, "==="),
        "function compare_open_pair(value::Any, pair::Tuple{Int,Any})\n return value === pair\nend" => (Compiler.STEP_OPEN_USE, "==="),
        "function get_pair_number(pair::Tuple{Int,Any})\n return objectid(pair)\nend" => (Compiler.STEP_OPEN_USE, "objectid"),
        # The type of a tuple with names is exact also with a part of an open type, but the run finds this part. The same holds for a tuple that holds such a tuple.
        "function open_names(value::Any)\n if value isa @NamedTuple{a, b::Int}\n  return value.b\n end\n return 0\nend" => (Compiler.STEP_OPEN_USE, "NamedTuple{:a,:b,Tuple{Any,Int}}"),
        "function open_typed_names(value::Any)\n names = value::@NamedTuple{a::Int, b::Union{Int,Nothing}}\n return names.a\nend" =>
            (Compiler.STEP_OPEN_USE, "NamedTuple{:a,:b,Tuple{Int,Union{Nothing,Int}}}"),
        "function open_inner_names(value::Any)\n names = value::@NamedTuple{a::Int, b::@NamedTuple{c, d::Int}}\n return names.a\nend" =>
            (Compiler.STEP_OPEN_USE, "NamedTuple{:a,:b,Tuple{Int,NamedTuple{:c,:d,Tuple{Any,Int}}}}"),
        "function open_pair_of_names(value::Any)\n if value isa Tuple{@NamedTuple{a, b::Int}, Int}\n  return value[2]\n end\n return 0\nend" =>
            (Compiler.STEP_OPEN_USE, "Tuple{NamedTuple{:a,:b,Tuple{Any,Int}},Int}"),
        "function compare_names(value::Any, names::@NamedTuple{a, b::Int})\n return value === names\nend" => (Compiler.STEP_OPEN_USE, "==="),
        "function compare_inner_names(names::Tuple{Int, @NamedTuple{a, b::Int}}, value::Any)\n return names === value\nend" => (Compiler.STEP_OPEN_USE, "==="),
        "function list_open(text::String, count::Int)\n return Any[text, count]\nend" => (Compiler.STEP_BOX, "Int"),
        "function make_shapes(box::Box)\n return Shape[box]\nend" => (Compiler.STEP_BOX, "Box"),
        "function list_union(size::Float64)\n return Union{Float64,Nothing}[nothing, size]\nend" => (Compiler.STEP_BOX, "Float64"),
        # A number of the text that changes its type in its place is a new value.
        "function list_changed()\n return Union{Float64,Nothing}[1]\nend" => (Compiler.STEP_BOX, "Int"),
        # A scoped value of an open type is a place of an open type for the value of a `with`.
        "function set_open_level(count::Int)\n return with(read_level, OPEN_LEVEL => count)\nend" => (Compiler.STEP_BOX, "Int"),
        "function call_with_level(compute::Function)\n return with(compute, LEVEL => 1)\nend" => (Compiler.STEP_SELECT, "the call of a value"),
        # The run finds a field by its name when the compiler does not know the struct of the object.
        "function read_open_field(object::Any)\n return object.size\nend" => (Compiler.STEP_OPEN_USE, "field size"),
        "function set_open_field(object::Any, count::Int)\n object.value = count\nend" => (Compiler.STEP_OPEN_USE, "field value"),
        # The run of a method also runs its conditions.
        "function check_open(count::Int)\n requires(is_open(count))\n return count\nend" => (Compiler.STEP_BOX, "Int"),
        "function use_select(shape::Shape)\n return select(shape) + 1\nend" => (Compiler.STEP_SELECT, "select(Shape)"),
        "function use_holder(count::Int)\n holder = make_holder(count)\n return 1\nend" => (Compiler.STEP_CALL, "make_holder(Int)"),
        "function check_holder(count::Int)\n requires(use_holder(count) == 1)\n return count\nend" => (Compiler.STEP_SIDE_CALL, "use_holder(Int)"))
    exact = [
        # A text, an array and a struct that can change are addresses already, and `nothing` is a constant.
        "function hold_text(text::String, place::Place)\n place.value = text\n place.value = place\n place.value = nothing\n return Holder([1])\nend",
        # After a test with `isa`, the type is known, and a value of an open type goes on as it is.
        "function measure(shape::Shape)\n if shape isa Box\n  return describe(shape)\n end\n return 0\nend",
        # A union with one struct says which field the use means.
        "function read_union_field(object::Union{Nothing,Box})\n return object.size\nend",
        "function set_union_field(object::Union{Nothing,Place}, text::String)\n object.value = text\nend",
        "function pass_open(value::Any)::Any\n other = value\n return other\nend",
        # A struct without a method of its own takes the value in the code of the caller.
        "function make_place(value::Any)\n return Place(value)\nend",
        "function compare_exact(value::Any)\n return value === 1 || value === nothing || typeof(value) === Int\nend",
        # The compiler knows the code of a closure in a variable. A shared variable of an exact type lies in a box that is no box of a value.
        "function add_twice(count::Int)\n add = (value::Int) -> value + count\n return add(add(1))\nend",
        "function count_items(values::Vector{Int})\n count = 0\n step = () -> begin\n  count = count + length(values)\n end\n step()\n return count\nend",
        "function get_count(place::Place)\n return place.value::Int\nend",
        # A value without data is a constant in a place of an open type.
        "function hold_empty(place::Place, marker::Marker)\n place.value = marker\n place.value = ()\nend",
        # The box of a number, a `Bool` or a character of the text is a constant of the code.
        "function hold_numbers(place::Place, items::Vector{Any})\n place.value = 1.5\n items[1] = true\n push!(items, 'a')\n found = nothing\n found = 3::Int\n" *
        " return Union{Float64,Nothing}[nothing, 2.5], scale(1; by = 2)\nend",
        # The compiler knows the place of each part of a tuple. An index of the run needs no box when all parts have one type, but in the fault.
        "function swap(pair::Tuple{Int,String})\n first, second = pair\n return (second, first)\nend",
        "function pick(pair::Tuple{Int,Int}, index::Int)\n total = pair[index]\n for part in pair\n  total = total + part\n end\n return total\nend",
        "function read_pair(value::Any)\n if value isa Tuple{Int,Int}\n  return value[1] + value[2]\n end\n return 0\nend",
        "function pass_part(value::Any, pair::Tuple{Int,Any})\n if value isa Tuple{Int,Any}\n  return nothing\n end\n return pair[2]\nend",
        "function compare_exact_pair(value::Any, pair::Tuple{Int,String})\n return value === pair || pair === (1, \"a\")\nend",
        "function read_names(value::Any, names::@NamedTuple{a::Int, b::Int})\n if value isa @NamedTuple{a::Int, b::Int}\n  names = value\n end\n return names.a\nend",
        "function test_names(value::Any, names::@NamedTuple{a, b::Int})\n if value isa @NamedTuple{a, b::Int}\n  return nothing\n end\n return names.a\nend",
        "function read_weak(reference::WeakRef)\n return reference.value\nend",
        # The value of a `with` is in a box each time, as an exception. So this cost depends on no type of the run when the scoped value has an exact type.
        "function set_level(count::Int)\n return with(() -> read_level() + count, LEVEL => count + 1)\nend",
        "function read_open_level()\n return OPEN_LEVEL[]\nend",
        # The compiler knows the last part of a tuple. An element without a value needs no box.
        "function take_last(pair::Tuple{Int,String}, counts::Vector{Int})\n return ncodeunits(pair[end]) + counts[end - 1]\nend",
        "function list_down(count::Int)\n counts = Int[count, true]\n for index in count:-2:1\n  push!(counts, index)\n end\n return counts\nend",
        "function make_places(count::Int)\n places = Vector{Any}(undef, count)\n return places[count]\nend",
        "function throw_text(count::Int)\n if count == 0\n  error(\"none\")\n end\n throw(ErrorException(\"some\"))\nend"]
    helpers = "function take(value::Any)\n return 1\nend\nfunction is_open(value::Any)\n return true\nend\nstruct Marker\nend\n" *
              "const LEVEL = ScopedValue(0)\nconst OPEN_LEVEL = ScopedValue{Union{Int, Nothing}}(nothing)\nfunction read_level()\n return LEVEL[]\nend\n" *
              "function scale(count::Int; by::Any = nothing)\n return count\nend\nfunction double(count::Int)\n return count * 2\nend\n"
    program = ask_about(OPEN_SHAPES * helpers * join([collect(keys(causes)); exact], '\n'))
    get_value(slot) = Compiler.read_fact_value(get_answer(program, Compiler.ASK_EXACT_TYPES, slot))
    find_slot(text) = only(filter(startswith(match(r"function (\w+\()", text)[1]), filter(endswith(')'), get_slots(program))))
    for (text, expected) in causes
        slot = find_slot(text)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        cause = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.causes[Compiler.FACT_EXACT_TYPES])
        @test (slot, get_value(slot), cause.kind, program.names.texts[cause.name]) == (slot, Compiler.FACT_NO, expected...)
        @test (slot, check_exact_types(program, slot)[2]) == (slot, true)
    end
    for text in exact
        @test (text, get_value(find_slot(text))) == (text, Compiler.FACT_YES)
        @test (text, list_open_steps(program, find_slot(text))) == (text, [])
    end
end

@testset "the depth of the calls of a method is the longest way through the calls" begin
    source = """
        const LIMIT = ScopedValue(1)
        struct Circle
            size::Int
        end
        struct Square
            size::Int
        end
        function get_size(shape::Circle)::Int
            return shape.size
        end
        function get_size(shape::Square)::Int
            return shape.size
        end
        function add_one(count::Int)::Int
            return count + LIMIT[]
        end
        function add_two(count::Int)::Int
            return add_one(add_one(count))
        end
        function choose_way(count::Int)::Int
            if count > 5
                return add_one(count)
            end
            return add_two(count)
        end
        function check_count(count::Int)::Int
            requires(add_two(count) > 0)
            return count
        end
        function call_closure(count::Int)::Int
            step = () -> add_two(count)
            return step()
        end
        function start_task(count::Int)
            return @async add_two(count)
        end
        function count_down(count::Int)::Int
            if count == 0
                return add_two(count)
            end
            return count_down(count - 1)
        end
        function call_down(count::Int)::Int
            add_two(count)
            return count_down(count)
        end
        function find_size(shape::Any)::Int
            return get_size(shape)
        end
        function call_value(step::Function)::Int
            return step()
        end
        # A declared depth cuts a cycle of calls: 50 calls of `sum_down` can wait, and then the two of `add_two`.
        const MOST_CALLS = 20
        function sum_down(count::Int)::Int
            declares(ends, depth = 50)
            if count == 0
                return add_two(count)
            end
            return sum_down(count - 1)
        end
        function use_sum(count::Int)::Int
            return sum_down(count) + 1
        end
        # Between two of the 20 calls of `go_first`, a call of each of the two others can wait. The last call can be one of `add_one`. The search comes to
        # `go_second` before the number of `go_third`, so it needs a second walk.
        function go_first(count::Int)::Int
            declares(ends, depth = MOST_CALLS)
            if count == 0
                return 0
            end
            return go_third(count - 1) + go_second(count - 1)
        end
        function go_second(count::Int)::Int
            return go_third(count)
        end
        function go_third(count::Int)::Int
            return go_first(add_one(count))
        end
        # A measure gives no number.
        function go_measured(count::Int)::Int
            declares(ends, measure = count)
            if count == 0
                return 0
            end
            return go_measured(count - 1)
        end
        # The declared depth cuts the cycle, and `walk_other` calls a method that selects its method. The search needs a second walk for the way of `walk_back`.
        function walk_sizes(count::Int)::Int
            declares(ends, depth = 5)
            if count == 0
                return 0
            end
            return walk_other(count) + walk_back(count)
        end
        function walk_back(count::Int)::Int
            return walk_sizes(count - 1)
        end
        function walk_other(count::Int)::Int
            find_size(Circle(count))
            return walk_sizes(count - 1)
        end
        """
    program = ask_about(source)
    @test find_errors(program) == []
    depths = ["get_size(Circle)" => 1, "add_one(Int)" => 1, "add_two(Int)" => 2, "choose_way(Int)" => 3, "check_count(Int)" => 3, "call_closure(Int)" => 4,
              "start_task(Int)" => 1, "count_down(Int)" => 0, "call_down(Int)" => 0, "find_size(Any)" => 0, "call_value(Function)" => 0,
              "sum_down(Int)" => 52, "use_sum(Int)" => 53, "go_first(Int)" => 61, "go_second(Int)" => 63, "go_third(Int)" => 62, "go_measured(Int)" => 0,
              "walk_sizes(Int)" => 0, "walk_other(Int)" => 0, "walk_back(Int)" => 0]
    @test read_call_depths(program, first.(depths)) == last.(depths)
    "The way from a method to the reason of its depth: what each step does. The search starts at the methods in `earlier`."
    function read_way(slot, earlier = String[])
        number = Compiler.get_number!(program.names, slot)
        numbers = [Compiler.get_number!(program.names, other) for other in [earlier; slot]]
        # Each question about the steps has its answer after the summary.
        get_answer(program, Compiler.ASK_SUMMARY, slot)
        return [part.text for part in Compiler.list_depth_parts(program, Compiler.find_call_depths!(program, numbers), number)]
    end
    @test read_way("add_one(Int)") == []
    # The way takes the call that goes deepest, and not the first one.
    @test read_way("choose_way(Int)") == ["calls add_two(Int)", "calls add_one(Int)"]
    # An unknown depth has the way to the method that is the reason. The compiler has no text about a call that selects its method.
    @test read_way("call_down(Int)") == ["calls count_down(Int)", "calls count_down(Int), which is in the same cycle of calls"]
    @test read_way("find_size(Any)") == ["calls select get_size(Any)", ""]
    @test read_way("call_value(Function)") == ["calls a value, whose code the run finds"]
    @test read_way("go_measured(Int)") == ["calls go_measured(Int), which is in the same cycle of calls"]
    # In a cycle that a declared depth cuts, the way of a known depth ends at the cycle, and that of an unknown one goes through it.
    @test read_way("use_sum(Int)") == ["calls sum_down(Int)", "calls sum_down(Int), which is in the same cycle of calls"]
    way = ["calls walk_other(Int)", "calls find_size(Any)", "calls select get_size(Any)", ""]
    @test read_way("walk_sizes(Int)") == way
    @test read_way("walk_back(Int)") == read_way("walk_back(Int)", ["add_one(Int)", "walk_sizes(Int)"]) == ["calls walk_sizes(Int)"; way]
    # A depth that rests on a declared one says so.
    @test list_promised_depths(program, ["sum_down(Int)", "use_sum(Int)", "add_two(Int)", "go_measured(Int)"]) == ["sum_down(Int)", "use_sum(Int)"]
    # A method with a declared depth ends by the declaration, as one with a measure.
    get_end(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot)).values[Compiler.FACT_ENDS]
    @test get_end.(["sum_down(Int)", "use_sum(Int)", "go_third(Int)", "walk_other(Int)"]) ==
          [Compiler.FACT_DECLARED_YES, Compiler.FACT_YES, Compiler.FACT_DECLARED_YES, Compiler.FACT_UNKNOWN]
end

@testset "the compiler says how many bytes a call can make, or why it can not" begin
    source = """
        struct Point
            x::Int
            y::Int
        end
        mutable struct Counter
            total::Int
            is_open::Bool
        end
        mutable struct Small
            a::Int8
            b::Int32
            c::Bool
        end
        mutable struct Empty
        end
        struct Flags
            first::Bool
            second::Int32
            third::Nothing
        end
        function make_point(n::Int)::Point
            return Point(n, n)
        end
        function make_counter(n::Int)::Counter
            return Counter(n, true)
        end
        function make_small(n::Int)::Small
            return Small(Int8(1), Int32(2), true)
        end
        function make_no_field(n::Int)::Empty
            return Empty()
        end
        function make_two(n::Int)::Int
            first = make_counter(n)
            second = make_counter(n + 1)
            return first.total + second.total
        end
        function make_list(n::Int)::Vector{Int}
            return [n, n + 1, n + 2]
        end
        function make_no_element(n::Int)::Vector{Int}
            return Int[]
        end
        function make_points(n::Int)::Vector{Point}
            return [Point(n, n)]
        end
        function make_flags(n::Int)::Vector{Bool}
            return [n > 1, false]
        end
        function make_flag_items(n::Int)::Vector{Flags}
            return [Flags(true, Int32(2), nothing), Flags(true, Int32(2), nothing)]
        end
        function make_room(n::Int)::Vector{Int32}
            return Vector{Int32}(undef, 11)
        end
        struct Wide
            total::Int
            is_open::Bool
        end
        function make_wide(n::Int)::Vector{Wide}
            return [Wide(n, true), Wide(n, false)]
        end
        function make_group(n::Int)::Vector{Counter}
            return [make_counter(n)]
        end
        function put_named(n::Int)::Any
            return ((first = n, last = n), n)
        end
        function make_large(n::Int)::Int
            return length(Vector{Int}(undef, 17592186044410))
        end
        function use_most(n::Int)::Int
            return make_large(n) + make_large(n)
        end
        function use_large(n::Int)::Int
            return make_large(n) + make_large(n) + make_large(n)
        end
        function check_count(n::Int)::Int
            requires(length([n]) > 0)
            return n
        end
        function check_room(n::Int)::Int
            requires(length([n]) + length(Vector{Int}(undef, n)) > 0)
            return n
        end
        function measure_loop(n::Int)::Int
            while n > 0
                declares(ends, measure = n + length([n]))
                n = n - 1
            end
            return n
        end
        function refuse_count(n::Int)::Int
            if n > 0
                return length(Vector{Int}(undef, -1000))
            end
            return length([n])
        end
        function put_any(n::Int)::Any
            return n
        end
        function put_literal(n::Int)::Any
            return 5
        end
        function put_tuple(n::Int)::Any
            return (n, n > 1)
        end
        function put_nested(n::Int)::Any
            return (n, (n > 1, n))
        end
        function put_point(n::Int)::Any
            return Point(n, n)
        end
        function put_flags(n::Int)::Any
            return Flags(n > 1, Int32(n), nothing)
        end
        function put_parts(n::Int)::Tuple{Any,Any}
            return (n, Point(n, n))
        end
        function choose(n::Int)::Int
            if n > 0
                return make_counter(n).total
            end
            return length(make_list(n))
        end
        function share(n::Int)::Int
            total = 0
            add = () -> (total = total + n)
            add()
            add()
            return total
        end
        function leave(n::Int)::Int
            if n > 100
                error(string(n))
            end
            return length(make_list(n))
        end
        function loop_calls(n::Int)::Int
            sum = 0
            for index in 1:n
                sum = sum + make_counter(index).total
            end
            return sum
        end
        function loop_makes(n::Int)::Int
            while n > 0
                n = n - length([n])
            end
            return n
        end
        function loop_nothing(n::Int)::Int
            sum = 0
            for index in 1:n
                sum = sum + make_point(index).x
            end
            return sum + length([n])
        end
        function copy_items(items::Vector{Int})::Vector{Int}
            declares(makes, bytes = 8 * length(items) + 48)
            return copy(items)
        end
        function use_copy(n::Int)::Int
            return length(copy_items([n]))
        end
        const MOST_BYTES = 100
        function fix_items(items::Vector{Int})::Vector{Int}
            declares(makes, bytes = MOST_BYTES)
            return copy(items)
        end
        function use_fixed(n::Int)::Int
            return length(fix_items([n]))
        end
        function make_text(n::Int)::String
            return "\$n"
        end
        function grow(n::Int)::Int
            if n == 0
                return 0
            end
            return length([n]) + grow(n - 1)
        end
        function cut(n::Int)::Int
            declares(makes, bytes = 1000)
            if n == 0
                return 0
            end
            return length([n]) + cut_other(n - 1)
        end
        function cut_other(n::Int)::Int
            return cut(n) + length([n])
        end
        function use_cut(n::Int)::Int
            return cut(n) + 1
        end
        function call_value(f::Function)::Int
            return f(1)::Int
        end
        """
    program = ask_about(source)
    @test find_errors(program) == []
    # The size of a struct is that of LLVM, with 8 bytes for its type. An array has 48 bytes and those of its elements.
    of_int = ["make_point" => 0, "make_counter" => 24, "make_small" => 24, "make_no_field" => 8, "make_two" => 48, "make_list" => 72, "make_no_element" => 48,
              "make_points" => 64, "make_flags" => 56, "make_flag_items" => 64, "make_room" => 96, "refuse_count" => nothing, "make_wide" => 80, "make_group" => 80,
              # No program has room for more than 2^48 bytes, so a larger sum is unknown.
              "make_large" => 2^47, "use_most" => 2^48, "use_large" => nothing,
              # A condition of the method and a measure make their values too.
              "check_count" => 56, "check_room" => nothing, "measure_loop" => nothing,
              # A box has the bytes of its value, and a tuple in a tuple has a box of its own. The box of a number of the text is a constant.
              "put_any" => 16, "put_literal" => 0, "put_tuple" => 40, "put_nested" => 80, "put_point" => 24, "put_flags" => 16, "put_parts" => 40, "put_named" => nothing,
              # Both sides of an `if` count, and what only an exception needs does not. The variable that a closure shares has a box.
              "choose" => 96, "share" => 16, "leave" => 72,
              "loop_calls" => nothing, "loop_makes" => nothing, "loop_nothing" => 56, "make_text" => nothing, "grow" => nothing,
              # A caller reads a declared number, and not an expression of the arguments. In a cycle of calls, the declared number cuts the cycle.
              "use_copy" => nothing, "use_fixed" => 156, "cut" => 1000, "cut_other" => 1056, "use_cut" => 1000]
    bytes = [["$name(Int)" => number for (name, number) in of_int]; "copy_items(Vector{Int})" => nothing; "fix_items(Vector{Int})" => 100; "call_value(Function)" => nothing]
    @test [first(pair) => number for (pair, number) in zip(bytes, read_made_bytes(program, first.(bytes)))] == bytes
    @test list_promised_bytes(program, first.(bytes)) == ["use_fixed(Int)", "cut(Int)", "cut_other(Int)", "use_cut(Int)", "fix_items(Vector{Int})"]
    "The way from a method to the reason of its bytes: what each step does."
    function read_way(slot)
        number = Compiler.get_number!(program.names, slot)
        return [part.text for part in Compiler.list_byte_parts(program, Compiler.find_call_bytes!(program, [number]), number)]
    end
    unknown = "makes a value of the type `Vector{Int}`, and the compiler does not know how many bytes"
    ways = ["make_two(Int)" => [], "choose(Int)" => [], "cut(Int)" => [],
            "loop_calls(Int)" => ["calls make_counter(Int), in a loop"],
            "loop_makes(Int)" => ["makes a value of the type `Vector{Int}`, in a loop"],
            "measure_loop(Int)" => ["makes a value of the type `Vector{Int}`, in a loop"],
            "check_room(Int)" => [unknown],
            "use_large(Int)" => ["calls make_large(Int), and the sum of the bytes is too large"],
            "make_text(Int)" => ["makes a value of the type `String`, and the compiler does not know how many bytes"],
            "grow(Int)" => ["calls grow(Int), which is in the same cycle of calls"],
            "copy_items(Vector{Int})" => [unknown], "fix_items(Vector{Int})" => [unknown],
            "use_copy(Int)" => ["calls copy_items(Vector{Int})", "declares `makes` with bytes that depend on its arguments"],
            "use_fixed(Int)" => ["calls fix_items(Vector{Int})", "declares `makes`"],
            "cut_other(Int)" => ["calls cut(Int)", "declares `makes`"],
            "call_value(Function)" => ["calls a value, whose code the run finds", ""]]
    @test [slot => read_way(slot) for slot in first.(ways)] == ways
    # A caller reads the word of a set as a yes, also when the method breaks it. The number of the method itself is that of its own steps.
    broken = """
        function make_list(n::Int)::Int
            keeps(makes_nothing)
            return length([n])
        end
        function use_list(n::Int)::Int
            return make_list(n) + length([n, n])
        end
        function climb(n::Int)::Int
            keeps(makes_nothing)
            if n == 0
                return length([n])
            end
            return climb_other(n - 1)
        end
        function climb_other(n::Int)::Int
            return climb(n) + length([n])
        end
        """
    program = ask_about(broken)
    @test Set(first.(find_errors(program))) == Set(["climb(Int)", "make_list(Int)"])
    @test read_made_bytes(program, ["make_list(Int)", "use_list(Int)", "climb(Int)", "climb_other(Int)"]) == [56, 64, 112, 56]
    # The search reads each method one time, also when it has to wait for the facts of each one. So four times the methods need about four times the memory.
    function measure_search(count)
        program = ask_about(join("function f$index(n::Int)::Int\n    return length([n, $index])\nend\n" for index in 1:count))
        get_size() = Giulia.CompilerMemory.get_used_size(Giulia.CompilerMemory.get_region(program))
        size = get_size()
        @test read_made_bytes(program, ["f$index(Int)" for index in 1:count]) == fill(64, count)
        return get_size() - size
    end
    @test measure_search(400) < 6 * measure_search(100)
end

@testset "each exact code of a method with type parameters has a depth of its own" begin
    program = ask_about("""
        struct Pair{T}
            first::T
            second::T
        end
        function sum_parts(value::Int)::Int
            return value
        end
        # The parts of a pair have another type, so this is no cycle of calls.
        function sum_parts(pair::Pair{T})::Int where {T}
            return sum_parts(pair.first) + sum_parts(pair.second)
        end
        function sum_all()::Int
            return sum_parts(Pair(Pair(1, 2), Pair(3, 4)))
        end
        # Two calls with an `Int` can wait, and then two with a `String`.
        function count_parts(value::T, count::Int)::Int where {T}
            declares(ends, depth = 2)
            if count == 0
                return 1
            elseif count == 2
                return count_parts("b", 1)
            end
            return count_parts(value, count - 1)
        end
        function count_all()::Int
            return count_parts(1, 3)
        end
        """)
    @test find_errors(program) == []
    depths = ["sum_all()" => 4, "sum_parts(Pair) where {Pair{Int}}" => 3, "sum_parts(Pair) where {Int}" => 2, "sum_parts(Int)" => 1,
              "count_all()" => 5, "count_parts(Any, Int) where {Int}" => 4, "count_parts(Any, Int) where {String}" => 2,
              # A method without types is no code.
              "sum_parts(Pair)" => 0]
    @test read_call_depths(program, first.(depths)) == last.(depths)
end

@testset "a fact that rests on a promise says so, and a caller reads what a method keeps" begin
    source = OPEN_SHAPES * """
        const Quiet = restrictions(no_outside_effect, reads_only)
        function promise(shape::Shape)
            declares(no_outside_effect)
            declares(reads_only)
            declares(throws_nothing)
            return describe(shape)
        end
        function use(holder::Holder, box::Box)
            return promise(box)
        end
        function use_twice(box::Box)
            return use(Holder(1), box) + 1
        end
        function plain(box::Box)
            return describe(box)
        end
        function check_use(box::Box)
            requires(promise(box) == 1)
            return 1
        end
        function catch_all(box::Box)
            try
                return promise(box)
            catch
                return 0
            end
        end
        function throw_again(box::Box)
            try
                return promise(box)
            catch
                rethrow()
            end
        end
        function walk(items::Vector{Int}, box::Box)
            for item in items
                promise(box)
            end
            return 1
        end
        function count_down(count::Int)
            while count > 0
                declares(ends, measure = count)
                count = count - 1
            end
            return count
        end
        function use_count(count::Int)
            return count_down(count)
        end
        function is_even(box::Box, count::Int)::Bool
            return count == 0 || is_odd(box, count - 1)
        end
        function is_odd(box::Box, count::Int)::Bool
            return count != 0 && promise(box) == 1 && is_even(box, count - 1)
        end
        """
    program = ask_about(source)
    (; FACT_YES, FACT_NO, FACT_UNKNOWN, FACT_DECLARED_YES, FACT_READS_ONLY, FACT_NO_OUTSIDE_EFFECT, FACT_ENDS, FACT_SAME_RESULT, FACT_THROWS_NOTHING, FACT_EXACT_TYPES) =
        (; (name => getfield(Compiler, name) for name in names(Compiler; all = true) if startswith(string(name), "FACT_"))...)
    "The value of a fact of a method, and the step that brings the promise: its kind and its method."
    function read_fact(slot, fact)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        summary.promises[fact] == 0 && return (summary.values[fact], nothing)
        step = Compiler.find_cause_step(program, Compiler.get_number!(program.names, slot), summary.promises[fact])
        return (summary.values[fact], (step.kind, Compiler.is_call_step(step.kind) ? program.names.texts[step.name] : ""))
    end
    (; STEP_CALL, STEP_SIDE_CALL, STEP_FOR, STEP_RETHROW) = Compiler
    call = (STEP_CALL, "promise(Shape)")
    # The declared value is itself the promise. The mark goes up through each call.
    @test read_fact("promise(Shape)", FACT_NO_OUTSIDE_EFFECT) == (FACT_DECLARED_YES, nothing)
    for fact in (FACT_NO_OUTSIDE_EFFECT, FACT_READS_ONLY, FACT_THROWS_NOTHING)
        @test read_fact("use(Holder, Box)", fact) == (FACT_YES, call)
        @test read_fact("use_twice(Box)", fact) == (FACT_YES, (STEP_CALL, "use(Holder, Box)"))
        @test read_fact("plain(Box)", fact) == (FACT_YES, nothing)
    end
    # No declaration says "exact types", so no promise is in it.
    @test read_fact("use(Holder, Box)", FACT_EXACT_TYPES) == (FACT_NO, nothing)
    # The rule of a condition accepts a promise, and the run of the method runs its conditions.
    @test read_fact("check_use(Box)", FACT_READS_ONLY) == read_fact("check_use(Box)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, (STEP_SIDE_CALL, "promise(Shape)"))
    # A `catch` takes each exception, so nothing rests on what the method in the `try` declares, unless `rethrow()` throws it again.
    @test read_fact("catch_all(Box)", FACT_THROWS_NOTHING) == (FACT_YES, nothing)
    @test read_fact("throw_again(Box)", FACT_THROWS_NOTHING) == (FACT_YES, (STEP_RETHROW, ""))
    # A `for` ends when its body does not change the array, and here a declaration says it.
    @test read_fact("walk(Vector{Int}, Box)", FACT_ENDS) == (FACT_UNKNOWN, (STEP_FOR, ""))
    # A measure is a promise.
    @test read_fact("count_down(Int)", FACT_ENDS) == (FACT_DECLARED_YES, nothing)
    @test read_fact("use_count(Int)", FACT_ENDS) == (FACT_YES, (STEP_CALL, "count_down(Int)"))
    # In a cycle of calls, each method gets the mark of each other one.
    @test read_fact("is_odd(Box, Int)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, call)
    @test read_fact("is_even(Box, Int)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, (STEP_CALL, "is_odd(Box, Int)"))

    "Give a method another text, and return the methods whose summary and whose rules the compiler computed again."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        foreach(slot -> get_answer(program, Compiler.ASK_SUMMARY, slot), ("use_twice(Box)", "is_even(Box, Int)", "walk(Vector{Int}, Box)"))
        list_computed(kind) = sort!([program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == kind])
        return list_computed(Compiler.ASK_SUMMARY), list_computed(Compiler.ASK_FUNCTION)
    end
    # `use` keeps the two facts now. It breaks its set, and has the error. Its caller reads that `use` keeps them.
    kept = "function use(holder::Holder, box::Box)\n keeps(Quiet)\n return promise(box)\nend"
    edit("use(Holder, Box)", kept)
    @test read_fact("use(Holder, Box)", FACT_READS_ONLY) == read_fact("use(Holder, Box)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, call)
    @test read_fact("use_twice(Box)", FACT_READS_ONLY) == read_fact("use_twice(Box)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, nothing)
    @test read_fact("use_twice(Box)", FACT_THROWS_NOTHING) == (FACT_YES, (STEP_CALL, "use(Holder, Box)"))
    edit("use_twice(Box)", "function use_twice(box::Box)\n keeps(Quiet)\n return use(Holder(1), box) + 1\nend")
    # An edit of the body of a method that keeps a set runs the rule of no caller again, also when the edit breaks the set.
    for body in ("return promise(box) + 2", "return Int(ccall((:getppid, LIBC), Cint, ()))", "GC.gc()\n return 1")
        _, functions = edit("use(Holder, Box)", replace(kept, "return promise(box)" => body))
        @test functions == ["use(Holder, Box)"]
        @test read_fact("use_twice(Box)", FACT_READS_ONLY) == read_fact("use_twice(Box)", FACT_NO_OUTSIDE_EFFECT) == (FACT_YES, nothing)
    end
    # A method that gives the same result each time has no effect outside of the program, so its callers read the two facts from the one word.
    edit("use(Holder, Box)", "function use(holder::Holder, box::Box)\n keeps(same_result)\n return Int(ccall((:getppid, LIBC), Cint, ()))\nend")
    @test read_fact("use(Holder, Box)", FACT_NO_OUTSIDE_EFFECT) == read_fact("use(Holder, Box)", FACT_SAME_RESULT) == (FACT_NO, nothing)
    @test read_fact("use_twice(Box)", FACT_NO_OUTSIDE_EFFECT) == read_fact("use_twice(Box)", FACT_SAME_RESULT) == (FACT_YES, nothing)
end

@testset "a new method of a function with a set runs the rule of no caller again" begin
    source = """
        const Quiet = restrictions(no_outside_effect, reads_only)
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        struct Circle <: Shape
            size::Int
        end
        struct Group <: Shape
            items::Vector{Shape}
        end
        keeps(describe, Quiet, ends)
        function describe(shape::Box)
            return shape.size
        end
        keeps(use, Quiet, ends)
        function use(shape::Shape)
            return describe(shape)
        end
        function use_twice(shape::Shape)
            keeps(Quiet, ends)
            return use(shape) + use(shape)
        end
        """
    program = ask_about(source)
    list_methods_with_errors() = [slot for slot in list_all_methods(program) if !isempty(Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, slot)).error_nodes)]
    "Give a slot another text, and return the methods whose bodies and whose rules the compiler computed again, and the methods with an error."
    function edit(slot, text)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        Compiler.update_program!(program)
        list_computed(kind) = sort!([program.names.texts[question.name] for question in program.questions[program.computed] if question.kind == kind])
        return (; bodies = list_computed(Compiler.ASK_BODY), rules = list_computed(Compiler.ASK_FUNCTION), errors = list_methods_with_errors())
    end
    alone(slot, errors...) = (; bodies = [slot], rules = [slot], errors = collect(String, errors))
    @test isempty(list_methods_with_errors())
    # A new method that keeps the set, one that breaks it, and one that is in a cycle of calls through the selection.
    @test edit("describe(Circle)", "function describe(shape::Circle)\n return shape.size * 3\nend") == alone("describe(Circle)")
    @test edit("describe(Circle)", "function describe(shape::Circle)\n GC.gc()\n return 1\nend") == alone("describe(Circle)", "describe(Circle)")
    @test edit("describe(Circle)", "") == (; bodies = ["describe(Circle)"], rules = ["describe(Circle)"], errors = String[])
    added = edit("describe(Group)", "function describe(shape::Group)::Int\n return use(shape.items[1])\nend")
    @test added.bodies == ["describe(Group)"] && added.errors == ["describe(Group)", "use(Shape)"]
    @test get_answer(program, Compiler.ASK_CYCLES, "module") == "describe(Group)\nselect describe(Shape)\nselect use(Shape)\nuse(Shape)"
    # The set of the function changes: no body is checked again. Without `ends` in the set, nobody knows that the call ends, and no cycle has the call.
    changed = edit("keeps describe", "keeps(describe, Quiet)")
    @test isempty(changed.bodies) && changed.errors == ["use(Shape)"] && get_answer(program, Compiler.ASK_CYCLES, "module") == ""
    changed = edit("keeps describe", "")
    @test isempty(changed.bodies) && changed.errors == ["use(Shape)"]
end

@testset "the promises of a cycle of calls come after its values" begin
    source = """
        abstract type Shape end
        struct Box <: Shape
            size::Int
        end
        function describe(shape::Box)
            return shape.size
        end
        function promise(shape::Shape)
            declares(no_outside_effect)
            return describe(shape)
        end
        function search(count::Int)
            while count > 3
                count = count - 1
            end
            return count
        end
        # `b` ends by a measure until the compiler finds that `c` calls `search`.
        function a(count::Int)::Int
            return c(count - 1)
        end
        function b(count::Int)::Int
            while count > 5
                declares(ends, measure = count)
                count = count - 1
            end
            return a(count)
        end
        function c(count::Int)::Int
            declares(ends, measure = count)
            return b(count - 1) + search(count)
        end
        # The first step of `d` that rests on a promise is the call of `e`, but the promise is in its last call.
        function d(box::Box, count::Int)::Int
            if count == 0 || e(box, count - 1) == 0
                return 0
            end
            return promise(box)
        end
        function e(box::Box, count::Int)::Int
            return f(box, count)
        end
        function f(box::Box, count::Int)::Int
            return d(box, count)
        end
        """
    program = ask_about(source)
    "The value of a fact of a method, and the step that brings the promise."
    function read_fact(slot, fact)
        summary = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
        return summary.values[fact], summary.promises[fact]
    end
    for slot in ("a(Int)", "b(Int)", "c(Int)")
        @test (slot, read_fact(slot, Compiler.FACT_ENDS)) == (slot, (Compiler.FACT_UNKNOWN, 0))
    end
    for (slot, way) in ("d(Box, Int)" => ["d(Box, Int)", "promise(Shape)"], "f(Box, Int)" => ["f(Box, Int)", "d(Box, Int)", "promise(Shape)"],
                        "e(Box, Int)" => ["e(Box, Int)", "f(Box, Int)", "d(Box, Int)", "promise(Shape)"])
        @test read_fact(slot, Compiler.FACT_NO_OUTSIDE_EFFECT)[1] == Compiler.FACT_YES
        parts = Compiler.list_cause_parts(program, Compiler.get_number!(program.names, slot), Compiler.FACT_NO_OUTSIDE_EFFECT)
        @test (slot, [program.names.texts[part.method] for part in parts]) == (slot, way)
    end
end

"The text of a method with a `keeps` after its `declares`."
function add_restrictions(text, words)
    lines = split(text, '\n')
    place = something(findfirst(!contains(r"^ *(requires|provides|declares)\("), lines[2:end]))
    return join([lines[1:place]; " keeps($(join(words, ", ")))"; lines[place+1:end]], '\n')
end

@testset "a method keeps each fact that the compiler shows, and its machine code stays the same" begin
    random = MersenneTwister(3)
    facts = [(word, Compiler.find_restricted_fact(word)) for word in RESTRICTIONS]
    kept = Dict(word => 0 for word in RESTRICTIONS)
    for _ in 1:4
        definitions = read_definitions(first(make_language_program(random)) * C_PROGRAM)
        program = ask_about(join((definition.text for definition in definitions), '\n'))
        "The words that the compiler shows for a method and for its default values, or none for a method that can have no `keeps`."
        function find_shown_words(definition)
            slot = get_slot(definition)
            definition isa Giulia.FunctionDefinition && isempty(definition.keywords) && get_answer(program, Compiler.ASK_CODE, slot) != "" || return String[]
            number = Compiler.get_number!(program.names, slot)
            default_slots = [program.names.texts[code.slot] for code in Compiler.list_default_codes(program, number, Compiler.ask_tree(program, number))]
            return [word for (word, fact) in facts if all(part -> Compiler.is_shown_fact(get_answer(program, Compiler.get_fact_question(fact), part)), [slot; default_slots])]
        end
        "The machine code of a method: the text for LLVM and the names of its slots."
        function read_code(program, slot)
            code = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot))
            return program.names.texts[code.slots], code.text
        end
        words = Dict(get_slot(definition) => find_shown_words(definition) for definition in definitions)
        texts = [isempty(words[get_slot(definition)]) ? definition.text : add_restrictions(definition.text, words[get_slot(definition)]) for definition in definitions]
        other = ask_about(join(texts, '\n'))
        for (slot, shown) in words
            isempty(shown) && continue
            foreach(word -> kept[word] += 1, shown)
            @test (slot, read_code(other, slot)) == (slot, read_code(program, slot))
        end
        foreach(free_program!, (program, other))
    end
    @test all(>=(5), values(kept))
end

@testset "a long list of texts has the order of its bytes" begin
    random = MersenneTwister(5)
    for count in (0, 1, 16, 17, 100, 1000)
        texts = [join(rand(random, ['a', 'b', 'Z', ' ', '(', 'é'], rand(random, 0:6))) for _ in 1:count]
        sorted = copy(texts)
        CompilerInJulia.sort_texts!(sorted)
        @test sorted == sort(texts; by = codeunits)
    end
end

# The kept program still has the questions about the slots that the compiler made for `Point`, and the next program has no `Point`.
@testset "a kept program asks about a struct that an edit took away" begin
    # The call has a value of an open type, so it selects among the methods of `Point` and its default constructor when the program runs.
    constructor = """
        struct Point
            x::Union{Nothing,Mark}
        end
        function make_point(x::Union{Nothing,Mark})
            return Point(x)
        end
        """
    # After the edit, a method still fits the types of the call, so the result type of the selection is known.
    methods = """
        function measure(x::Mark)::Int
            return 1
        end
        function measure(x)::Int
            return 2
        end
        """
    argument = """
        struct Point
            x::Int
        end
        function measure_shape(shape::Union{Mark,Point})
            return measure(shape)
        end
        """
    # The memory of an array has the description of the type `Vector{Point}`.
    array = """
        struct Point
            x::Int
        end
        function make_points()
            points = Point[]
            push!(points, Point(1))
            return points
        end
        """
    for (kept, lost) in (("", constructor), (methods, argument), ("", array))
        questions = Giulia.Questions()
        for text in (kept * lost, kept)
            Giulia.set_program!(questions, Giulia.make_program(read_definitions("struct Mark\nend\n" * text)))
            @test compare_answers(questions, "").different == 0
        end
    end
end

"The access that the system gives to the page at an address of this process, as `/proc/self/maps` writes it, or `nothing` without a mapping."
function get_access(address::Ptr{UInt8})
    for line in eachline("/proc/self/maps")
        range, access = split(line)
        start, stop = (parse(UInt, bound; base = 16) for bound in split(range, '-'))
        start <= UInt(address) < stop && return access
    end
    return nothing
end

@testset "the questions start again when they use too much memory" begin
    program = Giulia.make_program(read_definitions(EXAMPLE))
    first_check = make_checked_program(program)
    (; questions) = first_check
    definitions = copy(program.definitions)
    definitions["wrap(Int)"] = only(read_definitions("function wrap(position::Int)\n    return 0\nend\n"))
    edited = Giulia.Program(definitions)
    known = make_checked_program(edited, first_check)
    old_program, questions.size_limit = questions.program, 0
    old_region = Giulia.CompilerMemory.get_region(old_program)
    checked = make_checked_program(edited, known)
    @test questions.program !== old_program && 0 < Giulia.get_used_size(questions) < questions.size_limit
    # The memory of the old questions goes back to the system at once. Its addresses stay taken, and give no access.
    @test Giulia.CompilerMemory.get_used_size(old_region) == 0
    @test get_access(old_region.start) == "---p"
    @test checked.keys == known.keys
    describe_checks(checks) = Dict(slot => [getfield(check, name) for name in fieldnames(typeof(check))] for (slot, check) in checks)
    @test describe_checks(checked.checks) == describe_checks(known.checks)
    # A program from before the new start gives its definitions again.
    @test Giulia.compute_function_key(Giulia.use_questions!(first_check), "wrap(Int)") == first_check.keys["wrap(Int)"] != known.keys["wrap(Int)"]
end

# A record holds the functions of the compiler that ran as its last read. A record of another compiler can name a question that this compiler
# does not ask, and that question can wait for the question of the record. The compiler runs as Julia code here, because its machine code takes a
# program and an open question only from one region of its memory.
@testset "the comparison of a record looks at the functions of the compiler first" begin
    program = CompilerInJulia.make_program()
    (; names) = program
    part = CompilerInJulia.get_number!(names, "some_function(Int)")
    CompilerInJulia.set_input!(program, CompilerInJulia.ASK_COMPILER_PART, part, "1")
    CompilerInJulia.update_program!(program)
    parts = CompilerInJulia.get_question!(program, CompilerInJulia.ASK_COMPILER_PARTS, CompilerInJulia.get_number!(names, "$part\n"))
    CompilerInJulia.try_answer!(program, parts)
    record = [CompilerInJulia.get_question!(program, CompilerInJulia.ASK_BODY, CompilerInJulia.get_number!(names, "waits(Int)")), 0, parts, program.questions[parts].answer]
    compare() = CompilerInJulia.compare_reads!(program, CompilerInJulia.make_open_question(1), record)
    # The same functions: the comparison asks the first question of the record, which has no answer yet.
    @test compare() == record[1]
    # Another version of a function: the record does not fit, and the comparison asks none of its questions.
    CompilerInJulia.set_input!(program, CompilerInJulia.ASK_COMPILER_PART, part, "2")
    CompilerInJulia.update_program!(program)
    @test compare() == CompilerInJulia.READS_DIFFER
end

# A question about the whole program reads one answer for each method. So a computation, a comparison and an edit must not walk through all its reads for each one.
@testset "a question with many reads looks at each read a few times" begin
    program = CompilerInJulia.make_program()
    function make_input(name)
        number = CompilerInJulia.get_number!(program.names, name)
        CompilerInJulia.set_input!(program, CompilerInJulia.ASK_SETTING, number, name)
        return CompilerInJulia.get_question!(program, CompilerInJulia.ASK_SETTING, number)
    end
    first, second, third = make_input.(("first", "second", "third"))
    # The comparison stops at a read of a chain without an answer, and continues there and not at the first read.
    waits = CompilerInJulia.get_question!(program, CompilerInJulia.ASK_BODY, CompilerInJulia.get_number!(program.names, "waits(Int)"))
    open = CompilerInJulia.make_open_question(waits)
    get_answer_number(number) = program.questions[number].answer
    record = [first, get_answer_number(first), waits, get_answer_number(second), third, get_answer_number(third)]
    @test CompilerInJulia.compare_reads!(program, open, record) == waits && open.place == 3
    CompilerInJulia.set_answer!(program, waits, Int[], get_answer_number(second), false)
    @test CompilerInJulia.compare_reads!(program, open, record) == CompilerInJulia.READS_FIT && open.place == 7

    # A computation inside of another one reads the same question. The list of each one has it one time, also when the outer one reads it again.
    start_computation() = (push!(program.open_reads, Int[]); push!(program.open_marks, CompilerInJulia.start_mark!(program)))
    end_computation() = (pop!(program.open_marks); pop!(program.open_reads))
    start_computation()
    foreach(number -> CompilerInJulia.add_read!(program, number), (first, second, first))
    start_computation()
    foreach(number -> CompilerInJulia.add_read!(program, number), (second, third, second))
    @test end_computation() == [second, third]
    foreach(number -> CompilerInJulia.add_read!(program, number), (second, third, third, first))
    @test end_computation() == [first, second, third]

    # An answer with another record: each question knows its readers.
    get_readers(number) = program.questions[number].readers
    CompilerInJulia.set_answer!(program, waits, [first, 1, second, 1], 1, false)
    CompilerInJulia.set_answer!(program, waits, [second, 1, third, 1], 1, false)
    @test (get_readers(first), get_readers(second), get_readers(third)) == (Int[], [waits], [waits])
end

@testset "an edit changes only the groups of the methods that came or went" begin
    program = Compiler.make_program()
    get_slot_text(index) = "f$index(Int)"
    set_text!(index, text) = Compiler.set_definition!(program, Compiler.get_number!(program.names, get_slot_text(index)), text)
    make_function(index, value = 1) = "function f$index(x::Int)\n    return x + $value\nend\n"
    get_group(index) = string(Compiler.find_method_group(program, Compiler.get_number!(program.names, get_slot_text(index))))
    "Make some edits, and return the names of the groups whose methods are not as before."
    function edit(changes...)
        read_groups() = Dict(group => get_answer(program, Compiler.ASK_GROUP_METHODS, group) for group in string.(1:Compiler.METHOD_GROUP_COUNT))
        before = read_groups()
        foreach(((index, text),) -> set_text!(index, text), changes)
        Compiler.update_program!(program)
        @test isempty(program.changed_methods)
        return Set(group for (group, methods) in read_groups() if methods != before[group])
    end
    expect_methods(indices) = @test list_all_methods(program) == sort!(get_slot_text.(indices))
    get_groups() = split(get_answer(program, Compiler.ASK_METHOD_GROUPS, "module"), '\n'; keepempty = false)

    # More methods than groups, so a group has more than one.
    indices = collect(1:600)
    @test edit((index => make_function(index) for index in indices)...) == Set(get_group.(indices))
    expect_methods(indices)
    @test length(get_groups()) < 300
    # The edit of a method takes it away and puts it back.
    @test isempty(edit(1 => "", 1 => make_function(1, 2)))
    @test isempty(edit(1 => make_function(1, 3)))
    # One method goes and comes, one goes, and a new one comes.
    @test edit(1 => "", 1 => make_function(1, 4), 2 => "", 601 => make_function(601)) == Set(get_group.((2, 601)))
    expect_methods([1; 3:601])
    # The first method of a group brings the group, and the last one takes it away.
    edit((index => "" for index in 2:601)...)
    expect_methods([1])
    @test get_groups() == [get_group(1)]
    @test edit(1 => "") == Set([get_group(1)])
    @test isempty(get_groups())
end

@testset "an edit that changes the cycles of calls reaches the methods of these cycles" begin
    make_function(index, called) = "function f$index(x::Int)::Int\n    return $called\nend\n"
    program = ask_about(join(make_function(index, "x + 1") for index in 1:20))
    foreach(slot -> get_answer(program, Compiler.ASK_SUMMARY, slot), list_all_methods(program))
    "Let a method call another one, and return the kinds of the questions that the update computed."
    function edit(index, called)
        empty!(program.computed)
        Compiler.set_definition!(program, Compiler.get_number!(program.names, "f$index(Int)"), make_function(index, called))
        Compiler.update_program!(program)
        return Set(question.kind for question in program.questions[program.computed])
    end
    get_cycle(index) = get_answer(program, Compiler.ASK_CYCLE, "f$index(Int)")
    @test !(Compiler.ASK_CYCLE in edit(1, "f2(x)"))
    @test Compiler.ASK_CYCLE in edit(2, "f1(x)")
    @test get_cycle(1) == get_cycle(2) == "f1(Int)\nf2(Int)"
    @test get_cycle(3) == ""
    # The cycles are those from before the first edit, so each kept answer holds again.
    @test !(Compiler.ASK_CYCLE in edit(2, "f3(x)"))
    @test get_cycle(1) == get_cycle(2) == ""
end

@testset "a group has the calls of each of its methods" begin
    program = Compiler.make_program()
    texts = ["function leaf(x::Int)\n    return x + 1\nend\n", "function caller(x::Int)\n    return other(x) + leaf(x) + leaf(1)\nend\n",
             "function other(x::Int)\n    return leaf(x)\nend\n"]
    slots = Compiler.get_number!.(Ref(program.names), ["leaf(Int)", "caller(Int)", "other(Int)"])
    foreach((slot, text) -> Compiler.set_definition!(program, slot, text), slots, texts)
    Compiler.update_program!(program)
    # The three methods are in one group here, because the answer about a group reads only the list of its methods.
    Compiler.set_input!(program, Compiler.ASK_GROUP_METHODS, Compiler.get_number!(program.names, "1"), "caller(Int)\nleaf(Int)\nother(Int)")
    Compiler.update_program!(program)
    @test get_answer(program, Compiler.ASK_GROUP_CALLS, "1") == "caller(Int)\nleaf(Int)\nother(Int)\n\nleaf(Int)\n\nother(Int)\nleaf(Int)"
end

@testset "an answer from a circle of questions is a text that its readers can read" begin
    program = Compiler.make_program()
    slot = Compiler.get_number!(program.names, "f(Vector{Int})")
    Compiler.set_definition!(program, slot, "function f(values::Vector{Int})\n    requires(length(values) > 0)\n    return values[1]\nend\n")
    Compiler.update_program!(program)
    # No question about the cycles has an answer, and the questions wait in a circle.
    program.questions[Compiler.get_question!(program, Compiler.ASK_BODY, slot)].answer = 0
    Compiler.set_question_state!(program, Compiler.get_question!(program, Compiler.ASK_BODY, slot), Compiler.STATE_NEW)
    program.circle = [slot]
    @test !Compiler.read_summary(Compiler.compute_summary(program, slot)).is_known
    program.needed = 0
    @test Compiler.read_function_answer(program, Compiler.compute_function(program, slot)) isa Compiler.FunctionAnswer
    program.needed = 0
    program.circle = Int[]
end

# Each place where a value of an exact type goes to a place of an open type, and the values that only an exception needs. The name of a method says whether it takes memory.
const MEMORY_OF_PLACES = """
    const LEVEL = ScopedValue(0)
    const OPEN_LEVEL = ScopedValue{Union{Int, Nothing}}(nothing)
    const NUMBER_LEVEL = ScopedValue{Union{Int, Nothing}}(1)
    const NAME_LEVEL = ScopedValue{Union{Symbol, Nothing}}(:name)
    const TEXT_LEVEL = ScopedValue{Any}("a text")
    function reads_level(count::Int)
        return LEVEL[] + count
    end
    function reads_open_level(count::Int)
        return OPEN_LEVEL[] === nothing || TEXT_LEVEL[] === nothing
    end
    function reads_text_in_level(text::String)
        return with(reads_text_level, TEXT_LEVEL => text)
    end
    function reads_text_level()
        return TEXT_LEVEL[] isa String
    end
    function reads_first_number()
        return NUMBER_LEVEL[] === nothing
    end
    function makes_box_of_first_value()
        return NAME_LEVEL[] === nothing
    end
    function makes_box_of_level(count::Int)
        return with(() -> count, LEVEL => count)
    end
    function reads_first_item(items::Vector{Int})
        return popfirst!(items)
    end
    function makes_box_for_invoke(count::Int)
        return invoke(reads_exact_parts, Tuple{Any}, count)
    end
    abstract type Table end
    struct Row <: Table
        values::Vector{Int}
    end
    struct Grid
        values::Vector{Int}
    end
    struct Line
        values::Vector{Int}
    end
    mutable struct Place
        size::Union{Float64,Nothing}
    end
    function Base.setindex!(table::Table, value::Int, index::Int)
        return nothing
    end
    function Base.setindex!(grid::Grid, value, index::Int)
        return nothing
    end
    function Base.setindex!(line::Line, value::Int, index)
        return nothing
    end
    function makes_box_of_object(row::Row)
        row[1] = 2
        return 0
    end
    function makes_box_of_value(grid::Grid, count::Int)
        grid[1] = count
        return 0
    end
    function makes_box_of_index(line::Line, count::Int)
        line[count] = 2
        return 0
    end
    function makes_box_of_changed_number(place::Place)
        place.size = 1
        return 0
    end
    function reads_numbers_of_text(grid::Grid, line::Line, place::Place)
        grid[1] = 2
        line[1] = 2
        place.size = 1.5
        return 0
    end
    function makes_box_of_argument(count::Int)
        size = count
        count = nothing
        return size
    end
    function makes_box_of_typed_value(value)
        return (value::Tuple{Int,Any})[1]
    end
    function makes_box_for_call(action::Function, count::Int)
        return action(count) isa Int
    end
    function makes_box_of_inner_part(value)
        if value isa Tuple{Int,Tuple{Int,Any}}
            return value[1]
        end
        return 0
    end
    function makes_box_of_compared_pair(pair::Tuple{Int,Any}, value)
        return pair == value
    end
    function makes_box_of_added_part(pair::Tuple{Int,Any}, value)
        return (pair[1] + value) isa Int
    end
    function makes_symbol(text::String)
        return Symbol(text) === :name
    end
    function makes_exception(items::Vector{Int})
        try
            return items[1]
        catch exception
            return 0
        end
    end
    struct Near
        pair::Tuple{Int,Any}
        place::Tuple{Int,Int}
    end
    struct Far
        pair::Tuple{Int,Any}
        place::Tuple{Int,Int}
    end
    function makes_box_of_found_pair(value)
        return value.pair[1]
    end
    function reads_found_place(value)
        return value.place[1]
    end
    function reads_symbol(name::Symbol)
        return name === :name
    end
    function reads_exact_parts(value)
        if value isa Tuple{Int,Tuple{Int,Int}}
            return value[1]
        end
        return 0
    end
    function reads_typed_value(count::Int)
        return (count::Any) + 1
    end
    function finds_item(items::Vector{String}, name::String)
        for index in 1:length(items)
            if items[index] == name
                return index
            end
        end
        text = String(copy([UInt8(110), UInt8(111)]))
        error(text)
    end
    function makes_text_before_return(items::Vector{String}, name::String)
        text = String(copy([UInt8(110), UInt8(111)]))
        for index in 1:length(items)
            if items[index] == name
                return index
            end
        end
        error(text)
    end
    """

@testset "a method takes memory in each place where its fact says so, and in no other one" begin
    program = ask_about(MEMORY_OF_PLACES)
    @test find_memory_differences(program) == []
    slots = filter(slot -> occursin(r"^(makes|reads|finds)_", slot), get_slots(program))
    @test length(slots) == 29
    for slot in slots
        expected = startswith(slot, "makes_") ? Compiler.FACT_NO : Compiler.FACT_YES
        @test (slot, Compiler.read_fact_value(get_answer(program, Compiler.ASK_MAKES_NOTHING, slot))) == (slot, expected)
    end
end

@testset "the kind and the supertype of a definition are the ones of its whole tree" begin
    program = ask_about("""
        const LIMIT = 10
        abstract type Shape end
        abstract type Round <: Shape end
        struct Circle <: Round
            size::Int
        end
        mutable struct Counter
            count::Int
        end
        struct Empty end
        function count_up!(counter::Counter)
            counter.count = counter.count + LIMIT
            return Circle(counter.count)
        end
        """)
    slots = Compiler.get_number!.(Ref(program.names), ["LIMIT", "Shape", "Round", "Circle", "Counter", "Empty", "count_up!(Counter)", "Missing"])
    trees = Compiler.ask_tree.(Ref(program), slots)
    @test Compiler.ask_tree_kind.(Ref(program), slots) == [tree.kind for tree in trees]
    @test Compiler.ask_supertype.(Ref(program), slots) == Compiler.get_supertype.(trees)
    @test allunique(Compiler.ask_tree_kind.(Ref(program), slots[[1, 2, 4, 5, 7, 8]]))
    @test program.names.texts[Compiler.ask_supertype.(Ref(program), slots[2:5])] == ["Any", "Shape", "Round", "Any"]
    @test Compiler.has_layout.(Ref(program), slots) == [false, false, false, true, true, true, false, false]
end
