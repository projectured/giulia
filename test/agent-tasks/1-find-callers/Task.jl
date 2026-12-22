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

(
    versions = ["main" => []],
    solution = CALLERS_OF_PART,
    wrong_solutions = [
        "only the direct callers" => "compute_line_net\ncompute_tax\ncompute_sales_of_category\n",
        "one name is missing" => replace(CALLERS_OF_PART, "find_best_customer\n" => ""),
        "one name too many" => CALLERS_OF_PART * "compute_subtotal\n",
    ],
    requirements = ["the answer has the functions that reach `compute_part`" =>
                        result -> read_answer_names(result.answer) == find_shop_callers(result.start_definitions, "compute_part")],
)
