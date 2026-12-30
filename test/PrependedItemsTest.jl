# `prepend!` with the items of each collection that a loop takes: a set, a dictionary, a text, a range, a loop of the library and an own type of the program. Stock Julia runs the same calls
# with its own function.

load_helpers("AddedItems")

@testset "the items of each collection come before the first item of an array" begin
    @test compare_bodies(ADDED_ITEMS_LIBRARY, ADDED_ITEMS_FUNCTIONS, make_adding_bodies("prepend!")) == []
end
