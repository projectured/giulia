# Compares series of changes of arrays with stock Julia, for elements of 0 to 40 bytes, with and without pointers. `popfirst!` has a way for
# elements whose size is a multiple of 8 bytes and one for the others, and it writes a number into the place of a dropped element.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

# Each type of an element, with its definition, a value of it that a number gives, and a number that a value of it gives.
const QUEUE_ELEMENTS = [
    ("Nothing", "", "nothing", "count_true(item === nothing)"),
    ("Empty", "struct Empty\nend", "Empty()", "count_true(item === Empty())"),
    ("Bool", "", "rem(number, 3) == 0", "count_true(item)"),
    ("UInt8", "", "UInt8(rem(number, 256))", "Int(item)"),
    ("Int16", "", "Int16(number)", "Int(item)"),
    ("Char", "", "Char(number + 65)", "Int(item)"),
    ("Row3", "struct Row3\na::Int32\nb::Int32\nc::Int32\nend", "Row3(Int32(number), Int32(2), Int32(3 * number))", "Int(item.a) + Int(item.c)"),
    ("Int", "", "number", "item"),
    ("Float64", "", "Float64(number) + 0.5", "round(Int, item * 2.0)"),
    ("String", "", "make_number_text(number)", "ncodeunits(item) * 1000 + Int(codeunit(item, ncodeunits(item)))"),
    ("Vector{Int}", "", "[number, 7]", "item[1] + length(item)"),
    ("Any", "", "make_any(number)", "read_any(item)"),
    ("Cell", "mutable struct Cell\nvalue::Int\nother::String\nend", "Cell(number, make_number_text(number))", "item.value + ncodeunits(item.other)"),
    ("Padded", "struct Padded\nvalue::Int\nflag::Bool\nend", "Padded(number, rem(number, 2) == 0)", "item.value + count_true(item.flag)"),
    ("NameFirst", "struct NameFirst\nname::String\nvalue::Int\nend", "NameFirst(make_number_text(number), number)", "ncodeunits(item.name) + item.value"),
    ("NameLast", "struct NameLast\nvalue::Int\nname::String\nend", "NameLast(number, make_number_text(number))", "ncodeunits(item.name) + item.value"),
    ("Row5", "struct Row5\na::Int32\nb::Int32\nc::Int32\nd::Int32\ne::Int32\nend", "Row5(Int32(number), Int32(1), Int32(2), Int32(3), Int32(-number))", "Int(item.a) - Int(item.e)"),
    ("Names", "struct Names\nfirst::String\nmiddle::Vector{Int}\nlast::String\nend", "Names(make_number_text(number), [number], \"last\")", "ncodeunits(item.first) + item.middle[1] + ncodeunits(item.last)"),
    ("Four", "struct Four\na::Int\nb::Int\nc::Int\nd::Int\nend", "Four(number, 1, 2, 2 * number)", "item.a + item.d"),
    ("Mixed4", "struct Mixed4\nnumber::Int\nname::String\nsmall::UInt8\nlast::String\nend", "Mixed4(number, make_number_text(number), UInt8(7), \"end\")", "item.number + ncodeunits(item.name) + Int(item.small) + ncodeunits(item.last)"),
    ("Five", "struct Five\na::Int\nb::String\nc::Int\nd::Int\ne::String\nend", "Five(number, \"b\", 1, 2, make_number_text(number))", "item.a + ncodeunits(item.e)")]

"""
The program with a function for each type of an element. The function gets a series as a text, with one letter for each change, and gives a number of
all the elements that it took out or that are in its two arrays at the end.
"""
function make_queue_program()
    functions = map(enumerate(QUEUE_ELEMENTS)) do (place, (type, definition, make, read))
        """
        $definition
        function make_item$place(number::Int)::$type
            return $make
        end
        function read_item$place(item::$type)::Int
            return $read
        end
        function run_queue$place(text::String)
            items = $type[]
            other = $type[]
            sum = 0
            for place in 1:ncodeunits(text)
                step = text[place]
                if step == 'a'
                    push!(items, make_item$place(place))
                elseif step == 'p' && length(items) > 0
                    sum = sum * 31 + read_item$place(pop!(items))
                elseif step == 'f' && length(items) > 0
                    sum = sum * 31 + read_item$place(popfirst!(items))
                elseif step == 'w' && length(items) > 0
                    items[rem(place * 7, length(items)) + 1] = make_item$place(place + 1)
                elseif step == 'c'
                    other = items
                    items = copy(items)
                elseif step == 's'
                    kept = other
                    other = items
                    items = kept
                end
                sum = sum * 31 + length(items)
            end
            for item in items
                sum = sum * 31 + read_item$place(item)
            end
            for item in other
                sum = sum * 31 + read_item$place(item)
            end
            return make_number_text(sum)
        end
        """
    end
    return """
        function count_true(is_true::Bool)
            if is_true
                return 1
            end
            return 0
        end
        function make_any(number::Int)::Any
            if rem(number, 3) == 0
                return make_number_text(number)
            elseif rem(number, 3) == 1
                return [number]
            end
            return number
        end
        function read_any(value::Any)::Int
            if value isa String
                return ncodeunits(value)
            elseif value isa Vector{Int}
                return value[1]
            elseif value isa Int
                return value
            end
            return 0
        end
        """ * join(functions, "\n")
end

const QUEUE_PROGRAM = make_queue_program()

"A series of changes. Each part of it has chances of its own, so the array grows in some parts and becomes empty in others."
function make_queue_series(random)
    parts = map(1:rand(random, 1:6)) do _
        letters = "a"^rand(random, 1:8) * "p"^rand(random, 0:2) * "f"^rand(random, 0:8) * "w"^rand(random, 0:2) * rand(random, ("", "", "c", "s", "cs"))
        join(rand(random, letters, rand(random, 1:60)))
    end
    return join(parts)
end

# With a setting for a search, an array never grows in its place. So one more setting has only the check of the memory at the end of each call.
const QUEUE_SETTINGS = (MEMORY_SETTINGS..., ("only the check", ("GIULIA_SEARCH_EACH" => nothing, "GIULIA_SEARCH_EACH_CHECKS" => nothing,
                                                                "GIULIA_MOVE_ALL" => nothing, "GIULIA_CHECK_MEMORY" => "1")))

"""
Run `count` series for each type of an element in each of the settings. Each one must give the result of stock Julia.
"""
function compare_queues(random, count)
    calls = ["run_queue$place" => make_queue_series(random) for _ in 1:count for place in eachindex(QUEUE_ELEMENTS)]
    different = 0
    for (name, values) in QUEUE_SETTINGS, difference in withenv(() -> find_differences(QUEUE_PROGRAM, calls; known_text = TEXT_FUNCTIONS, known = TEXT_MODULE), values...)
        different += 1
        call, expected, result = difference
        println("With the setting `$name`, $call for $(QUEUE_ELEMENTS[parse(Int, call[1][10:end])][1]) gives $(result.outcome) $(repr(result.text)), and stock Julia $expected")
    end
    return (; series = length(calls), different)
end
