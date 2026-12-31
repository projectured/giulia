# The values that describe an order, such as `By(length, Reverse)`, and the keyword `order` of the functions that sort and search. Stock Julia runs the same calls with `Base.Order`.

load_helpers("OrderProgram")

const NUMBER_ORDERS = ["Forward", "Reverse", "By(abs)", "By(abs, Reverse)", "Lt(>)", "Lt((a, b) -> a % 3 < b % 3)", "ReverseOrdering(By(abs))", "By(number -> number % 3, By(number -> -number))", "By(abs, Lt(>))", "reverse(Lt(<))",
                       "EvenFirst(2)", "ReverseOrdering(EvenFirst(9))", "By(number -> number + 1, EvenFirst(0))", "ord(isless, abs, true)", "ord(<, identity, nothing, Reverse)", "ord(>, abs, false)", "ord(isless, identity, true, EvenFirst(1))",
                       "ReverseOrdering()", "By(number -> [1, 2.5][mod1(number, 2)])"]

@testset "an order of numbers gives the results of stock Julia" begin
    rng = Xoshiro(329)
    draw_number() = rand(rng, -9:9)
    bodies = ["return describe_both($order, $(write_random_list(draw_number, count)), $(write_random_list(draw_number, 3)))" for order in NUMBER_ORDERS for count in (6, 30)]
    @test compare_orders(bodies) == []
end
