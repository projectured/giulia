# The functions of the library for each collection whose items a loop computes, such as `take(items, 2)` and a rule without brackets. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const COMPUTED_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "generator.gl", "fold.gl")

const COMPUTED_BODIES = [
    # The functions for each collection whose items a loop computes.
    "return string(collect(take([1, 2, 3], 2)), sum(drop([1, 2.5, 3], 1)), first(flatten([[4], [5]])), last(flatten([[4], [5, 6]])), collect(flatten([1, 2.5])), collect(flatten(3)), unique(flatten([[1, 2], [1]])), join(take(\"aéb\", 2), \"-\"))",
    "return string(any(isodd, drop([1, 2], 1)), count(isodd, take(countfrom(), 5)), isempty(drop([1], 1)), 3 in flatten([[1], [3]]), maximum(length, partition([1, 2, 3], 2)), foldl(-, take(countfrom(2), 3)))",
    "items = enumerate([\"a\", \"b\"])\nreturn string(items, collect(items), length(items), first(items), last(items), items.itr, eltype(items), map(((place, item),) -> string(place, item), items), Dict(items)[2])",
    "items = enumerate(Union{Nothing,Int}[1, nothing])\nreturn string(typeof(collect(items)), collect(enumerate(x for x in 1:4 if x > 2)), sum(first, enumerate(\"aéb\")), [place for (place, _) in items])",
    # `map` over a list, a rule, a text, a number, and over more than one list.
    "return string(map(x -> x + 1, [1, 2]), map(x -> x > 1 ? 0.5 : x, 1:2), map(length, [\"a\", \"bc\"]), map(x -> (x, 1), take(\"abc\", 2)), map(uppercase, \"aé\"), map(x -> x + 1, 4), map(x -> x + 1, (a = 1, b = 2)))",
    "return string(map((x, y) -> x * y, [1, 2], [3, 4, 5]), map((x, y, z) -> string(x, y, z), 1:3, \"ab\", (:c, 2.5)), map((x, y) -> x + y, (1, 2), (3, 4)), map((x, y, z) -> x + y + z, (1,), (2,), (3,)))",
    # `NTuple{4,UInt8}(values)` takes the first values of a collection and converts each one. A tuple must have the right count.
    "return string(NTuple{4,UInt8}([1, 2, 3, 4]), NTuple{2,UInt8}([1, 2, 3]), NTuple{2,UInt32}(\"ab\"), NTuple{2,UInt8}(1:5), NTuple{0,UInt8}(Int[]), NTuple{2,UInt8}((1, 2)), NTuple{2,String}(x for x in [\"a\", \"b\"]))",
    "NTuple{1,Int}([1])\nreturn string(NTuple{2,Any}([1, 2.5]), NTuple{2,Float64}((a = 1, b = 2)), NTuple{1,Vector{Any}}([[1]]), typeof(NTuple{2,UInt8}(countfrom(1))), NTuple{2,UInt8}([1, 2])[2] + 1, NTuple{0,Int}(()))",
    "return string(NTuple{2,UInt8}(open_value([1, 2])), typeof(NTuple{2,UInt8}(open_value((1, 2)))), take_parts(UInt8, Val(3), [1, 2, 3]), take_parts(Float64, Val(2), (1, 2)))",
    "return string(NTuple{4,UInt8}([1]))", "return string(NTuple{2,UInt8}(Int[]))", "return string(NTuple{2,UInt8}([1, 400]))", "return string(NTuple{2,UInt8}((1, 400)))",
    "return string(name_error(() -> NTuple{2,UInt8}((1, 2, 3))), name_error(() -> NTuple{2,UInt8}((1,))), name_error(() -> NTuple{2,UInt8}([1, \"a\"])), name_error(() -> NTuple{2,UInt8}(nothing)))",
    # `delete` gives the tuple without one of its names.
    "return string(delete((a = 1, b = 2.5, c = 'c'), :b), delete((a = 1, b = 2.5), :a), delete((a = 1, b = 2.5), :c), typeof(delete((a = 1,), :a)), delete((;), :a), delete(open_value((a = 1, b = \"b\")), open_value(:b)))",
    # Two tuples with the same names give a tuple with these names, and numbers give the result of one call.
    "return string(map((x, y) -> x + y, (a = 1, b = 2.5), (a = 3, b = 4)), map((x, y, z) -> string(x, y, z), (a = 1,), (a = \"b\",), (a = 'c',)), map((x, y) -> x, (;), (;)), map((x, y) -> x + y, (a = 1, b = 2), [3, 4]))",
    "return string(map((x, y) -> x + y, open_value((a = 1, b = 2)), open_value((a = 3, b = 4))), map((x, y) -> x + y, 1, 2.5), map((x, y, z) -> x + y * z, 1, 2, 0x03), map((x, y) -> x + y, open_value(1), 2), map((x, y) -> x + y, 1, [3, 4]))",
    "return string(map((x, y) -> x + y, (a = 1, b = 2), (b = 3, a = 4)))", "return string(map((x, y) -> x + y, (a = 1, b = 2), (a = 3,)))", "return string(map((x, y, z) -> x, (a = 1,), (a = 2,), (b = 3,)))",
    "return string(map(x -> x, Set([1])))", "return string(map(x -> x, Dict(1 => 2)))", "return string(map(x -> 1, \"ab\"))",
    # A list, a set and the list of `unique` have the type of the items of the collection, and not the one of the items that are there.
    "return string(typeof(collect(enumerate(enumerate(Any[1, 2])))), typeof(collect(take(Any[1, 2], 1))), typeof(collect(x for x in Any[1, 2] if x > 1)), typeof(unique(drop(Any[1, 1], 0))), typeof(Set(take(Any[1], 1))), typeof(collect(flatten([Any[1], Any[2]]))))",
    "return string(typeof(collect(x + 1 for x in Any[1, 2])), typeof(collect(enumerate(x for x in Any[1]))), typeof(collect(take(open_value(Any[1, 2]), 1))), typeof(collect(enumerate((1, 2.5)))), typeof(collect(enumerate(Dict(1 => 2)))))",
    "return string(typeof(collect(take(Union{}[], 1))), typeof(unique(drop(Union{}[], 0))), typeof(Set(flatten([Union{}[]]))), length(collect(take(Union{}[], 1))))",
    # The entries of a tuple give a dictionary with the nearest types above all of them.
    "mixed = (1 => 2, \"a\" => 4)\nreturn string(typeof(Dict(mixed)), typeof(Dict(open_value(mixed))), Dict(((1, 2),))[1], typeof(open_value(Dict)(((1, 2), (3, 2.5)))), typeof(Dict((1 => 2, 3 => 4))))",
    # Each value that gives two items is an entry, and each other one is an error.
    "items = open_value(Dict)((\"ab\", \"cd\"))\nreturn string(typeof(items), items['a'], Dict(([1, 2], 3:4))[3], typeof(Dict(((1, 2), \"cd\"))), open_value(Dict)(open_value((Set([5]), 1 => 2)[2:2])))",
    "return string(Dict((1, 2)))", "return string(open_value(Dict)((1, 2)))", "return string(open_value(Dict)((:a, nothing)))", "return string(Dict(((1, 2, 3), (4, 5, 6))))", "return string(open_value(Dict)(((1,), (4, 5))))",
    "return string(Dict((\"ab\", \"cde\")))",
    # The type of the items comes from the collection behind the loop, and it gives the sum of no items.
    "return string(eltype(take([1, 2], 1)), eltype(drop([2.5], 1)), eltype(flatten([[\"a\"]])), eltype(countfrom(1)), eltype(typeof(take(drop([true], 0), 1))), eltype(flatten(Any[1])), eltype(open_value(take([1], 1))))",
    "return string(eltype(x for x in [1] if x > 1), eltype(x for x in [1]), sum(take(Int[], 2)), sum(flatten([Float64[]])), sum(x for x in drop([UInt8(3)], 1) if x > 1), mapreduce(abs, +, take([1, -2, 3], 2)))",
    "return string(isempty((1, 2)), isempty(()), isempty(5), isempty('a'), isempty((a = 1,)), isempty(x for x in (1, 2.5)), isempty(x for x in (1, 2.5) if x > 3), isempty(x for x in 3), isempty(open_value(())))",
    # The type that a collection says for its items gives the type of a dictionary, of a set and of `unique`. A rule without brackets says no type, so its values give it.
    "return string(typeof(Dict(zip(Any[1], [\"a\"]))), typeof(Dict(zip(Any[], Any[]))), typeof(Dict(zip(Int[], Any[]))), typeof(Dict(zip([1, 2], Union{Int,Nothing}[1, nothing]))), Dict(zip(\"ab\", 1:2))['b'])",
    "items = Dict(zip(Any[1, 2], [\"a\", 5]))\nitems[\"x\"] = 1\nreturn string(length(items), typeof(items))",
    "return string(typeof(Dict(enumerate(Any[1, \"a\"]))), typeof(Dict(zip(1:2, (1, \"a\")))), typeof(Dict(zip(zip([1], [2]), [3]))), typeof(Dict(open_value(zip(Any[1], [2])))), length(Dict(zip([1, 1, 2], \"abc\"))))",
    "return string(typeof(Set(zip(Any[1], [2]))), typeof(Set(enumerate([1, 2]))), typeof(unique(zip(Any[1, 1], [2, 2]))), typeof(Set(open_value(zip(Any[1], [2])))), length(unique(zip(Any[1, 1], [2, 2]))))",
    "return string(typeof(Dict(x => 1 for x in Any[1, 2])), typeof(Dict(x => 2 for x in Any[1, 2.5])), typeof(Dict((x, 2) for x in Int[])), typeof(Dict(x for x in zip(Any[1], [2]))), typeof(Set(x for x in Any[1, 2] if x > 0)))",
    # A function that waits for a value can hold a rule or a closure of the method that calls it.
    "items = [1, 2]\ntest = in(x * 2 for x in items)\nreturn string(test(2), test(\"a\"), test(4.0), any(test, 3:4), [test(x) for x in 1:4], count(!in(x + 1 for x in items if x > 1), 1:3), filter(test, [4, 5]))",
    "add = x -> x + 1\ntest = isequal(add)\nreturn string(test(add), test(2), findfirst(test, Any[1, add]))",
    "add = x -> x + 1\nreturn string(any(==(add), Any[1, add]), count(!=(add), Any[1, add, 2]), findfirst(==(add), Any[1, add]))",
    # An own method of `in` can give another value than a `Bool`, also through the function that waits.
    "test = in(OpenHolder(2))\nreturn string(test(2), 3 in OpenHolder(2), test(3))"]

const COMPUTED_FUNCTIONS = """
    struct OpenHolder
        item::Int
    end
    function Base.in(item, holder::OpenHolder)
        return item == holder.item ? true : nothing
    end
    function name_error(make)
        try
            return string(make())
        catch exception
            return string(typeof(exception), " ")
        end
    end
    function take_parts(::Type{T}, ::Val{N}, values) where {T, N}
        return NTuple{N,T}(values)
    end
    function open_value(value)::Any
        return value
    end
    """

@testset "the functions for a collection whose items a loop computes" begin
    @test compare_bodies(COMPUTED_LIBRARY, COMPUTED_FUNCTIONS, COMPUTED_BODIES; julia_head = "using Base: delete\nusing Base.Iterators: take, drop, flatten, countfrom, partition\n") == []
end
