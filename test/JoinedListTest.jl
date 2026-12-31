# `[first; second]`, which joins lists and other values into one list. Each list of random parts is compared with the one of stock Julia: its type, its items and their types.
# `JoinedValueTest.jl` has the lists with a written type, and `JoinedPlaceTest.jl` the places of a list in a program.

load_helpers("JoinedListUse")

@testset "a joined list of parts with known types is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(1)); is_open = false, make_text = join_parts_of_text) == []
end

@testset "a joined list of parts whose types only the run knows is that of stock Julia" begin
    @test find_joined_differences(draw_joined_groups(MersenneTwister(2)); is_open = true, make_text = join_parts_of_text) == []
end
