# Puts random faults into the compiler, as a program of the store with tests of its own, and asks for the report of each one.

using Giulia: CompilerInJulia, find_callers, get_branch_state!, get_program, get_slot, get_used_size, restart!

load_helpers("Example", "LanguageText", "NamedProgram", "ServerUse")

# Compiles a whole program, and then the program with another definition. The number depends on each byte of the answers.
const FAULT_TESTS = """
    function add_answers!(sum::Vector{Int}, program::Program, definitions::Vector{Definition})
        for definition in definitions
            kind = ASK_LAYOUT
            if find_function_name(program, definition.slot) != 0
                kind = ASK_CODE
            end
            text = ask(program, kind, definition.slot)
            for index in 1:ncodeunits(text)
                sum[1] = rem(sum[1] * 31 + get_byte(text, index), 1000000007)
            end
        end
    end
    function compile_to_number(text::String, change::String)
        program = make_program()
        reading = read_definitions(text, program.names)
        sum = [length(reading.error_lines)]
        for index in 1:length(reading.definitions)
            set_definition!(program, reading.definitions[index].slot, get_read_definition_text(reading, index))
        end
        update_program!(program)
        add_answers!(sum, program, reading.definitions)
        if change != ""
            other = read_definitions(change, program.names)
            for index in 1:length(other.definitions)
                set_definition!(program, other.definitions[index].slot, get_read_definition_text(other, index))
            end
            update_program!(program)
            add_answers!(sum, program, reading.definitions)
        end
        return sum[1]
    end
    """

const FAULT_PROGRAMS = Dict(
    "example" => (EXAMPLE, "function wrap(position::Int)\n    return position - 1\nend"),
    "language" => (LANGUAGE_PROGRAM, ""),
    "errors" => ("struct A\n x::\nend\nfunction f()\n return 1 +\nend\nfunction g()\nreturn h()\nend\nfunction k(a::A)\n return a.y\nend\nstruct A\nx::Int\nend", ""))

get_literal(text) = string('"', escape_string(text, "\"\$"), '"')

"The tests of the compiler as a program, as a text. Julia gives the numbers that they expect."
function write_compiler_tests()
    julia_module = Module(:Compiler)
    foreach(name -> Core.eval(julia_module, :(const $name = $(getglobal(CompilerInJulia, name)))),
            filter(name -> !startswith(string(name), '#') && !(name in (:eval, :include, :CompilerInJulia)), names(CompilerInJulia; all = true)))
    foreach(expression -> Core.eval(julia_module, expression), Meta.parseall(FAULT_TESTS).args)
    tests = map(sort!(collect(FAULT_PROGRAMS); by = first)) do (name, (text, change))
        number = Base.invokelatest(() -> julia_module.compile_to_number(text, change))
        "function test_$name()\n    return compile_to_number($(get_literal(text)), $(get_literal(change))) == $number\nend"
    end
    return join([FAULT_TESTS; tests], "\n")
end

# What a fault changes: one word into another one of its group.
const WORD_GROUPS = [["<", "<=", ">", ">=", "==", "!="], ["+", "-"], ["&&", "||"], ["true", "false"], ["div", "rem"], ["return", ""]]

"Change a number or a word of a function, or remove a line. The result can be no function of the language."
function make_fault(random, text::String)
    if rand(random) < 0.2
        lines = split(text, '\n')
        places = findall(line -> startswith(line, "    ") && !occursin(r"^\s*(if|else|elseif|for|while|end|return)\b", line), lines)
        isempty(places) || return join(deleteat!(lines, rand(random, places)), '\n')
    end
    body = first(findfirst('\n', text)):ncodeunits(text)
    words = [found for found in eachmatch(r"\"[^\"]*\"|#.*|\b\d+\b|[<>=!]=|&&|\|\||[<>+-]|\b(true|false|div|rem)\b", text) if found.offset in body && !(first(found.match) in "\"#")]
    isempty(words) && return text
    word = rand(random, words)
    number = tryparse(Int, word.match)
    group = number === nothing ? WORD_GROUPS[findfirst(group -> word.match in group, WORD_GROUPS)] : [string(number + 1), string(max(number - 1, 0)), "0"]
    other = rand(random, filter(!=(word.match), group))
    return string(text[1:prevind(text, word.offset)], other, text[word.offset+ncodeunits(word.match):end])
end

"What a report said about a fault. `is_right` says that the first difference is in the changed function, or in one that calls it."
struct FaultReport
    slot::String
    test::String
    outcome::String
    answer::String
    is_right::Bool
    time::Float64
end

"""
Call a function while a new check does not list for each answer which functions of the compiler ran. These lists take a third of the memory of the check of the
whole compiler, and only a program that gets another compiler reads them.
"""
function without_part_lists(action)
    versions = copy(Compiler.PART_VERSIONS)
    empty!(Compiler.PART_VERSIONS)
    try
        return action()
    finally
        append!(Compiler.PART_VERSIONS, versions)
    end
end

# The store gets so many files of the compiler in one edit.
const GROUPS_OF_AN_EDIT = 8

"Start a server whose branch `main` has the compiler with its tests, and call the function with the server and with `ask`."
with_tested_compiler(action) = without_part_lists() do
    with_server() do server
        ask(arguments...; input = "") = ask_server(server, arguments...; input)
        # Each file of the compiler is a group. A file can use what a later one defines. The server checks the program again for each edit, and a large edit needs much memory.
        groups = [["$file.gl" => read(joinpath(CompilerInJulia.FOLDER, "$file.gl"), String) for file in CompilerInJulia.FILES]; "tests.gl" => write_compiler_tests()]
        for some_groups in Iterators.partition(groups, GROUPS_OF_AN_EDIT)
            answer = ask("set", "main"; input = join(("# group $group\n$text" for (group, text) in some_groups), "\n"))
            answer.is_good || error("the store does not take $(join(first.(some_groups), ", ")): $(answer.text)")
        end
        answer = ask("test", "main")
        answer.is_good || error("the tests of the compiler do not pass: $(answer.text)")
        try
            return action(server, ask)
        finally
            # The memory of the questions, up to 4.3 GB, goes back to the system before the next round, and not when Julia finds the server unused.
            restart!(get_branch_state!(server, "main").checked.questions)
        end
    end
end

# The questions about the compiler keep what each edit and each report added. They start again when they have so many bytes more than after the first check. The server itself does this later,
# at a quarter of the first check and 256 MB more, and a process then needs over 7 GB.
const ROOM_FOR_EDITS = 1 << 29

"""
Make random faults until `count` of them make a test of the compiler fail. Call `show_report` with the report of each one and the
function with the fault. Return the reports, and the number of faults that no test found.
"""
function explain_random_faults(show_report, server, ask, random, count)
    reports, hidden_count = FaultReport[], 0
    ask("branch", "fault", "main")
    state = get_branch_state!(server, "main")
    (; definitions) = make_named_program(state.checked)
    names = make_shown_slots(state.checked, keys(state.checked.checks))
    slots = Dict(name => slot for (slot, name) in names)
    is_of_test(slot) = !occursin(definitions[slot].text, CompilerInJulia.SOURCE)
    # The slot of a closure has no text of its own. Its text is a part of its method, which the test also used.
    has_fault_place(slot) = haskey(definitions, slot) && !is_of_test(slot)
    used_slots = sort!(filter!(has_fault_place, [names[slot] for slot in union((result.used_slots for result in values(state.results))...)]))
    (; questions) = state.checked
    size_limit = get_used_size(questions) + ROOM_FOR_EDITS
    while length(reports) < count
        get_used_size(questions) > size_limit && restart!(questions)
        slot = rand(random, used_slots)
        (; text) = definitions[slot]
        fault = make_fault(random, text)
        answer = ask("set", "fault"; input = fault)
        if answer.is_good && all(part -> occursin(part, answer.text), ("\"errors\": []", "\"blocked_count\": 0")) && !occursin("\"changes\": []", answer.text)
            answer = ask("test", "fault")
            if answer.is_good
                hidden_count += 1
            else
                test, outcome = match(r"\"test\": \"([^\"]*)\", \"outcome\": \"([^\"]*)\"", answer.text)
                # A report can add 1 GB to the questions in one call.
                restart!(questions)
                time = @elapsed answer = ask("explain", "fault", test)
                found = match(r"\"first_difference\": \{\"call\": \"([^(]*)\(", answer.text)
                callers = only(values(find_callers(state.checked.checks, [slots[slot]])))
                functions = [first(split(name, '(')) for name in [slot; [names[caller] for caller in callers]]]
                push!(reports, FaultReport(slot, test, outcome, answer.text, found !== nothing && found[1] in functions, time))
                show_report(last(reports), fault)
            end
        end
        ask("set", "fault"; input = text)
    end
    return reports, hidden_count
end

# One of so many functions of the compiler gets a change without an effect. So many rounds with seeds in a row change each function one time.
const HARMLESS_STEP = 4

"""
Change many functions of the compiler without an effect, and a test so that it fails. The report must name only the test. An array more in a
function gives the objects of the two runs other places, and each call of the function is compared. `seed` says with which function the change starts. Return
how many functions changed, and whether the report names something else.
"""
function check_harmless_change(seed)
    definitions = filter(definition -> startswith(definition.text, "function"), read_definitions(CompilerInJulia.SOURCE))
    # The array comes after the signature, which can take more than one line, and after the conditions, which stand at the start of the body.
    parts = [replace(definition.text, r"\)(::[^\n]*)?\n(?: +(?:requires|provides)\([^\n]*\n)*" => start -> start * "    unused_array = [0]\n"; count = 1)
             for definition in definitions[mod1(seed, HARMLESS_STEP):HARMLESS_STEP:end]]
    answer = with_tested_compiler() do server, ask
        # The server has the program checked. A check in new questions would hold the compiler a second time.
        test = make_named_program(get_branch_state!(server, "main").checked).definitions["test_example()"].text
        ask("branch", "harmless", "main")
        answer = ask("set", "harmless"; input = join([parts; replace(test, r"== \d+\n" => "== 1\n")], "\n"))
        answer.is_good || error("the store does not take the change without an effect: $(answer.text)")
        return ask("explain", "harmless", "test_example()").text
    end
    is_right = read_difference(answer) == ("test_example()", "result", "true", "false")
    is_right || println("The report of a change without an effect names more than the test:\n$answer\n")
    return (; functions = length(parts), different = Int(!is_right))
end

"Make random faults until `count` of them have a report. Return how many faults no test found, and how many reports name another function."
function check_random_reports(random, count)
    different = 0
    _, hidden = with_tested_compiler() do server, ask
        explain_random_faults(server, ask, random, count) do report, fault
            report.is_right && return
            different += 1
            println("The report of $(report.test) does not name $(report.slot):\n$(report.answer)\nThe function with the fault:\n$fault\n")
        end
    end
    return (; reports = count, hidden, different)
end
