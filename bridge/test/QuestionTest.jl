# Checks what the system computes again after an edit, and that a kept answer is always the one of a new computation.

"Define a function of the compiler again."
function replace_part!(name, expression)
    Base.delete_method(only(methods(getglobal(NewCompiler, Symbol(first(split(name, '(')))))))     # without it, Julia warns
    Core.eval(NewCompiler, NewCompiler.add_mark(expression, findfirst(==(name), NewCompiler.PART_NAMES)))
end

"Give a function of the compiler another text, and say it to the questions about a program."
function change_compiler!(questions, name, text)
    replace_part!(name, Meta.parse(text))
    set_part_version!(questions, name, text)
end

function set_part_version!(questions, name, text)
    (; program) = questions
    version = NewCompiler.PART_VERSIONS[findfirst(==(name), NewCompiler.PART_NAMES)] = NewCompiler.compute_part_version(text)
    NewCompiler.set_input!(program, NewCompiler.ASK_COMPILER_PART, NewCompiler.get_number!(program.names, name), version)
end

get_part_text(name) = NewCompiler.PART_TEXTS[findfirst(==(name), NewCompiler.PART_NAMES)]

"Change a text at one place or more."
function replace_text(text, change)
    occursin(first(change), text) || error("the text does not hold $(first(change))")
    return replace(text, change)
end

get_name(program, question) = program.names.texts[question.name]

"What a change made the system do: the functions that it analysed and compiled, and the tests that it ran."
function run_change!(change, server)
    known = get(server.branches, "main", nothing)
    known === nothing || empty!(known.checked.questions.program.computed)
    change()
    return Base.invokelatest(run_tests!, server, known)                  # `change` can define functions
end

function run_tests!(server, known)
    number = get_program_number(server.store, "main")
    known === nothing || Giulia.make_branch_state!(server, "main", known, number, get_program(server.store, number))
    report = run_branch_tests!(server, "main")
    (; definitions, program) = server.branches["main"].checked.questions
    questions = [program.questions[number] for number in program.computed]
    return (; analysed = Set(get_name(program, question) for question in questions
                             if question.kind == NewCompiler.ASK_FUNCTION && haskey(definitions, get_name(program, question))),
            compiled = Set(report.compiled), ran = Set(report.ran), stopped = Set(keys(report.obstacles)),
            failed = Set(result.test for result in report.results if result.outcome != Giulia.passed))
end

@testset "the table of section 3 of the plan" begin
    with_server() do server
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
            for slot in keys(get_program(server.store, "main").definitions)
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
        new_less = replace_text(less_text, "write_operation!(writer, node, \"icmp slt \")" =>
                                           "add_value!(writer, [\"xor i1 true, \", write_operation!(writer, node, \"icmp sge \")])")
        check_row(() -> change_compiler!(questions, less, new_less), ["wrap(Int)"], ["wrap(Int)"], reach_wrap)                   # 13
        new_call = replace_text(call_text, "arguments = String[]" => "arguments = copy(String[])")
        check_row(() -> change_compiler!(questions, call, new_call), ["make_state()", "advance(State)", tests...], [], [])       # 14
        # The old compiler comes back, and its answers are known.
        check_row(() -> (change_compiler!(questions, less, less_text); change_compiler!(questions, call, call_text)), [], [], [])
    end
end

# Functions of the compiler with another text. Each one gives another answer.
const COMPILER_CHANGES = [
    "write_less!(LlvmWriter, Node)" => ("icmp slt " => "icmp slt  "),
    "write_plus!(LlvmWriter, Node)" => ("add " => "add  "),
    "write_if!(LlvmWriter, Node)" => ("then" => "yes"),
    "find_equality_type!(FunctionChecker, Node)" => ("it gets" => "but it gets"),
    "add_missing_function!(FunctionChecker, Node, Int)" => ("there is no" => "the program has no"),
    "compute_layout(Program, Int)" => ("\"{ \"" => "\"{  \"")]
const IS_CHANGED = fill(false, length(COMPILER_CHANGES))

"Define each function of `COMPILER_CHANGES` with both texts. `IS_CHANGED` selects one, so that Julia compiles them only one time."
function define_both_texts!()
    for (index, (name, change)) in enumerate(COMPILER_CHANGES)
        (old, new) = (Meta.parse(text) for text in (get_part_text(name), replace_text(get_part_text(name), change)))
        body = Expr(:block, Expr(:if, :($IS_CHANGED[$index]), new.args[2], old.args[2]))
        replace_part!(name, Expr(:function, old.args[1], body))
    end
end

"Switch a function of `COMPILER_CHANGES` to its other text, and say it to the questions about a program."
function switch_compiler!(questions, index)
    name, change = COMPILER_CHANGES[index]
    IS_CHANGED[index] = !IS_CHANGED[index]
    text = IS_CHANGED[index] ? replace_text(get_part_text(name), change) : get_part_text(name)
    set_part_version!(questions, name, text)
end

"The kind and the name of a question."
describe_question(program, number) = (question = program.questions[number]; (question.kind, get_name(program, question)))

"""
The answer to each question that the definitions of a program need, with the questions that it read. The numbers of the sets of
compiler functions are different in each program, so such a set has the names of its functions.
"""
function collect_answers(questions)
    (; program) = questions
    answers = Dict()
    function describe_read(number)
        kind, name = describe_question(program, number)
        kind == NewCompiler.ASK_COMPILER_PARTS || return kind, name
        return kind, join(sort!([program.names.texts[parse(Int, part)] for part in split(name, '\n'; keepempty = false)]), '\n')
    end
    waiting = [NewCompiler.get_question!(program, Giulia.get_answer_kind(slot), NewCompiler.get_number!(program.names, slot)) for slot in keys(questions.definitions)]
    while !isempty(waiting)
        number = pop!(waiting)
        question = program.questions[number]
        key = describe_read(number)
        haskey(answers, key) && continue
        reads = question.reads[1:2:end]
        answer = question.kind == NewCompiler.ASK_COMPILER_PARTS ? "" : program.answers.texts[question.answer]
        is_current = question.state == NewCompiler.STATE_VALID && (question.is_in_circle || all(program.questions[question.reads[index]].answer == question.reads[index + 1] for index in 1:2:length(question.reads)))
        answers[key] = (answer, is_current, question.is_in_circle, Set(map(describe_read, reads)))
        append!(waiting, reads)
    end
    return answers
end

"""
Make random edits of a program and of the compiler. After each edit, compare each answer and its record with those of an empty
program. Return how many edits gave a difference.
"""
function compare_questions(random, edit_count)
    questions, difference_count = Giulia.Questions(), 0
    for _ in 1:edit_count
        if rand(random) < 0.2
            switch_compiler!(questions, rand(random, eachindex(COMPILER_CHANGES)))
        else
            definitions = copy(questions.definitions)
            for _ in 1:rand(random, 1:2)
                if rand(random) < 0.15 && !isempty(definitions)
                    delete!(definitions, rand(random, sort!(collect(keys(definitions)))))
                else
                    definition = only(read_definitions(make_random_definition(random, Giulia.Program(definitions))))
                    definitions[get_slot(definition)] = definition
                end
            end
            Giulia.change_definitions!(questions, definitions)
        end
        difference_count += is_answer_wrong(questions)
    end
    foreach(index -> switch_compiler!(questions, index), findall(IS_CHANGED))
    return difference_count
end

function is_answer_wrong(questions)
    NewCompiler.update_program!(questions.program)
    expected = Giulia.Questions()
    Giulia.change_definitions!(expected, questions.definitions)
    NewCompiler.update_program!(expected.program)
    kept, new = collect_answers(questions), collect_answers(expected)
    kept == new && return false
    for key in union(keys(kept), keys(new))
        get(kept, key, nothing) == get(new, key, nothing) || println("The answer to $key differs.\nkept: $(get(kept, key, nothing))\nnew:  $(get(new, key, nothing))")
    end
    return true
end

@testset "a kept answer is the one of a new computation" begin
    define_both_texts!()
    @test Base.invokelatest(compare_questions, MersenneTwister(3), parse(Int, get(ENV, "GIULIA_EDITS", "1000"))) == 0
    foreach(((name, _),) -> change_compiler!(Giulia.Questions(), name, get_part_text(name)), COMPILER_CHANGES)
end
