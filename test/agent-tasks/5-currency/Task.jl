# A new argument in a function, and in all functions on the way to it.

const SOLUTION_OF_CURRENCY = [
    "money.gl" => "const CURRENCY = \"EUR\"\n\n" => "",
    "money.gl" => "function format_money(amount::Int)" => "function format_money(amount::Int, currency::String)",
    "money.gl" => "format_money(-amount)" => "format_money(-amount, currency)",
    "money.gl" => "\" \", CURRENCY]" => "\" \", currency]",
    "catalog.gl" => "function show_item(item::Item)" => "function show_item(item::Item, currency::String)",
    "catalog.gl" => "format_money(item.price)" => "format_money(item.price, currency)",
    "catalog.gl" => "function make_price_list(catalog::Catalog)" => "function make_price_list(catalog::Catalog, currency::String)",
    "catalog.gl" => "[\"  \", show_item(item)]" => "[\"  \", show_item(item, currency)]",
    "invoice.gl" => "function make_amount_row(name::String, amount::Int)" => "function make_amount_row(name::String, amount::Int, currency::String)",
    "invoice.gl" => "format_money(amount)" => "format_money(amount, currency)",
    "invoice.gl" => "function make_invoice_line(line::OrderLine, catalog::Catalog)" => "function make_invoice_line(line::OrderLine, catalog::Catalog, currency::String)",
    "invoice.gl" => "make_amount_row(name, compute_line_total(line))" => "make_amount_row(name, compute_line_total(line), currency)",
    "invoice.gl" => "function make_invoice(order::Order, customer::Customer, catalog::Catalog)" => "function make_invoice(order::Order, customer::Customer, catalog::Catalog, currency::String)",
    "invoice.gl" => "make_invoice_line(line, catalog))" => "make_invoice_line(line, catalog, currency))",
    "invoice.gl" => "customer::Customer, catalog::Catalog, today::Date)" => "customer::Customer, catalog::Catalog, today::Date, currency::String)",
    "invoice.gl" => r"push!\(lines, make_amount_row\((.*)\)\)\n" => s"push!(lines, make_amount_row(\1, currency))\n",
    "shop.gl" => "    orders::Vector{Order}\n" => "    orders::Vector{Order}\n    currency::String\n",
    "shop.gl" => "order.customer), shop.catalog)\n" => "order.customer), shop.catalog, shop.currency)\n",
    "shop.gl" => "shop.catalog, today)" => "shop.catalog, today, shop.currency)",
    "report.gl" => r"push!\(lines, make_amount_row\((.*)\)\)\n" => s"push!(lines, make_amount_row(\1, shop.currency))\n",
    "report.gl" => "function make_customer_row(customer::Customer, sales::Int)" => "function make_customer_row(customer::Customer, sales::Int, currency::String)",
    "report.gl" => "format_money(sales)" => "format_money(sales, currency)",
    "report.gl" => "compute_sales_of_customer(shop, row.code)))" => "compute_sales_of_customer(shop, row.code), shop.currency))",
    "report.gl" => "make_customer_row(customer, amount)" => "make_customer_row(customer, amount, shop.currency)",
    "report.gl" => "format_money(total)" => "format_money(total, shop.currency)",
    "sample.gl" => r"Order\[\]\)\n" => "Order[], \"EUR\")\n",
    "test.gl" => "format_money(1205) == \"12.05 EUR\" && format_money(-50) == \"-0.50 EUR\"" =>
        "format_money(1205, \"EUR\") == \"12.05 EUR\" && format_money(-50, \"USD\") == \"-0.50 USD\"",
    "test.gl" => "\"F-1\")) == \"F-1   Green" => "\"F-1\"), \"EUR\") == \"F-1   Green",
    "test.gl" => "make_price_list(make_sample_catalog())" => "make_price_list(make_sample_catalog(), \"EUR\")",
]

"The texts with amounts that a shop makes. `arguments` is the currency for the functions that get no shop."
function make_texts_with_amounts(program, shop, arguments...)
    order, day = program.get_order(shop, 3), program.Date(2026, 4, 20)
    customer = program.get_customer(shop.customers, order.customer)
    return [program.print_invoice(shop, 4), program.print_reminder(shop, 3, day), program.make_month_report(shop, 2026, 3), program.make_customer_report(shop),
            program.make_late_report(shop, day), program.make_price_list(shop.catalog, arguments...), program.show_item(shop.catalog.items[1], arguments...),
            program.make_invoice(order, customer, shop.catalog, arguments...), program.make_reminder(order, customer, shop.catalog, day, arguments...)]
end

const WRONG_SOLUTIONS_OF_CURRENCY = [
    "one report keeps the old currency" => [SOLUTION_OF_CURRENCY; "report.gl" => "format_money(total, shop.currency)" => "format_money(total, \"EUR\")"],
    "a constant stays" => [SOLUTION_OF_CURRENCY; "money.gl" => "" => "const CURRENCY = \"EUR\"\n"],
    "the large shop has another currency" => [SOLUTION_OF_CURRENCY; "sample.gl" => "Stock(StockRow[]), Order[], \"EUR\")" => "Stock(StockRow[]), Order[], \"\")"],
]

const REQUIREMENTS_OF_CURRENCY = [
    "a shop with another currency shows it in each text" => result -> begin
        (; start, program) = result
        shop = program.make_sample_shop()
        other_shop = program.Shop(shop.catalog, shop.customers, shop.stock, shop.orders, "USD")
        make_texts_with_amounts(program, other_shop, "USD") == replace.(make_texts_with_amounts(start, start.make_sample_shop()), "EUR" => "USD")
    end,
    "with `EUR`, each text is the same as before" => result ->
        make_texts_with_amounts(result.program, result.program.make_sample_shop(), "EUR") == make_texts_with_amounts(result.start, result.start.make_sample_shop()),
    "the large shop has the currency `EUR`" => result -> result.program.make_large_shop(1).currency == "EUR",
    "there is no constant `CURRENCY`" => result -> !any(definition -> definition.name == "CURRENCY", result.definitions),
    "each test of the start is there" => has_test_names_of_start,
]

"Whether the functions of the areas show amounts in the currency that they get. The tests of the areas ask for `USD` here, and not for `EUR` as in the solution."
function show_other_currency(result)
    tests = [definition for definition in make_area_definitions(AreaSettings(currency = "USD")) if is_area_test(definition) && occursin("USD", definition.text)]
    definitions = read_shop_definitions(join((test.text for test in tests), "\n"))
    failing = find_failing_tests(load_shop(replace_definitions(result.definitions, definitions)), definitions)
    return isempty(failing) || error(join(failing, ", "))
end

(
    versions = ["main" => []],
    keeps_tests = false,
    solution = SOLUTION_OF_CURRENCY,
    wrong_solutions = WRONG_SOLUTIONS_OF_CURRENCY,
    requirements = REQUIREMENTS_OF_CURRENCY,
    large = (
        solution_areas = AreaSettings(currency = "EUR"),
        wrong_solutions = [WRONG_SOLUTIONS_OF_CURRENCY;
                           "an area keeps the old currency" => [SOLUTION_OF_CURRENCY; "loan_reports.gl" => "format_money(loan.amount, currency)" => "format_money(loan.amount, \"EUR\")"]],
        requirements = [REQUIREMENTS_OF_CURRENCY; "the areas show each amount in the currency that they get" => show_other_currency],
    ),
)
