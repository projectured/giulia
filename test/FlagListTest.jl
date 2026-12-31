# The lists of `true` and `false` that `falses` and `trues` make, `first(items, count)` and `last(items, count)`, `invperm`, `symdiff`, and the value without a place. Stock Julia runs the same calls with its own
# functions. `ListPartTest` has the other functions that take a part of a list.

load_helpers("LibraryCalls")

const FLAG_LIBRARY = CALL_LIBRARY * read_groups("flags.gl")
const FLAG_CALLS = ["falses(3)", "trues(2)", "falses(0)", "length(falses(3))", "falses(2) == [false, false]", "sum(trues(3))", "count(trues(3))", "any(falses(3))", "all(trues(3))", "falses(2)[3]", "copy(trues(1))",
                    "typeof(copy(trues(1)))", "typeof(falses(1))", "findall(trues(2))", "hash(falses(2)) == hash([false, false])", "eltype(falses(1))", "findfirst([false, true])", "findfirst(Bool[])"]
const END_CALLS = ["$name($list, $count)" for name in ("first", "last") for list in ("[1, 2, 3]", "1:5", "2:2:10", "Int[]") for count in (0, 2, 9, -1)]
const FLAG_BODIES = ["flags = falses(3)\nflags[2] = true\npush!(flags, true)\nflags[1] = 1\nreturn string(flags, findfirst(flags), count(flags), !flags[1])", "flags = falses(3)\nflags[4] = true\nreturn string(flags)",
                     "flags = trues(3)\nfill!(flags, false)\nother = copy(flags)\nother[1] = true\nreturn string(flags, other, flags == other, flags === flags)",
                     "items = [true, false]\nflags = BitVector(items)\nitems[1] = false\nreturn string(flags, BitVector([0, 1]))", "return string(BitVector([1, 2]))"]

@testset "the flags, and the first and the last items" begin
    calls = [FLAG_CALLS; END_CALLS; ["invperm($places)" for places in ("[2, 3, 1]", "Int[]", "[1, 1]", "[0, 1]", "3:-1:1")]]
    @test compare_bodies(FLAG_LIBRARY, "", [write_body.(calls); FLAG_BODIES]) == []
end

@testset "the keys that stand in only one of two sets" begin
    calls = ["sort(collect(symdiff(Set($first), $second)))" for first in ("[1, 2, 3]", "Int[]") for second in ("Set([3, 4])", "[3, 4, 4, 1]", "Set(Int[])", "2:5")]
    @test compare_bodies(FLAG_LIBRARY, "", write_body.(calls)) == []
end

@testset "a number and a list with one item have a value without a place" begin
    calls = ["5[]", "2.5[]", "[7][]", "[7, 8][]", ("open_value($value)[]" for value in ("5", "2.5", "true", "UInt8(3)", "[7]", "[7, 8]", "Ref(1)"))...]
    @test compare_bodies(FLAG_LIBRARY, "function open_value(value)::Any\n    return value\nend\n", write_body.(calls)) == []
end
