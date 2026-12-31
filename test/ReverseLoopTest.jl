# The loops from the last item to the first one, `Iterators.reverse(items)` of Julia, and the value of `Iterators.filter(test, items)`. A program writes `reverse_iterator(items)` and `Filter(test, items)`.
# Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const REVERSE_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl")
const REVERSE_HEAD = "using Base.Iterators: Filter, Zip, take\nconst ReverseIterator = Iterators.Reverse\nconst reverse_iterator = Iterators.reverse\nimport Base: reverse\n"

# The two cursors are those of the parser of Julia: a loop from the last child to the first one, whose state has two numbers.
const REVERSE_FUNCTIONS = """
    function u(x)::UInt32
        return UInt32(x)
    end
    function hide(value)::Any
        return value
    end
    function show_loop(items::I)::String where {I}
        parts = Any[]
        for item in items
            push!(parts, item)
            length(parts) > 9 && break
        end
        return string(parts)
    end
    function pair_items(items::A, others::B) where {A, B}
        return Zip{Tuple{A,B}}((items, others))
    end
    function pair_items(items::A, others::B, more::C) where {A, B, C}
        return Zip{Tuple{A,B,C}}((items, others, more))
    end
    struct Cursor
        nodes::Vector{Int}
        position::UInt32
    end
    struct OtherCursor
        cursor::Cursor
    end
    function reverse(node::Union{Cursor,OtherCursor})
        return ReverseIterator(node)
    end
    function Base.iterate(node::ReverseIterator{Cursor}, state::Tuple{UInt32,UInt32} = (node.itr.position - UInt32(1), UInt32(0)))::Union{Nothing,Tuple{Int,Tuple{UInt32,UInt32}}}
        place, final = state
        if place == final
            return nothing
        end
        return (node.itr.nodes[Int(place)], (place - UInt32(1), final))
    end
    function Base.iterate(node::ReverseIterator{OtherCursor})::Union{Nothing,Tuple{Int,Tuple{UInt32,UInt32}}}
        return iterate(ReverseIterator(node.itr.cursor))
    end
    function Base.iterate(node::ReverseIterator{OtherCursor}, state::Tuple{UInt32,UInt32})::Union{Nothing,Tuple{Int,Tuple{UInt32,UInt32}}}
        return iterate(ReverseIterator(node.itr.cursor), state)
    end
    # The parser has this method for its speed. It gives the items twice here, so the text of a loop says that it runs.
    function Base.iterate(items::Filter{F,ReverseIterator{T}}, state...) where {F, T<:Union{Cursor,OtherCursor}}
        found = iterate(items.itr, state...)
        while found !== nothing
            if items.flt(found[1])
                return (2 * found[1], found[2])
            end
            found = iterate(items.itr, found[2])
        end
        return nothing
    end
    function should_include(node::Int)
        return node > 1
    end
    function list_children(cursor::Union{Cursor,OtherCursor})
        return Filter(should_include, reverse_iterator(cursor))
    end
    """

const REVERSED_ITEMS = ["[1, 2, 3]", "Int[]", "[\"a\", \"b\"]", "Any[1, \"a\"]", "\"aéb\"", "\"\"", "(1, \"a\", 2.5)", "(4, 5)", "(a = 1, b = \"x\")", "1:3", "u(1):u(3)", "1:2:6", "view([1, 2, 3], 2:3)", "SubString(\"xaéb\", 2)",
                        "pair_items([1, 2], [3, 4])", "pair_items(1:3, \"abc\", (7, 8, 9))", "pair_items([1, 2, 3], [4, 5])", "enumerate([5, 6])", "enumerate(\"ab\")", "enumerate((1, \"b\"))", "enumerate(1:2)",
                        "reverse_iterator([1, 2])", "Filter(isodd, [1, 2, 3])", "(x + 1 for x in [1, 2])", "(x for x in [1, 2, 3] if x > 1)", "enumerate(reverse_iterator([7, 8]))"]
# An array of a loop over no item has another type here.
const COLLECTED_ITEMS = filter(!=("Int[]"), REVERSED_ITEMS)

const REVERSE_CALLS = [
    ["return show_loop(reverse_iterator($items))" for items in REVERSED_ITEMS]; ["return string(collect(reverse_iterator($items)))" for items in COLLECTED_ITEMS];
    ["return show_loop(hide(reverse_iterator(hide($items))))" for items in REVERSED_ITEMS];
    "r = reverse_iterator([1, 2, 3])\nreturn string(length(r), first(r), last(r), isempty(r), 2 in r, 9 in r, sum(r), maximum(r), foldl(-, r), any(isodd, r), eltype(r), join(r, \",\"), r.itr)";
    "r = reverse_iterator(\"aé\")\nreturn string(length(r), first(r), last(r), isempty(r), 'a' in r, eltype(r), join(r, \",\"), r.itr)";
    "r = reverse_iterator((1, \"b\"))\nreturn string(length(r), first(r), last(r), isempty(r))";
    "r = reverse_iterator(enumerate([4, 5]))\nreturn string(length(r), first(r), last(r), isempty(reverse_iterator(Int[])), isempty(reverse_iterator(\"\")), reverse_iterator(5), reverse_iterator('c'))";
    "r = reverse_iterator([1, 2])\nreturn string(Set(r) == Set([1, 2]), append!([0], r), map(x -> x + 1, r), [x for x in reverse_iterator(\"ab\") if x != 'a'], collect(take(r, 1)), (r...,))";
    "for (i, x) in reverse_iterator(enumerate([\"a\", \"b\"]))\ni == 2 && return string(i, x)\nend\nreturn \"\"";
    "for (a, b, c) in reverse_iterator(pair_items([1, 2], \"xy\", (3.5, 4)))\nreturn string(a, b, c)\nend\nreturn \"\"";
    "n = 0\nfor x in reverse_iterator([1, 2, 3])\nn = 10n + x\nend\nreturn string(n)"; "return string(first(reverse_iterator(Int[])))"]

const FILTER_CALLS = [
    "f = Filter(isodd, [1, 2, 3])\nreturn string(typeof(f) === typeof(Filter(isodd, [2])), f.itr, f.flt(3), first(f), isempty(Filter(isodd, [2])), 3 in f, sum(f), eltype(f), show_loop(f), show_loop(hide(f)))";
    ["c = $cursor\nreturn string(show_loop(reverse_iterator(c)), show_loop(reverse(c)), show_loop(list_children(c)), first(list_children(c)), show_loop(hide(list_children(c))))" for cursor in
     ("Cursor([1, 2, 3, 0], u(4))", "OtherCursor(Cursor([1, 2, 3, 0], u(4)))")];
    "c = Cursor([1, 2, 3, 0], u(4))\nn = 0\nfor x in list_children(c)\nn = 10n + x\nend\nfor x in reverse(c)\nn = 10n + x\nend\nreturn string(n)";
    "c = Cursor([1, 2, 3, 0], u(1))\nreturn string(isempty(list_children(c)), iterate(reverse(c)) === nothing)";
    "items = list_children(Cursor([1, 2, 3, 0], u(4)))\nfound = iterate(items)\nfound === nothing && return \"\"\nnext = iterate(items, found[2])\nnext === nothing && return \"\"\nreturn string(found, next, iterate(items, next[2]))"]

@testset "a loop from the last item, and the value of a filter" begin
    @test compare_bodies(REVERSE_LIBRARY, REVERSE_FUNCTIONS, [REVERSE_CALLS; FILTER_CALLS]; julia_head = REVERSE_HEAD) == []
end
