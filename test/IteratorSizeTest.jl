# `IteratorSize` and `IteratorEltype` of a program: what a collection says about its items before a loop, and the functions that ask it. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const SIZE_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl")
const SIZE_HEAD = "import Base: IteratorSize, IteratorEltype, eltype\nusing Base: SizeUnknown, HasLength, HasShape, IsInfinite, HasEltype, EltypeUnknown\n" *
                  "using Base.Iterators: Filter, take, drop, flatten, countfrom, product, Zip\nconst ReverseIterator = Iterators.Reverse\nconst reverse_iterator = Iterators.reverse\n"

# The first two collections are those of the parser of Julia: a lexer, which knows the type of its tokens and not their count, and a cursor for a loop from the last child.
const SIZE_FUNCTIONS = """
    abstract type Token end
    struct Word <: Token
        text::String
    end
    struct Sign <: Token
        code::Int
    end
    struct Lexer{T}
        text::T
    end
    function Base.iterate(lexer::Lexer, place::Int = 1)::Union{Nothing,Tuple{Token,Int}}
        if place > ncodeunits(lexer.text)
            return nothing
        end
        byte = Int(codeunit(lexer.text, place))
        if byte > 64
            return (Word(string(Char(byte))), place + 1)
        end
        return (Sign(byte), place + 1)
    end
    function IteratorSize(::Type{<:Lexer})
        return SizeUnknown()
    end
    function IteratorEltype(::Type{<:Lexer})
        return HasEltype()
    end
    function eltype(::Type{<:Lexer})
        return Token
    end
    struct Cursor
        nodes::Vector{Int}
    end
    function Base.iterate(node::ReverseIterator{Cursor}, place::Int = length(node.itr.nodes))::Union{Nothing,Tuple{Int,Int}}
        return place == 0 ? nothing : (node.itr.nodes[place], place - 1)
    end
    function IteratorSize(::Type{ReverseIterator{Cursor}})
        return SizeUnknown()
    end
    # A collection with a length, one whose length is too small, one without a type of its items, and one without an end.
    struct Row
        count::Int
        length::Int
    end
    function Base.iterate(row::Row, place::Int = 1)::Union{Nothing,Tuple{Int,Int}}
        return place > row.count ? nothing : (10 * place, place + 1)
    end
    function Base.length(row::Row)
        return row.length
    end
    struct Mixed
        count::Int
    end
    function Base.iterate(mixed::Mixed, place::Int = 1)::Union{Nothing,Tuple{Union{Float64,Int},Int}}
        if place > mixed.count
            return nothing
        elseif place > 2
            return (0.5, place + 1)
        end
        return (place, place + 1)
    end
    function Base.length(mixed::Mixed)
        return mixed.count
    end
    function IteratorEltype(::Type{Mixed})
        return EltypeUnknown()
    end
    struct Endless
    end
    function Base.iterate(endless::Endless, place::Int = 1)::Union{Nothing,Tuple{Int,Int}}
        return (place, place + 1)
    end
    function IteratorSize(::Type{Endless})
        return IsInfinite()
    end
    function eltype(::Type{Endless})
        return Int
    end
    function pair_items(items::A, others::B) where {A, B}
        return Zip{Tuple{A,B}}((items, others))
    end
    function pair_items(items::A, others::B, more::C) where {A, B, C}
        return Zip{Tuple{A,B,C}}((items, others, more))
    end
    function hide(value)::Any
        return value
    end
    # The name of an answer without the `Base.` that Julia prints.
    function name_size(items::C)::String where {C}
        size = IteratorSize(items)
        name = size isa SizeUnknown ? "unknown" : size isa HasLength ? "length" : size isa IsInfinite ? "endless" : size isa HasShape{1} ? "list" : "value"
        return string(name, IteratorEltype(items) isa HasEltype ? " known" : " open")
    end
    function name_type(::Type{C})::String where {C}
        return string(IteratorSize(C) isa SizeUnknown, IteratorEltype(C) isa EltypeUnknown)
    end
    """

const SIZE_ITEMS = ["Lexer(\"a1\")", "Row(2, 2)", "Mixed(3)", "Endless()", "reverse_iterator(Cursor([1, 2]))", "[1]", "1:2", "view([1, 2], 1:1)", "\"ab\"", "Dict(1 => 2)", "Set([1])", "5", "'c'", "take([1], 1)",
                    "take(Lexer(\"a\"), 1)", "take(Endless(), 1)", "drop([1], 1)", "drop(Lexer(\"a\"), 1)", "drop(countfrom(1), 1)", "countfrom(1)", "enumerate([1])", "enumerate(Lexer(\"a\"))", "Filter(isodd, [1])",
                    "(x for x in [1])", "(x for x in Lexer(\"a\"))", "(x for x in [1] if x > 1)", "reverse_iterator([1])", "flatten([[1]])", "flatten(Any[1])", "nothing",
                    "pair_items([1], 1:2)", "pair_items([1], Set([1]))", "pair_items(countfrom(1), [1])", "pair_items(countfrom(1), countfrom(1))", "pair_items(Lexer(\"a\"), [1])", "pair_items([1], Any[1], \"a\")", "pair_items([1], (x for x in [1]))", "zip([1], 1:2)", "product([1], 1:2)", "product([1], countfrom(1))",
                    "product([1], (x for x in [1] if x > 1))"]

const SIZE_CALLS = [
    ["return name_size($items)" for items in SIZE_ITEMS]; ["return name_size(hide($items))" for items in SIZE_ITEMS];
    "return string(name_type(Any), name_type(Lexer), name_type(Lexer{String}), name_type(Vector{Int}), name_type(Vector), name_type(Int), name_type(Union{Lexer{String},Row}))";
    "tokens = collect(Lexer(\"a1\"))\nreturn string(typeof(tokens), tokens, typeof(collect(Lexer(\"\"))), typeof(collect(hide(Lexer(\"b\")))), typeof([token for token in Lexer(\"ab\")]), typeof(collect(token for token in Lexer(\"a1\"))))";
    "tokens = Lexer(\"a1b\")\nreturn string(collect(take(tokens, 2)), typeof(collect(take(tokens, 1))), typeof(collect(drop(tokens, 9))), collect(Filter(token -> token isa Word, tokens)), eltype(tokens))";
    "return string(collect(reverse_iterator(Cursor([1, 2, 3]))), collect(take(reverse_iterator(Cursor([1, 2, 3])), 2)))";
    "return string(collect(Row(2, 2)), typeof(collect(Row(2, 2))), collect(hide(Row(1, 1))), length(take(Row(5, 5), 3)), length(take(Row(2, 2), 3)), length(drop(Row(5, 5), 3)), length(drop(Row(1, 1), 3)))";
    "return string(collect(Row(3, 2)))"; "return string(collect(hide(Row(3, 2))))";
    "return string(collect(Mixed(2)), collect(Mixed(3)), typeof(collect(Mixed(0))) === Vector{Union{}}, collect(take(Mixed(3), 1)))";
    "return string(length(take(Endless(), 4)), collect(take(Endless(), 2)), typeof(collect(take(Endless(), 0))), length(take([1, 2, 3], 2)), length(drop([1, 2, 3], 2)), length(take(countfrom(3), 5)), length(take(\"aéb\", 9)))";
    "return string(collect(take(Any[1, 2], 1)), collect(drop(Real[1, 2.5], 1)), collect(take(Int[], 1)), collect(Filter(isodd, Any[1, 2])), collect(enumerate(Any[1])), collect(pair_items(Any[1], [2], \"a\")), collect(pair_items(Lexer(\"a\"), 1:3)), collect(reverse_iterator(Any[1, 2])), collect(flatten([Any[1], Any[2]])), collect(take([1, 2.5], 1)))";
    "return string(length(enumerate(Row(4, 4))), length(x for x in Row(4, 4)), sum(Row(2, 2)), sum(take(Row(2, 2), 0); init = 0), append!([1], Row(2, 2)), append!(Any[], Lexer(\"a\")))"]

@testset "a program says what its collection knows about its items" begin
    @test compare_bodies(SIZE_LIBRARY, SIZE_FUNCTIONS, SIZE_CALLS; julia_head = SIZE_HEAD) == []
end
