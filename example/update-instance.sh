#!/bin/sh
# Shows a process that goes on while its program changes:
#
#   sh example/update-instance.sh <store>
#
# The script starts an instance, which is a process with the program shop.gl, and fills a shopping cart in it. Then it changes the program and gives the new
# version to the process, which keeps its cart. At the end, it copies the process with all its data. The script prints each command that it runs.
set -e
. "$(dirname "$0")/show.sh"
find_store "$@"
shop=$(dirname "$0")/shop.gl
branch=shop-$$
instance=shop-$$
trial=trial-$$
clean() {
    explain "Delete the branch, which also ends its instances, and the copy of the program:" "$giulia delete-branch $branch"
    "$giulia" delete-branch "$branch" > /dev/null
    show_command "rm $copy"
    rm "$copy"
}

# Runs code in an instance, and prints what the code printed, or its value.
evaluate() {
    ask_giulia "$1" evaluate "$2" "$3"
    printed=$(get_text output)
    show_result "${printed:-$(get_text value)}"
}

ask_giulia "Make a branch for the program:" branch "$branch" main
copy=$(mktemp)
trap clean EXIT
send_file "Send the program to the branch:" "$branch" "$shop"
ask_giulia "Start an instance of the branch. It is a process that keeps its variables:" start "$branch" "$instance"

evaluate "Make a cart in the process:" "$instance" 'cart = make_small_cart()'
evaluate "Put one more thing into it, and write the receipt:" "$instance" 'push!(cart, Item("cup", 300, 2)); println(write_receipt(cart))'

explain "Change the text of the receipt in the program:" "sed 's/to pay:/please pay:/' $shop > $copy"
sed 's/to pay:/please pay:/' "$shop" > "$copy"
send_file "Send the new version to the branch:" "$branch" "$copy"
ask_giulia "Give the process the new version. It does not start again:" update "$instance"
evaluate "The process still has the cart with three things, and the receipt has the new text:" "$instance" 'println(write_receipt(cart))'

evaluate "Make a large list in the process too. It needs 40 MB:" "$instance" 'numbers = [index for index in 1:5000000]; length(numbers)'
ask_giulia "Copy the process with all its variables, to try something:" copy-instance "$instance" "$trial"
evaluate "Change the cart in the copy:" "$trial" 'push!(cart, Item("lamp", 4500, 1)); length(cart)'
evaluate "The cart of the first process stays as it is:" "$instance" 'length(cart)'
ask_giulia "Look at the memory. The copy shares the memory that nobody changed, so it has only a small part of its own:" instances
show_result "$(printf '%s\n' "$answer" | sed -n "s/.*{\"name\": \"$trial\"[^[]*\"own_memory\": \([0-9]*\).*/\1/p" | awk '{ printf "The copy has %.1f MB of its own.", $1 / 1000000 }')"

clean
trap - EXIT
