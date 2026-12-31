# `T[first; second]`, the places of a joined list in a program, the types that a caller knows, own methods of `vcat`, and the print. The programs are compared with stock Julia.

load_helpers("JoinedListUse")

@testset "a joined list with a written type is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(3)); is_open = true, make_text = (names, index) -> "Any" * join_parts_of_text(names)) == []
    numbers = ["[1, 2]", "Int[]", "1:3", "Steps(1)", "UInt8[7]", "3", "UInt8(9)", "[true]", "falses(1)", "true"]
    random = MersenneTwister(4)
    groups = [[rand(random, numbers) for _ in 1:rand(random, 1:5)] for _ in 1:60]
    types = ("Any", "Float64", "Int", "Real", "Union{Nothing,Int}")
    @test find_joined_differences(groups; is_open = false, make_text = (names, index) -> types[mod1(index, end)] * join_parts_of_text(names)) == []
end

# The places of a joined list in a program, the types that a caller knows, and own methods.
const JOINED_USES = """
    struct Page
        lines::Vector{String}
        rows::Int
    end
    function Base.vcat(page::Page, others::Page...)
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
