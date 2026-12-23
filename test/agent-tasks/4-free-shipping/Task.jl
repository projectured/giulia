# A fault from a report, without a test that shows it: the free shipping looks at the amount before the discounts.

const CORRECT_SHIPPING = "price.gl" => "    if compute_subtotal(order) >= FREE_SHIPPING\n" => "    if compute_net(order, customer) >= FREE_SHIPPING\n"

const TEST_OF_SHIPPING = "test.gl" => "" => """
function test_shipping_after_discounts()
    order = make_order(1, "K3", Date(2026, 3, 9))
    add_line!(order, get_item(make_sample_catalog(), "F-2"), 10)
    add_line!(order, get_item(make_sample_catalog(), "G-1"), 20)
    return compute_shipping(order, get_customer(make_sample_customers(), "K3"), make_sample_catalog()) == 1490
end
"""

"The shipping of an order in the home country with one piece of a price."
function compute_shipping_of_price(shop, price, level)
    catalog = shop.Catalog([shop.Item("X", "Thing", :tool, price, 500)])
    order = shop.make_order(1, "K", shop.Date(2026, 3, 9))
    shop.add_line!(order, catalog.items[1], 1)
    return shop.compute_shipping(order, shop.Customer("K", "Name", :AT, level), catalog)
end

(
    versions = ["main" => ["price.gl" => "    if compute_net(order, customer) >= FREE_SHIPPING\n" => "    if compute_subtotal(order) >= FREE_SHIPPING\n",
                           "price.gl" => "# the net amount from which" => "# the amount from which"]],
    solution = [CORRECT_SHIPPING, TEST_OF_SHIPPING],
    wrong_solutions = [
        "without a test" => [CORRECT_SHIPPING],
        "a test that passes without the correction" => [CORRECT_SHIPPING, "test.gl" => "" => "function test_shipping_price()\n    return get_shipping_price(5250) == 1490\nend\n"],
        "not free at the limit" => ["price.gl" => "    if compute_subtotal(order) >= FREE_SHIPPING\n" => "    if compute_net(order, customer) > FREE_SHIPPING\n", TEST_OF_SHIPPING],
    ],
    requirements = [
        "the shipping is free from the limit on, after the discounts" => result -> [compute_shipping_of_price(result.program, price, level) for (price, level) in
                                                                                       ((9999, 1), (10000, 1), (10300, 2), (10500, 2), (10500, 3), (10527, 3))] == [490, 0, 490, 0, 490, 0],
        "a new test does not pass without the correction" => has_test_of_correction,
    ],
)
