# The values that describe an order, such as `By(length, Reverse)`, and the keyword `order` of the functions that sort and search. Stock Julia runs the same calls with `Base.Order`.

using Random: Xoshiro

load_helpers("LanguageComparison", "LanguageRun", "LanguageText", "LibraryCalls")

"The names that stock Julia needs before the program. There, a program must import `lt` before it writes a method of it."
const ORDER_HEAD = "using Base.Order\nimport Base.Order: lt\n"

const ORDER_TYPES = """
    # The order of a program: the even numbers up to a limit come first.
    struct EvenFirst <: Ordering
        limit::Int
    end
    function lt(order::EvenFirst, a::Int, b::Int)::Bool
        is_first = iseven(a) && a <= order.limit
        if is_first == (iseven(b) && b <= order.limit)
            return a < b
        end
        return is_first
    end
    struct Rated
        rank::Int
        name::String
    end
    function Base.isless(a::Rated, b::Rated)::Bool
        return a.rank < b.rank
    end
    function show_item(item::I)::String where {I}
        return string(item)
    end
    function show_item(item::Rated)::String
        return item.name
    end
    function open_value(value)::Any
        return value
    end
    function try_call(action::F)::String where {F}
        try
            return string(action())
        catch exception
            return string(typeof(exception))
        end
    end
    # What each function of the library gives for one order, one list and some values.
    function describe_order(order::O, items::A, values::V)::String where {O, A, V}
        sorted = sort(items; order)
        changed = copy(items)
        sort!(changed; order)
        parts = String[join([show_item(item) for item in sorted], " "), string(sortperm(items; order)), string(issorted(items; order), issorted(items, order), issorted(sorted; order))]
        push!(parts, join([show_item(item) for item in changed], " "))
        push!(parts, join([show_item(item) for item in sort(items; order, rev = true)], " "))
        push!(parts, string(sortperm(items; order, rev = true), issorted(items; order, rev = true)))
        for value in values
            push!(parts, string(searchsortedfirst(sorted, value; order), " ", searchsortedlast(sorted, value; order), " ", searchsortedfirst(sorted, value, order), " ", searchsortedlast(sorted, value, order)))
            push!(parts, string(searchsortedfirst(sorted, value, 2, length(sorted) - 1, order), " ", searchsortedlast(sorted, value, 2, length(sorted) - 1, order)))
            push!(parts, string([lt(order, value, item) for item in items], lt(reverse(order), value, value)))
        end
        return join(parts, "|")
    end
    function describe_both(order::O, items::A, values::V)::String where {O, A, V}
        known = describe_order(order, items, values)
        opened = describe_order(open_value(order), open_value(items), open_value(values))
        return string(known, " ", known == opened)
    end
    # The order that the four keywords describe together.
    function describe_keywords(lt::L, by::F, rev, order::O, items::A)::String where {L, F, O, A}
        combined = ord(lt, by, rev, order)
        return string(sort(items; lt, by, rev, order), sort(items; order = combined), sortperm(items; lt, by, rev, order), issorted(items; lt, by, rev, order), searchsortedfirst(sort(items; order = combined), items[1]; lt, by, rev, order),
            searchsortedlast(sort(items; order = combined), items[1]; lt, by, rev, order))
    end
    """

const NUMBER_ORDERS = ["Forward", "Reverse", "By(abs)", "By(abs, Reverse)", "Lt(>)", "Lt((a, b) -> a % 3 < b % 3)", "ReverseOrdering(By(abs))", "By(number -> number % 3, By(number -> -number))", "By(abs, Lt(>))", "reverse(Lt(<))",
                       "EvenFirst(2)", "ReverseOrdering(EvenFirst(9))", "By(number -> number + 1, EvenFirst(0))", "ord(isless, abs, true)", "ord(<, identity, nothing, Reverse)", "ord(>, abs, false)", "ord(isless, identity, true, EvenFirst(1))",
                       "ReverseOrdering()", "By(number -> [1, 2.5][mod1(number, 2)])"]
const TEXT_ORDERS = ["Forward", "Reverse", "By(length)", "By(length, Reverse)", "By(text -> [text, uppercase(text)], By(last, Reverse))", "By(text -> (length(text), text), Reverse)", "Lt((a, b) -> uppercase(a) < uppercase(b))"]
const FLOAT_ORDERS = ["Forward", "Reverse", "By(abs)", "By(number -> -number)", "Lt(<)"]
const PLACE_ORDERS = ["Perm(Forward, weights)", "Perm(Reverse, weights)", "Perm(By(abs), weights)", "ReverseOrdering(Perm(By(abs, Reverse), weights))", "Perm(Perm(Forward, weights), [3, 1, 4, 2, 6, 5])", "By(place -> weights[place], Reverse)"]
const KEYWORDS = ["isless, identity, nothing, Forward", "isless, abs, true, Reverse", ">, identity, false, Forward", ">, abs, true, Reverse", "isless, abs, false, By(number -> number % 4)", "isless, identity, true, EvenFirst(3)",
                  "(a, b) -> a % 4 < b % 4, abs, nothing, Reverse"]

"Calls whose results need no list: the parts of an order, the types that it compares, and the exceptions."
const SINGLE_CALLS = ["ReverseOrdering(Reverse) === Forward", "reverse(Forward) === Reverse", "ReverseOrdering() === Reverse", "By(abs).order === Forward", "ReverseOrdering(By(abs)).order === Reverse", "ReverseOrdering(By(abs)) isa By",
                      "ReverseOrdering(Perm(Forward, [2, 1])).data", "ReverseOrdering(Perm(Forward, [2, 1])).order === Reverse", "Reverse isa DirectOrdering, By(abs) isa DirectOrdering, Forward isa DirectOrdering, ReverseOrdering(Lt(<)) isa DirectOrdering",
                      "ord(isless, identity, nothing) === Forward", "ord(isless, identity, true) === Reverse", "ord(isless, abs, nothing) isa By", "ord(>, identity, nothing) isa Lt", "ord(>, abs, true) isa By",
                      "ordtype(Forward, [1.5])", "ordtype(Reverse, [\"a\"])", "ordtype(By(length), [\"ab\"])", "ordtype(By(first), Vector{Int}[])", "ordtype(Perm(Reverse, [\"a\"]), [1])", "ordtype(Lt(<), Any[1])",
                      "try_call(() -> sort([2, 1]; lt = >, order = By(abs)))", "try_call(() -> ord(>, abs, true, EvenFirst(1)))", "try_call(() -> sort(Any[1, \"a\"]; order = Reverse))", "try_call(() -> sort([2, 1]; order = Lt((a, b) -> nothing)))",
                      "try_call(() -> sort([2, 1]; order = open_value(3)))", "try_call(() -> sort([2, 1]; rev = open_value(1)))", "sort([3, 1, 2]; by = open_value(-), lt = open_value(<))",
                      "sort([Rated(2, \"b\"), Rated(1, \"c\"), Rated(2, \"a\")]; order = Reverse)[1].name", "sort([3, 1, 2], rev = nothing)", "issorted([3, 2, 1]; order = Reverse, rev = false)", "sort(3:-1:1; order = Reverse)", "sort(\"cab\" |> collect; order = By(uppercase, Reverse))"]

@testset "an order as a value gives the results of stock Julia" begin
    rng = Xoshiro(329)
    draw(make, count) = "[$(join((make() for _ in 1:count), ", "))]"
    draw_number() = rand(rng, -9:9)
    draw_text() = repr(join(rand(rng, ['a', 'B', 'c', 'é'], rand(rng, 1:4))))
    draw_float() = rand(rng, ["0.0", "-0.0", "1.5", "-2.5", "NaN", "Inf", "3.25"])
    # Two programs, because each order has a type of its own, and one program with all of them needs more memory than a test file can have.
    numbers = ["return describe_both($order, $(draw(draw_number, count)), $(draw(draw_number, 3)))" for order in NUMBER_ORDERS for count in (6, 30)]
    others = [
        ["return describe_both($order, $(draw(draw_text, count)), $(draw(draw_text, 2)))" for order in TEXT_ORDERS for count in (5, 25)];
        ["return describe_both($order, $(draw(draw_float, 9)), $(draw(draw_float, 2)))" for order in FLOAT_ORDERS];
        ["weights = $(draw(draw_number, 6))\nreturn describe_both($order, [3, 1, 6, 2, 5, 4], [2, 5])" for order in PLACE_ORDERS];
        ["return describe_keywords($keywords, $(draw(draw_number, 12)))" for keywords in KEYWORDS];
        ["return string($call)" for call in SINGLE_CALLS]]
    for bodies in (numbers, others)
        @test compare_bodies(CALL_LIBRARY, ORDER_TYPES, bodies; julia_head = ORDER_HEAD) == []
        GC.gc()
    end
end
