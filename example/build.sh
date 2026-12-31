#!/bin/sh
# Makes an executable of a program in one file, with a store whose server works (`start-store.sh` starts one):
#
#   sh example/build.sh <store> <program.gl> <executable> [<function>]
#
# The executable runs the function `main()`. Name another one with the types of its arguments, such as 'solve_hanoi(Vector{String})', which receives the
# arguments of the command line. The executable needs neither the store nor Giulia.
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

# Put the program into a branch of its own, so that the store can build many programs. The branch starts with the program of `main`, and it ends with this script.
branch=build-$$
answer=$("$giulia" branch "$branch" main)
trap '"$giulia" delete-branch "$branch" > /dev/null' EXIT
number=$(echo "$answer" | sed -n 's/.*"program": \([0-9]*\).*/\1/p')
answer=$("$giulia" set "$branch" --from "$number" < "$program") || { echo "$answer" >&2; exit 1; }

# If the program has errors, this command names them and writes no file.
"$giulia" build "$branch" "$start_function" "$executable"
