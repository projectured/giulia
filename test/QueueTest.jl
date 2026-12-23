# Compares `popfirst!` between other changes of an array with stock Julia. The comparison `queues` does the same with more series.

load_helpers("QueueComparison")

@testset "an array that drops its first elements holds what it holds in Julia, for each size of an element" begin
    counts = compare_queues(MersenneTwister(1), 3)
    @test counts.series == 3 * length(QUEUE_ELEMENTS) && counts.different == 0
end
