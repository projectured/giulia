#!/bin/sh
# Shows how two agents change one program at the same time, each one in its own branch:
#
#   sh example/merge-branches.sh <store>
#
# One agent renames the function get_shipping of shop.gl. The other one still knows the old name, and writes a new function that calls it. The merge gives a
# correct program, because a call names the function itself and not its text. The script prints each command that it runs. The table at the end says for each step
# what Giulia compiled and tested.
set -e
. "$(dirname "$0")/show.sh"
find_store "$@"
shop=$(dirname "$0")/shop.gl
branch=shop-$$
agent_a=agent-a-$$
agent_b=agent-b-$$
clean() {
    show_purpose "Delete the branches and the file of the new function:"
    for name in $branches; do
        show_command "$giulia delete-branch $name"
        "$giulia" delete-branch "$name" > /dev/null
    done
    show_command "rm $new"
    rm "$new"
}

# Prints what the last command compiled and tested, and adds it to the table.
report() {
    line=$(printf 'compiled %2d functions, ran %d tests, %d passed' "$(get_number compiled_count)" "$(get_number ran_count)" "$(get_number passed)")
    show_result "$line"
    add_line "$(printf '%-34s %s' "$1" "$line")"
}

ask_giulia "Make a branch for the program:" branch "$branch" main
branches=$branch
new=$(mktemp)
trap clean EXIT
send_file "Send the program to the branch:" "$branch" "$shop"
report "the program"

ask_giulia "Make a branch for agent A. It costs almost nothing, because a branch is only a name for a program:" branch "$agent_a" "$branch"
branches="$agent_a $branches"
ask_giulia "Make a branch for agent B:" branch "$agent_b" "$branch"
branches="$agent_b $branches"

ask_giulia "Agent A gives get_shipping a better name:" rename "$agent_a" --from "$(get_number program)" get_shipping get_shipping_cost

cat > "$new" << 'END'
# group shop.gl
function is_shipping_free(items::Vector{Item})::Bool
    return get_shipping(get_total(items)) == 0
end

function test_shipping_is_free_for_a_large_cart()
    return is_shipping_free(make_large_cart()) && !is_shipping_free(make_small_cart())
end
END
explain "Agent B writes a new function and its test. It uses the old name get_shipping:" "cat $new"
cat "$new"
send_file "Agent B sends them to its branch:" "$agent_b" "$new"
report "agent B adds a function and a test"

ask_giulia "Merge the branch of agent A:" merge "$agent_a" "$branch"
report "merge of agent A"
ask_giulia "Merge the branch of agent B. Giulia has all machine code and all results of the tests from the branches already:" merge "$agent_b" "$branch"
report "merge of agent B"

ask_giulia "Look at the new function in the merged program. It calls the function by its new name:" show "$branch" is_shipping_free
show_result "$(get_text text)"

clean
trap - EXIT
show_table "What Giulia compiled and tested for each step:"
