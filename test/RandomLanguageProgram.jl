# Makes random programs that use each part of the language. The programs are correct, and most of their runs end without an error.
# Each function calls only functions before it, and each loop counts its passes, so each run ends.

load_helpers("RandomOperation")

const NUMBER_TYPES = ["Int", "UInt8", "Int32", "UInt32", "UInt64", "Int8", "Int16", "UInt16"]
const FLOAT_TYPES = ["Float64", "Float32"]
const ADDRESS_TYPES = ["Ptr{Nothing}", "Ptr{Int32}", "Ptr{Ptr{Float64}}"]

struct LanguageStruct
    name::String
    is_mutable::Bool
    field_types::Vector{String}
end

struct LanguageKeyword
    name::String
    type::String
    has_default::Bool
end

struct LanguageFunction
    name::String
    argument_types::Vector{String}
    default_count::Int                       # the last arguments, which have a default value
    keywords::Vector{LanguageKeyword}
    result_type::String                      # "" for a function that gives no value
end

mutable struct LanguageGenerator
    const random::MersenneTwister
    const structs::Vector{LanguageStruct}
    const constants::Dict{String,String}     # the type of each constant
    const functions::Vector{LanguageFunction}
    const types::Vector{String}              # the types that the program uses
    call_count::Int                          # the calls that the function can still hold
    count::Int                               # gives each variable of a loop a name of its own
    const planned::Vector{Tuple{String,Vector{String}}}      # the own methods of comparisons that come after the function: the name and the types
end

# The functions of the language that get own methods, with the numbers of their arguments. The object of the program is the first one.
const OWN_FUNCTIONS = ["length" => 1:2, "getindex" => 1:3, "getindex" => 1:3, "setindex!" => 2:4, "setindex!" => 2:4, "isless" => 2:2, "isless" => 2:2, "isless" => 2:2,
                       "div" => 2:2, "rem" => 2:2, "xor" => 2:2, "copy" => 1:2, "push!" => 2:3, "pop!" => 1:1, "sqrt" => 1:1, "round" => 1:1, "codeunit" => 2:2, "ncodeunits" => 1:1,
                       "Int" => 1:1, "UInt8" => 1:1, "Float64" => 1:1, "Bool" => 1:1, "Char" => 1:1, "String" => 1:1, "Symbol" => 1:1]

write_own_name(name) = write_method_name(name, first.(OWN_FUNCTIONS))
is_array(type) = startswith(type, "Vector{")
get_element(type) = type[8:end-1]
find_struct_of(generator, type) = (index = findfirst(other -> other.name == type, generator.structs); index === nothing ? nothing : generator.structs[index])
has_chance(generator, part) = rand(generator.random) < part
choose(generator, values) = rand(generator.random, values)

"""
A random program as a text, without the functions of `Text.gl`, the names of its functions that get a text and give a text, and the generator, which
knows the structs, the constants and the functions of the program.
"""
function make_language_program(random; struct_count = rand(random, 0:4), function_count = rand(random, 2:8))
    types = [NUMBER_TYPES; FLOAT_TYPES; ADDRESS_TYPES; "Vector{Ptr{Int32}}"; "Int"; "Int"; "Bool"; "Bool"; "String"; "Char"; "Symbol"; "Vector{Int}"; "Vector{UInt8}"; "Vector{String}";
             "Vector{Vector{Int32}}"; "Vector{Float64}"; "Vector{Char}"; "Vector{Symbol}"]
    generator = LanguageGenerator(random, [], Dict(), [], types, 0, 0, [])
    parts = String[]
    for index in 1:struct_count
        name, is_mutable = "S$index", rand(random) < 0.5
        field_types = [choose(generator, types) for _ in 1:rand(random, 0:4)]
        rand(random) < 0.3 && push!(field_types, "Vector{$name}")
        push!(generator.structs, LanguageStruct(name, is_mutable, field_types))
        push!(types, name, name, "Vector{$name}")
        push!(parts, "$(is_mutable ? "mutable " : "")struct $name\n$(join("    x$place::$type\n" for (place, type) in enumerate(field_types)))end\n")
    end
    for (index, type) in enumerate(("Int", "Int", "Bool", "String", "Float64", "Char", "Symbol"))
        generator.constants["C$index"] = type
        push!(parts, "const C$index = $(make_literal(generator, type))\n")
    end
    operation_count = isempty(generator.structs) ? 0 : choose(generator, 0:8)
    heads = shuffle(random, [fill(nothing, function_count); [make_operation(generator) for _ in 1:operation_count]])
    append!(generator.planned, (head.name, types) for head in heads if head !== nothing && is_comparison_name(head.name) for types in list_method_types(head))
    for (index, head) in enumerate(heads)
        if head === nothing
            push!(parts, make_function(generator, "f$(choose(generator, 1:5))", index))
        elseif !has_same_types(generator, head)
            push!(parts, make_function_text(generator, head))
            filter!(((name, types),) -> name != head.name || !(types in list_method_types(head)), generator.planned)
        end
    end
    runs = ["run_$index" for index in 1:3]
    append!(parts, (make_run(generator, name) for name in runs))
    foreach(type -> is_array(type) && push!(types, get_element(type)), types)          # it also comes to the types that it adds
    return join(parts, "\n") * join(make_description(generator, type) for type in unique(types)), runs, generator
end

"The types of the methods of a function: one for each count of the arguments with a default value that a call gives."
list_method_types(callee::LanguageFunction) = [callee.argument_types[1:end-count] for count in 0:callee.default_count]

"Whether a function has a method with the name and the types of another one. Julia keeps only the later one of the two."
has_same_types(generator, callee) =
    any(other -> other.name == callee.name && !isempty(intersect(list_method_types(other), list_method_types(callee))), generator.functions)

"""
A function, whose last arguments can have a default value, and which can have keywords. A function with the types of another one gets another name.
"""
function make_function(generator, name, index)
    argument_types = [choose(generator, generator.types) for _ in 1:choose(generator, 0:3)]
    default_count = !isempty(argument_types) && has_chance(generator, 0.25) ? choose(generator, 1:length(argument_types)) : 0
    keywords = has_chance(generator, 0.25) ? make_keywords(generator) : LanguageKeyword[]
    result_type = has_chance(generator, 0.15) ? "" : choose(generator, generator.types)
    callee = LanguageFunction(name, argument_types, default_count, keywords, result_type)
    return make_function_text(generator, has_same_types(generator, callee) ? LanguageFunction("g$index", argument_types, default_count, keywords, result_type) : callee)
end

make_keywords(generator) =
    [LanguageKeyword("k$place", choose(generator, generator.types), has_chance(generator, 0.7)) for place in 1:choose(generator, 1:3)]

"""
An own method of an operator or of a function of the language. A struct is at one place or more. The last places of an index can have a default value, and
a function with a call as `length(x)` can have default values and keywords.
"""
function make_operation(generator::LanguageGenerator)
    is_operator = has_chance(generator, 0.5)
    name, count = is_operator ? choose(generator, OPERATORS) : (((name, counts) = choose(generator, OWN_FUNCTIONS)); (name, choose(generator, counts)))
    make_struct() = choose(generator, generator.structs).name
    argument_types = [has_chance(generator, 0.7) ? choose(generator, generator.types) : make_struct() for _ in 1:count]
    # Most often, the two values of a comparison have the same type.
    is_comparison_name(name) && has_chance(generator, 0.6) && fill!(argument_types, make_struct())
    is_operator && any(type -> find_struct_of(generator, type) !== nothing, argument_types) || (argument_types[1] = make_struct())
    is_called = !is_operator && !(name in ("getindex", "setindex!", "isless"))
    free_count = is_called || name == "getindex" ? count - 1 : name == "setindex!" ? count - 2 : 0
    default_count = free_count > 0 && has_chance(generator, 0.25) ? choose(generator, 1:free_count) : 0
    result_type = is_comparison_name(name) ? "Bool" : name == "setindex!" || is_called && has_chance(generator, 0.15) ? "" : choose(generator, generator.types)
    return LanguageFunction(name, argument_types, default_count, is_called && has_chance(generator, 0.2) ? make_keywords(generator) : LanguageKeyword[], result_type)
end

"The text of a new function. A default value uses the arguments and the keywords before it."
function make_function_text(generator, callee)
    (; name, result_type) = callee
    generator.call_count = 3
    variables = Dict{String,String}()
    text = make_arguments_text(generator, callee, variables)
    body, _ = make_statements(generator, variables, result_type, 1, true, false)
    # A function that always ends with an error has no result, except a written one.
    written = result_type != "" && (has_chance(generator, 0.3) || !occursin("return ", body)) ? "::$result_type" : ""
    push!(generator.functions, callee)
    return "function $(write_own_name(name))($text)$written\n$(body)end\n"
end

"""
The text of the arguments and the keywords of a function, with a new default value for each one that has one. It adds each argument and each
keyword to the variables, because a later default value and the body can use them.
"""
function make_arguments_text(generator, callee, variables)
    arguments = String[]
    for (place, type) in enumerate(callee.argument_types)
        default = place > length(callee.argument_types) - callee.default_count ? " = $(make_value(generator, variables, type, 2))" : ""
        push!(arguments, "a$place::$type$default")
        variables["a$place"] = type
    end
    keyword_texts = String[]
    for keyword in callee.keywords
        default = keyword.has_default ? " = $(make_value(generator, variables, keyword.type, 2))" : ""
        push!(keyword_texts, "$(keyword.name)::$(keyword.type)$default")
        variables[keyword.name] = keyword.type
    end
    return join(arguments, ", ") * (isempty(callee.keywords) ? "" : "; " * join(keyword_texts, ", "))
end

"""
A new text of a function of the program, with the same arguments, keywords and result type, so it has the same methods. Its default values are new.
It calls only the functions before it, so no call reaches it again.
"""
function make_new_text(generator, index)
    callee = generator.functions[index]
    planned = [(other.name, types) for other in generator.functions[index:end] if is_comparison_name(other.name) for types in list_method_types(other)]
    before = LanguageGenerator(generator.random, generator.structs, generator.constants, generator.functions[1:index-1], generator.types, 3, generator.count, planned)
    variables = Dict{String,String}()
    text = make_arguments_text(before, callee, variables)
    body, _ = make_statements(before, variables, callee.result_type, 1, true, false)
    generator.count = before.count
    return "function $(write_own_name(callee.name))($text)$(callee.result_type == "" ? "" : "::$(callee.result_type)")\n$(body)end\n"
end

"A function that calls another one and describes its result, and also its arguments, because the call can change them."
function make_run(generator, name)
    callee = choose(generator, generator.functions)
    lines, parts, variables = String[], String[], Dict{String,String}("text" => "String")
    generator.call_count = 3
    count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
    for (place, type) in enumerate(callee.argument_types[1:count])
        push!(lines, "b$place = $(make_value(generator, variables, type, 3))")
        variables["b$place"] = type
        push!(parts, "describe(b$place, 4)")
    end
    # The keywords are variables of the same names, which `; k1` gives.
    keywords = [keyword for keyword in callee.keywords if !keyword.has_default || has_chance(generator, 0.5)]
    for keyword in keywords
        push!(lines, "$(keyword.name) = $(make_value(generator, variables, keyword.type, 3))")
        variables[keyword.name] = keyword.type
        push!(parts, "describe($(keyword.name), 4)")
    end
    given = isempty(keywords) ? "" : "; " * join((keyword.name for keyword in keywords), ", ")
    call = write_call(callee.name, ["b$place" for place in 1:count], given)
    push!(lines, callee.result_type == "" ? call : "result = $call")
    callee.result_type == "" || pushfirst!(parts, "describe(result, 4)")
    return "function $name(text::String)\n    $(join(lines, "\n    "))\n    return join_texts([$(join([parts; "text"], ", "))], \"; \")\nend\n"
end

"A function that gives a text for a value of a type. The depth ends the way through a struct that holds itself."
function make_description(generator, type)
    start = "function describe(value::$type, depth::Int)::String\n"
    body = if type == "String"
        "return combine_texts([\"<\", value, \">\"])\n"
    elseif type == "Bool"
        "if value\nreturn \"yes\"\nend\nreturn \"no\"\n"
    elseif type == "UInt64"
        "return combine_texts([make_number_text(Int(value >>> 1)), \":\", make_number_text(Int(value & UInt64(1)))])\n"
    elseif type in NUMBER_TYPES || type in ADDRESS_TYPES
        "return make_number_text(Int(value))\n"
    elseif type == "Char"
        # A character whose bytes are no UTF-8 has no code point, so its description ends the run, as in Julia.
        "return make_number_text(Int(value))\n"
    elseif type == "Symbol"
        # The language has no text of a symbol before step 4, so a symbol is its place in a list, or "other".
        """
        symbols = [:a, :b, :ab, :ba, :size, :push!, :x1, Symbol(""), Symbol("0"), Symbol("1"), Symbol("aa")]
        for index in 1:length(symbols)
            if value === symbols[index]
                return make_number_text(index)
            end
        end
        return "other"
        """
    elseif type in FLOAT_TYPES
        # The bits of a `NaN` that an operation makes are not the same in each compiler, so each `NaN` has one text (decision 9).
        "if value != value\nreturn \"NaN\"\nend\nreturn describe(reinterpret($(type == "Float64" ? "UInt64" : "UInt32"), value), depth)\n"
    elseif is_array(type)
        """
        if depth == 0
            return "..."
        end
        texts = String[]
        for element in value
            push!(texts, describe(element, depth - 1))
        end
        return combine_texts(["[", join_texts(texts, " "), "]"])
        """
    else
        fields = find_struct_of(generator, type).field_types
        isempty(fields) ? "return \"$type()\"\n" :
            "if depth == 0\nreturn \"...\"\nend\nreturn combine_texts([\"$type(\", join_texts([$(join(("describe(value.x$place, depth - 1)" for place in eachindex(fields)), ", "))], \", \"), \")\"])\n"
    end
    return start * body * "end\n"
end

"""
The text of some statements, and whether a path reaches their end. `variables` holds the variables with a value, and then those at
the end of the block.
"""
function make_statements(generator, variables, result_type, depth, must_return, is_in_loop)
    indent = "    "^depth
    lines = String[]
    for _ in 1:choose(generator, 0:(depth == 1 ? 6 : 3))
        kind = choose(generator, 1:20)
        if kind <= 4 && depth < 4
            text, continues = make_if(generator, variables, result_type, depth, is_in_loop)
            push!(lines, text)
            continues || return join(lines), false
        elseif kind <= 7 && depth < 4
            push!(lines, make_loop(generator, variables, result_type, depth))
        elseif kind == 8 && is_in_loop
            push!(lines, "$indent$(choose(generator, ("break", "continue")))\n")
            return join(lines), false
        elseif kind <= 12
            change = make_change(generator, variables)
            change == "" || push!(lines, "$indent$change\n")
        elseif kind == 13 && generator.call_count > 0 && !isempty(generator.functions)
            # An operator and brackets give a value, so they are no statement of their own. `make_change` has the other ones.
            callee = choose(generator, generator.functions)
            is_operator_name(callee.name) || callee.name in ("getindex", "setindex!") || push!(lines, "$indent$(make_call(generator, variables, callee, 2))\n")
        elseif kind == 14 && has_chance(generator, 0.1)
            push!(lines, "$(indent)error($(make_value(generator, variables, "String", 1)))\n")
            return join(lines), false
        else
            # The name of a variable tells its type, so it has one type on each path.
            type = choose(generator, generator.types)
            tag = filter(isletter, type) * string(count(==('{'), type), filter(isdigit, type))
            names = sort!([name for (name, other) in variables if other == type && !startswith(name, 'i')])
            name = !isempty(names) && has_chance(generator, 0.4) ? choose(generator, names) : "v$(choose(generator, 1:2))_$tag"
            get(variables, name, type) == type || continue           # a loop has a variable with this name and another type
            push!(lines, "$indent$name = $(make_value(generator, variables, type, 3))\n")
            variables[name] = type
        end
    end
    must_return || return join(lines), true
    push!(lines, result_type == "" ? (depth > 1 || has_chance(generator, 0.5) ? "$(indent)return\n" : "") : "$(indent)return $(make_value(generator, variables, result_type, 3))\n")
    return join(lines), false
end

function make_if(generator, variables, result_type, depth, is_in_loop)
    indent = "    "^depth
    lines, ends = String[], Dict{String,String}[]
    branch_count = choose(generator, 1:3)
    for index in 1:branch_count
        # The condition of an `elseif` runs only when the ones before it are false, and no condition gives a variable a value.
        push!(lines, "$indent$(index == 1 ? "if" : "elseif") $(make_value(generator, variables, "Bool", 3))\n")
        branch_variables = copy(variables)
        text, continues = make_statements(generator, branch_variables, result_type, depth + 1, has_chance(generator, 0.2), is_in_loop)
        push!(lines, text)
        continues && push!(ends, branch_variables)
    end
    if has_chance(generator, 0.5)
        branch_variables = copy(variables)
        text, continues = make_statements(generator, branch_variables, result_type, depth + 1, has_chance(generator, 0.2), is_in_loop)
        push!(lines, "$(indent)else\n", text)
        continues && push!(ends, branch_variables)
    else
        push!(ends, copy(variables))
    end
    push!(lines, "$(indent)end\n")
    isempty(ends) && return join(lines), false
    merge!(variables, Dict(name => type for (name, type) in first(ends) if all(other -> haskey(other, name), ends)))
    return join(lines), true
end

"A loop with at most 6 passes. The variables that get their first value in it have no value after it."
function make_loop(generator, variables, result_type, depth)
    indent = "    "^depth
    generator.count += 1
    counter = "i$(generator.count)_count"
    loop_variables = copy(variables)
    kind = choose(generator, 1:4)
    if kind == 1
        head = "while $(make_value(generator, variables, "Bool", 2))"
    elseif kind == 2
        head = "while true"
    else
        name = has_chance(generator, 0.2) && !isempty(variables) ? choose(generator, sort!(collect(keys(variables)))) : "i$(generator.count)"
        if kind == 3
            type = "Int"
            head = "for $name in $(choose(generator, (1, 1, 1, 0, -3))):$(choose(generator, (3, 5, make_value(generator, variables, "Int", 1))))"
        elseif has_chance(generator, 0.2)
            type = "Char"
            head = "for $name in $(make_value(generator, variables, "String", 2))"
        else
            array_type = choose(generator, filter(is_array, generator.types))
            type = get_element(array_type)
            head = "for $name in $(make_value(generator, variables, array_type, 2))"
        end
        loop_variables[name] = type
    end
    body, continues = make_statements(generator, loop_variables, result_type, depth + 1, false, true)
    count = "$indent    $counter = $counter + 1\n$indent    if $counter > 6\n$indent        break\n$indent    end\n"
    return "$indent$counter = 0\n$indent$head\n$count$body$(indent)end\n"
end

"A statement that changes an array or a struct, or an empty text when no variable holds one."
function make_change(generator, variables)
    own_methods = [(name, callee) for callee in generator.functions if callee.name == "setindex!" for (name, type) in variables if type == first(callee.argument_types)]
    if generator.call_count > 0 && !isempty(own_methods) && has_chance(generator, 0.5)
        name, callee = choose(generator, sort!(own_methods; by = first))
        generator.call_count -= 1
        count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
        return write_call(callee.name, [name; [make_value(generator, variables, type, 2) for type in callee.argument_types[2:count]]])
    end
    places = sort!([(name, type) for (name, type) in variables if is_array(type) || (other = find_struct_of(generator, type)) !== nothing && other.is_mutable && !isempty(other.field_types)])
    isempty(places) && return ""
    name, type = choose(generator, places)
    if !is_array(type)
        field_types = find_struct_of(generator, type).field_types
        place = choose(generator, eachindex(field_types))
        return "$name.x$place = $(make_value(generator, variables, field_types[place], 2))"
    end
    kind = choose(generator, 1:6)
    kind <= 3 && return "push!($name, $(make_value(generator, variables, get_element(type), 2)))"
    kind == 4 && return "if length($name) > 0\npop!($name)\nend"
    return "$name[$(make_index(generator, variables, name, 1))] = $(make_value(generator, variables, get_element(type), 2))"
end

"An index that most often is in the array or in the text."
function make_index(generator, variables, array, depth)
    has_chance(generator, 0.1) && return make_value(generator, variables, "Int", depth)
    has_chance(generator, 0.3) && return "length($array)"
    return "rem(($(make_value(generator, variables, "Int", depth))) & 65535, length($array)) + 1"
end

"""
A call that gives the arguments without a default value and some of the others, each keyword without a default value and some of the others,
in a random order. The keywords come after a `;` or after a `,`.
"""
function make_call(generator, variables, callee, depth)
    generator.call_count -= 1
    count = length(callee.argument_types) - choose(generator, 0:callee.default_count)
    values = [make_value(generator, variables, argument, depth - 1) for argument in callee.argument_types[1:count]]
    keywords = shuffle(generator.random, [keyword for keyword in callee.keywords if !keyword.has_default || has_chance(generator, 0.5)])
    isempty(keywords) && return write_call(callee.name, values)
    given = join(("$(keyword.name) = $(make_value(generator, variables, keyword.type, depth - 1))" for keyword in keywords), ", ")
    separator = has_chance(generator, 0.7) ? "; " : isempty(values) ? "" : ", "
    return "$(callee.name)($(join(values, ", "))$separator$given)"
end

function make_literal(generator, type)
    type == "Bool" && return string(choose(generator, (true, false)))
    type == "String" && return repr(choose(generator, ("", "a", "ab", "b", "héllo \$ \"", "line\n\t\\")))
    type == "Float64" && return choose(generator, ("0.0", "-0.0", "1.5", "-2.25", "0.1", "1.0e10", "3.0e-5", "1.7976931348623157e308", "5.0e-324", "1e3", ".5"))
    type == "Float32" && return choose(generator, ("0.0f0", "-0.0f0", "1.5f0", "-2.25f0", "0.1f0", "1.0f10", "3.0f-5", "3.4028235f38", "1.0f-45"))
    type == "Char" && return repr(choose(generator, ('a', 'b', 'z', '\n', '\t', '\\', '\'', '"', '$', 'é', '€', '😀')))
    type == "Symbol" && return repr(choose(generator, (:a, :b, :ab, :size, :push!, :x1, :other)))
    return string(choose(generator, (0, 1, 2, 3, 5, 100, -1, -7, 255, typemax(Int), typemin(Int) + 1, rand(generator.random, Int))))
end

"The smallest values of a type, for the end of the depth."
function make_smallest_value(generator, variables, type)
    type in ("Int", "Bool", "String", "Float64", "Float32", "Char", "Symbol") && return make_literal(generator, type)
    type in NUMBER_TYPES && return "$type($(choose(generator, type == "Int8" ? (0, 1, 2, 7, 100, 127) : (0, 1, 2, 7, 127, 200))))"
    is_array(type) && return "$(get_element(type))[]"
    type in ADDRESS_TYPES && return type == "Ptr{Nothing}" ? "C_NULL" : "$type(C_NULL)"
    return "$type($(join((make_smallest_value(generator, variables, field) for field in find_struct_of(generator, type).field_types), ", ")))"
end

"A value of a type, as a text in the language."
function make_value(generator, variables, type, depth)
    choices = Function[]
    part(part_type) = make_value(generator, variables, part_type, depth - 1)
    names = sort!([name for (name, other) in variables if other == type])
    isempty(names) || append!(choices, fill(() -> choose(generator, names), 3))
    constants = sort!([name for (name, other) in generator.constants if other == type])
    isempty(constants) || push!(choices, () -> choose(generator, constants))
    fields = sort!(["$name.x$place" for (name, other) in variables for owner in (find_struct_of(generator, other),) if owner !== nothing
                    for (place, field_type) in enumerate(owner.field_types) if field_type == type])
    isempty(fields) || append!(choices, fill(() -> choose(generator, fields), 2))
    arrays = sort!([name for (name, other) in variables if other == "Vector{$type}"])
    isempty(arrays) || depth == 0 || append!(choices, fill(() -> (array = choose(generator, arrays); "$array[$(make_index(generator, variables, array, depth - 1))]"), 2))
    (depth == 0 || isempty(choices) && has_chance(generator, 0.1)) && return isempty(choices) ? make_smallest_value(generator, variables, type) : choose(generator, choices)()
    functions = filter(other -> other.result_type == type, generator.functions)
    generator.call_count > 0 && !isempty(functions) && append!(choices, fill(() -> make_call(generator, variables, choose(generator, functions), depth), 3))
    if type in NUMBER_TYPES
        append!(choices, fill(() -> "($(part(type)) $(choose(generator, ("+", "-", "*", "&", "|"))) $(part(type)))", 3))
        push!(choices, () -> "xor($(part(type)), $(part(type)))", () -> "($(part(type)) $(choose(generator, ("<<", ">>>"))) $(choose(generator, (0, 1, 3, 8, 40, -2, part("Int")))))",
              () -> "$(choose(generator, ("div", "rem")))($(part(type)), $(type == "Int" ? choose(generator, (2, 3, 10, -1)) : "$type($(choose(generator, (2, 3, 10))))"))",
              () -> make_conversion(generator, type, part), () -> "-($(part(type)))",
              () -> "($(part(type)) ^ $(choose(generator, (0, 1, 2, 3, "($(part("Int")) & 7)"))))")
        has_chance(generator, 0.05) && push!(choices, () -> "$(choose(generator, ("div", "rem")))($(part(type)), $(part(type)))")
    elseif type in FLOAT_TYPES
        append!(choices, fill(() -> "($(part(type)) $(choose(generator, ("+", "-", "*", "/"))) $(part(type)))", 3))
        # An exponent from -63 to 63, because Julia computes a power with another exponent with `log` and `exp`.
        push!(choices, () -> make_literal(generator, type), () -> choose(generator, type == "Float64" ? ("Inf", "NaN") : ("Inf32", "NaN32")),
              () -> make_conversion(generator, type, part), () -> "-($(part(type)))", () -> "round($(part(type)))",
              () -> "sqrt($(has_chance(generator, 0.9) ? (value = part(type); "$value * $value") : part(type)))",
              () -> "($(part(type)) ^ $(choose(generator, (0, 1, 2, 3, -1, -2, 5, -3, "rem($(part("Int")), 64)"))))",
              () -> "reinterpret($type, $(part(type == "Float64" ? "UInt64" : "UInt32")))")
        type == "Float64" && push!(choices, () -> (whole = choose(generator, NUMBER_TYPES); "($(part(whole)) / $(part(whole)))"))
    elseif type == "Char"
        # The first character of a text can have bytes that are no UTF-8. A code point from 0 to 1,114,111 is a character.
        push!(choices, () -> make_literal(generator, type), () -> "Char($(part("UInt8")))", () -> "combine_texts([$(part("String")), \"z\"])[1]",
              () -> "Char($(part("Int")) & 1048575)")
    elseif type == "Symbol"
        push!(choices, () -> make_literal(generator, type), () -> "Symbol($(part("String")))")
    elseif type in ADDRESS_TYPES
        # Each address is `C_NULL` with a number added, so its number is the same in each run.
        push!(choices, () -> "($(part(type)) $(choose(generator, ("+", "-"))) $(part(choose(generator, NUMBER_TYPES))))", () -> "$type($(part(choose(generator, ADDRESS_TYPES))))")
    end
    if type == "Int"
        array = choose(generator, filter(is_array, generator.types))
        push!(choices, () -> make_literal(generator, type), () -> "length($(part(array)))", () -> "ncodeunits($(part("String")))",
              () -> "Int($(part("Char")))", () -> "Int($(part(choose(generator, ADDRESS_TYPES))))")
    elseif type == "Bool"
        for _ in 1:3
            push!(choices, () -> "($(part("Bool")) $(choose(generator, ("&&", "||", "&", "|", "==", "!="))) $(part("Bool")))", () -> "!$(part("Bool"))",
                  () -> (number = choose(generator, [NUMBER_TYPES; FLOAT_TYPES; "Char"]); "($(part(number)) $(choose(generator, ("<", "<=", ">", ">=", "==", "!="))) $(part(number)))"))
        end
        add_comparisons!(choices, generator, part)
        push!(choices, () -> "($(part("String")) $(choose(generator, ("==", "!="))) $(part("String")))", () -> "is_before($(part("String")), $(part("String")))",
              () -> "($(part("Symbol")) $(choose(generator, ("==", "!=", "===", "!=="))) $(part("Symbol")))",
              () -> "($(part(choose(generator, ADDRESS_TYPES))) $(choose(generator, ("==", "!="))) $(part(choose(generator, ADDRESS_TYPES))))",
              () -> (address = choose(generator, ADDRESS_TYPES); "($(part(address)) $(choose(generator, ("===", "!=="))) $(part(address)))"))
    elseif type == "String"
        push!(choices, () -> make_literal(generator, type), () -> "make_number_text($(part("Int")))", () -> "combine_texts([$(part("String")), $(part("String"))])",
              () -> "String(copy($(part("Vector{UInt8}"))))")
    elseif is_array(type)
        element = get_element(type)
        append!(choices, fill(() -> "[$(join((part(element) for _ in 1:choose(generator, 1:3)), ", "))]", 3))
        push!(choices, () -> "$element[]", () -> "copy($(part(type)))")
    elseif !(type in NUMBER_TYPES || type in FLOAT_TYPES || type in ADDRESS_TYPES || type == "Char" || type == "Symbol")
        append!(choices, fill(() -> "$type($(join(map(part, find_struct_of(generator, type).field_types), ", ")))", 2))
    end
    return choose(generator, choices)()
end

"Add comparisons of two arrays, of two structs, of an array or a struct with another value, and the order of two values with `isless`."
function add_comparisons!(choices, generator, part)
    check(type, other) = can_be_same(generator, type, other)
    function add(left, right)
        operators = list_comparisons(check, generator, left, right)
        isempty(operators) || append!(choices, fill(() -> write_call(choose(generator, operators), [part(left), part(right)]), 2))
    end
    array = choose(generator, filter(is_array, generator.types))
    add(array, has_chance(generator, 0.8) ? array : choose(generator, generator.types))
    if !isempty(generator.structs)
        type = choose(generator, generator.structs).name
        add(type, has_chance(generator, 0.8) ? type : choose(generator, generator.types))
        add("Vector{$type}", "Vector{$type}")
    end
    push!(choices, () -> (type = choose(generator, [NUMBER_TYPES; FLOAT_TYPES; "Char"; "Bool"]); "isless($(part(type)), $(part(type)))"))
end

"""
Whether two values without an own `==` are the same in each system. The bits of a `NaN` are not the same in each compiler (decision 9), so two structs with a
float in them are not compared. Two arrays compare their elements, which can have an own `==`. The language refuses `==` of two types of numbers.
"""
function can_be_same(generator, type, other)
    if is_array(type) && is_array(other)
        return type == other && can_compare((one, two) -> can_be_same(generator, one, two), generator, "==", get_element(type), get_element(other))
    end
    if find_struct_of(generator, type) === nothing && find_struct_of(generator, other) === nothing
        is_number(name) = name in NUMBER_TYPES || name in FLOAT_TYPES || name == "Bool"
        return type == other || !(is_number(type) && is_number(other))
    end
    return type != other || !holds_float(generator, type)
end

"Whether the bits of a value of a type have a float. An array and a mutable struct have an identity of their own."
function holds_float(generator, type)
    owner = find_struct_of(generator, type)
    owner === nothing && return type in FLOAT_TYPES
    return !owner.is_mutable && any(field -> holds_float(generator, field), owner.field_types)
end

"A change of a number into another type. Most often, the number fits."
function make_conversion(generator, type, part)
    from = choose(generator, [NUMBER_TYPES; FLOAT_TYPES; "Bool"])
    (type in FLOAT_TYPES || from == "Bool") && return "$type($(part(from)))"
    from in FLOAT_TYPES && return has_chance(generator, 0.8) ? "round($type, $(part(from)))" : "$type($(part(from)))"
    (from == "Bool" || has_chance(generator, 0.05)) && return "$type($(part(from)))"
    from == "UInt8" && return has_chance(generator, 0.5) ? "$type($(part(from)))" : "$type(codeunit(combine_texts([$(part("String")), \"z\"]), 1))"
    return "$type($(part(from)) & $(from == "Int" ? 127 : "$from(127)"))"
end
