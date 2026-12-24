# The types that the compiler finds for the results of the functions are those that stock Julia finds.

include_comparison("LanguageComparison")
load_test_definitions("Example", "EXAMPLE")
load_test_definitions("RandomEdit", "EXTRA_TOKENS", "split_tokens", "mutate")
load_test_definitions("JuliaComparison", "describe_type")
load_test_definitions("CheckerTest", "STATE", "ROUND_SHAPES", "PROGRAMS_WITH_TYPES")

make_program(text) = ask_about(text)
load_in_julia(program) = define_in_julia(sort_definitions(program.text))
check_program(program) = Dict(slot => (; errors = [(; line, message) for (other, line, message) in find_errors(program) if other == slot]) for slot in get_slots(program))

"The definitions of a program in an order that Julia can run: each type stands before the definitions that name it."
function sort_definitions(text)
    definitions = ask_compiler("definitions", [text])
    find_type_name(definition) = (found = match(r"^(?:(?:mutable )?struct|abstract type) (\w+)"m, definition); found === nothing ? nothing : found[1])
    types = Dict(find_type_name(definition) => definition for definition in definitions)
    sorted = Set{String}()
    result = String[]
    function add_definition!(definition)
        definition in sorted && return
        push!(sorted, definition)
        foreach(word -> haskey(types, word.match) && add_definition!(types[word.match]), eachmatch(r"\w+", definition))
        push!(result, definition)
    end
    foreach(add_definition!, definitions)
    return join(result, "\n\n")
end

"The slots of the functions that the text of a program defines."
list_functions(program) = filter(endswith(')'), ask_compiler("slots", [program.text]))

"The result type that the compiler finds for each function of a program, by slot."
find_result_types(program) = Dict(slot => String(last(split(ask_program(program, "results", slot), ' '; limit = 2))) for slot in list_functions(program))

"The result type that Julia finds for each function of a program, by slot. A function that never ends has none."
function find_julia_result_types(program)
    julia_module = load_in_julia(program)
    return Base.invokelatest(() -> Dict(slot => find_julia_result_type(julia_module, slot) for slot in list_functions(program)))
end

function find_julia_result_type(julia_module, slot)
    name, types... = (Core.eval(julia_module, part) for part in Meta.parse(slot).args)
    type = only(Base.return_types(name, Tuple{types...}))
    return type === Union{} ? "no result" : describe_type(type)
end

"""
Make `count` random changes of the example. For each program that the compiler accepts, Julia must find the same types. For an operation with a value of an open type,
such as `wrap == 0`, Julia finds a wider type, because it counts `missing` and the methods of others.
"""
function compare_random_types(random, count)
    tokens = split_tokens(EXAMPLE)
    texts = [mutate(random, tokens) for _ in 1:count]
    accepted = different = 0
    for (text, answer) in zip(texts, ask_compiler("trees", texts))
        startswith(answer, 'e') && continue
        program = ask_about(text)
        isempty(find_errors(program)) || continue
        accepted += 1
        types, julia_types = find_result_types(program), find_julia_result_types(program)
        wider_types = any(contains(r"\bAny\b"), keys(types)) ? ["no result", "Any", "Union"] : ["no result"]
        all(slot -> julia_types[slot] in (types[slot], wider_types...), keys(types)) && continue
        different += 1
        println("Julia finds other types for the program:\n$text\nthe compiler: $types\nJulia: $julia_types\n")
    end
    return (; accepted, different)
end

function compare_chosen_types()
    for (name, text) in PROGRAMS_WITH_TYPES
        program = make_program(text)
        @test (name, find_result_types(program)) == (name, find_julia_result_types(program))
    end
    load_test_definitions("CheckerTest", "a method that takes each value is an error for an array when Julia finds the call ambiguous")
end
