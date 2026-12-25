# A list from a rule in brackets, such as `[x * x for x in items if x > 1]` and `Item[… for …]`. Stock Julia runs the same programs, and each list has its elements and its type there.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const RULE_LIBRARY = join(map(read_library_group, ["range.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "number.gl", "output.gl"]), "\n")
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
    # Each pass makes objects, so the search for free memory runs while the lists grow.
    function run_many(text::String)
        rows = [[string(x, " ", y) for y in 1:20 if y != 7] for x in 1:400]
        count = 0
        for row in rows
            for text in row
                count = count + ncodeunits(text)
            end
        end
        return string(length(rows), " ", count, " ", rows[400][19])
    end
    """

const RULE_TEXTS = ["1 2 3 4 5", "3", "", "9 1 4 2"]

@testset "a list from a rule has the elements and the type of stock Julia" begin
    calls = [name => text for name in ("run_exact", "run_nested", "run_typed", "run_empty", "run_order", "run_errors", "run_scopes", "run_many") for text in RULE_TEXTS]
    for is_direct in (false, true)
        program = compile_program(string(RULE_LIBRARY, "\n", TEXT_FUNCTIONS, RULE_PROGRAM); is_direct)
        differences = find_differences(program, TEXT_FUNCTIONS * RULE_PROGRAM, calls)
        @test map(difference -> (difference[1], difference[2][2], difference[3].text), differences) == []
    end
end

const MATRIX_RULE = "a `,` between two loops of a list makes a matrix, which is not in the language yet; write a second `for`, which makes one list"
const TYPE_OF_RULE = "only a type can stand before the `[` of a list from a rule, as in `Int[x + 1 for x in items]`"

@testset "a list from a rule that the language refuses" begin
    head = "struct Label\n text::String\nend\nfunction open_value(value)::Any\n return value\nend\n"
    for (value, message) in ("[open_value(x) for x in items]" => "a list from a rule takes the type of its elements, open_value(Any) gives the open type Any; write the type before the `[`, as in `Any[x for x in items]`",
                             "[x for x in Any[1, 2] if x isa Int]" => "a list from a rule takes the type of its elements, x gives the open type Any; write the type before the `[`, as in `Any[x for x in items]`",
                             "[x + y for x in items, y in items]" => MATRIX_RULE,
                             "[x for x in items if x > 0] == [x]" => "there is no variable or constant x",
                             "items[x for x in items]" => "items is a variable here",
                             "Int[\"a\" for x in items]" => "this list needs Int, the value gives String",
                             "length(items)[x for x in items]" => TYPE_OF_RULE,
                             "[error(\"no\") for x in items]" => "`error(\"no\")`: this call gives no value",
                             "[x for x in ()]" => "no pass of this list gives an element; write the type of the elements before the `[`, as in `Int[x + 1 for x in items]`")
        text = head * "function use(items::Vector{Int})\n return $value\nend\n"
        if message == MATRIX_RULE || message == TYPE_OF_RULE
            @test_throws "line 8: `$value`: $message" ask_about(text)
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
end

"The print of a function that returns a value."
print_value(value) = Compiler.print_definitions(read_text("function f(items::Vector{Int})\n return $value\nend"))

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
