# The comparison of the numbers of two ways of work: the ratio of a number over all tasks with its interval, and the chance that both ways are as safe.

using Random: MersenneTwister
using Statistics: mean, quantile

"""
The ratio of a number between two ways of work, over all tasks, with its interval of 95 %. `first` and `second` have the numbers of the runs of each task, in
the same order of the tasks. Each task has the same weight, and the mean is a geometric one, so 2 times and half give 1. The interval comes from new samples
of the runs of each task and way.
"""
function compare_numbers(first, second; sample_count = 10_000)
    random = MersenneTwister(1)
    compute_ratio(choose) = exp(mean(mean(log, choose(runs)) - mean(log, choose(others)) for (runs, others) in zip(first, second)))
    samples = [compute_ratio(runs -> rand(random, runs, length(runs))) for _ in 1:sample_count]
    return (; ratio = compute_ratio(identity), low = quantile(samples, 0.025), high = quantile(samples, 0.975))
end

"What an interval of the ratio of the tools to the files says."
describe_interval((; low, high)) = high < 1 ? "the tools need less" : low > 1 ? "the files need less" : "no difference is shown"

"""
Fisher's exact test: the chance of a difference between two ways that is as large as this one or larger, when both ways solve a task as often. Each way has a
number of solved runs and of all runs.
"""
function compute_fisher_chance((first_solved, first_count), (second_solved, second_count))
    solved, total = first_solved + second_solved, first_count + second_count
    compute_chance(count) = Float64(binomial(big(first_count), count) * binomial(big(second_count), solved - count) // binomial(big(total), solved))
    chance = compute_chance(first_solved)
    # Two chances that are equal can differ in the last digit.
    return sum(filter(<=(chance * (1 + 1e-9)), compute_chance.(max(0, solved - second_count):min(first_count, solved))))
end
