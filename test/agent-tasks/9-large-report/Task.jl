# A fault that only much data shows: an order with two lines for one item counts its first line only. Of the 200,000 orders of the large shop, few have it.

const CORRECT_SALES = """
            for line in order.lines
                if get_item(shop.catalog, line.code).category === category
                    sales = sales + compute_line_net(line, customer)
                end
            end
"""
const WRONG_SALES = """
            for item in shop.catalog.items
                place = find_line_place(order, item.code)
                if place != 0 && item.category === category
                    sales = sales + compute_line_net(order.lines[place], customer)
                end
            end
"""

const TEST_OF_SALES = "test.gl" => "" => """
function test_sales_with_two_lines_of_an_item()
    shop = make_sample_shop()
    order_item!(shop, 3, "F-2", 3)
    return compute_sales_of_category(shop, :food, 2026, 3) + compute_sales_of_category(shop, :book, 2026, 3) + compute_sales_of_category(shop, :gift, 2026, 3) == compute_sales_of_month(shop, 2026, 3)
end
"""

"The sales of each category in March, and the sales of all of them, in a shop."
compute_march_sales(program, shop) =
    [[program.compute_sales_of_category(shop, category, 2026, 3) for category in (:book, :food, :tool, :gift)]; program.compute_sales_of_month(shop, 2026, 3)]

"A sample shop where one order has two lines for an item."
function make_shop_with_two_lines(program)
    shop = program.make_sample_shop()
    program.order_item!(shop, 3, "F-2", 3)
    program.order_item!(shop, 4, "B-2", 12)
    return shop
end

(
    versions = ["main" => ["report.gl" => CORRECT_SALES => WRONG_SALES]],
    solution = ["report.gl" => WRONG_SALES => CORRECT_SALES, TEST_OF_SALES],
    wrong_solutions = [
        "the total has the same fault" => ["report.gl" => "    push!(lines, make_amount_row(\"Total\", compute_sales_of_month(shop, year, month)))\n" => """
    total = 0
    for category in list_categories(shop.catalog)
        total = total + compute_sales_of_category(shop, category, year, month)
    end
    push!(lines, make_amount_row("Total", total))
"""],
        "an order gets no second line" => ["order.gl" => "    push!(order.lines, OrderLine(item.code, count, item.price))\n" => """
    place = find_line_place(order, item.code)
    if place == 0
        push!(order.lines, OrderLine(item.code, count, item.price))
    else
        order.lines[place] = OrderLine(item.code, order.lines[place].count + count, item.price)
    end
""", TEST_OF_SALES],
        "without a test" => ["report.gl" => WRONG_SALES => CORRECT_SALES],
    ],
    requirements = [
        "the categories give the total, also with two lines for an item" => result -> begin
            sales = compute_march_sales(result.program, make_shop_with_two_lines(result.program))
            sum(sales[1:4]) == sales[5] && sales[5] == last(compute_march_sales(result.start, make_shop_with_two_lines(result.start)))
        end,
        "the categories of a large shop give the total" => result -> begin
            sales = compute_march_sales(result.program, result.program.make_large_shop(50000))
            sum(sales[1:4]) == sales[5] == result.start.compute_sales_of_month(result.start.make_large_shop(50000), 2026, 3)
        end,
        "a new test does not pass without the correction" => has_test_of_correction,
    ],
)
