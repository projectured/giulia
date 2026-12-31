# Random programs with own methods of `getproperty`, `setproperty!`, `hasproperty` and `propertynames`, compared with stock Julia, and random edits of these methods, compared with a new program.
#
# A program has 3 to 6 structs below one abstract type. Each field holds a value, a cell or another struct, and only structs before it, so each run ends. The own methods have the forms of the editor: the value in a cell,
# an exception for one name, another name in the place of a name, a name that goes on to the value inside, a new value from the name, and an error for a name. An own `setproperty!` can take only values of one type, also beside one for all values. The program
# reads and writes each name on a known struct, on a value of an open type, and with a name that is a value, and it writes values whose type is known and values whose type only the run knows.

load_helpers("LanguageRun", "LanguageText")

using Random: shuffle

const PROPERTY_TEXT_MODULE = define_in_julia(TEXT_FUNCTIONS)

const PROPERTY_START = """
    abstract type Item end
    mutable struct Cell
        value::Any
    end
    function Base.getindex(cell::Cell)
        return cell.value
    end
    function Base.setindex!(cell::Cell, value)
        cell.value = value
        return cell
    end
    function tell(value)::String
        if value isa Int
            return string("Int ", value)
        elseif value isa String
            return string("String ", value)
        elseif value isa Bool
            return string("Bool ", value)
        elseif value isa Cell
            return string("Cell ", tell(value.value))
        elseif value isa Item
            return "Item"
        end
        return "another value"
    end
    function describe(exception)::String
        if exception isa FieldError
            return string("FieldError ", exception.field)
        elseif exception isa ErrorException
            return exception.msg
        elseif exception isa MethodError
            return "MethodError"
        end
        return "another exception"
    end
    function list_names(names)::String
        shown = "names"
        for name in names
            shown = string(shown, " ", name)
        end
        return shown
    end
    function read_named(value, name::Symbol)::String
        try
            return tell(getproperty(value, name))
        catch exception
            return describe(exception)
        end
    end
    function write_named(value, name::Symbol, new_value)::String
        try
            setproperty!(value, name, new_value)
        catch exception
            return describe(exception)
        end
        return "written"
    end
    function has_named(value, name::Symbol)::Bool
        return hasproperty(value, name)
    end
    """

const PROPERTY_NAMES = ["a", "b", "c", "size"]

"A struct of a random program. `inner` is the type of the field `inner`, or `nothing` without this field, and `holder` is the place of the struct in it."
struct PropertyStruct
    name::String
    is_mutable::Bool
    fields::Vector{Pair{String,String}}
    inner::Union{Nothing,String}
    holder::Int
end

"The own methods of a struct: the text of each one, the names that a use of the struct can read, and the names that a use can write with a number."
struct PropertyMethods
    texts::Vector{String}
    reads::Vector{String}
    writes::Vector{String}
end

list_cells(type) = [name for (name, field_type) in type.fields if field_type == "Cell"]

make_test(names) = join(("name === :$name" for name in names), " || ")

"Whether a use can write a text to a name of a struct. The field of the name can have the type `Int`, which takes no text."
takes_text(type, name) = !any(==(name => "Int"), type.fields)

function make_property_struct(random, index)
    fields = [name => rand(random, ("Int", "String", "Any", "Cell", "Cell")) for name in shuffle(random, PROPERTY_NAMES)[1:rand(random, 1:3)]]
    index == 1 && return PropertyStruct("S1", rand(random, Bool), fields, nothing, 0)
    holder = rand(random, 1:index-1)
    return PropertyStruct("S$index", rand(random, Bool), fields, rand(random, (nothing, "S$holder", "Any", "Item")), holder)
end

"The text of the read of a field in an own method: the value in a cell when `opens` says so."
write_read(cells) = isempty(cells) ? "" : "    if $(make_test(cells))\n        return getfield(x, name)[]\n    end\n"

"""
The own methods of a struct with a random form for each function. `known` has the methods of the structs before it. A struct can have no own method.
"""
function make_property_methods(random, type::PropertyStruct, known::Dict{String,PropertyMethods})
    texts = String[]
    names = [first.(type.fields); type.inner === nothing ? String[] : ["inner"]]
    reads, cells = copy(names), rand(random, Bool) ? list_cells(type) : String[]
    form = rand(random, ("plain", "cells", "cells", "exception", "error", "renamed", "made", "property", "function", type.inner === nothing ? "cells" : "handed", type.inner === nothing ? "exception" : "handed"))
    special = rand(random, PROPERTY_NAMES)
    field = rand(random, first.(type.fields))
    head = "function Base.getproperty(x::$(type.name), name::Symbol)::Any\n"
    if form == "cells"
        push!(texts, "$head$(write_read(cells))    return getfield(x, name)\nend\n")
    elseif form == "exception"
        push!(texts, "$head    if name === :$special\n        return $(rand(random, ("5", "\"special\"", "string(name)", "tell(getfield(x, :$field))")))\n    end\n$(write_read(cells))    return getfield(x, name)\nend\n")
        union!(reads, [special])
    elseif form == "error"
        push!(texts, "$head    if name === :$special\n        error(string(\"no \", name))\n    end\n$(write_read(cells))    return getfield(x, name)\nend\n")
        setdiff!(reads, [special])
    elseif form == "renamed"
        push!(texts, "$head    if name === :$special\n        name = :$field\n    end\n$(write_read(cells))    return getfield(x, name)\nend\n")
        union!(reads, [special])
    elseif form == "made"
        push!(texts, "$head    return string(name, tell(getfield(x, :$field)))\nend\n")
        reads = copy(PROPERTY_NAMES)
    elseif form == "property"
        # The method uses another property of its own struct.
        field == special && (field = "")
        value = field == "" ? "7" : "x.$field"
        push!(texts, "$head    if name === :$special\n        return $value\n    end\n$(write_read(cells))    return getfield(x, name)\nend\n")
        union!(reads, [special])
    elseif form == "function"
        push!(texts, "function find_part_$(type.name)(x::$(type.name), name::Symbol)::Any\n$(write_read(cells))    return getfield(x, name)\nend\n",
              "$head    return find_part_$(type.name)(x, name)\nend\n")
    elseif form == "handed"
        value = rand(random, ("getproperty(getfield(x, :inner), name)", "read_part(getfield(x, :inner), name)"))
        push!(texts, "$head    if hasfield($(type.name), name)\n        return getfield(x, name)\n    end\n    return $value\nend\n")
        union!(reads, known["S$(type.holder)"].reads)
    end
    writes = type.is_mutable ? [name for (name, field_type) in type.fields if field_type in ("Int", "Any")] : String[]
    kind = rand(random, ("plain", "cells", "typed", "typed", "special"))
    cells, head = list_cells(type), "function Base.setproperty!(x::$(type.name), name::Symbol, value)\n"
    if kind == "cells" && !isempty(cells)
        rest = type.is_mutable ? "setfield!(x, name, value)\n    return value" : "error(string(\"no change of \", name))"
        push!(texts, "$head    if $(make_test(cells))\n        getfield(x, name)[] = value\n        return value\n    end\n    $rest\nend\n")
        union!(writes, cells)
    elseif kind == "typed" && type.is_mutable
        # Another method, or the language, writes a value that this method does not take.
        value_type, stored = rand(random, ("Int" => "value + 1", "String" => "string(value, \"!\")"))
        push!(texts, "$(replace(head, "value)" => "value::$value_type)"))    setfield!(x, name, $stored)\n    return value\nend\n")
        rand(random, Bool) && push!(texts, "$head    setfield!(x, name, value)\n    return value\nend\n")
    elseif kind == "special" && !isempty(cells)
        push!(texts, "$head    getfield(x, :$(first(cells)))[] = string(name)\n    return nothing\nend\n")
        writes = copy(PROPERTY_NAMES)
    end
    list = rand(random, ("plain", "plain", "tuple", "array", "handed", "question"))
    if list == "tuple"
        push!(texts, "function Base.propertynames(x::$(type.name))\n    return (:$special, :extra)\nend\n")
    elseif list == "array"
        push!(texts, "function Base.propertynames(x::$(type.name), private::Bool = false)\n    if private\n        return [:$special, :b]\n    end\n    return Symbol[]\nend\n")
    elseif list == "handed" && type.inner !== nothing
        push!(texts, "function Base.propertynames(x::$(type.name), private::Bool = false)\n    names = [:$special]\n    for name in propertynames(getfield(x, :inner), private)\n        push!(names, name)\n    end\n    return names\nend\n")
    elseif list == "question"
        push!(texts, "function Base.hasproperty(x::$(type.name), name::Symbol)\n    return name === :$special\nend\n")
    end
    return PropertyMethods(texts, reads, writes)
end

"The definition of a struct, and the function that makes a value of it."
function write_property_struct(type::PropertyStruct)
    lines = ["    $name::$field_type\n" for (name, field_type) in type.fields]
    type.inner === nothing || push!(lines, "    inner::$(type.inner)\n")
    values = [Dict("Int" => "3", "String" => "\"text $name\"", "Any" => "\"open $name\"", "Cell" => "Cell(\"cell $name\")")[field_type] for (name, field_type) in type.fields]
    type.inner === nothing || push!(values, "make_S$(type.holder)()")
    return ["$(type.is_mutable ? "mutable " : "")struct $(type.name) <: Item\n$(join(lines))end\n", "function make_$(type.name)()\n    return $(type.name)($(join(values, ", ")))\nend\n"]
end

"The functions that use the properties of a struct that the compiler knows, and the list with a number for each name that the run can write."
function write_property_uses(type::PropertyStruct, methods::PropertyMethods)
    reads = ["shown = string(shown, \" $name \", tell(x.$name), tell(getproperty(x, :$name)))" for name in methods.reads]
    writes = ["x.$name = 40\n    setproperty!(x, :$name, 41)" for name in methods.writes]
    text_writes = [name for name in methods.writes if takes_text(type, name)]
    write_all(value) = join(("x.$name = $value\n    " for name in text_writes))
    questions = ["shown = string(shown, hasproperty(x, :$name))" for name in [PROPERTY_NAMES; "extra"; "inner"]]
    lists = "shown = string(shown, list_names(propertynames(x)), list_names(propertynames(x, true)))"
    return ["function read_$(type.name)(x::$(type.name))::String\n    shown = \"$(type.name)\"\n    $(join([reads; questions; lists], "\n    "))\n    return shown\nend\n",
            "function write_$(type.name)(x::$(type.name))::String\n    $(join([writes; "return read_$(type.name)(x)"], "\n    "))\nend\n",
            "function write_text_$(type.name)(x::$(type.name))::String\n    $(write_all("\"text\""))return read_$(type.name)(x)\nend\n",
            "function write_value_$(type.name)(x::$(type.name), value)::String\n    $(write_all("value"))return read_$(type.name)(x)\nend\n"]
end

"The functions of a program that use a value of an open type, and those that a test calls."
function write_open_uses(types, methods)
    texts = ["function read_part(value, name::Symbol)::Any\n    return getproperty(value, name)\nend\n",
             "function make_item(kind::Int)::Any\n$(join("    if kind == $index\n        return make_$(type.name)()\n    end\n" for (index, type) in enumerate(types)))    return 0\nend\n"]
    for name in PROPERTY_NAMES
        push!(texts, "function open_$name(value)::String\n    try\n        return tell(value.$name)\n    catch exception\n        return describe(exception)\n    end\nend\n",
              "function item_$name(item::Item)::String\n    try\n        return tell(getproperty(item, :$name))\n    catch exception\n        return describe(exception)\n    end\nend\n")
        # The edit refuses a write that no struct can take.
        any(method -> name in method.writes, methods) && push!(texts, "function change_$name(value)::String\n    value.$name = 60\n    return open_$name(value)\nend\n",
                                                               "function put_$name(value, new_value)::String\n    value.$name = new_value\n    return open_$name(value)\nend\n")
    end
    known = join("    shown = string(shown, read_$(type.name)(make_$(type.name)()), write_$(type.name)(make_$(type.name)()), write_text_$(type.name)(make_$(type.name)()))\n" *
                 "    shown = string(shown, write_value_$(type.name)(make_$(type.name)(), 42), write_value_$(type.name)(make_$(type.name)(), \"new\"))\n" for type in types)
    push!(texts, "function run_known(text::String)\n    shown = text\n$known    return shown\nend\n")
    names = join((":$name" for name in PROPERTY_NAMES), ", ")
    opens = join("        shown = string(shown, \" $name \", open_$name(value), item_$name(value::Item), hasproperty(value, :$name))\n" for name in PROPERTY_NAMES)
    push!(texts, """
        function run_open(text::String)
            shown = text
            for kind in 1:$(length(types))
                value = make_item(kind)
        $opens        for name in [$names, :inner, :extra]
                    shown = string(shown, " ", name, read_named(value, name), has_named(value, name))
                end
                shown = string(shown, list_names(propertynames(value)), list_names(propertynames(value, true)))
            end
            return shown
        end
        """)
    writes = join("    shown = string(shown, change_$name(make_item($index)), write_named(make_item($index), :$name, 70), put_$name(make_item($index), 80)$(takes_text(types[index], name) ? ", put_$name(make_item($index), \"new\")" : ""))\n"
                  for (index, method) in enumerate(methods) for name in method.writes)
    push!(texts, "function run_writes(text::String)\n    shown = text\n$writes    return shown\nend\n")
    return texts
end

"A random program: the definitions of its structs, which stay, and then the methods for each struct, which an edit can change."
function make_property_program(random)
    types = [make_property_struct(random, index) for index in 1:rand(random, 3:6)]
    known = Dict{String,PropertyMethods}()
    foreach(type -> known[type.name] = make_property_methods(random, type, known), types)
    return types, known
end

"The definitions of a program, each one with its own text."
function write_property_program(types, known)
    methods = [known[type.name] for type in types]
    return [reduce(vcat, write_property_struct.(types)); reduce(vcat, (method.texts for method in methods)); reduce(vcat, write_property_uses.(types, methods)); write_open_uses(types, methods)]
end

"The differences between random programs with own properties and stock Julia, each one with its program."
function compare_property_programs(random, count)
    found = Any[]
    for _ in 1:count
        text = PROPERTY_START * join(write_property_program(make_property_program(random)...))
        differences = find_differences(text, ["run_known" => "", "run_open" => "", "run_writes" => ""]; known_text = TEXT_FUNCTIONS, known = PROPERTY_TEXT_MODULE, is_interpreted = true)
        isempty(differences) || push!(found, text => differences)
    end
    return found
end

"The answers about the functions of a program that has them, by their kinds and slots. The kinds are those of the questions that a circle of properties can change."
function collect_property_answers(program)
    kinds = (Compiler.ASK_RESULT_TYPE, Compiler.ASK_BODY, Compiler.ASK_PROPERTY_BODY, Compiler.ASK_TAKES_PROPERTY, Compiler.ASK_FUNCTION, Compiler.ASK_CODE)
    slots = [(question.kind, program.names.texts[question.name]) for question in program.questions if question.kind in kinds]
    # The search for the functions that can not run asks for the slots of each open use of a property.
    calls = filter(text -> startswith(text, r"select (getproperty|setproperty!)\("), program.names.texts)
    append!(slots, [(Compiler.ASK_POSSIBLE_SLOTS, chopprefix(text, "select ")) for text in calls])
    return Dict((kind, slot) => get_answer(program, kind, slot) for (kind, slot) in slots)
end

"The text of each definition, by the name of its slot."
function read_property_slots(definitions)
    names = Compiler.make_program().names
    reading = Compiler.read_definitions(join(definitions), names)
    isempty(reading.error_messages) || error(join([reading.error_messages; definitions], "\n"))
    return Dict(names.texts[definition.slot] => Compiler.get_read_definition_text(reading, index) for (index, definition) in enumerate(reading.definitions))
end

"""
The answers that differ after an edit from those of a new program, each one with the text of the new program. `edit!` changes the program in the test and returns its definitions, and it does this `edit_count` times. The text
`start` stays. `types` are those whose own methods it also compares with all methods.
"""
function compare_edited_answers(random, start, definitions, edit!, edit_count; types = String[])
    found = Any[]
    program, slots = ask_about(start * join(definitions)), read_property_slots(definitions)
    for _ in 1:edit_count
        definitions = edit!()
        new_slots = read_property_slots(definitions)
        for slot in union(keys(slots), keys(new_slots))
            text = get(new_slots, slot, "")
            text == get(slots, slot, "") || Compiler.set_definition!(program, Compiler.get_number!(program.names, slot), text)
        end
        slots = new_slots
        Compiler.update_program!(program)
        # The order of the definitions changes no answer.
        text = start * join(shuffle(random, definitions))
        other = ask_about(text)
        expected = collect_property_answers(other)
        free_program!(other)
        different = Any[key for (key, answer) in expected if get_answer(program, key...) != answer]
        append!(different, find_lost_methods(program, types), find_lost_selections(program))
        isempty(different) || push!(found, text => different)
    end
    free_program!(program)
    return found
end

"The differences after random edits of `count` programs with own properties: one struct gets other own methods, and so does each struct that hands names on to it."
function compare_property_edits(random, count, edit_count)
    return reduce(vcat, map(1:count) do _
        types, known = make_property_program(random)
        edit! = function ()
            changed = Set([rand(random, types).name])
            for type in types
                (type.name in changed || type.inner !== nothing && "S$(type.holder)" in changed) || continue
                push!(changed, type.name)
                known[type.name] = make_property_methods(random, type, known)
            end
            return write_property_program(types, known)
        end
        return compare_edited_answers(random, TEXT_FUNCTIONS * PROPERTY_START, write_property_program(types, known), edit!, edit_count)
    end; init = Any[])
end

const OPEN_TYPES = ["A1", "A2", "A3", "S1", "S2", "S3", "S4"]
const PROPERTY_HEADS = ["getproperty(value::#, name::Symbol)", "setproperty!(value::#, name::Symbol, other)", "hasproperty(value::#, name::Symbol)", "propertynames(value::#)"]
# Heads of methods whose first type is more than the name of a type, or whose value has a type of the program. `Known` is a name for a type, so its method can take a tuple or a type as a value.
# `Named` can be a name for `Known`.
const WIDE_PROPERTY_HEADS = ["getproperty(value::S4{Int}, name::Symbol)", "getproperty(value::S3{Known}, name::Symbol)", "getproperty(value::Union{S1,A3}, name::Symbol)", "getproperty(value::T, name::Symbol) where {T<:A2}",
                             "getproperty(value::S3{T}, name::Symbol) where {T}", "getproperty(value::S3{T}, name::Symbol) where {T<:A1}", "getproperty(value::Known, name::Symbol)", "getproperty(value::Named, name::Symbol)", "setproperty!(value::Named, name::Symbol, other)",
                             "setproperty!(value::S1, name::Symbol, other::S2)", "setproperty!(value::S1, name::Symbol, other::Known)", "setproperty!(value::S2, name::Symbol, other::Type{Int})",
                             "setproperty!(value::Known, name::Symbol, other)", "hasproperty(value::Known, name::Symbol)", "hasproperty(value::Union{S1,S2}, name::Symbol)", "propertynames(value::Known)",
                             "propertynames(value::S2, private::Bool = false)"]
const ASKED_TYPES = [OPEN_TYPES; "S3{Int}"; "S4{S1}"; "S4{Int}"; "Any"; "Int"; "Nothing"; "Exception"; "Union{S1,A2}"; "Union{Nothing,S3}"; "Type{S1}"; "Tuple{S1,Int}"; "Vector{S1}"]
const TYPE_NAMES = ["Known", "Named"]
const KNOWN_MEANINGS = ["S1", "A2", "S4{Int}", "Union{S2,A3}", "Type{S1}", "Tuple{S1,Int}"]

"A random definition of a type: its abstract type is one before it or a name for a type, and a struct can have a type parameter with a limit."
function write_open_type(random, name)
    place = findfirst(==(name), OPEN_TYPES)
    base = rand(random) < 0.05 ? " <: $(rand(random, TYPE_NAMES))" : rand(random, ["", (" <: $other" for other in OPEN_TYPES[1:min(place - 1, 3)])...])
    startswith(name, 'A') && return "abstract type $name$base end\n"
    parameter = rand(random, ["", "{T}", "{T<:$(rand(random, OPEN_TYPES[1:3]))}"])
    return "mutable struct $name$parameter$base\n    size::$(parameter == "" ? "Any" : rand(random, ("T", "Any")))\nend\n"
end

"""
The own methods for properties that the list by the name of the type leaves out although they can take a value of the type, or although the checker refuses a type of them. The list must also have the order
of all methods.
"""
function find_lost_methods(program, types)
    found = String[]
    for name in ("getproperty", "setproperty!", "hasproperty", "propertynames"), type in types
        number, type_number = Compiler.get_number!(program.names, name), Compiler.get_number!(program.names, type)
        methods, listed = Compiler.ask_methods(program, number), Compiler.list_property_methods(program, number, type_number)
        needed = filter(method -> Compiler.has_unchecked_type(program, method) || Compiler.can_meet(program, type_number, first(Compiler.find_widest_types(program, method))), methods)
        needed == filter(in(needed), listed) && listed == filter(in(listed), methods) || push!(found, "$name for $type: $(program.names.texts[needed]) are not in $(program.names.texts[listed])")
    end
    return found
end

"The selections of own methods for properties that the search for the callers of a method does not find. It must find each selection that has an answer, because the count of the functions that can not run comes from it."
function find_lost_selections(program)
    found = String[]
    for name in ("getproperty", "setproperty!", "hasproperty", "propertynames")
        listed = Compiler.list_name_questions!(program, Compiler.get_number!(program.names, name))
        for (number, question) in enumerate(program.questions)
            slot = program.names.texts[question.name]
            question.kind == Compiler.ASK_SELECTION && startswith(chopprefix(slot, "select "), "$name(") && Compiler.get_question_state(program, number) == Compiler.STATE_VALID || continue
            number in listed || push!(found, "the search for callers does not find $slot")
        end
    end
    return found
end

"""
The differences after random edits of `count` programs where only the run knows the struct of each use: a type gets another abstract type, another type parameter or another limit, a name for a type comes or goes, and an own
method for properties comes or goes, which can take an abstract type.
"""
function compare_open_property_edits(random, count, edit_count)
    uses = map([OPEN_TYPES; "Any"; "Union{S1,A2}"; "Union{A3,Int}"]) do type
        name = filter(isletter, type) * string(hash(type) % 1000)
        "function read_$name(value::$type)\n    return value.size\nend\nfunction write_$(name)!(value::$type)\n    value.size = 1\nend\n" *
        "function ask_$name(value::$type)\n    return hasproperty(value, :size)\nend\nfunction list_$name(value::$type)\n    return propertynames(value)\nend\n"
    end
    return reduce(vcat, map(1:count) do _
        types = Dict(name => write_open_type(random, name) for name in OPEN_TYPES)
        methods = Dict{String,String}()
        write_program() = [collect(values(types)); collect(values(methods)); uses]
        edit! = function ()
            for _ in 1:rand(random, 1:2)
                name, head = rand(random) < 0.6 ? (rand(random, OPEN_TYPES), rand(random, PROPERTY_HEADS)) : ("", rand(random, WIDE_PROPERTY_HEADS))
                choice = rand(random)
                if choice < 0.1
                    named = rand(random, TYPE_NAMES)
                    haskey(types, named) ? delete!(types, named) : (types[named] = "const $named = $(rand(random, named == "Named" ? [KNOWN_MEANINGS; "Known"] : KNOWN_MEANINGS))\n")
                elseif choice < 0.4 && name != ""
                    types[name] = write_open_type(random, name)
                else
                    # Two heads can have one slot, as `value::S3` and `value::S3{T}` have.
                    text = "function Base.$(replace(head, '#' => name))\n    return $(rand(random, ("1", "true")))\nend\n"
                    slot = only(keys(read_property_slots([text])))
                    haskey(methods, slot) ? delete!(methods, slot) : (methods[slot] = text)
                end
            end
            return write_program()
        end
        return compare_edited_answers(random, "", write_program(), edit!, edit_count; types = ASKED_TYPES)
    end; init = Any[])
end
