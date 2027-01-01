# `intersect`, which takes two collections of different kinds. Stock Julia runs the same calls.

load_helpers("LibraryCalls")

const COMMON_LIBRARY = CALL_LIBRARY * read_groups("iterator.gl", "joinedset.gl", "generator.gl", "fold.gl")

const COMMON_FUNCTIONS = """
    function open_value(value)::Any
        return value
    end
    # The keys of a set have another order in Julia.
    function describe_common(items::I, others::J)::String where {I, J}
        found = intersect(items, others)
        if found isa AbstractSet
            return string(typeof(found), " ", sort(collect(found)))
        end
        return string(typeof(found), " ", found)
    end
    """
const COMMON_ITEMS = ["[3, 1, 2, 3, 1]", "[5, 3, 3, 1]", "Int[]", "(1, 3, 1)", "(2, 2)", "(7,)", "Set([3, 5])", "Set(Int[])", "1:3", "2:9", "6:4"]
const COMMON_PAIRS = [
    [(items, others) for items in COMMON_ITEMS for others in COMMON_ITEMS];
    [("3:-1:1", others) for others in COMMON_ITEMS if !contains(others, ":")];
    [(items, "2:3:20") for items in COMMON_ITEMS if !contains(items, ":")];
    [("(:open, :close)", "(:close, :value)"), ("[\"a\", \"b\"]", "(\"b\",)"), ("('a', 'b')", "['b', 'c']"), ("Any[1, \"a\", nothing, 1]", "(1, 2)"), ("(1, 2)", "Any[1, \"a\", nothing, 1]"),
     ("[1, 2]", "Union{Nothing,Int}[2, nothing]"), ("[1.0, NaN, -0.0, NaN]", "[NaN, 0.0, 1.0]"), ("(0.0, 1.0)", "Set([-0.0, 1.0])"),
     ("open_value([1, 2, 3])", "open_value((3, 1))"), ("open_value(1:5)", "open_value(3:7)"), ("open_value(Set([1, 2]))", "[2]"), ("open_value((:a, :b))", "[:b]")]]

# Each pair of types has machine code of its own, and one program with all pairs needs 3,500 MB. So two programs share the pairs, and the memory of the first one is free before the second one starts.
@testset "the common items of two collections" begin
    for pairs in (COMMON_PAIRS[1:2:end], COMMON_PAIRS[2:2:end])
        GC.gc()
        @test compare_bodies(COMMON_LIBRARY, COMMON_FUNCTIONS, ["return describe_common($items, $others)" for (items, others) in pairs]) == []
    end
end
