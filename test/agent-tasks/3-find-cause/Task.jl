# A fault far from the tests that show it: a shorter form of `is_before` is wrong when the first day is in a later month and has a smaller number in it. The
# test of `is_before` passes. The history has other changes before and after it, also in the functions that the tests name.

using Dates: Dates

const SHORT_FORM_OF_BEFORE = "date.gl" => """
    if get_month_number(first) != get_month_number(second)
        return get_month_number(first) < get_month_number(second)
    end
    return first.day < second.day
""" => """
    return get_month_number(first) < get_month_number(second) || first.day < second.day
"""

const DAYS_TO_COMPARE = [Dates.Date(2026, 1, 1) + Dates.Day(7 * number) for number in 0:110]

(
    versions = [
        "main" => [],
        "main" => ["order.gl" => "" => "function has_item(order::Order, code::String)\n    return find_line_place(order, code) != 0\nend\n"],
        "main" => [SHORT_FORM_OF_BEFORE],
        "main" => ["invoice.gl" => "    return order.state === :open && is_before(get_due_date(order), today)\n" =>
                       "    if order.state !== :open\n        return false\n    end\n    return is_before(get_due_date(order), today)\n"],
        "main" => ["report.gl" => "    push!(lines, join_texts([\"Together \", format_money(total)], \"\"))\n    return join_texts(lines, \"\\n\")\n" =>
                       "    return join_texts([join_texts(lines, \"\\n\"), \"\\nTogether \", format_money(total)], \"\")\n",
                   "report.gl" => "" => "function count_late_orders(shop::Shop, today::Date)\n    return length(list_late_orders(shop, today))\nend\n"],
    ],
    large = (areas = [AreaSettings(changes = 1:count) for count in 0:10:AREA_CHANGE_COUNT],),
    failing_tests = ["test_late_orders", "test_late_report"],
    solution = ["date.gl" => last(last(SHORT_FORM_OF_BEFORE)) => first(last(SHORT_FORM_OF_BEFORE))],
    wrong_solutions = [
        "the order of the years only" => ["date.gl" => "    return get_month_number(first) < get_month_number(second) ||" =>
                                              "    return first.year < second.year || first.year == second.year && first.month < second.month || first.year == second.year &&"],
        "a correction in another function" => ["invoice.gl" => "    return is_before(get_due_date(order), today)\n" => "    return get_due_date(order).year == today.year && is_before(get_due_date(order), today)\n"],
        "without the tests that fail" => ["test.gl" => r"function test_late_orders.*?\nend\n"s => "", "test.gl" => r"function test_late_report.*?\nend\n"s => ""],
    ],
    requirements = ["`is_before` orders all days as the calendar does" => result -> begin
                        make_day(date) = result.program.Date(Dates.year(date), Dates.month(date), Dates.day(date))
                        all(result.program.is_before(make_day(first), make_day(second)) == (first < second) for first in DAYS_TO_COMPARE, second in DAYS_TO_COMPARE)
                    end],
)
