# The types with type parameters: the rule of the subtypes, the layouts and the values, and the names for a type. Each rule is compared with stock Julia.

load_helpers("LanguageRun", "LanguageText")

using Random: Xoshiro

# ----------------------------------------------------------------------------------------------------------------------- the rule of the subtypes

const TYPE_DEFINITIONS = """
    abstract type Item
    end
    struct Label <: Item
        size::Int
    end
    struct Image <: Item
        name::String
    end
    abstract type Holder{T}
    end
    abstract type NamedHolder{T,S} <: Holder{T}
    end
    struct Box{T} <: Holder{T}
        value::T
    end
    mutable struct Slot{T,S} <: NamedHolder{S,T}
        first::T
        second::S
    end
    struct Shelf{T} <: Holder{Vector{T}}
        values::Vector{T}
    end
    struct ItemBox{T<:Item} <: NamedHolder{T,Int}
        value::T
    end
    struct Tray <: Holder{Label}
        label::Label
    end
    const Cell = Box{Any}
    const Row = Vector{Cell}
    const Bin = Slot{Int}
    """

const PLAIN_TYPES = ["Int", "Int", "String", "String", "Any", "Any", "Nothing", "Nothing", "Item", "Item", "Label", "Label", "Image", "Image", "Tray", "Tray",
                     "UInt8", "Bool", "Signed", "Integer", "Real", "Number", "AbstractString"]
const TYPE_COUNTS = ["Vector" => 1, "Holder" => 1, "NamedHolder" => 2, "Box" => 1, "Slot" => 2, "Shelf" => 1]

"The text of a random type, with at most `depth` types inside each other."
function make_random_type(random, depth)
    choice = rand(random, 1:14)
    (depth <= 1 || choice <= 3) && return rand(random, PLAIN_TYPES)
    choice == 4 && return rand(random, ["Cell", "Row", "Bin"])
    choice == 5 && return string("Union{Nothing,", rand(random, ["Int", "Label", "Box{Int}", "Vector{Int}"]), "}")
    choice == 6 && return string("Tuple{", make_random_type(random, depth - 1), ",", make_random_type(random, depth - 1), "}")
    choice == 7 && return string("ItemBox", rand(random, ["", "{Item}", "{Label}", "{<:Label}", "{Image}"]))
    name, count = rand(random, TYPE_COUNTS)
    parts = [string(rand(random, ["", "", "<:"]), make_random_type(random, depth - 1)) for _ in 1:rand(random, 0:count)]
    return isempty(parts) ? name : string(name, "{", join(parts, ","), "}")
end

"The type of a text in the compiler, with the meaning of each name for a type."
function read_compiler_type(program, text)
    reading = Compiler.read_definitions("function f(value::$text)\nend\n", program.names)
    type = reading.definitions[1].tree.children[1].children[1].children[1].name
    return Compiler.put_type_meaning(program, type, Compiler.ask_type_names(program))
end

"The type of a text in Julia, or `nothing` for a type that Julia refuses, such as `ItemBox{Any}`."
function read_julia_type(program_module, text)
    try
        return Core.eval(program_module, Meta.parse(text))
    catch exception
        exception isa TypeError || rethrow()
        return nothing
    end
end

"The pairs of random types whose subtype rule differs from stock Julia, or whose shared values the compiler does not know."
function compare_random_types(random, count)
    program = ask_about(TYPE_DEFINITIONS)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    differences = String[]
    for _ in 1:count
        text, other_text = make_random_type(random, 3), make_random_type(random, 3)
        rand(random, Bool) && (other_text = replace(text, r"\b(Int|Label|String|UInt8)\b" => rand(random, ["Any", "Real"]), count = 1))
        type, other = read_compiler_type(program, text), read_compiler_type(program, other_text)
        julia_type, julia_other = read_julia_type(program_module, text), read_julia_type(program_module, other_text)
        if julia_type === nothing || julia_other === nothing
            is_right = Compiler.has_type(program, type) == (julia_type !== nothing) && Compiler.has_type(program, other) == (julia_other !== nothing)
            is_right || push!(differences, "one of $text and $other_text is no type in Julia")
            continue
        end
        Compiler.is_subtype(program, type, other) == (julia_type <: julia_other) || push!(differences, "$text <: $other_text is $(julia_type <: julia_other)")
        shared = typeintersect(julia_type, julia_other)
        can_meet = Compiler.can_meet(program, type, other)
        if !can_meet
            # The compiler has no type without a value, such as `Box{Union{}}`, and no type `Type`.
            shared === Union{} || occursin("Union{}", string(shared)) || push!(differences, "$text and $other_text share $shared")
        else
            narrowed = program.names.texts[Compiler.narrow_type(program, type, other)]
            shared <: Core.eval(program_module, Meta.parse(narrowed)) || push!(differences, "$text and $other_text share $shared, and not only $narrowed")
        end
    end
    return differences
end

@testset "the rule of the subtypes" begin
    @test compare_random_types(Xoshiro(1), 4000) == []
end

# ----------------------------------------------------------------------------------------------------------------------- the rule of the selection

const LIMIT_TYPES = ["", "", "", "<:Item", "<:Item", "<:Union{Int,String}", "<:Vector", "<:Holder", "<:Integer", "<:Real"]
const PLAIN_ARGUMENT_TYPES = ["Any", "Int", "String", "Item", "Label", "Vector{Int}", "Vector", "Vector{<:Item}", "Box", "Box{Int}", "Holder", "Holder{Int}",
                              "Union{Nothing,Int}", "Union{Int,String}", "Cell", "UInt8", "Integer", "Real", "Vector{<:Integer}"]
const OPEN_ARGUMENT_TYPES = ["T", "T", "T", "Vector{T}", "Vector{T}", "Vector{<:T}", "Box{T}", "Box{<:T}", "Holder{T}", "Holder{Vector{T}}", "Slot{T}", "Slot{T,T}",
                             "NamedHolder{T,Int}", "Union{Nothing,T}", "Union{Int,T}", "Vector{Union{Nothing,T}}", "Union{Nothing,Vector{T}}", "Vector{Vector{T}}",
                             "Vector{<:Vector{T}}", "Tuple{T,T}", "Tuple{T,Int}", "Vector{Tuple{T,Int}}", "Vector{Box{T}}"]
const TWO_NAME_TYPES = ["Slot{T,S}", "Slot{S,T}", "NamedHolder{T,S}", "Tuple{T,S}", "Vector{Slot{T,S}}", "Union{T,Vector{S}}"]

"The text of the head of a random method, such as `f(::T, ::Vector{S}) where {T<:Item,S}`."
function make_random_method(random, name, count)
    choice = rand(random, 1:6)
    if choice == 1
        parameters = String[]
        types = rand(random, PLAIN_ARGUMENT_TYPES, count)
    elseif choice <= 4
        parameters = ["T" * rand(random, LIMIT_TYPES)]
        types = [rand(random, 1:4) == 1 ? rand(random, PLAIN_ARGUMENT_TYPES) : rand(random, OPEN_ARGUMENT_TYPES) for _ in 1:count]
    else
        parameters = ["T" * rand(random, LIMIT_TYPES), "S" * rand(random, ["", "", "<:T", "<:Item", "<:Vector{T}", "<:Union{Nothing,T}"])]
        types = [(open = rand(random, OPEN_ARGUMENT_TYPES); part = rand(random, 1:4);
                  part == 1 ? rand(random, TWO_NAME_TYPES) : part == 2 ? replace(open, "T}" => "S}", r"^T$" => "S") : open) for _ in 1:count]
    end
    parameters = filter(parameter -> any(type -> occursin(parameter[1:1] * (length(parameter) == 1 ? "" : ""), replace(type, "Tuple" => "", "String" => "", "Slot" => "")), types), parameters)
    any(startswith("S<:T"), parameters) && !any(startswith("T"), parameters) && pushfirst!(parameters, "T")
    any(parameter -> occursin("T}", parameter), parameters) && !any(startswith("T"), parameters) && pushfirst!(parameters, "T")
    head = string(name, "(", join(("::" * type for type in types), ", "), ")")
    return isempty(parameters) ? head : string(head, " where {", join(parameters, ","), "}")
end

"The text of the type of a random value. What stands in its braces can be open."
function make_random_value_type(random, depth)
    choice = rand(random, 1:12)
    (depth <= 1 || choice <= 4) && return rand(random, ["Int", "Int", "Int", "UInt8", "String", "String", "Label", "Label", "Image", "Image", "Nothing", "Tray"])
    choice <= 6 && return string("Vector{", make_random_part(random, depth - 1), "}")
    choice <= 8 && return string("Box{", make_random_part(random, depth - 1), "}")
    choice == 9 && return string("Slot{", make_random_part(random, depth - 1), ",", make_random_part(random, depth - 1), "}")
    choice == 10 && return string("Shelf{", make_random_part(random, depth - 1), "}")
    choice == 11 && return string("Tuple{", make_random_value_type(random, depth - 1), ",", make_random_value_type(random, depth - 1), "}")
    return rand(random, ["ItemBox{Label}", "ItemBox{Item}", "Cell"])
end

"The text of the type of a value that can fit an argument with the type `text`. `names` are types for `T` and `S`."
function make_fitting_type(random, text, names)
    text = replace(text, r"\b[TS]\b" => name -> names[name])
    if startswith(text, "Union{")
        text = String(rand(random, split_parts(text[7:(end - 1)])))
    end
    text = replace(text, "<:" => "")
    startswith(text, "Holder{Vector{") && return rand(random, Bool) ? string("Shelf", text[14:(end - 1)]) : string("Box", text[7:end])
    startswith(text, "Holder{") && return string("Box", text[7:end])
    if startswith(text, "NamedHolder{")
        parts = split_parts(text[13:(end - 1)])
        return string("Slot{", last(parts), ",", first(parts), "}")
    end
    startswith(text, "Slot{") && length(split_parts(text[6:(end - 1)])) == 1 && return string(text[1:(end - 1)], ",Int}")
    fitting_types = Dict("Any" => "String", "Item" => "Image", "Vector" => "Vector{Any}", "Box" => "Box{Int}", "Holder" => "Tray", "Integer" => "UInt8", "Real" => "Int")
    return get(fitting_types, text, text)
end

"The parts of a list in braces."
function split_parts(text)
    parts, depth, first = String[], 0, 1
    for (index, letter) in pairs(text)
        depth += (letter == '{') - (letter == '}')
        if letter == ',' && depth == 0
            push!(parts, text[first:(index - 1)])
            first = index + 1
        end
    end
    return push!(parts, text[first:end])
end

"The types of the arguments in the head of a method."
list_argument_types(head) = map(part -> String(part[3:end]), split_parts(replace(match(r"\((.*)\)", head)[1], ", " => ",")))

make_random_part(random, depth) = rand(random, 1:4) == 1 ? make_random_type(random, depth) : make_random_value_type(random, depth)

"""
The line of the method that stock Julia selects for some types, with the type of each type parameter. The line is 0 when no method fits, and -1 when two fit and none
wins. A type parameter without a type is `nothing`; `Union{}` of Julia, which has no value, counts as none. `name` is a function, or a type that the call names.
"""
function find_julia_method(program_module, name, types)
    called = name isa Type ? name : Core.eval(program_module, name)
    signature = Tuple{Core.Typeof(called),types...}
    match = ccall(:jl_gf_invoke_lookup, Any, (Any, Any, UInt), signature, nothing, Base.get_world_counter())
    if match === nothing
        # A type in braces has the methods of each type with its name.
        family = called isa Type ? Type{<:Base.typename(called).wrapper} : typeof(called)
        found = Base._methods_by_ftype(Tuple{family,Vararg}, -1, Base.get_world_counter())
        return any(match -> signature <: match.method.sig, found) ? -1 : 0, Any[]
    end
    parameters = ccall(:jl_type_intersection_with_env, Any, (Any, Any), signature, match.sig)[2]
    return Int(match.line), Any[type isa Type && type !== Union{} ? type : nothing for type in parameters]
end

"The random calls for which the compiler selects another method than stock Julia, or finds other types for its type parameters."
function compare_random_selections(random, count)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    heads = [[make_random_method(random, "f$index", argument_count) for _ in 1:rand(random, 1:3)] for index in 1:count for argument_count in rand(random, 1:3)]
    program = ask_about(TYPE_DEFINITIONS)
    differences = String[]
    counts = Dict("a method" => 0, "types" => 0, "no method" => 0, "no winner" => 0, "a winner only in Julia" => 0)
    for (index, functions) in enumerate(heads)
        name = Symbol("f", index)
        slots = String[]
        for (line, head) in enumerate(functions)
            Core.eval(program_module, Meta.parse(string('\n'^(line - 1), head, " = ", line)))
        end
        for head in functions
            text = string("function ", replace(head, "::" => (count = Ref(0); _ -> (count[] += 1; "a$(count[])::"))), "\nend\n")
            reading = Compiler.read_definitions(text, program.names)
            isempty(reading.error_messages) || error(string(text, reading.error_messages))
            push!(slots, program.names.texts[reading.definitions[1].slot])
            Compiler.set_definition!(program, reading.definitions[1].slot, Compiler.get_read_definition_text(reading, 1))
        end
        # Two texts of one method are no test of the selection. Some types of Julia have two slots.
        allunique(slots) && length(methods(Core.eval(program_module, name))) == length(slots) || continue
        Compiler.update_program!(program)
        argument_count = count_arguments(functions[1])
        for _ in 1:12
            texts = [make_random_value_type(random, 3) for _ in 1:argument_count]
            rand(random, Bool) && argument_count > 1 && (texts[end] = texts[1])
            if rand(random, 1:4) > 1
                names = Dict("T" => make_random_value_type(random, 2), "S" => make_random_value_type(random, 2))
                fitting = [make_fitting_type(random, type, names) for type in list_argument_types(rand(random, functions))]
                texts = [rand(random, 1:6) == 1 ? text : fitting_text for (text, fitting_text) in zip(texts, fitting)]
            end
            types = [read_julia_type(program_module, text) for text in texts]
            nothing in types && continue
            place, julia_types = find_julia_method(program_module, name, types)
            slot = Compiler.get_slot!(program.names, Compiler.get_number!(program.names, string(name)), [read_compiler_type(program, text) for text in texts])
            found = split(ask_answer(program, Compiler.ASK_SELECTION, slot), '\n', keepempty = false)
            call = string(join(functions, "; "), " for ", join(texts, ", "))
            if length(found) != 1
                # Julia finds a winner for some pairs of methods where none accepts fewer types. The compiler then has an error for the call.
                counts[isempty(found) ? "no method" : place > 0 ? "a winner only in Julia" : "no winner"] += 1
                (place == 0) == isempty(found) || push!(differences, "$call: Julia selects $place, and the compiler finds $found")
                continue
            end
            counts["a method"] += 1
            exact_slot = Compiler.get_number!(program.names, String(only(found)))
            found_place = findfirst(==(program.names.texts[Compiler.get_general_slot(program.names, exact_slot)]), slots)
            if found_place != place
                push!(differences, "$call: Julia selects $place, and the compiler $found_place")
                continue
            end
            found_types = Any[type == 0 ? nothing : read_julia_type(program_module, program.names.texts[type]) for type in Compiler.get_exact_types(program.names, exact_slot)]
            counts["types"] += length(found_types)
            found_types == julia_types || push!(differences, "$call: the types are $julia_types, and not $found_types")
        end
    end
    return differences, counts
end

const CLOSE_TYPES = ["T", "T", "T", "Int", "Label", "Item", "Any", "Union{T,Int}", "Union{T,Item}", "Union{Label,Item}", "Union{T,Label}", "Box{T}", "Box{Int}", "Box{<:Item}", "Box{<:T}",
                     "Tuple{T,Int}", "Tuple{Int,T}", "Tuple{T,T}", "Union{Tuple{Int,T},Tuple{T,T}}"]
const CLOSE_LIMITS = ["<:Int", "<:Int", "<:Label", "<:Item", ""]

"""
The random pairs of methods that are one method in only one of stock Julia and the compiler. The types are so few that many pairs accept the same calls, such as
`f(::T, ::T) where {T<:Int}` and `f(::Int, ::Int)`.
"""
function compare_equal_methods(random, count)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    differences = String[]
    equal_count = 0
    for index in 1:count
        slots, signatures = String[], Any[]
        for _ in 1:5
            types = rand(random, CLOSE_TYPES, 2)
            parameters = any(type -> occursin(r"\bT\b", type), types) ? string(" where {T", rand(random, CLOSE_LIMITS), "}") : ""
            reading = Compiler.read_definitions("function f$index(a::$(types[1]), b::$(types[2]))$parameters\nend\n", program.names)
            isempty(reading.error_messages) || error(reading.error_messages[1])
            number = reading.definitions[1].slot
            program.names.texts[number] in slots && continue
            Compiler.set_definition!(program, number, Compiler.get_read_definition_text(reading, 1))
            push!(slots, program.names.texts[number])
            push!(signatures, Core.eval(program_module, Meta.parse(string("Tuple{", join(types, ","), "}", parameters))))
        end
        Compiler.update_program!(program)
        for (slot, signature) in zip(slots, signatures)
            equal = [other for (other, other_signature) in zip(slots, signatures) if other != slot && other_signature == signature]
            equal_count += !isempty(equal)
            number = Compiler.find_equal_method(program, Compiler.get_number!(program.names, slot))
            found = number == 0 ? "" : program.names.texts[number]
            (isempty(equal) ? found == "" : found in equal) || push!(differences, "$slot: Julia has the equal methods $equal, and the compiler $(repr(found))")
        end
    end
    return differences, equal_count
end

const STRUCT_HEADS = ["{P}" => ["P"], "{P}" => ["P", "Int"], "{P}" => ["Vector{P}", "P"], "{P<:Item}" => ["P"], "{P<:Item}" => ["P", "String"], "{P,Q}" => ["P", "Q"],
                      "{P,Q<:Item}" => ["Q", "P"], "{P,Q<:Vector{P}}" => ["Q"]]
const MADE_TYPES = ["T", "T", "T", "T", "Int", "Label", "Vector{T}", "Box{T}", "Vector{<:T}"]

"The line of the definition of a struct in stock Julia, so that the line of a method is another one than that of a default constructor."
const STRUCT_LINE = 50

"""
The text of the head of a random method of a type in braces, such as `Made1{T,Int}(::T) where {T}`. `struct_head` has the type parameters of the struct.
"""
function make_random_constructor(random, name, struct_head, count)
    head = make_random_method(random, name, count)
    arguments, parameters = occursin(" where ", head) ? split(head, " where ") : (head, "{}")
    names = [part[1:1] for part in split_parts(parameters[2:(end - 1)]) if !isempty(part)]
    parts = map(split_parts(struct_head[2:(end - 1)])) do parameter
        made = rand(random, MADE_TYPES)
        # With the limit of the struct, the default constructor accepts more types than the method.
        limit = occursin("<:", parameter) && rand(random, Bool) ? "<:Item" : ""
        used = rand(random, 1:3) == 1 ? "S" : "T"
        occursin("T", made) && !(used in names) && (push!(names, used); parameters = string("{", used, limit, length(names) == 1 ? "" : ",", parameters[2:end]))
        return replace(made, "T" => used)
    end
    length(parts) == 2 && rand(random, 1:5) == 1 && pop!(parts)
    head = replace(arguments, name => string(name, "{", join(parts, ","), "}"); count = 1)
    return parameters == "{}" ? head : string(head, " where ", parameters)
end

"""
The random calls of a type in braces for which the compiler selects another method than stock Julia, or finds other types for its type parameters. The default constructor
is one of the methods.
"""
function compare_random_constructors(random, count)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    differences = String[]
    counts = Dict("a method" => 0, "the default constructor" => 0, "no method" => 0, "no winner" => 0, "a winner only in Julia" => 0)
    for index in 1:count
        name = "Made$index"
        struct_head, fields = rand(random, STRUCT_HEADS)
        struct_text = string("struct $name$struct_head\n", (("    field$place::$field\n" for (place, field) in pairs(fields))...), "end\n")
        argument_count = rand(random, Bool) ? length(fields) : rand(random, 1:3)
        functions = unique([make_random_constructor(random, name, struct_head, argument_count) for _ in 1:rand(random, 1:3)])
        Core.eval(program_module, Meta.parseall('\n'^(STRUCT_LINE - 1) * struct_text))
        type = Core.eval(program_module, Symbol(name))
        get_method_count() = length(Base._methods_by_ftype(Tuple{Type{<:type},Vararg}, -1, Base.get_world_counter()))
        method_count = get_method_count()
        slots = String[]
        for (line, head) in enumerate(functions)
            read_julia_type(program_module, string('\n'^(line - 1), head, " = ", line))
        end
        get_method_count() == method_count + length(functions) || continue
        texts = [string("function ", replace(head, "::" => (count = Ref(0); _ -> (count[] += 1; "a$(count[])::"))), "\nend\n") for head in functions]
        for text in [struct_text; texts]
            reading = Compiler.read_definitions(text, program.names)
            isempty(reading.error_messages) || error(string(text, reading.error_messages))
            text == struct_text || push!(slots, program.names.texts[reading.definitions[1].slot])
            Compiler.set_definition!(program, reading.definitions[1].slot, Compiler.get_read_definition_text(reading, 1))
        end
        allunique(slots) || continue
        Compiler.update_program!(program)
        for _ in 1:12
            texts = [make_random_value_type(random, 3) for _ in 1:argument_count]
            parts = [make_random_value_type(random, 2) for _ in split_parts(struct_head[2:(end - 1)])]
            if rand(random, 1:5) > 1
                names = Dict("T" => make_random_value_type(random, 2), "S" => make_random_value_type(random, 2))
                rand(random, Bool) && (names = Dict(name => rand(random, ["Label", "Image"]) for name in ("T", "S")))
                head = rand(random, functions)
                texts = [make_fitting_type(random, type, names) for type in list_argument_types(head)]
                parts = [replace(part, "<:T" => names["T"], "<:S" => names["S"], "T" => names["T"], "S" => names["S"]) for part in split_parts(match(r"\{(.*?)\}\(", head)[1])]
            end
            called_text = string(name, "{", join(parts, ","), "}")
            called, types = read_julia_type(program_module, called_text), [read_julia_type(program_module, text) for text in texts]
            (called === nothing || nothing in types) && continue
            place, julia_types = find_julia_method(program_module, called, types)
            slot = Compiler.get_slot!(program.names, read_compiler_type(program, called_text), [read_compiler_type(program, text) for text in texts])
            found = split(ask_answer(program, Compiler.ASK_SELECTION, slot), '\n', keepempty = false)
            call = string(replace(struct_text, "\n" => ";"), " ", join(functions, "; "), " for ", called_text, "(", join(texts, ", "), ")")
            if length(found) != 1
                counts[isempty(found) ? "no method" : place > 0 ? "a winner only in Julia" : "no winner"] += 1
                (place == 0) == isempty(found) || push!(differences, "$call: Julia selects $place, and the compiler finds $found")
                continue
            end
            exact_slot = Compiler.get_number!(program.names, String(only(found)))
            if startswith(only(found), "new ")
                counts["the default constructor"] += 1
                place >= STRUCT_LINE || push!(differences, "$call: Julia selects $place, and the compiler the default constructor")
                continue
            end
            counts["a method"] += 1
            found_place = findfirst(==(program.names.texts[Compiler.get_general_slot(program.names, exact_slot)]), slots)
            found_types = Any[type == 0 ? nothing : read_julia_type(program_module, program.names.texts[type]) for type in Compiler.get_exact_types(program.names, exact_slot)]
            if found_place != place
                push!(differences, "$call: Julia selects $place, and the compiler $found_place")
            elseif found_types != julia_types
                push!(differences, "$call: the types are $julia_types, and not $found_types")
            end
        end
    end
    return differences, counts
end

count_arguments(head) = count("::", head)

function ask_answer(program, kind, slot)
    Compiler.find_answer!(program, Compiler.get_question!(program, kind, slot))
    return Compiler.ask(program, kind, slot)
end

# ----------------------------------------------------------------------------------------------------------------------------------- the values

const VALUE_PROGRAM = TEXT_FUNCTIONS * TYPE_DEFINITIONS * """
    struct Node{T}
        value::T
        next::Union{Nothing,Node{T}}
    end
    struct Own{T}
        value::T
        function Own(value::Int)
            return new{Int}(value + 1)
        end
        function Own(value::String)
            return new{Any}(value)
        end
    end
    function find_sum(node::Node{Int})
        sum = 0
        current = node
        while true
            sum = sum + current.value
            next = current.next
            if next === nothing
                return sum
            end
            current = next
        end
    end
    function get_boxed(box::Cell)
        return box.value
    end
    function measure_box(box::Box)
        return "a box"
    end
    function measure_box(box::Box{Int})
        return "a box with a number"
    end
    function measure_box(box::Holder{Vector{Int}})
        return "a holder of numbers"
    end
    function measure_box(items::Vector{<:Item})
        return "items"
    end
    function measure_box(items::Vector)
        return "an array"
    end
    function measure_open(value)
        if value isa Box{Int}
            return make_number_text(value.value)
        elseif value isa Slot
            return "a slot"
        elseif value isa Holder{Vector{Int}}
            if value isa Shelf
                return make_number_text(length(value.values))
            end
            return "another holder"
        elseif value isa Holder
            return "a holder"
        end
        return "a value"
    end
    function show_values(text::String)
        slot = Slot{Int,String}(3, text)
        slot.first = slot.first + 4
        slot.second = join_texts([slot.second, text], "+")
        box = Box{Slot{Int,String}}(slot)
        box.value.first = box.value.first * 2
        return join_texts([slot.second, make_number_text(slot.first)], " ")
    end
    function show_nodes(text::String)
        node = Node{Int}(ncodeunits(text), nothing)
        for number in 1:4
            node = Node{Int}(number, node)
        end
        return make_number_text(find_sum(node))
    end
    function show_names(text::String)
        cell = Cell(text)
        row = Cell[]
        push!(row, cell)
        push!(row, Box{Any}(5))
        value = get_boxed(row[1])
        if value isa String && row isa Row
            return join_texts([value, make_number_text(length(row))], " ")
        end
        return "no text"
    end
    function show_own(text::String)
        other = Own(text).value
        if other isa String
            return join_texts([other, make_number_text(Own(4).value)], " ")
        end
        return ""
    end
    function show_selected(text::String)
        return join_texts([measure_box(Box{Int}(3)), measure_box(Box{String}(text)), measure_box(Shelf{Int}([1, 2])), measure_box([Label(1)]),
            measure_box([1, 2]), measure_box(Item[])], ", ")
    end
    function show_open(text::String)
        values = Any[]
        push!(values, Box{Int}(3))
        push!(values, Box{String}(text))
        push!(values, Slot{Int,Int}(3, 4))
        push!(values, Shelf{Int}([1, 2]))
        push!(values, Shelf{String}([text]))
        push!(values, Tray(Label(3)))
        push!(values, 5)
        texts = String[]
        for value in values
            push!(texts, measure_open(value))
        end
        return join_texts(texts, ", ")
    end
    function show_same(text::String)
        texts = String[]
        if Box{Int}(3) === Box{Int}(3)
            push!(texts, "same")
        end
        if typeof(Box{Int}(3)) === Box{Int}
            push!(texts, "type")
        end
        if Slot{Int,Int}(3, 4) === Slot{Int,Int}(3, 4)
            push!(texts, "never")
        end
        return join_texts(texts, ", ")
    end
    function throw_box(text::String)::String
        throw(Box{Vector{Int}}([ncodeunits(text)]))
    end
    function throw_slot(text::String)::String
        throw(Slot{Box{String},Union{Nothing,Label}}(Box{String}(text), nothing))
    end
    """

@testset "values of types with type parameters" begin
    names = ["show_values", "show_nodes", "show_names", "show_own", "show_selected", "show_open", "show_same", "throw_box", "throw_slot"]
    @test find_differences(VALUE_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end

# ------------------------------------------------------------------------------------------------------------ the methods with type parameters

const METHOD_PROGRAM = TEXT_FUNCTIONS * TYPE_DEFINITIONS * """
    mutable struct Channel{T}
        values::Vector{T}
        count::Int
    end
    struct Pair{T,S}
        first::T
        second::S
    end
    struct Tree{T<:Union{Int,String}}
        value::T
        children::Vector{Tree{T}}
    end
    function get_largest(items::Vector{T}) where {T}
        largest = items[1]
        for place in 2:length(items)
            if largest < items[place]
                largest = items[place]
            end
        end
        return largest
    end
    function put!(channel::Channel{T}, value) where {T}
        push!(channel.values, value::T)
        channel.count = channel.count + 1
        return channel
    end
    function take!(channel::Channel{T})::T where {T}
        value = channel.values[channel.count]
        channel.count = channel.count - 1
        return value
    end
    function make_channel(first::T, second::T) where {T}
        channel = Channel{T}(T[], 0)
        put!(channel, first)
        return put!(channel, second)
    end
    function make_list(value::T, count::Int = 2) where {T}
        values = T[]
        for place in 1:count
            push!(values, value)
        end
        return values
    end
    function find_pair(value::T, other::S) where {T,S}
        return Pair(value, other)
    end
    function turn(pair::Pair{T,S}) where {T,S}
        return Pair{S,T}(pair.second, pair.first)
    end
    function make_text(value::Int)
        return make_number_text(value)
    end
    function make_text(value::String)
        return value
    end
    function make_text(values::Vector{T}) where {T}
        texts = String[]
        for value in values
            push!(texts, make_text(value))
        end
        return join_texts(["[", join_texts(texts, " "), "]"], "")
    end
    function make_text(pair::Pair{T,S}) where {T,S}
        return join_texts([make_text(pair.first), make_text(pair.second)], "=")
    end
    function make_text(box::Box{T}) where {T<:Item}
        return "an item"
    end
    function make_text(box::Box{T}) where {T}
        return make_text(box.value)
    end
    function make_text(value)
        return "a value"
    end
    function draw(value::T; times::Int = 2, other::T = value) where {T}
        values = make_list(value, times)
        push!(values, other)
        return make_text(values)
    end
    function apply(compute, value::T)::T where {T}
        return compute(value)::T
    end
    function make_changer(value::T) where {T}
        kept = [value]
        return (other::T) -> begin
            push!(kept, other)
            return kept
        end
    end
    function find_place(values::Vector{T}, value::T, place::Int)::Int where {T}
        if place > length(values)
            return 0
        elseif values[place] == value
            return place
        end
        return find_place(values, value, place + 1)
    end
    function is_type(value::T, other) where {T}
        return other isa T
    end
    function is_int(value::T) where {T}
        return T === Int
    end
    function count_nodes(tree::Tree{T})::Int where {T}
        count = 1
        for child in tree.children
            count = count + count_nodes(child)
        end
        return count
    end
    function fill_empty(value::Union{Nothing,T}, other::T) where {T}
        if value === nothing
            return other
        end
        return value
    end
    function Base.length(box::Box{T}) where {T}
        return 1
    end
    function Base.:(==)(a::Pair{T,S}, b::Pair{T,S}) where {T,S}
        return a.first == b.first
    end
    function show_largest(text::String)
        return join_texts([make_text(get_largest([3, ncodeunits(text), 2])), make_text(get_largest([2]))], " ")
    end
    function show_channel(text::String)
        channel = make_channel(text, "b")
        numbers = make_channel(1, 2)
        put!(numbers, ncodeunits(text))
        return join_texts([take!(channel), take!(channel), make_text(take!(numbers) + take!(numbers))], " ")
    end
    function show_lists(text::String)
        return join_texts([make_text(make_list(text)), make_text(make_list(3, 4)), make_text(make_list([1, 2]))], " ")
    end
    function show_pairs(text::String)
        pair = find_pair(text, 5)
        other = turn(turn(find_pair(pair, [1])))
        return join_texts([make_text(pair), make_text(turn(pair)), make_text(other)], " ")
    end
    function show_boxes(text::String)
        return join_texts([make_text(Box(text)), make_text(Box(3)), make_text(Box(Label(3))), make_text(Box(Box(4))), make_text(Label(3)),
            make_text(length(Box(3)))], " ")
    end
    function show_keywords(text::String)
        return join_texts([draw(text), draw(text; times = 3), draw(1, other = 5), draw(1; other = 4, times = 1)], " ")
    end
    function show_closures(text::String)
        change = make_changer(text)
        change("b")
        return join_texts([make_text(change("c")), make_text(apply((x::Int) -> x + 1, 4)), apply((x::String) -> join_texts([x, x], ""), text)], " ")
    end
    function show_places(text::String)
        return join_texts([make_text(find_place(["a", text, "b"], text, 1)), make_text(find_place([1, 2, 3], 3, 1)), make_text(find_place([1], 3, 1))], " ")
    end
    function show_tests(text::String)
        texts = String[]
        if is_type(text, text)
            push!(texts, "text")
        end
        if is_type(1, text)
            push!(texts, "wrong")
        end
        if is_int(1)
            push!(texts, "int")
        end
        if is_int(text)
            push!(texts, "wrong")
        end
        if Pair(1, text) == Pair(1, "other")
            push!(texts, "same")
        end
        if Pair(1, text) != Pair(2, text)
            push!(texts, "different")
        end
        return join_texts(texts, " ")
    end
    function show_tree(text::String)
        leaf = Tree(text, Tree{String}[])
        tree = Tree("top", [leaf, Tree("inner", [leaf, leaf])])
        return join_texts([make_text(count_nodes(tree)), fill_empty(nothing, text), fill_empty(text, "b"), make_text(fill_empty(3, 4))], " ")
    end
    function throw_exact(text::String)::String
        throw(find_pair([text], Box(3)))
    end
    function throw_place(text::String)::String
        return make_text(get_largest(Int[]))
    end
    """

# Methods of types in braces: with the braces of the struct, with fewer types, with a written type, with a keyword and a default value, as an inner method, for a
# type with a name of Julia, and called with a type parameter in the braces.
const MADE_PROGRAM = TEXT_FUNCTIONS * """
abstract type Item
end
struct Label <: Item
    size::Int
end
struct Box{T}
    value::T
end
mutable struct Channel{T}
    values::Vector{T}
    size::Int
    sent::Int
end
struct Kept{T}
    value::T
    count::Int
    function Kept{T}(value) where {T}
        return new(value::T, 1)
    end
    function Kept{T}(value, count::Int) where {T}
        return new{T}(value::T, count * 2)
    end
    function Kept(value::T) where {T}
        return new{T}(value, 7)
    end
end
struct Entry{K,V}
    key::K
    value::V
end
struct Tagged{T<:Item}
    item::T
    tag::String
end
struct Two{A,B}
    first::A
    second::B
end
const IntBox = Box{Int}
function Channel{T}(size::Int) where {T}
    return Channel{T}(T[], size, 0)
end
function Channel{T}(first::T, others::Vector{T}; size::Int = 9) where {T}
    channel = Channel{T}(size)
    put!(channel, first)
    for other in others
        put!(channel, other)
    end
    return channel
end
function put!(channel::Channel{T}, value::T) where {T}
    push!(channel.values, value)
    channel.sent = channel.sent + 1
    return value
end
function take!(channel::Channel{T})::T where {T}
    value = channel.values[1]
    kept = T[]
    for place in 2:length(channel.values)
        push!(kept, channel.values[place])
    end
    channel.values = kept
    return value
end
function Box{T}(value::Int, count::Int) where {T}
    return Box{T}(T(value + count))
end
function Box{T}(value::T, other::T) where {T}
    return Box{T}(other)
end
function Box{Int}(text::String)
    return Box{Int}(ncodeunits(text))
end
function Box{Box{T}}(value::T, other::String) where {T}
    return Box{Box{T}}(Box{T}(value))
end
function Box{T}() where {T<:Item}
    return Box{T}(T(4))
end
function Box(value::Int, other::Int)
    return Box{Float64}(value, other)
end
function Entry{K,V}(key::K) where {K,V}
    return Entry{K,V}(key, V(0))
end
function Entry{K,Int}(key::K, value::String) where {K}
    return Entry{K,Int}(key, ncodeunits(value))
end
function Tagged{T}(item::T, count::Int = 2) where {T<:Item}
    return Tagged{T}(item, make_text(count))
end
function make_text(value::Int)
    return make_number_text(value)
end
function make_text(value::String)
    return value
end
function make_text(value::Float64)
    if value == 7.0
        return "7.0"
    elseif value == 0.0
        return "0.0"
    end
    return "a number"
end
function make_text(value::Label)
    return join_texts(["label ", make_text(value.size)], "")
end
function make_text(box::Box{T}) where {T}
    return join_texts(["(", make_text(box.value), ")"], "")
end
function make_text(kept::Kept{T}) where {T}
    return join_texts([make_text(kept.value), make_text(kept.count)], "*")
end
function make_text(entry::Entry{K,V}) where {K,V}
    return join_texts([make_text(entry.key), make_text(entry.value)], "=")
end
function convert_number(value::Int, sample::T) where {T}
    return T(value)
end
function wrap_again(value::T) where {T}
    return Box{Box{T}}(value, "again")
end
function Two{A}(first::A) where {A}
    return Two{A,Int}(first, 3)
end
function Two{A}(first::A, second::B) where {A,B}
    return Two{A,B}(first, second)
end
function Two{Int}(first::String)
    return Two{Int}(ncodeunits(first))
end
function Two{A}(first::Box{A}; count::Int = 2) where {A}
    return Two{A}(first.value, count)
end
function Two{A,B}(first::A) where {A,B<:Box}
    return Two{A,B}(first, B(first))
end
function make_text(value::Two{A,B}) where {A,B}
    return join_texts([make_text(value.first), make_text(value.second)], "-")
end
function show_channel(text::String)
    channel = Channel{String}(3)
    put!(channel, text)
    put!(channel, "b")
    first = take!(channel)
    numbers = Channel{Int}(ncodeunits(text))
    put!(numbers, 4)
    return join_texts([first, take!(channel), make_text(take!(numbers)), make_text(numbers.size), make_text(numbers.sent)], " ")
end
function show_channel_values(text::String)
    channel = Channel{Label}(Label(3), [Label(4), Label(ncodeunits(text))]; size = 2)
    other = Channel{Label}(Label(3), [Label(4)])
    return join_texts([make_text(take!(channel)), make_text(take!(channel)), make_text(take!(channel)), make_text(channel.size), make_text(other.size)], " ")
end
function show_boxes(text::String)
    return join_texts([make_text(Box{Float64}(3, 4)), make_text(Box{String}(text, "b")), make_text(Box{Int}(text)), make_text(IntBox("abcd")), make_text(IntBox(5)),
        make_text(wrap_again(text)), make_text(Box{Label}()), make_text(Box(3, 4)), make_text(Box(text)), make_text(Box{Float64}(0))], " ")
end
function show_kept(text::String)
    return join_texts([make_text(Kept{Int}(3)), make_text(Kept{String}(text, 4)), make_text(Kept(text)), make_text(Kept{Float64}(7.0))], " ")
end
function show_entries(text::String)
    return join_texts([make_text(Entry{String,Int}(text)), make_text(Entry{Int,Float64}(3)), make_text(Entry{String,Int}(text, "abc")), make_text(Entry{Int,String}(4, text)),
        make_text(Entry(text, 3))], " ")
end
function show_tags(text::String)
    return join_texts([Tagged{Label}(Label(3)).tag, Tagged{Label}(Label(3), 5).tag, Tagged{Label}(Label(3), text).tag, Tagged(Label(3), text).tag], " ")
end
function show_numbers(text::String)
    return join_texts([make_text(convert_number(0, 7.0)), make_text(convert_number(3, 4)), make_text(convert_number(3, Label(4)))], " ")
end
function show_two(text::String)
    return join_texts([make_text(Two{Int}(4)), make_text(Two{Int}(text)), make_text(Two{String}(text)), make_text(Two{String}(text, 5)), make_text(Two{String}(Box(text))),
        make_text(Two{String}(Box(text); count = 7)), make_text(Two{String,Box{String}}(text))], " ")
end
"""

@testset "methods with type parameters" begin
    @test compare_random_selections(Xoshiro(1), 300)[1] == []
    differences, equal_count = compare_equal_methods(Xoshiro(1), 300)
    @test differences == []
    @test equal_count > 10
    @test compare_random_constructors(Xoshiro(1), 150)[1] == []
    names = ["show_largest", "show_channel", "show_lists", "show_pairs", "show_boxes", "show_keywords", "show_closures", "show_places", "show_tests", "show_tree",
             "throw_exact", "throw_place"]
    @test find_differences(METHOD_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end

@testset "methods of types in braces" begin
    names = [found[1] for found in eachmatch(r"function (show_\w+)", MADE_PROGRAM)]
    @test length(names) == 8
    @test find_differences(MADE_PROGRAM, [(name, text) for name in names for text in ("a", "text")]) == []
end
