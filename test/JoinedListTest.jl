# `[first; second]` and `T[first; second]`, which join lists and other values into one list. The parser makes the calls `vcat(first, second)` and `typed_vcat(T, first, second)` of them, and the library
# has the methods. Each list is compared with the one of stock Julia: its type, its items and their types.

using Random: MersenneTwister
load_helpers("CallComparison", "Example", "InstanceUse", "LanguageRun", "LanguageText", "GeneratorUse")

const JOINED_LIBRARY = string(GENERATOR_LIBRARY, "\n", join(map(read_library_group, ["flags.gl", "substring.gl", "search.gl"]), "\n"), "\n")

const JOINED_PROGRAM = TEXT_FUNCTIONS * """
    abstract type Shape end
    struct Circle <: Shape
        size::Int
    end
    struct Square <: Shape
        size::Int
    end
    struct Box{T}
        content::T
    end
    # A list of a program, which has no other method than those that each list needs.
    struct Steps <: AbstractVector{Int}
        count::Int
    end
    function size(steps::Steps)::Tuple{Int}
        return (steps.count,)
    end
    function Base.getindex(steps::Steps, place::Int)::Int
        return 10 * place
    end
    @noinline function hide(value)::Any
        return value
    end
    function describe(items)
        texts = [string(typeof(items), " ", length(items))]
        for item in items
            push!(texts, string(typeof(item), " ", item))
        end
        return join_texts(texts, ", ")
    end
    """

# The parts of the lists. Behind the lists stand values that are one item each, as a tuple and a text.
const JOINED_PARTS = ["[1, 2]", "[2.5]", "Int[]", "String[]", "Any[1, text]", "[text]", "[nothing]", "Union{Nothing,Int}[1, nothing]", "[Circle(1)]", "Shape[Square(2)]", "[:a => 1]", "1:3", "2:2:6", "Steps(2)",
                      "[true]", "falses(2)", "[[1], [2]]", "[Box(1)]", "UInt8[7]", "split(text, 'b')",
                      "3", "4.5", "UInt8(9)", "true", "'c'", "text", ":name", "nothing", "Circle(3)", "Square(4)", ":b => text", "(1, 2)", "Box(text)", "SubString(text, 1, 1)"]

const JOINED_GROUP_COUNT = parse(Int, get(ENV, "JOINED_GROUPS", "100"))

"Random groups of parts: many of two parts, and some of one part and of up to six."
draw_joined_groups(random) = [[rand(random, JOINED_PARTS) for _ in 1:count] for (count, times) in ((1, 10), (2, JOINED_GROUP_COUNT), (3, JOINED_GROUP_COUNT ÷ 3), (4, JOINED_GROUP_COUNT ÷ 4), (6, 10)) for _ in 1:times]

"The text of a program for stock Julia, where it gives its methods to the functions of `Base`."
write_for_julia(program) = replace(program, r"function (size|vcat)\(" => s"function Base.\1(")

"The groups whose list is another one in stock Julia, with the results of both. `make_text` gives the text of the list for the names of its parts and for the number of the group."
function find_joined_differences(groups; is_open, make_text)
    functions = map(enumerate(groups)) do (index, parts)
        names = ["part$place" for place in eachindex(parts)]
        lines = [is_open ? "    $name = hide($part)\n" : "    $name = $part\n" for (name, part) in zip(names, parts)]
        "function run_$index(text::String)\n$(join(lines))    return describe($(make_text(names, index)))\nend\n"
    end
    program = JOINED_PROGRAM * join(functions)
    @test find_errors(ask_about(JOINED_LIBRARY * program)) == []
    found = find_differences(compile_program(JOINED_LIBRARY * program), write_for_julia(program), ["run_$index" => "ab" for index in eachindex(groups)]; time_limit = 60.0)
    return [(groups[parse(Int, chopprefix(call[1], "run_"))], expected[2], result.text) for (call, expected, result) in found]
end

join_parts_of_text(names, index = 0) = "[" * join(names, "; ") * (length(names) == 1 ? ";]" : "]")

@testset "a joined list of parts with known types is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(1)); is_open = false, make_text = join_parts_of_text) == []
end

@testset "a joined list of parts whose types only the run knows is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(2)); is_open = true, make_text = join_parts_of_text) == []
end

@testset "a joined list with a written type is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(3)); is_open = true, make_text = (names, index) -> "Any" * join_parts_of_text(names)) == []
    numbers = ["[1, 2]", "Int[]", "1:3", "Steps(1)", "UInt8[7]", "3", "UInt8(9)", "[true]", "falses(1)", "true"]
    random = MersenneTwister(4)
    groups = [[rand(random, numbers) for _ in 1:rand(random, 1:5)] for _ in 1:100]
    types = ("Any", "Float64", "Int", "Real", "Union{Nothing,Int}")
    @test find_joined_differences(groups; is_open = false, make_text = (names, index) -> types[mod1(index, end)] * join_parts_of_text(names)) == []
end

# The places of a joined list in a program, the types that a caller knows, and own methods.
const JOINED_USES = """
    struct Page
        lines::Vector{String}
        rows::Int
    end
    function vcat(page::Page, others::Page...)
        lines = copy(page.lines)
        for other in others
            append!(lines, other.lines)
        end
        return Page(lines, page.rows)
    end
    function count_width(items::Vector{Int}, more::Int)
        joined = [items; more; items]
        width = 0
        for item in joined
            width += item
        end
        return width + joined[1]
    end
    function make_rows(items::Vector{T}, item::S) where {T, S}
        return T[items; item]
    end
    function run_uses(text::String)
        items = [1, 2]
        joined = [items; 3]
        push!(joined, 4)
        lines = ["a"
                 split(text, 'b')
                 "c"]
        parts = String[string(items, joined, count_width(items, 5)), describe(lines), describe([items;]), describe([[items]; [[3]]]), describe(make_rows(items, 2.0)), describe(make_rows(Any[], items))]
        append!(parts, [describe([x + 1 for x in [items; 5] if x > 1]), describe([[x; 0] for x in items]), describe(Pair{Symbol,Any}[:a => 1; [:b => text]]), describe([[1; 2]; [3; 4]])])
        append!(parts, [describe(reduce(vcat, [[1], [2.5], [3]])), describe(vcat(items, items)), describe(vcat()), describe(vcat(1, 2)), string(length([Page([text], 1); Page(["b"], 2)].lines))])
        return join_texts(parts, "; ")
    end
    function run_order(text::String)
        seen = Int[]
        note(x) = (push!(seen, x); x)
        first = [note(1); [note(2), note(3)]; note(4)]
        second = Any[note(5); note(6)]
        return string(seen, first, second)
    end
    function run_errors(text::String)
        try
            return describe(Int[[1]; text])
        catch exception
            return string(typeof(exception))
        end
    end
    function run_other_errors(text::String)
        try
            return describe(Int[[1]; hide([2.5])])
        catch exception
            return string(typeof(exception), " ", sprint(showerror, exception))
        end
    end
    """

@testset "a joined list stands in each place of a value, and an own method of `vcat` takes its parts" begin
    calls = [name => text for name in ("run_uses", "run_order", "run_errors", "run_other_errors") for text in ("abc", "xyz")]
    for is_direct in (false, true)
        program = compile_program(JOINED_LIBRARY * JOINED_PROGRAM * JOINED_USES; is_direct)
        @test find_differences(program, write_for_julia(JOINED_PROGRAM * JOINED_USES), calls) == []
    end
end

print_joined(value) = Compiler.print_definitions(read_text("function f(a, b)\n return $value\nend\n"))

@testset "a joined list keeps its form in the print" begin
    for value in ("[a; b]", "Int[a; b]", "[a;]", "Vector{Int}[a; b; a]", "[[a; b]; [a, b]]", "[f(a); b + 1]", "vcat(a, b)", "[a; b][1]", "f([a; b]; key = [b; a])", "[a; (c = b; a)]")
        @test print_joined(value) == "function f(a, b)\n    return $value\nend\n"
    end
    # A new line divides two parts as the `;` does.
    @test print_joined("[a\n b]") == print_joined("[a; b]")
    @test print_joined("[a;\n b;\n]") == print_joined("[a; b]")
    long = "[combine_the_first_values(a, b); combine_the_second_values(a, b); combine_the_third_values(a, b); combine_the_fourth_values(a, b); combine_the_fifth_values(a, b)]"
    printed = print_joined(long)
    @test all(line -> length(line) <= Compiler.LINE_LIMIT, split(printed, '\n'))
    @test print_joined(match(r"return ((?s:.*))\nend", printed)[1]) == printed
end
