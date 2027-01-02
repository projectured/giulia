# The random comparison of the circles of calls after edits. A call with values of open types needs the result type of each method that can fit it, so an edit of one method can put functions
# into a circle whose texts did not change. After a history of edits, a program must have the errors and the result types of a new program with the same text, in each order of the answers. The names of
# the types decide the order of the methods, as the random numbers of the types do in a store. So with other names, the same functions must have an error, and the result types must be the same.
# Half of the programs have two constants. Each one can need a function that reads a constant, so a constant can stand in a circle too.
# A store keeps the answers of all its branches. So the record of an answer can name a circle that another branch has, and this one not yet. Two branches with the same edits must have the answers of a
# store with one branch.

load_helpers("LanguageRun", "NewServerUse", "ServerUse")

const CIRCLE_RULES = ["Apple", "Berry", "Cherry", "Other", "Zebra"]
const CIRCLE_HELPERS = ["find_place", "find_part"]
const CIRCLE_CONSTANTS = ["FIRST_PART", "LAST_PART"]
const CIRCLE_START = """
    abstract type Rule end
    $(join("struct $name <: Rule\nend\n" for name in CIRCLE_RULES))
    struct Place
        rule::Any
    end
    function get_rule(place)::Any
        return (place::Place).rule
    end
    function take_part(value::Int, place, number)
        return find_place(place, number)
    end
    function take_part(value::Nothing, place, number)
        return find_part(place, number)
    end
    function take_part(value, place, number)
        return keep_part(value, place, number)
    end
    function keep_part(value, place, number)
        if number === 3
            return value
        end
        return use_rule(get_rule(place), place, number)
    end
    """
"The statements of a method. `OPEN` is a call that selects its method in the run, `HELPER` is one of the other functions, and `RULE` one of the types. The name `missing_name` is an error of the method."
const CIRCLE_BODIES = ["return OPEN", "return OPEN", "return OPEN", "inner = OPEN\n    inner === nothing && return nothing\n    return 1", "if number === 1\n        return HELPER\n    end\n    return nothing",
                       "if number === 1\n        return HELPER\n    end\n    return nothing", "return HELPER", "HELPER\n    return nothing", "return use_rule(RULE(), place, number)", "return number",
                       "return 1", "return missing_name"]
"""
The statements of a method that gives the result of another call to `take_part`. So an early result type makes a question about a slot such as `take_part(Int, Any, Any)`, and the last type does not need it: such a question is
a late one of the circle, and another order of the work finds other ones.
"""
const PART_BODIES = ["inner = OPEN\n    return take_part(inner, place, number)", "return take_part(HELPER, place, number)", "return keep_part(HELPER, place, number)",
                     "inner = HELPER\n    if number === 1\n        return take_part(inner, place, number)\n    end\n    return OPEN", "if number === 1\n        return 1.5\n    end\n    return take_part(OPEN, place, number)",
                     "if number === 1\n        return \"a\"\n    end\n    return HELPER"]
"The statements of a method that reads a constant, and the values of a constant. `CONSTANT` is one of the two constants."
const CONSTANT_BODIES = ["return CONSTANT", "if number === 1\n        return CONSTANT\n    end\n    return HELPER", "if CONSTANT === 1\n        return OPEN\n    end\n    return nothing",
                         "if number === 1\n        return (CONSTANT, number)\n    end\n    return OPEN"]
const CONSTANT_VALUES = ["HELPER", "HELPER", "use_rule(RULE(), Place(RULE()), 2)", "use_rule(RULE(), Place(RULE()), 2)", "CONSTANT", "(CONSTANT, 1)", "1", "nothing", "missing_name"]

get_circle_slot(name) = name in CIRCLE_RULES ? "use_rule($name, Any, Any)" : name in CIRCLE_CONSTANTS ? "value $name()" : "$name(Any, Any)"

"The definition of a method or of a constant. Only a program with constants gets a method that reads one."
function make_circle_method(random, name, has_constants)
    fill_words(text, place) = replace(text, "OPEN" => "use_rule(get_rule(place), place, number)", "HELPER" => "$(rand(random, CIRCLE_HELPERS))($place)", "RULE" => rand(random, CIRCLE_RULES),
                                      "CONSTANT" => rand(random, CIRCLE_CONSTANTS))
    name in CIRCLE_CONSTANTS && return "const $name = $(fill_words(rand(random, CONSTANT_VALUES), "Place($(rand(random, CIRCLE_RULES))()), 2"))\n"
    body = fill_words(rand(random, has_constants && rand(random) < 0.4 ? CONSTANT_BODIES : rand(random) < 0.3 ? PART_BODIES : CIRCLE_BODIES), "place, number")
    return "function $(name in CIRCLE_RULES ? "use_rule(rule::$name, place, number)" : "$name(place, number)")$(rand(random) < 0.2 ? "::Any" : "")\n    $body\nend\n"
end

"Give a program the texts of some methods."
function edit_circle!(program, text)
    reading = Compiler.read_definitions(text, program.names)
    foreach(index -> Compiler.set_definition!(program, reading.definitions[index].slot, Compiler.get_read_definition_text(reading, index)), eachindex(reading.definitions))
    Compiler.update_program!(program)
end

"A new program. A seed above 0 mixes the order in which the compiler finds its answers. With an even one, no walk looks for the questions of a circle, so the rounds find them."
function make_circle_program(text, order_seed)
    program = Compiler.make_program()
    program.order_seed = order_seed
    program.skips_walks = order_seed > 0 && iseven(order_seed)
    edit_circle!(program, text)
    return program
end

"How many messages each function has, and its result type, where a function has the name that `names` gives."
list_answer_kinds(answers, names) = sort!([get(names, name, name) => (length(messages), type) for (name, (messages, type)) in answers]; by = first)

"The messages and the result type of some functions, which the program answers in the order of `names`."
function find_circle_answers(program, names)
    found = [name => (String.(Compiler.read_function_answer(program, get_answer(program, Compiler.ASK_FUNCTION, get_circle_slot(name))).error_messages),
                      String(get_answer(program, Compiler.ASK_RESULT_TYPE, get_circle_slot(name)))) for name in names]
    return sort!(found; by = first)
end

"""
The rows about each circle that an answer of the program uses: its list, its solution, and the orders and the answers of its rounds. They are the same in each order of the work. The program can also have a circle that no
answer uses, because its last round gave another list. A store never gets its rows.
"""
function list_circle_rows(program)
    get_name(question) = String(Compiler.get_text(program.names, question.name))
    used = Set{String}()
    for (number, question) in enumerate(program.questions)
        question.answer != 0 && Compiler.get_question_state(program, number) == Compiler.STATE_VALID && !Compiler.is_circle_name(program.names, question.name) || continue
        solution = Compiler.get_record_solution(program, question.reads)
        solution == 0 || push!(used, split(get_name(program.questions[solution]), ' ')[2])
    end
    return sort!([(question.kind, get_name(question), String(Compiler.get_answer_text!(program, question.answer))) for question in program.questions
                  if question.answer != 0 && Compiler.is_circle_name(program.names, question.name) && any(in(used), split(get_name(question), ' ')[2:min(end, 3)])])
end

"Whether the program has a circle of functions whose result types come from rounds."
has_solved_circle(program) = any(question -> startswith(Compiler.get_text(program.names, question.name), Compiler.MEMBERS_START), program.questions)

"Whether the result type of a slot comes from the rounds of a circle with a solution: its record names the solution first."
function has_solved_type(program, slot)
    number = Compiler.find_question(program, Compiler.ASK_RESULT_TYPE, Compiler.get_number!(program.names, slot))
    return number != 0 && Compiler.get_record_solution(program, program.questions[number].reads) != 0
end

"""
Make random programs of one function with several methods, a call of it with values of open types, two helpers, and in each second program two constants. Ask for the errors of each program in a new one and after eight histories of one
to five edits, with questions about some functions after each edit. Ask also in two new programs with other names of the types, and in a new one in another order, with or without the walk, which must have the
same rows about its circles. Return how many programs were compared, how many of them have a circle, how many have a constant with a type in a circle, how often a circle came to a
bound (`report_limit!`), and how many programs have other errors, result types or rows.
"""
function compare_circles(random, program_count)
    circles = constants = different = limits = 0
    end_program!(program) = (limits += length(program.limits); free_program!(program))
    for index in 1:program_count
        has_constants = iseven(index)
        names = [sort!(shuffle(random, CIRCLE_RULES)[1:rand(random, 2:4)]); CIRCLE_HELPERS; has_constants ? CIRCLE_CONSTANTS : String[]]
        texts = Dict(name => make_circle_method(random, name, has_constants) for name in names)
        make_text(texts) = CIRCLE_START * join(texts[name] for name in names)
        program = make_circle_program(make_text(texts), 0)
        expected = find_circle_answers(program, names)
        circles += has_solved_circle(program)
        constants += any(name -> has_solved_type(program, get_circle_slot(name)), filter(in(CIRCLE_CONSTANTS), names))
        expected_rows = list_circle_rows(program)
        end_program!(program)
        program, asked = make_circle_program(make_text(texts), rand(random, 2:1_000_000)), shuffle(random, names)
        found, found_rows = find_circle_answers(program, asked), list_circle_rows(program)
        end_program!(program)
        if found != expected || found_rows != expected_rows
            different += 1
            println("The program:\n", join(texts[name] for name in names), "\nThe questions: ", join(asked, ", "), "\nThe answers and the rows of the circles in the order of the names:\n", join(setdiff([expected; expected_rows], [found; found_rows]), '\n'),
                    "\nThose in another order:\n", join(setdiff([found; found_rows], [expected; expected_rows]), '\n'), '\n')
        end
        for _ in 1:2
            new_names = Dict(zip(CIRCLE_RULES, shuffle(random, CIRCLE_RULES)))
            text = replace(make_text(texts), Regex("\\b($(join(CIRCLE_RULES, '|')))\\b") => name -> new_names[name])
            program = make_circle_program(text, rand(random, 1:1_000_000))
            found = find_circle_answers(program, [get(new_names, name, name) for name in names])
            end_program!(program)
            if list_answer_kinds(found, Dict()) != list_answer_kinds(expected, new_names)
                different += 1
                println("The program:\n", join(texts[name] for name in names), "\nIts answers:\n", join(expected, '\n'), "\nThe new names: ", new_names, "\nThe answers with them:\n", join(found, '\n'), '\n')
                break
            end
        end
        for _ in 1:8
            edits = [name => make_circle_method(random, name, has_constants) for name in rand(random, names, rand(random, 1:5))]
            program = make_circle_program(make_text(merge(texts, Dict(first(edits)))), rand(random, 0:1_000_000))
            steps = ["The first text has:\n$(last(first(edits)))"]
            for step in eachindex(edits)
                if step > 1
                    edit_circle!(program, last(edits[step]))
                    push!(steps, "An edit:\n$(last(edits[step]))")
                end
                asked = shuffle(random, names)[1:rand(random, 1:end)]
                find_circle_answers(program, asked)
                push!(steps, "The questions: $(join(asked, ", "))\n")
            end
            changed = shuffle(random, unique(first.(edits)))
            # The last text comes in one edit or in several.
            foreach(text -> edit_circle!(program, text), rand(random, Bool) ? [join(texts[name] for name in changed)] : [texts[name] for name in changed])
            asked = shuffle(random, names)
            found = find_circle_answers(program, asked)
            end_program!(program)
            if found != expected
                different += 1
                println("The program:\n", join(texts[name] for name in names), "\n", join(steps), "The last edits: ", join(changed, ", "), "\nThe questions: ", join(asked, ", "),
                        "\nThe answers of a new program:\n", join(expected, '\n'), "\nThe answers after the edits:\n", join(found, '\n'), '\n')
                break
            end
        end
    end
    return (; programs = program_count, circles, constants, limits, different)
end

"""
A circle whose rounds find a long chain of functions one after the other. In the first round, `find_number` gives an `Int`, so the round needs `take_step_1(Int, Any)`. This function waits for the circle, and it names
`take_step_2(Int, Any)` only behind the call that waits. At the end, `find_number` gives other types too, and the circle has only the functions for these. With `has_error`, a function in the middle has an error. Then each
other function waits for a few of the others only, but the circle is still one circle.
"""
function make_chain_program(step_count; has_error = false)
    steps = ["function take_step_$index(value, number)\n    found = find_rule(number)\n    $(has_error && index == div(step_count, 2) ? "found = missing_name\n    " : "")return $(index == step_count ? "found" : "take_step_$(index + 1)(value, number)")\nend\n"
             for index in 1:step_count]
    return """
        function find_number(number)
            if number === 1
                return 1
            end
            return find_rule(number)
        end
        function find_rule(number)
            if number === 2
                return "a"
            end
            return take_step_1(find_number(number), number)
        end
        """ * join(steps)
end

"""
The work for the circle of a chain: how many questions the last round has, how often the rounds of a circle got a list, and how many answers of rounds the solutions looked at. The number of answers must grow with the chain, and not with its
square. A circle gets its list from the walk, or a first one and the complete one.
"""
function count_circle_work(step_count; skips_walks = false, has_error = false)
    program = Compiler.make_program()
    program.skips_walks = skips_walks
    edit_circle!(program, make_chain_program(step_count; has_error))
    type = String(get_answer(program, Compiler.ASK_RESULT_TYPE, "find_number(Any)"))
    solutions = [String(Compiler.get_answer_text!(program, question.answer)) for question in program.questions
                 if question.answer != 0 && startswith(Compiler.get_text(program.names, question.name), Compiler.SOLUTION_START)]
    work = (; type, questions = length(program.questions), circles = length(solutions), lists = program.worker.list_count, asks = program.worker.round_ask_count)
    free_program!(program)
    return work
end

"The methods and constants of `main` before the edits of its branches. They are in no circle."
make_circle_start(names) = CIRCLE_START * join(name in CIRCLE_CONSTANTS ? "const $name = 1\n" : "function $(name in CIRCLE_RULES ? "use_rule(rule::$name, place, number)" : "$name(place, number)")\n    return 1\nend\n"
                                               for name in names)

"The changes, the result types and the errors in the answer of an edit. The numbers of the versions and of the new results of tests stay out: they count what all branches of the store have."
remove_store_counts(answer) = replace(answer, r"\"(program|version|function_version|compiled_count|ran_count)\": (\d+|\{[^{}]*\})" => "")

"The answers of some branches of a new store to edits. Each edit is the text of some definitions, and all branches get it before the next one. An answer that needs more than `limit` seconds is an error."
function find_branch_answers(start_text, branch_count, edits; limit = 20)
    return mktempdir() do folder
        with_new_server(folder; seed = 1) do ask
            code, answer = ask("set", "main"; input = start_text)
            code == 0 || error("the start of the branches has an error: $answer")
            foreach(number -> ask("branch", "branch$number", "main"), 1:branch_count)
            return [[remove_store_counts(last(ask("set", "branch$number", "--all"; input = text, limit))) for number in 1:branch_count] for text in edits]
        end
    end
end

"""
Make random programs, each with two edits of one start program. Two branches of one store get both edits, and the store has the branches of all programs. Each answer must come in time, and it must be that of a
store that only has one branch. With `skips_walks`, the rounds in the store of all branches find most questions of a circle late. Return how many programs were compared, and how many have another answer.
"""
function compare_circle_branches(random, program_count; skips_walks = false)
    different = 0
    names = [CIRCLE_RULES; CIRCLE_HELPERS; CIRCLE_CONSTANTS]
    start_text = make_circle_start(names)
    programs = [[join(make_circle_method(random, name, iseven(index)) for name in names) for _ in 1:2] for index in 1:program_count]
    mktempdir() do folder
        with_new_server(folder; seed = 1, skips_walks) do ask
            ask("set", "main"; input = start_text)
            for (index, edits) in enumerate(programs)
                expected = only.(find_branch_answers(start_text, 1, edits))
                branches = ["first$index", "second$index"]
                foreach(branch -> ask("branch", branch, "main"), branches)
                for (step, text) in enumerate(edits), branch in branches
                    found = try
                        remove_store_counts(last(ask("set", branch, "--all"; input = text, limit = 20)))
                    catch
                        println("No answer for the branch $branch. The edits:\n", join(edits, "\nand then:\n"))
                        rethrow()
                    end
                    found == expected[step] && continue
                    different += 1
                    println("The edits:\n", join(edits, "\nand then:\n"), "\nThe answer of a store with one branch to the edit $step:\n", expected[step], "\nThe answer of the branch $branch:\n", found, '\n')
                    break
                end
            end
        end
    end
    return (; branch_programs = program_count, different)
end

"A round of the random comparison: the circles of programs without a store, and those of branches of one store."
function compare_circle_round(random, program_count, branch_program_count)
    counts, branch_counts = compare_circles(random, program_count), compare_circle_branches(random, branch_program_count; skips_walks = rand(random, Bool))
    return merge(counts, branch_counts, (; different = counts.different + branch_counts.different))
end
