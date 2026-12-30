# The reader takes a rule without brackets, such as `sum(f(x) for x in items if test(x))`, where the parser of Julia takes it, and the printer writes it again.

load_helpers("LanguageComparison", "RuleTexts")

"Elements whose text starts with a digit. The call of the rule then starts with a digit too, as a number such as `0x1f` does."
const NUMBER_ELEMENTS = ["1", "0x1f", "2x"]

"Elements that start with a mark. The call of the rule then starts with the `@` too, but the mark is only that of the element."
const MARKED_ELEMENTS = ["@inbounds(a[x])", "(@inline f(x))"]

@testset "a rule without brackets has the tree of Julia" begin
    # As a value in parentheses, and as a value of a call.
    places = ["(@)", "f(@)", "f(@; c = 1)", "f(b, @)", "f(y -> b, @)", "f((@), b)", "(@).x", "(@)[1]", "((@), b)", "[(@), b]", "f(@).x", "f(@) + 1", "f(g(@))", "x -> f(@)", "f(k = (@))", "a.x(@)", "Base.length(@)", "\"\$(f(@))\"",
              "Vector{Int}(@)", "\"\$(@)\"", "f(@, b)", "f(@, c = 1)", "f(@...)", "f(; k = @)", "f(k = @)", "(@, b)", "(b, @)", "(@; c = 1)", "(@,)", "f(@,)", "f(b...; @)", "f(@) do y\n b\n end"]
    rules = ["function f(a, b)\n return $(replace(place, "@" => element * loop))\nend" for place in places for element in RULE_ELEMENTS for loop in RULE_LOOPS]
    @test compare_readers(rules).different == 0
    @test compare_readers(rules).accepted > 1500
    kept = ["function f(a, b)\n return $(replace(place, "@" => element * loop))\nend" for place in places[1:18] for element in [RULE_ELEMENTS[1:8]; NUMBER_ELEMENTS; MARKED_ELEMENTS] for loop in RULE_LOOPS[1:10]]
    @test compare_readers(kept) == (; accepted = length(kept), rejected = 0, stricter = 0, different = 0)
    # The print of each one has the same tree, and its print has the same bytes.
    @test all(kept) do text
        printed = Compiler.print_definitions(read_text(text))
        return describe_definitions(printed) == describe_definitions(text) && Compiler.print_definitions(read_text(printed)) == printed
    end
end
