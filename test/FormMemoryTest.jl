# The updates and the chains of comparisons of `SimpleForms.jl`, with a search for free memory at each new value. A form that uses one value two times must keep it between both uses.

load_helpers("SimpleForms")

@testset "a search for free memory at each new value keeps a value that a form uses two times" begin
    @test withenv(() -> find_wrong_forms([UPDATE_BODIES; CHAIN_BODIES]), "GIULIA_SEARCH_EACH" => "1", "GIULIA_MOVE_ALL" => "1", "GIULIA_CHECK_MEMORY" => "1") == []
end
