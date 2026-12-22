# The same small change at twenty places in nine files.

"A call for each error of the program, with the name of the function that has the error."
const CALLS_WITH_ERROR = [
    "get_item" => shop -> shop.get_item(shop.make_sample_catalog(), "X"),
    "read_item" => shop -> shop.read_item("B-1;Old maps"),
    "read_catalog" => shop -> shop.read_catalog("A;One;book;1.00;5\nA;Two;book;1.00;5"),
    "get_customer" => shop -> shop.get_customer(shop.make_sample_customers(), "K9"),
    "read_customer" => shop -> shop.read_customer("K1;Anna Berg"),
    "read_customer" => shop -> shop.read_customer("K1;Anna Berg;AT;4"),
    "parse_date" => shop -> shop.parse_date("2026-03"),
    "parse_date" => shop -> shop.parse_date("2026-02-30"),
    "make_reminder" => shop -> shop.print_reminder(shop.make_sample_shop(), 3, shop.Date(2026, 3, 10)),
    "parse_money" => shop -> shop.parse_money("12"),
    "check_state" => shop -> shop.pay_order!(shop.make_sample_shop(), 1),
    "add_line!" => shop -> shop.order_item!(shop.make_sample_shop(), 3, "T-1", 0),
    "change_count!" => shop -> shop.change_count!(shop.get_order(shop.make_sample_shop(), 3), "T-1", 2),
    "get_order" => shop -> shop.get_order(shop.make_sample_shop(), 9),
    "cancel_order!" => shop -> shop.cancel_order!(shop.make_sample_shop(), 1),
    "get_stock_row" => shop -> shop.count_free(shop.make_sample_shop().stock, "X"),
    "reserve_stock!" => shop -> shop.reserve_stock!(shop.make_sample_shop().stock, "F-2", 91),
    "release_stock!" => shop -> shop.take_stock!(shop.make_sample_shop().stock, "F-2", 11),
    "parse_number" => shop -> shop.parse_number(""),
    "parse_number" => shop -> shop.parse_number("1x"),
]

const SOLUTION_OF_ERRORS = [
    "catalog.gl" => "[\"there is no item" => "[\"get_item: there is no item",
    "catalog.gl" => "[\"the line" => "[\"read_item: the line",
    "catalog.gl" => "[\"the catalog has" => "[\"read_catalog: the catalog has",
    "customer.gl" => "[\"there is no customer" => "[\"get_customer: there is no customer",
    "customer.gl" => "[\"the line" => "[\"read_customer: the line",
    "customer.gl" => "[\"the customer " => "[\"read_customer: the customer ",
    "date.gl" => "[\"`\"" => "[\"parse_date: `\"",
    "date.gl" => "[\"the calendar" => "[\"parse_date: the calendar",
    "invoice.gl" => "[\"the order " => "[\"make_reminder: the order ",
    "money.gl" => "[\"`\"" => "[\"parse_money: `\"",
    "order.gl" => "[\"the order \", make_number_text(order.number), \" \"" => "[\"check_state: the order \", make_number_text(order.number), \" \"",
    "order.gl" => "[\"the count of" => "[\"add_line!: the count of",
    "order.gl" => "[\"the order \", make_number_text(order.number), \" has" => "[\"change_count!: the order \", make_number_text(order.number), \" has",
    "shop.gl" => "[\"there is no order" => "[\"get_order: there is no order",
    "shop.gl" => "[\"the order " => "[\"cancel_order!: the order ",
    "stock.gl" => "[\"the stock has" => "[\"get_stock_row: the stock has",
    "stock.gl" => "[\"only \", make_number_text(count_free" => "[\"reserve_stock!: only \", make_number_text(count_free",
    "stock.gl" => "[\"only \", make_number_text(row.reserved" => "[\"release_stock!: only \", make_number_text(row.reserved",
    "text.gl" => "\"an empty text is" => "\"parse_number: an empty text is",
    "text.gl" => "error(join_texts([\"`\"" => "error(join_texts([\"parse_number: `\"",
]

count_errors(expression) = expression isa Expr ? (expression.head == :call && expression.args[1] == :error) + sum(count_errors, expression.args; init = 0) : 0

"The calls that end with an error in the areas of the large program, as those of the shop."
list_area_calls() = [definition.name => shop -> Core.eval(shop, Meta.parse(definition.failing_call)) for definition in make_area_definitions() if !isempty(definition.failing_call)]

function names_each_error(result, calls)
    sum(definition -> count_errors(definition.expression), result.start_definitions) == length(calls) || error("the check does not know each error")
    wrong = [name for (name, action) in calls if find_error_text(() -> action(result.program)) != "$name: $(find_error_text(() -> action(result.start)))"]
    return isempty(wrong) || error(join(wrong, ", "))
end

const WRONG_SOLUTIONS_OF_ERRORS = [
    "one place is missing" => SOLUTION_OF_ERRORS[1:end-1],
    "the name of the caller" => [SOLUTION_OF_ERRORS; "stock.gl" => "release_stock!: only" => "take_stock!: only"],
]

(
    versions = ["main" => []],
    solution = SOLUTION_OF_ERRORS,
    wrong_solutions = WRONG_SOLUTIONS_OF_ERRORS,
    requirements = ["each error starts with the name of its function" => result -> names_each_error(result, CALLS_WITH_ERROR)],
    large = (
        solution_areas = AreaSettings(has_error_names = true),
        wrong_solutions = [WRONG_SOLUTIONS_OF_ERRORS;
                           "one place of an area is missing" => [SOLUTION_OF_ERRORS; "hall.gl" => "\"remove_hall!: there" => "\"there"]],
        requirements = ["each error starts with the name of its function" => result -> names_each_error(result, [CALLS_WITH_ERROR; list_area_calls()])],
    ),
)
