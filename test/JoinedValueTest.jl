# `T[first; second]` with the types of stock Julia, and the print of a joined list. `JoinedPlaceTest.jl` has the places of a list in a program.

load_helpers("JoinedListUse")

@testset "a joined list with a written type is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(3)); is_open = true, make_text = (names, index) -> "Any" * join_parts_of_text(names)) == []
    numbers = ["[1, 2]", "Int[]", "1:3", "Steps(1)", "UInt8[7]", "3", "UInt8(9)", "[true]", "falses(1)", "true"]
    random = MersenneTwister(4)
    groups = [[rand(random, numbers) for _ in 1:rand(random, 1:5)] for _ in 1:60]
    types = ("Any", "Float64", "Int", "Real", "Union{Nothing,Int}")
    @test find_joined_differences(groups; is_open = false, make_text = (names, index) -> types[mod1(index, end)] * join_parts_of_text(names)) == []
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
