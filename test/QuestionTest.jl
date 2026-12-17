# Checks what the system computes again after an edit, and that a kept answer is always the one of a new computation.

using Giulia: run_branch_tests!

load_helpers("Example", "LanguageRun", "LanguageText", "NamedProgram", "RandomEdit", "RandomLanguageProgram", "ServerUse")

# The compiler as a program, the place of the machine code of its functions by their texts for LLVM, and for each function the number of
# the answer that its machine code comes from.
const COMPILER_PROGRAM = ask_about(CompilerInJulia.SOURCE)
const PART_CODES = Dict{String,Ptr{UInt8}}()
const PART_ANSWERS = zeros(Int, length(Compiler.PART_NAMES))
const PART_NUMBERS = Dict(name => length(Compiler.PART_NAMES) + 1 - index for (index, name) in enumerate(Compiler.PART_NAMES))
find_part(name) = findfirst(==(name), Compiler.PART_NAMES)

"Give each function of the compiler whose code has another answer now to `action`: its number and its text for LLVM."
function update_parts!(action)
    for (index, slot) in enumerate(Compiler.PART_NAMES)
        name = Compiler.get_number!(COMPILER_PROGRAM.names, slot)
        number = Compiler.get_question!(COMPILER_PROGRAM, Compiler.ASK_CODE, name)
        Compiler.find_answer!(COMPILER_PROGRAM, number)
        (; answer) = COMPILER_PROGRAM.questions[number]
        answer == PART_ANSWERS[index] && continue
        PART_ANSWERS[index] = answer
        action(index, Giulia.compute_llvm_text(Compiler, COMPILER_PROGRAM, name, PART_NUMBERS))
    end
end
update_parts!((index, text) -> PART_CODES[text] = Compiler.get_part_code(index))

"""
Give a function of the compiler another text, and say it to the questions about a program. The compiler that runs compiles this text. The
function gets new machine code, and so does each function that has a copy of it.
"""
function change_compiler!(questions, name, text)
    Compiler.set_definition!(COMPILER_PROGRAM, Compiler.get_number!(COMPILER_PROGRAM.names, name), text)
    Compiler.update_program!(COMPILER_PROGRAM)
    update_parts!() do index, llvm_text
        Compiler.set_part_code!(index, get!(() -> only(Compiler.map_code([make_block(llvm_text)])), PART_CODES, llvm_text))
    end
    (; program) = questions
    version = Compiler.PART_VERSIONS[find_part(name)] = Compiler.compute_part_version(text)
    Compiler.set_input!(program, Compiler.ASK_COMPILER_PART, Compiler.get_number!(program.names, name), version)
end

get_part_text(name) = Compiler.PART_TEXTS[find_part(name)]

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
    number = get_program_number(server.store, "main")
    known === nothing || Giulia.make_branch_state!(server, "main", known, number, get_program(server.store, number))
    report = run_branch_tests!(server, "main")
    (; checked) = server.branches["main"]
    (; program) = checked.questions
    analysed = [get_name(program, question) for question in program.questions[program.computed] if question.kind == Compiler.ASK_FUNCTION]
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

# Functions of the compiler with another text. Each one gives another answer.
const COMPILER_CHANGES = [
    "write_less!(LlvmWriter, Node)" => ("lt " => "lt  "),
    "write_plus!(LlvmWriter, Node)" => ("add " => "add  "),
    "write_if!(LlvmWriter, Node)" => ("then" => "yes"),
    "find_equality_type!(FunctionChecker, Node)" => ("it gets" => "but it gets"),
    "add_missing_function!(FunctionChecker, Node, Int)" => ("there is no" => "the program has no"),
    "compute_layout(Program, Int)" => ("\"{ \"" => "\"{  \""),
    "compute_copy(Program, Int)" => ("limit + 1" => "limit + 9"),
    "write_stop_helper()" => ("define " => "define  ")]
const IS_CHANGED = fill(false, length(COMPILER_CHANGES))

"Switch a function of `COMPILER_CHANGES` to its other text."
function switch_compiler!(questions, index)
    name, change = COMPILER_CHANGES[index]
    IS_CHANGED[index] = !IS_CHANGED[index]
    change_compiler!(questions, name, IS_CHANGED[index] ? replace_text(get_part_text(name), change) : get_part_text(name))
end

"The kind and the name of a question."
describe_question(program, number) = (question = program.questions[number]; (question.kind, get_name(program, question)))

"""
The answer to each question that the definitions of a program and their code need, with the questions that it read. The numbers of the
sets of compiler functions are different in each program, so such a set has the names of its functions.
"""
function collect_answers(questions)
    (; program) = questions
    answers = Dict()
    function describe_read(number)
        kind, name = describe_question(program, number)
        kind == Compiler.ASK_COMPILER_PARTS || return kind, name
        return kind, join(sort!([program.names.texts[parse(Int, part)] for part in split(name, '\n'; keepempty = false)]), '\n')
    end
    get_number(kind, slot) = Compiler.get_question!(program, kind, Compiler.get_number!(program.names, slot))
    waiting = [get_number(Giulia.get_answer_kind(slot), slot) for slot in keys(questions.known.definitions)]
    append!(waiting, (get_number(Compiler.ASK_CODE, slot) for slot in keys(questions.known.definitions) if endswith(slot, ')')))
    foreach(number -> Compiler.find_answer!(program, number), waiting)
    while !isempty(waiting)
        number = pop!(waiting)
        question = program.questions[number]
        key = describe_read(number)
        haskey(answers, key) && continue
        reads = question.reads[1:2:end]
        answer = question.kind == Compiler.ASK_COMPILER_PARTS ? "" : program.answers.texts[question.answer]
        is_current = question.state == Compiler.STATE_VALID && (question.is_in_circle || all(program.questions[question.reads[index]].answer == question.reads[index + 1] for index in 1:2:length(question.reads)))
        answers[key] = (answer, is_current, question.is_in_circle, Set(map(describe_read, reads)))
        append!(waiting, reads)
    end
    return answers
end

const COPY_LIMITS = ("", "0", "8", "60")

"The programs whose definitions the edits take. The same name has another type in each one."
make_programs(random) = [(text = first(make_language_program(random));
                          Dict(get_slot(definition) => definition for definition in read_definitions(text * C_PROGRAM))) for _ in 1:8]

"""
Make random edits of a program, of the compiler and of its setting. After each edit, compare each answer and its record with those
of an empty program. Return how many edits gave a difference.
"""
function compare_questions(random, edit_count)
    questions, difference_count, limit = Giulia.Questions(), 0, ""
    programs = make_programs(random)
    for _ in 1:edit_count
        choice = rand(random)
        if choice < 0.2
            switch_compiler!(questions, rand(random, eachindex(COMPILER_CHANGES)))
        elseif choice < 0.25
            limit = rand(random, COPY_LIMITS)
            set_copy_limit!(questions, limit)
        elseif choice < 0.35
            Giulia.set_program!(questions, Giulia.Program(rand(random, programs)))
        elseif choice < 0.6
            definitions, other = copy(questions.known.definitions), rand(random, programs)
            foreach(slot -> definitions[slot] = other[slot], rand(random, sort!(collect(keys(other))), rand(random, 1:2)))
            Giulia.set_program!(questions, Giulia.Program(definitions))
        else
            definitions = copy(questions.known.definitions)
            for _ in 1:rand(random, 1:2)
                if rand(random) < 0.15 && !isempty(definitions)
                    delete!(definitions, rand(random, sort!(collect(keys(definitions)))))
                else
                    definition = only(read_definitions(make_random_definition(random, Giulia.Program(filter(((_, definition),) -> !(definition isa Giulia.ConstantDefinition), definitions)))))
                    definitions[get_slot(definition)] = definition
                end
            end
            Giulia.set_program!(questions, Giulia.Program(definitions))
        end
        difference_count += is_answer_wrong(questions, limit)
    end
    foreach(index -> switch_compiler!(questions, index), findall(IS_CHANGED))
    return difference_count
end

set_copy_limit!((; program), limit) =
    Compiler.set_input!(program, Compiler.ASK_SETTING, Compiler.get_number!(program.names, "copy limit"), limit)

function is_answer_wrong(questions, limit)
    Compiler.update_program!(questions.program)
    expected = Giulia.Questions()
    set_copy_limit!(expected, limit)
    Giulia.set_program!(expected, questions.known)
    Compiler.update_program!(expected.program)
    kept, new = collect_answers(questions), collect_answers(expected)
    kept == new && return false
    for key in union(keys(kept), keys(new))
        get(kept, key, nothing) == get(new, key, nothing) || println("The answer to $key differs.\nkept: $(get(kept, key, nothing))\nnew:  $(get(new, key, nothing))")
    end
    return true
end

@testset "a kept answer is the one of a new computation" begin
    @test compare_questions(MersenneTwister(3), parse(Int, get(ENV, "GIULIA_EDITS", "500"))) == 0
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
    checked = make_checked_program(edited, known)
    @test questions.program !== old_program && 0 < Giulia.get_used_size(questions) < questions.size_limit
    @test checked.keys == known.keys
    describe_checks(checks) = Dict(slot => [getfield(check, name) for name in fieldnames(typeof(check))] for (slot, check) in checks)
    @test describe_checks(checked.checks) == describe_checks(known.checks)
    # A program from before the new start gives its definitions again.
    @test Giulia.compute_function_key(Giulia.use_questions!(first_check), "wrap(Int)") == first_check.keys["wrap(Int)"] != known.keys["wrap(Int)"]
end
