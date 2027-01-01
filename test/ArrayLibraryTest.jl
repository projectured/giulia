# The functions of the library for arrays: `isempty`, `in`, `any`, `foreach`, `findfirst`, `empty!`, `resize!` and `sort!`, and the loop over the places of an
# array with `eachindex`, which is `RangeLibraryTest.jl` as a value. `item in items` is an operator of its own. The language gives it no meaning, so each call is a call of a method of the program.

load_helpers("GitUse", "LanguageComparison", "LanguageRun", "LanguageText", "NewServerUse")

"The groups of the library with the functions for arrays."
const ARRAY_LIBRARY = join(map(read_library_group, ["array.gl", "function.gl", "order.gl", "number.gl"]), "\n")

"The text of the store for a text of definitions."
print_text(text) = Compiler.print_definitions(read_text(text))

"A function with two values and the body `body`."
in_two_values(body) = "function f(a, b)\n $body\n return a\nend"

"The bodies in which both readers take a text. The text behind it is the one of the store, or the same one."
const ARRAY_BODIES = [
    "x = a in b", "x = (a in b)" => "x = a in b", "x = a in\n b" => "x = a in b", "x = (a\n in b)" => "x = a in b", "x = in(a, b)" => "x = a in b", "x = (in)(a, b)" => "x = a in b", "x = in(a)", "x = in(b)(a)",
    "x = in", "x = f(in, a)", "x = [in, +]", "x = (in) === f", "x = f(; b = in)", "x = (a in b) in a", "x = a in (b in a)", "x = (a in b) == a", "x = a == (b in a)",
    "x = a in b |> a", "x = (a in b) |> a", "x = !(a in b)", "x = !in(a, b)" => "x = !(a in b)", "x = !a in b", "x = -a in b", "x = a + b in a", "x = a in b + a", "x = a && b in a",
    "x = (a && b) in a", "x = a in b || a", "x = a in [1, 2]", "x = a in b && a in a", "x = [a in b]", "x = a in y -> y" => "x = a in (y -> y)", "x = y -> y in a", "x = (a in b).c",
    # A chain of comparisons, as `a < b < c`.
    "x = a in b in a", "x = a in b == a", "x = a == b in a", "x = a isa Int in b", "x = a in b isa Int",
    "x = (a in b)::Bool", "x = a in b::Int", "x = f(a in b, a)", "x = \"\$(a in b)\"", "a in b && return a", "a in b || return a", "x = (a isa Int) in b", "x = (a in b) isa Bool",
    "for i in (a in b)\n end" => "for i in (a in b)\n    end", "while a in b\n end" => "while a in b\n    end", "for i in eachindex(a)\n end" => "for i in eachindex(a)\n    end",
    "for i in (eachindex(a))\n end" => "for i in eachindex(a)\n    end", "for i in eachindex(b.c[1])\n end" => "for i in eachindex(b.c[1])\n    end", "x = eachindex", "x = f(eachindex)", "eachindex = 1", "f(; eachindex)"]

"The bodies that both readers refuse."
const WRONG_ARRAY_BODIES = ["x = \"\$in\"", "a == b && a in b", "for i in a in b\n end", "in = a", "in(y) = y",
    "x = a .in b", "x = a not in b", "x = in(a; b = 1)", "x = a\n in b", "x = in a", "(a in b) = 1"]

@testset "both readers have `in` as an operator, and `eachindex(items)` as a call" begin
    pairs = [entry isa Pair ? entry : entry => entry for entry in ARRAY_BODIES]
    texts = [in_two_values(text) for (text, _) in pairs]
    @test compare_readers(texts) == (; accepted = length(texts), rejected = 0, stricter = 0, different = 0)
    @test [text => print_text(text) for (text, (_, printed)) in zip(texts, pairs) if print_text(text) != replace(in_two_values(printed), r"\n +" => "\n    ") * "\n"] == []
    @test compare_readers(map(in_two_values, WRONG_ARRAY_BODIES)) == (; accepted = 0, rejected = length(WRONG_ARRAY_BODIES), stricter = 0, different = 0)
    methods = ["function Base.$name(a::Row, b)::Bool\n return true\nend" for name in ("in", ":in", ":(in)")]
    @test compare_readers(methods) == (; accepted = 3, rejected = 0, stricter = 0, different = 0)
    @test all(text -> print_text(text) == "function Base.in(a::Row, b)::Bool\n    return true\nend\n", methods)
    for body in ("x = in(a, b, a)", "x = in()")
        @test only(find_messages(in_two_values(body))) |> endswith("`in` needs two values")
    end
    @test only(find_messages("function Base.in(a, b, c)\n return 1\nend")) |> endswith("a method of `Base.in` has one or two arguments, as the operator")
    @test only(find_messages(in_two_values("a in b"))) |> contains("nothing uses this value")
    # A long line ends behind the operator.
    for length in (Compiler.LINE_LIMIT, Compiler.LINE_LIMIT + 1)
        name = "n"^(length - textwidth("    return first in "))
        text = "function f(first::Int)\n    return first in $name\nend\n"
        @test (print_text(text) == text) == (length == Compiler.LINE_LIMIT) && print_text(print_text(text)) == print_text(text)
    end
end

@testset "a loop over `eachindex(items)` without a method of the program needs an array" begin
    @test only(find_messages("function eachindex(a::Row)\n return 1\nend")) |> endswith("eachindex is a function of the language; a method of it for a struct has the name `Base.eachindex`")
    @test find_messages("function Base.eachindex(a::Row)\n return 1\nend") == []
    # The language computes nothing for a tuple and for a text, so a program can write such a method.
    @test find_messages("function Base.eachindex(items::Union{Tuple,String})\n return 1\nend") == []
    for type in ("Vector{Int}", "Vector", "Any")
        @test only(find_messages("function Base.eachindex(items::$type)\n return 1\nend")) |> contains("the method of `Base.eachindex` needs an argument that takes only structs and abstract types of the program")
    end
    @test only(find_messages(in_two_values("x = eachindex()"))) |> contains("`eachindex` needs a value")
    # The compiler must know that the value is an array.
    find_first_errors(text) = unique(last.(find_errors(ask_about(text))))
    make_loop(head, place = "index") = "function f($head)::Int\n for $place in eachindex(items)\n  return index\n end\n return 0\nend"
    @test find_first_errors(make_loop("items")) == ["`eachindex` needs a value of an exact type, items gives Any; test it with `isa` first"]
    @test find_first_errors(make_loop("items::String")) == ["`eachindex` needs an array, items gives String"]
    @test find_first_errors(make_loop("items::Tuple{Int,Int}")) == ["`eachindex` needs an array, items gives Tuple{Int,Int}"]
    @test find_first_errors(make_loop("items::Vector{Int}", "(index, other)")) == ["only a tuple, a pair or an array gives its parts, each pass of the loop gives Int"]
    @test find_first_errors(make_loop("items::Vector{Int}")) == []
end

@testset "`item in items` without a method of the program is an error" begin
    find_first_errors(text) = unique(last.(find_errors(ask_about(text))))
    hint = "`item in items` needs a method of the program, such as `function Base.in(item, items::Vector{T}) where {T}`, which the library has"
    @test find_first_errors("function f(items::Vector{Int}, item::Int)\n return item in items\nend") == ["there is no method in(Int, Vector{Int}); $hint"]
    @test find_first_errors("$ARRAY_LIBRARY\nfunction f(item::Int)\n return item in \"ab\"\nend") == ["there is no method in(Int, String); $hint"]
    # The run selects the method when only it knows the type of the item or of the array.
    for head in ("item, items::Vector{Int}", "item::Int, items")
        @test find_first_errors("$ARRAY_LIBRARY\nfunction f($head)\n return item in items\nend") == []
    end
end

"""
A program that makes arrays of many types of items from the numbers of a text, and describes what the functions give for them. Some items are equal by an own
`==`, some are equal and not identical, and a `NaN` is equal to no item.
"""
const ARRAY_PROGRAM = """
    struct Point
        x::Int
        y::Float64
    end
    mutable struct Box
        value::Int
    end
    # Two amounts are equal when they differ by a number of dozens.
    struct Amount
        value::Int
    end
    function Base.:(==)(first::Amount, second::Amount)
        return (first.value - second.value) % 12 == 0
    end
    function Base.isless(first::Amount, second::Amount)
        return mod(first.value, 12) < mod(second.value, 12)
    end
    # This `==` reads its two values in their order.
    function Base.:(==)(first::Amount, second::Int)
        return first.value < second
    end
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    mutable struct Square <: Shape
        size::Int
    end
    # A value with its own `in`.
    struct Span
        first::Int
        last::Int
    end
    function Base.in(number::Int, span::Span)
        return span.first <= number && number <= span.last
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

    function make_items(make::F, numbers::Vector{Int}, items::Vector{T})::Vector{T} where {F, T}
        for number in numbers
            push!(items, make(number)::T)
        end
        return items
    end
    function make_float(number::Int)
        if number == 7
            return 0.0 / 0.0
        elseif number == -7
            return -0.0
        end
        return number / 4
    end
    function make_open(number::Int, boxes::Vector{Box})::Any
        kind = mod(number, 7)
        if kind == 0
            return number
        elseif kind == 1
            return make_float(number)
        elseif kind == 2
            return string(number)
        elseif kind == 3
            return nothing
        elseif kind == 4
            return boxes[mod(number, 4) + 1]
        elseif kind == 5
            return Amount(number)
        end
        return UInt8(mod(number, 256))
    end

    # What each function gives for an array and for some items.
    function describe_items(items::Vector{T}, others::Vector{T})::String where {T}
        parts = [describe_changes(items)]
        for other in others
            push!(parts, string(other in items, " ", !in(other, items), " ", any(item -> item == other, items), " ", findfirst(item -> item === other, items), " ", findfirst(item -> item == other, items)))
        end
        return join_texts(parts, ", ")
    end
    # What the functions give that need no item of an exact type.
    function describe_changes(items::Vector{T})::String where {T}
        total = 0
        for place in eachindex(items)
            total = (total * 3 + place) % 1000
        end
        seen = T[]
        result = foreach(item -> push!(seen, item), items)
        parts = [string(isempty(items), " ", total, " ", result, " ", length(seen), " ", has_same_items(seen, items))]
        while !isempty(seen)
            count = length(seen) * 2 ÷ 3
            changed = resize!(seen, count)
            push!(parts, string(changed === seen, " ", length(seen), " ", has_same_items(seen, items)))
        end
        other = copy(items)
        cleared = empty!(other)
        foreach(item -> push!(other, item), items)
        push!(parts, string(cleared === other, " ", length(cleared), " ", has_same_items(cleared, items)))
        return join_texts(parts, ", ")
    end
    # Whether the items of an array are the first ones of another array.
    function has_same_items(some::Vector{T}, items::Vector{T})::Bool where {T}
        for index in eachindex(some)
            if some[index] !== items[index]
                return false
            end
        end
        return true
    end

    function run_numbers(text::String)
        numbers = read_numbers(text)
        others = [0, 1, 7, -7, 20, 255]
        return string(describe_items(numbers, others), "; ", describe_items(make_items(number -> UInt8(mod(number, 256)), numbers, UInt8[]), make_items(number -> UInt8(mod(number, 256)), others, UInt8[])), "; ",
            describe_items(make_items(make_float, numbers, Float64[]), make_items(make_float, others, Float64[])), "; ",
            describe_items(make_items(number -> Float32(make_float(number)), numbers, Float32[]), make_items(number -> Float32(make_float(number)), others, Float32[])), "; ",
            describe_items(make_items(number -> number > 3, numbers, Bool[]), [true, false]), "; ", describe_items(make_items(number -> Char(mod(number, 500)), numbers, Char[]), ['a', '\\x01', 'ĭ']))
    end
    function run_texts(text::String)
        numbers = read_numbers(text)
        others = [0, 1, 7, -7, 20]
        return string(describe_items(make_items(number -> string(number), numbers, String[]), make_items(number -> string(number), others, String[])), "; ",
            describe_items(make_items(number -> Symbol(string("s", number)), numbers, Symbol[]), [:s0, :s1, :s7]), "; ",
            describe_items(make_items(number -> (number % 3, string(number % 2)), numbers, Tuple{Int,String}[]), [(0, "0"), (1, "1"), (-1, "-1")]))
    end
    function run_structs(text::String)
        numbers = read_numbers(text)
        others = [0, 1, 7, -7, 20]
        boxes = [Box(0), Box(1), Box(2), Box(3)]
        references = [WeakRef(boxes[1]), WeakRef(boxes[2]), WeakRef(boxes[2])]
        make_point = number -> Point(number % 5, make_float(number))
        return string(describe_items(make_items(make_point, numbers, Point[]), make_items(make_point, others, Point[])), "; ",
            describe_items(make_items(number -> boxes[mod(number, 4) + 1], numbers, Box[]), [boxes[1], boxes[4], Box(0)]), "; ",
            describe_items(make_items(number -> Amount(number), numbers, Amount[]), make_items(number -> Amount(number), others, Amount[])), "; ",
            describe_changes(make_items(number -> references[mod(number, 3) + 1], numbers, WeakRef[])), "; ",
            describe_items(make_items(number -> [number::Int], numbers, Vector{Int}[]), [numbers, [0], Int[]]))
    end
    function run_open(text::String)
        numbers = read_numbers(text)
        boxes = [Box(0), Box(1), Box(2), Box(3)]
        squares = [Square(0), Square(1)]
        items = make_items(number -> make_open(number, boxes), numbers, Any[])
        shapes = make_items(number -> if_even(number, Circle(number), squares[mod(number, 4) ÷ 2 + 1]), numbers, Shape[])
        some = make_items(number -> if_even(number, nothing, number), numbers, Union{Nothing,Int}[])
        parts = [describe_changes(items), describe_changes(shapes), describe_changes(some)]
        push!(parts, string(7 in items, " ", 0.25 in items, " ", "2" in items, " ", nothing in items, " ", boxes[1] in items, " ", Amount(5) in items, " ", UInt8(6) in items, " ", (1, 2) in items))
        push!(parts, string(Circle(2) in shapes, " ", squares[1] in shapes, " ", Square(0) in shapes, " ", 1 in some, " ", nothing in some, " ", 1.0 in some))
        push!(parts, string(any(item -> item isa Amount, items), " ", findfirst(item -> item === nothing, items), " ", findfirst(shape -> shape isa Square, shapes), " ", findfirst(item -> item === nothing, some)))
        return join_texts(parts, "; ")
    end
    function if_even(number::Int, first, second)
        if number % 2 == 0
            return first
        end
        return second
    end
    # Only the run knows the types of the item and of the array.
    function has_item(item, items)
        return item in items
    end
    function run_unknown(text::String)
        lists = Any[read_numbers(text), Any[1, "a", nothing, Amount(3)], [0.5, 7.0], ["a", "1"], [Amount(5)], Any[]]
        parts = String[string(has_item(3, Span(1, 4)))]
        for items in lists
            for item in Any[1, 7.0, "a", nothing, 5, Amount(15)]
                push!(parts, string(has_item(item, items)))
            end
        end
        return join_texts(parts, " ")
    end
    # The value of the item stands before the other value in `==`.
    function run_order(text::String)
        numbers = read_numbers(text)
        amounts = make_items(number -> Amount(number), numbers, Amount[])
        test = in
        return string(5 in amounts, " ", -5 in amounts, " ", 3 in Span(length(numbers), 9), " ", in(3, Span(0, length(numbers))), " ", test(3, numbers), " ", test(3, Span(1, 4)), " ", (3 in numbers) == true)
    end
    """

"""
A program that sorts arrays. The items of `Point` with an equal key show that two equal items keep their places to each other, also with `rev`.
"""
const ORDER_PROGRAM = """
    # The digits of the numbers give the sorted array, and the result is the same array.
    function describe_order(items::Vector{T}, sorted::Vector{T})::String where {T}
        parts = [string(sorted === items)]
        for item in items
            push!(parts, string(item))
        end
        return join_texts(parts, " ")
    end
    function describe_each(describe_item::F, items::Vector{T})::String where {F, T}
        parts = String[]
        foreach(item -> push!(parts, describe_item(item)::String), items)
        return join_texts(parts, " ")
    end
    function describe_points(points::Vector{Point})
        return describe_each(point -> string(point.x, "/", point.y), points)
    end
    function run_order_of_numbers(text::String)
        numbers = read_numbers(text)
        floats = make_items(make_float, numbers, Float64[])
        singles = make_items(number -> Float32(make_float(number)), numbers, Float32[])
        bytes = make_items(number -> UInt8(mod(number, 256)), numbers, UInt8[])
        flags = make_items(number -> number > 3, numbers, Bool[])
        characters = make_items(number -> Char(mod(number, 500)), numbers, Char[])
        parts = [describe_order(floats, sort!(floats)), describe_order(floats, sort!(floats; rev = true)), describe_order(singles, sort!(singles)), describe_order(bytes, sort!(bytes; by = byte -> byte & 15)),
            describe_order(flags, sort!(flags)), describe_order(characters, sort!(characters; rev = true)), describe_order(numbers, sort!(numbers; lt = (a, b) -> a > b, by = number -> number ÷ 3)),
            describe_order(numbers, sort!(numbers; by = number -> number % 4, rev = true)), describe_order(numbers, sort!(numbers)), describe_order(numbers, sort!(numbers; rev = true)), describe_order(numbers, sort!(numbers; lt = <))]
        return join_texts(parts, "; ")
    end
    function run_order_of_texts(text::String)
        numbers = read_numbers(text)
        texts = make_items(number -> string(number), numbers, String[])
        names = make_items(number -> Symbol(string("s", number)), numbers, Symbol[])
        parts = [describe_order(texts, sort!(texts)), describe_order(names, sort!(names; rev = true)), describe_order(texts, sort!(texts; by = ncodeunits)), describe_order(texts, sort!(texts; by = ncodeunits, rev = true)), describe_order(names, sort!(names; by = name -> ncodeunits(string(name))))]
        return join_texts(parts, "; ")
    end
    function run_order_of_structs(text::String)
        numbers = read_numbers(text)
        points = make_items(number -> Point(number % 5, number / 2), numbers, Point[])
        amounts = make_items(number -> Amount(number), numbers, Amount[])
        parts = String[describe_points(sort!(points; by = point -> point.x))]
        push!(parts, describe_points(sort!(points; by = point -> point.x, rev = true)))
        push!(parts, describe_points(sort!(points; lt = (first, second) -> first.y < second.y)))
        push!(parts, describe_points(sort!(points; lt = (first, second) -> abs(first) < abs(second), by = point -> point.x, rev = true)))
        push!(parts, describe_points(sort!(points; by = point -> Amount(point.x))))
        for sorted in [sort!(copy(amounts)), sort!(copy(amounts); rev = true), sort!(amounts; by = amount -> amount.value)]
            push!(parts, describe_each(amount -> string(amount.value), sorted))
        end
        items = make_items(number -> number, numbers, Any[])
        sort!(items; by = item -> -(item::Int))
        push!(parts, describe_each(item -> string(item), items))
        return join_texts(parts, "; ")
    end
    function run_wrong_order(text::String)
        numbers = read_numbers(text)
        sort!(numbers; lt = (a, b) -> a - b)
        return string(length(numbers))
    end
    function run_no_order(text::String)
        points = make_items(number -> Point(number % 5, number / 2), read_numbers(text), Point[])
        try
            sort!(points)
        catch exception
            return string(typeof(exception))
        end
        return string(length(points))
    end
    """

"""
The calls that the cells of ProjecturEd make: the arrays of their dependencies, of their dependents, and of the tasks that can write. The types have the
fields of the cells.
"""
const CELL_PROGRAM = """
    abstract type AbstractCell end
    mutable struct Cell <: AbstractCell
        value
        dependents::Vector{WeakRef}
    end
    struct Dependency
        cell::AbstractCell
        place::Int
    end
    struct ForeignWrite
        task::Task
        number::Int
    end

    # Fill the places of the dependents that the garbage collector cleared, and keep the others in their order.
    function clean_dependents!(cell::Cell)
        dependents = cell.dependents
        isempty(dependents) && return 0
        kept = 0
        for index in eachindex(dependents)
            reference = dependents[index]
            if reference.value !== nothing
                kept = kept + 1
                dependents[kept] = reference
            end
        end
        resize!(dependents, kept)
        return kept
    end
    function find_dependent(cell::Cell, reader)
        return findfirst(entry -> entry.value === reader, cell.dependents)
    end
    function remove_dependent!(cell::Cell, reader)
        place = find_dependent(cell, reader)
        place === nothing && return false
        last = pop!(cell.dependents)
        if place <= length(cell.dependents)
            cell.dependents[place] = last
        end
        return true
    end
    # The cells of the dependencies, each one time, with the last place first.
    function list_cells(dependencies::Vector{Dependency})::Vector{AbstractCell}
        repeats = copy(dependencies)
        sort!(repeats; by = dependency -> dependency.place, rev = true)
        cells = AbstractCell[]
        foreach(repeats) do dependency
            any(cell -> cell === dependency.cell, cells) || push!(cells, dependency.cell)
        end
        return cells
    end
    function run_cells(text::String)
        numbers = read_numbers(text)
        cells = [Cell(0, WeakRef[]), Cell(1, WeakRef[]), Cell(2, WeakRef[]), Cell(3, WeakRef[])]
        dependencies = Dependency[]
        parts = String[]
        for place in eachindex(numbers)
            cell = cells[mod(numbers[place], 4) + 1]
            push!(dependencies, Dependency(cell, numbers[place]))
            if numbers[place] % 3 == 0
                push!(cell.dependents, WeakRef(nothing))
            else
                push!(cell.dependents, WeakRef(cells[mod(place, 4) + 1]))
            end
        end
        for cell in cells
            before = length(cell.dependents)
            found = find_dependent(cell, cells[2])
            missed = find_dependent(cell, dependencies)
            removed = remove_dependent!(cell, cells[3])
            push!(parts, string(before, " ", found, " ", missed, " ", removed, " ", clean_dependents!(cell), " ", any(entry -> entry.value === nothing, cell.dependents), " ", length(cell.dependents)))
        end
        for cell in list_cells(dependencies)
            push!(parts, string((cell::Cell).value))
        end
        total = 0
        foreach(dependency -> (total = total + dependency.place), dependencies)
        resize!(dependencies, length(dependencies) ÷ 2)
        push!(parts, string(total, " ", length(dependencies), " ", isempty(empty!(dependencies)), " ", isempty(cells)))
        return join_texts(parts, ", ")
    end
    function drop_reader!(readers::Vector{WeakRef}, reader)
        place = findfirst(entry -> entry.value === reader, readers)
        place === nothing && return false
        readers[place] = readers[length(readers)]
        resize!(readers, length(readers) - 1)
        return true
    end
    function run_readers(text::String)
        cells = [Cell(0, WeakRef[]), Cell(1, WeakRef[]), Cell(2, WeakRef[])]
        readers = make_items(number -> WeakRef(cells[mod(number, 3) + 1]), read_numbers(text), WeakRef[])
        parts = String[]
        while drop_reader!(readers, cells[2])
            push!(parts, describe_each(entry -> string(((entry::WeakRef).value::Cell).value), readers))
        end
        return join_texts(parts, ", ")
    end
    function run_tasks(text::String)
        numbers = read_numbers(text)
        tasks = Task[]
        writes = ForeignWrite[]
        for number in numbers
            task = @async number + 1
            push!(tasks, task)
            push!(writes, ForeignWrite(task, number))
        end
        other = @async 0
        parts = String[string(other in tasks, " ", any(task -> task === other, tasks), " ", current_task() in tasks, " ", isempty(tasks))]
        for task in tasks
            place = findfirst(write -> write.task === task, writes)::Int
            push!(parts, string(task in tasks, " ", any(write -> write.task === task, writes), " ", place, " ", writes[place].number, " ", fetch(task)))
        end
        kept = copy(writes)
        empty!(writes)
        push!(parts, string(length(kept), " ", length(writes), " ", isempty(writes)))
        return join_texts(parts, ", ")
    end
    """

"A program whose functions change the array that a function of the library reads, and calls that throw."
const CHANGE_PROGRAM = """
    function run_growth(text::String)
        numbers = read_numbers(text)
        count = length(numbers)
        foreach(number -> length(numbers) < 2 * count && push!(numbers, number + 1), numbers)
        has_ten = any(numbers) do number
            length(numbers) < 3 * count && push!(numbers, 10)
            return number == 10
        end
        steps = 0
        for index in eachindex(numbers)
            steps = steps + 1
            push!(numbers, index)
        end
        found = findfirst(numbers) do number
            push!(numbers, 1000)
            return number == 1000
        end
        return string(count, " ", has_ten, " ", steps, " ", length(numbers), " ", found)
    end
    function run_shrink(text::String)
        numbers = read_numbers(text)
        steps = 0
        foreach(numbers) do number
            steps = steps + 1
            pop!(numbers)
        end
        return string(steps, " ", length(numbers))
    end
    # The values of the loop are the places from before the first pass, so the loop comes to a place that the array has no more.
    function run_lost_place(text::String)
        numbers = read_numbers(text)
        total = 0
        for index in eachindex(numbers)
            total = total + numbers[index]
            pop!(numbers)
        end
        return string(total)
    end
    function run_one_read(text::String)
        numbers = read_numbers(text)
        reads = 0
        function read_array()
            reads = reads + 1
            return numbers
        end
        total = 0
        for index in eachindex(read_array()::Vector{Int})
            numbers = Int[]
            index == 3 && continue
            total = total + index
            index = 100
        end
        return string(reads, " ", total)
    end
    # Julia gives a new place any bits, so the program writes the place before it reads it.
    function make_longer(items::Vector{T}, item::T)::String where {T}
        before = copy(items)
        changed = resize!(items, 2 * length(before) + 5)
        for place in length(before)+1:length(items)
            items[place] = item
        end
        push!(items, item)
        place = findfirst(other -> other === item, items)
        return string(changed === items, " ", length(items), " ", has_same_items(before, items), " ", place, " ", items[length(items)] === item)
    end
    function run_longer(text::String)
        numbers = read_numbers(text)
        bytes, floats, characters, answers = UInt8[], Float64[], Char[], Bool[]
        for number in numbers
            push!(bytes, UInt8(mod(number, 256)))
            push!(floats, number / 2)
            push!(characters, Char(UInt8(mod(number, 256))))
            push!(answers, number > 3)
        end
        parts = [make_longer(numbers, 5000), make_longer(bytes, UInt8(255)), make_longer(floats, 0.25), make_longer(characters, 'é'), make_longer(answers, true)]
        return join_texts(parts, ", ")
    end
    function run_places_without_item(text::String)
        count = length(read_numbers(text))
        values, words = Vector{Any}(undef, count + 4), Vector{String}(undef, count + 4)
        values[1] = count
        words[1] = "first"
        words[3] = "third"
        parts = String[]
        while length(words) > 1
            resize!(values, length(values) - 1)
            resize!(words, length(words) - 1)
            push!(parts, string(length(values), " ", isassigned(values, 1), " ", isassigned(values, 2), " ", length(words), " ", isassigned(words, 1), " ", isassigned(words, 2), " ", isassigned(words, 3)))
        end
        values = Vector{Any}(undef, count)
        return string(join_texts(parts, ", "), " ", words[1], " ", length(empty!(values)))
    end
    function run_negative_size(text::String)
        numbers = read_numbers(text)
        return string(length(resize!(numbers, -1)))
    end
    function run_no_test(text::String)
        numbers = make_items(number -> number, read_numbers(text), Any[])
        return string(any(number -> number, numbers))
    end
    function run_no_test_in_search(text::String)
        numbers = read_numbers(text)
        return string(findfirst(number -> nothing, numbers))
    end
    function run_thrown(text::String)
        numbers = read_numbers(text)
        foreach(number -> number > 3 && error(string("the number ", number)), numbers)
        return string(length(numbers))
    end
    """

"The groups that the functions for arrays need, and the functions of the programs of the tests that stock Julia needs too."
const KNOWN_TEXT = string(ARRAY_LIBRARY, read_library_group("text.gl"), read_library_group("character.gl"), TEXT_FUNCTIONS)

"Random numbers as a text, with a space behind each one. Most of them are small, so that some are equal."
draw_numbers(random) = join(string(rand(random, rand(random) < 0.8 ? (-9:20) : (-1000:1000)), " ") for _ in 1:rand(random, 0:rand(random, (3, 8, 60))))

const NUMBER_TEXTS = let random = MersenneTwister(1)
    ["", "0 ", "7 7 -7 ", "3 7 5 -7 1 1 1 0 ", (draw_numbers(random) for _ in 1:20)...]
end

@testset "the functions give what those of stock Julia give: $(join(names, ", "))" for (text, names) in (
        ARRAY_PROGRAM => ["run_numbers", "run_texts", "run_structs", "run_open", "run_unknown", "run_order"],
        ARRAY_PROGRAM * ORDER_PROGRAM => ["run_order_of_numbers", "run_order_of_texts", "run_order_of_structs", "run_wrong_order", "run_no_order"],
        ARRAY_PROGRAM * ORDER_PROGRAM * CELL_PROGRAM => ["run_cells", "run_readers", "run_tasks"],
        ARRAY_PROGRAM * CHANGE_PROGRAM => ["run_growth", "run_shrink", "run_lost_place", "run_one_read", "run_longer", "run_places_without_item", "run_negative_size", "run_no_test", "run_no_test_in_search", "run_thrown"])
    calls = [name => numbers for name in names for numbers in NUMBER_TEXTS]
    for is_direct in (false, true)
        @test find_differences(compile_program(KNOWN_TEXT * text; is_direct), TEXT_FUNCTIONS * text, calls) == []
    end
end

@testset "`findfirst` takes only a function, as in Julia, and `any` takes each value that can be called" begin
    text = """
        struct Limit
            value::Int
        end
        function (limit::Limit)(number::Int)
            return number > limit.value
        end
        function f(numbers::Vector{Int})
            return ACTION(Limit(3), numbers)
        end
        """
    find_first_errors(action) = last.(find_errors(ask_about("$ARRAY_LIBRARY\n$(replace(text, "ACTION" => action))")))
    @test find_first_errors("any") == [] && find_first_errors("foreach") == []
    @test find_first_errors("findfirst") == ["there is no findfirst(Limit, Vector{Int}); findfirst exists as findfirst(AbstractVector{Bool}), findfirst(Function, AbstractVector)"]
end

"What Julia has and the language does not have yet. Each one stops with a reason, and gives no wrong result."
const LIMIT_PROGRAM = """
    function run_longer_texts(text::String)
        return string(length(resize!(["a", "b", "c"], ncodeunits(text))))
    end
    function run_texts_without_item(text::String)
        return string(length(resize!(Vector{String}(undef, 3), ncodeunits(text))))
    end
    """

@testset "the limits have a reason" begin
    program = compile_program(KNOWN_TEXT * LIMIT_PROGRAM)
    results = run_calls(program, ["run_longer_texts" => "abc", "run_longer_texts" => "abcd", "run_texts_without_item" => "a"])
    @test (results[1].outcome, results[1].text) == (Giulia.passed, "3")
    @test (results[2].outcome, results[2].text) == (Giulia.stopped, "`resize!` can not make an array longer yet when its items are more than bits; write `push!` for each new item")
    @test (results[3].outcome, results[3].exception) == (Giulia.stopped, "UndefRefError")
end

@testset "a new place of a longer array has the value 0" begin
    program = compile_program(KNOWN_TEXT * """
        function run_new_places(text::String)
            count = ncodeunits(text)
            numbers = [7]
            for step in 1:100   # the array also uses places again that had other values
                foreach(number -> push!(numbers, number), [8, 9, 10])
                resize!(resize!(numbers, 1), count)
            end
            floats, bytes, answers = resize!([1.5], count), resize!([UInt8(7)], count), resize!([true], count)
            return string(numbers[1], numbers[2], numbers[count], " ", floats[2], floats[count], " ", bytes[2], bytes[count], " ", answers[2], answers[count])
        end
        """)
    result = only(run_calls(program, ["run_new_places" => "abcd"]))
    @test (result.outcome, result.text) == (Giulia.passed, "700 0.00.0 00 falsefalse")
end

@testset "the compiler knows what the functions do" begin
    program = ask_about("$KNOWN_TEXT\n" * """
        function read_all(items::Vector{Int})
            total = 0
            for index in eachindex(items)
                total = total + items[index]
            end
            return total
        end
        function count_places(items::Vector{Int})
            count = 0
            for index in eachindex(items)
                count = count + 1
            end
            return count
        end
        function find_number(items::Vector{Int}, item::Int)
            return item in items
        end
        function is_without_items(items::Vector{Any})
            return isempty(items)
        end
        function find_open(items::Vector{Any}, item)
            return any(other -> other === item, items)
        end
        """)
    @test find_errors(program) == []
    read_facts(slot) = Compiler.read_summary(get_answer(program, Compiler.ASK_SUMMARY, slot))
    # An array of open values can have a place without a value.
    for (slot, thrown) in ("count_places(Vector{Int})" => [], "find_number(Vector{Int}, Int)" => [], "is_without_items(Vector{Any})" => [], "find_open(Vector{Any}, Any)" => ["UndefRefError"], "read_all(Vector{Int})" => ["BoundsError"])
        @test read_facts(slot).thrown == thrown
    end
    for slot in ("count_places(Vector{Int})", "find_number(Vector{Int}, Int)", "is_without_items(Vector{Any})")
        @test read_facts(slot).values[Compiler.FACT_EXACT_TYPES] == Compiler.FACT_YES
    end
end

@testset "an edit of a method of `in` runs only the tests that call it" begin
    make_method(body, type) = "function Base.in(item::Int, span::$type)::Bool\n    return $body\nend\n"
    program = """
        struct Span
            first::Int
            last::Int
        end
        function call_with(f, item, items)
            return f(item, items)
        end
        function test_span()
            return 2 in Span(1, 3)
        end
        function test_open()
            return call_with(in, 2, Span(1, 3))::Bool
        end
        function test_places()
            count = 0
            for index in eachindex([5, 6, 7])
                count = count + index
            end
            return count == 6
        end
        """
    mktempdir() do folder
        with_new_server(folder; seed = 1) do send
            ask(arguments...; input = "") = last(send(arguments...; input))
            find_failed(answer) = Set(String(found.captures[1]) for found in eachmatch(r"\{\"test\": \"test_(\w+)\(\)\", \"outcome\": \"failed\"", answer))
            answer = ask("set", "main"; input = program)
            @test contains(answer, "there is no method in(Int, Span); `item in items` needs a method of the program")
            answer = ask("set", "main"; input = make_method("span.first <= item && item <= span.last", "Span"))
            @test contains(answer, "\"passed\": 3")
            answer = ask("set", "main"; input = make_method("item < span.first", "Span"))
            @test find_failed(answer) == Set(["span", "open"])
            for reference in ("in", "Base.in", "Base.:in", "in(Int, Span)")
                @test contains(ask("show", "main", reference), "function Base.in(item::Int, span::Span)::Bool")
            end
            @test contains(ask("delete", "main", "in(Int, Span)"), "there is no method in(Int, Span)")
        end
    end
end
