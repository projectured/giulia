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

const PLAIN_TYPES = ["Int", "String", "Any", "Nothing", "Item", "Label", "Image", "Tray"]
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
        rand(random, Bool) && (other_text = replace(text, r"Int|Label|String" => "Any", count = 1))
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
