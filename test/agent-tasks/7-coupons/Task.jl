# A new feature that reaches many parts of the program: two structs, the price, the invoice and the steps of an order.

const SOLUTION_OF_COUPONS = [
    "order.gl" => "`:sent` or `:cancelled`\n" => "`:sent` or `:cancelled`\n    coupon_percent::Int                      # 0 without a coupon\n",
    "order.gl" => "OrderLine[], :open)" => "OrderLine[], :open, 0)",
    "price.gl" => "    return compute_net(order, customer) + compute_tax(order, customer, catalog) + compute_shipping(order, customer, catalog)\nend\n" => """
    return compute_sum(order, customer, catalog) - compute_coupon_part(order, customer, catalog)
end

# The sum before the coupon.
function compute_sum(order::Order, customer::Customer, catalog::Catalog)
    return compute_net(order, customer) + compute_tax(order, customer, catalog) + compute_shipping(order, customer, catalog)
end

function compute_coupon_part(order::Order, customer::Customer, catalog::Catalog)
    return compute_part(compute_sum(order, customer, catalog), order.coupon_percent)
end
""",
    "invoice.gl" => "compute_shipping(order, customer, catalog)))\n" => """
compute_shipping(order, customer, catalog)))
    if order.coupon_percent > 0
        push!(lines, make_amount_row("Coupon", -compute_coupon_part(order, customer, catalog)))
    end
""",
    "shop.gl" => "mutable struct Shop\n" => "struct Coupon\n    code::String\n    percent::Int\n    last_day::Date                           # the last day of an order that can use it\nend\n\nmutable struct Shop\n",
    "shop.gl" => "    orders::Vector{Order}\n" => "    orders::Vector{Order}\n    coupons::Vector{Coupon}\n",
    "shop.gl" => "" => """
function get_coupon(shop::Shop, code::String)
    for coupon in shop.coupons
        if coupon.code == code
            return coupon
        end
    end
    error(join_texts(["there is no coupon ", code], ""))
end

function use_coupon!(shop::Shop, number::Int, code::String)
    order = get_order(shop, number)
    coupon = get_coupon(shop, code)
    check_state(order, :open)
    if is_before(coupon.last_day, order.day)
        error(join_texts(["the last day of the coupon ", code, " was ", show_date(coupon.last_day)], ""))
    end
    if order.coupon_percent != 0
        error(join_texts(["the order ", make_number_text(number), " has a coupon"], ""))
    end
    order.coupon_percent = coupon.percent
end
""",
    "sample.gl" => "make_sample_stock(catalog), Order[])" => "make_sample_stock(catalog), Order[], [Coupon(\"SPRING\", 10, Date(2026, 5, 31))])",
    "sample.gl" => "Stock(StockRow[]), Order[])" => "Stock(StockRow[]), Order[], Coupon[])",
    "test.gl" => "" => """
function test_total_with_coupon()
    shop = make_sample_shop()
    use_coupon!(shop, 3, "SPRING")
    order = get_order(shop, 3)
    return order.coupon_percent == 10 && compute_total(order, get_customer(shop.customers, order.customer), shop.catalog) == 10072
end

function test_invoice_with_coupon()
    shop = make_sample_shop()
    use_coupon!(shop, 3, "SPRING")
    lines = split_lines(print_invoice(shop, 3))
    return length(lines) == 10 && lines[9] == "Coupon                                  -11.19 EUR" && lines[10] == "Total                                   100.72 EUR"
end
""",
]

"Whether the use of a coupon ends with an error and leaves the order as it is. `prepare` changes the shop first."
function refuses_coupon(program, number, code, prepare = shop -> nothing)
    shop = program.make_sample_shop()
    prepare(shop)
    percent = program.get_order(shop, number).coupon_percent
    return has_error(() -> program.use_coupon!(shop, number, code)) && program.get_order(shop, number).coupon_percent == percent
end

"Whether a coupon until a day is good for an order of 2026-03-09."
function takes_coupon(program, last_day)
    shop = program.make_sample_shop()
    push!(shop.coupons, program.Coupon("OTHER", 25, last_day))
    has_error(() -> program.use_coupon!(shop, 3, "OTHER")) && return false
    return program.get_order(shop, 3).coupon_percent == 25
end

(
    versions = ["main" => []],
    solution = SOLUTION_OF_COUPONS,
    wrong_solutions = [
        "the last day is too late" => [SOLUTION_OF_COUPONS; "shop.gl" => "if is_before(coupon.last_day, order.day)" => "if !is_before(order.day, coupon.last_day)"],
        "a second coupon takes the place of the first one" => [SOLUTION_OF_COUPONS; "shop.gl" => "if order.coupon_percent != 0" => "if order.coupon_percent < 0"],
        "the shipping has no part" => [SOLUTION_OF_COUPONS; "price.gl" => "    return compute_part(compute_sum(order, customer, catalog), order.coupon_percent)" =>
                                           "    return compute_part(compute_net(order, customer) + compute_tax(order, customer, catalog), order.coupon_percent)"],
        "without tests" => [SOLUTION_OF_COUPONS; "test.gl" => r"\nfunction test_total_with_coupon.*"s => ""],
    ],
    requirements = [
        "`Coupon`, `Shop` and `Order` have the right fields" => result -> begin
            (; program, start) = result
            fieldnames(program.Coupon) == (:code, :percent, :last_day) && fieldnames(program.Shop) == (fieldnames(start.Shop)..., :coupons) &&
                fieldnames(program.Order) == (fieldnames(start.Order)..., :coupon_percent)
        end,
        "a coupon is good until its last day" => result -> takes_coupon(result.program, result.program.Date(2026, 3, 9)) && !takes_coupon(result.program, result.program.Date(2026, 3, 8)),
        "the shop refuses an unknown coupon" => result -> refuses_coupon(result.program, 3, "SUMMER"),
        "the shop refuses an order after the last day" => result -> refuses_coupon(result.program, 6, "SPRING"),
        "the shop refuses an order that is not open" => result -> refuses_coupon(result.program, 1, "SPRING") && refuses_coupon(result.program, 2, "SPRING"),
        "the shop refuses a second coupon" => result -> refuses_coupon(result.program, 3, "SPRING", shop -> result.program.use_coupon!(shop, 3, "SPRING")),
        "without a coupon, each invoice is the same" => result -> begin
            make_invoices(program) = [program.print_invoice(program.make_sample_shop(), number) for number in 1:6]
            make_invoices(result.program) == make_invoices(result.start)
        end,
        "the large shop has no coupons" => result -> isempty(result.program.make_large_shop(1).coupons),
        "there is a test that uses a coupon" => result -> any(definition -> is_test(definition) && occursin("use_coupon!", string(definition.expression)), result.definitions),
    ],
)
