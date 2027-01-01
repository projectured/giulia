# The order of a chain of assignments such as `x = box.count = value`: the value first, and then the places from the last one to the first. Each program runs in Giulia and in stock Julia, and both
# give the same text.

load_helpers("LanguageRun", "LanguageText", "PlaceOrder")

const CHAIN_CASES = [
    # A chain computes its value first, and then the last place, and the first one at the end.
    ("outer = Outer(a, c)", "outer.inner = b", "x = outer.inner.count = change()", TWO_INNER),
    ("outer = Outer(a, c)", "outer = Outer(b, d)", "x = outer.inner.count = change()", TWO_INNER),
    ("outer = Outer(a, c)", "outer.inner = b", "x = (outer.inner.count = change())", TWO_INNER),
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count = x = change()", TWO_INNER),
    ("outer = Outer(a, c)", "outer.inner = b", "x, y = outer.items = [change(), 1]", "outer.items[1], x, y"),
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count, x = y = (change(), 1)", "$TWO_INNER, x, y[1]"),
    ("outer = Outer(a, c)\nother = outer", "outer = Outer(b, d)", "outer = other = Outer(Inner(change()), d)", "outer.inner.count, other.items[1]"),
    ("outer = Outer(a, c)", "a.count = 9", "outer.inner = b = Inner(change())", "outer.inner.count, \" \", b.count"),
    ("outer = Outer(a, c)\ninner = a", "a.count = 9", "inner = outer.inner = inner.count == 1 ? b : a", "outer.inner.count, \" \", inner.count"),
    ("outer = Outer(a, c)", "outer.items = d", "outer.items[1] = outer.inner.count = change()", "$TWO_LISTS, a.count"),
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count = outer.items[1] = change()", "$TWO_LISTS, $TWO_INNER"),
    ("outer = Outer(a, c)\nx = 1", "outer.inner = b", "let x = outer.inner.count = x + change()\nouter.items[1] = x\nend", TWO_INNER),
    # An update and an assignment in a block are no part of the chain around them. A long form with the same tree as an update is a part of it.
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count = c[2] += change()", "$TWO_LISTS, $TWO_INNER"),
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count = (c[2] += change())", "$TWO_LISTS, $TWO_INNER"),
    ("outer = Outer(a, c)", "outer.inner = b", "outer.inner.count = c[2] = c[2] + change()", "$TWO_LISTS, $TWO_INNER"),
    ("outer = Outer(a, c)\nn = 1", "outer.inner = b", "outer.inner.count = n += change()", "$TWO_INNER, n"),
    ("outer = Outer(a, c)\nn = 1", "outer.inner = b", "outer.inner.count = n = n + change()", "$TWO_INNER, n"),
    ("outer = Outer(a, c)", "outer.inner = b", "x = outer.inner.count += change()", TWO_INNER),
    ("outer = Outer(a, c)", "outer.inner = b", "x = begin\nouter.inner.count = change()\nend", TWO_INNER),
    ("outer = Outer(a, c)", "outer.inner = b", "x = if length(c) == 2\nouter.inner.count = change()\nelse\n0\nend", TWO_INNER)]

@testset "a chain of assignments computes its value and its places in the order of stock Julia" begin
    @test find_wrong_places(CHAIN_CASES) == []
end

@testset "random assignments and chains have the order of stock Julia" begin
    @test sum(compare_random_places(MersenneTwister(seed), 60; starts = RUN_FUNCTIONS).different for seed in 1:2) == 0
end
