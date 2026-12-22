# A question: all direct and indirect callers of a function. The check finds them from the calls in the program.

"The names of the functions that an expression calls."
function find_called_names(expression, names = Set{String}())
    expression isa Expr || return names
    expression.head == :call && push!(names, string(expression.args[1]))
    foreach(part -> find_called_names(part, names), expression.args)
    return names
end

"The functions that reach a function by calls, without the tests and the function that only tests use."
function find_shop_callers(definitions, name)
    found = Set([name])
    while true
        callers = Set(definition.name for definition in definitions
                      if definition.is_function && !isdisjoint(find_called_names(definition.expression.args[2]), found))
        callers ⊆ found && break
        union!(found, callers)
    end
    return filter(caller -> caller != name && caller != "get_sample_total" && !startswith(caller, "test_"), found)
end

const CALLERS_OF_PART = """
compute_line_net
compute_net
compute_discount
compute_tax
compute_shipping
compute_total
make_invoice
make_reminder
print_invoice
print_reminder
compute_sales_of_month
compute_sales_of_category
compute_sales_of_customer
find_best_customer
make_month_report
make_customer_report
make_late_report
"""

"The callers in the areas of the large program: seven functions for each field from which the company puts a part aside."
const CALLERS_IN_AREAS = join(("compute_$(thing)_share\ncompute_$(thing)_rest\ncompute_$(thing)_shares\ncompute_mean_$(thing)_share\nfind_largest_$(thing)_share\nlist_$(list)_share\nmake_$(thing)_share_report\n"
                               for (thing, list) in ("purchase_price" => "purchases_with_price", "salary_amount" => "salaries_with_amount", "campaign_reach" => "campaigns_with_reach",
                                                     "loan_amount" => "loans_with_amount", "budget_amount" => "budgets_with_amount", "donation_parcels" => "donations_with_parcels",
                                                     "ship_load" => "ships_with_load", "project_hours" => "projects_with_hours")))

make_wrong_callers(callers) = [
    "only the direct callers" => "compute_line_net\ncompute_tax\ncompute_sales_of_category\n",
    "one name is missing" => replace(callers, "find_best_customer\n" => ""),
    "one name too many" => callers * "compute_subtotal\n",
]

(
    versions = ["main" => []],
    solution = CALLERS_OF_PART,
    wrong_solutions = make_wrong_callers(CALLERS_OF_PART),
    large = (solution = CALLERS_OF_PART * CALLERS_IN_AREAS,
             wrong_solutions = [make_wrong_callers(CALLERS_OF_PART * CALLERS_IN_AREAS); "only the callers in the shop" => CALLERS_OF_PART]),
    requirements = ["the answer has the functions that reach `compute_part`" =>
                        result -> read_answer_names(result.answer) == find_shop_callers(result.start_definitions, "compute_part")],
)
