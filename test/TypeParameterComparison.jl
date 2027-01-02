# Compares the rules of the type parameters with stock Julia, for random types and methods: which type is below which one, which method a call selects and
# with which types, which methods accept the same calls, and which method or default constructor makes a value of a type in braces.

load_helpers("CallComparison", "LanguageRun", "LibraryCalls", "NumberParameterComparison")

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
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    struct Score <: AbstractVector{Int}
        last::Int
    end
    struct Grid{T} <: AbstractMatrix{T}
        values::Vector{T}
    end
    struct Block{T} <: AbstractArray{T,3}
        values::Vector{T}
    end
    const Cell = Box{Any}
    const Row = Vector{Cell}
    const Bin = Slot{Int}
    """

const PLAIN_TYPES = ["Int", "Int", "String", "String", "Any", "Any", "Nothing", "Nothing", "Missing", "Item", "Item", "Label", "Label", "Image", "Image", "Tray", "Tray", "Score",
                     "UInt8", "Bool", "Signed", "Integer", "Real", "Number", "AbstractString", "DataType", "UnionAll", "Type"]
const TYPE_COUNTS = ["Vector" => 1, "Vector" => 1, "Holder" => 1, "Holder" => 1, "NamedHolder" => 2, "Box" => 1, "Box" => 1, "Slot" => 2, "Shelf" => 1, "Track" => 1, "Grid" => 1, "Block" => 1,
                     "AbstractVector" => 1, "AbstractVector" => 1, "AbstractArray" => 1, "AbstractMatrix" => 1]

"The text of the type of a tuple with names, whose parts have types that `make_part` gives."
make_random_named_type(make_part, random) = string("@NamedTuple{", join((string(name, "::", make_part()) for name in rand(random, ["a", "a", "b", "ab", "ba"])), ","), "}")

"The text of the type of a tuple without names, whose parts have types that `make_part` gives. Only the run knows the count of the parts of some of them."
function make_random_tuple_type(make_part, random)
    choice = rand(random, 1:8)
    choice == 1 && return "Tuple"
    choice == 2 && return "Tuple{}"
    parts = [make_part() for _ in 1:(choice <= 5 ? 2 : rand(random, 0:2))]
    choice >= 6 && push!(parts, string("Vararg{", make_part(), "}"))
    return string("Tuple{", join(parts, ","), "}")
end

"The text of a random type, with at most `depth` types inside each other."
function make_random_type(random, depth)
    choice = rand(random, 1:16)
    (depth <= 1 || choice <= 3) && return rand(random, PLAIN_TYPES)
    choice == 4 && return rand(random, ["Cell", "Row", "Bin", "Bin{String}", "Bin{<:Item}", "AbstractArray{Int,1}", "AbstractArray{<:Item,2}", "AbstractArray{Any,3}", "AbstractArray{<:Any,3}", "Vector{Union{}}", "Vector{Union{}}", "AbstractVector{Union{}}"])
    choice == 5 && return string("Union{", rand(random, ["Nothing", "Nothing", "Missing", "Missing,Nothing"]), ",", rand(random, ["Int", "Label", "Box{Int}", "Vector{Int}"]), "}")
    choice == 6 && return make_random_tuple_type(() -> make_random_type(random, depth - 1), random)
    choice == 7 && return string("ItemBox", rand(random, ["", "{Item}", "{Label}", "{<:Label}", "{Image}"]))
    choice >= 15 && return rand(random, 1:5) == 1 ? "NamedTuple" : make_random_named_type(() -> make_random_type(random, depth - 1), random)
    name, count = rand(random, TYPE_COUNTS)
    parts = [string(rand(random, ["", "", "<:"]), make_random_type(random, depth - 1)) for _ in 1:rand(random, 0:count)]
    return isempty(parts) ? name : string(name, "{", join(parts, ","), "}")
end

"The type of a text in the compiler, with the meaning of each name for a type."
function read_compiler_type(program, text)
    reading = Compiler.read_definitions("function f(value::$text)\nend\n", program.names)
    type = reading.definitions[1].tree.children[1].children[1].children[1].name
    return Compiler.put_type_meaning(program, type, Compiler.ask_type_name_marks(program))
end

"""
The type of a text in Julia, or `nothing` for a type that Julia refuses, such as `ItemBox{Any}`. The text of the compiler for a tuple with names, `NamedTuple{:a,Tuple{Int}}`,
is `NamedTuple{(:a,),Tuple{Int}}` in Julia.
"""
function read_julia_type(program_module, text)
    try
        return Core.eval(program_module, Meta.parse(replace(text, r"NamedTuple\{((?::\w+,)+)" => s"NamedTuple{(\1),")))
    catch exception
        exception isa TypeError || rethrow()
        return nothing
    end
end

"Whether Julia reads the definition of a method, or refuses it. For some definitions it ends with a `StackOverflowError`, which says nothing about them."
function has_julia_answer(program_module, text)
    try
        read_julia_type(program_module, text)
    catch exception
        exception isa StackOverflowError || rethrow()
        return false
    end
    return true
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
        for (compiler_type, written) in [(type, text), (other, other_text)]
            # The text of a type in the compiler and the one that the printer writes mean the same type. `ItemBox{<:Any}` and `ItemBox` have the same values, but
            # `==` of Julia does not say it.
            meaning = read_julia_type(program_module, replace(written, "ItemBox{<:Any}" => "ItemBox"))
            for shown in [program.names.texts[compiler_type], Compiler.get_printed_name(program.names, compiler_type)]
                read_julia_type(program_module, shown) == meaning || push!(differences, "$written gets the text $shown")
            end
        end
        Compiler.is_subtype(program, type, other) == (julia_type <: julia_other) || push!(differences, "$text <: $other_text is $(julia_type <: julia_other)")
        shared = typeintersect(julia_type, julia_other)
        can_meet = Compiler.can_meet(program, type, other)
        if !can_meet
            # Two types such as `Box{<:Int}` and `Box{<:String}` share only `Box{Union{}}`, which has no value, and the compiler does not say it. `Vector{Union{}}` has one value there.
            shared === Union{} || occursin("Union{}", string(shared)) || push!(differences, "$text and $other_text share $shared")
        else
            narrowed = program.names.texts[Compiler.narrow_type(program, type, other)]
            # A part that repeats can have such a type, and then only a tuple without this part has a value.
            shared <: read_julia_type(program_module, narrowed) || occursin("Union{}", string(shared)) || push!(differences, "$text and $other_text share $shared, and not only $narrowed")
        end
    end
    return differences
end

# ----------------------------------------------------------------------------------------------------------------------- the test of the run process

const PLAIN_VALUES = Dict("Int" => "3", "UInt8" => "UInt8(7)", "Bool" => "true", "String" => "\"a\"", "Nothing" => "nothing", "Missing" => "Missing()", "Any" => "2.5", "Item" => "Label(1)", "Label" => "Label(1)",
                          "Image" => "Image(\"b\")", "Tray" => "Tray(Label(2))", "Signed" => "3", "Integer" => "UInt8(7)", "Real" => "2.5", "Number" => "3", "AbstractString" => "\"a\"",
                          "Score" => "Score(3)", "Track" => "Track{Int}([1])", "Grid" => "Grid{Int}([1])", "Block" => "Block{Int}([1])", "AbstractVector" => "Score(2)", "AbstractArray" => "Grid{String}([\"a\"])",
                          "AbstractMatrix" => "Grid{Any}(Any[1])", "Vector" => "String[]", "Box" => "Box{Int}(3)", "Holder" => "Tray(Label(2))", "NamedHolder" => "Slot{Int,Any}(1, 2)", "Slot" => "Slot{Any,Int}(1, 2)",
                          "Shelf" => "Shelf{Int}([1])", "ItemBox" => "ItemBox{Item}(Label(1))", "Cell" => "Cell(1)", "Row" => "Cell[]", "Bin" => "Bin{String}(1, \"a\")", "NamedTuple" => "(b = 1,)",
                          "Tuple" => "(1, \"a\")", "Tuple{}" => "()",
                          "DataType" => "Int", "UnionAll" => "NamedTuple", "Type" => "String")

"The text of a value that fits a place of the type `text`. The value of `Box{<:Item}` is a `Box{Item}`."
function make_fitting_value(text)
    text = chopprefix(text, "<:")
    haskey(PLAIN_VALUES, text) && return PLAIN_VALUES[text]
    if startswith(text, "@NamedTuple{")
        parts = [split(part, "::"; limit = 2) for part in split_parts(text[13:(end - 1)])]
        return string("(", join((string(name, " = ", make_fitting_value(type), ",") for (name, type) in parts), " "), ")")
    end
    place = findfirst('{', text)
    name, parts = text[1:(place - 1)], map(part -> String(chopprefix(part, "<:")), split_parts(text[(place + 1):(end - 1)]))
    name == "Union" && return make_fitting_value(last(parts))
    # A part that repeats gives two parts.
    startswith(last(parts), "Vararg{") && (parts = [parts[1:(end - 1)]; fill(last(parts)[8:(end - 1)], 2)])
    name == "Type" && return text[6:(end - 1)]
    name == "Tuple" && return string("(", (string(make_fitting_value(part), ", ") for part in parts)..., ")")
    name == "Vector" && return string(parts[1], "[]")
    dimensions = name == "AbstractArray" && length(parts) == 2 ? parse(Int, parts[2]) : name == "AbstractMatrix" ? 2 : 1
    startswith(name, "Abstract") && return string(["Track", "Grid", "Block"][dimensions], "{", parts[1], "}(", parts[1], "[])")
    name == "Holder" && return make_fitting_value("Box{$(parts[1])}")
    name == "Bin" && return make_fitting_value("Slot{Int,$(parts[1])}")
    name == "NamedHolder" && return make_fitting_value(string("Slot{", length(parts) == 2 ? parts[2] : "Int", ",", parts[1], "}"))
    name == "Slot" && length(parts) == 1 && push!(parts, "String")
    values = name in ("Shelf", "Track", "Grid", "Block") ? ["$(parts[1])[]"] : map(make_fitting_value, parts)
    return string(name, "{", join(parts, ","), "}(", join(values, ", "), ")")
end

"""
The random values for which the run process and stock Julia differ, after an `isa` and after a call with a value of the type `Any`. A function `run_…` gives a text with two signs for each
value.
"""
function compare_random_tests(random, type_count, value_count)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    is_type(text) = read_julia_type(program_module, text) !== nothing
    values = String[]
    while length(values) < value_count
        type = rand(random, 1:3) == 1 ? make_random_type(random, 3) : make_random_value_type(random, 3)
        value = is_type(type) ? make_fitting_value(type) : ""
        # `Box{ItemBox{<:Label}}` has the value `Box{ItemBox{<:Label}}(…)`, and a `<:` in the type of a value can leave the limit of `ItemBox`.
        value == "" || occursin("ItemBox{Any}", value) || push!(values, value)
    end
    types = String[]
    while length(types) < type_count
        type = make_random_type(random, 3)
        # The language has no tuple with an open part as a part of a tuple with names yet.
        is_type(type) && !occursin(r"@NamedTuple.*::(Tuple|@NamedTuple|NamedTuple)", type) && push!(types, type)
    end
    text = string(TYPE_DEFINITIONS, "function make_values()::Vector{Any}\n return Any[", join(values, ",\n  "), "]\nend\n")
    for (index, type) in enumerate(types)
        has_other = type != "Any"
        text *= "function accepts_$index(value$(has_other ? "::" * type : ""))\n return \"+\"\nend\n"
        has_other && (text *= "function accepts_$index(value)\n return \"-\"\nend\n")
        text *= """
            function run_$index(text::String)::String
                for value in make_values()
                    if value isa $type
                        text = string(text, "+")
                    else
                        text = string(text, "-")
                    end
                    text = string(text, accepts_$index(value))
                end
                return text
            end
            """
    end
    differences = String[]
    for ((name, _), expected, result) in find_differences(text, ["run_$index" => "" for index in eachindex(types)])
        type = types[parse(Int, chopprefix(name, "run_"))]
        if length(result.text) != 2 * length(values)
            push!(differences, "$type: $(result.text)")
            continue
        end
        for (index, value) in enumerate(values)
            signs, expected_signs = result.text[(2 * index - 1):(2 * index)], expected[2][(2 * index - 1):(2 * index)]
            signs == expected_signs || push!(differences, "$value for $type: $expected_signs in Julia, and $signs")
        end
    end
    return differences
end

# ----------------------------------------------------------------------------------------------------------------------- the rule of the selection

const LIMIT_TYPES = ["", "", "", "<:Item", "<:Item", "<:Union{Int,String}", "<:Vector", "<:AbstractVector", "<:Holder", "<:Integer", "<:Real"]
const PLAIN_ARGUMENT_TYPES = ["Any", "Int", "String", "Item", "Label", "Vector{Int}", "Vector", "Vector{<:Item}", "Box", "Box{Int}", "Holder", "Holder{Int}",
                              "Union{Nothing,Int}", "Union{Int,String}", "Cell", "UInt8", "Integer", "Real", "Vector{<:Integer}", "NamedTuple", "@NamedTuple{a::Int}",
                              "AbstractVector", "AbstractVector{Int}", "AbstractArray", "AbstractVector{<:Item}", "Score"]
const OPEN_ARGUMENT_TYPES = ["T", "T", "T", "Vector{T}", "Vector{T}", "Vector{<:T}", "Box{T}", "Box{<:T}", "Holder{T}", "Holder{Vector{T}}", "Slot{T}", "Slot{T,T}",
                             "NamedHolder{T,Int}", "Union{Nothing,T}", "Union{Missing,T}", "Union{Int,T}", "Vector{Union{Nothing,T}}", "Vector{Union{Missing,T}}", "Union{Nothing,Vector{T}}", "Vector{Vector{T}}",
                             "Vector{<:Vector{T}}", "Tuple{T,T}", "Tuple{T,Int}", "Vector{Tuple{T,Int}}", "Vector{Box{T}}", "@NamedTuple{a::T}", "@NamedTuple{a::T,b::Int}",
                             "Vector{@NamedTuple{a::T}}", "@NamedTuple{a::Vector{T}}", "Tuple{Vararg{T}}", "Tuple{Int,Vararg{T}}", "Vector{Tuple{Int,Vararg{T}}}",
                             "Box{Tuple{T,Vararg{T}}}", "Vector{<:Tuple{T,T}}", "Vector{<:Tuple{T,T}}", "Vector{<:Tuple{T}}", "Box{<:Tuple{T,Vector{<:T}}}",
                             "Vector{<:Vector{<:Tuple{T,T}}}", "Box{<:Union{Nothing,Tuple{T,T}}}", "Vector{<:Tuple{Vararg{T}}}", "Tuple{T,Vector{<:Tuple{T,T}}}",
                             "AbstractVector{T}", "AbstractVector{T}", "AbstractVector{<:T}", "AbstractArray{T}", "AbstractMatrix{T}", "Track{T}", "AbstractVector{AbstractVector{T}}",
                             "Vector{<:AbstractVector{T}}"]
"Types of an argument that takes a type as its value. The first ones have no type parameter."
const TYPE_ARGUMENT_TYPES = ["Type", "DataType", "Type{Int}", "Type{Int}", "Type{Label}", "Type{Item}", "Type{Any}", "Type{Vector{Int}}", "Type{Box{Int}}", "Type{<:Item}", "Type{<:Item}",
                             "Type{<:Integer}", "Type{<:Vector}", "Type{<:Holder}", "Type{<:Union{Item,String}}", "Union{Int,Type{Int}}", "Union{Nothing,Type{<:Item}}",
                             "Union{Type{Label},Type{Int}}", "Type{Union{}}", "Type{Missing}"]
const OPEN_TYPE_ARGUMENT_TYPES = ["Type{T}", "Type{T}", "Type{T}", "Type{T}", "Type{<:T}", "Type{Vector{T}}", "Type{Box{T}}", "Type{Slot{T,T}}", "Type{<:Holder{T}}", "Type{<:Vector{T}}",
                                  "Type{<:Vector{<:T}}", "Union{Nothing,Type{T}}", "Union{T,Type{T}}", "Type{<:Box{T}}", "Type{Union{Missing,T}}", "Type{Union{Missing,T}}"]
const TWO_NAME_TYPES = ["Slot{T,S}", "Slot{S,T}", "NamedHolder{T,S}", "Tuple{T,S}", "Vector{Slot{T,S}}", "Union{T,Vector{S}}", "Union{T,AbstractVector{S}}", "@NamedTuple{a::T,b::S}", "@NamedTuple{b::S,a::T}"]

"The text of the head of a random method, such as `f(::T, ::Vector{S}) where {T<:Item,S}`. With `takes_types`, many arguments take a type as their value, such as `::Type{T}`."
function make_random_method(random, name, count; takes_types = false)
    choice = rand(random, 1:6)
    if choice == 1
        parameters = String[]
        types = rand(random, PLAIN_ARGUMENT_TYPES, count)
    elseif choice <= 4
        parameters = ["T" * rand(random, LIMIT_TYPES)]
        types = [rand(random, 1:4) == 1 ? rand(random, PLAIN_ARGUMENT_TYPES) : rand(random, OPEN_ARGUMENT_TYPES) for _ in 1:count]
    else
        parameters = ["T" * rand(random, LIMIT_TYPES), "S" * rand(random, ["", "", "<:T", "<:Item", "<:Vector{T}", "<:Union{Nothing,Vector{T}}", "<:Tuple{T,T}", "<:Tuple{T}"])]
        types = [(open = rand(random, OPEN_ARGUMENT_TYPES); part = rand(random, 1:4);
                  part == 1 ? rand(random, TWO_NAME_TYPES) : part == 2 ? replace(open, "T}" => "S}", r"^T$" => "S") : open) for _ in 1:count]
    end
    if takes_types
        for index in 1:count
            rand(random, 1:3) == 1 && continue
            is_open = !isempty(parameters) && rand(random, 1:4) > 1
            type = rand(random, is_open ? OPEN_TYPE_ARGUMENT_TYPES : TYPE_ARGUMENT_TYPES)
            types[index] = is_open && length(parameters) == 2 && rand(random, Bool) ? replace(type, "T}" => "S}", "{T," => "{S,") : type
        end
    end
    parameters = filter(parameter -> any(type -> occursin(Regex("\\b$(parameter[1])\\b"), type), types), parameters)
    any(startswith("S<:T"), parameters) && !any(startswith("T"), parameters) && pushfirst!(parameters, "T")
    any(parameter -> occursin("T}", parameter), parameters) && !any(startswith("T"), parameters) && pushfirst!(parameters, "T")
    head = string(name, "(", join(("::" * type for type in types), ", "), ")")
    return isempty(parameters) ? head : string(head, " where {", join(parameters, ","), "}")
end

"The text of the type of a random value. What stands in its braces can be open."
function make_random_value_type(random, depth)
    choice = rand(random, 1:14)
    (depth <= 1 || choice <= 4) && return rand(random, ["Int", "Int", "Int", "UInt8", "String", "String", "Label", "Label", "Image", "Image", "Nothing", "Missing", "Tray", "Score"])
    choice == 14 && return string(rand(random, ["Track", "Track", "Grid"]), "{", make_random_part(random, depth - 1), "}")
    choice <= 6 && return string("Vector{", make_random_part(random, depth - 1), "}")
    choice <= 8 && return string("Box{", make_random_part(random, depth - 1), "}")
    choice == 9 && return string("Slot{", make_random_part(random, depth - 1), ",", make_random_part(random, depth - 1), "}")
    choice == 10 && return string("Shelf{", make_random_part(random, depth - 1), "}")
    choice == 11 && return string("Tuple{", make_random_value_type(random, depth - 1), ",", make_random_value_type(random, depth - 1), "}")
    choice == 12 && return make_random_named_type(() -> make_random_part(random, depth - 1), random)
    return rand(random, ["ItemBox{Label}", "ItemBox{Item}", "Cell"])
end

"The text of the type of a random value of a call, which can also be a type: `Type{Label}` for the value `Label`."
function make_random_call_type(random, depth, takes_types)
    type = make_random_value_type(random, depth)
    takes_types && rand(random, 1:20) == 1 && return rand(random, ["Type{Union{}}", "Type{Union{}}", "Type{Missing}", "Type{Union{Missing,Int}}"])
    return takes_types && rand(random, 1:3) == 1 ? "Type{$type}" : type
end

"The text of the type of a value that can fit an argument with the type `text`. `names` are types for `T` and `S`."
function make_fitting_type(random, text, names)
    # Two parts of one tuple have two types at some times.
    rand(random, 1:3) == 1 && (text = replace(text, "Tuple{T,T}" => "Tuple{T,S}"))
    text = replace(text, r"\b[TS]\b" => name -> names[name])
    if startswith(text, "Union{")
        text = String(rand(random, split_parts(text[7:(end - 1)])))
    end
    text == "Type" && return "Type{Label}"
    text == "DataType" && return "Type{Image}"
    # A type in the braces is the value itself, and a limit there takes the types below it.
    startswith(text, "Type{<:") && return string("Type{", make_fitting_type(random, text[8:(end - 1)], names), "}")
    # Only the call with `Missing` gives the `T` of `Type{Union{Missing,T}}` no type.
    startswith(text, "Type{Union{Missing,") && rand(random, 1:4) == 1 && return "Type{Missing}"
    startswith(text, "Type{") && return text
    # A value of the type `Vector{<:Tuple{Vararg{Int}}}` can be a `Vector{Tuple{Int,Int}}`, and each tuple has a count of parts.
    startswith(text, "Vector{<:Tuple{") && rand(random, Bool) && return string("Vector{", repeat_last_part(random, text[10:(end - 1)]), "}")
    text = replace(text, "<:" => "")
    startswith(text, "Tuple{") && return repeat_last_part(random, text)
    startswith(text, "AbstractMatrix{") && return string("Grid", text[15:end])
    startswith(text, r"Abstract(Vector|Array)\{") && return string(rand(random, ["Vector", "Track"]), text[findfirst('{', text):end])
    startswith(text, "Holder{Vector{") && return rand(random, Bool) ? string("Shelf", text[14:(end - 1)]) : string("Box", text[7:end])
    startswith(text, "Holder{") && return string("Box", text[7:end])
    if startswith(text, "NamedHolder{")
        parts = split_parts(text[13:(end - 1)])
        return string("Slot{", last(parts), ",", first(parts), "}")
    end
    startswith(text, "Slot{") && length(split_parts(text[6:(end - 1)])) == 1 && return string(text[1:(end - 1)], ",Int}")
    fitting_types = Dict("Any" => "String", "Item" => "Image", "Vector" => "Vector{Any}", "Box" => "Box{Int}", "Holder" => "Tray", "Integer" => "UInt8", "Real" => "Int",
                         "NamedTuple" => "@NamedTuple{b::Int}", "AbstractVector" => "Score", "AbstractArray" => "Grid{Int}")
    return get(fitting_types, text, text)
end

"The type of a tuple with 0 to 3 parts in the place of the part that repeats."
function repeat_last_part(random, text)
    parts = split_parts(text[7:(end - 1)])
    startswith(last(parts), "Vararg{") || return text
    return string("Tuple{", join([parts[1:(end - 1)]; fill(last(parts)[8:(end - 1)], rand(random, 0:3))], ","), "}")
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
wins. A type parameter without a type is `nothing`. `name` is a function, or a type that the call names.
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
    return Int(match.line), map(get_parameter_type, collect(Any, parameters))
end

"""
The line of the method that runs in stock Julia for the values of some types, or 0 when no method takes them or when a type has no value here. The lookup by types finds no method
`f(::T, ::T) where {T}` for `Type{Int}` and `Type{String}`, but the call `f(Int, String)` runs it with `T = DataType`.
"""
function run_julia_method(program_module, name, texts, types)
    values = [Core.eval(program_module, Meta.parse(make_fitting_value(text))) for text in texts]
    all(((value, type),) -> value isa Type ? value isa type : typeof(value) == type, zip(values, types)) || return 0
    try
        return Base.invokelatest(Core.eval(program_module, name), values...)
    catch exception
        exception isa MethodError || rethrow()
        return 0
    end
end

"""
The type that a method sees for a type parameter, `nothing` without one, or `missing` when the lookup of Julia does not know the type that the call finds. Julia gives the type, or for
the `T` of `f(::Type{T})` a pair with a variable that has this type as its two limits.
"""
function get_parameter_type(type)
    if type isa Core.SimpleVector
        type[1].lb == type[1].ub || return missing
        type = type[1].lb
    end
    return type isa Type ? get_stored_type(type) : nothing
end

"""
Whether the compiler finds the types of Julia for the type parameters. When a limit leaves only `Union{}`, as for the `T` of `f(::Type{Union{Missing,T}}) where {T<:Item}` and the call `f(Missing)`,
Julia gives `T` this type, and here `T` has no type. The compiler then refuses each use of `T`, so no program gets another result.
"""
has_same_types(found_types, julia_types) =
    length(found_types) == length(julia_types) && all(((found, type),) -> type === missing || found == type || (found === nothing && type === Union{}), zip(found_types, julia_types))

"The type that a method sees for the `T` of `f(x::T)`: `DataType` for the call `f(Label)`, whose value has the type `Type{Label}` for the selection."
get_stored_type(type) = type
get_stored_type(::Type{Type{T}}) where {T} = typeof(T)

"Define methods in Julia, where each one gives the number of its line. Return whether stock Julia could do it without an overflow of its stack."
function define_methods_in_julia(program_module, functions)
    try
        for (line, head) in enumerate(functions)
            Core.eval(program_module, Meta.parse(string('\n'^(line - 1), head, " = ", line)))
        end
        return true
    catch exception
        exception isa StackOverflowError || rethrow()
        return false
    end
end

"""
The random calls for which the compiler selects another method than stock Julia, or finds other types for its type parameters. With `takes_types`, many values are types, such as
`Label` for `::Type{<:Item}`.
"""
function compare_random_selections(random, count; takes_types = false)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    heads = [[make_random_method(random, "f$index", argument_count; takes_types) for _ in 1:rand(random, 1:3)] for index in 1:count for argument_count in rand(random, 1:3)]
    # Julia does not have `Type{Int}` below `DataType`, although `f(::DataType)` takes the call `f(Int)`. So its lookup by types is no test of such a method.
    heads = [replace.(functions, "::DataType" => "::Type") for functions in heads]
    program = ask_about(TYPE_DEFINITIONS)
    differences = String[]
    counts = Dict("a method" => 0, "types" => 0, "no method" => 0, "no winner" => 0, "a winner only in Julia" => 0)
    for (index, functions) in enumerate(heads)
        name = Symbol("f", index)
        slots = String[]
        # Stock Julia overflows its own stack when it compares the types of some two methods, and then the function is no test.
        define_methods_in_julia(program_module, functions) || continue
        for head in functions
            text = string("function ", name_arguments(head), "\nend\n")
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
            texts = [make_random_call_type(random, 3, takes_types) for _ in 1:argument_count]
            rand(random, Bool) && argument_count > 1 && (texts[end] = texts[1])
            if rand(random, 1:4) > 1
                names = Dict("T" => make_random_value_type(random, 2), "S" => make_random_value_type(random, 2))
                fitting = [make_fitting_type(random, type, names) for type in list_argument_types(rand(random, functions))]
                texts = [rand(random, 1:6) == 1 ? text : fitting_text for (text, fitting_text) in zip(texts, fitting)]
            end
            types = [read_julia_type(program_module, text) for text in texts]
            nothing in types && continue
            place, julia_types = find_julia_method(program_module, name, types)
            is_found_by_call = false
            if place == 0 && any(startswith("Type{"), texts)
                place = run_julia_method(program_module, name, texts, types)
                is_found_by_call = place > 0
            end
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
            # A call does not say which types the method sees.
            is_found_by_call || has_same_types(found_types, julia_types) || push!(differences, "$call: the types are $julia_types, and not $found_types")
        end
    end
    return differences, counts
end

"The families of random methods for a selection in the run: no method has the type of a tuple as the type of an argument, and stock Julia and the compiler have the same methods."
function make_run_families(random, count, takes_types)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    families = Dict{String,Vector{String}}()
    for number in Iterators.countfrom(1)
        length(families) == count && return families
        name = "f$number"
        argument_count = rand(random, 1:3)
        heads = [make_random_method(random, name, argument_count; takes_types) for _ in 1:rand(random, 1:4)]
        # Two texts of one method are no test of the selection. Some types of Julia have two slots.
        slots = String[]
        for head in heads
            Core.eval(program_module, Meta.parse("$head = 1"))
            reading = Compiler.read_definitions(string("function ", name_arguments(head), "\nend\n"), program.names)
            isempty(reading.error_messages) || error(reading.error_messages[1])
            push!(slots, program.names.texts[reading.definitions[1].slot])
        end
        if allunique(slots) && length(methods(Core.eval(program_module, Symbol(name)))) == length(slots)
            families[name] = heads
        end
    end
end

"""
The random calls with values of the type `Any` for which the run process selects another method than stock Julia. A method gives its number. The run stops where no method
accepts fewer types than the others and Julia can prefer one of them. With `takes_types`, many values are types, and some of
them stand in the text of the call or have the type `DataType` there.
"""
function compare_run_selections(random, count; takes_types = false)
    families = make_run_families(random, count, takes_types)
    text = string(TYPE_DEFINITIONS, "function hide(value::Any)::Any\n return value\nend\nfunction keep(type::DataType)::DataType\n return type\nend\n")
    exact_text, calls, run_texts = text, String[], String[]
    for (name, heads) in sort!(collect(families))
        definitions = join(string("function ", name_arguments(head), "\n return \"", place, "\"\nend\n") for (place, head) in enumerate(heads))
        text *= definitions
        exact_text *= definitions
        for _ in 1:8
            names = Dict("T" => make_random_value_type(random, 2), "S" => make_random_value_type(random, 2))
            types = [rand(random, 1:5) == 1 ? make_random_call_type(random, 3, takes_types) : make_fitting_type(random, type, names) for type in list_argument_types(rand(random, heads))]
            length(types) > 1 && rand(random, 1:4) == 1 && (types[end] = types[1])
            values = make_fitting_value.(types)
            # `ItemBox{Any}` is no type. The language changes no part of a tuple for a field, as from `@NamedTuple{a::Int}` to `@NamedTuple{a::Any}`, and Julia does.
            # It has no tuple with names that has a tuple as a part either.
            any(value -> occursin("ItemBox{Any}", value) || occursin(r"\{Tuple\{.*@NamedTuple", value) || occursin(r"@NamedTuple.*::(Tuple|@NamedTuple|NamedTuple)", value), values) && continue
            push!(calls, "$name($(join(values, ", ")))")
            # A call with only exact values is another one, which the compiler selects.
            forms = [startswith(type, "Type{Union{") ? rand(random, ["hide(", "("]) : startswith(type, "Type{") ? rand(random, ["hide(", "keep(", "("]) : "hide(" for type in types]
            "hide(" in forms || (forms[rand(random, eachindex(forms))] = "hide(")
            push!(run_texts, "function run_$(length(calls))(text::String)\n try\n  return $name($(join(("$form$value)" for (form, value) in zip(forms, values)), ", ")))\n catch exception\n" *
                             "  if exception isa MethodError\n   return \"no method\"\n  end\n  return \"another\"\n end\nend\n")
            exact_text *= "function exact_$(length(calls))()\n return $(last(calls))\nend\n"
        end
    end
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(exact_text)))
    differences = String[]
    # With a type in the text, the compiler knows for some calls that no method takes them.
    refused_calls = Dict(slot => message for (slot, _, message) in find_errors(ask_about(string(text, run_texts...))))
    all(contains("there is no "), values(refused_calls)) || error(string(first(refused_calls, 5)))
    known = [index for index in eachindex(calls) if haskey(refused_calls, "run_$index(String)")]
    counts = Dict("a call" => length(calls), "no winner" => 0, "no method in the text" => length(known))
    program_module = define_in_julia(string(text, run_texts[known]...))
    for index in known
        expected = Core.eval(program_module, :($(Symbol("run_$index"))("")))
        expected == "no method" || push!(differences, "$(calls[index]): Julia gives $expected, and the compiler $(refused_calls["run_$index(String)"])")
    end
    runs = [index for index in eachindex(calls) if !(index in known)]
    for ((name, _), (_, expected, _), result) in find_differences(string(text, run_texts[runs]...), ["run_$index" => "" for index in runs])
        index = parse(Int, chopprefix(name, "run_"))
        if is_no_winner(result.text) && contains(get(refused, "exact_$index()", ""), "none of them accepts fewer types")
            counts["no winner"] += 1
        else
            heads = families[match(r"^f\d+", calls[index]).match]
            push!(differences, "$(join(heads, "; ")) for $(calls[index]): Julia gives $expected, and the run $(result.text)")
        end
    end
    return differences, counts
end

const CLOSE_TYPES = ["T", "T", "T", "Int", "Label", "Item", "Any", "Union{T,Int}", "Union{T,Item}", "Union{Label,Item}", "Union{T,Label}", "Box{T}", "Box{Int}", "Box{<:Item}", "Box{<:T}",
                     "Tuple{T,Int}", "Tuple{Int,T}", "Tuple{T,T}", "Union{Tuple{Int,T},Tuple{T,T}}", "@NamedTuple{a::T}", "@NamedTuple{a::Int}", "@NamedTuple{a::Item}",
                     "Vector{<:Tuple{T,T}}", "Vector{<:Tuple{T,T}}", "Vector{<:Tuple{Int,Int}}", "Vector{<:Tuple{Item,Item}}", "Vector{<:Tuple{Any,Any}}", "Vector{<:Tuple{T}}", "Vector{<:Tuple{Any}}"]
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
        # A round uses few types, so many pairs of its methods accept the same calls.
        close_types = rand(random, CLOSE_TYPES, 5)
        for _ in 1:5
            types = rand(random, close_types, 2)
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
            method = Compiler.get_number!(program.names, slot)
            number = Compiler.find_equal_method(program, method, Compiler.ask_methods(program, Compiler.find_function_name(program, method)))
            found = number == 0 ? "" : program.names.texts[number]
            (isempty(equal) ? found == "" : found in equal) || push!(differences, "$slot: Julia has the equal methods $equal, and the compiler $(repr(found))")
        end
    end
    return differences, equal_count
end

const LIMIT_DEFINITIONS = """
    abstract type Cover{T<:Real}
    end
    struct Few{T<:Union{Int,String}}
        value::T
    end
    struct Amount{T<:Real} <: Cover{T}
        value::T
    end
    struct Entry{K<:Real,V<:Union{Nothing,Int}}
        key::K
        value::V
    end
    struct Rack{T<:Amount}
        value::T
    end
    struct Chain{K<:Real,V<:Vector{K}}
        key::K
        value::V
    end
    struct T{S<:Real}
        value::S
    end
    """

"Heads of methods whose types leave open a type parameter with a limit in its struct."
const LIMIT_HEADS = [
    "(::Few)", "(::Few{<:Real})", "(::Few{<:Integer})", "(::Few{<:Union{Int,Float64}})", "(::Few{<:Union{Int,String,Nothing}})", "(::Few{T}) where {T}", "(::Few{T}) where {T<:Real}",
    "(::Few{T}) where {T<:Union{Int,String}}", "(::Few{Int})", "(::Amount)", "(::Amount{<:Number})", "(::Amount{<:Integer})", "(::Amount{<:Union{Int,String}})", "(::Amount{T}) where {T}",
    "(::Amount{T}) where {T<:Real}", "(::Amount{T}) where {T<:Number}", "(::Cover)", "(::Cover{<:Number})", "(::Cover{<:Integer})", "(::Cover{T}) where {T}",
    "(::Entry)", "(::Entry{Int})", "(::Entry{<:Number})", "(::Entry{<:Real,<:Union{Nothing,Int}})", "(::Entry{<:Integer,<:Union{Nothing,Int}})", "(::Entry{Int,V}) where {V}",
    "(::Entry{K}) where {K}", "(::Entry{K}) where {K<:Real}", "(::Entry{K,V}) where {K<:Real,V}", "(::Rack)", "(::Rack{<:Amount})", "(::Rack{<:Amount{<:Number}})", "(::Rack{<:Amount{<:Integer}})",
    "(::Rack{T}) where {T}", "(::Rack{T}) where {T<:Amount}", "(::Rack{Amount{T}}) where {T}", "(::Chain{Int})", "(::Chain{Int,<:Vector})", "(::Chain{Int,<:Vector{Int}})", "(::Chain{Int,V}) where {V}",
    "(::Vector{Few})", "(::Vector{Few{<:Real}})", "(::Vector{Few{<:Union{Int,String}}})", "(::Vector{<:Few})", "(::Vector{<:Few{<:Real}})", "(::Vector{<:Amount{<:Number}})", "(::Vector{<:Amount})",
    "(::Vector{T}) where {T<:Amount}", "(::Union{Nothing,Amount})", "(::Union{Nothing,Amount{<:Number}})", "(::Union{Nothing,Amount{<:Integer}})", "(::Tuple{Amount,Int})",
    "(::Tuple{Amount{<:Number},Int})", "(::Tuple{Vararg{Amount}})", "(::Tuple{Vararg{Amount{<:Number}}})", "(::@NamedTuple{a::Amount})", "(::@NamedTuple{a::Amount{<:Real}})",
    "(::T) where {T<:Amount}", "(::T) where {T<:Amount{<:Number}}", "(::T) where {T}", "(::Any)"]

"Heads of methods with two arguments, where the limit of a type parameter leaves a part open."
const OPEN_LIMIT_HEADS = [
    "(::T, ::Int) where {T<:Vector}", "(::Vector{S}, ::Integer) where {S}", "(::Vector, ::Int)", "(::Vector{S}, ::S) where {S}", "(::Vector{S}, ::S) where {S<:Integer}",
    "(::T, ::T) where {T<:Vector}", "(::Vector{S}, ::Vector{S}) where {S}", "(::Vector{S}, ::Vector{R}) where {S,R}", "(::S, ::S) where {R,S<:Vector{R}}", "(::Vector{S}, ::T) where {S,T<:Vector}",
    "(::T, ::Vector{T}) where {T<:Vector}", "(::Vector{S}, ::Any) where {S}", "(::Any, ::Vector{Vector{S}}) where {S}", "(::Any, ::Vector{<:Vector{S}}) where {S}",
    "(::Vector{<:T}, ::Any) where {T<:Vector}", "(::Vector{<:Vector{S}}, ::Any) where {S}", "(::R, ::Any) where {T<:Vector,R<:T}", "(::R, ::T) where {T<:Vector,R<:T}",
    "(::Union{Nothing,T}, ::Int) where {T<:Vector}", "(::Union{Nothing,Vector{S}}, ::Integer) where {S}", "(::Union{Nothing,Vector{S}}, ::S) where {S}",
    "(::T, ::Int) where {T<:Union{Vector,Amount}}", "(::Union{Vector{S},Amount{R}}, ::Integer) where {S,R}", "(::T, ::Int) where {T<:Tuple{Vector}}", "(::Tuple{Vector{S}}, ::Integer) where {S}",
    "(::T, ::Int) where {T<:Tuple{Vector,Vector}}", "(::Tuple{Vector{S},Vector{S}}, ::Integer) where {S}", "(::Tuple{T,Int}, ::Int) where {T<:Vector}", "(::Tuple{Vector{S},Int}, ::Any) where {S}",
    "(::Tuple{Vararg{T}}, ::Int) where {T<:Vector}", "(::Tuple{Vararg{Vector{S}}}, ::Any) where {S}", "(::T, ::Int) where {T<:Entry}", "(::Entry{K,V}, ::Integer) where {K,V}",
    "(::Entry{K}, ::K) where {K}", "(::T, ::Int) where {T<:Amount}", "(::Amount{S}, ::Integer) where {S}", "(::Amount{S}, ::Integer) where {S<:Real}", "(::Amount, ::S) where {S<:Integer}"]

"Heads of methods where a type parameter with a limit stands as a limit or as a type in braces, or is the type of a value. The type `Vector` can stand in braces, and it is below no `Vector{T}`."
const BRACES_LIMIT_HEADS = [
    "(::Type{<:S}) where {T,S<:Union{Nothing,Vector{T}}}", "(::Type{<:S}) where {T,S<:Vector{T}}", "(::Type{<:Vector})", "(::Type{<:Vector{T}}) where {T}", "(::Type{Vector{T}}) where {T}", "(::Type{Vector})",
    "(::Type{S}) where {T,S<:Vector{T}}", "(::Type{S}) where {S<:Vector}", "(::Type{S}) where {T,S<:Union{Nothing,Vector{T}}}", "(::Type{Vector{Int}})", "(::Type{Nothing})",
    "(::Type{<:Union{Nothing,Vector}})", "(::Type)", "(::Vector{<:S}) where {T,S<:Union{Nothing,Vector{T}}}", "(::Vector{<:S}) where {T,S<:Vector{T}}", "(::Vector{<:Vector})",
    "(::Vector{<:Vector{T}}) where {T}", "(::Vector{Vector{T}}) where {T}", "(::Vector{Vector})", "(::Vector{S}) where {T,S<:Vector{T}}", "(::Vector{S}) where {S<:Vector}",
    "(::Vector{<:Union{Nothing,Vector}})", "(::Vector{Vector{Int}})", "(::Vector{Nothing})", "(::Vector{<:R}) where {T,S<:Vector{T},R<:S}", "(::Vector{R}) where {T,S<:Vector{T},R<:S}",
    "(::R) where {T,S<:Vector{T},R<:S}", "(::S) where {T,S<:Union{Nothing,Vector{T}}}", "(::S) where {T,S<:Vector{T}}", "(::Vector)", "(::Vector{T}) where {T}", "(::Union{Nothing,Vector})",
    "(::Union{Nothing,Vector{T}}) where {T}", "(::Union{Nothing,S}) where {T,S<:Vector{T}}", "(::Nothing)", "(::Tuple{S,Int}) where {T,S<:Vector{T}}", "(::Tuple{Vector,Int})",
    "(::Tuple{S,Int}) where {T,S<:Union{Nothing,Vector{T}}}", "(::Tuple{Vector{T},Int}) where {T}", "(::Vector{Tuple{S,Int}}) where {T,S<:Vector{T}}", "(::Vector{Tuple{Vector,Int}})",
    "(::Vector{<:Tuple{S,Int}}) where {T,S<:Vector{T}}", "(::Vector{<:Tuple{Vector,Int}})", "(::Vector{<:Tuple{S,S}}) where {T,S<:Vector{T}}", "(::Tuple{Vararg{S}}) where {T,S<:Vector{T}}",
    "(::Tuple{Vararg{Vector}})", "(::Vector{<:Vector{<:S}}) where {T,S<:Vector{T}}", "(::Vector{<:Vector{<:Vector}})"]

"""
The pairs of some heads of methods for which stock Julia and the compiler do not say the same about the two methods: whether each call of the first one fits the
second one. The second value is the count of the pairs that have an order.
"""
function compare_method_orders(heads)
    program_module = define_in_julia(LIMIT_DEFINITIONS)
    program = ask_about(LIMIT_DEFINITIONS)
    julia_signatures, methods = Any[], Int[]
    for (index, head) in enumerate(heads)
        types, parameters = split(string(head, " where "), " where ")
        push!(julia_signatures, Core.eval(program_module, Meta.parse(string("Tuple{", replace(types[4:(end - 1)], ", ::" => ","), "}", isempty(parameters) ? "" : " where $parameters"))))
        reading = Compiler.read_definitions(string("function take_$index", replace(head, "(::" => "(first::", ", ::" => ", second::"), "\nend\n"), program.names)
        isempty(reading.error_messages) || error(string(head, reading.error_messages))
        push!(methods, reading.definitions[1].slot)
        Compiler.set_definition!(program, methods[end], Compiler.get_read_definition_text(reading, 1))
    end
    Compiler.update_program!(program)
    signatures = Compiler.list_compared_signatures(program, methods)
    differences, order_count = String[], 0
    for (head, julia_signature, signature) in zip(heads, julia_signatures, signatures), (other_head, other_julia_signature, other) in zip(heads, julia_signatures, signatures)
        expected, found = julia_signature <: other_julia_signature, Compiler.is_covered(program, signature, other)
        order_count += expected && !(other_julia_signature <: julia_signature)
        expected == found || push!(differences, "$head beside $other_head: Julia has $expected, and the compiler $found")
    end
    return differences, order_count
end

"""
Define 12 methods with random heads of `make_head(random, name, count)` in a program. The result has the head, the slot and the signature in stock Julia of each one. A head that stock Julia
refuses is not there.
"""
function define_random_methods!(program, program_module, random, name, make_head)
    argument_count = rand(random, 1:3)
    heads, methods, julia_signatures = String[], Int[], Any[]
    for _ in 1:12
        head = make_head(random, name, argument_count)
        parameters = match(r" where .*$", head)
        called = first(split(head, "("))
        types = replace.(list_argument_types(head), r"^(.*)\.\.\.$" => s"Vararg{\1}")
        occursin("{", called) && pushfirst!(types, "Type{$called}")
        julia_signature = try
            Core.eval(program_module, Meta.parse(string("Tuple{", join(types, ","), "}", isnothing(parameters) ? "" : parameters.match)))
        catch exception
            exception isa TypeError || rethrow()
            continue
        end
        reading = Compiler.read_definitions(string("function ", name_arguments(head), "\nend\n"), program.names)
        isempty(reading.error_messages) || error(string(head, reading.error_messages))
        slot = reading.definitions[1].slot
        slot in methods && continue
        Compiler.set_definition!(program, slot, Compiler.get_read_definition_text(reading, 1))
        push!(heads, head)
        push!(methods, slot)
        push!(julia_signatures, julia_signature)
    end
    Compiler.update_program!(program)
    return heads, methods, julia_signatures
end

"The text of the type of a random tuple argument. A part can be a tuple, a union and one of the type parameters in `names`, and the last one can repeat."
function make_random_tuple_argument(random, names, depth)
    parts = [depth > 1 && rand(random, 1:4) == 1 ? make_random_tuple_argument(random, names, depth - 1) :
             rand(random, ["Any", "Any", "Int", "Int", "String", "Real", "Item", "Label", "Tuple", "Nothing", "Union{Nothing,Int}", "Union{Int,String}", "Box{Int}", "Box", names...])
             for _ in 1:rand(random, 1:3)]
    rand(random, 1:4) == 1 && (parts[end] = string("Vararg{", parts[end], "}"))
    return string("Tuple{", join(parts, ","), "}")
end

"The text of the head of a random method where most arguments have the type of a tuple."
function make_tuple_head(random, name, count)
    names = rand(random, [String[], String[], ["T"], ["T", "S"]])
    types = [rand(random, 1:4) == 1 ? rand(random, ["Any", "Tuple", "Int", "Item", "Union{Nothing,Tuple{Any,Int}}", "Union{String,Tuple{Int,Int}}", names...]) : make_random_tuple_argument(random, names, 2)
             for _ in 1:count]
    parameters = [string(name, rand(random, ["", "", "<:Real", "<:Item"])) for name in names if any(type -> occursin(Regex("\\b$name\\b"), type), types)]
    return string(name, "(", join(("::" * type for type in types), ", "), ")", isempty(parameters) ? "" : string(" where {", join(parameters, ","), "}"))
end

"""
Whether two signatures of stock Julia share a call. For a few pairs, such as `Tuple{Vector{<:T},AbstractVector{T},Vector{Vector{T}}} where {T}` and
`Tuple{Union{Nothing,S},Vector{S},Union{Int,S}} where {T,S<:Union{Nothing,Vector{T}}}`, the intersection of Julia 1.12 and 1.14 fills the stack. Such a pair says nothing, so the answer is `false`.
"""
function share_call(first, second)
    try
        return typeintersect(first, second) !== Union{}
    catch exception
        exception isa StackOverflowError || rethrow()
        return false
    end
end

"""
The pairs of random methods for which the compiler says that the first one surely does not win against the second one, and stock Julia lets it win. The other values are the counts of
the pairs without an order in the compiler: where it says that none of the two wins, and where Julia has a winner. Julia also gives an order to two methods that take no call together, such as `f(::Score)` and `f(::AbstractVector{<:Item})`, and it means nothing.
"""
function compare_sure_losses(random, count; make_head = make_random_method)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    differences, sure_count, winner_count = String[], 0, 0
    for index in 1:count
        heads, methods, julia_signatures = define_random_methods!(program, program_module, random, "f$index", make_head)
        signatures = Compiler.list_compared_signatures(program, methods)
        for place in eachindex(heads), other in eachindex(heads)
            place == other && continue
            wins = Base.morespecific(julia_signatures[place], julia_signatures[other])
            loses = Compiler.loses_surely(program, signatures[place], signatures[other])
            wins && loses && share_call(julia_signatures[place], julia_signatures[other]) && push!(differences, "$(heads[place]) wins against $(heads[other]) in Julia")
            (place > other || Compiler.accepts_fewer_types(program, signatures[place], signatures[other]) || Compiler.accepts_fewer_types(program, signatures[other], signatures[place])) && continue
            sure_count += loses && Compiler.loses_surely(program, signatures[other], signatures[place])
            winner_count += wins || Base.morespecific(julia_signatures[other], julia_signatures[place])
        end
    end
    return differences, sure_count, winner_count
end

const LIST_TYPES = ["Vector", "Vector{Int}", "Vector{Item}", "Array", "Array{Int,3}", "Matrix", "Matrix{Int}", "AbstractVector", "AbstractArray", "AbstractMatrix{Int}", "Tuple", "Tuple{Int,Label}",
                    "Tuple{Int,Vararg{String}}", "NamedTuple", "@NamedTuple{a::Int}", "Function", "typeof(identity)", "Type{Vector}", "Type{<:Array}", "Type{Tuple}", "Type{<:Function}", "Box{Int}", "Box"]

"The text of the head of a random method without type parameters, where most arguments have a type with one name."
make_named_head(random, name, count) =
    string(name, "(", join(("::" * rand(random, rand(random, (TYPE_ARGUMENT_TYPES, LIST_TYPES, PLAIN_TYPES, PLAIN_TYPES))) for _ in 1:count), ", "), ")")

"""
The pairs of random methods that `find_apart_place` says to have no common call, and for which stock Julia or the long way of the compiler says something else: the types of the two share a value,
a list of types fits both, or one wins. The other values are the counts of the pairs, of those that are apart, and of those whose types share no value in Julia.
"""
function compare_apart_methods(random, count)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    differences, pair_count, apart_count, separate_count = String[], 0, 0, 0
    for index in 1:count
        heads, methods, julia_signatures = define_random_methods!(program, program_module, random, "f$index", rand(random, (make_random_method, make_named_head, make_named_head)))
        length(heads) > 1 || continue
        signatures = Compiler.list_compared_signatures(program, methods)
        chains = [Compiler.list_name_chains(program, signature.types, Compiler.list_node_names(signature.parameters)) for signature in signatures]
        method_types = [Compiler.get_method_types(program, method) for method in methods]
        type_chains = [Compiler.list_name_chains(program, types, Int[]) for types in method_types]
        call_types = fill(Compiler.NAME_ANY, length(first(method_types)))
        for place in eachindex(heads), other in eachindex(heads)
            place == other && continue
            pair_count += 1
            # `Type{<:Label}` and `Type{<:Image}` share the type `Union{}` in Julia, which is no value of the language.
            shared = typeintersect(julia_signatures[place], julia_signatures[other])
            share_value = shared !== Union{} && !occursin("Union{}", string(shared))
            separate_count += !share_value
            wrong = String[]
            if Compiler.find_apart_place(chains[place], chains[other]) != 0
                apart_count += 1
                share_value && push!(wrong, "a call fits both in Julia")
                Compiler.wins_against(program, signatures[place], signatures[other]) && push!(wrong, "the first one wins")
            end
            if Compiler.find_apart_place(type_chains[place], type_chains[other]) != 0
                share_value && push!(wrong, "a call fits the types of both in Julia")
                isempty(Compiler.list_meet_lists(program, call_types, method_types[place], method_types[other])) || push!(wrong, "a list of types fits both")
            end
            isempty(wrong) || push!(differences, "$(heads[place]) and $(heads[other]): $(join(wrong, ", "))")
        end
    end
    return differences, pair_count, apart_count, separate_count
end

"The types and the limits of methods whose arguments repeat a type, so that a type parameter has two places."
const REPEATED_TYPES = ["T", "T", "T", "S", "Box", "Box{S}", "Box{T}", "Box{Int}", "Holder", "Holder{S}", "Holder{T}", "Slot", "Slot{S}", "Slot{T,S}", "Slot{Int,S}", "Vector{S}", "Vector",
                        "Vector{T}", "Union{Nothing,T}", "Union{Nothing,Box{S}}", "Vector{<:T}", "Vector{Box{S}}", "Any", "Int", "Shelf{S}", "NamedHolder{T,S}"]
const REPEATED_LIMITS = ["", "", "<:Box", "<:Box", "<:Holder", "<:Holder", "<:Slot", "<:Slot{Int}", "<:Vector", "<:Union{Box,Int}", "<:Union{Box,Slot}", "<:Box{<:Item}", "<:Item",
                         "<:NamedHolder"]

"The head of a random method where most arguments have the type of the first one, such as `f(::Box{S}, ::Box{S}) where {S<:Item}`."
function make_repeated_head(random, name, count)
    first_type = rand(random, REPEATED_TYPES)
    types = [first_type; [rand(random, 1:4) > 1 ? first_type : rand(random, REPEATED_TYPES) for _ in 2:count]]
    parameters = [string(parameter, rand(random, REPEATED_LIMITS)) for parameter in ("T", "S") if occursin(Regex("\\b$parameter\\b"), join(types, " "))]
    head = string(name, "(", join(("::" * type for type in types), ", "), ")")
    return isempty(parameters) ? head : string(head, " where {", join(parameters, ","), "}")
end

"Types where many are below or above another one, or share its name. So two members of a union can have an order with the type beside it, and one of them can be above it."
const RELATED_TYPES = ["Vector{Int}", "Vector{String}", "Vector", "AbstractVector{Int}", "AbstractVector{<:Item}", "AbstractVector", "AbstractArray{String}", "AbstractArray", "Score", "Track{Int}", "Track", "Box{Int}", "Box{Label}",
                       "Box{<:Item}", "Box", "Holder{Int}", "Holder{<:Integer}", "Holder{<:Union{Int,String}}", "Holder", "Box{<:Union{Nothing,Item}}", "Box{<:Union{Int,Item}}", "Holder{<:Union{Int,Item}}", "Holder{<:Item}",
                       "AbstractVector{<:Union{Int,Item}}", "AbstractVector{<:Union{Label,Int}}"]

"The head of a random method without type parameters, where each second argument has a union, and the last argument can repeat."
function make_union_head(random, name, count)
    types = rand(random, Bool) ? PLAIN_TYPES : RELATED_TYPES
    draw_type() = rand(random, Bool) ? rand(random, types) : "Union{$(join((rand(random, types) for _ in 1:rand(random, 2:3)), ","))}"
    return string(name, "(", join(("::" * draw_type() for _ in 1:count), ", "), rand(random, 1:4) == 1 ? "...)" : ")")
end

"The types of methods where a union stands beside a type with a type parameter that is above a member of the union."
const UNION_MEMBERS = ["Score", "Score", "Track", "Track{T}", "Track{Int}", "Track{<:T}", "Vector{T}", "Vector{Int}", "Array{T,S}", "Array{Int,S}", "Grid{T}", "Block{S}", "Box", "Box{T}", "Box{Int}", "Box{<:Item}", "Shelf{T}", "Shelf",
                       "Slot{T,S}", "Slot{Int,T}", "Slot{T,T}", "ItemBox", "ItemBox{T}", "Tray", "Tray", "Label", "Image", "Int", "String", "Nothing", "Nothing", "Item", "Integer", "Holder{T}", "AbstractVector{T}",
                       "AbstractVector{Int}", "AbstractVector{<:Item}", "AbstractVector{<:T}", "Holder{<:Integer}", "NamedHolder{T,Int}", "T", "Tuple{T,Int}", "Tuple{Item,Vararg{Item}}", "Type{T}", "Any", "Box{<:Item}", "Box{<:Union{Int,Item}}",
                       "AbstractVector{<:Union{Int,Item}}", "Holder{<:Item}"]
const TYPES_ABOVE_MEMBERS = ["AbstractVector{T}", "AbstractVector{T}", "AbstractVector", "AbstractVector{Int}", "AbstractVector{<:T}", "AbstractArray{T}", "AbstractArray{T,2}", "AbstractArray{T,S}", "AbstractArray", "Holder{T}",
                             "Holder{T}", "Holder", "Holder{Int}", "Holder{Vector{T}}", "Holder{<:T}", "NamedHolder{T,S}", "NamedHolder{T,T}", "NamedHolder{T,Int}", "NamedHolder", "Item", "T", "S", "Any", "Int",
                             "Box{T}", "Vector{T}", "Track{T}", "Tuple", "Tuple{T,Int}", "Type{T}", "Box{<:Union{Int,Item}}", "AbstractVector{<:Union{Int,Item}}", "Box{<:T}"]
const MEMBER_LIMITS = ["", "", "", "<:Item", "<:Integer", "<:Real", "<:Holder", "<:AbstractVector", "<:Union{Int,String}", "<:Vector", "<:Union{Int,Item}", "<:Union{Nothing,Item}"]

"The head of a random method where a type is often a union, such as `f(::Union{Track{T},Nothing}, ::Holder{S}) where {T,S}`. Some heads have a last argument that takes each number of values."
function make_open_union_head(random, name, count)
    while true
        types = [rand(random, 1:5) < 4 ? string("Union{", join((rand(random, UNION_MEMBERS) for _ in 1:rand(random, 2:3)), ","), "}") : rand(random, TYPES_ABOVE_MEMBERS) for _ in 1:count]
        rand(random, Bool) && (types[rand(random, 1:count)] = rand(random, TYPES_ABOVE_MEMBERS))
        rand(random, 1:3) == 1 && (types = [replace(type, r"\bT\b" => rand(random, ["T", "S"])) for type in types])
        parameters = [string(parameter, rand(random, MEMBER_LIMITS)) for parameter in ("T", "S") if any(type -> occursin(Regex("\\b$parameter\\b"), type), types)]
        head = string(name, "(", join(("::" * type for type in types), ", "), rand(random, 1:6) == 1 ? "...)" : ")", isempty(parameters) ? "" : string(" where {", join(parameters, ","), "}"))
        reading = Compiler.read_definitions(string("function ", name_arguments(head), "\nend\n"), Compiler.make_program().names)
        isempty(reading.error_messages) && return head
    end
end

"""
The head of a random method of `make_random_method` with 0 to 3 arguments, whose last one often takes each number of values. The language refuses some heads, such as `f(::T, ::T, ::Vector{T}...)`, so the
function draws another one then.
"""
function make_list_head(random, name, _)
    while true
        count = rand(random, 0:3)
        head = make_random_method(random, name, max(count, 1))
        types = list_argument_types(head)[1:count]
        repeats = count > 0 && rand(random, 1:3) > 1
        repeats && rand(random, 1:3) > 1 && (types[end] = rand(random, ["Any", "Any", "Int", "Item", "Label"]))
        limits = match(r" where \{(T.*?)??,?(S.*)?\}$", head)
        parameters = isnothing(limits) ? String[] : [String(limit) for limit in limits.captures if !isnothing(limit)]
        is_named(parameter, texts) = any(text -> occursin(Regex("\\b$(first(parameter))\\b"), text), texts)
        filter!(parameter -> is_named(parameter, [types; [other[2:end] for other in parameters if is_named(other, types)]]), parameters)
        head = string(name, "(", join(("::" * type for type in types), ", "), repeats ? "...)" : ")", isempty(parameters) ? "" : string(" where {", join(parameters, ","), "}"))
        reading = Compiler.read_definitions(string("function ", name_arguments(head), "\nend\n"), Compiler.make_program().names)
        isempty(reading.error_messages) && return head
    end
end

"The types and the limits of methods where a type parameter with a limit stands beside a list of values. Most limits are unions, because a type below a union decides nothing in Julia."
const LIMITED_TYPES = ["T", "T", "T", "T", "S", "Union{Nothing,T}", "Vector{T}", "Box{T}", "Union{T,Vector{T}}", "Int", "Any"]
const UNION_LIMITS = ["<:Union{Int,String}", "<:Union{Int,String}", "<:Union{Item,Int}", "<:Union{Label,Image}", "<:Union{Nothing,Item}", "<:Union{Holder,Nothing}", "<:Union{Box,Int}", "<:Integer", "<:Item", ""]
const LIST_VALUES = ["Int", "Int", "Int", "String", "Label", "Item", "Image", "Nothing", "Box", "Box{Int}", "Integer", "Any", "Union{Int,String}", "Union{Label,Image}", "Vector{Int}"]

"The head of a random method that takes a list of values, such as `f(::Int...)`, or that has type parameters with a limit, such as `f(::T) where {T<:Union{Int,String}}`. Some have both."
function make_limited_head(random, name, _)
    while true
        takes_list, has_parameters = rand(random, [(true, false), (true, false), (false, true), (false, true), (true, true), (false, false)])
        types = [rand(random, has_parameters ? LIMITED_TYPES : LIST_VALUES) for _ in 1:rand(random, 1:2)]
        takes_list && rand(random, Bool) && push!(types, rand(random, LIST_VALUES))
        names = filter(name -> occursin(Regex("\\b$name\\b"), join(types, " ")), ["T", "S"])
        parameters = [string(name, rand(random, UNION_LIMITS)) for name in names]
        length(names) == 2 && rand(random, 1:4) == 1 && (parameters[2] = "S<:T")
        head = string(name, "(", join(("::" * type for type in types), ", "), takes_list ? "...)" : ")", isempty(parameters) ? "" : string(" where {", join(parameters, ","), "}"))
        reading = Compiler.read_definitions(string("function ", name_arguments(head), "\nend\n"), Compiler.make_program().names)
        isempty(reading.error_messages) && return head
    end
end

"""
The pairs of random methods where the compiler has a winner, and stock Julia has no winner or the other one. The second value is the count of the pairs with a winner. A pair that takes no
call together is not there.
"""
function compare_winners(random, count, make_head)
    program_module = define_in_julia(TYPE_DEFINITIONS)
    program = ask_about(TYPE_DEFINITIONS)
    differences, order_count = String[], 0
    for index in 1:count
        heads, methods, julia_signatures = define_random_methods!(program, program_module, random, "f$index", make_head)
        signatures = Compiler.list_compared_signatures(program, methods)
        for place in eachindex(heads), other in eachindex(heads)
            (place == other || typeintersect(julia_signatures[place], julia_signatures[other]) === Union{}) && continue
            Compiler.wins_against(program, signatures[place], signatures[other]) || continue
            order_count += 1
            Base.morespecific(julia_signatures[place], julia_signatures[other]) || push!(differences, "$(heads[place]) wins against $(heads[other]) in the compiler")
        end
    end
    return differences, order_count
end

"The types of the values of the random constructors that `make_list_constructor` writes. `T` is a type parameter that only a value names, and `K` one that the braces can name too."
const LIST_VALUE_TYPES = ["Any", "Any", "Int", "Real", "Item", "Label", "Box", "Box{Int}", "Vector", "Vector{Int}", "Union{Nothing,Int}", "T", "Vector{T}", "Box{T}", "K", "Vector{K}"]

"The head of a random constructor of the type `Slot` with both types in its braces, where the last value repeats in the half of the heads, such as `Slot{K,V}(::Box...) where {K,V}`."
function make_list_constructor(random, _, count)
    called = string("Slot{", rand(random, ["K,V", "K,V", "K,V", "K,V", "Int,V", "K,Int", "Int,String", "K,K", "Vector{K},V"]), "}")
    repeats = rand(random, Bool) ? "..." : ""
    types = [rand(random, LIST_VALUE_TYPES) for _ in 1:(isempty(repeats) ? count : rand(random, 1:count))]
    parameters = filter(name -> occursin(Regex("\\b$name\\b"), string(called, join(types, " "))), ["K", "V", "T"])
    head = string(called, "(", join(("::" * type for type in types), ", "), repeats, ")")
    return isempty(parameters) ? head : string(head, " where {", join(parameters, ","), "}")
end

const STRUCT_HEADS = ["{P}" => ["P"], "{P}" => ["P", "Int"], "{P}" => ["Vector{P}", "P"], "{P<:Item}" => ["P"], "{P<:Item}" => ["P", "String"], "{P,Q}" => ["P", "Q"],
                      "{P,Q<:Item}" => ["Q", "P"], "{P,Q<:Vector{P}}" => ["Q"]]
const BODY_TYPES = ["T", "T", "T", "T", "Int", "Label", "Vector{T}", "Box{T}", "Vector{<:T}"]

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
        made = rand(random, BODY_TYPES)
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
    counts = Dict("a method" => 0, "the default constructor" => 0, "no method" => 0, "no winner" => 0, "a winner only in Julia" => 0, "no answer of Julia" => 0)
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
        if !all(((line, head),) -> has_julia_answer(program_module, string('\n'^(line - 1), head, " = ", line)), collect(enumerate(functions)))
            counts["no answer of Julia"] += 1
            continue
        end
        get_method_count() == method_count + length(functions) || continue
        texts = [string("function ", name_arguments(head), "\nend\n") for head in functions]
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
            elseif !has_same_types(found_types, julia_types)
                push!(differences, "$call: the types are $julia_types, and not $found_types")
            end
        end
    end
    return differences, counts
end

# --------------------------------------------------------------------------------------------------------------- the types that the run makes

"The run process that also builds each type of the program that it finds, and that stops when its description or its name is not that of the compiler."
const get_type_check_runtime = OncePerProcess{String}() do
    path = joinpath(mktempdir(), "giulia")
    run(`sh $(joinpath(Giulia.RUNTIME_FOLDER, "compile.sh")) $path -DCHECK_MADE_TYPES`)
    return path
end

"Values with their types, for the type parameters of a general code. The selection finds no type for the parts of a tuple, so no value is one."
const PARAMETER_VALUES = ["3" => "Int", "\"a\"" => "String", "Label(1)" => "Label", "2.5" => "Float64", "UInt8(7)" => "UInt8", "true" => "Bool", "'a'" => "Char", "nothing" => "Nothing",
                          "[1]" => "Vector{Int}", "Any[1]" => "Vector{Any}", "Item[Label(1)]" => "Vector{Item}", "Box{Int}(3)" => "Box{Int}", "Box{Any}(3)" => "Box{Any}",
                          "Slot{Int,String}(1, \"a\")" => "Slot{Int,String}", "Tray(Label(2))" => "Tray", "[(1, \"a\")]" => "Vector{Tuple{Int,String}}",
                          "[(b = 1,)]" => "Vector{@NamedTuple{b::Int}}"]

"The text of a random type that can name the type parameters `T` and `S`."
function make_random_body_type(random, depth)
    choice = rand(random, 1:14)
    (depth <= 1 || choice <= 2) && return rand(random, ["T", "T", "S", "S", rand(random, PLAIN_TYPES)])
    choice == 3 && return string("Union{Nothing,", make_random_body_type(random, depth - 1), "}")
    choice == 4 && return string("Union{", make_random_body_type(random, depth - 1), ",", make_random_body_type(random, depth - 1), "}")
    choice == 5 && return string("Tuple{", join((make_random_body_type(random, depth - 1) for _ in 1:rand(random, 1:3)), ","), "}")
    if choice == 6
        # More than three equal parts at the end have a name of their own in Julia, and a part that repeats has one too.
        first_parts = [make_random_body_type(random, depth - 1) * "," for _ in 1:rand(random, 0:2)]
        part = make_random_body_type(random, depth - 1)
        return string("Tuple{", first_parts..., rand(random, Bool) ? "Vararg{$part}" : join(fill(part, rand(random, 3:5)), ","), "}")
    end
    choice == 7 && return make_random_named_type(() -> make_random_body_type(random, depth - 1), random)
    choice == 8 && return rand(random, ["ItemBox{T}", "ItemBox{<:T}", "ItemBox{S}"])
    name, count = rand(random, TYPE_COUNTS)
    parts = map(1:count) do _
        part = make_random_body_type(random, depth - 1)
        # A union with a type parameter is no limit.
        is_limit = rand(random, 1:4) == 1 && !(startswith(part, "Union{") && occursin(r"\b[TS]\b", part))
        return is_limit ? "<:" * part : part
    end
    return string(name, "{", join(parts, ","), "}")
end

"A struct whose fields have another order in memory than in the text, because the size of two of them depends on a type parameter."
const SORTED_STRUCT = """
    mutable struct Frame{T,S}
        value::T
        size::Int8
        pair::Tuple{S,Int8}
        next::Union{Nothing,Frame{T,S}}
        values::Vector{S}
        place::Int32
    end
    """

"""
Let the run process make random types that a program also names, and compare its description of each one with that of the compiler. Return the differences, and the number of the
types. A type that the compiler refuses, such as `ItemBox{Int}`, has no comparison.
"""
function compare_made_types(random, count)
    text = string(TYPE_DEFINITIONS, SORTED_STRUCT, "function hide(value::Any)::Any\n return value\nend\n")
    types = String[]
    for index in 1:count
        type = make_random_body_type(random, 4)
        rand(random, 1:4) == 1 && (type = "Frame{$type,$(make_random_body_type(random, 2))}")
        (value, name), (other, other_name) = rand(random, PARAMETER_VALUES, 2)
        push!(types, replace(type, r"\bT\b" => name, r"\bS\b" => other_name))
        text *= """
            function has_type_$index(value::Any)::Bool
                return value isa $(types[index])
            end
            function has_made_type_$index(first::T, second::S, value)::Bool where {T,S}
                return value isa $type
            end
            function run_$index(text::String)
                if has_type_$index(hide(1)) == has_made_type_$index(hide($value), hide($other), hide(1))
                    return "equal"
                end
                return "different"
            end
            """
    end
    refused = Set(parse(Int, match(r"_(\d+)\(", slot)[1]) for (slot, _, _) in find_errors(ask_about(text)))
    # The definitions with an error leave the program.
    kept = [index for index in 1:count if !(index in refused)]
    foreach(index -> text = replace(text, Regex("function (has_type|has_made_type|run)_$index\\((?:.|\\n)*?\\nend\\n") => ""), refused)
    results = run_calls(compile_program(text), ["run_$index" => "" for index in kept]; runtime_path = get_type_check_runtime())
    differences = ["$(types[index]): $(result.text)" for (index, result) in zip(kept, results) if result.text != "equal"]
    return differences, length(unique(types[kept]))
end

"The type of a field of the struct `name{T,S}`, which can name the type parameters, the struct itself behind an address or in a union, and the structs before it."
function make_random_field_type(random, name, owners, depth)
    choice = rand(random, 1:9)
    (depth <= 1 || choice <= 2) && return rand(random, ["T", "T", "S", "Int8", "Int", "Bool", "String", "Any"])
    choice == 3 && return "Vector{$(make_random_field_type(random, name, owners, depth - 1))}"
    choice == 4 && return rand(random, ["Union{Nothing,$name{T,S}}", "Vector{$name{T,S}}", "Vector{Union{Nothing,$name{S,T}}}"])
    choice == 5 && return "Union{Nothing,$(make_random_field_type(random, name, owners, depth - 1))}"
    # In Julia, a tuple with a union or `Any` as a part has no exact type.
    choice == 6 && return "Tuple{$(join((rand(random, ["T", "S", "Int8", "Int"]) for _ in 1:rand(random, 1:3)), ","))}"
    choice == 7 && return "@NamedTuple{a::Int8,b::$(make_random_field_type(random, name, owners, 1))}"
    return isempty(owners) ? "T" : "$(rand(random, owners)){$(rand(random, ["T,S", "S,T", "T,Int8", "Int,T"]))}"
end

"""
Let general codes make arrays without values of random structs that no text names with exact types, and structs with empty fields, and compare with stock Julia which elements
and fields are `nothing` and which have no value. Each type has `Nothing`, because a struct of numbers that nobody wrote has any bits in Julia. Return the differences, and the number of the calls.
"""
function compare_empty_values(random, count)
    definitions, owners, types = "", String[], String[]
    for index in 1:count
        name = "E$index"
        fields = [make_random_field_type(random, name, owners, 3) for _ in 1:rand(random, 1:4)]
        head = rand(random, 1:4) == 1 ? "mutable struct" : "struct"
        definitions *= "$head $name{T,S}\n$(join("    x$place::$type\n" for (place, type) in enumerate(fields)))end\n"
        push!(owners, name)
        append!(types, ["Union{Nothing,$name{T,S}}", "Union{Nothing,$(make_random_field_type(random, name, owners, 3))}"])
    end
    definitions *= "mutable struct Empty{T}\n    size::Int8\n    value::T\n    function Empty{T}() where {T}\n        return new{T}(1)\n    end\nend\n"
    definitions *= "function hide(value)::Any\n    return value\nend\n"
    calls = String[]
    for (index, type) in enumerate(types)
        definitions *= """
            function make_array_$index(first::T, second::S)::Any where {T,S}
                return Vector{$type}(undef, 2)
            end
            function make_field_$index(first::T, second::S)::Any where {T,S}
                return Empty{$type}()
            end
            """
        (first_value, _), (second_value, _) = rand(random, filter(pair -> !occursin(r"[A-Z]\w*[({\[]", pair[1]) || pair[1] == "Any[1]", PARAMETER_VALUES), 2)
        push!(calls, "string(make_array_$index(hide($first_value), hide($second_value))[2] === nothing)", "string(make_field_$index(hide($first_value), hide($second_value)).value === nothing)")
    end
    differences = find_call_differences(definitions, calls)
    return ["$(first(difference)) with $(types[cld(findfirst(==(first(difference)), calls), 2)]): $(last(difference))\n$definitions" for difference in differences], length(calls)
end

const VAL_ARGUMENT_TYPES = ["Val{:a}", "Val{:a}", "Val{:b}", "Val{1}", "Val{true}", "Val{K}", "Val{K}", "Val{K}", "Val{L}", "Val", "Val", "Union{Val{:a},Val{:b}}", "Union{Nothing,Val{:a}}",
                            "Union{Int,Val}", "Any", "Any", "Int", "Symbol"]
const VAL_VALUES = ["Val(:a)", "Val(:a)", "Val(:b)", "Val(:other)", "Val(1)", "Val(2)", "Val(true)", "Val(false)", "nothing", "1", "2", ":a"]

"The text of a value for an argument with the type `type`. One of four values is a random one, which can also fit."
function make_val_value(random, type)
    fitting = Dict("Val{:a}" => ["Val(:a)"], "Val{:b}" => ["Val(:b)"], "Val{1}" => ["Val(1)"], "Val{true}" => ["Val(true)"], "Union{Val{:a},Val{:b}}" => ["Val(:a)", "Val(:b)"],
                   "Union{Nothing,Val{:a}}" => ["nothing", "Val(:a)"], "Union{Int,Val}" => ["1", "Val(2)"], "Int" => ["1", "2"], "Symbol" => [":a"])
    return rand(random, rand(random, 1:4) == 1 ? VAL_VALUES : get(fitting, type, VAL_VALUES))
end

const FUNCTION_ARGUMENT_TYPES = ["typeof(double)", "typeof(double)", "typeof(half)", "typeof(+)", "typeof(<)", "typeof(length)", "Function", "Function", "Any", "Any", "Int", "K", "L",
                                 "Union{typeof(double),typeof(half)}", "Union{Nothing,typeof(double)}", "Union{Int,typeof(+)}", "Union{Int,Function}", "Vector{typeof(double)}", "Vector{K}",
                                 "Vector{<:Function}", "Type{typeof(double)}", "Type{K}"]
const FUNCTION_VALUES = ["double", "double", "half", "+", "-", "<", "<=", "length", "make_closure()", "nothing", "1", "Vector{typeof(double)}(undef, 0)", "Vector{typeof(half)}(undef, 0)", "Function[half]",
                         "typeof(double)", "typeof(half)", "Int"]

"The text of a value for an argument with the type `type`, which can be the type of a function. One of four values is a random one, which can also fit."
function make_function_value(random, type)
    fitting = Dict("Union{typeof(double),typeof(half)}" => ["double", "half"], "Union{Nothing,typeof(double)}" => ["nothing", "double"], "Union{Int,typeof(+)}" => ["1", "+"], "Int" => ["1"],
                   "Vector{typeof(double)}" => ["Vector{typeof(double)}(undef, 0)"], "Type{typeof(double)}" => ["typeof(double)"],
                   ("typeof($name)" => [name] for name in ("double", "half", "+", "<", "length"))...)
    return rand(random, rand(random, 1:4) == 1 ? FUNCTION_VALUES : get(fitting, type, FUNCTION_VALUES))
end

"The random calls with functions as values that select another method than in stock Julia, for methods that name the type of a function."
compare_function_selections(random, count) =
    compare_value_selections(random, count, """
        function double(value)
            return 2 * value
        end
        function half(value)
            return div(value, 2)
        end
        function make_closure()::Any
            return value -> value
        end
        """, FUNCTION_ARGUMENT_TYPES, make_function_value)

"The random calls with values `Val(x)` that select another method than in stock Julia, or that give another value for the `K` of `::Val{K}`."
compare_val_selections(random, count) = compare_value_selections(random, count, "", VAL_ARGUMENT_TYPES, make_val_value; show_parameter = identity)

const TUPLE_ARGUMENT_TYPES = ["Tuple{Int,Any}", "Tuple{Any,Int}", "Tuple{Nothing,Any}", "Tuple{Int,Int}", "Tuple{String,Int}", "Tuple{Real,Any}", "Tuple{K,Int}", "Tuple{K,K}", "Tuple{K,L}", "Tuple",
                              "Tuple{}", "Tuple{Vararg{Int}}", "Tuple{Int,Vararg{Any}}", "Tuple{K,Vararg{K}}", "Tuple{Tuple{Int,K},Any}", "Tuple{Tuple,Int}", "Tuple{Vector{K},K}", "@NamedTuple{a::Int}",
                              "@NamedTuple{a::K}", "@NamedTuple{a::Tuple{K,Int}}", "NamedTuple", "Any", "Any", "Int", "K", "L", "Vector{Tuple{Int,K}}", "Union{Nothing,Tuple{Int,Int}}",
                              "Union{String,Tuple{Int,Any}}"]
const TUPLE_VALUES = ["(1, 2)", "(3, 4)", "(1, \"a\")", "(\"a\", 1)", "(\"a\", \"b\")", "(nothing, 1)", "(2.5, 1)", "()", "(1,)", "(1, 2, 3)", "((1, 2), 3)", "((1, \"a\"), 3)", "((1, 2), (1, 2))",
                      "([1], 2)", "([1], \"a\")", "(a = 1,)", "(a = \"b\",)", "(b = 1,)", "(a = (1, 2),)", "[(1, 2)]", "[(1, \"a\")]", "nothing", "5", "\"a\"", "(hide(1), 2)", "(1, hide(\"a\"))",
                      "(a = hide(1),)"]

"The random calls with tuples whose types only the run knows that select another method than in stock Julia, or that give another type for a type parameter."
function compare_open_tuple_selections(random, count)
    program_module = Module()
    Core.eval(program_module, :(hide(value) = value))
    fits(value, type) = Core.eval(program_module, Meta.parse("$value isa ($type where {K,L})"))
    fitting = Dict(type => filter(value -> fits(value, type), TUPLE_VALUES) for type in TUPLE_ARGUMENT_TYPES)
    make_value(random, type) = rand(random, rand(random, 1:4) == 1 ? TUPLE_VALUES : fitting[type])
    # A limit can name a tuple type, and also the type parameter before it.
    function make_limit(random, name, names)
        rand(random, 1:3) != 1 && return ""
        return rand(random, name == "L" && "K" in names ? ["<:K", "<:K", "<:Tuple{K,Int}", "<:Tuple{Any,K}"] : ["<:Tuple{Int,Any}", "<:Tuple", "<:Union{Nothing,Tuple{Int,Int}}", "<:Real"])
    end
    definitions = "function show_type(type)\n return string(type)\nend\n"
    return compare_value_selections(random, count, definitions, TUPLE_ARGUMENT_TYPES, make_value; show_parameter = name -> "show_type($name)", make_limit)
end

"""
The random calls that select another method than in stock Julia, for methods with arguments of the types `argument_types` and calls with the values of `make_value`. The compiler or only the
run knows a value and its type. Unless it is `nothing`, `show_parameter` gives the expression for the text of a type parameter, and a method also gives the values of its type parameters `K` and
`L`. `make_limit` gives the text of the limit of a type parameter, such as `<:K`. The other value has the counts of the calls, of those that the compiler refuses because it finds no winner, of those where the run ends for this reason, of those where it ends because a
type parameter has the type of a tuple in a tuple, and of those where only the order of the members in the print of a union differs.
"""
function compare_value_selections(random, count, definitions, argument_types, make_value; show_parameter = nothing, make_limit = (random, name, names) -> "")
    program_module = Module()
    Core.eval(program_module, Meta.parseall(definitions))
    text = "function hide(value::Any)::Any\n return value\nend\n" * definitions
    run_texts = String[]
    for number in 1:count
        name, argument_count = "f$number", rand(random, 1:3)
        lists = unique([rand(random, argument_types, argument_count) for _ in 1:rand(random, 1:5)])
        parameters = [filter(parameter -> any(contains(Regex("\\b$parameter\\b")), types), ["K", "L"]) for types in lists]
        heads = [string(name, "(", join(("a$place::$type" for (place, type) in enumerate(types)), ", "), ")", isempty(names) ? "" : " where {$(join((name * make_limit(random, name, names) for name in names), ","))}")
                 for (types, names) in zip(lists, parameters)]
        foreach(head -> Core.eval(program_module, Meta.parse("$head = 1")), heads)
        # Two texts of one method, such as `f(::Val{K})` and `f(::Val{L})`, are no test of the selection.
        length(methods(Core.eval(program_module, Symbol(name)))) == length(heads) || continue
        for (place, (head, names)) in enumerate(zip(heads, parameters))
            text *= "function $head\n return string($(join([place; show_parameter === nothing ? [] : show_parameter.(names)], ", \" \", ")))\nend\n"
        end
        for _ in 1:8
            values = [make_value(random, type) for type in rand(random, lists)]
            argument_count > 1 && rand(random, 1:4) == 1 && (values[end] = values[1])
            arguments = [rand(random, 1:3) == 1 ? value : startswith(value, "Val") && rand(random, 1:3) == 1 ? "Val(hide($(value[5:(end - 1)])))" : "hide($value)" for value in values]
            push!(run_texts, """
                function run_$(length(run_texts) + 1)(text::String)
                    try
                        return $name($(join(arguments, ", ")))
                    catch exception
                        if exception isa MethodError
                            return "no method"
                        end
                        return "another"
                    end
                end
                """)
        end
    end
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(string(text, run_texts...))))
    unknown = filter(message -> !contains(message, "there is no ") && !contains(message, "none of them accepts fewer types"), collect(values(refused)))
    isempty(unknown) || error(join(first(unknown, 5), "\n"))
    counts = Dict("a call" => length(run_texts), "no winner" => 0, "no winner in the run" => 0, "a tuple in a tuple" => 0, "another order of a union" => 0)
    differences = String[]
    runs = [index for index in eachindex(run_texts) if !haskey(refused, "run_$index(String)")]
    program_module = define_in_julia(string(text, run_texts...))
    get_program_text(index) = (name = match(r"f\d+(?=\()", run_texts[index]).match; string(join(eachmatch(Regex("$name\\(.*"), text) .|> found -> found.match, "; "), " with ", match(r"return (f.*)", run_texts[index])[1]))
    for index in setdiff(eachindex(run_texts), runs)
        message = refused["run_$index(String)"]
        if contains(message, "there is no ")
            expected = Core.eval(program_module, :($(Symbol("run_$index"))("")))
            expected == "no method" || push!(differences, "$(get_program_text(index)): Julia gives $expected, and the compiler $message")
        else
            counts["no winner"] += 1
        end
    end
    for ((name, _), (_, expected, _), result) in find_differences(string(text, run_texts[runs]...), ["run_$index" => "" for index in runs])
        if is_no_winner(result.text)
            counts["no winner in the run"] += 1
        elseif startswith(result.text, "a type parameter as a type, when its value is a tuple in the place of an open type,")
            counts["a tuple in a tuple"] += 1
        elseif contains(expected, "Union{") && sort(collect(expected)) == sort(collect(result.text))
            counts["another order of a union"] += 1
        else
            push!(differences, "$(get_program_text(parse(Int, chopprefix(name, "run_")))): Julia gives $expected, and the run $(result.text)")
        end
    end
    return differences, counts
end

const CALLED_FIELDS = ["Int", "Float64", "Any", "String", "Union{Nothing,Int}", "P", "Vector{P}"]
const CALLED_ARGUMENTS = ["Int", "Float64", "Any", "Any", "String", "Real", "Union{Nothing,Int}", "K", "K", "Vector{K}", "Vector"]
const CALLED_VALUES = ["1", "2", "3.0", "2.5", "\"a\"", "nothing", "[1]", "[\"a\"]", "[2.5]"]

"The functions that call a type, which a variable or a type parameter holds."
const TYPE_CALLS = """
    function call_type(type, values...)
        return type(values...)
    end
    function call_type(type, a)
        return type(a)
    end
    function call_type(type, a, b)
        return type(a, b)
    end
    function call_with_list(type, values)
        return type(values...)
    end
    function call_parameter(::Type{T}, a) where {T}
        return T(a)
    end
    function call_parameter(::Type{T}, a, b) where {T}
        return T(a, b)
    end
    function call_parameter(::Type{T}, a, b, c) where {T}
        return T(a, b, c)
    end
    function call_filled(kind, value, values...)
        return kind{typeof(value)}(value, values...)
    end
    """

"The types of values without their type parameters. Two methods whose types are equal then can have the same signature."
forget_parameters(types) = replace.(types, r"\{[KP]\}" => "", r"^[KP]$" => "Any")

"""
A struct with random fields and random constructors, as texts of definitions. A constructor in the struct makes a value from some of its arguments, and each other constructor gives a text with
its place, and whether its type parameters are `Int` or `String`. None of these has the types of the fields, because Giulia gives this place to the constructor in the struct.
"""
function make_called_struct(random, name)
    fields = rand(random, CALLED_FIELDS, rand(random, 1:3))
    has_parameter = any(contains("P"), fields)
    braces = has_parameter ? "{P}" : ""
    text = string("struct ", name, braces, "\n", (("    field$place::$field\n" for (place, field) in pairs(fields))...))
    if rand(random, 1:4) == 1
        arguments = ["a$place" for place in 1:rand(random, 1:3)]
        made = join(rand(random, arguments, length(fields)), ", ")
        text *= string("    function ", name, braces, "(", join(arguments, ", "), ")", has_parameter ? " where {P}" : "", "\n        return new", braces, "(", made, ")\n    end\n")
    end
    constructors = map(1:rand(random, 0:3)) do place
        types = rand(random, CALLED_ARGUMENTS, rand(random, 1:3))
        while forget_parameters(types) == forget_parameters(fields)
            types = rand(random, CALLED_ARGUMENTS, rand(random, 1:3))
        end
        filled = has_parameter && rand(random, 1:3) == 1 ? rand(random, ["{Int}", "{P}", "{P}", "{Any}"]) : ""
        names = [filled == "{P}" ? ["P"] : []; any(contains("K"), types) ? ["K"] : []]
        shown = join(["\"constructor $place\""; ["$name === Int, $name === String" for name in names]], ", \" \", ")
        string("function ", name, filled, "(", join(("a$index::$type" for (index, type) in pairs(types)), ", "), ")", isempty(names) ? "" : " where {$(join(names, ","))}", "\n    return string(", shown, ")\nend\n")
    end
    called = has_parameter ? [name, name, "$name{Int}", "$name{Any}", "$name{Float64}", "$name{String}"] : [name]
    return [string(text, "end\n"); constructors], length(fields), called, has_parameter
end

const PARTIAL_FIELDS = ["Int", "Any", "P", "P", "Q", "Q", "R", "Vector{P}"]

"""
A struct with 2 or 3 type parameters and random constructors, as texts of definitions, and the names of its types: with all types in braces, with only the first ones, and without braces. A type parameter
can have a limit. A constructor in the struct gives the first types and finds the other ones from its arguments. Each other constructor gives a text with its place and the types in its braces.
"""
function make_partial_struct(random, name)
    parameters = ["P", "Q", "R"][1:rand(random, 2:3)]
    fields = [parameters; rand(random, filter(field -> field != "R" || "R" in parameters, PARTIAL_FIELDS), rand(random, 0:3 - length(parameters)))]
    limits = [rand(random, 1:5) == 1 ? "<:Real" : "" for _ in parameters]
    write_limits(count) = join(parameters[1:count] .* limits[1:count], ", ")
    text = string("struct ", name, "{", write_limits(length(parameters)), "}\n", (("    field$place::$field\n" for (place, field) in pairs(fields))...))
    if rand(random, 1:3) == 1
        given = rand(random, 1:length(parameters))
        arguments = ["a$place" for place in 1:rand(random, 1:length(fields))]
        types = [parameters[1:given]; ["typeof($(rand(random, arguments)))" for _ in given + 1:length(parameters)]]
        made = join(rand(random, arguments, length(fields)), ", ")
        text *= string("    function ", name, "{", join(parameters[1:given], ", "), "}(", join(arguments, ", "), ") where {", write_limits(given), "}\n        return new{", join(types, ", "), "}(", made, ")\n    end\n")
    end
    constructors = map(1:rand(random, 1:4)) do place
        types = rand(random, CALLED_ARGUMENTS, rand(random, 1:3))
        while length(types) == length(fields)
            types = rand(random, CALLED_ARGUMENTS, rand(random, 1:3))
        end
        given = rand(random, 0:length(parameters))
        braces = [rand(random, 1:3) == 1 ? "Int" : parameter for parameter in parameters[1:given]]
        names = [filter(!=("Int"), braces); any(contains("K"), types) ? ["K"] : []]
        shown = join(["\"constructor $place\""; ["$name === Int, $name === String" for name in names]], ", \" \", ")
        written = [string(name, name == "K" ? "" : limits[findfirst(==(name), parameters)]) for name in names]
        string("function ", name, given == 0 ? "" : "{$(join(braces, ", "))}", "(", join(("a$index::$type" for (index, type) in pairs(types)), ", "), ")", isempty(names) ? "" : " where {$(join(written, ", "))}",
               "\n    return string(", shown, ")\nend\n")
    end
    called = map(1:6) do _
        count = rand(random, 0:length(parameters))
        # A type outside of a limit is an error of the text in Giulia.
        types = [rand(random, limit == "" ? ["Int", "Any", "Float64", "String"] : ["Int", "Float64", "Real"]) for limit in limits[1:count]]
        count == 0 ? name : string(name, "{", join(types, ", "), "}")
    end
    return [string(text, "end\n"); constructors], length(fields), called, false
end

"The same struct, and each called type has types in its braces that only the run knows."
function make_run_struct(random, name)
    definitions, field_count, types, is_filled = make_partial_struct(random, name)
    hide_types(called) = replace(called, r"\{(.*)\}" => braces -> string("{", join(("hide($type)" for type in split(braces[2:end - 1], ", ")), ", "), "}"))
    return definitions, field_count, hide_types.(types), is_filled
end

# ------------------------------------------------------------------------------------------------------------------------ a type with parts that only the run knows

const RUN_PART_LIBRARY = CALL_LIBRARY * read_groups("matrix.gl", "cartesian.gl", "flags.gl", "generator.gl", "fold.gl", "iterator.gl")

const RUN_PART_TYPES = """
    struct Filled{T}
        value::T
    end
    function hide(value::Any)::Any
        return value
    end
    """

# The inner parts: most of them are types that only the run knows, beside the same type in the text.
const RUN_PARTS = ["typeof(hide(1))" => "Int", "typeof(hide(\"a\"))" => "String", "typeof(hide(nothing))" => "Nothing", "eltype(hide([2.5]))" => "Float64", "typeof(hide(Filled('a')))" => "Filled{Char}", "Int" => "Int", "Any" => "Any"]

const RUN_PART_VALUES = ["nothing", "1", "(1,)", "(1, \"a\")", "(\"a\", nothing)", "()", "[1]", "Any[1]", "Filled(1)", "Filled('a')"]

"The text of a random type with parts that only the run knows, and the type with each part in the text."
function make_type_with_run_parts(random, depth)
    (depth == 0 || rand(random, 1:4) == 1) && return rand(random, RUN_PARTS)
    parts = [make_type_with_run_parts(random, depth - 1) for _ in 1:rand(random, 1:3)]
    write_type(name, take, parts) = string(name, "{", join(map(take, parts), ","), "}")
    form = rand(random, 1:7)
    form == 1 && return write_type("Vector", first, parts[1:1]) => write_type("Vector", last, parts[1:1])
    form == 2 && return write_type("Filled", first, parts[1:1]) => write_type("Filled", last, parts[1:1])
    if form <= 4
        # Only the first member can be a tuple type, because the text of a union can not have a member below another one.
        parts = [parts[1]; rand(random, RUN_PARTS, length(parts) - 1)]
        return write_type("Union", first, parts) => write_type("Union", last, parts)
    end
    if form == 5
        parts[end] = "Vararg{$(first(parts[end]))}" => "Vararg{$(last(parts[end]))}"
    end
    return write_type("Tuple", first, parts) => write_type("Tuple", last, parts)
end

"""
The random types with parts that only the run knows that are another type than the one with each part in the text, or that take other values than in stock Julia. The text of a type is no part of the
comparison, because Julia prints the members of a union in an order of its own. The other value has the counts of the types, and of those where the run ends with a message.
"""
function compare_types_with_run_parts(random, count)
    bodies = map(1:count) do _
        made, written = make_type_with_run_parts(random, 3)
        """
        made = $made
        list = Vector{$made}()
        room = Vector{$made}(undef, 2)
        return string(made === $written, " ", made == $written, " ", typeof(list) === Vector{$written}, " ", length(list), " ", typeof(room) === typeof(list), " ", $(join(("hide($value) isa made" for value in RUN_PART_VALUES), ", \" \", ")))"""
    end
    found = compare_compiled_bodies(RUN_PART_LIBRARY, RUN_PART_TYPES, bodies, true, "", identity)
    is_stop((_, (_, outcome, text))) = outcome == Giulia.stopped && contains(text, "is not in the language yet")
    return map(string, filter(!is_stop, found)), Dict("a type" => count, "a stop" => Base.count(is_stop, found))
end

"""
The random calls of a type that only the run knows that give another value than in stock Julia. A variable or a type parameter holds the type, and the values stand in the text or in a list. The
other value has the counts of the calls, of those where the run finds no winner, and of those with a value for a field that Giulia does not change for the call by the name either.
`make_struct` gives the definitions of a struct, the count of its fields, the types to call, and whether one type in braces fills the name.
"""
function compare_called_types(random, count; make_struct = make_called_struct)
    program_module = Module()
    text = "function hide(value::Any)::Any\n return value\nend\n" * TYPE_CALLS
    run_texts, shown_texts = String[], String[]
    for number in 1:count
        name = "Called$number"
        definitions, field_count, types, is_filled = make_struct(random, name)
        Core.eval(program_module, Meta.parseall(definitions[1]))
        # Two definitions of one method, also of a default constructor, are no test of the selection.
        count_methods() = length(Base._methods_by_ftype(Tuple{Type{<:Core.eval(program_module, Symbol(name))},Vararg}, -1, Base.get_world_counter()))
        method_count = count_methods()
        foreach(definition -> Core.eval(program_module, Meta.parseall(definition)), definitions[2:end])
        count_methods() == method_count + length(definitions) - 1 || continue
        text *= join(definitions)
        for _ in 1:8
            values = rand(random, CALLED_VALUES, rand(random, 1:4) == 1 ? rand(random, 1:3) : field_count)
            values = [rand(random, Bool) ? value : "hide($value)" for value in values]
            called = length(types) > 1 ? rand(random, types) : name
            called = rand(random, Bool) ? called : "hide($called)"
            list = join(values, ", ")
            call = rand(random, ["call_type($called, $list)", "call_type($called, $list)", "call_with_list($called, Any[$list])", "call_with_list($called, ($list,))", "call_parameter($called, $list)"])
            is_filled && rand(random, 1:5) == 1 && (call = "call_filled(hide($name), $list)")
            push!(shown_texts, string(replace(join(definitions, "; "), "\n" => " "), " with ", call))
            push!(run_texts, """
                function run_$(length(run_texts) + 1)(text::String)
                    try
                        return repr(hide($call))
                    catch exception
                        if exception isa MethodError
                            return "no method"
                        elseif exception isa InexactError
                            return "inexact"
                        end
                        return "another"
                    end
                end
                """)
        end
    end
    program_text = string(text, run_texts...)
    errors = find_errors(ask_about(program_text))
    isempty(errors) || error(join((string(slot, ": ", message) for (slot, _, message) in first(errors, 5)), "\n"))
    counts = Dict("a call" => length(run_texts), "no winner in the run" => 0, "a change of a value" => 0)
    differences = String[]
    for ((name, _), (_, expected, _), result) in find_differences(program_text, ["run_$index" => "" for index in eachindex(run_texts)])
        # A code for one type can say already that no constructor takes the values.
        expected == "no method" && startswith(result.text, "there is no ") && continue
        if is_no_winner(result.text)
            counts["no winner in the run"] += 1
        elseif startswith(result.text, "Giulia does not change a value of ")
            counts["a change of a value"] += 1
        else
            push!(differences, "$(shown_texts[parse(Int, chopprefix(name, "run_"))]): Julia gives $expected, and the run $(result.text)")
        end
    end
    return differences, counts
end

const PART_TYPES = ["T", "T", "T", "S", "S", "Any", "Int", "String", "Real", "Nothing", "Item", "Label", "Holder", "Holder{T}", "Holder{S}", "Holder{Int}", "Box{T}"]
const NEAR_VALUES = Dict("Int" => ["1"], "String" => ["\"a\""], "Real" => ["1", "2.5"], "Nothing" => ["nothing"], "Item" => ["Label(1)", "Image(\"b\")"], "Label" => ["Label(1)"],
                         "Holder" => ["Box(1)", "Tray(Label(2))"])

"The text of the type of an argument that often has a tuple with names, with at most `depth` types inside each other."
function make_tuple_argument_type(random, depth)
    choice = rand(random, 1:20)
    (depth == 0 || choice <= 8) && return rand(random, PART_TYPES)
    make_part() = make_tuple_argument_type(random, depth - 1)
    choice <= 14 && return make_random_named_type(make_part, random)
    choice <= 16 && return string("Tuple{", make_part(), ",", make_part(), "}")
    choice <= 19 && return string(rand(random, ["Vector{", "Box{", "Vector{<:", "Box{<:"]), make_part(), "}")
    return string("Union{Nothing,", make_part(), "}")
end

"The text of a value whose type is near the type `text` of an argument, so that many calls fit. The value `(a = 1,)` is near `@NamedTuple{a::Any}`, and it does not fit."
function make_near_value(random, text)
    rand(random, 1:8) == 1 && (text = rand(random, ["Int", "String", "Label", "@NamedTuple{a::Int}", "Tuple{Int,Int}"]))
    text = chopprefix(text, "<:")
    if startswith(text, "@NamedTuple{")
        parts = [split(part, "::"; limit = 2) for part in split_parts(text[13:(end - 1)])]
        return string("(", join((string(name, " = ", make_near_value(random, type), ",") for (name, type) in parts), " "), ")")
    end
    place = findfirst('{', text)
    place === nothing && return rand(random, get(NEAR_VALUES, text, ["1", "\"a\"", "Label(1)", "2.5"]))
    name, parts = text[1:(place - 1)], split_parts(text[(place + 1):(end - 1)])
    name == "Union" && return rand(random, 1:5) == 1 ? "nothing" : make_near_value(random, last(parts))
    values = join((make_near_value(random, part) for part in parts), ", ")
    return name == "Tuple" ? "($values)" : name == "Vector" ? "[$values]" : "Box($values)"
end

"""
The random calls with a tuple with names for which the run selects another method than stock Julia. The compiler knows the type of the tuple, and only the run knows the type of the other
argument. One method has type parameters in the type of the tuple, and most of them stand beside a method that takes each value. The other value has the counts of the calls and of
those that the compiler refuses.
"""
function compare_tuple_selections(random, count)
    definitions = string(TYPE_DEFINITIONS, "function hide(value::Any)::Any\n return value\nend\n")
    calls = String[]
    for number in 1:count
        type = ""
        # The language has no tuple with an open part as a part of a tuple with names yet, and it refuses the limit `<:Union{Nothing,T}`.
        while !contains(type, "@NamedTuple") || !contains(type, r"\b[TS]\b") || contains(type, r"@NamedTuple.*\bTuple\{|<:Union\{[^{}]*\b[TS]\}")
            type = make_tuple_argument_type(random, 3)
        end
        names = filter(name -> contains(type, Regex("\\b$name\\b")), ["T", "S"])
        definitions *= "function f$number(a1::Int, a2::$type) where {$(join(names, ","))}\n return \"own\"\nend\n"
        rand(random, 1:4) == 1 || (definitions *= "function f$number(a1, a2)\n return \"each\"\nend\n")
        append!(calls, unique("f$number(hide(1), $(make_near_value(random, type)))" for _ in 1:8))
    end
    text, _ = make_call_program(definitions, calls)
    refused = Dict(slot => message for (slot, _, message) in find_errors(ask_about(text)))
    unknown = filter(message -> !contains(message, "there is no "), collect(values(refused)))
    isempty(unknown) || error(join(first(unknown, 5), "\n"))
    program_module = define_in_julia(text)
    differences = String[]
    get_program_text(call) = string(join((found.match for found in eachmatch(Regex("\\b$(match(r"^f\d+", call).match)\\(a1.*"), definitions)), "; "), " with ", call)
    taken = [index for index in eachindex(calls) if !haskey(refused, "run_$index(String)")]
    for index in setdiff(eachindex(calls), taken)
        expected = Core.eval(program_module, :($(Symbol("run_$index"))("")))
        expected == "no method" || push!(differences, "$(get_program_text(calls[index])): Julia gives $expected, and the compiler $(refused["run_$index(String)"])")
    end
    text, runs = make_call_program(definitions, calls[taken])
    for ((name, _), (_, expected, _), result) in find_differences(text, runs)
        push!(differences, "$(get_program_text(calls[taken[parse(Int, chopprefix(name, "run_"))]])): Julia gives $expected, and the run $(result.text)")
    end
    return differences, Dict("a call" => length(calls), "refused" => length(calls) - length(taken))
end

"The `::` before the type of an argument, and not one in the type of a tuple with names."
const ARGUMENT_SIGN = r"(?<=[(]|, )::"
count_arguments(head) = count(ARGUMENT_SIGN, head)

"The head of a method with a name for each argument."
function name_arguments(head)
    number = 0
    return replace(head, ARGUMENT_SIGN => _ -> string("a", number += 1, "::"))
end

function ask_answer(program, kind, slot)
    Compiler.find_answer!(program, Compiler.get_question!(program, kind, slot))
    return Compiler.ask(program, kind, slot)
end

"""
Compare each rule for some random cases: `count` structs with constructors, and more of the others, in the relation of their times. Print each difference.
"""
function compare_type_parameters(random, count)
    type_differences = compare_random_types(random, 10count)
    selection_differences, selections = compare_random_selections(random, 2count)
    equal_differences, equal_count = compare_equal_methods(random, 2count)
    made_differences, made = compare_random_constructors(random, count)
    test_differences = compare_random_tests(random, count, count)
    run_differences, run_selections = compare_run_selections(random, count ÷ 5)
    value_differences, _ = compare_random_selections(random, count; takes_types = true)
    run_value_differences, run_values = compare_run_selections(random, count ÷ 5; takes_types = true)
    run_type_differences, run_types = compare_made_types(random, count ÷ 3)
    empty_differences, empty_count = compare_empty_values(random, count ÷ 15)
    sure_differences, sure_count, _ = compare_sure_losses(random, count)
    apart_differences, _, apart_count, _ = compare_apart_methods(random, count)
    val_differences, val_counts = compare_val_selections(random, count ÷ 3)
    function_differences, function_counts = compare_function_selections(random, count ÷ 3)
    number_differences, number_counts = compare_number_parameters(random, count ÷ 15)
    tuple_differences, tuple_counts = compare_tuple_selections(random, count ÷ 5)
    open_tuple_differences, open_tuple_counts = compare_open_tuple_selections(random, count ÷ 3)
    lost_tuple_differences, _ = compare_sure_losses(random, count ÷ 3; make_head = make_tuple_head)
    union_differences, union_count = compare_winners(random, count ÷ 3, make_open_union_head)
    lost_union_differences, _ = compare_sure_losses(random, count ÷ 3; make_head = make_open_union_head)
    called_differences, called_counts = compare_called_types(random, count ÷ 3)
    differences = unique([type_differences; selection_differences; equal_differences; made_differences; test_differences; run_differences; value_differences; run_value_differences;
                          run_type_differences; empty_differences; sure_differences; apart_differences; val_differences; function_differences;
                          number_differences; tuple_differences; open_tuple_differences; lost_tuple_differences; union_differences; lost_union_differences; called_differences])
    foreach(println, differences)
    return (; different = length(differences), types = 10count, tested = count * count, selected = selections["a method"], refused = selections["no method"] + selections["no winner"],
            no_winner = selections["a winner only in Julia"] + made["a winner only in Julia"], equal = equal_count, made = made["a method"],
            made_by_default = made["the default constructor"], without_julia = made["no answer of Julia"], selected_in_run = run_selections["a call"],
            types_selected_in_run = run_values["a call"], made_in_run = run_types, empty_values = empty_count, sure_without_winner = sure_count, apart = apart_count, calls_with_val = val_counts["a call"],
            calls_with_function = function_counts["a call"], calls_with_number = number_counts["calls"], calls_with_tuple = tuple_counts["a call"] - tuple_counts["refused"],
            calls_with_open_tuple = open_tuple_counts["a call"], calls_of_types = called_counts["a call"], won_by_unions = union_count)
end
