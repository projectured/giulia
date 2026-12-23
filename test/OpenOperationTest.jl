# The operations on values whose types only the run knows: each operation with each value, and with a part of the pairs of values. The comparison `operations` of
# `run-comparisons.jl` takes all pairs.

load_helpers("OperationComparison")

@testset "the operations on values of open types" begin
    actions = list_actions()
    # Each value stands at each place of each operation some times, because the length of the step has no divisor in common with the number of the values.
    chosen = [call for (index, call) in enumerate(actions) if count_action_values(OPEN_ACTIONS[call[1]]) == 1 || rem(index, 16) == 0]
    (; limited, different) = compare_actions(chosen)
    @test different == 0
    @test limited > 0
end
