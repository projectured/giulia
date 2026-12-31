# A list from a rule in brackets, such as `[x * x for x in items if x > 1]` and `Item[… for …]`. Stock Julia runs the same programs, and each list has its elements and its type there.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const RULE_LIBRARY = join(map(read_library_group, ["pair.gl", "set.gl", "dictionary.gl", "reference.gl", "output.gl", "some.gl", "order.gl", "fold.gl", "number.gl", "list.gl", "range.gl", "array.gl",
                                                   "function.gl", "text.gl", "character.gl", "type.gl", "substring.gl", "trim.gl", "search.gl", "sum.gl", "conversion.gl", "iterator.gl", "view.gl"]), "\n")
# The lists without an element whose type only the run knows, for `items = Any[]`, with the type of each one. This is the type that the compiler of Giulia knows for the element. Stock Julia takes
# the type that its own type analysis finds: `Vector{Any}` for `[x + 0.5 for x in items]`.
const EMPTY_LISTS = [
    "[x for x in items]" => "Vector{Any}",
    "[x + 0.5 for x in items]" => "Vector{Float64}",
    "[string(x) for x in items]" => "Vector{String}",
    "[(x, 1) for x in items]" => "Vector{Tuple{Any, Int64}}",
    "[(place, x) for (place, x) in enumerate(items)]" => "Vector{Tuple{Int64, Any}}",
    "[x::Int for x in items]" => "Vector{Int64}",
    "[Label(string(x)) for x in items]" => "Vector{Label}",
    "[keep_large(x) for x in Int[]]" => "Vector{Union{Nothing, Int64}}",
    "[make_large(x) for x in Int[]]" => "Vector{Any}",
    "[x for x in Item[]]" => "Vector{Item}",
    "[x for x in items if x isa Int]" => "Vector{Int64}",
    "[x.text for x in items if x isa Label]" => "Vector{String}",
    "[x for x in items if x isa Real]" => "Vector{Real}",
    "[x for x in Union{Nothing, Int}[] if x !== nothing]" => "Vector{Int64}",
    "[x for x in Union{Nothing, Int}[] if 3 !== nothing]" => "Vector{Union{Nothing, Int64}}",
    "[string(x) for x in items if 3 !== nothing for y in 1:2 if y > 1]" => "Vector{String}",
    "[x for x in items for y in 1:2 if x isa Int]" => "Vector{Int64}",
    "[(x, y) for x in items for y in 1:2 if y != x]" => "Vector{Tuple{Any, Int64}}",
    "[x.text for x in Label[]]" => "Vector{String}",
]
# The elements of the lists whose type only the run knows. The list with their type is the nearest one above them all.
const JOINED_LISTS = [
    "1, 2",
    "1, nothing",
    "nothing, 1, \"a\"",
    "nothing, nothing",
    "1, 2.5",
    "1, 2.5, nothing",
    "Int8(1), 1",
    "UInt8(1), 1",
    "true, 1",
    "1.5f0, 2.5",
    "2.5f0, UInt8(1)",
    "'a', \"a\"",
    ":a, :b",
    ":a, \"b\"",
    "Label(\"a\"), Mark(1)",
    "Label(\"a\"), Mark(1), nothing",
    "nothing, Mark(1), Label(\"a\")",
    "Label(\"a\"), 1",
    "Box{Int}(1), Box{Int}(2)",
    "Box{Int}(1), Box{String}(\"a\")",
    "Box{Int}(1), Box{String}(\"a\"), Box{Any}(1), nothing",
    "Square{Int}(1), Circle{Int}(2)",
    "Square{Int}(1), Circle{String}(\"a\")",
    "Square{Int}(1), Square{String}(\"a\"), Circle{Int}(1)",
    "Square{Int}(1), Circle{Int}(1), Circle{String}(\"a\"), Mark(1)",
    "(1, 2), (3, 4)",
    "(1,), (\"a\",)",
    "(1, 2), (1,)",
    "(1,), (1, 2)",
    "(), (1,)",
    "(), (\"a\", 1)",
    "(1, \"a\"), (1,)",
    "(1, 2), (1, 2.5), (nothing, 1)",
    "(1,), 2",
    "(1, 2, 3), (1,), (1, \"a\")",
    "(1,), (1, 2), (1, 2, \"a\")",
    "((1, 2), 3), ((1,), 3)",
    "(1, 2), ()",
    "(1, nothing), (nothing, 1), nothing",
    "(1, [1]), (1, [\"a\"])",
    "(a = 1,), (a = 2,)",
    "(a = 1,), (a = 1, b = 2)",
    "(a = 1,), (1,)",
    "[1], [2]",
    "[1], [\"a\"]",
    "[1], 1:2",
    "[\"a\"], 1:2",
    "1:2, 1:2:3",
    "[1], [\"a\"], 1:2",
    "1:2, [1], nothing",
    "[1], 1",
    "Int, String",
    "Int, Vector",
    "Int, 1",
    "Vector, Union{Nothing, Int}, Int",
]
const RULE_PROGRAM = """
    abstract type Item end
    struct Label <: Item
        text::String
    end
    struct Mark <: Item
        place::Int
    end
    struct Box{T}
        value::T
    end
    abstract type Shape{T} end
    struct Square{T} <: Shape{T}
        side::T
    end
    struct Circle{T} <: Shape{T}
        radius::T
    end
    mutable struct Counter
        count::Int
    end
    function count_up!(counter::Counter)::Int
        counter.count = counter.count + 1
        return counter.count
    end
    function open_value(value)::Any
        return value
    end
    function show_list(items::A)::String where {A}
        return string(typeof(items), items)
    end
    function read_numbers(text::String)::Vector{Int}
        return [Int(character) - 48 for character in text if character != ' ']
    end
    function wrap_all(items::Vector{T}) where {T}
        return [Box{T}(item) for item in items]
    end
    function pick(items::Vector{T}, test::F)::Vector{T} where {T, F}
        return [item for item in items if test(item)]
    end

    function run_exact(text::String)
        numbers = read_numbers(text)
        half = 0.5
        parts = String[show_list(numbers), show_list([x * x for x in numbers]), show_list([x * half for x in numbers if x > 2])]
        push!(parts, show_list([string(x) for x in numbers if x > 1 && x != 4]))
        push!(parts, show_list([(x, x > 2) for x in numbers]))
        push!(parts, show_list([(count = x, text = string(x)) for x in numbers]))
        push!(parts, show_list([character for character in text]))
        push!(parts, show_list([place for place in eachindex(numbers) if numbers[place] > 2]))
        push!(parts, show_list([numbers[place] for place in length(numbers):-1:1]))
        push!(parts, show_list([place for place in 1:2:length(numbers)]))
        push!(parts, show_list([a + b for (a, b) in [(x, x + 1) for x in numbers]]))
        push!(parts, show_list([part for part in (1, 2, 3) if part != 2]))
        push!(parts, show_list([nothing for x in numbers]))
        push!(parts, show_list([:name for x in numbers]))
        push!(parts, show_list(wrap_all(numbers)))
        push!(parts, show_list(wrap_all(String["a", "b"])))
        push!(parts, show_list(pick(numbers, x -> x > 2)))
        push!(parts, show_list(pick(String["a", "bc"], x -> ncodeunits(x) == 1)))
        return join_texts(parts, "; ")
    end
    function run_nested(text::String)
        numbers = read_numbers(text)
        parts = String[show_list([(x, y) for x in numbers for y in 1:x])]
        push!(parts, show_list([(x, y, z) for x in numbers if x < 4 for y in x:4 if y != 3 for z in (true, false)]))
        push!(parts, show_list([[y * x for y in 1:x if y != 2] for x in numbers]))
        push!(parts, show_list([[z for z in 1:y] for x in 1:2 for y in x:3]))
        # The inner loop has the variable of the outer one, and the variable outside keeps its value.
        x = 100
        push!(parts, show_list([x for x in [x + y for y in numbers] if x > 101]))
        push!(parts, show_list([length([y for y in numbers if y < x]) for x in numbers]))
        push!(parts, string(x))
        return join_texts(parts, "; ")
    end
    function run_typed(text::String)
        numbers = read_numbers(text)
        parts = String[show_list(Float64[x for x in numbers]), show_list(Any[x for x in numbers if x > 1]), show_list(Union{Nothing, Int}[x for x in numbers])]
        push!(parts, show_list(Item[Mark(x) for x in numbers]))
        push!(parts, show_list(Vector{Int}[[x, x] for x in numbers]))
        push!(parts, show_list(Int[x for x in Any[1, 2.0, true, "a", nothing] if x isa Real]))
        push!(parts, show_list(String[x.text for x in Any[Label("a"), Mark(1), Label("b")] if x isa Label]))
        push!(parts, show_list(Tuple{Int, String}[(x, string(y)) for x in numbers for y in 1:2 if x != y]))
        push!(parts, show_list(Function[y -> x + y for x in numbers][1](10)))
        push!(parts, show_list(Box{Int}[Box{Int}(x) for x in numbers]))
        push!(parts, show_list(Int[x for x in open_value(numbers)]))
        push!(parts, show_list(Int32[x for x in numbers]))
        return join_texts(parts, "; ")
    end
    # An empty list has the type of its rule.
    function run_empty(text::String)
        numbers = Int[]
        parts = String[show_list([x for x in numbers]), show_list([string(x) for x in numbers]), show_list([x / 2 for x in numbers if x > 1]), show_list(Any[x for x in numbers]), show_list([x for x in 1:0])]
        push!(parts, show_list([(x, y) for x in numbers for y in text]))
        push!(parts, show_list([[x] for x in numbers]))
        push!(parts, show_list(Item[x for x in Item[]]))
        push!(parts, show_list([x for x in 1:3 if x > 5]))
        return join_texts(parts, "; ")
    end
    # The order of the calls, the variables of a closure, and a list as a part of another value.
    function run_order(text::String)
        numbers = read_numbers(text)
        counter = Counter(0)
        parts = String[show_list([(count_up!(counter), x) for x in numbers if count_up!(counter) > 2])]
        actions = [() -> x * 10 + count_up!(counter) for x in numbers]
        push!(parts, show_list([action() for action in actions]))
        push!(parts, string(length([x for x in numbers if x > 2]) > 1 && [x for x in numbers][1] == 1))
        push!(parts, string(length([x for x in numbers]), [x for x in numbers][end], numbers[[x for x in 1:length(numbers)][end]], (count_up!(counter), [count_up!(counter) for x in 1:2], count_up!(counter))))
        for item in [x + 1 for x in numbers if x != 3]
            push!(parts, string(item))
        end
        total = 0
        for x in numbers
            total = total + length([y for y in 1:x])
        end
        # The list of a rule grows while the rule reads the list of an earlier pass.
        lists = Vector{Int}[Int[]]
        for x in numbers
            push!(lists, [y + 1 for y in lists[end]])
            push!(lists[end], x)
        end
        push!(parts, string(total, lists))
        return join_texts(parts, "; ")
    end
    function read_error(call::F)::String where {F}
        try
            return show_list(call())
        catch exception
            exception isa MethodError && return "MethodError"
            io = IOBuffer()
            showerror(io, exception)
            return string(nameof(typeof(exception)), ": ", String(Base.take!(io)))
        end
    end
    function run_errors(text::String)
        numbers = read_numbers(text)
        counter = Counter(0)
        parts = String[read_error(() -> [numbers[x + 1] + count_up!(counter) for x in eachindex(numbers)]), string(counter.count)]
        push!(parts, read_error(() -> Int[x for x in Any[1, 2.5]]))
        push!(parts, read_error(() -> Int[x for x in Any[1, "a"]]))
        push!(parts, read_error(() -> [div(1, x - 2) for x in numbers]))
        push!(parts, read_error(() -> [x for x in 1:0:3]))
        push!(parts, read_error(() -> Int8[x * 100 for x in numbers]))
        push!(parts, read_error(() -> Any[x for x in open_value(numbers) if open_value(x)]))
        return join_texts(parts, "; ")
    end
    function double(x::Int)
        return 2 * x
    end
    function add_all(numbers::Vector{Int}, changed::Vector{Int} = [double(x) for x in numbers]; texts::Vector{String} = String[string(x) for x in changed if x > 2])
        sum = 0
        for number in changed
            sum = sum + number
        end
        return string(sum, texts)
    end
    # The variables of a list exist only in it, and the values of its first loop come before them.
    function run_scopes(text::String)
        numbers = read_numbers(text)
        parts = String[add_all(numbers), add_all(numbers, [4, 1]), add_all(numbers; texts = [string(double, "") for double in ["a"]])]
        append!(parts, [show_list([double + 1 for double in numbers]), string(double(4))])
        append!(parts, [show_list([numbers + 1 for numbers in numbers]), show_list(numbers)])
        push!(parts, show_list([x + y for x in numbers for y in [x for x in 1:x]]))
        push!(parts, show_list([(x, y) for x in ["ab", "c"] for x in x for y in [string(x)]]))
        for x in numbers
            append!(parts, [show_list([x for x in 1:x if x != 2]), string(x)])
        end
        adds = [y -> y + x + count for (count, x) in [(1, 2), (3, 4)]]
        push!(parts, string(adds[1](10), adds[2](10)))
        return join_texts(parts, "; ")
    end
    # The element gives the last variable a new value, and a part of a list has a variable of its own with the name of an outer one.
    function run_changes(text::String)
        numbers = read_numbers(text)
        parts = String[show_list([(x = x + 1; x) for x in numbers]), show_list([(before = y; y = 9; before + x) for x in numbers for y in 1:2])]
        append!(parts, [show_list([(add = () -> (x = x + 9; 1); add(); x) for x in numbers]), show_list([(before = x; x = 9; before) for x in numbers for x in 3:4])])
        append!(parts, [show_list([x + y for x in numbers for y in (x = x + 5; 1:2)]), show_list([(before = x; let x = 7; x = x + 1; before = before + x; end; before + x) for x in numbers for y in 1:2])])
        append!(parts, [show_list([sum_all([(y = y + 1; x + y) for y in 1:x]) for x in numbers for z in 1:2]), show_list([x for x in numbers if x > 1 for x in 5:6 if (y = x; y > 5)])])
        append!(parts, [show_list([describe_failure(() -> error(string(x)), x) for x in numbers for y in 1:2]), show_list([try; x > 2 ? x : error("small"); catch x; x isa ErrorException ? 0 : 1; end for x in numbers])])
        return join_texts(parts, "; ")
    end
    const limit = 100
    # A test is a function of its own, so no other part of the list sees its variables. It can change a variable of the function.
    function run_tests(text::String)
        numbers = read_numbers(text)
        half = 5
        parts = String[show_list([limit + x for x in numbers if (limit = x; limit > 1)]), show_list(Int[limit + x + y for x in numbers if (limit = x; true) for y in 1:2 if (limit = 3 - y; limit < 2)])]
        append!(parts, [show_list([x for x in numbers if (twice = 2 * x; 3 < twice < 9)]), show_list([(twice = x; twice + 1) for x in numbers if (twice = 2 * x; 3 < twice < 9)])])
        append!(parts, [show_list([x + half for x in numbers if (half = 2 * x; 3 < half < 9)]), string(half), show_list([x for x in numbers if (add = y -> (sum = x + y; sum); add(1) > 2)])])
        append!(parts, [show_list([x for x in Any[1, text, 3] if (y = x; x isa Int)]), show_list([x + 1 for x in Any[1, text, 3] if (y = 2; x isa Int && x < y)]), show_list(find_large(3)), show_list(find_large(1, [5]))])
        for turn in numbers
            push!(parts, show_list([try; y > 1 ? y : error("small"); catch part; 0; end for y in 1:3 if (part = y + turn; part > 2)]))
        end
        reads = [() -> x for x in 1:3 if (read = () -> (y = x; y); read() > 1)]
        push!(parts, string(reads[1](), reads[2](), " ", take_later(5), " ", take_later(5, 6)))
        return join_texts(parts, "; ")
    end
    # A default value changes no argument before it, but its closures and lists have variables of their own, which can also have the name of such an argument.
    function find_large(first::Int, large::Vector{Int} = [x for x in 1:5 if (y = x + first; y > 5)])
        return large
    end
    function call_with(work::F, value::Int)::Int where {F}
        return work(value)
    end
    function take_later(first::Int, second::Int = call_with(part -> (sum = part + first; sum), 10), third::Int = call_with(first -> (first = first + second; first), 100), others::Vector{Int} = [(first = 2 * first; first) for first in 1:3])
        return string(first, " ", second, " ", third, " ", length(others), others[3])
    end
    function describe_failure(call::F, x::Int)::String where {F}
        try
            call()
        catch x
            return string(x isa ErrorException)
        end
        return string(x)
    end
    function keep_large(x::Int)
        if x > 2
            return x
        end
        return nothing
    end
    function make_large(x::Int)::Any
        if x > 2
            return x
        end
        return string(x)
    end
    function keep_all(items::A) where {A}
        return [item for item in items]
    end
    function show_parts(items::Vector{T}) where {T}
        first_items = [item for item in items]
        boxes = [Box{T}(item) for item in items if item != 9]
        parts = String[show_list([(item, count) for item in items for count in 1:2]), show_list(first_items), show_list(boxes), show_list([[item] for item in items])]
        return join_texts(parts, "; ")
    end
    # Only the run knows the types of the elements, and the list has the nearest type above them all.
    function run_joined(text::String)
        lists = Vector{Any}[$(join(("Any[$list]" for list in JOINED_LISTS), ", "))]
        list = lists[parse(Int, text)]
        parts = String[show_list([x for x in list]), show_list([x for x in list if x !== nothing]), show_list([(x, 1) for x in list for y in 1:2 if !(x isa Type)])]
        # The run finds the names of a tuple in a type that a text of the program has, and these two lists give it.
        append!(parts, [string(typeof([x for x in reverse(list)])), show_list([(a = 1,)]), show_list([(a = 1, b = 2)])])
        return join_texts(parts, "; ")
    end
    function run_open(text::String)
        numbers = read_numbers(text)
        opened = Any[x for x in numbers]
        parts = String[show_list([x for x in opened]), show_list([x + 0.5 for x in opened if x > 1])]
        push!(parts, show_list([keep_large(x) for x in numbers]))
        push!(parts, show_list([make_large(x) for x in numbers]))
        push!(parts, show_list([(x, y) for x in opened for y in Any[x, "a"] if y != 3]))
        append!(parts, [show_list(keep_all(open_value(numbers))), show_list(keep_all(open_value(String[string(x) for x in numbers]))), show_list(keep_all(opened))])
        append!(parts, [show_list([x for x in Any[]]), show_list([keep_large(x) for x in Int[]]), show_list([x for x in Item[]])])
        list = [x for x in Any[1, 2]]
        push!(list, 7)
        total = 0
        for x in list
            total = total + x
        end
        push!(parts, string(total, list[1], length(list), list[end]))
        push!(parts, read_error(() -> add_text!([x for x in Any[1, 2]])))
        push!(parts, show_list([[y for y in Any[x, x]] for x in numbers]))
        push!(parts, string(sum_all([x for x in Any[1, 2]])))
        for list in Any[numbers, opened, String[string(x) for x in numbers], Union{Nothing,Int}[keep_large(x) for x in numbers]]
            push!(parts, show_parts(list))
        end
        push!(parts, show_parts(numbers))
        return join_texts(parts, "; ")
    end
    function add_text!(items)
        push!(items, "a")
        return items
    end
    function sum_all(numbers::Vector{Int})
        total = 0
        for number in numbers
            total = total + number
        end
        return total
    end
    # The lists of each value that a `for` takes, with one variable and with the parts of an element.
    function run_sources(text::String)
        numbers = read_numbers(text)
        opened = Any[x for x in numbers]
        parts = String[show_list([(place, x) for (place, x) in enumerate(numbers)]), show_list([(place, x) for (place, x) in enumerate(opened) if place != 2])]
        push!(parts, show_list([(x, y) for (x, y) in zip(numbers, opened)]))
        push!(parts, show_list([(place, opened[place]) for place in eachindex(opened) if opened[place] isa Int]))
        sizes = Dict{String, Int}("a" => length(numbers))
        push!(parts, show_list([(name, size) for (name, size) in sizes]))
        push!(parts, show_list([(name, size) for (name, size) in pairs(sizes) if size > 1]))
        append!(parts, [show_list([name for name in keys(sizes)]), show_list([size for size in values(sizes)]), show_list([x for x in Set{Int}([7])])])
        push!(parts, show_list([(place, letter) for (place, letter) in enumerate(split("a b", ' '))]))
        push!(parts, show_list([(name, place, x) for (name, items) in Any[("a", numbers), ("b", opened)] for (place, x) in enumerate(items) if x != 4]))
        push!(parts, show_list([(x, y) for x in opened if x != 1 for y in open_value(numbers) if y >= x]))
        actions = [y -> string(x, y, length(opened)) for x in opened if x isa Int]
        push!(parts, join_texts(String[action(1) for action in actions], ","))
        tests = [(place, x -> x > limit) for (place, limit) in enumerate(numbers)]
        push!(parts, show_list([(place, test(2)) for (place, test) in tests]))
        push!(parts, show_list([name => size for (name, size) in sizes]))
        push!(parts, show_list([:size => x for x in opened if x != 9]))
        return join_texts(parts, "; ")
    end
    # The type of each list of `EMPTY_LISTS`, in its order.
    function run_empty_open(text::String)
        items = Any[]
        return join_texts(String[$(join(("string(typeof($list))" for (list, _) in EMPTY_LISTS), ", "))], "; ")
    end
    # Each pass makes objects, so the search for free memory runs while the lists grow.
    function run_many(text::String)
        rows = [[string(x, " ", y) for y in 1:20 if y != 7] for x in 1:400]
        count = 0
        for row in rows
            for text in row
                count = count + ncodeunits(text)
            end
        end
        opened = [[make_large(y + x % 3) for y in 1:20] for x in 1:400]
        for list in opened
            for value in list
                count = count + ncodeunits(string(value))
            end
        end
        return string(length(rows), " ", count, " ", rows[400][19], typeof(opened[1]), typeof(opened), opened[400][1])
    end
    """

const RULE_TEXTS = ["1 2 3 4 5", "3", "", "9 1 4 2"]

@testset "a list from a rule has the elements and the type of stock Julia" begin
    calls = [name => text for name in ("run_exact", "run_nested", "run_typed", "run_empty", "run_order", "run_errors", "run_scopes", "run_changes", "run_tests", "run_open", "run_sources", "run_many") for text in RULE_TEXTS]
    # Without a number, some lists are empty and have an open type. The test of `EMPTY_LISTS` has this case. Stock Julia also knows no type for a variable that a closure or a list changes.
    filter!(call -> !(call in ("run_open" => "", "run_sources" => "", "run_changes" => "", "run_tests" => "")), calls)
    append!(calls, ["run_joined" => string(index) for index in eachindex(JOINED_LISTS)])
    for is_direct in (false, true)
        program = compile_program(string(RULE_LIBRARY, "\n", TEXT_FUNCTIONS, RULE_PROGRAM); is_direct)
        differences = find_differences(program, TEXT_FUNCTIONS * RULE_PROGRAM, calls)
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
        @test split(only(run_calls(program, ["run_empty_open" => ""])).text, "; ") == last.(EMPTY_LISTS)
        free_program!(program.questions)
    end
end

const ARRAY_RULE = "a `,` between three loops of a list makes an array with three dimensions, which is not in the language; write a second `for`, which makes one list"
const CHANGED_VARIABLE = "only the element of a list can change a variable of the list, and only the last one; give the new value of `x` another name"
const TYPE_OF_RULE = "only a type can stand before the `[` of a list from a rule, as in `Int[x + 1 for x in items]`"

@testset "a list from a rule that the language refuses" begin
    head = "struct Label\n text::String\nend\nfunction open_value(value)::Any\n return value\nend\n"
    for (value, message) in ("[1 for x in items, y in items, z in 1:2]" => ARRAY_RULE,
                             "[x for x in items if x > 0] == [x]" => "there is no variable or constant x",
                             "items[x for x in items]" => "items is a variable here",
                             "Int[\"a\" for x in items]" => "this list needs Int, the value gives String",
                             "length(items)[x for x in items]" => TYPE_OF_RULE,
                             "[error(\"no\") for x in items]" => "`error(\"no\")`: this call gives no value",
                             "[(y = x; x = 9; y) for x in items for z in items]" => CHANGED_VARIABLE,
                             "Int[x for x in items if (x = x + 5; true)]" => CHANGED_VARIABLE,
                             "[other for x in items if (other = x; true)]" => "there is no variable or constant other",
                             "[x for x in items if (other = x; true) for z in items if other > 1]" => "there is no variable or constant other",
                             "[x for x in ()]" => "no pass of this list gives an element; write the type of the elements before the `[`, as in `Int[x + 1 for x in items]`")
        text = head * "function use(items::Vector{Int})\n return $value\nend\n"
        if message == ARRAY_RULE || message == TYPE_OF_RULE
            @test_throws "line 8: `$value`: $message" ask_about(text)
        elseif message == CHANGED_VARIABLE
            @test_throws message ask_about(text)
        elseif endswith(message, "is a variable here") || startswith(message, "`error")
            @test_throws "line 8: $message" ask_about(text)
        else
            @test (value, unique(last.(find_errors(ask_about(text))))) == (value, [message])
        end
    end
end

"The uses in the first definition of a text: the name and the role of each one, without the types."
function list_uses(text::String)
    reading = read_text(text)
    uses = Compiler.collect_uses(reading.names, reading.definitions[1].tree)
    return [Compiler.get_text(reading.names, Compiler.get_used_name(reading.names, use)) => use.role for use in uses if use.role != Compiler.USE_TYPE]
end

@testset "the variables of a list from a rule are no uses" begin
    @test list_uses("function f(x)\n return [g(x) for x in make(x) if x > LIMIT]\nend") == ["f" => Compiler.USE_OWNER, "make" => Compiler.USE_CALL, "LIMIT" => Compiler.USE_NAME, "g" => Compiler.USE_CALL]
    # Behind the list, and in the values of the first loop, the name is the one of the program.
    @test count(==("LIMIT" => Compiler.USE_NAME), list_uses("function f()\n list = [LIMIT for LIMIT in 1:LIMIT]\n return LIMIT\nend")) == 2
    @test list_uses("function f(x)\n return [a + b for (a, b) in x for b in a]\nend") == ["f" => Compiler.USE_OWNER]
    # In code for a macro, each part of a list can hold a block with an assignment. The one of the first loop is a variable around the list.
    block(name) = "begin\n $name = f(1)\n $name\nend"
    text = "function f(x)\n @m [$(block("a")) for x in $(block("b")) if $(block("c"))] b\n return x\nend"
    @test isempty(read_text(text).error_lines)
    @test list_uses(text) == ["f" => Compiler.USE_OWNER; "@m" => Compiler.USE_CALL; fill("f" => Compiler.USE_CALL, 3)]
    @test ("c" => Compiler.USE_NAME) in list_uses(replace(text, "] b" => "] c"))
    # The variable of a test belongs to the test, so the element reads the name of the program.
    @test list_uses("function f(x)\n return [LIMIT + a for a in x if (LIMIT = a; LIMIT > 1)]\nend") == ["f" => Compiler.USE_OWNER, "LIMIT" => Compiler.USE_NAME]
    # No use names the functions that the parser calls for a list without brackets.
    @test list_uses("function f(x)\n return g(x + 1 for x in make(x) if x > LIMIT)\nend") == ["f" => Compiler.USE_OWNER, "g" => Compiler.USE_CALL, "LIMIT" => Compiler.USE_NAME, "make" => Compiler.USE_CALL]
    @test list_uses("function f(x)\n return g(x for x in make(x))\nend") == ["f" => Compiler.USE_OWNER, "g" => Compiler.USE_CALL, "make" => Compiler.USE_CALL]
end

"The print of a function that returns a value."
print_value(value) = Compiler.print_definitions(read_text("function f(items::Vector{Int})\n return $value\nend"))

@testset "a pair behind the `if` of a list from a rule keeps its parentheses" begin
    text = "function f(items::Vector{Int})\n    return [x for x in items if (x => 1)]\nend\n"
    @test Compiler.print_definitions(read_text(text)) == text
end

@testset "a test that makes a variable keeps its form in the print" begin
    for value in ("[x for x in items if (y = x; y > 1)]", "Int[x for x in items if (y = x; y > 1) for z in x if (w = z + 1; w > 2)]", "[x for x in items if (y = x;)]", "[x for x in items if (y = x; y) in [1, 2]]",
                  "[x for x in items if begin\n        y = x\n        y > 1\n    end]", "[x for x in items if let\n        y = x\n        y > 1\n    end]", "[x for x in items if let y = x\n        y > 1\n    end]",
                  "[x for x in items if try\n        y = x\n        y > 1\n    catch\n        false\n    end]", "quote\n        [x for x in items if (y = x; y > 1)]\n    end")
        @test print_value(value) == "function f(items::Vector{Int})\n    return $value\nend\n"
    end
    long = "[x for x in items if (y = compute_the_first_value_of_the_item(x); y > compute_the_second_value_of_the_item(x) && y < 31) for z in list_all_parts(x) if (w = z; w)]"
    printed = print_value(long)
    @test print_value(match(r"return ((?s:.*))\nend", printed)[1]) == printed
    @test all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
end

@testset "a long list from a rule has a line for each loop and each test" begin
    long = "[combine_two_values(first_value, second_value) for first_value in list_the_first_values(items) if is_wanted_value(first_value) for second_value in list_the_second_values(first_value)]"
    printed = print_value(long)
    @test print_value(match(r"return ((?s:.*))\nend", printed)[1]) == printed
    @test all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
    # The signs behind the list count for its last loop. The names get longer, so some count of letters has its place at the end of the line.
    @test all(1:40) do size
        printed = print_value("combine(first(last([x for x in [make_value(items), $(repeat('a', size))(items), make_other_value(items)]])))")
        all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
    end
end

@testset "a list from a rule without brackets keeps its form in the print" begin
    for value in ("sum(x * x for x in items)", "sum(x for x in items if x > 1)", "sum(x + 1 for x in items; init = 0)", "combine(items, (x for x in items))", "(x for x in items)", "(x for x in items).f",
                  "combine((x for x in items), items)", "((x for x in items), 1)", "Dict(b => a for (a, b) in list_pairs(items) if a > 1)", "collect(x + y for x in items if x > 1 for y in 1:x if x != y)",
                  "collect(y for x in items for y in x)", "any(is_large, (x + 1 for x in items))", "sum(sum(y for y in 1:x) for x in items)", "[x for x in (y + 1 for y in items)]", "() -> sum(x for x in items)",
                  "2 in (x for x in items)", "sum(((x, 1) for x in items); init = 2)", "collect((x -> x + y) for y in items)", "\"\$(sum(x for x in items))\"")
        @test print_value(value) == "function f(items::Vector{Int})\n    return $(value == "sum(((x, 1) for x in items); init = 2)" ? "sum((x, 1) for x in items; init = 2)" : value == "collect((x -> x + y) for y in items)" ? "collect(x -> x + y for y in items)" : value)\nend\n"
    end
    long = "combine_two_values(first_value, second_value) for first_value in list_the_first_values(items) if is_wanted_value(first_value) for second_value in list_the_second_values(first_value) if first_value"
    for value in ("sum($long)", "($long)", "combine(items, $long)", "sum($long; init = make_first_value(items))", "combine(($long), items)", "first(sum($long)) + 1")
        printed = print_value(value)
        @test print_value(match(r"return ((?s:.*))\nend", printed)[1]) == printed
        @test all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
    end
    @test all(1:40) do size
        printed = print_value("combine(first(last(x for x in [make_value(items), $(repeat('a', size))(items), make_other_value(items)])))")
        all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n')) && print_value(match(r"return ((?s:.*))\nend", printed)[1]) == printed
    end
end
