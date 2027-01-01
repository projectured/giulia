# The ranges as values: `first:last`, `first:step:last` and `eachindex(items)`, which are calls of the library, and the part of a list or of a text at the places of a range. The program calls each function with
# known and with open types, and stock Julia runs the same program with its own functions.

load_helpers("LanguageComparison", "LibraryCalls")

const RANGE_LIBRARY = join(map(read_library_group, ["range.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "number.gl", "output.gl"]), "\n")

const RANGE_PROGRAM = """
    struct Track{T} <: AbstractVector{T}
        values::Vector{T}
    end
    function size(items::Track{T}) where {T}
        return (length(items.values),)
    end
    function Base.getindex(items::Track{T}, place::Int)::T where {T}
        return items.values[place]
    end
    struct Shelf
        labels::Vector{String}
    end
    function Base.eachindex(shelf::Shelf)
        return reverse(eachindex(shelf.labels))
    end
    struct Mark
        place::Int
    end
    # A program can give `:` a meaning for its own types.
    function Base.:(:)(first::Mark, last::Mark)
        marks = Mark[]
        for place in first.place:last.place
            push!(marks, Mark(place))
        end
        return marks
    end
    function open_value(value)::Any
        return value
    end
    function read_numbers(text::String)::Vector{Int}
        numbers = Int[]
        number = 0
        sign = 1
        for character in text
            if character == '-'
                sign = -1
            elseif character == ' '
                push!(numbers, sign * number)
                number = 0
                sign = 1
            else
                number = number * 10 + (Int(character) - 48)
            end
        end
        return numbers
    end
    # The text of a call, or the text of its exception. Julia names other methods behind the text of a `MethodError`.
    function try_call(call::F)::String where {F}
        try
            return string(call())
        catch exception
            exception isa MethodError && return "MethodError"
            io = IOBuffer()
            showerror(io, exception)
            return string(nameof(typeof(exception)), ": ", String(take!(io)))
        end
    end

    function describe_range(range::R)::String where {R}
        parts = String[string(range, typeof(range)), string(first(range), " ", last(range), " ", step(range), " ", length(range), isempty(range), size(range), firstindex(range), " ", lastindex(range))]
        append!(parts, [string(collect(range), typeof(collect(range))), string(copy(range)), string(reverse(range), typeof(reverse(range))), string(eachindex(range), typeof(eachindex(range)))])
        for place in [-1, 0, 1, 2, length(range), length(range) + 1]
            push!(parts, try_call(() -> range[place]))
        end
        for item in range
            push!(parts, string(item, item in range))
        end
        push!(parts, string(range == collect(range), collect(range) == range, isequal(range, collect(range)), hash(range) == hash(collect(range)), range == range, range != reverse(range)))
        push!(parts, string(Any[range], [range], (range, 1), findfirst(==(last(range)), range), any(==(first(range)), range)))
        push!(parts, try_call(() -> range[end]))
        return join_texts(parts, "; ")
    end
    function run_ranges(text::String)
        numbers = read_numbers(text)
        parts = String[]
        for start in numbers
            push!(parts, describe_range(OneTo{Int}(start)))
            push!(parts, string(OneTo(start), typeof(OneTo(start))))
            for stop in numbers
                push!(parts, describe_range(start:stop))
                push!(parts, describe_range(UnitRange{Int}(start, stop)))
                push!(parts, string(UnitRange(start, stop), typeof(UnitRange(start, stop))))
                push!(parts, describe_range(Char(100 + start):Char(100 + stop)))
                for step in numbers
                    push!(parts, try_call(() -> describe_range(start:step:stop)))
                    push!(parts, try_call(() -> string(StepRange(start, step, stop), typeof(StepRange(start, step, stop)))))
                    push!(parts, try_call(() -> string(StepRange(Char(100 + start), step, Char(100 + stop)))))
                    push!(parts, try_call(() -> describe_range(Char(100 + start):step:Char(100 + stop))))
                end
            end
        end
        return join_texts(parts, "\\n")
    end
    function run_open_ranges(text::String)
        numbers = read_numbers(text)
        parts = String[]
        values = Any[]
        for start in numbers
            push!(values, OneTo{Int}(start))
            for stop in numbers
                push!(values, open_value(start):stop)
                push!(values, start:open_value(stop))
                for step in numbers
                    push!(parts, try_call(() -> open_value(start):step:stop))
                    if step != 0
                        push!(values, start:open_value(step):open_value(stop))
                    end
                end
            end
        end
        for value in values
            push!(parts, describe_range(value))
            push!(parts, string(value == values[1], value in values))
        end
        return join_texts(parts, "\\n")
    end

    function list_ranges(count::Int)::Vector{Any}
        return Any[1:count, 2:count, 1:0, 3:2, 2:3, 0:1, count:count + 1, OneTo{Int}(count), OneTo{Int}(0), OneTo{Int}(2), 1:2:count, count:-1:1, 3:-2:1, 1:3:0, 2:-1:3]
    end
    function read_parts(items::A)::String where {A}
        parts = String[]
        count = length(items)
        append!(parts, [try_call(() -> items[1:count]), try_call(() -> items[2:end]), try_call(() -> items[end - 1:end]), try_call(() -> items[1:2:end]), try_call(() -> items[end:-1:1])])
        append!(parts, [try_call(() -> items[OneTo{Int}(2)]), try_call(() -> items[eachindex(items)]), try_call(() -> items[1:0]), try_call(() -> items[0:1]), try_call(() -> items[end:end + 1])])
        append!(parts, [try_call(() -> typeof(items[1:2])), try_call(() -> typeof(items[2:-1:1]))])
        for range in list_ranges(count)
            push!(parts, try_call(() -> items[range]))
        end
        return join_texts(parts, "; ")
    end
    function run_parts(text::String)
        numbers = read_numbers(text)
        count = length(numbers)
        parts = String[read_parts(numbers), read_parts(Track(numbers)), read_parts(Any[1, "a", nothing, 2.5]), read_parts(["a", "bc"]), read_parts([Mark(1), Mark(2), Mark(3)]), read_parts(5:9), read_parts(OneTo{Int}(4))]
        append!(parts, [read_parts(3:2:11), read_parts(9:-3:1), read_parts('a':'f'), read_parts(1:0)])
        for value in Any[numbers, Track(numbers), 5:9, OneTo{Int}(4), 9:-3:1, 'a':2:'g']
            push!(parts, read_parts(value))
        end
        return join_texts(parts, "\\n")
    end
    function run_pairs(text::String)
        numbers = read_numbers(text)
        ranges = append!(list_ranges(length(numbers)), Any[numbers, 'a':'c', 'a':1:'c', 'a':2:'d', 'c':'a'])
        parts = String[]
        for range in ranges
            for other in ranges
                push!(parts, string(range == other, isequal(range, other), hash(range) == hash(other)))
            end
            for item in Any[0, 1, 2, 2.0, 2.5, 'b', "a", nothing]
                push!(parts, string(item in range))
            end
        end
        return join_texts(parts, " ")
    end
    function run_text_parts(text::String)
        count = ncodeunits(text)
        parts = String[string(text[1:end]), try_call(() -> text[2:end]), try_call(() -> text[1:end - 1]), try_call(() -> text[OneTo{Int}(count)]), try_call(() -> open_value(text)[2:end])]
        for first in 0:(count + 1)
            for last in (first - 1):(count + 1)
                push!(parts, try_call(() -> text[first:last]))
                push!(parts, try_call(() -> open_value(text)[open_value(first:last)]))
                for step in [-3, -1, 1, 2]
                    push!(parts, try_call(() -> text[first:step:last]))
                    push!(parts, try_call(() -> open_value(text)[open_value(first:step:last)]))
                end
            end
        end
        return join_texts(parts, "; ")
    end
    function read_tuple(values::A)::String where {A}
        parts = String[]
        count = length(values)
        append!(parts, [try_call(() -> values[1:count]), try_call(() -> values[2:end]), try_call(() -> values[end:-1:1]), try_call(() -> values[eachindex([1, 2])]), try_call(() -> length(values[1:2]))])
        for range in list_ranges(count)
            push!(parts, try_call(() -> values[range]))
            push!(parts, try_call(() -> string(values[range] isa Tuple{Int,Int}, values[range] isa Tuple{Int,String})))
        end
        return join_texts(parts, "; ")
    end
    # The parts of a tuple at the places of a range.
    function run_tuple_parts(text::String)
        numbers = read_numbers(text)
        parts = String[read_tuple((1, 2, 3)), read_tuple((1, "a", 2.5, nothing)), read_tuple(()), read_tuple(('a',)), read_tuple((numbers, (1, 2)))]
        for values in Any[(1, 2, 3), (numbers..., "a"), (nothing,), ("a", 'b', :c)]
            push!(parts, read_tuple(values))
        end
        a, b = (1, 2, 3)[2:3]
        append!(parts, [string(a, b), string((1, 2, 3)[1:2] == (1, 2)), try_call(() -> open_value((a = 1, b = 2))[1:2])])
        return join_texts(parts, "\\n")
    end

    # A loop with the values of a range that is no number of the type `Int` calls `iterate`.
    function run_loops(text::String)
        numbers = read_numbers(text)
        count = length(numbers)
        parts = String[]
        places = 1:count
        for place in places
            push!(parts, string(numbers[place]))
        end
        for place in reverse(places)
            push!(parts, string(numbers[place]))
        end
        for place in open_value(1):open_value(count)
            push!(parts, string(place))
        end
        for place in 1:open_value(2):count
            push!(parts, string(place))
        end
        for letter in 'a':'e'
            letter == 'c' && continue
            push!(parts, string(letter))
        end
        for letter in 'z':-3:'k'
            letter == 'q' && break
            push!(parts, string(letter))
        end
        for place in eachindex(Track(numbers))
            push!(parts, string(place))
        end
        for place in eachindex(open_value(numbers))
            push!(parts, string(place))
        end
        for place in eachindex(Shelf(["a", "b", "c"]))
            push!(parts, string(place))
        end
        for place in eachindex(numbers)
            place > 2 && break
            push!(parts, string(place))
        end
        for mark in Mark(1):Mark(count)
            push!(parts, string(mark.place))
        end
        for place in (1:3)[2:end]
            push!(parts, string(place))
        end
        for (place, number) in zip(1:count, numbers)
            push!(parts, string(place, number))
        end
        for (letter, number) in zip('a':2:'z', numbers)
            push!(parts, string(letter, number))
        end
        for (index, place) in enumerate(count:-1:1)
            push!(parts, string(index, place))
        end
        for (index, place) in enumerate(open_value(2:count))
            push!(parts, string(index, place))
        end
        return join_texts(parts, " ")
    end
    function sum_range(first, last)
        sum = 0
        for number in first:last
            sum = sum + number
        end
        return sum
    end
    # The forms in which a range stands in a text.
    function run_forms(text::String)
        numbers = read_numbers(text)
        count = length(numbers)
        make = last -> 1:last
        ranges = UnitRange{Int}[1:count, 2:3, make(4)]
        push!(ranges, 5:6)
        part = 1:count
        if count > 2
            part = 1:2
        end
        shown = string(2 in 1:count, 1:count == OneTo{Int}(count), 1:count != 2:3, -1:-1 + 2, 1 + 1:2 * 3, ranges, part, (1:2, 3), sum_range(1, 4), sum_range(1, open_value(4)), "\$(1:2)")
        pair = (1, 3)
        return string(shown, pair[1]:pair[2], length(1:count), (2:5).start, (2:5).stop, (2:2:7).stop, (2:2:7).step, OneTo{Int}(3).stop, 1:2 isa UnitRange{Int}, 'a':'b' isa AbstractRange, 1:2:3 isa AbstractUnitRange,
            OneTo{Int}(2) isa AbstractVector{Int}, open_value(1:2) isa OrdinalRange{Int,Int}, collect(1:2:7)[end])
    end
    # The operations that no range has.
    function run_missing(text::String)
        parts = String[]
        for values in Any[(1, nothing), (nothing, 1), ("a", 'b'), (:a, :b), ("a", "b"), (nothing, nothing), (1, "a")]
            push!(parts, try_call(() -> values[1]:values[2]))
        end
        append!(parts, [try_call(() -> 1:0:5), try_call(() -> 'a':0:'b'), try_call(() -> OneTo{Int}(3)[4]), try_call(() -> open_value(nothing)[1:2])])
        return join_texts(parts, "\\n")
    end
    """

const RANGE_FUNCTIONS = ["run_ranges", "run_open_ranges", "run_parts", "run_tuple_parts", "run_pairs", "run_loops", "run_forms"]

"Random numbers as a text, with a space behind each one."
draw_numbers(random, count, values) = join(string(rand(random, values), " ") for _ in 1:count)

const RANGE_NUMBERS = let random = MersenneTwister(2)
    ["1 ", "0 1 -1 ", "3 7 -2 ", (draw_numbers(random, 3, -9:12) for _ in 1:6)...]
end
const RANGE_TEXTS = ["", "a", "é", "aéb", "a😀", "日本", "a\xc3", "\xa9b", "\xf0\x9f\x98"]

"A function with two values and the body `body`."
in_two_values(body) = "function f(a, b)\n $body\n return a\nend"

"The bodies in which both readers take a range. The text behind it is the one of the store, or the same one."
const RANGE_BODIES = [
    "x = a:b", "x = a : b" => "x = a:b", "x = (a:b)" => "x = a:b", "x = a:b:a", "x = (a:b):a", "x = a:(b:a)", "x = a:b:a:b" => "x = (a:b:a):b", "x = -a:b" => "x = (-a):b", "x = a:-b" => "x = a:(-b)", "x = a + 1:b * 2" => "x = (a + 1):(b * 2)", "x = (a + 1):b",
    "x = a:b == a", "x = a == b:a", "x = (a == b):a", "x = a in 1:b", "x = (a in 1):b", "x = 1:b |> a", "x = (b |> a):1", "x = a:b isa Int", "x = a:b && b", "x = a[2:end]", "x = a[end:-1:1]", "x = a[1:2:end - 1]" => "x = a[1:2:(end - 1)]", "x = a[(1:2)]" => "x = a[1:2]",
    "x = f(a:b, 1)", "x = f(; b = 1:2)", "x = (1:b)[a]", "x = (a:b).stop", "x = [a:b, 1:2]", "x = (a:b, 1)", "x = y -> 1:y", "x = \"\$(a:b)\"", "x = 'a':'b'", "x = :a", "x = (:a):(:b)" => "x = :a:(:b)", "x = (a:b)::Int", "x = a::Int:b",
    "x = !(a:b)", "x = -(a:b)", "x = (1:2) + (3:4)", "x = a:b ∘ a" => "x = a:(b ∘ a)", "x = eachindex(a)", "x = reverse(eachindex(a))", "x = a in eachindex(b)", "x = a:b in a in b", "x = eachindex(a):3", "a[1:2] = b", "b && return 1:2", "for i in (1:b)\n end" => "for i in 1:b\n    end",
    "for i in a:b:a\n end" => "for i in a:b:a\n    end", "for i in (a:b)[1:2]\n end" => "for i in (a:b)[1:2]\n    end", "for i in a:eachindex(b)\n end" => "for i in a:eachindex(b)\n    end"]

"The bodies that both readers refuse."
const WRONG_RANGE_BODIES = ["x = a:", "x = :", "x = a::b:", "x = a:<b", "(a:b) = 1"]

"The text for stock Julia, where a method of a function of `Base` names the module, and where `OneTo` has the name of its module."
write_for_julia(text) = replace(text, "function size(" => "function Base.size(", r"\bOneTo\b" => "Base.OneTo")

@testset "both readers have a range as a value" begin
    pairs = [entry isa Pair ? entry : entry => entry for entry in RANGE_BODIES]
    print_text(text) = Compiler.print_definitions(read_text(text))
    texts = [in_two_values(text) for (text, _) in pairs]
    @test filter(text -> compare_readers([text]) != (; accepted = 1, rejected = 0, stricter = 0, different = 0), texts) == []
    @test [text => print_text(text) for (text, (_, printed)) in zip(texts, pairs) if print_text(text) != replace(in_two_values(printed), r"\n +" => "\n    ") * "\n"] == []
    @test filter(text -> compare_readers([text]) != (; accepted = 0, rejected = 1, stricter = 0, different = 0), map(in_two_values, WRONG_RANGE_BODIES)) == []
    methods = ["function Base.:(:)(a::Row, b)\n    return true\nend\n", "function Base.:(:)(a::Int, b::Int, c::Int)\n    return true\nend\n", "function Base.eachindex(a::Row)\n    return true\nend\n"]
    @test compare_readers(methods) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test map(print_text, methods) == methods
    @test only(find_messages("function Base.:(:)(a)\n return 1\nend")) |> endswith("a method of `Base.:(:)` has two or three arguments, as the operator")
end

"Whether two texts differ only in the name of the type `OneTo`. Julia writes it with `Base.`, because it does not export the name. Here it is a name of the library as each other one."
differs_in_name((_, expected, result)) = replace(expected[2], "Base.OneTo{" => "OneTo{") == result.text

@testset "the functions give what those of stock Julia give" begin
    calls = [[name => numbers for name in RANGE_FUNCTIONS for numbers in RANGE_NUMBERS]; ["run_text_parts" => text for text in RANGE_TEXTS]; "run_missing" => ""]
    for is_direct in (false, true)
        program = compile_program(string(RANGE_LIBRARY, "\n", TEXT_FUNCTIONS, RANGE_PROGRAM); is_direct)
        @test filter(!differs_in_name, find_differences(program, write_for_julia(TEXT_FUNCTIONS * RANGE_PROGRAM), calls)) == []
    end
end

"Calls with a range of `Int32` or `UInt8`, with its places, and with values of an open type. The last ones go to the ends of the two types."
const SMALL_RANGE_CALLS = [[replace(call, "T" => type) for type in ("Int32", "UInt8") for call in
                            ("T(2):T(5)", "typeof(T(2):T(5))", "length(T(2):T(5))", "length(T(5):T(2))", "isempty(T(3):T(2))", "last(T(3):T(1))", "typeof(length(T(1):T(2)))", "collect(T(2):T(4))", "collect(T(4):T(2))", "(T(2):T(5))[3]",
                             "typeof((T(2):T(5))[3])", "(T(2):T(5))[5]", "(T(2):T(5))[0]", "T(3) in T(2):T(5)", "6 in T(2):T(5)", "first(T(2):T(5))", "open_value(T(2)):open_value(T(4))", "open_value(T(2):T(5))[2]", "sum_items(T(1):T(100))",
                             "sum_items(open_value(T(250):T(255)))", "T(2):T(3) == T(2):T(3)", "[2, 3] == T(2):T(3)", "reverse(T(2):T(4)) == [4, 3, 2]",
                             "T(5):T(2)", "T(1) in T(2):T(5)", "T(6) in T(2):T(5)", "T(3) in T(5):T(2)", "300 in T(2):T(5)", "open_value(T(3)) in open_value(T(2):T(5))", "open_value(T(6)) in T(2):T(5)")];
                           ["sum_items(Int32(2147483646):Int32(2147483647))", "length(Int32(-2147483648):Int32(2147483647))", "sum_items(0x00:0xff)", "length(0x00:0xff)", "collect(0xff:0xff)", "0xff:0x00", "0x00 in 0x00:0xff",
                            "[make_small(c) for c in 0x3f:0x7c]",
                            "UnitRange(2:5)", "UnitRange(5:2)", "UnitRange(eachindex([1, 2]))", "typeof(UnitRange(eachindex([1, 2])))", "UnitRange(eachindex(Int[]))", "UnitRange(0x02:0x05)", "typeof(UnitRange(0x02:0x05))",
                            "UnitRange(false:true)", "UnitRange(open_value(eachindex([1, 2])))", "UnitRange(open_value(Int32(2):Int32(5)))", "UnitRange(Steps(3))", "typeof(UnitRange(open_value(Steps(3))))",
                            "UnitRange{Int}(0x02:0x05)", "UnitRange{UInt8}(eachindex([1, 2]))", "UnitRange{UInt8}(2:300)", "UnitRange{Int}(open_value(Steps(0)))"]; ["string(count_inside($first, $last))" for (first, last) in ("0x41" => "0x5a", "0x5a" => "0x41", "0x00" => "0xff", "0xff" => "0xff", "0x00" => "0x00")]]

const SMALL_RANGE_TEXT = """
    struct Steps <: AbstractUnitRange{Int}
        count::Int
    end
    function first(steps::Steps)::Int
        return 10
    end
    function last(steps::Steps)::Int
        return 9 + steps.count
    end
    function open_value(value)::Any
        return value
    end
    function sum_items(items)::Int
        total = 0
        for item in items
            total = total + Int(item)
        end
        return total
    end
    function make_small(c::UInt8)::UInt8
        if c in UInt8('A'):UInt8('Z')
            return c + 0x20
        end
        return c
    end
    function count_inside(first::UInt8, last::UInt8)::Int
        found = 0
        for c in 0x00:0xff
            if c in first:last
                found = found + 1
            end
        end
        return found
    end
    """

@testset "a range of `Int32` or `UInt8` gives what that of stock Julia gives" begin
    @test compare_bodies(RANGE_LIBRARY, SMALL_RANGE_TEXT, write_body.(SMALL_RANGE_CALLS); julia_head = "import Base: first, last\n") == []
end

# No `catch` takes this end, because the program goes on another way in Julia.
@testset "an index of an open value that only Julia takes ends the run" begin
    cases = ["(1, 2, 3)" => "[1, 2]" => "Tuple{Int64, Int64, Int64}` and `Vector{Int64}", "(1, 2, 3)" => "Track([1, 2])" => "Tuple{Int64, Int64, Int64}` and `Track{Int64}", "\"abc\"" => "[1, 2]" => "String` and `Vector{Int64}",
             "\"abc\"" => "Track([1, 2])" => "String` and `Track{Int64}", "(1, 2, 3)" => "'a':'b'" => "Tuple{Int64, Int64, Int64}` and `StepRange{Char, Int64}", "(1 => 2)" => "1.0" => "Pair{Int64, Int64}` and `Float64"]
    # Julia has no method for these values either.
    missing_methods = ["\"abc\"" => "Track([\"a\"])", "(1, 2, 3)" => "Mark(1)", "\"abc\"" => "'a':'b'", "(1 => 2)" => "\"a\"", "(a = 1, b = 2)" => "1:2"]
    places_of_pairs = ["(1 => 2)" => "1", "(1 => 'b')" => "2"]
    write_calls(name, pairs) = join("function $(name)_$index(text::String)\n return try_call(() -> open_value($items)[open_value($place)])\nend\n" for (index, (items, place)) in enumerate(pairs))
    pairs = [items => place for (items, (place, _)) in cases]
    program = compile_program(string(RANGE_LIBRARY, "\n", read_library_group("pair.gl"), "\n", TEXT_FUNCTIONS, RANGE_PROGRAM, write_calls("run_end", pairs), write_calls("run_missing_method", missing_methods), write_calls("run_pair", places_of_pairs)))
    @test [(result.outcome, result.text) for result in run_calls(program, ["run_end_$index" => "" for index in eachindex(cases)])] ==
          [(Giulia.stopped, "Giulia has no `getindex` of `$types` yet, and Julia has one") for (_, (_, types)) in cases]
    @test [result.text for result in run_calls(program, ["run_missing_method_$index" => "" for index in eachindex(missing_methods)])] == fill("MethodError", length(missing_methods))
    @test [result.text for result in run_calls(program, ["run_pair_$index" => "" for index in eachindex(places_of_pairs)])] == ["1", "b"]
end

@testset "the compiler knows the type of the result" begin
    calls = [("Int", "1:value", "UnitRange{Int}"), ("Int", "1:value:9", "StepRange{Int,Int}"), ("Char", "value:'z'", "StepRange{Char,Int}"), ("Vector{Int}", "eachindex(value)", "OneTo{Int}"), ("Vector{String}", "value[2:end]", "Vector{String}"),
             ("String", "value[2:end]", "String"), ("String", "value[end:-1:1]", "String"), ("Tuple{Int,Char}", "value[1:1]", "Tuple"), ("UnitRange{Int}", "value[2:end]", "UnitRange{Int}"), ("UnitRange{Int}", "first(value)", "Int"), ("StepRange{Char,Int}", "last(value)", "Char"), ("OneTo{Int}", "reverse(value)", "StepRange{Int,Int}"),
             ("UnitRange{Int}", "collect(value)", "Vector{Int}"), ("UInt8", "0x01:value", "UnitRange{UInt8}"), ("UInt8", "value in 0x41:0x5a", "Bool"), ("UInt8", "collect(0x01:value)", "Vector{UInt8}")]
    program = ask_about(string(RANGE_LIBRARY, "\n", join("function f_$index(value::$type)\n return $call\nend\n" for (index, (type, call, _)) in enumerate(calls))))
    @test find_errors(program) == []
    @test [string(get_answer(program, Compiler.ASK_RESULT_TYPE, "f_$index($type)")) for (index, (type, _, _)) in enumerate(calls)] == last.(calls)
end

"The first errors of a function with the body `body`, with the text `library` before it."
find_range_errors(head, body; library = "") = unique(last.(find_errors(ask_about("$library\nfunction f($head)\n $body\nend"))))

@testset "a range without a method that takes its values is an error" begin
    range = "`first:last` as a value needs a method of the program, such as `function Base.:(:)(first::Int, last::Int)`, which the library has for whole numbers and for characters"
    @test find_range_errors("", "return 1:3") == ["there is no method :(Int, Int); $range"]
    @test find_range_errors("last::Float64", "return 1.5:last"; library = RANGE_LIBRARY) == ["there is no method :(Float64, Float64); $range"]
    @test find_range_errors("last::Char", "return 1:last"; library = RANGE_LIBRARY) == ["there is no method :(Int, Char); $range"]
    places = "`eachindex(items)` as a value needs a method of the program, such as `function Base.eachindex(items::A) where {A<:AbstractVector}`, which the library has"
    @test find_range_errors("items::Vector{Int}", "return eachindex(items)") == ["there is no method eachindex(Vector{Int}); $places"]
    @test find_range_errors("items::Vector{Int}", "return eachindex(items, items)"; library = RANGE_LIBRARY) == ["there is no method eachindex(Vector{Int}, Vector{Int}); $places"]
    # A loop that only counts needs no method, and each other loop says what it needs.
    @test find_range_errors("items::Vector{Int}", "for place in eachindex(items)\n  return place:0\n end\n for place in 1:2:3\n end\n return 0") == ["there is no method :(Int, Int); $range"]
    @test find_range_errors("last::Char", "for letter in 'a':last\n end\n return 0") == ["`for` needs Int, the value gives Char", "`for` needs Int, last gives Char"]
    @test find_range_errors("items::Vector{Int}", "return items[1:2]"; library = replace(RANGE_LIBRARY, r"function Base\.getindex(?=\(items::A, places::[RP]\))" => "function read_places")) ==
          ["there is no getindex(Vector{Int}, UnitRange{Int}); the methods for these values are getindex(AbstractString, AbstractUnitRange{Int}), getindex(AbstractUnitRange{<:OtherInteger}, AbstractUnitRange{Int}), getindex(AbstractUnitRange{Int}, AbstractUnitRange{Int}), getindex(StepRange{<:Any,Int}, AbstractRange{Int}), getindex(Tuple, AbstractRange{Int})"]
end
