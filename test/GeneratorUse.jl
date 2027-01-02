# Calls with a list from a rule without brackets, such as `sum(x * x for x in items if x > 1)`, for `GeneratorTest`, `GeneratorTextTest`, `GeneratorErrorTest`, `GeneratorValueTest` and `GeneratorPairTest`. Stock Julia runs the same programs with its own functions.

load_helpers("LanguageComparison", "LanguageRun", "LanguageText")

const GENERATOR_LIBRARY = join(map(read_library_group, ["generator.gl", "iterator.gl", "view.gl", "order.gl", "set.gl", "dictionary.gl", "pair.gl", "type.gl", "reference.gl", "range.gl", "list.gl", "array.gl", "function.gl", "text.gl", "character.gl", "number.gl", "output.gl", "sum.gl", "fold.gl", "some.gl"]), "\n")

# The calls of each function of the program. `numbers` is a `Vector{Int}`, `text` a `String`, `values` a `Vector{Any}`, and `open` hides the type of a value from the compiler.
const NUMBER_CALLS = [
    "sum(x * x for x in numbers)", "sum(x for x in numbers)", "sum(x for x in numbers if x > 3)", "sum(x * half for x in numbers; init = 0)", "sum((x for x in numbers); init = 2.5)",
    "sum(x > 2 for x in numbers)", "sum(Int8(x) for x in numbers)", "sum(UInt8(x) for x in numbers)", "sum(Float32(x) for x in numbers)", "sum(x for x in Bool[x > 2 for x in numbers])",
    "sum(x for x in UInt8[x for x in numbers])", "sum(x for x in Float32[x for x in numbers])", "sum(numbers[place] * half for place in 1:length(numbers))", "sum(x for x in Real[x for x in numbers])",
    "sum(sum(y for y in 1:x) for x in numbers)", "sum(x * y for x in numbers for y in x:5 if y != 3; init = 1)",
    "minimum(x + 1 for x in numbers)", "minimum(x for x in numbers if x > 8)", "maximum(x * half for x in numbers if x != 2)", "maximum(Char(96 + x) for x in numbers)", "minimum(Float32(x) for x in numbers)",
    "any(x > 3 for x in numbers)", "all(x > 3 for x in numbers)", "any(is_odd, (x + 1 for x in numbers))", "all(is_odd, (x for x in numbers if x != 4))", "any(x for x in numbers)", "all(x for x in numbers)",
    "collect(x for x in numbers)", "collect(x + y for x in numbers for y in 1:x if x != y)", "collect((x, y) for x in numbers for y in 1:x)", "collect(x + y + z for x in numbers for y in 1:x for z in 1:y)", "collect(y for x in numbers for y in open(x + z for z in 1:2))", "sum(y for x in numbers for y in (x * z for z in 1:x if z > 1); init = 0)",
    "collect(x for x in open(y + z for y in numbers for z in 1:2) if x > 3)",
    "collect(choose(x > 2, x, nothing) for x in numbers)", "collect(choose(x > 2, x, half) for x in numbers)", "collect(choose(x > 2, x, \"a\") for x in numbers)",
    "join((x + 1 for x in numbers), \", \")", "join(x + 1 for x in numbers)", "join((x for x in numbers), \", \", \" and \")", "join((string(x, \"!\") for x in numbers if x > 1), '-')",
    "first(string(x) for x in numbers if x > 2)", "first(x for x in numbers)", "4 in (x + 1 for x in numbers)", "7 in (x for x in numbers if x > 2)",
    "isempty(x for x in numbers if x > 4)", "isempty(x for x in numbers)", "length(x for x in numbers)", "length(half + y for y in 1:2)",
    "unique(rem(x, 3) for x in numbers)", "unique(x for x in numbers if x > 1)", "unique(numbers)", "unique(string(x) for x in numbers)",
    "[x for x in open(y + 1 for y in numbers)]", "[x for x in open(y + 1 for y in numbers if y > 2) if x > 3]", "read_pairs(Dict(x => string(x) for x in numbers))", "read_pairs(Dict((x, x > 2) for x in numbers))",
    "read_pairs(Dict(x => choose(x > 2, \"a\", 1) for x in numbers))", "read_pairs(Dict(choose(x > 2, \"a\", 1) => x for x in numbers))", "Dict(x for x in numbers)",
    "read_set(Set(x + 1 for x in numbers))", "read_set(Set(x for x in numbers if x > 2))", "read_set(Set(rem(x, 2) for x in numbers))",
    "add_all(x * x for x in numbers)", "add_all(x for x in numbers if x > 2)", "add_all(half for x in numbers)", "count_all(x for x in numbers for y in 1:x)", "read_twice(x + 1 for x in numbers)",
    "read_kept(numbers, 2)", "read_kept(numbers, 0.5)", "sum(Int for Int in numbers)",
    "maximum(x for x in numbers; init = 0)", "maximum((x * half for x in numbers); init = 1)", "minimum((x for x in numbers if x > 8); init = 3)", "maximum(x -> rem(x, 3), (x + 1 for x in numbers))",
    "minimum(x -> half - x, (x for x in numbers if x > 1); init = 0)", "sum(x -> x * x, (x + 1 for x in numbers))", "sum(x -> x * x, (x + 1 for x in numbers); init = 0)", "sum((UInt8(x) for x in numbers); init = 0)",
    "sum(UInt8[x for x in numbers]; init = 0)", "sum(Int8[x for x in numbers])", "sum(UInt16[x for x in numbers])", "sum(Int16[x for x in numbers]; init = Int8(1))", "sum(UInt8[x for x in numbers]; init = Int8(1))",
    "sum(x -> Int8(x), numbers)", "sum(x -> UInt32(x), numbers; init = -1)", "sum(Int8[])", "sum(UInt32[])", "sum((1, UInt8(2)))", "sum((UInt8(1), 2, half))", "sum((Int8(100), Int8(100)))", "sum((true, true))", "sum(x -> Int16(x), numbers; init = true)", "sum(x -> x > 1, numbers; init = UInt8(1))",
    "sum(Union{Int8,Int16}[])", "sum(Real[])", "sum(String[])",
    "foldl(-, (x for x in numbers if x > 9))", "reduce(+, (x + 1 for x in numbers if x > 9))",
    "mapreduce(abs, max, (x for x in numbers if x > 9))", "maximum(abs, (x for x in numbers if x > 9))", "mapreduce(x -> x * 2, -, (x + 1 for x in numbers))",
    "sum(UInt8(x) for x in numbers if x > 9)", "sum(x for x in Union{Int8,Int16}[])", "reduce(+, Union{Int,Float64}[])", "extrema(x for x in numbers)",
    "sum((Int8(x) for x in numbers); init = Int8(1))", "only(x for x in numbers if x > 3)", "only(x for x in numbers)", "last(x for x in numbers if x > 2)",
    "count(x > 2 for x in numbers)", "count(is_odd, (x for x in numbers))", "count(x for x in numbers)", "reduce(+, (x for x in numbers); init = 0)", "reduce(max, (x for x in numbers if x > 2))",
    "foldl(-, (x for x in numbers))", "foldl((a, b) -> string(a, b), (x for x in numbers); init = \"\")", "append!(Float64[0.5], (x + 1 for x in numbers))", "read_set(union!(Set{Int}([7]), (x for x in numbers if x > 1)))",
    "read_set(Set{Any}(x for x in numbers))", "read_pairs(Dict{Int,Any}(x => 1 for x in numbers if x > 1))", "read_pairs(Dict{Any,Float64}((x, x) for x in numbers))",
    "max(UInt8(200), Int8(5))", "min(UInt8(3), Int8(-1))", "min(Int8(5), UInt8(3))", "max(UInt64(3), -1)", "max(-1, UInt8(2))", "max(true, UInt8(2))", "max(-5, -0.0)", "max(2, Float32(2.5))", "max(Int8(3), Int16(300))",
    "max('a', 'b')", "max(true, 2)", "min(Float32(1.5), 2)", "max(UInt8(3), Int8(-1))", "min(open(2), open(2.5))", "max(open(2), 1)", "max(Float32(-0.0), Float32(0.0))", "min(Float32(half), Float32(0.0) / Float32(0.0))",
    "sum(x > 2 ? x : -x for x in numbers)", "collect((y = x + 1; y * y) for x in numbers)", "collect(if x > 2\n x\nelse\n -x\nend for x in numbers)", "collect(let y = x\n y + 1\nend for x in numbers if x > 1)",
    "collect(begin\n y = x\n y > 2 && (y = -y)\n y\nend for x in numbers)", "collect((y = x;) for x in numbers)", "collect(x for x in numbers if (y = x; y > 2))", "sum(x for x in (list = numbers; list))",
    "collect(y for x in numbers for y in (last_one = x; 1:last_one))", "collect(try\n open(x) > 2 ? x : error(\"a\")\ncatch _\n 0\nend for x in numbers)", "Tuple(x > 2 ? \"a\" : \"b\" for x in numbers)",
    "scale_parts(Grid((half, 1.5, 2.0)))", "scale_parts(open(Grid((1, 2))))", "sum_places(Grid((1, 2, 3)))", "sum_places(open(Grid((half,))))", "join_parts(Grid((1, 2)))", "join_parts(open(Grid((\"a\", \"b\", \"c\"))))",
    "sum((x = x + 1; x) for x in numbers)", "any((x = x + 5; x == 6) for x in numbers)", "collect((before = y; y = 9; before) for x in numbers for y in 1:x)", "collect(x + y for x in numbers for y in (x = x + 5; 1:2))",
    "collect((before = x; add = () -> (x = x + 9; before); add() + x) for x in numbers)", "collect(sum((y = y + 1; x + y) for y in 1:2) for x in numbers for z in 1:2)",
]
const TEXT_CALLS = [
    "collect(c for c in text)", "join(c for c in text if c != ' ')", "join((uppercase(c) for c in text), \"-\")", "sum(Int(c) for c in text)", "any(c == 'a' for c in text)", "all(isdigit(c) for c in text)",
    "collect(string(c) for c in text)", "unique(c for c in text)", "read_set(Set(c for c in text))", "read_pairs(Dict(c => 1 for c in text))", "minimum(c for c in text)",
    "first(c for c in text if c != 'a')", "sum(codeunit(text, place) for place in 1:ncodeunits(text))", "count_all(c for c in text if c isa Char)", "length(c for c in text)",
]
const VALUE_CALLS = [
    "collect(x for x in values)", "collect(x for x in values if x !== nothing)", "collect((x, 1) for x in values)", "collect(x isa Int for x in values)", "sum(x for x in values)", "sum(x for x in values if x isa Int)",
    "sum(x for x in values if x isa Number)", "sum((x for x in values if x isa Real); init = 0)", "sum(1 for x in values)", "sum(1 for x in values if x isa String)", "minimum(x for x in values if x isa Int)", "maximum(x for x in values if x isa Real)",
    "any(x isa String for x in values)", "all(x !== nothing for x in values)", "any(x for x in values)", "first(x for x in values)", "join((x for x in values), \"|\")", "unique(x for x in values)", "unique(values)",
    "read_pairs(Dict(place => values[place] for place in 1:length(values)))", "read_pairs(Dict(string(x) => x for x in values))", "read_set(Set(string(x) for x in values))", "length(x for x in values)", "isempty(x for x in values if x === nothing)",
    "collect(x for x in open(values))", "collect(x for x in open(values) if x isa Real)", "sum(x for x in open(values) if x isa Real)", "count_all(x for x in open(values))", "collect(y for x in values for y in Any[x, 1])",
    "collect(open(x for x in values))", "sum(open(x for x in values if x isa Int))", "minimum(open(x for x in values if x isa Real))", "any(open(x isa Int for x in values))", "first(open(x for x in values))", "join(open(x for x in values), \" \")",
    "length(open(x for x in values))", "read_set(Set(open(string(x) for x in values)))", "read_pairs(Dict(open(place => 1 for place in 1:length(values))))", "add_all(open(x for x in values if x isa Int))", "[x for x in open(x for x in values)]",
    "nothing in (x for x in values)", "2 in open(x for x in values if x isa Int)",
]
const PAIR_CALLS = [
    "collect(a for (a, b) in pairs)", "collect(b => a for (a, b) in pairs)", "sum(a for (a, b) in pairs)", "read_pairs(Dict(b => a for (a, b) in pairs))", "read_pairs(Dict(a => b for (a, b) in pairs if a > 1))", "join((string(a, b) for (a, b) in pairs), \", \")",
    "read_set(Set(b for (a, b) in pairs))", "collect(sheet.size for sheet in sheets)", "read_set(Set(sheet.size for sheet in sheets if sheet.size > 1))", "minimum(sheet.size for sheet in sheets)", "sum(sheet.size for sheet in sheets; init = 0)",
    "unique(sheet.size for sheet in sheets)", "any(sheet.name == \"b\" for sheet in sheets)", "first(sheet for sheet in sheets if sheet.size > 1).name", "read_set(Set(key for (key, value) in table))", "sum(value for (key, value) in table)", "sum(length(key) for key in keys(table))",
    "collect(x for x in (1, 2.5, \"a\"))", "sum(x for x in (1, 2.5))", "collect(a for sheet in sheets for a in (sheet.name, sheet.size))", "sum(x for x in (1, 2) if x > 3)", "sum(x for x in Set(numbers) if x > 9)", "sum(x for x in values(table) if x > 9)", "sum(x for x in 5:4)",
]
const ORDER_CALLS = [
    "sum(note!(log, x) for x in numbers)", "sum(note!(log, x) for x in numbers if note!(log, -x) < -1)", "any(note!(log, x) > 1 for x in numbers)", "all(note!(log, x) < 2 for x in numbers)", "first(note!(log, x) for x in numbers)", "last(note!(log, x) for x in numbers)", "first(note!(log, x) for x in numbers if note!(log, 10 * x) > 10)",
    "isempty(note!(log, x) for x in numbers if note!(log, -x) < -1)", "isempty(note!(log, x) for x in numbers)", "length(note!(log, x) for x in numbers)", "collect(note!(log, x) for x in numbers for y in 1:note!(log, 10 * x))", "join((note!(log, x) for x in numbers), \" \")",
    "read_twice(note!(log, x) for x in numbers)", "read_pairs(Dict(note!(log, x) => note!(log, -x) for x in numbers))", "minimum(note!(log, x) for x in numbers)", "foreach(x -> note!(log, x), (note!(log, x + 1) for x in numbers))", "unique(note!(log, x) for x in numbers)",
    "collect(x for x in note_all!(log, numbers))", "sum(x + y for x in note_all!(log, numbers) for y in note_all!(log, numbers); init = 0)",
    "2 in (note!(log, x) for x in numbers)", "read_changed(numbers)",
]

const GENERATOR_PROGRAM = """
    struct Grid{N,T}
        parts::NTuple{N,T}
    end
    scale_parts(grid::Grid{N,T}) where {N,T} = collect(part * N for part in grid.parts)
    sum_places(grid::Grid{N,T}) where {N,T} = sum(place * N for place in 1:N if place != 2; init = 0)
    join_parts(grid::Grid{N,T}) where {N,T} = join((string(N, part isa T) for part in grid.parts), " ")
    struct Sheet
        name::String
        size::Int
    end
    struct Holder{R}
        rule::R
    end
    function read_numbers(text::String)
        numbers = Int[]
        number = 0
        for place in 1:ncodeunits(text)
            byte = codeunit(text, place)
            if byte == 32
                push!(numbers, number)
                number = 0
            else
                number = 10 * number + Int(byte) - 48
            end
        end
        if ncodeunits(text) > 0
            push!(numbers, number)
        end
        return numbers
    end
    function read_result(call::F)::String where {F}
        try
            value = call()
            return string(typeof(value), " ", repr(value))
        catch exception
            exception isa MethodError && return "MethodError"
            exception isa TypeError && return "TypeError"
            io = IOBuffer()
            showerror(io, exception)
            return string(nameof(typeof(exception)), ": ", String(take!(io)))
        end
    end
    @noinline function open(value)::Any
        return value
    end
    function choose(is_first::Bool, first, second)
        if is_first
            return first
        end
        return second
    end
    function is_odd(x)
        return rem(x, 2) == 1
    end
    function is_before(text::String, other::String)::Bool
        for place in 1:min(ncodeunits(text), ncodeunits(other))
            if codeunit(text, place) != codeunit(other, place)
                return codeunit(text, place) < codeunit(other, place)
            end
        end
        return ncodeunits(text) < ncodeunits(other)
    end
    # The items without the order of the table.
    function read_pairs(table::Dict)::String
        parts = String[string(repr(key), " => ", repr(value)) for (key, value) in table]
        sort!(parts; lt = is_before)
        return string(typeof(table), " ", join(parts, ", "))
    end
    function read_set(items::Set)::String
        parts = String[repr(item) for item in items]
        sort!(parts; lt = is_before)
        return string(typeof(items), " ", join(parts, ", "))
    end
    function add_all(rule)::Any
        total = 0
        for item in rule
            total = total + item
        end
        return total
    end
    function count_all(rule::R)::Int where {R}
        count = 0
        for item in rule
            count = count + 1
        end
        return count
    end
    function read_twice(rule::R)::String where {R}
        return string(join(rule, " "), "/", join(rule, " "))
    end
    function read_kept(numbers::Vector{Int}, factor::N)::String where {N}
        holder = Holder((x * factor for x in numbers))
        factor = factor + factor
        return string(sum(holder.rule; init = 0), " ", join(holder.rule, " "))
    end
    # A rule reads the list at each loop.
    function read_changed(numbers::Vector{Int})::String
        items = copy(numbers)
        rule = (x + 1 for x in items)
        before = join(rule, " ")
        push!(items, 100)
        return string(before, "/", join(rule, " "))
    end
    function note!(log::Vector{Int}, number::Int)
        push!(log, number)
        return number
    end
    function note_all!(log::Vector{Int}, numbers::Vector{Int})
        push!(log, 1000)
        return numbers
    end
    """
# The start of the functions for each list of calls, the end of them, and the texts that they get.
const GENERATOR_RUNS = [
    ("numbers", NUMBER_CALLS, ["1 2 3 4 5", "3", "", "9 1 4 2", "2 2 7 2"], """
        numbers = read_numbers(text)
        half = 0.5
        """, ""),
    ("text", TEXT_CALLS, ["abc a", "", "123", "áb∀"], "", ""),
    ("values", VALUE_CALLS, ["1 5 1", "", "1 2 5", "1 2 3 4 5 6 7 0", "0 0", "3 3", "6 6 1", "0 1"], """
        values = Any[]
        choices = Any[nothing, 1, 2.5, "a", 'c', 7, true, :b]
        for number in read_numbers(text)
            push!(values, choices[number + 1])
        end
        """, ""),
    ("pairs", PAIR_CALLS, ["1 2 3", "", "4 4"], """
        numbers = read_numbers(text)
        pairs = Tuple{Int,String}[(x, string(x)) for x in numbers]
        sheets = Sheet[Sheet(choose(x > 2, "a", "b"), x) for x in numbers]
        table = Dict{String,Int}(string(x) => x for x in numbers)
        """, ""),
    ("order", ORDER_CALLS, ["1 2 3", "", "3"], """
        numbers = read_numbers(text)
        log = Int[]
        """, "result = string(result, \" log \", join(String[string(x) for x in log], \" \"))"),
]

"""
Whether two results come from a list without items, and one of the two compilers knows no type for an item. An empty list, set or dictionary has then `Any` in its type, and the sum of no items
stops with an `ArgumentError`, where Julia has a `MethodError`.
"""
is_open_and_empty(expected, found) = is_empty_value(expected) && is_empty_value(found) && (occursin("Any", expected) || occursin("Any", found)) ||
    startswith(found, "ArgumentError: ArgumentError: reducing over") && expected == "MethodError"
is_empty_value(text) = endswith(text, "[]") || contains(text, r"^String \"(Dict|Set)\{.*\} \"$")

"A function for each call: it gets a text and gives the type and the text of the result."
make_functions(calls, start, stop) = join(["function run_$number(text::String)\n$(start)result = read_result(() -> $call)\n$stop\nreturn result\nend\n" for (number, call) in pairs(calls)])

"Test that each call of some lists gives the result of stock Julia, also in a program that is compiled as an executable."
function test_rules(names)
    @testset "a list from a rule without brackets gives the results of stock Julia: $name" for (name, calls, texts, start, stop) in filter(run -> first(run) in names, GENERATOR_RUNS)
        for is_direct in (false, true)
            chosen = calls[(is_direct ? 2 : 1):2:end]
            program = string(GENERATOR_PROGRAM, make_functions(chosen, start, stop))
            compiled = compile_program(string(GENERATOR_LIBRARY, "\n", program); is_direct)
            differences = find_differences(compiled, program, ["run_$number" => text for number in eachindex(chosen) for text in texts])
            filter!(((_, expected, found),) -> !is_open_and_empty(expected[2], found.text), differences)
            @test isempty(differences)
            free_program!(compiled.questions)
        end
    end
end
