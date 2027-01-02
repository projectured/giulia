# The circles of calls in a store with several branches. The record of an answer names the circle of the program that it comes from, and another branch of the store reads this record too.

load_helpers("CircleComparison")

const BRANCH_START = """
    struct Box
        value::Any
    end
    function unwrap(x::Int)
        return x
    end
    function unwrap(x::String)
        return 1.5
    end
    function unwrap(x::Box)
        return 2
    end
    function use_it(x::Box)
        return (unwrap(x), 1)
    end
    function test_use()
        return use_it(Box(Box(3)))[1] == 2
    end
    """

# After the edit, `unwrap(Box)` is in a circle with the choice between all methods. The first branch stores this circle. The second branch compares the record of an answer before it finds its own circle.
@testset "two branches of a store get the same edit, which makes a circle" begin
    edits = ["function unwrap(x::Box)\n    return unwrap(x.value)\nend\nfunction test_use()\n    return use_it(Box(Box(3)))[1] == 3\nend\n",
             "function unwrap(x::String)\n    return give(x)\nend\n"]
    first_answers, second_answers = find_branch_answers(BRANCH_START, 2, edits)
    @test contains(first_answers[1], "\"passed\": 1, \"problems\": []")
    @test contains(second_answers[1], "there is no function or struct give")
    @test allequal(first_answers)
    @test allequal(second_answers)
end

@testset "random circles in two branches of a store" begin
    @test compare_circle_branches(MersenneTwister(790), 12).different == 0
    @test compare_circle_branches(MersenneTwister(791), 12; skips_walks = true).different == 0
end

# The rounds of these circles find most questions one after the other, or a function in the middle has an error, which hides what the functions behind it read. The work is for a chain that is four times as long about four times
# as large. A pass over all rounds for each new question would make it sixteen times as large.
@testset "the work for a circle grows with its size" begin
    for skips_walks in (false, true), has_error in (false, true)
        short, long = (count_circle_work(step_count; skips_walks, has_error) for step_count in (100, 400))
        @test long.asks <= 5 * short.asks
        @test long.lists <= 2
        @test long.circles <= 2
        @test long.type == short.type
    end
end
