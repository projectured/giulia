# The types that a general code makes when the program runs, and the values of these types: `Box{T}(value)`, `T[]`, `new{T}(value)` and `value isa Vector{T}`. Each call is compared with stock
# Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText")

using Random: Xoshiro, shuffle

# A general code makes values of types that name its type parameters, and tests values for such types. The text of a value has the name of its type.
const NAMED_TYPES = ["Int", "Float64", "String", "Nothing", "Bool", "Char", "Symbol", "UInt8", "Float32", "Int8", "Label", "Tag", "Vector{Int}", "Vector{Float64}", "Vector{Any}", "Vector{Item}",
                     "Vector{Label}", "Box{Int}", "Box{Any}", "Box{Union{Nothing,Int}}", "Cell{Int}", "Tuple{Int,Int}", "Tuple{Int,String}", "@NamedTuple{first::Int,second::String}", "Empty{Int}"]

"A function that names the type of a value by a comparison with each type of a list. It has no type parameter, so its code is exact."
const NAME_TYPE = let types = unique([NAMED_TYPES; ["$name{$type}" for type in NAMED_TYPES for name in ("Vector", "Box", "Cell", "Empty", "Vector{Vector", "Box{Vector")]])
    types = [type * "}"^(count('{', type) - count('}', type)) for type in types]
    append!(types, ["Items{Label}", "Items{Tag}", "Items{Item}", "Nested{Int,String}", "Nested{Label,Vector{Int}}", "Cell{Union{Int,String}}"])
    string("function name_type(value::Any)::String\n", ("    if typeof(value) === $type\n        return \"$type\"\n    end\n" for type in types)..., "    return \"another type\"\nend\n")
end

"A method for each type that `string` takes."
const SHOW_PLAIN = join("function show_content(value::$type)::String\n    return string(value)\nend\n" for type in NAMED_TYPES[1:10])

const SHOWN_TYPES = NAME_TYPE * SHOW_PLAIN * """
    abstract type Item end
    struct Label <: Item
        size::Int
    end
    struct Tag <: Item
        text::String
    end
    abstract type AbstractBox{T} end
    struct Box{T} <: AbstractBox{T}
        value::T
    end
    mutable struct Cell{T}
        value::T
        size::Int
    end
    struct Items{T<:Item}
        values::Vector{T}
        last::Union{Nothing,T}
    end
    struct Empty{T}
    end
    struct Nested{T,S}
        box::Box{T}
        cell::Cell{Vector{S}}
        other::Union{Nothing,AbstractBox{S}}
    end
    function hide(value::Any)::Any
        return value
    end
    function show_value(value::Any)::String
        if value isa Tuple{Any,Any}
            return "a tuple; "
        elseif value isa NamedTuple
            return "a tuple with names; "
        end
        return string(name_type(value), " ", show_content(value), "; ")
    end
    function show_content(label::Label)::String
        return string(label.size)
    end
    function show_content(tag::Tag)::String
        return tag.text
    end
    function show_content(values::Vector)::String
        text = ""
        for value in values
            text = string(text, show_value(value))
        end
        return string("[", text, "]")
    end
    function show_content(box::Box)::String
        return string("(", show_value(box.value), ")")
    end
    function show_content(cell::Cell)::String
        return string("(", show_value(cell.value), cell.size, ")")
    end
    function show_content(items::Items)::String
        return string("(", show_value(items.values), show_value(items.last), ")")
    end
    function show_content(nested::Nested)::String
        return string("(", show_value(nested.box), show_value(nested.cell), show_value(nested.other), ")")
    end
    function show_content(value::Any)::String
        return ""
    end
    """

const MADE_TYPES = SHOWN_TYPES * """
    function make_empty(value::T, other) where {T}
        return string(show_value(T[]), show_value(Vector{T}[]))
    end
    function make_array(value::T, other) where {T}
        items = T[value, value]
        push!(items, value)
        return string(show_value(items), show_value([items, T[]]))
    end
    function make_undefined(value::T, other) where {T}
        items = Vector{T}(undef, 2)
        items[1] = value
        items[2] = value
        return string(show_value(items), length(Vector{Box{T}}(undef, 3)))
    end
    function collect_two(value::T, other) where {T}
        return show_value(T[value, other])
    end
    function collect_own(value::T, other::S) where {T,S}
        values = [value, other]
        push!(values, other)
        return string(show_value([value]), show_value(values), show_value([[value], [value, value]]))
    end
    function make_box(value::T, other) where {T}
        box = Box{T}(value)
        return string(show_value(box), show_value(Box{Vector{T}}(T[value])), show_value(Box{Union{Nothing,T}}(nothing)), show_value(Box{Any}(box)), show_value(Empty{T}()))
    end
    function make_other_box(value::T, other) where {T}
        return show_value(Box{T}(other))
    end
    function make_cell(value::T, other::S) where {T,S}
        cell = Cell{Union{T,S}}(value, 3)
        text = show_value(cell)
        cell.value = other
        cell.size = 4
        return string(text, show_value(cell))
    end
    function make_nested(value::T, other::S) where {T,S}
        return string(show_value(Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[other], 1), Box{S}(other))), show_value(Nested{S,T}(Box{S}(other), Cell{Vector{T}}(T[], 1), nothing)))
    end
    function make_items(value::T, other) where {T<:Item}
        return string(show_value(Items{T}(T[value], value)), show_value(Items{T}(T[], nothing)), show_value(Items{Item}(Item[value], nothing)))
    end
    function make_items(value, other)
        return "no item"
    end
    function test_types(value::T, other) where {T}
        text = ""
        if other isa T
            text = "T "
        end
        if other isa Vector{T}
            text = string(text, "array ")
        end
        if other isa Box{T}
            text = string(text, "box ")
        end
        if other isa AbstractBox{T}
            text = string(text, "abstract box ")
        end
        if other isa Union{Nothing,T}
            text = string(text, "union ")
        end
        if other isa Tuple{T,T}
            text = string(text, "tuple ")
        end
        if value isa T && Box{T}(value) isa Box{T}
            text = string(text, "own")
        end
        return text
    end
    function test_exact(value::T, other) where {T}
        text = ""
        if 1 isa T
            text = "Int "
        end
        if "x" isa T
            text = string(text, "String ")
        end
        if (1, "x") isa Tuple{Int,T}
            text = string(text, "tuple")
        end
        return text
    end
    function claim(value::T, other) where {T}
        return show_value(other::T)
    end
    function claim_array(value::T, other) where {T}
        return string(length(other::Vector{T}))
    end
    function change(value::T, other)::T where {T}
        return other
    end
    function change_array(value::T, other)::Vector{T} where {T}
        if other isa Vector{T}
            return other
        end
        return T[other]
    end
    function change_union(value::T, other)::Union{Nothing,T} where {T}
        if other === 1
            return nothing
        end
        return other
    end
    function use_change(value, other)
        return show_value(change(value, other))
    end
    function use_change_array(value, other)
        return show_value(change_array(value, other))
    end
    function use_change_union(value, other)
        return show_value(change_union(value, other))
    end
    function compare_types(value::T, other::S) where {T,S}
        text = ""
        if T === S
            text = "same "
        end
        if T === Int
            text = string(text, "Int ")
        end
        if S !== String
            text = string(text, "no String ")
        end
        if typeof(value) === T && Vector{T} !== Vector{S}
            text = string(text, "types")
        end
        return text
    end
    function make_again(value::T, count::Int)::String where {T}
        if count == 0
            return show_value(value)
        end
        return make_again(hide(Box{T}(value)), count - 1)
    end
    """
const MADE_VALUES = ["1", "2.5", "\"x\"", "nothing", "true", "'a'", ":name", "UInt8(7)", "Label(1)", "Tag(\"a\")", "[1]", "[2.5]", "Any[1, \"x\"]", "Item[Label(1)]", "[Label(2)]",
                     "Box{Int}(1)", "Box{Any}(1)", "Box{Union{Nothing,Int}}(1)", "Cell{Int}(1, 2)", "[(1, 2)]", "[(1, \"x\")]", "[(first = 1, second = \"x\")]", "Empty{Int}()"]
const MADE_FUNCTIONS = ("make_empty", "make_array", "make_undefined", "collect_two", "make_box", "make_other_box", "make_cell", "make_nested", "make_items", "test_types", "test_exact",
                        "claim", "claim_array", "use_change", "use_change_array", "use_change_union", "compare_types")
# Each function gets each value two times, and some random pairs.
const MADE_PAIRS = [(value, other) for value in MADE_VALUES for other in MADE_VALUES]
const MADE_CALLS = [["$name(hide($value), hide($other))" for (index, name) in enumerate(MADE_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(index), MADE_PAIRS)[1:60]]];
                    ["make_again(hide($value), 5)" for value in MADE_VALUES]]

# `[a, b]` takes values of one type, or numbers, which Julia changes to one type.
const COLLECTED_NUMBERS = ["1", "2.5", "1.5f0", "true", "UInt8(7)", "Int8(-3)"]
const COLLECTED_CALLS = [["collect_own(hide($value), hide($value))" for value in [MADE_VALUES; "(1, 2)"]];
                         ["collect_own(hide($value), hide($other))" for value in COLLECTED_NUMBERS for other in COLLECTED_NUMBERS]]

@testset "a general code makes and tests values of types that only the run knows" begin
    # The run changes no array into one of another type, and a stop says it.
    differences = find_call_differences(MADE_TYPES, [MADE_CALLS; COLLECTED_CALLS])
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 150
    text, runs = make_call_program(MADE_TYPES, ["collect_own(hide(1), hide(\"x\"))", "collect_own(hide((1, 2)), hide((1, \"x\")))", "make_empty(hide((1, 2)), 1)"])
    different, tuples, type = run_calls(compile_program(text), runs)
    @test (different.outcome, different.text) == (Giulia.stopped, "an array of values with different types, whose types only the run knows, is not in the language yet")
    @test (tuples.outcome, tuples.text) == (different.outcome, different.text)
    # The selection finds no type for the parts of a tuple.
    @test (type.outcome, type.text) == (Giulia.stopped, "a type parameter as a type, when its value is a tuple in the place of an open type, is not in the language yet")
end

# The other ways to a method with type parameters: keywords, default values, constructors, closures, the call of a struct value, a function as a value and `hasmethod`. Some of the
# functions use a type parameter as a value.
const OTHER_WAYS = SHOWN_TYPES * """
    struct Held{T}
        value::T
        size::Int
        function Held{T}(value::T) where {T}
            return new{T}(value, 1)
        end
        function Held{T}(values::Vector{T}, size::Int) where {T}
            return new{T}(values[1], size)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.size, ")")
    end
    function keep(value::T; other::T = value, count::Int = 2) where {T}
        return string(show_value(other), count)
    end
    function keep_result(value::T; other = value)::T where {T}
        return other
    end
    function keep_array(value::T; others::Vector{T} = T[]) where {T}
        push!(others, value)
        return show_value(others)
    end
    function keep_type(value::T; type = T) where {T}
        return string(type === T)
    end
    # Each default value fits only for some types.
    function keep_count(value::T; count::Int = value) where {T}
        return string("count ", count)
    end
    function keep_same(value::T; same::T = 1)::String where {T}
        return show_value(same)
    end
    function keep_ones(value::T; count::Int = 1, others::Vector{T} = [1]) where {T}
        return string(count, show_value(others))
    end
    function use_count(value, other)
        return string(keep_count(value; count = 2), keep_count(value))
    end
    function use_same(value, other)
        return string(keep_same(value; same = value), keep_same(value))
    end
    function use_ones(value, other)
        return keep_ones(value; count = 2)
    end
    function use_keywords(value::T, other) where {T}
        return string(keep(value), keep(value; count = 3), keep(value; other = value), keep_array(value), keep_array(value; others = [value]), keep_type(value),
                      keep_type(value; type = Int))
    end
    function use_other_keyword(value, other)
        return keep(value; other = other)
    end
    function use_kept_result(value, other)
        # Another value than a number changes into no other type of the list.
        if value isa Number && other isa Number
            return string(show_value(keep_result(value)), show_value(keep_result(value; other = other)))
        end
        return string(show_value(keep_result(value)), show_value(keep_result(value; other = value)))
    end
    function give(value::T, item::T = value, count::Int = 2) where {T}
        return string(show_value(item), count)
    end
    function use_defaults(value::T, other) where {T}
        return string(give(value), give(hide(value), value), give(value, value, 3))
    end
    function use_other_default(value, other)
        return give(value, other)
    end
    function use_constructors(value, other)
        return string(show_value(Box(value)), show_value(Cell(value, 1)), show_value(Box(Box(other))))
    end
    function use_item_constructor(value::T, other) where {T}
        return show_value(Items(T[value], other))
    end
    function use_braces(value::T, other) where {T}
        return string(show_value(Held{T}(value)), show_value(Held{T}([value], 5)))
    end
    function use_other_braces(value::T, other) where {T}
        return show_value(Held{T}(other))
    end
    function run_action(action::Function, value)
        return action(value)
    end
    function close(value::T, other) where {T}
        test = item -> item isa T
        make = () -> Box{T}(value)
        outer = item -> (last -> last isa T && item isa T)
        run_again = run_action(test, other)
        return string(test(value), test(other), run_again === test(other), show_value(make()), outer(value)(other), outer(value)(value))
    end
    function make_test(value::T) where {T}
        return item -> item isa T
    end
    function close_later(value, other)
        first = make_test(value)
        second = make_test(other)
        return string(first(value) === true, first(other) === true, second(value) === true, hide(first) === hide(make_test(value)), hide(first) === hide(second))
    end
    function (box::Box{T})(item::T) where {T}
        return show_value(item)
    end
    function (cell::Cell{T})(item) where {T}
        return string(item isa T, cell.size)
    end
    function call_values(value, other)
        return string(hide(Box(value))(value)::String, hide(Cell(value, 3))(other)::String)
    end
    function call_other_value(value, other)
        return hide(Box(value))(other)::String
    end
    function make_held(value::T) where {T}
        return Held{T}(value)
    end
    function Nested{T,S}(value::T) where {T,S}
        return Nested{T,S}(Box{T}(value), Cell{Vector{S}}(S[], 1), nothing)
    end
    function use_own_constructor(value::T, other::S) where {T,S}
        return string(show_value(Nested{T,S}(value)), show_value(Nested{T,S}(Box{T}(value), Cell{Vector{S}}([other], 2), Box{S}(other))))
    end
    function use_functions(value, other)
        return string(show_value(run_action(make_held, value)), show_value(hide(make_held)(other)))
    end
    function accept(value::Int)
        return 1
    end
    function accept(values::Vector{T}, value::T) where {T}
        return 2
    end
    function has_methods(value::T, other::S) where {T,S}
        return string(hasmethod(accept, Tuple{T}), hasmethod(accept, Tuple{T,S}), hasmethod(accept, Tuple{Vector{T},S}))
    end
    function find_type(value::T) where {T}
        return T
    end
    function is_int(type)
        return type === Int
    end
    function use_type(value::T, other) where {T}
        type = T
        return string(type === T, type === Int, is_int(T), T == Int, find_type(value) === T, find_type(other) === T)
    end
    """
const OTHER_FUNCTIONS = ("use_keywords", "use_other_keyword", "use_kept_result", "use_defaults", "use_other_default", "use_constructors", "use_item_constructor", "use_braces", "use_other_braces",
                         "use_own_constructor", "close", "close_later", "call_values", "call_other_value", "use_functions", "has_methods", "use_type", "use_count", "use_same", "use_ones")
const OTHER_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(OTHER_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(100 + index), MADE_PAIRS)[1:40]]]

@testset "each way to a method with type parameters runs its general code" begin
    @test find_call_differences(OTHER_WAYS, OTHER_CALLS) == []
end

# A constructor calls a type in braces with a value of the type `Any`: `Held{T}(value)` with the `T` of the constructor itself, of the method around the call, and with an exact type.
const HELD_VALUES = SHOWN_TYPES * """
    abstract type AbstractHeld end
    mutable struct Held{T} <: AbstractHeld
        value::T
        count::Int
        function Held{T}(value) where {T}
            return new{T}(value, 0)
        end
    end
    mutable struct Late{T} <: AbstractHeld
        value::Any
        make::Function
        function Late{T}(make::Function) where {T}
            return new{T}(nothing, make)
        end
    end
    function show_content(held::Held)::String
        return string("(", show_value(held.value), held.count, ")")
    end
    struct Row
        label::Held{Any}
        size::Held{Int}
        function Row(label, size)
            return new(Held{Any}(label), Held{Int}(size))
        end
    end
    struct Column{T}
        held::Held{T}
        function Column{T}(value) where {T}
            return new{T}(Held{T}(value))
        end
    end
    struct Table{T}
        held::Held{T}
        label::Held{Any}
        size::Int
        function Table(value::T, label; size = 1) where {T}
            return new{T}(Held{T}(value), Held{Any}(label), size)
        end
    end
    function make_row(value, other)
        row = Row(value, other)
        return string(show_value(row.label), show_value(row.size))
    end
    function make_number_column(value, other)
        return string(show_value(Column{Int}(value).held), show_value(Column{Any}(other).held), show_value(Column{Item}(Label(3)).held))
    end
    function make_column(value::T, other) where {T}
        return show_value(Column{T}(other).held)
    end
    function make_same_column(value::T, other) where {T}
        return show_value(Column{T}(value).held)
    end
    function make_table(value, other)
        table = Table(value, other; size = 3)
        return string(show_value(table.held), show_value(table.label), table.size)
    end
    function make_late(value::T, other) where {T}
        late = Late{T}(() -> other)
        return string(late isa Late{T}, show_value(late.make()), late.value === nothing)
    end
    """
const HELD_CALLS = ["$name(hide($value), hide($other))" for (index, name) in enumerate(("make_row", "make_number_column", "make_column", "make_same_column", "make_table", "make_late"))
                    for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); [(value, "1") for value in MADE_VALUES]; shuffle(Xoshiro(200 + index), MADE_PAIRS)[1:30]]]

@testset "a constructor calls a type in braces with a value whose type only the run knows" begin
    differences = find_call_differences(HELD_VALUES, HELD_CALLS)
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 10
end

# In a general code, `new{T}()` leaves fields without a value, and only the run knows which of them are `nothing` or 0. A new array has the same elements. The body of the try reads a
# field whose value is absent.
const EMPTY_PROGRAM = SHOWN_TYPES * """
    mutable struct Slot{T}
        value::T
        other::Union{Nothing,T}
        items::Vector{T}
        pair::Union{Nothing,Int,T}
        size::Int
        function Slot{T}() where {T}
            slot = new{T}()
            slot.size = 5
            return slot
        end
        function Slot{T}(value) where {T}
            return new{T}(value)
        end
        function Slot{T}(value, other) where {T}
            slot = new{T}(value, other)
            slot.size = 7
            slot.items = T[value]
            return slot
        end
    end
    maintains(Slot, slot -> slot.size < 9)
    function read_field(slot, name)
        try
            if name == "value"
                return show_value(slot.value)
            elseif name == "other"
                return show_value(slot.other)
            elseif name == "pair"
                return show_value(slot.pair)
            end
            return show_value(slot.items)
        catch exception
            return string("caught ", exception isa UndefRefError)
        end
    end
    function read_empty(value::T) where {T}
        slot = Slot{T}()
        text = string(isdefined(slot, :value), isdefined(slot, :other), isdefined(slot, :items), isdefined(slot, :pair), slot.size)
        text = string(text, read_field(slot, "other"), read_field(slot, "items"), read_field(slot, "pair"))
        if !isdefined(slot, :value)
            text = string(text, read_field(slot, "value"))
        end
        slot.value = value
        slot.other = value
        slot.pair = 3
        slot.items = [value]
        return string(text, read_field(slot, "value"), read_field(slot, "other"), read_field(slot, "items"), read_field(slot, "pair"), slot isa Slot{T})
    end
    function read_first(value::T, other) where {T}
        slot = Slot{T}(value)
        filled = Slot{T}(value, other)
        return string(read_field(slot, "value"), read_field(slot, "other"), read_field(slot, "pair"), read_field(filled, "other"), read_field(filled, "items"), filled.size)
    end
    function read_array(value::T) where {T}
        items = Vector{Union{Nothing,T}}(undef, 2)
        items[1] = value
        text = show_value(items[1])
        try
            text = string(text, show_value(items[2]))
        catch exception
            text = string(text, "caught ", exception isa UndefRefError)
        end
        return text
    end
    mutable struct Counted{T}
        value::T
        count::Int
        function Counted{T}(value) where {T}
            return new{T}(value)
        end
        function Counted{T}(value, count::Int) where {T}
            counted = new{T}(value)
            counted.count = count
            return counted
        end
    end
    maintains(Counted, counted -> counted.count > 0)
    function change_slot(value::T, size::Int) where {T}
        slot = Slot{T}()
        slot.size = size
        return string(slot.size)
    end
    function count_value(value::T, count::Int) where {T}
        if count < 0
            return string(Counted{T}(value).count)
        end
        return string(Counted{T}(value, count).count)
    end
    function run_condition(text::String)
        if text == "change"
            return change_slot(hide(text), 8)
        elseif text == "broken change"
            return change_slot(hide(1), 9)
        elseif text == "count"
            return count_value(hide(text), 3)
        elseif text == "broken count"
            return count_value(hide(text), 0)
        end
        return count_value(hide(1), -1)
    end
    """
# In Julia, a field of the type `Box{Union{Nothing,Int}}` that nobody wrote has a value with any bits.
const EMPTY_VALUES = filter(!=("Box{Union{Nothing,Int}}(1)"), MADE_VALUES)
const EMPTY_CALLS = [["$name(hide($value))" for name in ("read_empty", "read_array") for value in EMPTY_VALUES];
                     ["read_first(hide($value), hide($other))" for value in EMPTY_VALUES for other in (value, "nothing")]]

@testset "a general code leaves fields and elements without a value" begin
    @test find_call_differences(EMPTY_PROGRAM, EMPTY_CALLS) == []
    withenv(() -> (@test find_call_differences(EMPTY_PROGRAM, EMPTY_CALLS[1:12]) == []), "GIULIA_SEARCH_EACH" => string(2^62), "GIULIA_SEARCH_EACH_CHECKS" => "1")
    results = [result.text for result in run_calls(compile_program(EMPTY_PROGRAM), ["run_condition" => text for text in ("change", "count", "broken change", "broken count", "broken new")])]
    @test results[1:2] == ["8", "3"]
    @test contains(results[3], "broke `slot.size < 9` of `Slot`, with slot = Slot{Int64}(") && contains(results[4], "broke `counted.count > 0` of `Counted`, with counted = Counted{String}(")
    @test contains(results[5], "broke `counted.count > 0` of `Counted`, with counted = Counted{Int64}(1, 0)")
end

# The run writes the description of a type before the descriptions of the types behind an address in it. So a struct in a struct can have a field whose type has no description
# yet, and a struct can hold itself through a union or an array.
const INNER_TYPES = """
    struct Maybe{T}
        first::Union{Nothing,T}
        size::Int8
    end
    struct Outer{T}
        small::Int8
        inner::Maybe{T}
    end
    struct Link{T}
        value::T
        next::Union{Nothing,Link{T}}
    end
    struct Leaf{T}
        value::T
        branch::Any
    end
    struct Even{T}
        value::T
        next::Union{Nothing,Vector{Union{Nothing,Even{T}}}}
        odd::Union{Nothing,Leaf{Even{T}}}
    end
    struct Paired{T}
        pair::Tuple{Int8,Maybe{T}}
        named::Tuple{T,Union{Nothing,T}}
    end
    struct Listed{T}
        list::Vector{Maybe{T}}
        links::Vector{Link{T}}
        inner::Outer{T}
    end
    mutable struct Chain{T}
        value::T
        next::Union{Nothing,Link{T}}
        outer::Union{Nothing,Outer{T}}
        paired::Union{Nothing,Paired{T}}
        function Chain{T}(value) where {T}
            return new{T}(value)
        end
    end
    function hide(value)::Any
        return value
    end
    function make_links(value::T)::Any where {T}
        return Vector{Union{Nothing,Link{T}}}(undef, 2)
    end
    function make_outers(value::T)::Any where {T}
        return Vector{Union{Nothing,Outer{T}}}(undef, 2)
    end
    function make_evens(value::T)::Any where {T}
        return Vector{Union{Nothing,Even{T}}}(undef, 2)
    end
    function make_pairs(value::T)::Any where {T}
        return Vector{Union{Nothing,Paired{T}}}(undef, 2)
    end
    function make_lists(value::T)::Any where {T}
        return Vector{Union{Nothing,Listed{T}}}(undef, 2)
    end
    function make_chain(value::T)::Any where {T}
        return Chain{T}(value)
    end
    function make_outer(value::T)::Any where {T}
        return Outer{T}(3, Maybe{T}(value, 4))
    end
    function make_link(value::T)::Any where {T}
        return Link{T}(value, Link{T}(value, nothing))
    end
    function make_even(value::T)::Any where {T}
        return Even{T}(value, Union{Nothing,Even{T}}[nothing, Even{T}(value, nothing, nothing)], Leaf{Even{T}}(Even{T}(value, nothing, nothing), value))
    end
    function make_paired(value::T)::Any where {T}
        return Paired{T}((Int8(5), Maybe{T}(nothing, 6)), (value, value))
    end
    function make_listed(value::T)::Any where {T}
        return Listed{T}([Maybe{T}(value, 7)], [Link{T}(value, nothing)], Outer{T}(8, Maybe{T}(value, 9)))
    end
    function read_links(value)
        return string(make_links(value)[1] === nothing)
    end
    function read_outers(value)
        return string(make_outers(value)[2] === nothing)
    end
    function read_evens(value)
        return string(make_evens(value)[1] === nothing)
    end
    function read_pairs(value)
        return string(make_pairs(value)[2] === nothing)
    end
    function read_lists(value)
        return string(make_lists(value)[1] === nothing)
    end
    function read_chain(value)
        chain = make_chain(value)
        return string(chain.next === nothing, " ", chain.outer === nothing, " ", chain.paired === nothing)
    end
    function show_values(value)
        return string(make_outer(value), " ", make_link(value), " ", make_even(value), " ", make_paired(value), " ", make_listed(value))
    end
    """
const INNER_CALLS = ["$name(hide($value))" for name in ("read_links", "read_outers", "read_evens", "read_pairs", "read_lists", "read_chain", "show_values")
                     for value in ("1", "\"a\"", "nothing", "[1]", "1.5", "true", "'a'")]

@testset "a type that the run makes can hold itself or a type without a description" begin
    @test find_call_differences(INNER_TYPES, INNER_CALLS) == []
end

# Julia keeps the values of a union in an array or a field, and the first one is `nothing`, when no type of the union is behind an address. A tuple type without names is
# behind one when a part has no exact type.
const FILLED_TYPES = ["Tuple{T,T}", "Tuple{T,Union{Nothing,T}}", "Tuple{Union{T,Bool}}", "Tuple{T,Any}", "Tuple{T,Real}", "Tuple{T,Type}", "Tuple{T,DataType}", "Tuple{Vararg{T}}", "Tuple{T,Vararg{Int8}}",
                      "Tuple{T,Tuple{T,Int8}}", "Tuple{T,Tuple{Union{Nothing,T}}}", "Tuple{T,Held{T}}", "Tuple{T,Held}", "Tuple{T,Slot{T}}",
                      "@NamedTuple{a::T}", "@NamedTuple{a::Union{Nothing,T},b::T}", "@NamedTuple{a::Any}", "@NamedTuple{a::Tuple{T,T}}",
                      "Held{T}", "Slot{T}", "Paired{T}", "Union{T,Tuple{Union{T,Bool}}}", "Held{Tuple{T,Union{Nothing,T}}}", "Held{Union{Nothing,T}}"]
const FILLED_HEAD = """
    struct Held{T}
        value::Union{Nothing,T}
        size::Int8
    end
    mutable struct Slot{T}
        value::T
    end
    struct Paired{T}
        pair::Tuple{T,Union{Nothing,T}}
    end
    mutable struct Empty{T}
        size::Int8
        value::T
        function Empty{T}() where {T}
            return new{T}(1)
        end
    end
    function hide(value)::Any
        return value
    end
    """
make_filled_functions(index, type, name, parameters) = """
    function make_array_$index(value::$name)::Any$parameters
        return Vector{Union{Nothing,$type}}(undef, 2)
    end
    function make_field_$index(value::$name)::Any$parameters
        return Empty{Union{Nothing,$type}}()
    end
    """

@testset "an element or a field without a value is nothing when no type of the union is behind an address" begin
    calls(value) = [call for index in eachindex(FILLED_TYPES) for call in ("string(make_array_$index($value)[2] === nothing)", "string(make_field_$index($value).value === nothing)")]
    for (name, type) in ("Int" => "Int", "String" => "String")
        exact = join(make_filled_functions(index, replace(text, r"\bT\b" => type), name, "") for (index, text) in enumerate(FILLED_TYPES))
        @test find_call_differences(FILLED_HEAD * exact, calls(name == "Int" ? "1" : "\"a\"")) == []
    end
    general = join(make_filled_functions(index, text, "T", " where {T}") for (index, text) in enumerate(FILLED_TYPES))
    for value in ("1", "\"a\"", "1.5")
        @test find_call_differences(FILLED_HEAD * general, calls("hide($value)")) == []
    end
end

# A closure holds its variables as a struct holds its fields, so a place without a value has the address 0 in the first variable that is behind an address.
@testset "an element or a field with the type of a closure can be without a value" begin
    text = """
        struct Held{T}
            value::T
        end
        mutable struct Keeper{T}
            action::T
            function Keeper{T}() where {T}
                return new{T}()
            end
        end
        function hide(value)::Any
            return value
        end
        function make_joiner(text::String)
            return x -> string(x, text)
        end
        function make_lister(list::Vector{Any})
            return x -> string(x, length(list))
        end
        function make_counter()
            count = 0
            return x -> begin
                count = count + x
                return count
            end
        end
        function make_adder(size::Int)
            return x -> x + size
        end
        function read_element(action::T) where {T}
            try
                return string(Vector{T}(undef, 2)[1](1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_held(action::T) where {T}
            try
                return string(Vector{Held{T}}(undef, 2)[1].value(1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_field(action::T) where {T}
            try
                return string(Keeper{T}().action(1))
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        function read_each(action::T) where {T}
            try
                for value in Vector{T}(undef, 1)
                    return string(value(1))
                end
            catch exception
                return string(exception isa UndefRefError)
            end
            return "no element"
        end
        function read_filled(action::T) where {T}
            keeper = Keeper{T}()
            keeper.action = action
            values = Vector{T}(undef, 2)
            values[2] = action
            return string(isdefined(keeper, :action), " ", keeper.action(1), " ", values[2](1))
        end
        function has_field(action::T) where {T}
            return string(isdefined(Keeper{T}(), :action))
        end
        function has_nothing(action::T) where {T}
            try
                return string(Vector{Union{Nothing,T}}(undef, 2)[1] === nothing)
            catch exception
                return string(exception isa UndefRefError)
            end
        end
        """
    actions = ["make_joiner(\"a\")", "make_lister(Any[1])", "make_counter()"]
    readers = ["read_element", "read_held", "read_field", "read_each", "read_filled", "has_field", "has_nothing"]
    # A closure that holds only numbers has a value in each place, as in Julia.
    calls = [["$reader($action)" for reader in readers for action in actions]; "has_field(make_adder(1))"; "read_filled(make_adder(1))"; "has_nothing(make_adder(1))"]
    @test find_call_differences(text, calls) == []
    @test find_call_differences(text, [replace(call, r"\((.*)\)$" => s"(hide(\1))") for call in calls]) == []
end

# A tuple with names in the place of an open type has the number of the type of each part. A part such as `Tuple{Any,Int}` is no type of a value, so it has no number.
const NAMED_PARTS = ["T", "Tuple{Item,T}", "Tuple{T,Int}", "Tuple{Vararg{T}}", "Tuple{Tuple{T,Int},Int}", "Vector{Tuple{T,Int}}", "Row{Tuple{T,Int}}", "@NamedTuple{c::Tuple{T,Int}}", "Tuple{@NamedTuple{c::T},T}", "Union{Nothing,T}", "Tuple{Row{T},Int}"]
const ELEMENT_VALUES = ["Int" => "[1]", "Any" => "Any[1]", "Union{Nothing,Int}" => "Union{Nothing,Int}[1]", "Tuple{Int,Any}" => "Tuple{Int,Any}[(1, 2)]", "Tuple{Int,Int}" => "[(1, 2)]"]

@testset "a general code refuses the same types of the parts of a tuple with names as an exact code" begin
    head = """
        abstract type Item
        end
        struct Row{T}
            named::@NamedTuple{a::Int8, b::T}
        end
        struct Holder{T}
            named::T
        end
        function hide(value)::Any
            return value
        end
        """
    general = join("""
        function make_array_$index(values::Vector{T})::Any where {T}
            return Vector{@NamedTuple{a::Int8, b::$part}}(undef, 2)
        end
        function make_struct_$index(values::Vector{T})::Any where {T}
            return Vector{Holder{@NamedTuple{a::Int8, b::$part}}}(undef, 2)
        end
        """ for (index, part) in enumerate(NAMED_PARTS))
    calls = [(name, index, type, value) for name in ("make_array", "make_struct") for index in eachindex(NAMED_PARTS) for (type, value) in ELEMENT_VALUES]
    text, runs = make_call_program(head * general, ["string(length($(name)_$index(hide($value))))" for (name, index, _, value) in calls])
    refused = [contains(result.text, "in the type of a tuple with names is not in the language yet") for result in run_calls(compile_program(text), runs)]
    exact = join("function exact_$number()\n return Vector{@NamedTuple{a::Int8, b::$(replace(NAMED_PARTS[index], r"\bT\b" => type))}}(undef, 2)\nend\n" for (number, (_, index, type, _)) in enumerate(calls))
    errors = Set(slot for (slot, _, message) in find_errors(ask_about(head * exact)) if contains(message, "in the type of a tuple with names is not in the language yet"))
    @test refused == ["exact_$number()" in errors for number in eachindex(calls)]
    @test 10 < count(refused) < length(calls) - 10
    # The number of a refused type is free again. So the run ends: no `catch` takes this end, and no later call can meet a new type with this number.
    program = head * general * """
        function run_refused(text::String)
            try
                make_array_2(hide([1]))
            catch exception
                return "caught"
            end
            return "made"
        end
        """
    (result,) = run_calls(compile_program(program), ["run_refused" => ""])
    @test result.outcome == Giulia.stopped && contains(result.text, "in the type of a tuple with names is not in the language yet")
end

# The name of `Two{T,T}` is two times as long as that of `T`, so a type that holds itself again in each step fills the memory with its name.
@testset "the names of the types that a run makes have a limit" begin
    text, runs = make_call_program("""
        struct Two{A,B}
            first::A
            second::B
        end
        function make_two(value::T)::Any where {T}
            return Two{T,T}(value, value)
        end
        function repeat_two(value, count::Int)
            for step in 1:count
                value = make_two(value)
            end
            return string(value isa Two)
        end
        """, ["repeat_two(1, $count)" for count in (19, 20, 60, 3)])
    # The names of 19 types have 11.5 MB together, and the name of the next one has as many again.
    largest, first_refused, long, small = run_calls(compile_program(text), runs)
    @test (largest.text, small.text) == ("true", "true")
    @test [(result.outcome, result.text) for result in (first_refused, long)] == fill((Giulia.stopped, "the run made types whose names have more than 16 MB"), 2)
end

@testset "the compiler finds the facts of each general code" begin
    @test find_missing_facts(MADE_TYPES, MADE_CALLS[1:7:end]) == []
    @test find_missing_facts(OTHER_WAYS, OTHER_CALLS[1:7:end]) == []
    @test find_missing_facts(HELD_VALUES, HELD_CALLS[1:7:end]) == []
    @test find_missing_facts(EMPTY_PROGRAM, EMPTY_CALLS) == []
end
