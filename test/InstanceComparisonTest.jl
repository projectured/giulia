# A small round of the random comparison `instances`. `run-comparisons.jl instances` does the same with much work.

load_helpers("InstanceComparison")

@testset "random requests with edits, crashes and kills leave the variables and the branch from before or from after each request" begin
    counts = compare_instances(MersenneTwister(14), 12)
    @test (counts.requests, counts.different) == (12, 0)
end
