#!/bin/sh
# Shows that Giulia runs only the tests that an edit reaches, and that it finds the cause of a failed test:
#
#   sh example/test-shop.sh <store>
#
# The script sends shop.gl to the store, makes a mistake in one function, and corrects it. It prints each command that it runs. The table at the end says for
# each edit how many tests ran.
set -e
. "$(dirname "$0")/show.sh"
find_store "$@"
shop=$(dirname "$0")/shop.gl
branch=shop-$$
clean() {
    explain "Delete the branch and the copy of the program:" "$giulia delete-branch $branch"
    "$giulia" delete-branch "$branch" > /dev/null
    show_command "rm $copy"
    rm "$copy"
}

# Prints what the last edit did with the tests, and adds it to the table.
report_tests() {
    passed=$(get_number passed)
    failed=$(printf '%s\n' "$answer" | grep -o '"outcome": "failed"' | wc -l)
    line=$(printf 'ran %d of %d tests in %4d ms: %d passed, %d failed' "$(get_number ran_count)" $((passed + failed)) "$time" "$passed" "$failed")
    show_result "$line"
    add_line "$(printf '%-34s %s' "$1" "$line")"
}

ask_giulia "Make a branch for the program:" branch "$branch" main
copy=$(mktemp)
trap clean EXIT
send_file "Send the program to the branch. The answer has the results of its tests, so no other command is necessary:" "$branch" "$shop"
report_tests "the whole program"

explain "Change only a comment, and send the program again:" "sed 's/^# Ten percent/# A discount of ten percent/' $shop > $copy"
sed 's/^# Ten percent/# A discount of ten percent/' "$shop" > "$copy"
send_file "The code is the same, so no test runs:" "$branch" "$copy"
report_tests "another comment"

explain "Make a mistake: the shipping is free for more than 50.00, and no more for exactly 50.00:" "sed 's/total >= 5000/total > 5000/' $shop > $copy"
sed 's/total >= 5000/total > 5000/' "$shop" > "$copy"
send_file "Only the tests that reach get_shipping run again, also those that reach it through another function:" "$branch" "$copy"
report_tests "a mistake in get_shipping"

ask_giulia "Ask why the test fails. Giulia compares it with the last program in which it passed, and gives the first call with another result:" \
    explain "$branch" test_shipping_is_free_from_50
show_result "$answer"

send_file "Send the correct text. Giulia knows the results of this text, so no test runs:" "$branch" "$shop"
report_tests "the correct text again"

clean
trap - EXIT
show_table "The tests that ran after each edit:"
