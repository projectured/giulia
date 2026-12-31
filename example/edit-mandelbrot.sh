#!/bin/sh
# Shows that the server compiles only what an edit changed. It edits a copy of mandelbrot.gl some times, and after each edit it builds the executable again:
#
#   sh example/edit-mandelbrot.sh <store> <executable>
#
# It prints each command that it runs. The table at the end says for each build how many functions of the executable the server compiled, and the time of the
# edit and the build together. The executable of the last edit shows the set with other colors.
set -e
. "$(dirname "$0")/show.sh"
if [ $# -ne 2 ]; then
    show_error "say a store and the name of the executable: sh example/edit-mandelbrot.sh store mandelbrot"
    exit 2
fi
giulia=$1/giulia
executable=$2
if [ ! -x "$giulia" ]; then
    show_error "there is no store in $1. To start one: sh example/start-store.sh $1"
    exit 2
fi

branch=edit-$$
explain "Make a branch for the program:" "$giulia branch $branch main"
number=$("$giulia" branch "$branch" main | sed -n 's/.*"program": \([0-9]*\).*/\1/p')
copy=$(mktemp)
delete_branch() {
    explain "Delete the branch and the copy of the program:" "$giulia delete-branch $branch"
    "$giulia" delete-branch "$branch" > /dev/null
    show_command "rm $copy"
    rm "$copy"
}
trap delete_branch EXIT
original=$(dirname "$0")/mandelbrot.gl
explain "Copy the program, so that the edits do not change the example:" "cp $original $copy"
cp "$original" "$copy"

# Sends the whole text of the copy to the server, and builds the executable. The table gets a line with the name of this build.
build() {
    show_command "$giulia set $branch --from $number < $copy"
    show_command "$giulia build $branch 'main()' $executable"
    start=$(date +%s%N)
    answer=$("$giulia" set "$branch" --from "$number" < "$copy") || { show_error "$answer"; exit 1; }
    number=$(echo "$answer" | sed -n 's/^{"program": \([0-9]*\).*/\1/p')
    answer=$("$giulia" build "$branch" 'main()' "$executable") || { show_error "$answer"; exit 1; }
    time=$((($(date +%s%N) - start) / 1000000))
    counts=$(echo "$answer" | sed -n 's/.*"functions": \([0-9]*\), "compiled": \([0-9]*\).*/\2 of \1/p')
    table="$table$(printf '%-34s compiled %8s functions in %4d ms' "$1" "$counts" "$time")
"
}

# Changes the copy with an expression of `sed`, and builds it.
edit() {
    explain "Edit the copy, send it to the branch, and build it again: $1" "sed -i '$2' $copy"
    sed -i "$2" "$copy"
    build "$1"
}

table=
show_purpose "Send the program to the branch, and build it. The number after --from names the program that the branch has now:"
build "the whole program"
edit "a longer comment" 's/^# Red, green and blue in one number\./& Each one has 8 bits./'
edit "a picture with 1200 x 800 pixels" 's/^const WIDTH = 900/const WIDTH = 1200/; s/^const HEIGHT = 600/const HEIGHT = 800/'
edit "back to 900 x 600 pixels" 's/^const WIDTH = 1200/const WIDTH = 900/; s/^const HEIGHT = 800/const HEIGHT = 600/'
edit "other colors" 's/rounds \* 9/rounds * 2/; s/rounds \* 13/rounds * 4/'
delete_branch
trap - EXIT
show_purpose "What the server compiled for each build:"
show_result "${table%?}"
