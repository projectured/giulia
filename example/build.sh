#!/bin/sh
# Makes an executable of a program in one file, with a store whose server works (`start-store.sh` starts one):
#
#   sh example/build.sh <store> <program.gl> <executable> [<function>]
#
# The executable runs the function `main()`. Name another one with the types of its arguments, such as 'solve_hanoi(Vector{String})', which receives the
# arguments of the command line. The executable needs neither the store nor Giulia. The script prints each command that it runs.
set -e
if [ $# -lt 3 ] || [ $# -gt 4 ]; then
    echo "say a store, a program and the name of the executable: sh example/build.sh store example/hello.gl hello" >&2
    exit 2
fi
giulia=$1/giulia
program=$2
executable=$3
start_function=${4:-main()}
if [ ! -x "$giulia" ]; then
    echo "there is no store in $1. To start one: sh example/start-store.sh $1" >&2
    exit 2
fi
if [ ! -f "$program" ]; then
    echo "there is no file $program" >&2
    exit 2
fi

# Prints what the next command is for, and the command.
explain() {
    printf '\n# %s\n$ %s\n' "$1" "$2"
}

branch=build-$$
explain "Make a branch for this program, so that the store can hold many programs. It starts with the program of the branch main:" "$giulia branch $branch main"
answer=$("$giulia" branch "$branch" main)
delete_branch() {
    explain "Delete the branch, because only this build needs it:" "$giulia delete-branch $branch"
    "$giulia" delete-branch "$branch" > /dev/null
}
trap delete_branch EXIT
number=$(echo "$answer" | sed -n 's/.*"program": \([0-9]*\).*/\1/p')
explain "Send the file to the branch. The number $number names the program that the branch has now:" "$giulia set $branch --from $number < $program"
answer=$("$giulia" set "$branch" --from "$number" < "$program") || { echo "$answer" >&2; exit 1; }

# If the program has errors, this command names them and writes no file.
explain "Compile the function $start_function and all that it calls, and write the executable:" "$giulia build $branch '$start_function' $executable"
"$giulia" build "$branch" "$start_function" "$executable"
