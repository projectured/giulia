# The kinds of the memory in the text for LLVM. A wrong kind gives a wrong result without a fault, so the first test checks the kind of each read and write of each
# form of the language, and the second one checks that a program sees each of its writes.

load_helpers("LanguageRun", "LanguageText")

const KIND_NODES = Dict(match[1] => match[2] for match in eachmatch(r"^!(\d) = !\{(.*)\}$"m, CompilerInJulia.LLVM_TEXT_END))
"The name of a kind, from the number at a read or a write."
read_kind_name(number) = match(r"^!\"(\w+)\"", KIND_NODES[match(r"^!(\d), !\1, i64 0$", KIND_NODES[number])[1]])[1]

"""
The kind of each read and write in the text for LLVM of a function, in the order of the text, or "none". The functions of the machine that LLVM copies into it follow. The address of
the machine in the program table, the words of the machine and the variables of the function are no memory of a program, so they do not count.
"""
function read_kinds(program, slot)
    text = Compiler.read_code(program, get_answer(program, Compiler.ASK_CODE, slot)).text
    kinds = String[]
    for body in eachmatch(r"^define .*?^}"ms, text), line in eachline(IOBuffer(body.match))
        contains(line, r"^  (%\S+ = load|store) (?!atomic)") || continue
        contains(line, r", ptr %(table|m|e|machine|end_address|v\d+)$") && continue
        kind = match(r", !tbaa !(\d)$", line)
        push!(kinds, kind === nothing ? "none" : read_kind_name(kind[1]))
    end
    return kinds
end

const KIND_PROGRAM = """
    mutable struct Place
        number::Int
        values::Vector{Int}
    end

    mutable struct Other
        name::String
        number::Int
    end

    mutable struct Slot
        number::Int
        label::String
        function Slot(number::Int)
            return new(number)
        end
    end

    function read_label(slot::Slot)
        return slot.label
    end

    function write_label!(slot::Slot, label::String)
        slot.label = label
        return
    end

    function has_label(slot::Slot)
        return isdefined(slot, :label)
    end

    function make_slot(number::Int)
        return Slot(number)
    end

    function read_element(values::Vector{Int}, index::Int)
        return values[index]
    end

    function write_element!(values::Vector{Int}, index::Int, value::Int)
        values[index] = value
        return
    end

    function count_values(values::Vector{Int})
        return length(values)
    end

    function sum_values(values::Vector{Int})
        sum = 0
        for value in values
            sum = sum + value
        end
        return sum
    end

    function add_value!(values::Vector{Int}, value::Int)
        push!(values, value)
        return
    end

    function take_last!(values::Vector{Int})
        return pop!(values)
    end

    function take_first!(values::Vector{Int})
        return popfirst!(values)
    end

    function make_values(first::Int, second::Int)
        return [first, second]
    end

    function take_apart(values::Vector{Int})
        first, second = values
        return first - second
    end

    function read_number(place::Place)
        return place.number
    end

    function write_number!(place::Place, number::Int)
        place.number = number
        return
    end

    function write_called_number!(place::Place, number::Int)
        setfield!(place, :number, number)
        return
    end

    function read_open_number(place::Union{Place, Other})
        return place.number
    end

    mutable struct Holder{T}
        value::T
        number::Int
    end

    # The code does not know `T`. `number` has a fixed place, because its size does not depend on `T`.
    function read_fixed_number(holder::Holder)
        return holder.number
    end

    function write_fixed_number!(holder::Holder, number::Int)
        holder.number = number
        return
    end

    mutable struct Two
        first::Int
        second::Int
    end

    function read_numbered_field(two::Two, number::Int)
        return getfield(two, number)
    end
    """

@testset "each read and write of an array, of a field and of a mark has its kind" begin
    program = ask_about(KIND_PROGRAM)
    read_places = ["header", "header", "element"]       # the length, the address of the elements and one of them
    make_array = ["none", "none", "none", "header", "header", "header"]     # the number of the type two times and the room of the block, then the array itself
    # `none` in the rest of `popfirst!` is the word before the elements, which counts the dropped ones.
    drop_first = ["header", "none", "none", "header", "header", "header", "header", "header"]
    for (slot, kinds) in ["read_element(Vector{Int}, Int)" => read_places,
                          "write_element!(Vector{Int}, Int, Int)" => read_places,
                          "count_values(Vector{Int})" => ["header"],
                          "sum_values(Vector{Int})" => read_places,
                          "add_value!(Vector{Int}, Int)" => ["header", "element", "header", "header", "header"],
                          "take_last!(Vector{Int})" => ["header", "element", "header", "header"],
                          "take_first!(Vector{Int})" => ["header", "element", "header", "header", drop_first...],
                          "make_values(Int, Int)" => ["header", "element", "element", make_array...],
                          "take_apart(Vector{Int})" => [read_places; read_places],
                          "read_number(Place)" => ["field"],
                          "write_number!(Place, Int)" => ["field"],
                          "write_called_number!(Place, Int)" => ["field"],
                          "read_open_number(Union{Other,Place})" => ["field"],
                          "read_fixed_number(Holder)" => ["field"],
                          "write_fixed_number!(Holder, Int)" => ["field"],
                          "read_numbered_field(Two, Int)" => ["field"],
                          "read_label(Slot)" => ["field"],
                          "write_label!(Slot, String)" => ["field"],
                          "has_label(Slot)" => ["field"]]
        # Each function starts with the write of its mark.
        @test (slot, read_kinds(program, slot)) == (slot, ["mark"; kinds])
    end
    # The writes of `new` have no kind, also that of a field without a value, so each read sees them.
    @test "none" in read_kinds(program, "make_slot(Int)") && !("field" in read_kinds(program, "make_slot(Int)"))
end

# Each function gets the same object two times. It writes with one name and reads with the other one, before and after the write.
const WRITE_PROGRAM = """
    mutable struct Place
        number::Int
        values::Vector{Int}
        share::Float64
    end

    mutable struct Other
        name::String
        number::Int
    end

    function see_element(values::Vector{Int}, same::Vector{Int})
        before = same[1]
        values[1] = before + 7
        return 100 * before + same[1]
    end

    function see_push(values::Vector{Int}, same::Vector{Int})
        before = length(same)
        push!(values, 40)
        return 1000 * before + 10 * length(same) + same[length(same)]
    end

    function see_grown(values::Vector{Int}, same::Vector{Int})
        while length(same) < 50
            push!(values, length(same))
        end
        return 1000 * length(values) + same[50]
    end

    function see_pop(values::Vector{Int}, same::Vector{Int})
        before = length(same)
        last = pop!(values)
        return 1000 * before + 10 * length(same) + last
    end

    function see_popfirst(values::Vector{Int}, same::Vector{Int})
        before = same[1]
        first = popfirst!(values)
        return 1000 * before + 100 * length(same) + 10 * same[1] + first
    end

    function see_swaps(values::Vector{Int}, same::Vector{Int})
        low = 1
        high = length(same)
        while low < high
            swapped = values[low]
            values[low] = same[high]
            same[high] = swapped
            low = low + 1
            high = high - 1
        end
        return 100 * same[1] + 10 * values[2] + same[3]
    end

    function see_field(place::Place, same::Place)
        before = same.number
        place.number = before + 3
        same.share = 0.5
        return 100 * before + 10 * same.number + Int(2 * place.share)
    end

    function see_called_field(place::Place, same::Place)
        before = same.number
        setfield!(place, :number, before + 5)
        return 10 * before + same.number
    end

    function see_open_field(place::Union{Place, Other}, same::Place)
        before = place.number
        same.number = before + 6
        return 10 * before + place.number
    end

    mutable struct Holder{T}
        value::T
        number::Int
    end

    # One name has a code that knows `T`, and the other one has a code that does not.
    function see_fixed_field(holder::Holder, same::Holder{Int})
        before = same.number
        holder.number = before + 4
        between = same.number
        same.number = between + 1
        return 100 * before + 10 * between + holder.number
    end

    mutable struct Two
        first::Int
        second::Int
    end

    function see_numbered_field(two::Two, same::Two, number::Int)
        before = getfield(two, number)
        same.second = before + 2
        return 10 * before + getfield(two, number)
    end

    function see_other_array(place::Place, same::Place)
        before = length(same.values)
        place.values = [1, 2, 3, 4, 5, 6]
        return 10 * before + length(same.values)
    end

    # The array counts itself: the element, the length and the field hold equal numbers.
    function see_counted(place::Place, values::Vector{Int})
        for turn in 1:20
            place.number = length(place.values)
            push!(values, place.number)
            values[1] = length(place.values)
        end
        return 1000 * place.values[1] + place.number
    end

    mutable struct Cell
        number::Int
    end

    mutable struct Slot
        number::Int
        label::String
        next::Cell
        function Slot(number::Int)
            return new(number)
        end
    end

    # `new` writes that the field is empty, the next line fills it, and each question reads the same place.
    function see_new_slot(number::Int)
        slot = Slot(number)
        before = isdefined(slot, :label)
        slot.label = "a"
        return string(before, isdefined(slot, :label), slot.label, isdefined(slot, :next), slot.number)
    end

    function see_empty_field(slot::Slot, same::Slot)
        before = isdefined(same, :label)
        slot.label = "b"
        after = isdefined(same, :label)
        text = same.label
        same.label = string(text, "c")
        return string(before, after, slot.label, isdefined(slot, :next))
    end

    function see_empty_loop(slot::Slot, same::Slot, values::Vector{Int})
        sum = 0
        for turn in 1:6
            if isdefined(same, :next)
                sum = 10 * sum + same.next.number
            end
            slot.next = Cell(turn)
            same.next.number = same.next.number + 1
            values[1] = slot.next.number
            push!(values, sum)
            if turn == 4
                same.next = Cell(sum)
                slot.next.number = same.next.number + 2
            end
        end
        return string(sum, " ", values, " ", isdefined(slot, :next), same.next.number)
    end

    function see_missed_read(slot::Slot, same::Slot)
        text = ""
        try
            text = same.label
        catch exception
            slot.label = string(exception isa UndefRefError)
        end
        return string(text, same.label, isdefined(slot, :label))
    end

    function make_place()
        return Place(4, [3, 1, 2], 0.0)
    end

    function run_writes(argument::String)
        place = make_place()
        holder = Holder{Int}(1, 2)
        two = Two(3, 4)
        text = ""
        for result in [see_element(place.values, place.values), see_push(place.values, place.values), see_pop(place.values, place.values),
                       see_popfirst(place.values, place.values), see_field(place, place), see_called_field(place, place), see_open_field(place, place),
                       see_grown(place.values, place.values), see_other_array(place, place), see_counted(place, place.values),
                       see_fixed_field(holder, holder), see_numbered_field(two, two, 2)]
            text = string(text, result, " ")
        end
        values = [3, 1, 2]
        slot = Slot(7)
        missed = Slot(8)
        return string(text, see_swaps(values, values), " ", see_new_slot(6), " ", see_empty_field(slot, slot), " ", see_empty_loop(slot, slot, values), " ",
                      see_missed_read(missed, missed))
    end
    """

@testset "a read sees the write of the same memory before it" begin
    calls = ["run_writes" => ""]
    # With copies of small functions, LLVM sees the writes of all of them in one function.
    for copy_limit in (100, 0)
        program = compile_program(WRITE_PROGRAM; copy_limit)
        @test only(run_calls(program, calls)).outcome == Giulia.passed
        @test find_differences(program, WRITE_PROGRAM, calls) == []
    end
end
