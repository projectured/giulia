# The part of the random programs of `RandomLanguageProgram.jl` with constants whose values a run computes: numbers, texts, lists, tuples, structs and closures, many of
# them from constants before them, and a run that reads each one.

# How a program reads a constant of each type as a number. The call of a closure gives a value of an open type.
const CONSTANT_READS = Dict("Int" => name -> name, "String" => name -> "ncodeunits($name)", "Vector{Int}" => name -> "add_items($name)", "Tuple{Int,String}" => name -> "$name[1] + ncodeunits($name[2])",
                            "ConstantRecord" => name -> "$name.count + ncodeunits($name.text) + add_items($name.items)", "Any" => name -> "weigh_constant($name)", "Function" => name -> "weigh_constant($name($name(3)))")

const CONSTANT_FUNCTIONS = """
    struct ConstantRecord
        count::Int
        text::String
        items::Vector{Int}
    end

    function make_counts(count::Int)
        items = Int[]
        for place in 1:count
            push!(items, place * count)
        end
        return items
    end

    function add_items(items::Vector{Int})
        total = 0
        for item in items
            total = 3 * total + item
        end
        return total
    end

    function weigh_constant(value)
        if value isa Int
            return value
        elseif value isa String
            return ncodeunits(value) + 50
        elseif value isa Vector{Int}
            return add_items(value) + 70
        end
        return 90
    end
    """

"The value of a random constant of a type. Its parts are literals and the constants before it, whose names `names` has for each type."
function make_constant_value(random, names, type)
    number() = rand(random, [names["Int"]; string(rand(random, 0:99)); [CONSTANT_READS[type]("$name") for (type, known) in sort!(collect(names); by = first) for name in known if type != "Int"]])
    text() = rand(random, [names["String"]; repr(rand(random, ("", "a", "héllo"))); ["$name.text" for name in names["ConstantRecord"]]; ["$name[2]" for name in names["Tuple{Int,String}"]]])
    items() = rand(random, [names["Vector{Int}"]; "[$(number()), 2]"; "make_counts(1 + ($(number()) & 7))"; ["$name.items" for name in names["ConstantRecord"]]])
    type == "Int" && return rand(random, ("$(number()) + $(number())", "length($(items()))", "$(items())[1]", "ncodeunits($(text()))"))
    type == "String" && return rand(random, ("combine_texts([$(text()), $(text())])", "\"<\$($(number()))>\"", text()))
    type == "Vector{Int}" && return items()
    type == "Tuple{Int,String}" && return "($(number()), $(text()))"
    type == "ConstantRecord" && return "ConstantRecord($(number()), $(text()), $(items()))"
    type == "Any" && return rand(random, (number, text, items))()
    return "value -> value + $(number())"
end

"""
Some constants, and the run `name` that reads each one two times. The constant `KEPT_COUNTS` has a list, so a program can also have the run `run_constant_write`, which writes an item into the list
that is there already. Stock Julia does this write, and the language stops the run.
"""
function make_constant_calls(random, name)
    names = Dict(type => String[] for type in keys(CONSTANT_READS))
    constants = ["const KEPT_COUNTS = make_counts($(rand(random, 1:5)))\n"]
    push!(names["Vector{Int}"], "KEPT_COUNTS")
    types = sort!(collect(keys(names)))
    for index in 1:rand(random, 2:8)
        type = rand(random, types)
        is_written = type == "Any" || type != "Function" && rand(random) < 0.3
        push!(constants, "const D$index$(is_written ? "::$type" : "") = $(make_constant_value(random, names, type))\n")
        push!(names[type], "D$index")
    end
    reads = shuffle(random, repeat([CONSTANT_READS[type](name) for type in types for name in names[type]], 2))
    return CONSTANT_FUNCTIONS * "\n" * join(constants, "\n") * """

        function $name(text::String)
            found = String[]
        $(join(("    push!(found, make_number_text($read))" for read in reads), "\n"))
            return combine_texts([join_texts(found, " "), text])
        end
        """
end

# The start of each function that a constant can call.
const CONSTANT_FUNCTION_HEAD = r"^function (make_counts|add_items|weigh_constant)\("

"Another text for a constant with a whole number, or for the function whose result many constants have, which changes the values of all these constants. Another definition gives `nothing`."
function make_constant_edit(text)
    contains(text, r"^const D\d+(::Int)? = (length|ncodeunits|\w+ \+|add_items)") && return "$text + 1"
    return startswith(text, "function make_counts(") ? replace(text, "place * count" => "place * count + 1") : nothing
end

const CONSTANT_WRITE = """
    function run_constant_write(text::String)
        KEPT_COUNTS[1] = KEPT_COUNTS[1]
        return text
    end
    """

"Constants that need each other in one circle, some of them through a function, and a constant and a function that use one of them."
function make_constant_circle(random)
    count = rand(random, 1:4)
    get_next(place) = "E$(mod1(place + 1, count))"
    parts = map(1:count) do place
        rand(random) < 0.5 && return "const E$place = $(get_next(place)) + $place"
        return "function make_e$place()\n    return $(get_next(place)) + $place\nend\n\nconst E$place = make_e$place()"
    end
    return join([parts; "const E0 = E$(rand(random, 1:count)) + 1"; "function read_circle()\n    return E$(rand(random, 0:count))\nend"], "\n\n")
end
