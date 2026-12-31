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
        isempty(tokens) && break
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
and an edit gives new types, new circles of calls, names that are missing, and methods that change a selection. `operation_chance` is the chance that a
function is an own method of an operator or of a function of the language, and that a value is a comparison of two structs. Without a chance, it draws
no number.
"""
function make_random_definition(random, program; operation_chance = 0.0)
    if rand(random) < 0.1
        text = make_narrower_method(random, program)
        text === nothing || return text
    end
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    structs, functions = filter(is_struct, definitions), filter(definition -> definition isa Giulia.FunctionDefinition, definitions)
    type() = isempty(structs) || rand(random) < 0.7 ? rand(random, ("Int", "Int", "Int", "Bool")) : rand(random, ("A", "B", "C"))
    if rand(random) < 0.2
        # In some programs a struct and a function have the same name, which is an error.
        return "struct $(rand(random) < 0.05 ? "f" : rand(random, ("A", "B", "C")))\n" * join(" x$i::$(type())\n" for i in 1:rand(random, 0:2)) * "end"
    end
    # A function with an argument of the type `Any` can find a field by its name.
    argument_type() = rand(random) < 0.3 ? "Any" : type()
    is_operation = operation_chance > 0 && rand(random) < operation_chance
    arguments = is_operation ? [rand(random, ("A", "B", "C")), rand(random) < 0.7 ? rand(random, ("A", "B", "C")) : type()] : [argument_type() for _ in 1:rand(random, 0:1)]
    make_values(names, depth) = join((make_value(name.type, depth - 1) for name in names), ", ")
    function make_value(type, depth)
        type in arguments && return "a$(findfirst(==(type), arguments))"
        type == "Any" && return make_value(rand(random, ("Int", "A", "B", "C")), depth)
        type == "Int" && return string(rand(random, 0:9))
        type == "Bool" && return rand(random, ("true", "(1 < 2)"))
        position = findfirst(definition -> definition.name == type, structs)
        return position === nothing || depth < 0 ? "1" : "$type($(make_values(structs[position].fields, depth)))"
    end
    function make_any_value()
        "Any" in arguments && rand(random) < 0.5 && return "a$(findfirst(==("Any"), arguments)).x$(rand(random, 1:2))"
        operation_chance > 0 && rand(random) < operation_chance &&
            return write_call(rand(random, COMPARISON_NAMES), [make_value(rand(random, ("A", "B", "C")), 2) for _ in 1:2])
        choice = rand(random)
        if choice < 0.6 && !isempty(functions)
            callee = rand(random, functions)
            # An assignment gives no value.
            callee.name == "setindex!" && return "missing(1)"
            values = [make_value(argument.type, 1) for argument in callee.arguments]
            # Without the struct, the value that is called is a number, and `1(8)` is a product in Julia.
            callee.name == "::" && first(values) == "1" && return "missing(1)"
            return write_call(callee.name, values) * (rand(random) < 0.1 ? ".x1" : "")
        end
        return choice < 0.97 ? make_value(type(), 2) : "missing(1)"
    end
    name = rand(random, is_operation ? ("==", "==", "!=", "<", "isless", "isequal", "+", "getindex", "::", "::") : ("f", "g", "h", "i", "j", "k"))
    written = rand(random) < 0.2 ? "::$(type())" : ""
    value = make_any_value()
    block = rand(random) < 0.7 ? "" : " if 1 < 2\n  return $(rand(random, (value, make_any_value())))\n end\n"
    head = write_method_head(name, join(("a$i::$argument" for (i, argument) in enumerate(arguments)), ", "))
    return "function $head$written\n x = $(make_any_value())\n$block return $value\nend"
end

is_struct(definition) = definition isa StructDefinition

"""
A method of a function for a type below the type of an argument of one of its methods, with the body of that method where the first small number after
the conditions is one larger. A call with a value of this type then selects the new method, so the edit changes a selection, and mostly a result too. The text always
reads. `nothing` when no method without keywords and default values has an argument of an open type.
"""
function make_narrower_method(random, program)
    definitions = [program.definitions[slot] for slot in sort!(collect(keys(program.definitions)))]
    supertypes = Dict(definition.name => definition.supertype for definition in definitions if is_struct(definition))
    function list_narrower_types(type)
        type == "Any" && return ["Bool"; "Int"; sort!(collect(keys(supertypes)))]
        startswith(type, "Union{") && return sort!(get_members(type))
        return sort!([name for (name, other) in supertypes if other == type])
    end
    places = [(definition, place, narrower) for definition in definitions
              if definition isa Giulia.FunctionDefinition && isempty(definition.keywords) && !contains(definition.text, r"[₀-₉]") &&
                 !contains(replace(first(split(definition.text, '\n')), definition.name => ""; count = 1), '=')
              for (place, argument) in enumerate(definition.arguments) for narrower in list_narrower_types(argument.type)]
    isempty(places) && return nothing
    definition, place, narrower = rand(random, places)
    # A definition has the type of a tuple with names as the compiler has it.
    write_type = Compiler.show_function_types
    # An argument `values::Any...` has the type `Vararg{Any}`, and no text has this type behind the name of an argument.
    write_argument(name, type) = startswith(type, "Vararg{") ? "$name::$(write_type(chop(type; head = 7, tail = 1)))..." : "$name::$(write_type(type))"
    arguments = join((write_argument(argument.name, index == place ? narrower : argument.type) for (index, argument) in enumerate(definition.arguments)), ", ")
    written = definition.result_type === nothing ? "" : "::$(write_type(definition.result_type))"
    body = replace(definition.text, r"^function [^\n]*\n" => ""; count = 1)
    # The conditions stay as they are, because a number there can be the level of the condition.
    conditions = match(r"^(\s*(requires|provides)\([^\n]*\n)*", body).match
    body = conditions * replace(chopprefix(body, conditions), r"(?<![\w.])\d{1,3}(?![\w.])" => (number -> string(parse(Int, number) + 1)); count = 1)
    # The definition says whether the name is one of the language, such as `Base.iterate`.
    language_names = startswith(definition.text, "function Base.") ? [definition.name] : String[]
    return "function $(write_method_head(definition.name, language_names, arguments))$written\n$body"
end

"""
A random program with tests of each function. Each test compares a call with the value that Julia gives, so it passes. `parameter_chance` is the chance that a method with type
parameters stands between a test and the call.
"""
function make_tested_program(random; condition_chance = 0.0, operation_chance = 0.0, print_chance = 0.0, parameter_chance = 0.0)
    program = make_program(make_random_program(random; function_count = 12, condition_chance, operation_chance, print_chance, has_open_fields = true))
    julia_module = load_in_julia(program)
    parts = [definition.text for (_, definition) in sort!(collect(program.definitions); by = first)]
    # The compiler has slots of its own too, such as `select f(T)`, which no test calls, and a condition makes the checker add the type `String` of its
    # reason. Neither is a function of the program.
    result_types = sort!([slot => type for (slot, type) in find_result_types(program) if haskey(program.definitions, slot)]; by = first)
    for (index, (slot, type)) in enumerate(result_types), call_index in 1:3
        test = make_test(random, program, julia_module, "test_$(index)_$call_index", slot, type; parameter_chance)
        test === nothing || push!(parts, test)
    end
    return join(parts, "\n")
end

"""
A test of one call of a function with random values, or `nothing` when a type has no value, when the call stops in Julia, or when its result has no `Int`
and no `Bool`. A value of an open type mostly goes through the function `as_<type>` of the program, so the call selects its method when the program runs.
A result of an open type goes into a variable, because the checker narrows a variable, and the test asks for the type that Julia gives. Some tests ask only
for the abstract type above it, which the run reads in the description of the type. With `parameter_chance`, a method with a type parameter for each argument, which comes before the
test, can make the call.
"""
function make_test(random, program, julia_module, name, slot, type; parameter_chance = 0.0)
    structs = Dict(definition.name => definition for definition in values(program.definitions) if is_struct(definition))
    is_exact(type) = type in ("Int", "Bool", "Nothing") || haskey(structs, type)
    function list_exact_types(type)
        type == "Any" && return ["Bool"; "Int"; "Nothing"; sort!(collect(keys(structs)))]
        startswith(type, "Union{") && return sort!(get_members(type))
        return sort!([name for (name, definition) in structs if definition.supertype == type])
    end
    has_helper(type) = any(definition -> definition isa Giulia.FunctionDefinition && definition.name == name_helper(type), values(program.definitions))
    function make_value(type)
        type == "Int" && return string(rand(random, (-1, 0, 1, 2, 100)))
        type == "Bool" && return string(rand(random, Bool))
        type == "Nothing" && return "nothing"
        if haskey(structs, type)
            fields = [make_value(field.type) for field in structs[type].fields]
            return any(isnothing, fields) ? nothing : "$type($(join(fields, ", ")))"
        end
        types = list_exact_types(type)
        value = isempty(types) ? nothing : make_value(rand(random, types))
        return value === nothing || !has_helper(type) || rand(random) < 0.3 ? value : "$(name_helper(type))($value)"
    end
    # The reads of fields down to an `Int` or a `Bool`, with the value that Julia gives, or `nothing`.
    function find_reads(text, type, value)
        while !(type in ("Int", "Bool"))
            haskey(structs, type) || return nothing
            fields = filter(field -> is_exact(field.type) && field.type != "Nothing" && isdefined(value, Symbol(field.name)), structs[type].fields)
            isempty(fields) && return nothing
            field = rand(random, fields)
            text, type, value = "$text.$(field.name)", field.type, getfield(value, Symbol(field.name))
        end
        return text, value
    end
    definition = program.definitions[slot]
    arguments = [make_value(argument.type) for argument in definition.arguments]
    any(isnothing, arguments) && return nothing
    call, method = write_call(definition.name, arguments), ""
    expression = Meta.parse(call)
    # Without a chance, the test draws no number, so the programs of the other comparisons stay the same.
    if parameter_chance > 0 && !isempty(arguments) && rand(random) < parameter_chance
        places = eachindex(arguments)
        call = "call_$name($(join(arguments, ", ")))"
        method = "function call_$name($(join(("a$place::P$place" for place in places), ", "))) where {$(join(("P$place" for place in places), ","))}\n" *
                 " return $(write_call(definition.name, ["a$place" for place in places]))\nend\n"
    end
    value = try
        Core.eval(julia_module, expression)
    catch exception
        exception isa Union{MethodError,FieldError,UndefRefError} && return nothing
        # A call that breaks a condition or a declaration stops in each system, so the test compares with any value of its type.
        exception isa Union{ConditionError,DeclarationError} || rethrow()
        type in ("Int", "Bool") && return "$(method)function $name()\n return $call == $(type == "Int" ? 0 : false)\nend"
        return "$(method)function $name()\n value = $call\n return true\nend"
    end
    if !is_exact(type)
        exact = value isa Bool ? "Bool" : value isa Int ? "Int" : value === nothing ? "Nothing" : string(nameof(typeof(value)))
        exact == "Nothing" && return "$(method)function $name()\n value = $call\n return value === nothing\nend"
        above = haskey(structs, exact) ? structs[exact].supertype : "Any"
        above != "Any" && rand(random) < 0.3 && return "$(method)function $name()\n value = $call\n return value isa $above\nend"
        reads = find_reads("value", exact, value)
        test = reads === nothing ? "true" : "$(first(reads)) == $(last(reads))"
        return "$(method)function $name()\n value = $call\n if value isa $exact\n  return $test\n end\n return false\nend"
    end
    reads = find_reads(call, type, value)
    return reads === nothing ? nothing : "$(method)function $name()\n return $(first(reads)) == $(last(reads))\nend"
end

"Whether the reason of a run is that of a broken condition."
is_broken_condition(message) = startswith(message, "the caller broke `") || occursin("` broke its `", message)

"""
Whether the message of an error in stock Julia is the reason of a run that broke a declaration: it reached a C function while a declaration
`no_outside_effect` was active, it reached another result while a `same_result` was active, it changed what a declaration `reads_only` or `writes` keeps, or the measure of a declaration `ends` was
below 0 or did not get smaller, an exception left a method whose declaration does not name it, or a method that declares `makes_nothing` or `makes` made a value or too many bytes.
"""
is_broken_declaration(message) =
    occursin(", and its run called the function `", message) || is_broken_result(message) || is_broken_writes(message) || is_broken_measure(message) || is_broken_depth(message) || is_broken_loop(message) ||
    is_broken_throws(message) || is_broken_makes(message)

"Whether the message is the reason of a run in which a method that declares `makes_nothing` made a value, or one that declares `makes` too many bytes. Stock Julia has no such error."
is_broken_makes(message) = endswith(message, "` declares `makes_nothing`, and its run made a value") || occursin("` declares `makes`, and its run made more bytes than `", message)

"Whether the message of an error in stock Julia is the reason of a run in which an exception left a method whose declaration does not name its type."
is_broken_throws(message) = occursin("`, and its run threw `", message)

"Whether the message of an error in stock Julia is the reason of a run that reached another result while a declaration `same_result` was active."
is_broken_result(message) = occursin("` declares `same_result`, and its run called the function `", message)

"Whether a message of the compiler is the error of a method that breaks a word of its set. A condition and a test, which keep a set without a `keeps`, have another start."
is_broken_set(message) = occursin(r"^`[^`]+` keeps `", message)

"Whether the message of an error in stock Julia is the reason of a run that changed what a declaration `reads_only` or `writes` keeps."
is_broken_writes(message) = occursin("`, and its run changed the ", message)

"Whether the message of an error in stock Julia is the reason of a run with a measure below 0, or with a measure that did not get smaller."
is_broken_measure(message) = occursin("` declares `ends`, and its measure is ", message)

"Whether the message of an error in stock Julia is the reason of a run with more calls inside each other than the depth of their method."
is_broken_depth(message) = occursin("` declares `ends`, and more calls of it than its depth `", message)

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
