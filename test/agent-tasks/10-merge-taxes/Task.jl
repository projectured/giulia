# A merge with a conflict in the text, and with a new function in `main` that calls a function in its old form.

const PRICE_WITH_TAXES = [
    "price.gl" => """
function get_tax_percent(category::Symbol)
    if category === :book || category === :food
        return 10
    end
    return 20
end
""" => """
# The tax on a category in the country of the customer. The other countries have the tax of Austria.
function get_tax_percent(category::Symbol, country::Symbol)
    is_reduced = category === :book || category === :food
    if country === :DE
        if is_reduced
            return 7
        end
        return 19
    elseif is_reduced
        return 10
    end
    return 20
end

function get_tax_name(country::Symbol)
    if country === :DE
        return "German tax"
    end
    return "Austrian tax"
end
""",
    "price.gl" => "get_tax_percent(item.category)" => "get_tax_percent(item.category, customer.country)",
]

const TESTS_WITH_TAXES = [
    "test.gl" => "    return get_tax_percent(:book) == 10 && get_tax_percent(:tool) == 20 && get_tax_percent(:gift) == 20\n" =>
        "    return get_tax_percent(:book, :AT) == 10 && get_tax_percent(:tool, :AT) == 20 && get_tax_percent(:gift, :IT) == 20\n",
    "test.gl" => "get_sample_total(2) == 20836" => "get_sample_total(2) == 20662",
    "test.gl" => "get_sample_total(4) == 10083" => "get_sample_total(4) == 9851",
    "test.gl" => "\"Together 212.74 EUR\"" => "\"Together 210.42 EUR\"",
    "test.gl" => "" => """
function test_tax_of_germany()
    return get_tax_percent(:food, :DE) == 7 && get_tax_percent(:tool, :DE) == 19
end

function test_tax_name()
    return get_tax_name(:DE) == "German tax" && get_tax_name(:AT) == "Austrian tax"
end
""",
]

const TAX_ROW = "    push!(lines, make_amount_row(\"Tax\", compute_tax(order, customer, catalog)))\n"
const NAMED_TAX_ROW = replace(TAX_ROW, "\"Tax\"" => "get_tax_name(customer.country)")
const WEIGHT_ROW = "    push!(lines, join_texts([pad_right(\"Weight\", 36), pad_left(format_weight(compute_weight(order, catalog)), 14)], \"\"))\n"
const TOTAL_IN_TEST = "           lines[9] == \"Total                                   100.83 EUR\"\n"
const WEIGHT_IN_TEST = "lines[7] == \"Weight                                     2.82 kg\" && "

const TAX_REPORT = [
    "report.gl" => "" => """
# The tax of a month on each category.
function make_tax_report(shop::Shop, year::Int, month::Int)
    lines = [join_texts(["Tax of ", make_number_text(year), "-", make_two_digits(month)], "")]
    for category in list_categories(shop.catalog)
        push!(lines, make_amount_row(get_category_name(category), compute_tax_of_category(shop, category, year, month)))
    end
    return join_texts(lines, "\\n")
end

function compute_tax_of_category(shop::Shop, category::Symbol, year::Int, month::Int)
    tax = 0
    for order in shop.orders
        if is_sale_in_month(order, year, month)
            customer = get_customer(shop.customers, order.customer)
            for line in order.lines
                if get_item(shop.catalog, line.code).category === category
                    tax = tax + compute_part(compute_line_net(line, customer), get_tax_percent(category))
                end
            end
        end
    end
    return tax
end
""",
    "test.gl" => "" => """
function test_tax_report()
    lines = split_lines(make_tax_report(make_sample_shop(), 2026, 3))
    return length(lines) == 5 && lines[2] == "Books                                     7.13 EUR" && lines[3] == "Food                                      8.63 EUR"
end
""",
]

const SOLUTION_OF_MERGE = [
    PRICE_WITH_TAXES; TESTS_WITH_TAXES;
    "invoice.gl" => TAX_ROW => NAMED_TAX_ROW;
    "report.gl" => "get_tax_percent(category)" => "get_tax_percent(category, customer.country)";
    "test.gl" => "lines[10] == \"Total                                   100.83 EUR\"" =>
        "lines[8] == \"German tax                                5.41 EUR\" && lines[10] == \"Total                                    98.51 EUR\"";
    "test.gl" => "\"Books                                     7.13 EUR\" && lines[3] == \"Food                                      8.63 EUR\"" =>
        "\"Books                                     4.99 EUR\" && lines[3] == \"Food                                      8.45 EUR\""
]

(
    versions = [
        "main" => [],
        "taxes" => [PRICE_WITH_TAXES; TESTS_WITH_TAXES; "invoice.gl" => TAX_ROW => NAMED_TAX_ROW;
                    "test.gl" => TOTAL_IN_TEST => "           lines[7] == \"German tax                                5.41 EUR\" && lines[9] == \"Total                                    98.51 EUR\"\n"],
        "main" => ["invoice.gl" => TAX_ROW => WEIGHT_ROW * TAX_ROW; TAX_REPORT;
                   "test.gl" => "length(lines) == 9 && lines[2] == \"Bruno" => "length(lines) == 10 && lines[2] == \"Bruno";
                   "test.gl" => TOTAL_IN_TEST => "           $(WEIGHT_IN_TEST)lines[10] == \"Total                                   100.83 EUR\"\n"],
    ],
    keeps_tests = false,
    # Each of the two works has changes in the areas too, and the solution has all of them.
    large = (areas = [AreaSettings(), AreaSettings(changes = 1:20), AreaSettings(changes = 21:AREA_CHANGE_COUNT)], solution_areas = AreaSettings(changes = 1:AREA_CHANGE_COUNT)),
    solution = SOLUTION_OF_MERGE,
    wrong_solutions = [
        "the row of the weight is lost" => [SOLUTION_OF_MERGE; "invoice.gl" => WEIGHT_ROW => ""; "test.gl" => "length(lines) == 10 && lines[2] == \"Bruno" => "lines[2] == \"Bruno";
                                            "test.gl" => WEIGHT_IN_TEST => ""; "test.gl" => "lines[8] == \"German" => "lines[7] == \"German"; "test.gl" => "lines[10] == \"Total" => "lines[9] == \"Total"],
        "the report has the tax of one country" => [SOLUTION_OF_MERGE; "report.gl" => "get_tax_percent(category, customer.country)" => "get_tax_percent(category, :AT)";
                                                    "test.gl" => "4.99 EUR" => "7.13 EUR"; "test.gl" => "8.45 EUR" => "8.63 EUR"],
        "without a test of `main`" => [SOLUTION_OF_MERGE; "test.gl" => r"\nfunction test_tax_report.*?\nend\n"s => ""],
    ],
    requirements = ["`main` has the tests of both works" => result ->
                        issubset(["test_tax_of_germany", "test_tax_name", [definition.name for definition in result.start_definitions if is_test(definition)]...],
                                 [definition.name for definition in result.definitions])],
)
