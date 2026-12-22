# Random changes: of the tokens of a text, of a definition, and a random program with tests.

using Base: JuliaSyntax

load_helpers("JuliaComparison", "RandomProgram")

const EXTRA_TOKENS = ["1", "true", "false", "x", "::", "Int", "Bool", "State", "==", "<", "+", "-", "*", "(", ")", ",", ".",
                      "=", "if", "else", "elseif", "end", "return", "\n", "wrap", "advance", "position", "speed", "state"]

split_tokens(text) = [String(codeunits(text)[token.range]) for token in JuliaSyntax.tokenize(text)]

"Change one to three tokens: replace one, remove one, add one of `extra_tokens`, or take one of another place."
function mutate(random, tokens; extra_tokens = EXTRA_TOKENS)
    tokens = copy(tokens)
    for _ in 1:rand(random, 1:3)
        position = rand(random, eachindex(tokens))
        choice = rand(random, 1:4)
        if choice == 1
            tokens[position] = rand(random, extra_tokens)
        elseif choice == 2
            deleteat!(tokens, position)
        elseif choice == 3
            insert!(tokens, position, " " * rand(random, extra_tokens) * " ")
        else
            tokens[position] = rand(random, tokens)
        end
    end
    return join(tokens)
end

"""
A random definition for a program. It mostly uses definitions that exist, so most functions are valid,
and an edit gives new types, new circles of calls, and names that are missing.
"""
function make_random_definition(random, program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs, functions = filter(is_struct, definitions), filter(!is_struct, definitions)
    type() = isempty(structs) || rand(random) < 0.7 ? rand(random, ("Int", "Int", "Int", "Bool")) : rand(random, ("A", "B", "C"))
    if rand(random) < 0.2
        # In some programs a struct and a function have the same name, which is an error.
        return "struct $(rand(random) < 0.05 ? "f" : rand(random, ("A", "B", "C")))\n" * join(" x$i::$(type())\n" for i in 1:rand(random, 0:2)) * "end"
    end
    arguments = [type() for _ in 1:rand(random, 0:1)]
    make_values(names, depth) = join((make_value(name.type, depth - 1) for name in names), ", ")
    function make_value(type, depth)
        type in arguments && return "a1"
        type == "Int" && return string(rand(random, 0:9))
        type == "Bool" && return rand(random, ("true", "1 < 2"))
        position = findfirst(definition -> definition.name == type, structs)
        return position === nothing || depth < 0 ? "1" : "$type($(make_values(structs[position].fields, depth)))"
    end
    function make_any_value()
        choice = rand(random)
        if choice < 0.6 && !isempty(functions)
            callee = rand(random, functions)
            return "$(callee.name)($(make_values(callee.arguments, 2)))" * (rand(random) < 0.1 ? ".x1" : "")
        end
        return choice < 0.97 ? make_value(type(), 2) : "missing(1)"
    end
    name = rand(random, ("f", "g", "h", "i", "j", "k"))
    written = rand(random) < 0.2 ? "::$(type())" : ""
    value = make_any_value()
    block = rand(random) < 0.7 ? "" : " if 1 < 2\n  return $(rand(random, (value, make_any_value())))\n end\n"
    return "function $name($(join(("a$i::$argument" for (i, argument) in enumerate(arguments)), ", ")))$written\n x = $(make_any_value())\n$block return $value\nend"
end

is_struct(definition) = definition isa StructDefinition

"A random program with tests of each function. Each test compares a call with the value that Julia gives, so it passes."
function make_tested_program(random; condition_chance = 0.0)
    program = make_program(make_random_program(random; function_count = 12, condition_chance))
    julia_module = load_in_julia(program)
    parts = [definition.text for (_, definition) in sort!(collect(program.definitions); by = first)]
    # A condition makes the checker add the type `String` of its reason, which is no function of the program.
    functions = sort!([slot => type for (slot, type) in find_result_types(program) if haskey(program.definitions, slot)])
    for (index, (slot, type)) in enumerate(functions), call_index in 1:3
        test = make_test(random, program, julia_module, "test_$(index)_$call_index", slot, type)
        test === nothing || push!(parts, test)
    end
    return join(parts, "\n")
end

"A test of one call of a function with random values, or `nothing` when its result has no `Int` and no `Bool`."
function make_test(random, program, julia_module, name, slot, type)
    function make_value(type)
        type == "Int" && return string(rand(random, (-1, 0, 1, 2, 100)))
        type == "Bool" && return string(rand(random, Bool))
        return "$type($(join((make_value(field.type) for field in program.definitions[type].fields), ", ")))"
    end
    definition = program.definitions[slot]
    call = "$(definition.name)($(join((make_value(argument.type) for argument in definition.arguments), ", ")))"
    while !(type in ("Int", "Bool"))
        fields = program.definitions[type].fields
        isempty(fields) && return nothing
        field = rand(random, fields)
        call, type = "$call.$(field.name)", field.type
    end
    expected = try
        Core.eval(julia_module, Meta.parse(call))
    catch exception
        # A call that breaks a condition or a declaration stops in each system, so the test compares with any value of its type.
        exception isa ConditionError || exception isa ErrorException && is_broken_declaration(exception.msg) || rethrow()
        type == "Int" ? 0 : false
    end
    return "function $name()\n return $call == $expected\nend"
end

"Whether the reason of a run is that of a broken condition."
is_broken_condition(message) = startswith(message, "the caller broke `") || occursin("` broke its `", message)

"""
Whether the message of an error in stock Julia is the reason of a run that broke a declaration: it reached a C function while a declaration
`no_outside_effect` was active, it reached another result while a `same_result` was active, it changed what a declaration `reads_only` or `writes` keeps, or the measure of a declaration `ends` was
below 0 or did not get smaller.
"""
is_broken_declaration(message) =
    occursin(", and its run called the C function `", message) || is_broken_result(message) || is_broken_writes(message) || is_broken_measure(message) || is_broken_loop(message)

"Whether the message of an error in stock Julia is the reason of a run that reached another result while a declaration `same_result` was active."
is_broken_result(message) = occursin("` declares `same_result`, and its run called the function `", message)

"Whether the message of an error in stock Julia is the reason of a run that changed what a declaration `reads_only` or `writes` keeps."
is_broken_writes(message) = occursin("`, and its run changed the ", message)

"Whether the message of an error in stock Julia is the reason of a run with a measure below 0, or with a measure that did not get smaller."
is_broken_measure(message) = occursin("` declares `ends`, and its measure is ", message)

"Whether the message of an error in stock Julia is the reason of a run with such a measure of a loop."
is_broken_loop(message) = occursin("` declares `ends` for a `while`, and its measure `", message)

"Change a number, a `Bool` or an operator in a definition."
function make_edit(random, definition)
    choices = [["0", "1", "2", "7", "100"], ["true", "false"], ["+", "-", "*"], ["<", "=="]]
    tokens = split_tokens(definition.text)
    positions = findall(token -> any(choice -> token in choice, choices), tokens)
    isempty(positions) && return definition.text
    position = rand(random, positions)
    tokens[position] = rand(random, choices[findfirst(choice -> tokens[position] in choice, choices)])
    return join(tokens)
end
