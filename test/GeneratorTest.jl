# A list from a rule without brackets, such as `sum(x * x for x in items if x > 1)`: the calls with a list of numbers or with a text, and what the language refuses. `GeneratorValueTest` and
# `GeneratorPairTest` have the calls with other values.

load_helpers("GeneratorUse")

test_rules(("numbers", "text"))

const RULE_WITHOUT_LIBRARY = "there is no method Base.Generator(Closure {1, use(Vector{Int})}, Vector{Int}); a list from a rule without brackets, such as `(f(x) for x in items)`, needs the methods of the library for `Base.Generator`, `Base.Filter` and `Base.Flatten`"
const RULE_OF_SAME_FUNCTION = "use(Vector{Int}) gives a closure of its own to iterate(Generator), which needs a written result type; a list from a rule needs its brackets here, as in `for y in [x + 1 for x in items]`"

@testset "a list from a rule without brackets that the language refuses" begin
    for (has_library, value, message) in [
            (false, "sum(x + 1 for x in items)", RULE_WITHOUT_LIBRARY),
            (true, "sum(x for x in items, y in items)", "a `,` between two loops needs a list in brackets, as in `sum([r * c for r in rows, c in columns])`"),
            (true, "sum(1for x in items)", "a space must stand before the `for` of a list from a rule"),
            (true, "[x for x in (items)for y in items]", "a space must stand before the `for` of a list from a rule"),
            (true, "sum(x for x in items if x > 1, y in items)", "no value can stand behind a list from a rule; put the list into parentheses of its own"),
            (true, "sum(x for x in items; y + 1 for y in items)", "this is not in the language"),
            (true, "sum(z for x in items)", "there is no variable or constant z"),
            (true, "sum(x.size for x in items)", "Int has no field size"),
            (true, "sum(a for (a, b) in items)", "only a tuple, a pair or an array gives its parts, argument 1 gives Int"),
            (true, "sum(error(\"no\") for x in items)", "`error(\"no\")`: this call gives no value"),
            (true, "sum(_ for _ in items)", "`_` can not be a name"),
            (true, "[y for y in (x + 1 for x in items)]", RULE_OF_SAME_FUNCTION)]
        text = "function use(items::Vector{Int})\n return $value\nend\n"
        messages = try
            unique(last.(find_errors(ask_about(string(has_library ? GENERATOR_LIBRARY : "", "\n", text)))))
        catch exception
            [sprint(showerror, exception)]
        end
        @test (value, length(messages), messages) == (value, 1, messages) && contains(only(messages), message)
    end
end
