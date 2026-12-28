# Whether a dictionary and a set of the program, a type below `AbstractDict` or `AbstractSet`, equal other ones. Stock Julia runs the same calls.

load_helpers("OwnCollections")

"The three questions about two values, in both orders."
write_equality(first, second) = "a = $first; b = $second; return string(a == b, b == a, isequal(a, b), isequal(b, a), hash(a) == hash(b), hash(a, UInt64(7)) == hash(b, UInt64(7)))"
const EQUAL_PAIRS = [
    ("make_table(:a => 1, :b => 2)", "make_table(:b => 2, :a => 1)"), ("make_table(:a => 1)", "make_table(:a => 2)"), ("make_table(:a => 1)", "make_table(:b => 1)"),
    ("make_table(:a => 1)", "make_table(:a => 1, :b => 2)"), ("make_table(:a => 1, :b => 2)", "Dict(:b => 2, :a => 1)"), ("make_table(:a => 1)", "Dict(:a => 1.0)"),
    ("make_table(:a => 1)", "Dict(:a => 2)"), ("make_table(1 => 2)", "Dict(1.0 => 2.0)"), ("make_table(:a => 1)", "IdDict(:a => 1)"), ("Dict(:a => 1)", "IdDict(:a => 1)"),
    ("OwnTable(Dict{Int,Int}())", "OwnTable(Dict{String,Any}())"), ("OwnTable(Dict{Int,Int}())", "Dict{Any,Any}()"), ("make_table(:a => 0.0)", "make_table(:a => -0.0)"),
    ("make_table(:a => NaN)", "make_table(:a => NaN)"), ("make_table(:a => NaN)", "Dict(:a => NaN)"), ("make_table(NaN => 1)", "make_table(NaN => 1)"),
    ("make_table(:a => make_table(1 => 2))", "make_table(:a => make_table(1 => 2))"), ("make_table(:a => make_table(1 => 2))", "Dict(:a => Dict(1 => 2))"),
    ("make_table(:a => make_table(1 => 2))", "make_table(:a => make_table(1 => 3))"), ("make_table(:a => nothing)", "make_table(:b => nothing)"),
    ("make_open(make_table(:a => 1))", "make_open(Dict(:a => 1))"), ("make_open(make_table(:a => 1))", "make_open(:a)"), ("make_open(make_table(:a => 1))", "make_open(make_set(:a))"),
    ("make_table(:a => make_open([1]))", "make_table(:a => make_open([1.0]))"), ("(make_table(:a => 1), 1)", "(make_table(:a => 1), 1)"), ("[make_table(:a => 1)]", "[Dict(:a => 1)]"),
    ("make_table(:a => 1) => 2", "make_table(:a => 1) => 2"), ("TableHolder(make_table(:a => 1))", "TableHolder(make_table(:a => 1))"),
    ("make_set(1, 2)", "make_set(2, 1)"), ("make_set(1, 2)", "make_set(1, 3)"), ("make_set(1)", "make_set(1, 2)"), ("make_set(1, 2)", "Set([2, 1])"), ("make_set(1, 2)", "Set([2.0, 1.0])"),
    ("make_set(1, 2)", "Set([1])"), ("OwnSet(Set{Int}())", "Set{String}()"), ("make_set(NaN)", "make_set(NaN)"), ("make_set(make_set(1))", "Set([Set([1])])"),
    ("make_set(1)", "IdSet{Int}([1])"), ("make_set(1)", "[1]"), ("make_open(make_set(1, 2))", "make_open(Set([1, 2]))"), ("make_open(make_set(1))", "make_open(make_set(\"a\"))"),
    ("keys(Dict(1 => 2))", "make_set(1)")]
const EQUAL_BODIES = [
    [write_equality(first, second) for (first, second) in EQUAL_PAIRS]
    write_body.(["Dict(make_table(:a => 1) => 2)[make_table(:a => 1)]", "haskey(Dict(make_table(:a => 1) => 2), Dict(:a => 1))", "haskey(Dict{Any,Int}(make_table(:a => 1) => 2), make_table(:a => 2))",
                 "length(Set([make_table(:a => 1), make_table(:a => 1), make_table(:a => 2)]))", "make_table(:a => 1) in [make_table(:a => 1)]", "make_table(:a => 1) in Any[1, Dict(:a => 1)]",
                 "length(Set(Any[make_set(1), Set([1]), 1]))", "make_table(:a => 1) != make_table(:a => 1)", "make_set(1) != make_set(2)"])
    # The same table is equal to itself for `isequal`, also with a NaN, and not for `==`.
    "a = make_table(:a => NaN); return string(a == a, isequal(a, a))"]

@testset "a dictionary and a set of the program equal those with the same entries" begin
    @test compare_bodies(CALL_LIBRARY, OWN_TYPES, EQUAL_BODIES; julia_head = "import Base: get\nusing Base: IdSet\n") == []
end
