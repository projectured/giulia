# The types that a general code makes when the program runs, and the values of these types: `Box{T}(value)`, `T[]`, `new{T}(value)` and `value isa Vector{T}`. Each call is compared with stock
# Julia.

load_helpers("CallComparison", "LanguageRun", "LanguageText", "MadeTypePrograms")

using Random: Xoshiro, shuffle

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
const MADE_FUNCTIONS = ("make_empty", "make_array", "make_undefined", "collect_two", "make_box", "make_other_box", "make_cell", "make_nested", "make_items", "test_types", "test_exact",
                        "claim", "claim_array", "use_change", "use_change_array", "use_change_union", "compare_types")
# Each function gets each value two times, and some random pairs.
const MADE_CALLS = [["$name(hide($value), hide($other))" for (index, name) in enumerate(MADE_FUNCTIONS)
                     for (value, other) in [collect(zip(MADE_VALUES, MADE_VALUES)); shuffle(Xoshiro(index), MADE_PAIRS)[1:60]]];
                    ["make_again(hide($value), 5)" for value in MADE_VALUES]]

# `[a, b]` has the type of Julia for values of one type, for numbers, which Julia changes to one type, and for values of two types.
const COLLECTED_NUMBERS = ["1", "2.5", "1.5f0", "true", "UInt8(7)", "Int8(-3)"]
const COLLECTED_CALLS = [["collect_own(hide($value), hide($value))" for value in [MADE_VALUES; "(1, 2)"]];
                         ["collect_own(hide($value), hide($other))" for value in COLLECTED_NUMBERS for other in COLLECTED_NUMBERS];
                         ["collect_own(hide($value), hide($other))" for (value, other) in [("1", "\"x\""); ("(1, 2)", "(1, \"x\")"); shuffle(Xoshiro(0), MADE_PAIRS)[1:60]]]]

@testset "a general code makes and tests values of types that only the run knows" begin
    # The run changes no array into one of another type, and a stop says it.
    differences = find_call_differences(MADE_TYPES, [MADE_CALLS; COLLECTED_CALLS])
    @test filter(((_, text),) -> !contains(text, "Giulia does not change a value of"), differences) == []
    @test length(differences) < 150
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

@testset "the compiler finds the facts of each general code that makes a type" begin
    @test find_missing_facts(MADE_TYPES, MADE_CALLS[1:7:end]) == []
    @test find_missing_facts(EMPTY_PROGRAM, EMPTY_CALLS) == []
end
