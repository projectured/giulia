# The loops and the elements of a list from a rule, for the tests that compare the reader with the parser of Julia. The language takes the first ten loops and the first eight elements.

const RULE_LOOPS = [" for x in a", "\n for x in a", " for x in a if b", " for x in a\n if b", " for x in a if x || b", " for (x, y) in a", " for (x, y) in a if x", " for x = a", " for x in a for y in x if y", " for x in a if b for y in x",
                    " for x in a, y in b", " for x in a\n if b\n for y in b", " for x in a:b", " for x in (a, b)", " for x in a if b, a", " for x in a b", " for", " for x", " for x in", " if a", " for x in a if", " for x in a for y in b for z in x if z", " for x in a if x => b", " for x in a if (x => b)",
                    "for x in a", " for x in (a)for y in b", "#= a =#for x in a", " for x in (a)if b", " for x in a[1]for y in b", " for x in a[1]if b", " for _ in a", " for _ in a if b for __ in x"]

const RULE_ELEMENTS = ["x", "x + y", "f(x)", "(x, y)", "[x]", "[y for y in x]", "y -> x", "-x", "x -y", "a && x", "x = y", "@async f(x)", "x, y", "", "x ? a : b", "x:y", "x...", "y -> @async f(y)", "(@async f(x))", "@async(f(x))", "x[1]", "1", "0x1f + x", "2x", "(x)", "_", "_ -> x", "(_, x, _::Int) -> x"]
