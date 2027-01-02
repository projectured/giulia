# The random comparison of the circles of calls after edits. A call with values of open types needs the result type of each method that can fit it, so an edit of one method can put functions
# into a circle whose texts did not change. After a history of edits, a program must have the errors and the result types of a new program with the same text, in each order of the answers. The names of
# the types decide the order of the methods, as the random numbers of the types do in a store. So with other names, the same functions must have an error, and the result types must be the same.

load_helpers("LanguageRun")

const CIRCLE_RULES = ["Apple", "Berry", "Cherry", "Other", "Zebra"]
const CIRCLE_HELPERS = ["find_place", "find_part"]
const CIRCLE_START = """
    abstract type Rule end
    $(join("struct $name <: Rule\nend\n" for name in CIRCLE_RULES))
    struct Place
        rule::Any
    end
    function get_rule(place)::Any
        return (place::Place).rule
    end
    """
"The statements of a method. `OPEN` is a call that selects its method in the run, `HELPER` is one of the other functions, and `RULE` one of the types. The name `missing_name` is an error of the method."
const CIRCLE_BODIES = ["return OPEN", "return OPEN", "return OPEN", "inner = OPEN\n    inner === nothing && return nothing\n    return 1", "if number === 1\n        return HELPER\n    end\n    return nothing",
                       "if number === 1\n        return HELPER\n    end\n    return nothing", "return HELPER", "HELPER\n    return nothing", "return use_rule(RULE(), place, number)", "return number",
                       "return 1", "return missing_name"]

get_circle_slot(name) = name in CIRCLE_RULES ? "use_rule($name, Any, Any)" : "$name(Any, Any)"

function make_circle_method(random, name)
    body = replace(rand(random, CIRCLE_BODIES), "OPEN" => "use_rule(get_rule(place), place, number)", "HELPER" => "$(rand(random, CIRCLE_HELPERS))(place, number)", "RULE" => rand(random, CIRCLE_RULES))
    return "function $(name in CIRCLE_RULES ? "use_rule(rule::$name, place, number)" : "$name(place, number)")$(rand(random) < 0.2 ? "::Any" : "")\n    $body\nend\n"
end

"Give a program the texts of some methods."
function edit_circle!(program, text)
    reading = Compiler.read_definitions(text, program.names)
    foreach(index -> Compiler.set_definition!(program, reading.definitions[index].slot, Compiler.get_read_definition_text(reading, index)), eachindex(reading.definitions))
    Compiler.update_program!(program)
end

"A new program. A seed above 0 mixes the order in which the compiler finds its answers."
function make_circle_program(text, order_seed)
    program = Compiler.make_program()
    program.order_seed = order_seed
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

"Whether the program has a circle of functions whose result types come from rounds."
has_solved_circle(program) = any(question -> startswith(Compiler.get_text(program.names, question.name), Compiler.MEMBERS_START), program.questions)

"""
Make random programs of one function with several methods, a call of it with values of open types, and two helpers. Ask for the errors of each program in a new one and after eight histories of one
to five edits, with questions about some functions after each edit. Ask also in two new programs with other names of the types. Return how many programs were compared, how many of them have a
circle, and how many have other errors or result types after a history or with other names.
"""
function compare_circles(random, program_count)
    circles = different = 0
    for _ in 1:program_count
        names = [sort!(shuffle(random, CIRCLE_RULES)[1:rand(random, 2:4)]); CIRCLE_HELPERS]
        texts = Dict(name => make_circle_method(random, name) for name in names)
        make_text(texts) = CIRCLE_START * join(texts[name] for name in names)
        program = make_circle_program(make_text(texts), 0)
        expected = find_circle_answers(program, names)
        circles += has_solved_circle(program)
        free_program!(program)
        for _ in 1:2
            new_names = Dict(zip(CIRCLE_RULES, shuffle(random, CIRCLE_RULES)))
            text = replace(make_text(texts), Regex("\\b($(join(CIRCLE_RULES, '|')))\\b") => name -> new_names[name])
            program = make_circle_program(text, rand(random, 1:1_000_000))
            found = find_circle_answers(program, [get(new_names, name, name) for name in names])
            free_program!(program)
            if list_answer_kinds(found, Dict()) != list_answer_kinds(expected, new_names)
                different += 1
                println("The program:\n", join(texts[name] for name in names), "\nIts answers:\n", join(expected, '\n'), "\nThe new names: ", new_names, "\nThe answers with them:\n", join(found, '\n'), '\n')
                break
            end
        end
        for _ in 1:8
            edits = [name => make_circle_method(random, name) for name in rand(random, names, rand(random, 1:5))]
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
            free_program!(program)
            if found != expected
                different += 1
                println("The program:\n", join(texts[name] for name in names), "\n", join(steps), "The last edits: ", join(changed, ", "), "\nThe questions: ", join(asked, ", "),
                        "\nThe answers of a new program:\n", join(expected, '\n'), "\nThe answers after the edits:\n", join(found, '\n'), '\n')
                break
            end
        end
    end
    return (; programs = program_count, circles, different)
end
