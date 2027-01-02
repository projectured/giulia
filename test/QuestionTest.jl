# Checks what the system computes again after an edit, and that a kept answer is always the one of a new computation.

using Giulia: run_branch_tests!

load_helpers("CircleComparison", "Example", "KeptObjects", "NamedProgram", "QuestionComparison", "ServerUse")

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

"The first line of a method with an `end`, also behind a mark such as `@inline`. A short method such as `f(x) = x` has no place for a `keeps`."
const LONG_METHOD = r"^((Base\.)?@\w+ )*function "m

"The text of a method with a `keeps` after its `declares`."
function add_restrictions(text, words)
    lines = split(text, '\n')
    head = something(findfirst(contains(LONG_METHOD), lines))
    place = head - 1 + something(findfirst(!contains(r"^ *(requires|provides|declares)\("), lines[head+1:end]))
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
            definition isa Giulia.FunctionDefinition && isempty(definition.keywords) && contains(definition.text, LONG_METHOD) && get_answer(program, Compiler.ASK_CODE, slot) != "" || return String[]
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

@testset "what the memory keeps about a type and about the names for types changes no record" begin
    "What a call of the compiler gives, and the functions of the compiler that it ran."
    marks = Compiler.get_part_marks()
    function run_marked(action)
        fill!(marks, 0x00)
        result = action()
        return result, Set(Compiler.PART_NAMES[findall(!=(0x00), collect(marks))])
    end
    # A type, its family, its parts, and the same as its text has them.
    types = [("Vector{Int}", "Vector", ["Int"], "Vector", ["Int"]), ("Box{Int,Vector{Bag{Int,Bool}}}", "Box", ["Int", "Vector{Bag{Int,Bool}}"], "Box", ["Int", "Vector{Bag{Int,Bool}}"]),
             ("Tuple{}", "Tuple", [], "Tuple", []), ("Array{<:Item,3}", "Array", ["<:Item", "3"], "Array", ["<:Item", "3"]),
             ("AbstractVector{Int}", "AbstractArray", ["Int", "1"], "AbstractVector", ["Int"]), ("Matrix{Int}", "Array", ["Int", "2"], "Matrix", ["Int"]),
             ("AbstractMatrix", "AbstractArray", ["<:Any", "2"], "AbstractMatrix", []),
             [("Held$index{Item$index,$index}", "Held$index", ["Item$index", "$index"], "Held$index", ["Item$index", "$index"]) for index in 1:200]...]
    readers = [Compiler.get_type_family, Compiler.get_type_arguments, Compiler.get_written_family, Compiler.get_written_arguments]
    for (place, reader) in enumerate(readers)
        # Each reader is the first one that asks for a type of its program.
        program = Compiler.make_marked_program()
        (; names) = program
        read_type(number) = (value = reader(names, number); value isa Int ? names.texts[value] : [names.texts[part] for part in value])
        numbers = [Compiler.get_number!(names, first(type)) for type in types]
        new = [run_marked(() -> read_type(number)) for number in numbers]
        kept = [run_marked(() -> read_type(number)) for number in numbers]
        @test first.(new) == [type[1+place] for type in types]
        @test kept == new && all(ran -> "split_type_list(TextTable, String, Int)" in ran, last.(first(new, 6)))
    end

    # The list of the names for types is kept too, until a definition changes it.
    program = ask_about("const Cell = Vector{Int}\nconst Row = Vector{Cell}\nfunction f(x::Row)\n    return x[1]\nend\n")
    read_names() = [program.names.texts[name] for name in Compiler.ask_type_names(program)]
    program.type_names_text = ""
    new, kept = run_marked(read_names), run_marked(read_names)
    @test kept == new && sort(first(new)) == ["Cell", "Row"] && "read_lines(Program, String)" in last(new)
    read_marks() = [program.names.texts[name] for name in findall(collect(Compiler.ask_type_name_marks(program)))]
    program.type_names_text = ""
    new, kept = run_marked(read_marks), run_marked(read_marks)
    @test kept == new && sort(first(new)) == ["Cell", "Row"]
    # Another list takes the place of the marks.
    slot = Compiler.get_number!(program.names, "Row")
    Compiler.set_definition!(program, slot, "")
    Compiler.update_program!(program)
    @test read_marks() == read_names() == ["Cell"]
end

@testset "a program moves to other memory with all that it holds" begin
    (; CompilerMemory) = Giulia
    program = ask_about(EXAMPLE)
    describe_program(program) = (collect(program.names.texts), collect(program.answers.texts), collect(program.newest_questions), collect(program.older_questions),
                                 [(question.kind, question.name, question.answer, collect(question.reads), collect(question.readers),
                                   [(collect(record.reads), record.answer, record.number) for record in question.records]) for question in program.questions])
    # A question and one of its records hold the same array.
    count_shared(program) = count(question -> any(record -> CompilerMemory.get_identity(record.reads) == CompilerMemory.get_identity(question.reads), question.records), program.questions)
    old_region, content, shared_count = CompilerMemory.get_region(program), describe_program(program), count_shared(program)
    used_size, new_region = CompilerMemory.get_used_size(old_region), CompilerMemory.Region()
    @test_throws "a value moves only into an empty region" CompilerMemory.move_value!(program, old_region)
    program = CompilerMemory.move_value!(program, new_region)
    @test describe_program(program) == content
    @test count_shared(program) == shared_count > 0
    @test CompilerMemory.get_region(program) === new_region && CompilerMemory.get_used_size(new_region) < used_size
    # The old region has only zeros, and the program can move back into it.
    @test all(iszero, unsafe_wrap(Array, old_region.start, used_size)) && CompilerMemory.get_used_size(old_region) == CompilerMemory.FIRST_PLACE
    program = CompilerMemory.move_value!(program, old_region)
    @test describe_program(program) == content && CompilerMemory.get_region(program) === old_region
    # The compiler works on with the copy. An edit gives the answer of a program that never moved.
    text = replace(EXAMPLE, "< 100" => "< 50")
    slot = Compiler.get_number!(program.names, "wrap(Int)")
    Compiler.set_definition!(program, slot, text[findfirst("function wrap(", text)[1]:findnext("\nend\n", text, findfirst("function wrap(", text)[1])[end]])
    Compiler.update_program!(program)
    edited = ask_about(text)
    ask_code(program) = Compiler.read_code(program, Giulia.ask_compiler(Compiler, program, Compiler.ASK_CODE, Compiler.get_number!(program.names, "wrap(Int)"))).text
    @test ask_code(program) == ask_code(edited) != ""
end

const OPEN_CALLS = """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Label
        text::String
    end
    function measure(shape::Circle)
        return shape.size
    end
    function measure(shape::Square)
        return shape.size + 1
    end
    function measure(shape::Circle, factor::Int)
        return shape.size * factor
    end
    function draw(label::Label; size::Int = 1)
        return size
    end
    function measure_any(value::Any)
        return measure(value)
    end
    function measure_shape(shape::Shape)
        return measure(shape)
    end
    function draw_any(value::Any)
        return draw(value; size = 2)
    end
    function draw_all(values::Vector{Any})
        return draw(values...)
    end
    function can_measure(value::Any)
        return hasmethod(measure, Tuple{typeof(value)})
    end
    function add_any(value::Any)
        return value + Circle(1)
    end
    function Base.:+(first::Label, second::Circle)
        return second.size
    end
    """

"Put definitions into a program. Return a function that gives the names of the questions of a kind that the program computed for this."
function edit_program!(program, text)
    empty!(program.computed)
    reading = Compiler.read_definitions(text, program.names)
    for (index, definition) in enumerate(reading.definitions)
        Compiler.set_definition!(program, definition.slot, Compiler.get_read_definition_text(reading, index))
    end
    Compiler.update_program!(program)
    return kind -> Set(get_name(program, question) for question in program.questions[program.computed] if question.kind == kind)
end

# The program of the edits below. The struct, the name for a type and the signature of a method say what a type means.
const TYPES_TO_EDIT = [
    "Bag" => "struct Bag{T}\n    items::Vector{T}\nend", "Box" => "struct Box{T, S}\n    first::T\n    second::Bag{S}\nend", "Row" => "const Row = Vector{Int}", "Cell" => "",
    "take_first" => "function take_first(box::Box{Int, Bool})\n    return box.first\nend", "take_second" => "function take_second(box::Box{Int, Bool})\n    return box.second.items[1]\nend",
    "take_row" => "function take_row(row::Row)\n    return row[1]\nend", "make_rows" => "function make_rows()\n    rows = Row[]\n    return rows\nend"]

# The memory keeps the family and the parts of each type with braces, and an edit changes what such a type means.
@testset "an edit that changes a type gives the answers of a new program" begin
    texts = Dict(TYPES_TO_EDIT)
    write_program() = join((texts[name] * "\n" for (name, _) in TYPES_TO_EDIT if texts[name] != ""), "\n")
    "The definition, the errors and the text for LLVM of each function of a program."
    function describe_functions(program)
        ask(kind, slot) = Compiler.ask(program, kind, Compiler.get_number!(program.names, slot))
        return [(slot, ask(Compiler.ASK_SOURCE, slot), get_function_errors(program, slot), ask(Compiler.ASK_CODE, slot))
                for slot in sort!(filter(endswith(')'), get_slots(program)))]
    end
    program = ask_about(write_program())
    answers = [describe_functions(program)]
    # The last edits go back to the first program.
    for (name, text) in ["Box" => "struct Box{T, S}\n    first::S\n    second::Bag{T}\nend", "Bag" => "struct Bag{T}\n    items::Vector{Vector{T}}\nend",
                         "Row" => "const Row = Vector{Box{Bool, Int}}", "Row" => "", "Row" => "struct Row\n    size::Int\nend", "Row" => texts["Row"],
                         "make_rows" => replace(texts["make_rows"], "Row[]" => "Cell[]"), "Cell" => "const Cell = Vector{Bool}", "make_rows" => texts["make_rows"],
                         "Bag" => texts["Bag"], "Box" => texts["Box"]]
        slot(text) = get_slot(only(read_definitions(text * "\n")))
        old = texts[name]
        texts[name] = text
        # The old definition goes when the new one has another slot, or when there is none.
        old != "" && (text == "" || slot(old) != slot(text)) && Compiler.set_definition!(program, Compiler.get_number!(program.names, slot(old)), "")
        text == "" ? Compiler.update_program!(program) : edit_program!(program, text * "\n")
        push!(answers, describe_functions(program))
        @test last(answers) == describe_functions(ask_about(write_program()))
        @test last(answers) != answers[end-1]
    end
    @test last(answers) == first(answers) && length(first(answers)) == 4 && all(answer -> answer[3] == [] && answer[4] != "", first(answers))
end

# The edit gives `find_place` a call that can select each of the three methods, and two of them call `find_place`. So all four functions wait for each other then, and only one of them has another text.
# In the first programs, nothing is in a circle before the edit. In the others, the method for an `Apple` calls itself before it, and its circle becomes larger. `find_part` has the same call and is in
# no circle, so the program has an answer about the call before the edit.
@testset "an edit puts each function that waits for itself into the circle, in each order of the questions" begin
    names = ["Apple", "Berry", "Cherry", "find_place"]
    call, call_of_place = "return use_rule(get_rule(place), place, number)", "return find_place(place, number)"
    make_rule(name, body) = "function use_rule(rule::$name, place, number)\n    $body\nend\n"
    make_place(body) = "function find_place(place, number)\n    $body\nend\n"
    orders = [[names[place] for place in places] for places in Iterators.product(1:4, 1:4, 1:4, 1:4) if allunique(places)]
    @test length(orders) == 24
    for body in (call_of_place, call), caller in ("", "function find_part(place, number)::Any\n    $call\nend\n")
        text = CIRCLE_START * make_rule("Apple", body) * make_rule("Berry", call_of_place) * make_rule("Cherry", call_of_place) * caller
        program = ask_about(text * make_place(call))
        expected = find_circle_errors(program, names)
        free_program!(program)
        @test first.(expected) == names
        for asked in (String[], names)
            wrong = filter(orders) do order
                program = ask_about(text * make_place("return 1"))
                find_circle_errors(program, asked)
                # The first update after the first answers looks at each question again. So the edit comes after it, as in a program with older edits.
                Compiler.update_program!(program)
                edit_circle!(program, make_place(call))
                found = find_circle_errors(program, order)
                free_program!(program)
                return found != expected
            end
            @test isempty(wrong)
        end
    end
end

@testset "an edit makes a list of the methods that can fit a call again only when it can change the list" begin
    program = Compiler.make_program()
    edit_program!(program, OPEN_CALLS)
    "Do an edit, and compare the lists that the compiler made and the bodies that it checked."
    function check_edit(text, lists, bodies)
        computed = edit_program!(program, text)
        @test computed(Compiler.ASK_POSSIBLE_METHODS) == Set(lists)
        @test computed(Compiler.ASK_BODY) == Set(bodies)
    end
    check_edit("function measure(shape::Square)\n    return shape.size + 2\nend\n", [], ["measure(Square)"])
    # The list for a call with one value reads whether the second argument has a default value. It stays equal, so no caller is checked again.
    check_edit("function measure(shape::Circle, factor::Int)\n    return shape.size + factor\nend\n", ["measure(Any)", "measure(Shape)"], ["measure(Circle, Int)"])
    # A new method can change each list of its name. The list for a `Shape` stays equal. The body of `measure_any` reads no list, but only that the run can select a method for its call.
    check_edit("function measure(label::Label)\n    return 3\nend\n", ["measure(Any)", "measure(Shape)"], ["can_measure(Any)", "measure(Label)"])
    check_edit("function draw(shape::Circle; size::Int = 1)\n    return size\nend\n", ["draw()", "draw(Any)", "draw(Any; size::Int)"],
               ["draw(Circle)", "draw(Circle; size::Int)", "draw_all(Vector{Any})"])
    check_edit("struct Line <: Shape\n    size::Int\nend\n", [], [])
    # A `Square` is no `Shape` now. The selection of the call in `measure_shape` reads the list, and its result stays an `Int`. So the body of `measure_shape` keeps its answer.
    get_list(call) = split(Compiler.ask(program, Compiler.ASK_POSSIBLE_METHODS, Compiler.get_number!(program.names, call)), '\n')
    @test get_list("measure(Shape)") == ["measure(Circle)", "measure(Square)"]
    check_edit("struct Square\n    size::Int\nend\n", ["measure(Shape)"], ["measure(Square)"])
    @test get_list("measure(Shape)") == ["measure(Circle)"]
    @test get_list("measure(Any)") == ["measure(Circle)", "measure(Label)", "measure(Square)"]
end

# A question of a later layer waits while many answers of the first layer change. The list must have it one time, because in a large program it grew to 2 GB.
@testset "a question waits one time, although many answers that it read changed" begin
    write_part(index, type) = "function part$index(x::Int)::$type\n    return $type(x)\nend\n"
    parts = 1:12
    program = ask_about(join(write_part(index, "Int") for index in parts) * "function use(x::Int)\n    return $(join(("part$index(x)" for index in parts), " + "))\nend\n")
    get_answer(program, Compiler.ASK_CODE, "use(Int)")
    for index in parts
        Compiler.set_definition!(program, Compiler.get_number!(program.names, "part$index(Int)"), write_part(index, "Float64"))
    end
    Compiler.update_method_groups!(program)
    Compiler.add_input_readers!(program)
    @test allunique(program.waiting)
    for layer in 1:Compiler.LAYER_COUNT
        Compiler.answer_layer!(program, layer)
        # The questions that wait are those with a mark, so that a later change can let each other one wait.
        @test (layer, allunique(program.waiting)) == (layer, true)
        @test (layer, findall(program.is_waiting)) == (layer, sort(program.waiting))
        layer < Compiler.LAYER_COUNT && @test length(program.waiting) > 1
    end
    @test get_answer(program, Compiler.ASK_RESULT_TYPE, "use(Int)") == "Float64"
end

@testset "the name of a type has the tree of a type call after an edit deleted its last own method" begin
    program = Compiler.make_program()
    edit_program!(program, "function Base.Vector()\n    return Any[]\nend\nfunction Base.Vector(size::Bool)\n    return Any[size]\nend\n")
    slots = ["Vector()", "Vector(Bool)"]
    get_trees() = [get_answer(program, Compiler.ASK_TREE, "language $slot") for slot in slots]
    trees = get_trees()
    @test all(!isempty, trees)
    foreach(slot -> Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), ""), slots)
    Compiler.update_program!(program)
    @test get_trees() == trees
    types = [Compiler.get_text(program.names, name) for name in Compiler.FIRST_TYPE:Compiler.FIRST_VALUE - 1]
    @test all(type -> !isempty(get_answer(program, Compiler.ASK_TREE, "language $type(Bool)")), filter(type -> Base.isidentifier(type), types))
end

@testset "a method for a tuple refuses no call with a value of an open type" begin
    program = Compiler.make_program()
    callers = ["measure_any(Any)", "measure_other(Any)"]
    edit_program!(program, OPEN_CALLS * "function measure_other(value::Any)\n    return measure(value)\nend\n")
    edit_program!(program, "function measure(parts::Tuple{Int, Int})\n    return parts[1]\nend\n")
    @test find_errors(program) == []
    @test get_answer(program, Compiler.ASK_POSSIBLE_METHODS, "measure(Any)") |> contains("measure(Tuple{Int,Int})")
    questions = Compiler.list_name_questions!(program, Compiler.get_number!(program.names, "measure"))
    readers = Set(get_name(program, program.questions[reader]) for question in questions for reader in Compiler.load_readers!(program, question))
    @test issubset(callers, readers)
end

@testset "the search for the callers of a function goes through the lists of the methods that can fit a call" begin
    program = Compiler.make_program()
    edit_program!(program, OPEN_CALLS)
    "The functions that read one of the questions of a name."
    function find_readers(name)
        questions = Compiler.list_name_questions!(program, Compiler.get_number!(program.names, name))
        @test allunique(questions)
        readers = [program.questions[reader] for question in questions for reader in Compiler.load_readers!(program, question)]
        return Set(get_name(program, reader) for reader in readers if Compiler.is_body_kind(reader.kind))
    end
    @test find_readers("measure") == Set(["can_measure(Any)", "measure_any(Any)", "measure_shape(Shape)"])
    # The call in `draw_any` has a keyword, so its list comes from another list.
    @test find_readers("draw") == Set(["draw_all(Vector{Any})", "draw_any(Any)", "spread draw(Tuple)"])
    @test find_readers("+") == Set(["add_any(Any)"])
end

@testset "the search of the bytes that a call makes reads each method one time" begin
    # The search also waits for the facts of each method. So four times the methods need about four times the memory.
    function measure_search(count)
        program = ask_about(join("function f$index(n::Int)::Int\n    return length([n, $index])\nend\n" for index in 1:count))
        get_size() = Giulia.CompilerMemory.get_used_size(Giulia.CompilerMemory.get_region(program))
        size = get_size()
        @test read_made_bytes(program, ["f$index(Int)" for index in 1:count]) == fill(64, count)
        return get_size() - size
    end
    @test measure_search(400) < 6 * measure_search(100)
end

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
    abstract type Spot end
    struct Near <: Spot
        pair::Tuple{Int,Any}
        place::Tuple{Int,Int}
    end
    struct Far <: Spot
        pair::Tuple{Int,Any}
        place::Tuple{Int,Int}
    end
    function makes_box_of_found_pair(value::Spot)
        return value.pair[1]
    end
    function reads_found_place(value::Spot)
        return value.place[1]
    end
    # The value can also be a tuple with names, whose part needs a box.
    function makes_box_of_found_part(value)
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
    @test length(slots) == 30
    for slot in slots
        expected = startswith(slot, "makes_") ? Compiler.FACT_NO : Compiler.FACT_YES
        @test (slot, Compiler.read_fact_value(get_answer(program, Compiler.ASK_MAKES_NOTHING, slot))) == (slot, expected)
    end
end
