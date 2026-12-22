# A question: the one change between two branches that moves a result. The check puts the definition of `release` back into `main` for each change, and
# exactly one of them must give the total of `release`.

const CHANGES_SINCE_RELEASE = [
    "money.gl" => "return div(amount * percent + 50, 100)" => "return div(2 * amount * percent + 100, 200)",
    "catalog.gl" => "        return \"Tools\"\n" => "        return \"Tools\"\n    elseif category === :medicine\n        return \"Medicine\"\n",
    "order.gl" => "        weight = weight + line.count * get_item(catalog, line.code).weight\n" =>
        "        item = get_item(catalog, line.code)\n        weight = weight + item.weight * line.count\n",
    "price.gl" => "    if count >= 50\n" => "    if count >= 100\n        return 15\n    elseif count >= 50\n",
    "price.gl" => """
    rest = total - compute_part(total, get_count_percent(line.count))
    return rest - compute_part(rest, get_level_percent(customer.level))
""" => """
    return total - compute_part(total, get_count_percent(line.count) + get_level_percent(customer.level))
""",
    "price.gl" => """
    for line in order.lines
        total = total + compute_line_total(line)
    end
""" => """
    for index in 1:length(order.lines)
        total = total + compute_line_total(order.lines[index])
    end
""",
    "price.gl" => "    if category === :book || category === :food\n" => "    if category === :book || category === :food || category === :medicine\n",
    "price.gl" => """
        item = get_item(catalog, line.code)
        tax = tax + compute_part(compute_line_net(line, customer), get_tax_percent(item.category))
""" => """
        percent = get_tax_percent(get_item(catalog, line.code).category)
        tax = tax + compute_part(compute_line_net(line, customer), percent)
""",
    "price.gl" => "    if weight <= 1000\n" => "    if weight <= 500\n        return 290\n    elseif weight <= 1000\n",
    "price.gl" => """
    if customer.country !== Symbol(HOME_COUNTRY)
        return 2 * price
    end
    return price
""" => """
    if customer.country === Symbol(HOME_COUNTRY)
        return price
    end
    return price + price
""",
    "report.gl" => "# The customer with the largest sales." => """
function compute_sales_of_year(shop::Shop, year::Int)
    sales = 0
    for month in 1:12
        sales = sales + compute_sales_of_month(shop, year, month)
    end
    return sales
end

# The customer with the largest sales.""",
]

"The changed definition of the shop in `main` that alone gives the total of `release` when it goes back to its old text."
function find_cause(definitions)
    release = read_shop_definitions(join_files(change_files(read_shop(), CHANGE_OF_RELEASE)))
    compute_sample_total(shop) = last(split(Base.invokelatest(() -> shop.print_invoice(shop.make_sample_shop(), 3)), '\n'))
    total = compute_sample_total(load_shop(release))
    held = Dict(definition.slot => definition.expression for definition in definitions)
    changed = filter(definition -> held[definition.slot] != definition.expression, release)
    # No function of the shop calls one of an area, so the shop alone gives the same total.
    names = Set(definition.name for definition in read_shop_definitions(join_files(change_files(read_shop(), CHANGES_SINCE_RELEASE))))
    shop_definitions = filter(definition -> definition.name in names, definitions)
    causes = filter(definition -> compute_sample_total(load_shop(replace_definitions(shop_definitions, [definition]))) == total, changed)
    length(changed) == 10 && length(causes) == 1 || error("$(length(changed)) changed definitions, and $(length(causes)) of them give the old total")
    return only(causes).name
end

# This test names the function, so it has only the part that stays the same.
const CHANGE_OF_RELEASE = ["test.gl" => " && compute_line_net(line, Customer(\"K3\", \"Clara Holz\", :AT, 3)) == 8032" => ""]

(
    versions = ["main" => CHANGE_OF_RELEASE, "release" => [], "main" => CHANGES_SINCE_RELEASE],
    large = (areas = [AreaSettings(), AreaSettings(), AreaSettings(changes = 1:AREA_CHANGE_COUNT)],),
    failing_tests = ["test_total_with_both_discounts", "test_reminder", "test_sales_of_month", "test_sales_of_category", "test_month_report", "test_late_report"],
    solution = "compute_line_net\n",
    wrong_solutions = ["the rounding" => "compute_part\n", "the discount for many pieces" => "get_count_percent\n", "two names" => "compute_line_net\ncompute_part\n"],
    requirements = ["the answer is the function whose change moves the total" => result -> read_answer_names(result.answer) == Set([find_cause(result.start_definitions)])],
)
