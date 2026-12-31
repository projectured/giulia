# What the lists, the texts and the loops of the library say about their items before a loop. `OtherCollectionSizeTest` and `SystemCollectionSizeTest` have the other collections, because a program with all of them needs more
# memory than a test file has.

load_helpers("CollectionSizes")

@testset "each type with a method of `Base.iterate` has an entry" begin
    @test list_iterated_types(read_groups(LIBRARY_GROUPS...)) == keys(COLLECTIONS)
    @test sort!(reduce(vcat, types for (_, _, types, _) in PROGRAMS)) == sort!(collect(keys(COLLECTIONS)))
end

@testset "a list, a text and a loop say about their items what they say in stock Julia" begin
    @test compare_collections(PROGRAMS[1]) == []
end
