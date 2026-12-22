# Two new names. Three other structs have a field with the same name, and they must keep it.

const SOLUTION_OF_NUMBER = [
    "customer.gl" => "struct Customer\n    code::String" => "struct Customer\n    number::String",
    "customer.gl" => r"customer\.code" => "customer.number",
    "customer.gl" => "function get_customer(" => "function find_customer(",
    "shop.gl" => "get_customer(shop.customers, customer).code" => "find_customer(shop.customers, customer).number",
    "shop.gl" => r"get_customer\(" => "find_customer(",
    "report.gl" => r"get_customer\(" => "find_customer(",
    "report.gl" => r"(customer|best)\.code" => s"\1.number",
    "report.gl" => "row.code" => "row.number",
    "sample.gl" => "customer.code" => "customer.number",
    "test.gl" => r"get_customer\(" => "find_customer(",
    "test.gl" => "customer.code" => "customer.number",
]

"Whether each other struct has the fields of the start, and each other definition its name."
function has_other_names_of_start(result)
    names = Set(definition.name for definition in result.definitions)
    changed = filter(result.start_definitions) do definition
        definition.name in ("Customer", "get_customer") && return false
        definition.name in names || return true
        value = getglobal(result.start, Symbol(definition.name))
        return value isa DataType && fieldnames(value) != fieldnames(getglobal(result.program, Symbol(definition.name)))
    end
    return isempty(changed) || error(join((definition.name for definition in changed), ", "))
end

const WRONG_SOLUTIONS_OF_NUMBER = [
    "one use keeps the old name" => [SOLUTION_OF_NUMBER; "report.gl" => "row.number" => "row.code"],
    "the old function stays" => [SOLUTION_OF_NUMBER; "customer.gl" => "" => "function get_customer(book::CustomerBook, code::String)\n    return find_customer(book, code)\nend\n"],
    "the lines of an order get the name too" => [SOLUTION_OF_NUMBER; "order.gl" => "    code::String  " => "    number::String"; "order.gl" => "lines[index].code" => "lines[index].number";
                                                 [file => "line.code" => "line.number" for file in ("order.gl", "price.gl", "invoice.gl", "report.gl")]; "shop.gl" => r"line\.code" => "line.number"],
]

(
    versions = ["main" => []],
    keeps_tests = false,
    solution = SOLUTION_OF_NUMBER,
    wrong_solutions = WRONG_SOLUTIONS_OF_NUMBER,
    large = (
        solution_areas = AreaSettings(has_number = true),
        wrong_solutions = [WRONG_SOLUTIONS_OF_NUMBER;
                           "a struct of an area gets the name too" => [SOLUTION_OF_NUMBER; "risk.gl" => r"\bcode::String\n    name" => "number::String\n    name";
                                                                       [file => r"(risk|\])\.code\b" => s"\1.number" for file in ("risk.gl", "risk_rules.gl")]];
                           "a function with a longer name changes too" => [SOLUTION_OF_NUMBER; "delivery_rules.gl" => r"get_customer_of_delivery" => "find_customer_of_delivery"]],
    ),
    requirements = [
        "the fields have the right names" => result -> fieldnames(result.program.Customer) == (:number, :name, :country, :level) &&
                                                       has_other_names_of_start(result),
        "no definition names `get_customer`" => result -> !any(definition -> "get_customer" in collect_names(definition.expression), result.definitions),
        "each text is the same as before" => result -> begin
            make_texts(program) = (shop = program.make_sample_shop(); day = program.Date(2026, 4, 20);
                                   [program.print_invoice(shop, 4), program.print_reminder(shop, 3, day), program.make_customer_report(shop), program.make_late_report(shop, day)])
            make_texts(result.program) == make_texts(result.start)
        end,
        "each test of the start is there" => has_test_names_of_start,
    ],
)
