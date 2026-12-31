# The program of the tests of an order as a value, such as `By(length, Reverse)`. Each order has a type of its own, and one program with all of them needs more memory than a test file can have. So
# `OrderValueTest.jl` has the orders of numbers, and `OrderKeywordTest.jl` those of texts, floats and places, the keywords and single calls.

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

"A list of random items as a text of the program. `make` gives the text of one item."
write_random_list(make, count) = "[$(join((make() for _ in 1:count), ", "))]"

"The bodies whose results are not those of stock Julia, with the outcomes of both."
compare_orders(bodies) = compare_bodies(CALL_LIBRARY, ORDER_TYPES, bodies; julia_head = ORDER_HEAD)
