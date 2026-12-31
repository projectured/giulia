# Random types with own methods of `show` and `print`, and random values of them: `show`, `print`, `repr` and `string` give the texts of stock Julia, for an exact
# type and for `Any`, also with the key `:compact`. For types without own methods, the print of an answer to an agent, which is code in C, gives the text of `repr` with `:limit`.
#
# The programs also ask about pairs of random types, in the text and as values that only the run knows: `<:`, the names, the four tests, the types above, the types without their
# braces, `subtypes` and `list_argument_types`.

load_helpers("LanguageRun")

mutable struct PrintGenerator
    const random::MersenneTwister
    const structs::Vector{Tuple{String,Vector{Pair{String,String}}}}         # each struct so far with its fields and their types
    const shapes::Vector{String}                                             # the structs below the abstract type `Shape`
    const has_methods::Bool                                                  # some structs have own methods of `show` and `print`
    const has_circles::Bool                                                  # an own method then gives its `io` to each print, so that the print of a circle ends
    const lines::Vector{String}
end

choose(generator::PrintGenerator, values) = rand(generator.random, values)
has_chance(generator::PrintGenerator, part) = rand(generator.random) < part

const PRINTED_NUMBER_TYPES = ["Int", "Int8", "Int16", "Int32", "UInt8", "UInt16", "UInt32", "UInt64", "Float64", "Float32", "Bool"]
const PRINTED_FLOATS = ["0.0", "-0.0", "1.0", "0.1", "1.0e10", "1.5e-7", "123456.0", "1.0e6", "NaN", "Inf", "-Inf", "100000.0", "2.5", "0.123456789", "1234567.891", "9.9999995"]
const PRINTED_CHARACTERS = ["a", "Z", "0", " ", "\\n", "\\t", "\\\"", "\\\\", "\\\$", "'", "é", "α", "😀", "₁", "\\x01", "\\x1b", "\\x7f", "\\u200b", "\\u0301", "\\x07", "=", "+", "!", ":", "#"]
const PRINTED_SYMBOLS = ["name", "x1", "a!", "", "+", "+₁", "==", "::", ":", "two words", "end", "true", "1a", "é", "α₁", "!", "'", ".+", "...", "&&", "∈", "=", "=>", "∘", "√", "@at", "a.b", "->", "\\\$", "in"]

"A random type of a value, as a program writes it."
function draw_type(generator::PrintGenerator, depth::Int)
    kind = choose(generator, 1:(depth > 0 ? 14 : 8))
    kind <= 3 && return choose(generator, PRINTED_NUMBER_TYPES)
    kind == 4 && return choose(generator, ["String", "Symbol", "Char", "Nothing"])
    kind == 5 && return choose(generator, ["Any", "DataType", "UnionAll", "Type", "Shape", "Union{Nothing,Int}"])
    kind <= 8 && return isempty(generator.structs) ? "Bool" : first(choose(generator, generator.structs))
    kind <= 11 && return "Vector{$(draw_type(generator, depth - 1))}"
    types = [draw_type(generator, depth - 1) for _ in 1:choose(generator, 1:3)]
    kind <= 13 && return "Tuple{$(join(types, ','))}"
    element = draw_type(generator, depth - 1)
    return startswith(element, "Union{") ? element : "Union{Nothing,$element}"
end

draw_text(generator::PrintGenerator) = string('"', (choose(generator, PRINTED_CHARACTERS) for _ in 1:choose(generator, 0:4))..., '"')

"The parts between the braces of a type."
function split_types(type::AbstractString)
    parts, depth, start = String[], 0, findfirst('{', type) + 1
    for place in start:lastindex(type)
        type[place] == '{' && (depth += 1)
        if depth == 0 && type[place] in (',', '}')
            push!(parts, type[start:prevind(type, place)])
            start = nextind(type, place)
        end
        type[place] == '}' && (depth -= 1)
    end
    return parts
end

"The text of a random value of a type."
function draw_value(generator::PrintGenerator, type::AbstractString, depth::Int)
    if startswith(type, "Vector{")
        element = only(split_types(type))
        count = has_chance(generator, 0.08) ? choose(generator, 19:23) : choose(generator, 0:3)
        depth <= 0 && (count = 0)
        has_chance(generator, 0.1) && element in ("String", "Symbol", "Any", "Shape") && return "Vector{$element}(undef, $count)"
        return string(element, "[", join((draw_value(generator, element, depth - 1) for _ in 1:count), ", "), "]")
    elseif startswith(type, "Tuple{")
        values = [draw_value(generator, part, depth - 1) for part in split_types(type)]
        return string("(", join(values, ", "), length(values) == 1 ? ",)" : ")")
    elseif startswith(type, "Union{")
        return has_chance(generator, 0.3) ? "nothing" : draw_value(generator, last(split_types(type)), depth)
    elseif type == "Any"
        depth <= 0 && return draw_value(generator, choose(generator, PRINTED_NUMBER_TYPES), 0)
        has_chance(generator, 0.15) && return string("(a = ", draw_value(generator, draw_type(generator, 0), 0), ", b = ", draw_value(generator, draw_type(generator, 1), depth - 1), ")")
        return draw_value(generator, draw_type(generator, 1), depth - 1)
    elseif type == "Shape"
        (isempty(generator.shapes) || depth <= 0) && return "Corner(1)"
        return draw_value(generator, choose(generator, generator.shapes), depth - 1)
    elseif type == "UnionAll" || (type == "Type" && has_chance(generator, 0.2))
        return "NamedTuple"
    elseif type in ("DataType", "Type")
        return choose(generator, ["Int", "Shape", "Any", "Vector{Any}", "Tuple{Int,Bool}", "String", "Corner"])
    elseif type == "Float64"
        return choose(generator, PRINTED_FLOATS)
    elseif type == "Float32"
        return "Float32($(choose(generator, PRINTED_FLOATS)))"
    elseif type == "Bool"
        return choose(generator, ["true", "false"])
    elseif type == "Nothing"
        return "nothing"
    elseif type == "String"
        return draw_text(generator)
    elseif type == "Symbol"
        return "Symbol(\"$(choose(generator, PRINTED_SYMBOLS))\")"
    elseif type == "Char"
        return "Char($(choose(generator, [97, 10, 0, 39, 34, 92, 233, 945, 128512, 8203, 127, 128, 48, 36])))"
    elseif type in PRINTED_NUMBER_TYPES
        return startswith(type, "U") ? "$type($(choose(generator, [0, 1, 7, 200])))" : type == "Int" ? string(choose(generator, [0, 1, -1, 12345678])) : "$type($(choose(generator, [0, 1, -7, 100])))"
    end
    fields = last(only(filter(entry -> first(entry) == type, generator.structs)))
    return string(type, "(", join((draw_value(generator, field_type, depth - 1) for (_, field_type) in fields), ", "), ")")
end

"The body of a random own method of `show` or of `print` of a struct."
function draw_print_body(generator::PrintGenerator, fields)
    lines = String[]
    for _ in 1:choose(generator, 1:3)
        field = isempty(fields) ? "7" : "value.$(first(choose(generator, fields)))"
        push!(lines, choose(generator, ["print(io, $(draw_text(generator)))", "print(io, $field)", "show(io, $field)", "print(io, \"<\", $field, ' ', $field, '>')", "println(io, $field)",
                                        "write(io, string($(generator.has_circles ? "\"in\"" : field)))", "print(io, $(generator.has_circles ? "1" : "repr($field)"))"]))
    end
    return join(("        $line\n" for line in lines))
end

"Add a random struct, some with own methods."
function add_struct!(generator::PrintGenerator, number::Int)
    name = "Row$number"
    is_mutable = has_chance(generator, 0.3)
    fields = Pair{String,String}["f$index" => draw_type(generator, 2) for index in 1:choose(generator, 0:4)]
    is_shape = has_chance(generator, 0.4)
    push!(generator.lines, string("    ", is_mutable ? "mutable " : "", "struct ", name, is_shape ? " <: Shape" : "", "\n", ("        $field::$type\n" for (field, type) in fields)..., "    end\n"))
    push!(generator.structs, (name, fields))
    is_shape && push!(generator.shapes, name)
    for printer in ("show", "print")
        generator.has_methods && has_chance(generator, printer == "show" ? 0.35 : 0.1) || continue
        push!(generator.lines, string("    function Base.$printer(io::IO, value::$name)\n", draw_print_body(generator, fields), "    end\n"))
    end
end

"The functions `type_1` and so on, which ask about two random types each, and `list_types`, which asks for the types below `Shape` and for the types with a method of `visit`."
function add_type_questions!(generator::PrintGenerator, count::Int)
    push!(generator.lines, """
        function ask_open(type::DataType, other::DataType)::String
            shown = string(nameof(type), type <: other, other <: type, isabstracttype(type), isconcretetype(type), isstructtype(type), ismutabletype(type), isbitstype(type))
            # The type above an array is no value in the language.
            while type !== Any && nameof(type) !== :Array
                type = supertype(type)
                shown = string(shown, ' ', nameof(type))
            end
            return shown
        end
        function ask_value(value::Any, type::DataType)::String
            # `typeof` of a tuple that only the run knows is not in the language.
            if value isa Tuple || value isa NamedTuple
                return ""
            end
            return ask_open(typeof(value), type)
        end
    """)
    for index in 1:count
        type, other = draw_type(generator, 2), draw_type(generator, 2)
        # A union and `Type` are no values, and in Julia `NamedTuple` is no `DataType`. So only the compiler has them.
        questions = ["$type <: $other", "$other <: $type", "NamedTuple <: $type", "$type <: NamedTuple", "typeof((a = 1,)) <: $type"]
        is_value(name) = !startswith(name, "Union{") && name != "Type"
        if is_value(type)
            append!(questions, ["nameof($type)", "isabstracttype($type)", "isconcretetype($type)", "isstructtype($type)", "ismutabletype($type)", "isbitstype($type)", "(hide($type)::DataType) <: $other",
                                "get_type_without_braces($type)", "get_type_without_braces(hide($type)::DataType)"])
            startswith(type, "Vector{") || push!(questions, "nameof(supertype($type))")
            is_value(other) && append!(questions, ["$other <: (hide($type)::DataType)", "ask_open($type, $other)", "ask_value($(draw_value(generator, type, 2)), $type)"])
        end
        push!(generator.lines, "    function type_$index(text::String)\n        return string($(join(questions, ", \" \", ")))\n    end\n")
    end
    visited = [name for (name, _) in generator.structs if has_chance(generator, 0.5)]
    append!(visited, filter(_ -> has_chance(generator, 0.5), ["Any", "Shape", "Int", "DataType", "Vector{Shape}"]))
    push!(visited, "Corner")
    push!(generator.lines, ("    function visit(depth::Int, value::$type)\n        return depth\n    end\n" for type in shuffle(generator.random, visited))...)
    push!(generator.lines, """
        function list_types(text::String)
            shown = ""
            for type in subtypes(Shape)
                shown = string(shown, type, ' ')
            end
            for type in list_argument_types(visit, 2)
                shown = string(shown, type, ' ')
            end
            return shown
        end
    """)
end

"A program with random types, and with functions that print random values: `run_1` with each function of the language, and `compact_1` with the key `:compact`. Without own methods, `limit_1`
gives `repr` with `:limit`, and `throw_1` throws the value, so that its print in C is the reason of the end of the run."
function make_print_program(random, count::Int; has_methods::Bool)
    generator = PrintGenerator(random, [], String[], has_methods, rand(random) < 0.5, String[])
    push!(generator.lines, """
        abstract type Shape end
        struct Corner <: Shape
            number::Int
        end
        mutable struct Ring
            name::String
            next::Any
            others::Vector{Any}
        end
        function change!(ring::Ring)::Int
            push!(ring.others, ring.name)
            ring.name = string(ring.name, "+")
            ring.next = length(ring.others)
            return length(ring.others)
        end
        function hide(value::Any)::Any
            return value
        end
        function show_each(value::Any, other::Any)::String
            io = IOBuffer()
            show(io, value)
            println(io)
            print(io, value)
            println(io, "|", other, ' ', value)
            return string(String(Base.take!(io)), repr(value), "|", value)
        end
    """)
    has_methods && has_chance(generator, 0.2) && push!(generator.lines, "    function Base.show(io::IO, value::Shape)\n        print(io, \"a shape\")\n    end\n")
    foreach(number -> add_struct!(generator, number), 1:choose(generator, 2:6))
    add_type_questions!(generator, count ÷ 4)
    for index in 1:count
        type = draw_type(generator, 2)
        value = draw_value(generator, type, 3)
        lines = ["value = $value"]
        if generator.has_circles && has_chance(generator, 0.4)
            lines = ["ring = Ring(\"r\", $value, Any[])", "ring.next = $(choose(generator, ["ring", "Any[ring, 1]", "(ring, true)", "Ring(\"s\", ring, Any[ring])"]))", "push!(ring.others, ring.next)",
                     "push!(ring.others, $value)", "value = ring"]
        end
        # The values of a text and of a print, some of which change the others.
        orders = [join(rand(random, ["holder", "hide(holder)", "holder.others", "(holder, value)", "change!(holder)", "\"\$(holder)\"", "string(holder, change!(holder))", "' '", "value"], rand(random, 2:5)), ", ") for _ in 1:2]
        make_function(name, last_lines) = string("    function $(name)_$index(text::String)\n", ("        $line\n" for line in lines)..., last_lines, "    end\n")
        push!(generator.lines, make_function("run", string("        io = IOBuffer()\n        holder = Ring(\"h\", value, Any[])\n        print(io, $(orders[1]))\n        println(io, string($(orders[2])))\n        show(io, value)\n        println(io)\n        print(io, value)\n        println(io, \"|\", value, true, value)\n",
            "        return string(String(Base.take!(io)), repr(value), \"|\", value, \"\\n\", show_each(hide(value), 1.5f0),\n",
            "                      ismutable(value), isbits(value), ismutable(hide(value)), isbits(hide(value)))\n")))
        push!(generator.lines, make_function("compact", "        io = IOBuffer()\n        print(IOContext(io, :compact => true), value, ' ', hide(value))\n        return string(String(Base.take!(io)), repr(value; context = IOContext(io, :compact => true)))\n"))
        has_methods || push!(generator.lines, make_function("limit", "        return repr(value; context = IOContext(IOBuffer(), :limit => true))\n"),
                             make_function("throw", "        throw(hide(value))\n"))
    end
    return join(generator.lines)
end

"The calls of a program without own methods whose value has another print in C than in the language."
function find_other_prints(text::String, value_count::Int)
    results = run_calls(compile_program(text), ["$(name)_$index" => "" for name in ("limit", "throw") for index in 1:value_count])
    return [("throw_$index", (Giulia.passed, results[index].text), results[value_count + index]) for index in 1:value_count
            if results[index].outcome != Giulia.passed || results[index].text != results[value_count + index].text]
end

"Print random values of some random programs in the language and in stock Julia. Each second program has no own methods, and then the print in C gives the same."
function compare_prints(random, program_count::Int, value_count::Int)
    different, values, in_both = 0, 0, 0
    for number in 1:program_count
        has_methods = isodd(number)
        text = make_print_program(random, value_count; has_methods)
        calls = ["$(name)_$index" => "" for name in ("run", "compact") for index in 1:value_count]
        append!(calls, ["type_$index" => "" for index in 1:value_count ÷ 4], ["list_types" => ""])
        differences = find_differences(text, calls; is_interpreted = true)
        has_methods || append!(differences, find_other_prints(text, value_count))
        values += value_count
        in_both += has_methods ? 0 : value_count
        different += length(differences)
        isempty(differences) && continue
        for (call, expected, result) in first(differences, 3)
            println(call isa Pair ? first(call) : call, "\n", expected[2], "\n---- the language gives ", result.outcome, " ", result.exception, "\n", result.text)
        end
        println("the program is:\n", text)
    end
    return (; different, values, in_both)
end
