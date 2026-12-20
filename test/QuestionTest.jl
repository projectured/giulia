# Checks what the system computes again after an edit, and that a kept answer is always the one of a new computation.

using Giulia: run_branch_tests!

load_helpers("Example", "NamedProgram", "QuestionComparison", "ServerUse")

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

@testset "an edit that lets a function write reaches only the conditions that can call it" begin
    reader = "function get_count(values::Vector{Int})\n return length(values)\nend\n"
    others = "function f(values::Vector{Int})\n requires(get_count(values) > 0)\n return 1\nend\n" *
             "function g(values::Vector{Int})\n return get_count(values)\nend\n" *
             "function h(values::Vector{Int})\n requires(length(values) > 0)\n return get_count(values)\nend\n" *
             "function is_full(values::Vector{Int})\n return get_count(values) > 10\nend\n" *
             "function k(values::Vector{Int})\n requires(is_full(values))\n return 1\nend\n"
    questions = Giulia.Questions()
    "Check a program after the one before, and return the functions that the compiler analysed again, and the errors."
    function check_edit(text)
        program = make_program(text * others)
        return @lock Giulia.COMPILER_LOCK begin
            empty!(questions.program.computed)
            Giulia.use_program!(questions, program)
            checks = Dict(slot => Giulia.make_check(questions, slot) for slot in keys(program.definitions))
            (; names) = questions.program
            analysed = Set(names.texts[question.name] for question in questions.program.questions[questions.program.computed]
                           if question.kind == Compiler.ASK_FUNCTION)
            (; analysed, errors = Dict(slot => [(error.line, error.message) for error in check.errors] for (slot, check) in checks if !is_valid(check)))
        end
    end
    vector_slots(names...) = Set("$name(Vector{Int})" for name in names)
    @test check_edit(reader) == (; analysed = vector_slots("get_count", "f", "g", "h", "is_full", "k"), errors = Dict())
    writer = replace(reader, " return length" => " push!(values, 0)\n return length")
    @test check_edit(writer) == (; analysed = vector_slots("get_count", "f", "k"),
                                 errors = Dict("f(Vector{Int})" => [(2, "a `requires` only reads, get_count(Vector{Int}) can change values")],
                                               "k(Vector{Int})" => [(2, "a `requires` only reads, is_full(Vector{Int}) can change values")]))
    # The answers about the first program are known again.
    @test check_edit(reader) == (; analysed = Set{String}(), errors = Dict())
    # A new body that writes no more than the one before reaches no condition.
    @test check_edit(replace(reader, "length(values)" => "length(values) + 1")) == (; analysed = vector_slots("get_count"), errors = Dict())
end

@testset "a kept answer is the one of a new computation" begin
    @test compare_questions(MersenneTwister(3), 500).different == 0
end

# A call with a value of an open type selects among the methods of `Point` and its default constructor when the program runs. The kept program
# still has the questions about the default constructor, and the next program has no `Point`.
@testset "a kept program asks about the default constructor of a struct that an edit took away" begin
    with_point = """
        struct Mark
        end
        struct Point
            x::Union{Nothing,Mark}
        end
        function make_point(x::Union{Nothing,Mark})
            return Point(x)
        end
        """
    questions = Giulia.Questions()
    Giulia.set_program!(questions, Giulia.make_program(read_definitions(with_point)))
    @test compare_answers(questions, "").different == 0
    Giulia.set_program!(questions, Giulia.make_program(read_definitions("struct Mark\nend\n")))
    @test compare_answers(questions, "").different == 0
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
